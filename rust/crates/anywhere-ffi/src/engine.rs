//! Singleton FFI runtime coordinating `AnywhereCore`, `SshDialDriver`, background frame/lifecycle
//! pumps, and cancellable remote operations.

use crate::ssh_driver::{PromptBroker, SshDialDriver};
use crate::types::{FfiError, FfiLifecycleInput};
use anywhere_core::{AnywhereCore, LifecycleAction, MachineConnectionState};
use anywhere_ssh::ConnectPolicy;
use std::collections::HashMap;
use std::future::Future;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, OnceLock};
use std::time::Duration;
use tokio::sync::{oneshot, watch};
use tokio::task::JoinHandle;

pub struct AnywhereEngine {
    pub core: Arc<AnywhereCore>,
    pub ssh: Arc<SshDialDriver>,
    pub broker: Arc<PromptBroker>,
    network_online: AtomicBool,
    shutdown_tx: watch::Sender<bool>,
    bg_tasks: Mutex<Vec<JoinHandle<()>>>,
    cancellable_ops: Mutex<HashMap<String, oneshot::Sender<()>>>,
}

impl AnywhereEngine {
    pub fn open(db_path: &str) -> Result<Arc<Self>, FfiError> {
        let core = if db_path.trim().is_empty() || db_path == ":memory:" {
            Arc::new(AnywhereCore::in_memory()?)
        } else {
            Arc::new(AnywhereCore::open(db_path)?)
        };
        let broker = Arc::new(PromptBroker::new());
        let ssh = Arc::new(SshDialDriver::new(
            core.store_arc(),
            Arc::clone(&broker),
            ConnectPolicy::default(),
        )?);
        let (shutdown_tx, shutdown_rx) = watch::channel(false);

        let engine = Arc::new(Self {
            core,
            ssh,
            broker,
            network_online: AtomicBool::new(true),
            shutdown_tx,
            bg_tasks: Mutex::new(Vec::new()),
            cancellable_ops: Mutex::new(HashMap::new()),
        });

        engine.start_background_loops(shutdown_rx);
        Ok(engine)
    }

    pub fn shutdown_receiver(&self) -> watch::Receiver<bool> {
        self.shutdown_tx.subscribe()
    }

    fn start_background_loops(self: &Arc<Self>, mut shutdown_rx: watch::Receiver<bool>) {
        // 1. 60fps-capped PTY polling pump (drains attached & thumbnail VT streams into CoreUpdateEvent).
        let core_for_poll = Arc::clone(&self.core);
        let mut stop_poll = shutdown_rx.clone();
        let poll_task = tokio::spawn(async move {
            let mut interval = tokio::time::interval(Duration::from_millis(16));
            interval.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
            loop {
                tokio::select! {
                    biased;
                    _ = stop_poll.changed() => {
                        if *stop_poll.borrow() {
                            break;
                        }
                    }
                    _ = interval.tick() => {
                        let _ = core_for_poll.terminal_poll_all().await;
                    }
                }
            }
        });

        // 2. 1-second lifecycle tick loop (background 15s grace, backoff retries, 15s heartbeat dead-link).
        let engine_weak = Arc::downgrade(self);
        let lifecycle_task = tokio::spawn(async move {
            let mut interval = tokio::time::interval(Duration::from_secs(1));
            interval.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
            loop {
                tokio::select! {
                    biased;
                    _ = shutdown_rx.changed() => {
                        if *shutdown_rx.borrow() {
                            break;
                        }
                    }
                    _ = interval.tick() => {
                        let Some(eng) = engine_weak.upgrade() else {
                            break;
                        };
                        let actions = eng.core.tick_lifecycle().await;
                        eng.execute_lifecycle_actions(actions).await;
                    }
                }
            }
        });

        let mut guard = self.bg_tasks.lock().unwrap();
        guard.push(poll_task);
        guard.push(lifecycle_task);
    }

    pub async fn handle_lifecycle_change(self: &Arc<Self>, state: FfiLifecycleInput) {
        match state {
            FfiLifecycleInput::ForegroundActive => {
                let actions = self.core.on_enter_foreground();
                self.execute_lifecycle_actions(actions).await;
            }
            FfiLifecycleInput::BackgroundGrace => {
                let actions = self.core.on_enter_background();
                self.execute_lifecycle_actions(actions).await;
            }
            FfiLifecycleInput::Suspended => {
                self.ssh.disconnect_all().await;
                let actions = self.core.tick_lifecycle().await;
                self.execute_lifecycle_actions(actions).await;
            }
        }
    }

    pub async fn handle_network_change(self: &Arc<Self>, online: bool) {
        self.network_online.store(online, Ordering::SeqCst);
        if online {
            let actions = self.core.on_network_changed();
            self.execute_lifecycle_actions(actions).await;
        }
    }

    pub async fn reconnect_all(self: &Arc<Self>) {
        if !self.network_online.load(Ordering::SeqCst) {
            return;
        }
        let targets: Vec<String> = self
            .core
            .snapshot()
            .machines
            .into_iter()
            .filter(|m| {
                m.enabled
                    && m.deduplicated_by.is_none()
                    && m.machine_id != anywhere_core::DEMO_MACHINE_ID
                    && matches!(
                        m.state,
                        MachineConnectionState::Disconnected
                            | MachineConnectionState::Degraded
                            | MachineConnectionState::Suspended
                    )
            })
            .map(|m| m.machine_id)
            .collect();
        self.spawn_parallel_connects(targets);
    }

    pub async fn execute_lifecycle_actions(self: &Arc<Self>, actions: Vec<LifecycleAction>) {
        for action in actions {
            match action {
                LifecycleAction::DetachAllPtyStreams => {}
                LifecycleAction::CloseAllConnections => {
                    self.ssh.disconnect_all().await;
                }
                LifecycleAction::ConnectMachines(ids) => {
                    if self.network_online.load(Ordering::SeqCst) {
                        self.spawn_parallel_connects(ids);
                    }
                }
                LifecycleAction::SendHeartbeatProbe(machine_id) => {
                    let core = Arc::clone(&self.core);
                    tokio::spawn(async move {
                        let _ = core.send_heartbeat_probe(&machine_id).await;
                    });
                }
                LifecycleAction::DisconnectAndReconnect(machine_id) => {
                    self.ssh.disconnect_machine(&machine_id).await;
                    self.core.disconnect_machine(&machine_id, false);
                    if self.network_online.load(Ordering::SeqCst) {
                        self.spawn_parallel_connects(vec![machine_id]);
                    }
                }
            }
        }
    }

    fn spawn_parallel_connects(self: &Arc<Self>, machine_ids: Vec<String>) {
        for mid in machine_ids {
            if mid == anywhere_core::DEMO_MACHINE_ID {
                continue;
            }
            let core = Arc::clone(&self.core);
            let ssh = Arc::clone(&self.ssh);
            tokio::spawn(async move {
                let _ = ssh.connect_machine(&core, &mid, None).await;
            });
        }
    }

    /// Runs a remote operation with optional cooperative cancellation keyed by `op_id`.
    /// Dropping the future on cancellation automatically triggers `$/cancelRequest` in `RemoteOpScheduler`.
    pub async fn run_cancellable<T, F>(
        &self,
        op_id: Option<String>,
        fut: F,
    ) -> Result<T, FfiError>
    where
        F: Future<Output = Result<T, anywhere_core::CoreError>>,
    {
        let Some(id) = op_id.filter(|s| !s.is_empty()) else {
            return fut.await.map_err(FfiError::from);
        };
        let (cancel_tx, cancel_rx) = oneshot::channel::<()>();
        {
            let mut guard = self.cancellable_ops.lock().unwrap();
            if let Some(prev) = guard.insert(id.clone(), cancel_tx) {
                let _ = prev.send(());
            }
        }
        let outcome = tokio::select! {
            biased;
            _ = cancel_rx => Err(FfiError::new("cancelled", "operation cancelled")),
            res = fut => res.map_err(FfiError::from),
        };
        self.cancellable_ops.lock().unwrap().remove(&id);
        outcome
    }

    pub fn cancel_remote_op(&self, op_id: &str) -> bool {
        let tx = self.cancellable_ops.lock().unwrap().remove(op_id);
        match tx {
            Some(sender) => sender.send(()).is_ok(),
            None => false,
        }
    }

    pub async fn shutdown(&self) {
        let _ = self.shutdown_tx.send(true);
        let ops: Vec<oneshot::Sender<()>> = self
            .cancellable_ops
            .lock()
            .unwrap()
            .drain()
            .map(|(_, tx)| tx)
            .collect();
        for tx in ops {
            let _ = tx.send(());
        }
        let tasks: Vec<JoinHandle<()>> = self.bg_tasks.lock().unwrap().drain(..).collect();
        for task in tasks {
            task.abort();
        }
        self.ssh.disconnect_all().await;
        self.ssh.clear_all_session_credentials();
    }
}

fn global_slot() -> &'static Mutex<Option<Arc<AnywhereEngine>>> {
    static ENGINE: OnceLock<Mutex<Option<Arc<AnywhereEngine>>>> = OnceLock::new();
    ENGINE.get_or_init(|| Mutex::new(None))
}

pub async fn init_global_engine(db_path: &str) -> Result<Arc<AnywhereEngine>, FfiError> {
    let previous = { global_slot().lock().unwrap().take() };
    if let Some(prev) = previous {
        prev.shutdown().await;
    }
    let fresh = AnywhereEngine::open(db_path)?;
    *global_slot().lock().unwrap() = Some(Arc::clone(&fresh));
    Ok(fresh)
}

pub fn get_global_engine() -> Result<Arc<AnywhereEngine>, FfiError> {
    global_slot()
        .lock()
        .unwrap()
        .clone()
        .ok_or_else(|| FfiError::new("not_initialized", "core is not initialized; call init_core first"))
}

pub async fn shutdown_global_engine() {
    let previous = { global_slot().lock().unwrap().take() };
    if let Some(prev) = previous {
        prev.shutdown().await;
    }
}

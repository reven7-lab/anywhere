//! Background runtime pumps, lifecycle action executor, and cancellable remote op registry
//! owned directly by `AnywhereCore`.

use crate::core::AnywhereCore;
use crate::demo::DEMO_MACHINE_ID;
use crate::error::CoreError;
use crate::lifecycle::{AppLifecycleState, LifecycleAction, MachineConnectionState};
use std::collections::HashMap;
use std::future::Future;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tokio::sync::{Mutex as AsyncMutex, oneshot, watch};
use tokio::task::JoinHandle;

/// Fast timeout for active control-plane heartbeat probes (`server.status`) so
/// blackholed sockets after mobile backgrounding trigger reconnect promptly.
const HEARTBEAT_PROBE_TIMEOUT: Duration = Duration::from_secs(4);

/// Application foreground/background/suspended lifecycle transition input.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LifecycleInput {
    ForegroundActive,
    BackgroundGrace,
    Suspended,
}

struct OpCleanupGuard<'a> {
    ops: &'a Mutex<HashMap<String, (u64, oneshot::Sender<()>)>>,
    op_id: String,
    token: u64,
}

impl Drop for OpCleanupGuard<'_> {
    fn drop(&mut self) {
        if let Ok(mut guard) = self.ops.lock()
            && guard
                .get(&self.op_id)
                .is_some_and(|(tok, _)| *tok == self.token)
        {
            guard.remove(&self.op_id);
        }
    }
}

/// Tracks in-flight cancellable remote operations keyed by caller-supplied `op_id`.
pub struct CancellableOpRegistry {
    next_token: AtomicU64,
    ops: Mutex<HashMap<String, (u64, oneshot::Sender<()>)>>,
}

impl Default for CancellableOpRegistry {
    fn default() -> Self {
        Self::new()
    }
}

impl CancellableOpRegistry {
    pub fn new() -> Self {
        Self {
            next_token: AtomicU64::new(1),
            ops: Mutex::new(HashMap::new()),
        }
    }

    /// Runs `fut` with cooperative cancellation when `op_id` is non-empty.
    /// Dropping `fut` on cancellation triggers `$/cancelRequest` in `RemoteOpScheduler`.
    pub async fn run_cancellable<T, F>(
        &self,
        op_id: Option<String>,
        fut: F,
    ) -> Result<T, CoreError>
    where
        F: Future<Output = Result<T, CoreError>>,
    {
        let Some(id) = op_id.filter(|s| !s.is_empty()) else {
            return fut.await;
        };
        let token = self.next_token.fetch_add(1, Ordering::Relaxed);
        let (cancel_tx, cancel_rx) = oneshot::channel::<()>();
        {
            let mut guard = self.ops.lock().unwrap();
            if let Some((_, prev)) = guard.insert(id.clone(), (token, cancel_tx)) {
                let _ = prev.send(());
            }
        }
        let _guard = OpCleanupGuard {
            ops: &self.ops,
            op_id: id,
            token,
        };
        tokio::select! {
            biased;
            _ = cancel_rx => Err(CoreError::Cancelled),
            res = fut => res,
        }
    }

    pub fn cancel(&self, op_id: &str) -> bool {
        let entry = self.ops.lock().unwrap().remove(op_id);
        match entry {
            Some((_, sender)) => sender.send(()).is_ok(),
            None => false,
        }
    }

    pub fn cancel_all(&self) {
        let senders: Vec<oneshot::Sender<()>> = self
            .ops
            .lock()
            .unwrap()
            .drain()
            .map(|(_, (_, tx))| tx)
            .collect();
        for tx in senders {
            let _ = tx.send(());
        }
    }
}

/// Internal runtime task & shutdown controller owned by `AnywhereCore`.
pub(crate) struct RuntimeControl {
    network_online: AtomicBool,
    started: AtomicBool,
    shutdown_tx: watch::Sender<bool>,
    bg_tasks: Mutex<Vec<JoinHandle<()>>>,
    cancellable_ops: CancellableOpRegistry,
    lifecycle_lock: AsyncMutex<()>,
}

impl RuntimeControl {
    pub(crate) fn new() -> Self {
        let (shutdown_tx, _) = watch::channel(false);
        Self {
            network_online: AtomicBool::new(true),
            started: AtomicBool::new(false),
            shutdown_tx,
            bg_tasks: Mutex::new(Vec::new()),
            cancellable_ops: CancellableOpRegistry::new(),
            lifecycle_lock: AsyncMutex::new(()),
        }
    }

    pub(crate) fn lifecycle_lock(&self) -> &AsyncMutex<()> {
        &self.lifecycle_lock
    }

    pub(crate) fn is_network_online(&self) -> bool {
        self.network_online.load(Ordering::SeqCst)
    }

    pub(crate) fn set_network_online(&self, online: bool) {
        self.network_online.store(online, Ordering::SeqCst);
    }

    pub(crate) fn subscribe_shutdown(&self) -> watch::Receiver<bool> {
        self.shutdown_tx.subscribe()
    }

    pub(crate) fn try_mark_started(&self) -> bool {
        !self.started.swap(true, Ordering::SeqCst)
    }

    pub(crate) fn push_tasks(&self, handles: impl IntoIterator<Item = JoinHandle<()>>) {
        self.bg_tasks.lock().unwrap().extend(handles);
    }

    pub(crate) fn cancellable_ops(&self) -> &CancellableOpRegistry {
        &self.cancellable_ops
    }

    pub(crate) fn shutdown(&self) {
        let _ = self.shutdown_tx.send(true);
        self.cancellable_ops.cancel_all();
        let tasks: Vec<JoinHandle<()>> = self.bg_tasks.lock().unwrap().drain(..).collect();
        for task in tasks {
            task.abort();
        }
        self.started.store(false, Ordering::SeqCst);
    }
}

impl AnywhereCore {
    /// Returns a watch receiver signalled (`true`) when `shutdown()` is called.
    pub fn subscribe_shutdown(&self) -> watch::Receiver<bool> {
        self.runtime().subscribe_shutdown()
    }

    /// Starts the 60fps PTY polling loop and 1-second lifecycle tick loop (idempotent).
    pub fn start_runtime(self: &Arc<Self>) {
        if !self.runtime().try_mark_started() {
            return;
        }
        let mut stop_poll = self.runtime().subscribe_shutdown();
        let mut stop_lifecycle = self.runtime().subscribe_shutdown();

        let core_poll_weak = Arc::downgrade(self);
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
                        let Some(core) = core_poll_weak.upgrade() else {
                            break;
                        };
                        let _ = core.terminal_poll_all().await;
                    }
                }
            }
        });

        let core_life_weak = Arc::downgrade(self);
        let lifecycle_task = tokio::spawn(async move {
            let mut interval = tokio::time::interval(Duration::from_secs(1));
            interval.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
            loop {
                tokio::select! {
                    biased;
                    _ = stop_lifecycle.changed() => {
                        if *stop_lifecycle.borrow() {
                            break;
                        }
                    }
                    _ = interval.tick() => {
                        let Some(core) = core_life_weak.upgrade() else {
                            break;
                        };
                        let _ = core.tick_and_execute_lifecycle().await;
                    }
                }
            }
        });

        self.runtime().push_tasks([poll_task, lifecycle_task]);
    }

    /// Handles mobile foreground/background/suspended transitions and executes resulting actions.
    pub async fn handle_lifecycle_change(self: &Arc<Self>, state: LifecycleInput) {
        let _guard = self.runtime().lifecycle_lock().lock().await;
        match state {
            LifecycleInput::ForegroundActive => {
                let actions = self.on_enter_foreground();
                self.execute_lifecycle_actions(actions).await;
            }
            LifecycleInput::BackgroundGrace => {
                let actions = self.on_enter_background();
                self.execute_lifecycle_actions(actions).await;
            }
            LifecycleInput::Suspended => {
                let actions = self.on_enter_suspended();
                self.execute_lifecycle_actions(actions).await;
            }
        }
    }

    /// Updates network availability and triggers parallel reconnects when returning online.
    pub async fn handle_network_change(self: &Arc<Self>, online: bool) {
        let _guard = self.runtime().lifecycle_lock().lock().await;
        self.runtime().set_network_online(online);
        if online {
            let actions = self.on_network_changed();
            self.execute_lifecycle_actions(actions).await;
        }
    }

    /// Reconnects all eligible enabled non-demo Machines in parallel when online.
    pub async fn reconnect_all(self: &Arc<Self>) {
        let _guard = self.runtime().lifecycle_lock().lock().await;
        if !self.runtime().is_network_online() {
            return;
        }
        let targets: Vec<String> = self
            .snapshot()
            .machines
            .into_iter()
            .filter(|m| {
                m.enabled
                    && m.deduplicated_by.is_none()
                    && m.machine_id != DEMO_MACHINE_ID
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

    /// Ticks lifecycle timers and immediately executes all emitted `LifecycleAction`s.
    pub async fn tick_and_execute_lifecycle(self: &Arc<Self>) -> Vec<LifecycleAction> {
        let _guard = self.runtime().lifecycle_lock().lock().await;
        let actions = self.tick_lifecycle().await;
        self.execute_lifecycle_actions(actions.clone()).await;
        actions
    }

    /// Executes lifecycle side effects internally (detach PTY, close SSH, reconnect, heartbeat probe).
    pub async fn execute_lifecycle_actions(self: &Arc<Self>, actions: Vec<LifecycleAction>) {
        for action in actions {
            match action {
                LifecycleAction::DetachAllPtyStreams => {
                    self.detach_all_terminal_streams().await;
                }
                LifecycleAction::CloseAllConnections => {
                    self.disconnect_all_connections().await;
                }
                LifecycleAction::ConnectMachines(ids) => {
                    if self.runtime().is_network_online() {
                        self.spawn_parallel_connects(ids);
                    }
                }
                LifecycleAction::SendHeartbeatProbe(machine_id) => {
                    if machine_id == DEMO_MACHINE_ID {
                        continue;
                    }
                    let Ok(expected_transport) = self.transport_for(&machine_id) else {
                        continue;
                    };
                    let core = Arc::clone(self);
                    tokio::spawn(async move {
                        let probe_ok = matches!(
                            tokio::time::timeout(
                                HEARTBEAT_PROBE_TIMEOUT,
                                core.send_heartbeat_probe(&machine_id),
                            )
                            .await,
                            Ok(Ok(()))
                        );
                        if !probe_ok {
                            let _guard = core.runtime().lifecycle_lock().lock().await;
                            let dropped = core
                                .handle_unexpected_disconnect(
                                    &machine_id,
                                    &expected_transport,
                                    "heartbeat probe failed",
                                    false,
                                )
                                .await;
                            if dropped
                                && core.snapshot().lifecycle == AppLifecycleState::ForegroundActive
                                && core.runtime().is_network_online()
                            {
                                core.spawn_parallel_connects(vec![machine_id]);
                            }
                        }
                    });
                }
                LifecycleAction::DisconnectAndReconnect(machine_id) => {
                    if machine_id == DEMO_MACHINE_ID {
                        continue;
                    }
                    self.disconnect_machine(&machine_id, false).await;
                    if self.runtime().is_network_online() {
                        self.spawn_parallel_connects(vec![machine_id]);
                    }
                }
            }
        }
    }

    fn spawn_parallel_connects(self: &Arc<Self>, machine_ids: Vec<String>) {
        for mid in machine_ids {
            if mid == DEMO_MACHINE_ID {
                continue;
            }
            let Some((initial_state, requires_vault_secret)) = self.auto_connect_plan(&mid) else {
                continue;
            };
            // Leave uncached vault-backed profiles Disconnected/Suspended so the UI can hydrate
            // secrets from CredentialVault instead of auto-dialing into AuthPaused.
            if requires_vault_secret && !self.has_session_credentials(&mid) {
                continue;
            }
            self.transition_machine(&mid, initial_state);
            let core = Arc::clone(self);
            tokio::spawn(async move {
                let _ = core.connect_machine_with_secrets(&mid, None).await;
            });
        }
    }

    /// Runs a remote operation with optional cooperative cancellation keyed by `op_id`.
    pub async fn run_cancellable<T, F>(
        &self,
        op_id: Option<String>,
        fut: F,
    ) -> Result<T, CoreError>
    where
        F: Future<Output = Result<T, CoreError>>,
    {
        self.runtime()
            .cancellable_ops()
            .run_cancellable(op_id, fut)
            .await
    }

    /// Cancels an in-flight cancellable remote operation by `op_id`.
    pub fn cancel_remote_op(&self, op_id: &str) -> bool {
        self.runtime().cancellable_ops().cancel(op_id)
    }

    /// Cleanly stops background tasks, aborts active dials & ops, disconnects SSH, and wipes session credentials.
    pub async fn shutdown(&self) {
        self.runtime().shutdown();
        self.disconnect_all_connections().await;
        self.clear_all_session_credentials();
    }
}

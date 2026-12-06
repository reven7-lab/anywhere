//! High-level `AnywhereCore` facade unifying `AppModel`, `LocalStore`, `TerminalManager`,
//! `MachineConnectionManager`, `RemoteOpScheduler`, and `DemoTransport` for `anywhere-ffi`.

mod config;
mod dial;
mod remote_ops;
mod snapshot;
mod terminal;
mod workspace;

pub(crate) use dial::TeardownMode;
pub use snapshot::{AppSnapshot, PaneSnapshot, SpaceSnapshot, TabSnapshot};

use crate::clock::{Clock, SystemClock};
use crate::dialer::{DialManager, MachineDialer, RusshDialer};
use crate::error::CoreError;
use crate::lifecycle::{AppLifecycleState, LifecycleAction, MachineConnectionManager};
use crate::model::{AlertEvent, AppModel, RecentEntry, sync_machine_doc_cas};
use crate::prompts::{AuthPrompt, AuthResponse, HostKeyDecision, HostKeyPrompt, PromptBroker};
use crate::remote_ops::{RemoteOpScheduler, expand_remote_tilde};
use crate::runtime::RuntimeControl;
use crate::store::{ClientViewRecord, InboxSortMode, LocalStore, UserPreferences};
use crate::terminal::{TerminalFrameOutput, TerminalManager};
use crate::transport::CoreTransport;
use anywhere_protocol::CasDecision;
use std::collections::HashMap;
use std::path::Path;
use std::sync::{Arc, Mutex};
use tokio::sync::{Mutex as AsyncMutex, broadcast, watch};
use tokio::task::JoinHandle;

/// Minimum focus dwell before automatically marking a newly focused terminal as seen.
pub const FOCUS_SEEN_DEBOUNCE_MS: u64 = 300;

/// Generous queue capacity for the isolated `Alert` broadcast channel.
const ALERT_CHANNEL_CAPACITY: usize = 1024;
/// Queue capacity for high-frequency `TerminalFrameOutput` emissions.
const TERMINAL_FRAME_CHANNEL_CAPACITY: usize = 256;

#[derive(Debug, Clone, Default)]
pub(super) struct CachedRepoGit {
    pub(super) branch: Option<String>,
    pub(super) ahead: usize,
    pub(super) behind: usize,
    pub(super) dirty_count: usize,
}

#[derive(Debug, Clone)]
pub(super) struct PendingSeenDwell {
    pub(super) qualified_addr: String,
    pub(super) focused_at_ms: u64,
}

#[derive(Debug, Default)]
pub(super) struct MachineDocSync {
    version: u64,
    local_gen: u64,
    flush_gate: Arc<AsyncMutex<()>>,
}

impl MachineDocSync {
    pub(super) fn reset(&mut self, version: u64) {
        self.version = version;
        self.local_gen = self.local_gen.wrapping_add(1);
    }

    pub(super) fn mark_local_mutation(&mut self) {
        self.local_gen = self.local_gen.wrapping_add(1);
    }

    pub(super) fn begin_remote_fetch(&self) -> u64 {
        self.local_gen
    }

    pub(super) fn try_apply_remote(&mut self, gen_before: u64, remote_version: u64) -> bool {
        if self.local_gen == gen_before && remote_version > self.version {
            self.version = remote_version;
            true
        } else {
            false
        }
    }

    pub(super) fn record_flushed(&mut self, version: u64) {
        if version > self.version {
            self.version = version;
        }
    }

    pub(super) fn flush_gate(&self) -> Arc<AsyncMutex<()>> {
        Arc::clone(&self.flush_gate)
    }
}

pub(super) struct SharedState {
    pub(super) model: AppModel,
    pub(super) lifecycle: MachineConnectionManager,
    pub(super) inbox_sort_mode: InboxSortMode,
    pub(super) idle_collapsed: bool,
    pub(super) preferences: UserPreferences,
    pub(super) transports: HashMap<String, Arc<dyn CoreTransport>>,
    pub(super) schedulers: HashMap<String, RemoteOpScheduler>,
    pub(super) event_tasks: HashMap<String, JoinHandle<()>>,
    pub(super) doc_sync: HashMap<String, MachineDocSync>,
    pub(super) repo_git_cache: HashMap<(String, String), CachedRepoGit>,
    pub(super) pending_seen_dwell: Option<PendingSeenDwell>,
}

impl SharedState {
    pub(super) fn doc_sync_mut(&mut self, machine_id: &str) -> &mut MachineDocSync {
        self.doc_sync.entry(machine_id.to_owned()).or_default()
    }
}

/// Unified client core facade combining model, persistence, SSH dialing, terminal manager,
/// lifecycle orchestration, and remote ops.
pub struct AnywhereCore {
    pub(super) clock: Arc<dyn Clock>,
    pub(super) store: Arc<LocalStore>,
    pub(super) state: Arc<Mutex<SharedState>>,
    pub(super) terminals: Arc<AsyncMutex<TerminalManager>>,
    pub(super) snapshot_rev_tx: watch::Sender<u64>,
    pub(super) alerts_tx: broadcast::Sender<AlertEvent>,
    pub(super) terminal_frames_tx: broadcast::Sender<TerminalFrameOutput>,
    pub(super) dial: DialManager,
    pub(super) runtime: RuntimeControl,
}

pub(super) fn bump_snapshot(tx: &watch::Sender<u64>) {
    tx.send_modify(|rev| *rev = rev.wrapping_add(1));
}

impl AnywhereCore {
    /// Opens a persistent SQLite-backed `AnywhereCore` at `db_path`.
    pub fn open(db_path: impl AsRef<Path>) -> Result<Self, CoreError> {
        let store = LocalStore::open(db_path)?;
        Self::with_clock(store, Arc::new(SystemClock))
    }

    /// Creates an in-memory `AnywhereCore` (useful for tests or ephemeral sessions).
    pub fn in_memory() -> Result<Self, CoreError> {
        let store = LocalStore::open_in_memory()?;
        Self::with_clock(store, Arc::new(SystemClock))
    }

    /// Creates an `AnywhereCore` with an explicit `LocalStore` and injectable `Clock`.
    pub fn with_clock(store: LocalStore, clock: Arc<dyn Clock>) -> Result<Self, CoreError> {
        Self::with_clock_and_dialer(store, clock, Arc::new(RusshDialer::default()))
    }

    /// Creates an `AnywhereCore` with explicit `LocalStore`, injectable `Clock`, and `MachineDialer`.
    pub fn with_clock_and_dialer(
        store: LocalStore,
        clock: Arc<dyn Clock>,
        dialer: Arc<dyn MachineDialer>,
    ) -> Result<Self, CoreError> {
        let prefs = store.load_preferences()?;
        let view = store.load_client_view()?;
        let mut model = AppModel::new(Arc::clone(&clock));
        if let Ok(recent) = serde_json::from_str::<Vec<RecentEntry>>(&view.recent_json) {
            model.set_recent(recent);
        }
        let mut lifecycle = MachineConnectionManager::new(Arc::clone(&clock));
        for profile in store.list_ssh_profiles()? {
            lifecycle.register_machine(&profile.id, true, profile.enabled);
            lifecycle.name_machine(&profile.id, &profile.name);
        }

        let store = Arc::new(store);
        let broker = Arc::new(PromptBroker::new());
        let dial = DialManager::new(&store, dialer, broker, Arc::clone(&clock))?;
        let (snapshot_rev_tx, _) = watch::channel(0u64);
        let (alerts_tx, _) = broadcast::channel(ALERT_CHANNEL_CAPACITY);
        let (terminal_frames_tx, _) = broadcast::channel(TERMINAL_FRAME_CHANNEL_CAPACITY);

        Ok(Self {
            clock,
            store,
            state: Arc::new(Mutex::new(SharedState {
                model,
                lifecycle,
                inbox_sort_mode: view.inbox_sort_mode,
                idle_collapsed: view.idle_collapsed,
                preferences: prefs,
                transports: HashMap::new(),
                schedulers: HashMap::new(),
                event_tasks: HashMap::new(),
                doc_sync: HashMap::new(),
                repo_git_cache: HashMap::new(),
                pending_seen_dwell: None,
            })),
            terminals: Arc::new(AsyncMutex::new(TerminalManager::default())),
            snapshot_rev_tx,
            alerts_tx,
            terminal_frames_tx,
            dial,
            runtime: RuntimeControl::new(),
        })
    }

    /// Subscribes to coalesced snapshot revision updates (never lag-drops final state).
    pub fn subscribe_snapshots(&self) -> watch::Receiver<u64> {
        self.snapshot_rev_tx.subscribe()
    }

    /// Subscribes to the isolated `Alert` broadcast channel (never shares a queue with PTY frames).
    pub fn subscribe_alerts(&self) -> broadcast::Receiver<AlertEvent> {
        self.alerts_tx.subscribe()
    }

    /// Subscribes to high-frequency `TerminalFrameOutput` updates.
    pub fn subscribe_terminal_frames(&self) -> broadcast::Receiver<TerminalFrameOutput> {
        self.terminal_frames_tx.subscribe()
    }

    /// Subscribes to interactive SSH host-key verification prompts plus any currently pending ones.
    pub fn subscribe_host_key_prompts(
        &self,
    ) -> (Vec<HostKeyPrompt>, broadcast::Receiver<HostKeyPrompt>) {
        self.dial.broker().subscribe_host_key_prompts()
    }

    /// Subscribes to interactive SSH auth prompts plus any currently pending ones.
    pub fn subscribe_auth_prompts(&self) -> (Vec<AuthPrompt>, broadcast::Receiver<AuthPrompt>) {
        self.dial.broker().subscribe_auth_prompts()
    }

    /// Resolves a pending host-key verification prompt by `request_id`.
    pub fn resolve_host_key_prompt(&self, request_id: &str, decision: HostKeyDecision) -> bool {
        self.dial.broker().resolve_host_key(request_id, decision)
    }

    /// Resolves a pending interactive auth prompt by `request_id`.
    pub fn resolve_auth_prompt(&self, request_id: &str, response: AuthResponse) -> bool {
        self.dial.broker().resolve_auth(request_id, response)
    }

    /// Returns whether transient in-memory session credentials are cached for `machine_id`.
    pub fn has_session_credentials(&self, machine_id: &str) -> bool {
        self.dial.has_session_credentials(machine_id)
    }

    pub(crate) fn runtime(&self) -> &RuntimeControl {
        &self.runtime
    }

    pub(crate) async fn detach_all_terminal_streams(&self) {
        self.terminals.lock().await.detach_all_streams();
    }

    pub(crate) fn clear_all_session_credentials(&self) {
        self.dial.clear_all_session_credentials();
    }

    pub(crate) async fn disconnect_all_connections(&self) {
        self.dial.abort_all_dials();
        self.dial.abort_all_disconnect_watchers();
        self.terminals.lock().await.detach_all_streams();
        {
            let mut guard = self.state.lock().unwrap();
            for (_, task) in guard.event_tasks.drain() {
                task.abort();
            }
            guard.transports.clear();
            guard.doc_sync.clear();
        }
        self.dial.dialer().disconnect_all().await;
    }

    pub(super) fn notify_snapshot(&self) {
        bump_snapshot(&self.snapshot_rev_tx);
    }

    pub fn store(&self) -> &LocalStore {
        &self.store
    }

    pub(crate) fn transport_for(
        &self,
        machine_id: &str,
    ) -> Result<Arc<dyn CoreTransport>, CoreError> {
        self.state
            .lock()
            .unwrap()
            .transports
            .get(machine_id)
            .cloned()
            .ok_or_else(|| CoreError::Offline(machine_id.to_owned()))
    }

    /// herdr-core starts programs in `cwd` as given, so `~` must become the remote home first.
    pub(super) async fn resolve_remote_folder(
        &self,
        machine_id: &str,
        folder: &str,
    ) -> Result<String, CoreError> {
        let trimmed = folder.trim();
        if trimmed != "~" && !trimmed.starts_with("~/") {
            return Ok(folder.to_owned());
        }
        let transport = self.transport_for(machine_id)?;
        expand_remote_tilde(&self.scheduler_for(machine_id), transport.as_ref(), trimmed).await
    }

    pub(super) fn scheduler_for(&self, machine_id: &str) -> RemoteOpScheduler {
        self.state
            .lock()
            .unwrap()
            .schedulers
            .entry(machine_id.to_owned())
            .or_default()
            .clone()
    }

    /// Mutates `AppModel` and bumps the affected machine's local doc generation in the same lock.
    pub(super) fn mutate_machine_doc<T, F>(&self, mutate: F) -> Result<(String, T), CoreError>
    where
        F: FnOnce(&mut AppModel) -> Result<(String, T), CoreError>,
    {
        let mut guard = self.state.lock().unwrap();
        let res = mutate(&mut guard.model)?;
        guard.doc_sync_mut(&res.0).mark_local_mutation();
        Ok(res)
    }

    pub(super) async fn flush_machine_doc(&self, machine_id: &str) -> Result<(), CoreError> {
        let gate = {
            let mut guard = self.state.lock().unwrap();
            if !guard.transports.contains_key(machine_id) {
                return Err(CoreError::Offline(machine_id.to_owned()));
            }
            guard.doc_sync_mut(machine_id).flush_gate()
        };
        // Serialize per-machine CAS flushes before capturing so older retries cannot overwrite newer edits.
        let _flush_guard = gate.lock().await;
        let transport = self.transport_for(machine_id)?;
        let desired = self
            .state
            .lock()
            .unwrap()
            .model
            .capture_machine_doc(machine_id);
        let (_, new_version) = sync_machine_doc_cas(transport.as_ref(), None, 5, |doc| {
            doc.spaces = desired.spaces.clone();
            CasDecision::Commit
        })
        .await?;
        let mut guard = self.state.lock().unwrap();
        if guard
            .transports
            .get(machine_id)
            .is_some_and(|t| Arc::ptr_eq(t, &transport))
        {
            guard.doc_sync_mut(machine_id).record_flushed(new_version);
        }
        Ok(())
    }

    pub(super) fn persist_client_view(&self) -> Result<(), CoreError> {
        let now_ms = self.clock.now_ms();
        let view = {
            let guard = self.state.lock().unwrap();
            let active_space = guard.model.active_space();
            ClientViewRecord {
                active_machine_id: active_space.map(|s| s.machine_id.clone()),
                active_space_id: active_space.map(|s| s.id.clone()),
                active_tab_id: guard.model.active_tab().map(|t| t.id.clone()),
                active_pane_id: guard.model.focused_pane(),
                inbox_sort_mode: guard.inbox_sort_mode,
                idle_collapsed: guard.idle_collapsed,
                settled_tabs: guard.model.settled_tabs_map(),
                recent_json: serde_json::to_string(guard.model.recent())?,
                updated_ms: now_ms,
            }
        };
        self.store.save_client_view(&view)
    }

    // ---- Lifecycle Commands (pure state transitions; side effects executed solely by `execute_lifecycle_actions`) ----

    pub(crate) fn lifecycle_state(&self) -> AppLifecycleState {
        self.state.lock().unwrap().lifecycle.lifecycle_state()
    }

    pub(crate) fn collect_parallel_reconnect_targets(&self) -> Vec<String> {
        self.state
            .lock()
            .unwrap()
            .lifecycle
            .collect_parallel_reconnect_targets()
    }

    pub(crate) fn on_enter_background(&self) -> Vec<LifecycleAction> {
        let actions = {
            let mut guard = self.state.lock().unwrap();
            guard.pending_seen_dwell = None;
            guard.model.set_app_foreground(false);
            guard.lifecycle.on_enter_background()
        };
        self.notify_snapshot();
        actions
    }

    pub(crate) fn on_enter_suspended(&self) -> Vec<LifecycleAction> {
        let actions = {
            let mut guard = self.state.lock().unwrap();
            guard.pending_seen_dwell = None;
            guard.model.set_app_foreground(false);
            guard.lifecycle.on_enter_suspended()
        };
        self.notify_snapshot();
        actions
    }

    pub(crate) fn on_enter_foreground(&self) -> Vec<LifecycleAction> {
        let actions = {
            let mut guard = self.state.lock().unwrap();
            guard.model.set_app_foreground(true);
            guard.lifecycle.on_enter_foreground()
        };
        self.notify_snapshot();
        actions
    }

    pub(crate) fn on_network_changed(&self) -> Vec<LifecycleAction> {
        self.state.lock().unwrap().lifecycle.on_network_changed()
    }

    #[allow(dead_code)]
    pub(crate) fn resume_after_auth(&self, machine_id: &str) -> Vec<LifecycleAction> {
        let actions = self
            .state
            .lock()
            .unwrap()
            .lifecycle
            .resume_after_auth(machine_id);
        self.notify_snapshot();
        actions
    }

    /// Advances background grace / heartbeat / backoff timers and returns resulting actions.
    pub(crate) async fn tick_lifecycle(&self) -> Vec<LifecycleAction> {
        let _ = self.flush_pending_seen_dwell().await;
        let actions = self.state.lock().unwrap().lifecycle.tick();
        if !actions.is_empty() {
            self.notify_snapshot();
        }
        actions
    }
}

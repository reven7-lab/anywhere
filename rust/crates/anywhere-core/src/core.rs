//! High-level `AnywhereCore` facade unifying `AppModel`, `LocalStore`, `TerminalManager`,
//! `MachineConnectionManager`, `RemoteOpScheduler`, and `DemoTransport` for `anywhere-ffi`.

use crate::clock::{Clock, SystemClock};
use crate::demo::{DEMO_MACHINE_ID, DemoTransport};
use crate::error::CoreError;
use crate::lifecycle::{
    AppLifecycleState, CoreRegistration, LifecycleAction, MachineConnectionManager,
    MachineConnectionState, MachineConnectionStatus,
};
use crate::model::{
    AlertEvent, AppModel, InboxProjection, KeepPlacement, LayoutAxis, PaneEdge, RecentEntry,
    ReopenedTab, SpaceColor, list_panes, sync_machine_doc_cas, terminal_of_node,
};
use crate::remote_ops::{
    CommitResult, DirectoryListing, DiscoveredMachine, FileDiff, FilePreview, HostReadinessIssue,
    KnownAgentsBundle, RemoteOpScheduler, RepoStatus, WorktreeInfo, WorktreeOpenTarget,
    WorktreeRemovalCheck, check_host_readiness, discover_machines, file_diff, git_commit,
    list_directory, preview_file, probe_known_agents, read_cached_known_agents_swr, repo_status,
    worktree_inspect_removal, worktree_list, worktree_new, worktree_open_target,
};
use crate::store::{
    ClientViewRecord, InboxSortMode, JumpHostRecord, LocalStore, SshCredentialMetaRecord,
    SshProfileRecord, UserPreferences,
};
use crate::terminal::{AttachMode, TerminalFrameOutput, TerminalKey, TerminalManager};
use crate::transport::{CoreTransport, fresh_random_id};
use anywhere_protocol::{
    CasDecision, Document, EventKind, EventNotification, EventsSubscribeParams, HERDR_APP_DOC,
    InterruptResult, KeysResult, LayoutNode, PutResult, SendResult, TerminalRunParams,
    initial_agent_labels, local, placement_labels, qualify,
};
use anywhere_vt::{
    KeyInput, KittyImageFrame, LinkHit, ScrollViewport, SearchState, SelectionAdjust,
    TerminalFrameDelta, TerminalTheme, ViewportPos,
};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashMap};
use std::path::Path;
use std::sync::{Arc, Mutex};
use tokio::sync::{Mutex as AsyncMutex, broadcast};
use tokio::task::JoinHandle;

/// Pane projection inside a `TabSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PaneSnapshot {
    pub id: String,
    pub terminal_addr: Option<String>,
    pub qualified_terminal: Option<String>,
    pub name: Option<String>,
    pub status: Option<String>,
    pub focused: bool,
}

/// Tab projection inside a `SpaceSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TabSnapshot {
    pub id: String,
    pub name: String,
    pub named: bool,
    pub active: bool,
    pub settled: bool,
    pub zoomed_pane: Option<String>,
    pub focused_pane: Option<String>,
    pub status: Option<String>,
    pub panes: Vec<PaneSnapshot>,
    pub root: LayoutNode,
}

/// Space projection inside `AppSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SpaceSnapshot {
    pub id: String,
    pub machine_id: String,
    pub name: String,
    pub named: bool,
    pub folder: String,
    pub color: SpaceColor,
    pub emoji: Option<String>,
    pub worktree_parent_id: Option<String>,
    pub git_branch: Option<String>,
    pub git_ahead: usize,
    pub git_behind: usize,
    pub git_dirty_count: usize,
    pub active: bool,
    pub active_tab: Option<String>,
    pub tabs: Vec<TabSnapshot>,
}

/// Typed, FFI-ready snapshot of the entire client state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AppSnapshot {
    pub lifecycle: AppLifecycleState,
    pub demo_mode: bool,
    pub idle_collapsed: bool,
    pub machines: Vec<MachineConnectionStatus>,
    pub spaces: Vec<SpaceSnapshot>,
    pub inbox: InboxProjection,
    pub inbox_priority: InboxProjection,
    pub inbox_by_space: InboxProjection,
    pub active_space_id: Option<String>,
    pub active_tab_id: Option<String>,
    pub focused_pane_id: Option<String>,
    pub focused_terminal: Option<String>,
    pub peeking_terminal: Option<String>,
    pub recent: Vec<RecentEntry>,
    pub preferences: UserPreferences,
}

#[derive(Debug, Clone, Default)]
struct CachedRepoGit {
    branch: Option<String>,
    ahead: usize,
    behind: usize,
    dirty_count: usize,
}

/// Push event broadcast to subscribers (UI / FFI streams).
#[derive(Debug, Clone)]
pub enum CoreUpdateEvent {
    SnapshotChanged,
    Alert(AlertEvent),
    TerminalFrame(TerminalFrameOutput),
    MachineStateChanged {
        machine_id: String,
        state: MachineConnectionState,
    },
    LifecycleActions(Vec<LifecycleAction>),
}

/// Minimum focus dwell before automatically marking a newly focused terminal as seen.
pub const FOCUS_SEEN_DEBOUNCE_MS: u64 = 300;

#[derive(Debug, Clone)]
struct PendingSeenDwell {
    qualified_addr: String,
    focused_at_ms: u64,
}

struct SharedState {
    model: AppModel,
    lifecycle: MachineConnectionManager,
    inbox_sort_mode: InboxSortMode,
    idle_collapsed: bool,
    preferences: UserPreferences,
    transports: HashMap<String, Arc<dyn CoreTransport>>,
    schedulers: HashMap<String, RemoteOpScheduler>,
    event_tasks: HashMap<String, JoinHandle<()>>,
    repo_git_cache: HashMap<(String, String), CachedRepoGit>,
    pending_seen_dwell: Option<PendingSeenDwell>,
}

/// Unified client core facade combining model, persistence, terminal manager, lifecycle, and remote ops.
pub struct AnywhereCore {
    clock: Arc<dyn Clock>,
    store: Arc<LocalStore>,
    state: Arc<Mutex<SharedState>>,
    terminals: Arc<AsyncMutex<TerminalManager>>,
    updates_tx: broadcast::Sender<CoreUpdateEvent>,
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
        let prefs = store.load_preferences()?;
        let view = store.load_client_view()?;
        let mut model = AppModel::new(Arc::clone(&clock));
        if let Ok(recent) = serde_json::from_str::<Vec<RecentEntry>>(&view.recent_json) {
            model.set_recent(recent);
        }
        let mut lifecycle = MachineConnectionManager::new(Arc::clone(&clock));
        for profile in store.list_ssh_profiles()? {
            lifecycle.register_machine(&profile.id, true, profile.enabled);
        }

        let (updates_tx, _) = broadcast::channel(256);
        Ok(Self {
            clock,
            store: Arc::new(store),
            state: Arc::new(Mutex::new(SharedState {
                model,
                lifecycle,
                inbox_sort_mode: view.inbox_sort_mode,
                idle_collapsed: view.idle_collapsed,
                preferences: prefs,
                transports: HashMap::new(),
                schedulers: HashMap::new(),
                event_tasks: HashMap::new(),
                repo_git_cache: HashMap::new(),
                pending_seen_dwell: None,
            })),
            terminals: Arc::new(AsyncMutex::new(TerminalManager::default())),
            updates_tx,
        })
    }

    pub fn subscribe_updates(&self) -> broadcast::Receiver<CoreUpdateEvent> {
        self.updates_tx.subscribe()
    }

    pub fn store(&self) -> &LocalStore {
        &self.store
    }

    pub fn store_arc(&self) -> Arc<LocalStore> {
        Arc::clone(&self.store)
    }

    /// Builds a complete typed `AppSnapshot` ready for Flutter / FRB v2 rendering.
    pub fn snapshot(&self) -> AppSnapshot {
        let guard = self.state.lock().unwrap();
        let m = &guard.model;
        let active_space_id = m.active_space().map(|s| s.id.clone());
        let active_tab_id = m.active_tab().map(|t| t.id.clone());
        let focused_pane_id = m.focused_pane();
        let focused_terminal = m.focused_terminal();
        let peeking_terminal = m.peeking_terminal().map(str::to_owned);

        let spaces = m
            .spaces()
            .iter()
            .map(|s| {
                let active_tid = s.active_tab().map(|t| t.id.clone());
                let tabs = s
                    .tabs
                    .iter()
                    .map(|t| {
                        let fpane = t.focused_pane();
                        let panes = list_panes(&t.root)
                            .into_iter()
                            .map(|node| {
                                let qaddr = terminal_of_node(node).map(str::to_owned);
                                let local_addr = qaddr
                                    .as_deref()
                                    .map(|q| local(q, Some(&s.machine_id)).to_owned());
                                let status = qaddr
                                    .as_deref()
                                    .and_then(|q| m.agent_effective_status(q))
                                    .map(str::to_owned);
                                let name = node
                                    .rest
                                    .get("name")
                                    .and_then(|v| v.as_str())
                                    .map(str::to_owned);
                                PaneSnapshot {
                                    id: node.id.clone(),
                                    terminal_addr: local_addr,
                                    qualified_terminal: qaddr,
                                    name,
                                    status,
                                    focused: fpane.as_deref() == Some(node.id.as_str()),
                                }
                            })
                            .collect();
                        TabSnapshot {
                            id: t.id.clone(),
                            name: AppModel::tab_display_name(s, t),
                            named: !t.name.is_empty(),
                            active: active_tid.as_deref() == Some(t.id.as_str()),
                            settled: t.settled.is_some(),
                            zoomed_pane: t.zoomed.clone(),
                            focused_pane: fpane,
                            status: m.tab_rollup_status(t).map(str::to_owned),
                            panes,
                            root: t.root.clone(),
                        }
                    })
                    .collect();

                let git = guard
                    .repo_git_cache
                    .get(&(s.machine_id.clone(), s.folder.trim_end_matches('/').to_owned()));
                SpaceSnapshot {
                    id: s.id.clone(),
                    machine_id: s.machine_id.clone(),
                    name: m.space_display_name(s),
                    named: !s.name.is_empty(),
                    folder: s.folder.clone(),
                    color: s.color(),
                    emoji: s.emoji(),
                    worktree_parent_id: s.worktree_parent_id(),
                    git_branch: git.and_then(|g| g.branch.clone()),
                    git_ahead: git.map(|g| g.ahead).unwrap_or(0),
                    git_behind: git.map(|g| g.behind).unwrap_or(0),
                    git_dirty_count: git.map(|g| g.dirty_count).unwrap_or(0),
                    active: active_space_id.as_deref() == Some(s.id.as_str()),
                    active_tab: active_tid,
                    tabs,
                }
            })
            .collect();

        let inbox_priority = m.project_inbox(InboxSortMode::Priority);
        let inbox_by_space = m.project_inbox(InboxSortMode::GroupedBySpace);
        let inbox = match guard.inbox_sort_mode {
            InboxSortMode::Priority => inbox_priority.clone(),
            InboxSortMode::GroupedBySpace => inbox_by_space.clone(),
        };

        AppSnapshot {
            lifecycle: guard.lifecycle.lifecycle_state(),
            demo_mode: guard.preferences.demo_mode,
            idle_collapsed: guard.idle_collapsed,
            machines: guard.lifecycle.statuses(),
            spaces,
            inbox,
            inbox_priority,
            inbox_by_space,
            active_space_id,
            active_tab_id,
            focused_pane_id,
            focused_terminal,
            peeking_terminal,
            recent: m.recent().to_vec(),
            preferences: guard.preferences.clone(),
        }
    }

    /// Resolves the `(space_id, tab_id)` containing `qualified_terminal`, if any.
    pub fn resolve_terminal_location(
        &self,
        qualified_terminal: &str,
    ) -> (Option<String>, Option<String>) {
        let guard = self.state.lock().unwrap();
        let Some(pane_id) = guard.model.pane_of(qualified_terminal) else {
            return (None, None);
        };
        let space_id = guard.model.space_of(&pane_id).map(|s| s.id.clone());
        let tab_id = guard.model.tab_of(&pane_id).map(|t| t.id.clone());
        (space_id, tab_id)
    }

    pub fn transition_machine(&self, machine_id: &str, state: MachineConnectionState) {
        {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.transition(machine_id, state);
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::MachineStateChanged {
            machine_id: machine_id.to_owned(),
            state,
        });
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
    }

    pub fn record_connect_error(&self, machine_id: &str, err: &anywhere_ssh::SshError) {
        let new_state = {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.handle_connect_error(machine_id, err);
            guard
                .lifecycle
                .state(machine_id)
                .unwrap_or(MachineConnectionState::Disconnected)
        };
        let _ = self.updates_tx.send(CoreUpdateEvent::MachineStateChanged {
            machine_id: machine_id.to_owned(),
            state: new_state,
        });
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
    }

    pub async fn send_heartbeat_probe(&self, machine_id: &str) -> Result<(), CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.server_status().await?;
        self.state.lock().unwrap().lifecycle.record_inbound(machine_id);
        Ok(())
    }

    // ---- Transport Registration & Demo Mode ----

    /// Attaches a connected `CoreTransport` (real Protocol, Demo, or Fake), performs `core.id`
    /// deduplication, fetches `doc("herdr-app")`, subscribes to `events.subscribe`, and starts streaming.
    pub async fn attach_transport(
        &self,
        machine_id: &str,
        transport: Arc<dyn CoreTransport>,
        is_direct: bool,
    ) -> Result<CoreRegistration, CoreError> {
        let core_id = transport.hello().core.id.clone();

        let registration = {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.register_machine(machine_id, is_direct, true);
            guard.lifecycle.mark_connected(machine_id, &core_id)
        };

        match &registration {
            CoreRegistration::DuplicateOf { .. } => return Ok(registration),
            CoreRegistration::PromotedOverHub { replaced_hub_id } => {
                self.detach_machine_internal(replaced_hub_id);
            }
            CoreRegistration::Accepted => {}
        }

        // Load remote `doc("herdr-app")` and open unfiltered event subscription
        // so both terminal snapshots/events and document updates arrive.
        let doc_res = transport.doc_get(HERDR_APP_DOC, None).await?;
        let doc = Document::parse_value(&doc_res.value)?;
        let mut events = transport
            .open_events(EventsSubscribeParams::default())
            .await?;
        let initial_terminals = events
            .take_snapshot()
            .map(|s| s.terminals)
            .unwrap_or_default();

        // Apply loaded document, persisted settled tabs, initial terminal snapshot, and reconcile.
        let settled_saved = self
            .store
            .load_client_view()
            .map(|v| v.settled_tabs)
            .unwrap_or_default();
        {
            let mut guard = self.state.lock().unwrap();
            if let Some(old_task) = guard.event_tasks.remove(machine_id) {
                old_task.abort();
            }
            guard
                .transports
                .insert(machine_id.to_owned(), Arc::clone(&transport));
            guard
                .schedulers
                .entry(machine_id.to_owned())
                .or_default();
            guard.model.replace_machine_doc(machine_id, &doc);
            guard.model.apply_settled_tabs(&settled_saved);
            guard
                .model
                .apply_terminal_snapshot(machine_id, initial_terminals);
            guard.model.reconcile_machine(machine_id, true);
        }

        // Spawn background event stream pump for this machine.
        let state_arc = Arc::clone(&self.state);
        let updates_tx = self.updates_tx.clone();
        let mid = machine_id.to_owned();
        let transport_for_doc = Arc::clone(&transport);
        let task = tokio::spawn(async move {
            while let Some(item) = events.next().await {
                match item {
                    Ok(notif) => {
                        let is_doc_dirty = match &notif {
                            EventNotification::Missed { .. } => true,
                            EventNotification::Event(ev) => {
                                matches!(&ev.kind, EventKind::Doc { name, .. } if name == HERDR_APP_DOC)
                            }
                            EventNotification::Heartbeat { .. } => false,
                        };
                        let alerts = {
                            let mut guard = state_arc.lock().unwrap();
                            guard.lifecycle.record_inbound(&mid);
                            let alerts = guard.model.apply_event_notification(&mid, notif);
                            guard.model.reconcile_machine(&mid, true);
                            alerts
                        };
                        if is_doc_dirty
                            && let Ok(fresh) = transport_for_doc.doc_get(HERDR_APP_DOC, None).await
                            && let Ok(parsed) = Document::parse_value(&fresh.value)
                        {
                            let mut guard = state_arc.lock().unwrap();
                            guard.model.replace_machine_doc(&mid, &parsed);
                        }
                        for alert in alerts {
                            let _ = updates_tx.send(CoreUpdateEvent::Alert(alert));
                        }
                        let _ = updates_tx.send(CoreUpdateEvent::SnapshotChanged);
                    }
                    Err(_) => break,
                }
            }
        });

        {
            let mut guard = self.state.lock().unwrap();
            guard.event_tasks.insert(machine_id.to_owned(), task);
        }

        let _ = self.updates_tx.send(CoreUpdateEvent::MachineStateChanged {
            machine_id: machine_id.to_owned(),
            state: MachineConnectionState::Connected,
        });
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(registration)
    }

    pub fn disconnect_machine(&self, machine_id: &str, rebuilt: bool) {
        self.detach_machine_internal(machine_id);
        let mut guard = self.state.lock().unwrap();
        if rebuilt {
            guard.lifecycle.mark_rebuilt_disconnect(machine_id);
        } else {
            guard
                .lifecycle
                .transition(machine_id, MachineConnectionState::Disconnected);
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::MachineStateChanged {
            machine_id: machine_id.to_owned(),
            state: MachineConnectionState::Disconnected,
        });
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
    }

    fn detach_machine_internal(&self, machine_id: &str) {
        let mut guard = self.state.lock().unwrap();
        if let Some(task) = guard.event_tasks.remove(machine_id) {
            task.abort();
        }
        guard.transports.remove(machine_id);
    }

    /// Enables offline Demo Mode by attaching `DemoTransport` through the exact same transport path.
    pub async fn enable_demo_mode(&self) -> Result<(), CoreError> {
        let demo = Arc::new(DemoTransport::new());
        self.attach_transport(DEMO_MACHINE_ID, demo, true).await?;
        let now_ms = self.clock.now_ms();
        let prefs = {
            let mut guard = self.state.lock().unwrap();
            guard.preferences.demo_mode = true;
            guard.preferences.clone()
        };
        self.store.save_preferences(&prefs, now_ms)?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    /// Disables offline Demo Mode and removes Demo workspace state.
    pub async fn disable_demo_mode(&self) -> Result<(), CoreError> {
        self.detach_machine_internal(DEMO_MACHINE_ID);
        self.terminals.lock().await.detach_all_streams();
        let now_ms = self.clock.now_ms();
        let prefs = {
            let mut guard = self.state.lock().unwrap();
            guard.model.remove_machine_state(DEMO_MACHINE_ID);
            guard.lifecycle.unregister_machine(DEMO_MACHINE_ID);
            guard.preferences.demo_mode = false;
            guard.preferences.clone()
        };
        self.store.save_preferences(&prefs, now_ms)?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    fn transport_for(&self, machine_id: &str) -> Result<Arc<dyn CoreTransport>, CoreError> {
        self.state
            .lock()
            .unwrap()
            .transports
            .get(machine_id)
            .cloned()
            .ok_or_else(|| CoreError::Offline(machine_id.to_owned()))
    }

    fn scheduler_for(&self, machine_id: &str) -> RemoteOpScheduler {
        self.state
            .lock()
            .unwrap()
            .schedulers
            .entry(machine_id.to_owned())
            .or_default()
            .clone()
    }

    async fn flush_machine_doc(&self, machine_id: &str) -> Result<(), CoreError> {
        let transport = self.transport_for(machine_id)?;
        let desired = {
            let guard = self.state.lock().unwrap();
            guard.model.capture_machine_doc(machine_id)
        };
        sync_machine_doc_cas(transport.as_ref(), None, 5, |doc| {
            doc.spaces = desired.spaces.clone();
            CasDecision::Commit
        })
        .await?;
        Ok(())
    }

    fn persist_client_view(&self) -> Result<(), CoreError> {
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

    // ---- Space / Tab / Pane / Sub-agent / Attention Commands ----

    #[allow(clippy::too_many_arguments)]
    pub async fn create_space(
        &self,
        machine_id: &str,
        name: &str,
        folder: &str,
        argv: Vec<String>,
        color: SpaceColor,
        emoji: Option<String>,
        worktree_parent_id: Option<&str>,
    ) -> Result<String, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let local_space_id = fresh_random_id("s");
        let local_tab_id = fresh_random_id("tb");
        let local_pane_id = fresh_random_id("p");
        let space_id = qualify(&local_space_id, Some(machine_id));
        let tab_id = qualify(&local_tab_id, Some(machine_id));
        let pane_id = qualify(&local_pane_id, Some(machine_id));

        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder.to_owned()),
                labels: initial_agent_labels(Some(&local_space_id), Some(&local_tab_id)),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(machine_id));

        {
            let mut guard = self.state.lock().unwrap();
            guard.model.mark_just_born(&qaddr);
            if let Some(existing) = guard.model.space_mut(&space_id) {
                if !name.trim().is_empty() {
                    existing.name = name.trim().to_owned();
                }
                if !folder.is_empty() {
                    existing.folder = folder.to_owned();
                }
                guard.model.select_space(&space_id);
            } else {
                guard.model.create_space(
                    machine_id,
                    Some(space_id.clone()),
                    name,
                    folder,
                    &tab_id,
                    "",
                    &pane_id,
                    &qaddr,
                );
            }
            let _ = guard.model.set_space_appearance(&space_id, color, emoji);
            let _ = guard
                .model
                .set_space_worktree_parent(&space_id, worktree_parent_id);
        }
        self.flush_machine_doc(machine_id).await?;
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(space_id)
    }

    pub async fn rename_space(&self, space_id: &str, new_name: &str) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.rename_space(space_id, new_name)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn set_space_appearance(
        &self,
        space_id: &str,
        color: SpaceColor,
        emoji: Option<String>,
    ) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.set_space_appearance(space_id, color, emoji)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn reorder_space(
        &self,
        space_id: &str,
        index_1_based: usize,
    ) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.reorder_space(space_id, index_1_based);
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn delete_space(&self, space_id: &str) -> Result<(), CoreError> {
        let (machine_id, addrs) = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            let addrs = guard.model.delete_space(space_id)?;
            (mid, addrs)
        };
        if let Ok(transport) = self.transport_for(&machine_id) {
            for qaddr in addrs {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn create_tab(
        &self,
        space_id: &str,
        name: &str,
        argv: Vec<String>,
    ) -> Result<String, CoreError> {
        let (machine_id, folder) = {
            let guard = self.state.lock().unwrap();
            let sp = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?;
            (sp.machine_id.clone(), sp.folder.clone())
        };
        let transport = self.transport_for(&machine_id)?;
        let local_space = local(space_id, Some(&machine_id));
        let local_tab = fresh_random_id("tb");
        let tab_id = qualify(&local_tab, Some(&machine_id));
        let pane_id = qualify(&fresh_random_id("p"), Some(&machine_id));

        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder),
                labels: initial_agent_labels(Some(local_space), Some(&local_tab)),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&machine_id));

        {
            let mut guard = self.state.lock().unwrap();
            guard.model.mark_just_born(&qaddr);
            if guard.model.tab(&tab_id).is_some() {
                if !name.trim().is_empty() {
                    let _ = guard.model.rename_tab(&tab_id, name);
                }
                guard.model.select_tab(&tab_id);
            } else {
                guard
                    .model
                    .create_tab(space_id, Some(tab_id.clone()), name, &pane_id, &qaddr)?;
            }
        }
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(tab_id)
    }

    pub async fn rename_tab(&self, tab_id: &str, new_name: &str) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.rename_tab(tab_id, new_name)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn move_tab(&self, tab_id: &str, index_1_based: usize) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.move_tab(tab_id, index_1_based);
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn close_tab(&self, tab_id: &str) -> Result<(), CoreError> {
        let (machine_id, addrs) = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            let (addrs, _) = guard.model.close_tab(tab_id)?;
            (mid, addrs)
        };
        if let Ok(transport) = self.transport_for(&machine_id) {
            for qaddr in addrs {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn reopen_recent(&self) -> Result<ReopenedTab, CoreError> {
        let peek_entry = {
            let guard = self.state.lock().unwrap();
            guard
                .model
                .recent()
                .first()
                .cloned()
                .ok_or_else(|| CoreError::InvalidOperation("no recently closed tabs".into()))?
        };
        let transport = self.transport_for(&peek_entry.machine_id)?;
        let run = transport
            .terminal_run(&TerminalRunParams {
                cwd: Some(peek_entry.folder.clone()),
                labels: initial_agent_labels(
                    Some(local(&peek_entry.space_id, Some(&peek_entry.machine_id))),
                    None,
                ),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&peek_entry.machine_id));
        let reopened = {
            let mut guard = self.state.lock().unwrap();
            guard.model.mark_just_born(&qaddr);
            guard.model.reopen_recent(&qaddr)?
        };
        self.flush_machine_doc(&reopened.machine_id).await?;
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(reopened)
    }

    pub fn select_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.select_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        ok
    }

    pub fn settle_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.settle_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        ok
    }

    pub fn unsettle_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.unsettle_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        ok
    }

    pub async fn split_pane(
        &self,
        target_pane_id: &str,
        axis: LayoutAxis,
        argv: Vec<String>,
    ) -> Result<String, CoreError> {
        let (machine_id, space_id, tab_id, folder) = {
            let guard = self.state.lock().unwrap();
            let sp = guard
                .model
                .space_of(target_pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?;
            let tb = guard
                .model
                .tab_of(target_pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?;
            (
                sp.machine_id.clone(),
                sp.id.clone(),
                tb.id.clone(),
                sp.folder.clone(),
            )
        };
        let transport = self.transport_for(&machine_id)?;
        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder),
                labels: initial_agent_labels(
                    Some(local(&space_id, Some(&machine_id))),
                    Some(local(&tab_id, Some(&machine_id))),
                ),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&machine_id));
        let pane_id = {
            let mut guard = self.state.lock().unwrap();
            guard.model.mark_just_born(&qaddr);
            if let Some(existing_id) = guard.model.pane_of(&qaddr) {
                let _ = guard.model.focus_pane(&existing_id);
                existing_id
            } else {
                guard.model.split_pane(target_pane_id, axis, None, &qaddr)?
            }
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(pane_id)
    }

    pub async fn swap_panes(&self, pane_a: &str, pane_b: &str) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(pane_a)
                .ok_or_else(|| CoreError::PaneNotFound(pane_a.to_owned()))?
                .machine_id
                .clone();
            guard.model.swap_panes(pane_a, pane_b)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn move_pane(
        &self,
        source: &str,
        target: &str,
        edge: Option<PaneEdge>,
    ) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(source)
                .ok_or_else(|| CoreError::PaneNotFound(source.to_owned()))?
                .machine_id
                .clone();
            guard.model.move_pane(source, target, edge)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn rename_pane(&self, pane_id: &str, name: &str) -> Result<(), CoreError> {
        let machine_id = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?
                .machine_id
                .clone();
            guard.model.rename_pane(pane_id, name)?;
            mid
        };
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn close_pane(&self, pane_id: &str) -> Result<(), CoreError> {
        let (machine_id, addr) = {
            let mut guard = self.state.lock().unwrap();
            let mid = guard
                .model
                .space_of(pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?
                .machine_id
                .clone();
            let (addr, _, _) = guard.model.close_pane(pane_id)?;
            (mid, addr)
        };
        if let Ok(transport) = self.transport_for(&machine_id) {
            if let Some(qaddr) = addr {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn focus_pane(&self, pane_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.focus_pane(pane_id);
        if ok {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        ok
    }

    pub fn peek_sub_agent(&self, qualified_addr: &str) -> Result<(), CoreError> {
        self.state
            .lock()
            .unwrap()
            .model
            .peek_sub_agent(qualified_addr)?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn clear_peek(&self) {
        self.state.lock().unwrap().model.clear_peek();
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
    }

    /// Promotes a Sub-agent into a full Tab or split Pane, updating `terminal.label`, `terminal.keep`, and `doc("herdr-app")`.
    pub async fn keep_sub_agent(
        &self,
        qualified_addr: &str,
        placement: KeepPlacement,
    ) -> Result<String, CoreError> {
        let (machine_id, pane_id, space_id, tab_id) = {
            let mut guard = self.state.lock().unwrap();
            let pane_id = guard.model.keep_sub_agent(qualified_addr, placement)?;
            let sp = guard
                .model
                .space_of(&pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.clone()))?;
            let tb = guard
                .model
                .tab_of(&pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.clone()))?;
            (sp.machine_id.clone(), pane_id, sp.id.clone(), tb.id.clone())
        };
        let transport = self.transport_for(&machine_id)?;
        let raw_addr = local(qualified_addr, Some(&machine_id));
        let labels = placement_labels(
            Some(local(&space_id, Some(&machine_id))),
            Some(local(&tab_id, Some(&machine_id))),
        );
        transport.terminal_label(raw_addr, labels).await?;
        transport.terminal_keep(raw_addr, true).await?;
        self.flush_machine_doc(&machine_id).await?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(pane_id)
    }

    /// Parks a Sub-agent (clears placement labels & keep=false, detaches pane without killing terminal).
    pub async fn park_sub_agent(&self, qualified_addr: &str) -> Result<bool, CoreError> {
        let machine_id = qualified_addr
            .split_once('/')
            .map(|(m, _)| m.to_owned())
            .ok_or_else(|| CoreError::InvalidOperation("missing machine prefix".into()))?;
        let transport = self.transport_for(&machine_id)?;
        let raw_addr = local(qualified_addr, Some(&machine_id));
        let clear = BTreeMap::from([
            ("herdr.space".to_owned(), String::new()),
            ("herdr.tab".to_owned(), String::new()),
        ]);
        transport.terminal_label(raw_addr, clear).await?;
        transport.terminal_keep(raw_addr, false).await?;
        let parked = self
            .state
            .lock()
            .unwrap()
            .model
            .park_sub_agent(qualified_addr)?;
        if parked {
            self.flush_machine_doc(&machine_id).await?;
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(parked)
    }

    pub async fn mark_terminal_seen(&self, qualified_addr: &str) -> Result<(), CoreError> {
        let patch = {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qualified_addr)
            {
                guard.pending_seen_dwell = None;
            }
            guard.model.mark_terminal_seen(qualified_addr)
        };
        if let Some(labels) = patch
            && let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, labels).await?;
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub async fn mark_terminal_unread(&self, qualified_addr: &str) -> Result<(), CoreError> {
        let patch = {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qualified_addr)
            {
                guard.pending_seen_dwell = None;
            }
            guard.model.mark_terminal_unread(qualified_addr)
        };
        if let Some(labels) = patch
            && let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, labels).await?;
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    async fn schedule_focus_seen_dwell(&self, qualified_addr: &str) {
        let now_ms = self.clock.now_ms();
        let ready = {
            let mut guard = self.state.lock().unwrap();
            match guard.pending_seen_dwell.as_ref() {
                Some(p) if p.qualified_addr == qualified_addr => {
                    if now_ms.saturating_sub(p.focused_at_ms) >= FOCUS_SEEN_DEBOUNCE_MS {
                        guard.pending_seen_dwell = None;
                        true
                    } else {
                        false
                    }
                }
                _ => {
                    guard.pending_seen_dwell = Some(PendingSeenDwell {
                        qualified_addr: qualified_addr.to_owned(),
                        focused_at_ms: now_ms,
                    });
                    false
                }
            }
        };
        if ready {
            let _ = self.mark_terminal_seen(qualified_addr).await;
        }
    }

    /// Flushes any pending focus dwell whose elapsed time reached `FOCUS_SEEN_DEBOUNCE_MS`.
    pub async fn flush_pending_seen_dwell(&self) -> Result<bool, CoreError> {
        let now_ms = self.clock.now_ms();
        let due_addr = {
            let mut guard = self.state.lock().unwrap();
            if let Some(ref pending) = guard.pending_seen_dwell
                && now_ms.saturating_sub(pending.focused_at_ms) >= FOCUS_SEEN_DEBOUNCE_MS
            {
                guard.pending_seen_dwell.take().map(|p| p.qualified_addr)
            } else {
                None
            }
        };
        if let Some(addr) = due_addr {
            self.mark_terminal_seen(&addr).await?;
            return Ok(true);
        }
        Ok(false)
    }

    pub async fn toggle_pinned(
        &self,
        qualified_addr: &str,
        pinned: bool,
    ) -> Result<(), CoreError> {
        let patch = self
            .state
            .lock()
            .unwrap()
            .model
            .toggle_pinned(qualified_addr, pinned);
        if let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, patch).await?;
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn set_inbox_sort_mode(&self, mode: InboxSortMode) -> Result<(), CoreError> {
        self.state.lock().unwrap().inbox_sort_mode = mode;
        self.persist_client_view()?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn set_idle_collapsed(&self, collapsed: bool) -> Result<(), CoreError> {
        self.state.lock().unwrap().idle_collapsed = collapsed;
        self.persist_client_view()?;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn toggle_settled(&self, tab_id: &str) -> bool {
        let is_settled = self
            .state
            .lock()
            .unwrap()
            .model
            .tab(tab_id)
            .is_some_and(|t| t.settled.is_some());
        if is_settled {
            self.unsettle_tab(tab_id)
        } else {
            self.settle_tab(tab_id)
        }
    }

    pub fn agent_next(&self) -> Option<String> {
        let target = {
            let mut guard = self.state.lock().unwrap();
            let mode = guard.inbox_sort_mode;
            guard.model.agent_next(mode)
        };
        if target.is_some() {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        target
    }

    pub fn agent_prev(&self) -> Option<String> {
        let target = {
            let mut guard = self.state.lock().unwrap();
            let mode = guard.inbox_sort_mode;
            guard.model.agent_prev(mode)
        };
        if target.is_some() {
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        target
    }

    // ---- Terminal & PTY Commands ----

    pub fn terminal_mode(&self, key: &TerminalKey) -> Option<AttachMode> {
        self.terminals
            .try_lock()
            .ok()
            .and_then(|mgr| mgr.session_mode(key))
    }

    pub async fn terminal_show(
        &self,
        key: &TerminalKey,
        viewport_cols: u16,
        viewport_rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let out = {
            let mut mgr = self.terminals.lock().await;
            mgr.show_terminal(transport.as_ref(), key, viewport_cols, viewport_rows)
                .await?
        };
        // Debounce auto-seen on focus switch so rapid pane flipping preserves unread badges.
        self.schedule_focus_seen_dwell(&key.qualified()).await;
        let _ = self
            .updates_tx
            .send(CoreUpdateEvent::TerminalFrame(out.clone()));
        Ok(out)
    }

    pub async fn terminal_attach(
        &self,
        key: &TerminalKey,
        mode: AttachMode,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let out = {
            let mut mgr = self.terminals.lock().await;
            mgr.attach_terminal(transport.as_ref(), key, mode, cols, rows)
                .await?
        };
        self.schedule_focus_seen_dwell(&key.qualified()).await;
        let _ = self
            .updates_tx
            .send(CoreUpdateEvent::TerminalFrame(out.clone()));
        Ok(out)
    }

    pub async fn terminal_detach(&self, key: &TerminalKey) -> bool {
        let qaddr = key.qualified();
        {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qaddr)
            {
                guard.pending_seen_dwell = None;
            }
        }
        self.terminals.lock().await.detach_terminal(key)
    }

    pub async fn terminal_resize(
        &self,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
        cell_width_px: u32,
        cell_height_px: u32,
    ) -> Result<TerminalFrameDelta, CoreError> {
        self.terminals
            .lock()
            .await
            .resize_terminal(key, cols, rows, cell_width_px, cell_height_px)
    }

    pub async fn terminal_paste_text(
        &self,
        key: &TerminalKey,
        text: &str,
    ) -> Result<Vec<u8>, CoreError> {
        self.terminals.lock().await.paste_text(key, text)
    }

    pub async fn terminal_poll_all(&self) -> Result<Vec<TerminalFrameOutput>, CoreError> {
        let _ = self.flush_pending_seen_dwell().await;
        let frames = self.terminals.lock().await.poll_all()?;
        for frame in &frames {
            let _ = self
                .updates_tx
                .send(CoreUpdateEvent::TerminalFrame(frame.clone()));
        }
        Ok(frames)
    }

    pub async fn terminal_tick_kitty_animations(
        &self,
        now_ms: u64,
    ) -> Result<(Option<u64>, Vec<TerminalFrameOutput>), CoreError> {
        let (next_due, frames) = self
            .terminals
            .lock()
            .await
            .tick_kitty_animations(now_ms)?;
        for frame in &frames {
            let _ = self
                .updates_tx
                .send(CoreUpdateEvent::TerminalFrame(frame.clone()));
        }
        Ok((next_due, frames))
    }

    pub async fn terminal_set_fit_phone(
        &self,
        key: &TerminalKey,
        fit_phone: bool,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let mut mgr = self.terminals.lock().await;
        mgr.set_fit_phone(transport.as_ref(), key, fit_phone, cols, rows)
            .await
    }

    pub async fn terminal_attach_thumbnail(
        &self,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let mut mgr = self.terminals.lock().await;
        mgr.attach_thumbnail_preview(transport.as_ref(), key, cols, rows)
            .await
    }

    pub async fn terminal_clear_thumbnails(&self) {
        self.terminals.lock().await.clear_thumbnails();
    }

    pub async fn terminal_poll(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<TerminalFrameOutput>, CoreError> {
        let out = self.terminals.lock().await.poll_session(key)?;
        if let Some(ref frame) = out {
            let _ = self
                .updates_tx
                .send(CoreUpdateEvent::TerminalFrame(frame.clone()));
        }
        Ok(out)
    }

    pub async fn terminal_scroll(
        &self,
        key: &TerminalKey,
        command: ScrollViewport,
    ) -> Result<TerminalFrameDelta, CoreError> {
        self.terminals
            .lock()
            .await
            .scroll_terminal(key, command)
    }

    pub async fn terminal_send_key(
        &self,
        key: &TerminalKey,
        input: &KeyInput,
    ) -> Result<Vec<u8>, CoreError> {
        self.terminals.lock().await.send_direct_key(key, input)
    }

    pub async fn terminal_send_bytes(
        &self,
        key: &TerminalKey,
        bytes: &[u8],
    ) -> Result<(), CoreError> {
        self.terminals.lock().await.send_direct_bytes(key, bytes)
    }

    pub async fn terminal_compose_send(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        text: &str,
    ) -> Result<SendResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let res = transport
            .terminal_send(&anywhere_protocol::TerminalSendParams {
                terminal: terminal_addr.to_owned(),
                text: text.to_owned(),
                force: false,
                only_if: None,
                wait: false,
                timeout: None,
                caller: None,
            })
            .await?;
        let _ = self.store.delete_compose_draft(machine_id, terminal_addr);
        Ok(res)
    }

    pub async fn terminal_send_keys(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        keys: Vec<String>,
    ) -> Result<KeysResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.terminal_keys(terminal_addr, keys).await
    }

    pub async fn terminal_interrupt(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        timeout: Option<f64>,
    ) -> Result<InterruptResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.terminal_interrupt(terminal_addr, timeout).await
    }

    pub async fn terminal_paste_image(
        &self,
        key: &TerminalKey,
        filename: &str,
        bytes: &[u8],
        paste_path: bool,
    ) -> Result<PutResult, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let put_res =
            TerminalManager::upload_image(transport.as_ref(), &key.terminal_addr, filename, bytes)
                .await?;
        if paste_path {
            let pasted_via_stream = {
                let mgr = self.terminals.lock().await;
                mgr.paste_text(key, &put_res.path).is_ok()
            };
            if !pasted_via_stream {
                transport
                    .terminal_send(&anywhere_protocol::TerminalSendParams {
                        terminal: key.terminal_addr.clone(),
                        text: put_res.path.clone(),
                        force: false,
                        only_if: None,
                        wait: false,
                        timeout: None,
                        caller: None,
                    })
                    .await?;
            }
        }
        Ok(put_res)
    }

    pub async fn terminal_kitty_image(
        &self,
        key: &TerminalKey,
        image_id: u32,
    ) -> Result<Option<KittyImageFrame>, CoreError> {
        self.terminals
            .lock()
            .await
            .kitty_image_frame(key, image_id)
    }

    pub async fn terminal_hit_test_link(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<LinkHit>, CoreError> {
        let known: Vec<String> = {
            let guard = self.state.lock().unwrap();
            guard.model.live_terminals().keys().cloned().collect()
        };
        let refs: Vec<&str> = known.iter().map(String::as_str).collect();
        self.terminals
            .lock()
            .await
            .hit_test_link(key, pos, Some(&refs))
    }

    pub async fn terminal_set_theme(&self, theme: TerminalTheme) {
        self.terminals.lock().await.set_theme(theme);
    }

    pub async fn terminal_search_query(
        &self,
        key: &TerminalKey,
        query: Option<&str>,
    ) -> Result<SearchState, CoreError> {
        self.terminals.lock().await.search_set_query(key, query)
    }

    pub async fn terminal_search_step(
        &self,
        key: &TerminalKey,
        next: bool,
    ) -> Result<(SearchState, TerminalFrameDelta), CoreError> {
        self.terminals.lock().await.search_step(key, next)
    }

    pub async fn terminal_select_cells(
        &self,
        key: &TerminalKey,
        start: ViewportPos,
        end: ViewportPos,
        rectangle: bool,
    ) -> Result<Option<String>, CoreError> {
        self.terminals
            .lock()
            .await
            .select_cells(key, start, end, rectangle)
    }

    pub async fn terminal_select_word(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_word(key, pos)
    }

    pub async fn terminal_adjust_selection(
        &self,
        key: &TerminalKey,
        adjustment: SelectionAdjust,
    ) -> Result<Option<String>, CoreError> {
        self.terminals
            .lock()
            .await
            .adjust_selection(key, adjustment)
    }

    pub async fn terminal_select_line(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_line(key, pos)
    }

    pub async fn terminal_select_all(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_all(key)
    }

    pub async fn terminal_selected_text(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.selected_text(key)
    }

    pub async fn terminal_clear_selection(&self, key: &TerminalKey) -> Result<(), CoreError> {
        self.terminals.lock().await.clear_selection(key)
    }

    // ---- Lifecycle Commands ----

    pub fn on_enter_background(&self) -> Vec<LifecycleAction> {
        let actions = {
            let mut guard = self.state.lock().unwrap();
            guard.pending_seen_dwell = None;
            guard.model.set_app_foreground(false);
            guard.lifecycle.on_enter_background()
        };
        if let Ok(mut mgr) = self.terminals.try_lock() {
            mgr.detach_all_streams();
        }
        let _ = self
            .updates_tx
            .send(CoreUpdateEvent::LifecycleActions(actions.clone()));
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        actions
    }

    pub fn on_enter_foreground(&self) -> Vec<LifecycleAction> {
        let actions = {
            let mut guard = self.state.lock().unwrap();
            guard.model.set_app_foreground(true);
            guard.lifecycle.on_enter_foreground()
        };
        let _ = self
            .updates_tx
            .send(CoreUpdateEvent::LifecycleActions(actions.clone()));
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        actions
    }

    pub fn on_network_changed(&self) -> Vec<LifecycleAction> {
        let actions = self.state.lock().unwrap().lifecycle.on_network_changed();
        if !actions.is_empty() {
            let _ = self
                .updates_tx
                .send(CoreUpdateEvent::LifecycleActions(actions.clone()));
        }
        actions
    }

    pub fn resume_after_auth(&self, machine_id: &str) -> Vec<LifecycleAction> {
        let actions = self
            .state
            .lock()
            .unwrap()
            .lifecycle
            .resume_after_auth(machine_id);
        let _ = self
            .updates_tx
            .send(CoreUpdateEvent::LifecycleActions(actions.clone()));
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        actions
    }

    /// Ticks background grace / heartbeat / backoff timers and executes suspension teardown when due.
    pub async fn tick_lifecycle(&self) -> Vec<LifecycleAction> {
        let _ = self.flush_pending_seen_dwell().await;
        let actions = self.state.lock().unwrap().lifecycle.tick();
        for action in &actions {
            if matches!(action, LifecycleAction::CloseAllConnections) {
                self.terminals.lock().await.detach_all_streams();
                let mut guard = self.state.lock().unwrap();
                for (_, task) in guard.event_tasks.drain() {
                    task.abort();
                }
                guard.transports.clear();
            }
        }
        if !actions.is_empty() {
            let _ = self
                .updates_tx
                .send(CoreUpdateEvent::LifecycleActions(actions.clone()));
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }
        actions
    }

    // ---- Remote Operations ----

    pub async fn list_directory(
        &self,
        machine_id: &str,
        root: &str,
        rel_path: &str,
        total_so_far: usize,
    ) -> Result<DirectoryListing, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        list_directory(&sched, transport.as_ref(), root, rel_path, total_so_far).await
    }

    pub async fn preview_file(
        &self,
        machine_id: &str,
        path: &str,
    ) -> Result<FilePreview, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        preview_file(&sched, transport.as_ref(), path).await
    }

    pub async fn repo_status(
        &self,
        machine_id: &str,
        cwd: &str,
    ) -> Result<RepoStatus, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let status = repo_status(&sched, transport.as_ref(), cwd).await?;
        let cached = CachedRepoGit {
            branch: status.branch.clone(),
            ahead: status.ahead,
            behind: status.behind,
            dirty_count: status.dirty_count,
        };
        {
            let mut guard = self.state.lock().unwrap();
            guard
                .repo_git_cache
                .insert((machine_id.to_owned(), cwd.trim_end_matches('/').to_owned()), cached.clone());
            guard.repo_git_cache.insert(
                (machine_id.to_owned(), status.root.trim_end_matches('/').to_owned()),
                cached,
            );
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(status)
    }

    pub async fn file_diff(
        &self,
        machine_id: &str,
        root: &str,
        path: &str,
        is_untracked: bool,
        has_head: bool,
    ) -> Result<FileDiff, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        file_diff(&sched, transport.as_ref(), root, path, is_untracked, has_head).await
    }

    pub async fn git_commit(
        &self,
        machine_id: &str,
        root: &str,
        message: &str,
    ) -> Result<CommitResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        git_commit(&sched, transport.as_ref(), root, message).await
    }

    pub async fn worktree_list(
        &self,
        machine_id: &str,
        folder: &str,
    ) -> Result<Vec<WorktreeInfo>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        worktree_list(&sched, transport.as_ref(), folder).await
    }

    pub async fn worktree_new(
        &self,
        machine_id: &str,
        repo_folder: &str,
        branch: &str,
        base_ref: Option<&str>,
        worktree_root_override: Option<&str>,
    ) -> Result<WorktreeInfo, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let root_dir = worktree_root_override
            .map(str::to_owned)
            .unwrap_or_else(|| {
                self.state
                    .lock()
                    .unwrap()
                    .preferences
                    .default_worktree_dir
                    .clone()
            });
        worktree_new(&sched, transport.as_ref(), repo_folder, branch, base_ref, &root_dir).await
    }

    pub async fn worktree_open(
        &self,
        machine_id: &str,
        worktree_path: &str,
        main_repo_path: Option<&str>,
    ) -> Result<String, CoreError> {
        let target = {
            let guard = self.state.lock().unwrap();
            worktree_open_target(&guard.model, machine_id, worktree_path, main_repo_path)
        };
        match target {
            WorktreeOpenTarget::ExistingSpace(space_id) => {
                self.state.lock().unwrap().model.select_space(&space_id);
                let _ = self.persist_client_view();
                let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
                Ok(space_id)
            }
            WorktreeOpenTarget::NewNestedSpace {
                folder,
                parent_space_id,
            } => {
                self.create_space(
                    machine_id,
                    "",
                    &folder,
                    Vec::new(),
                    SpaceColor::Teal,
                    None,
                    parent_space_id.as_deref(),
                )
                .await
            }
        }
    }

    pub async fn worktree_inspect_removal(
        &self,
        machine_id: &str,
        worktree_path: &str,
    ) -> Result<WorktreeRemovalCheck, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        worktree_inspect_removal(&sched, transport.as_ref(), worktree_path).await
    }

    pub async fn worktree_remove(
        &self,
        machine_id: &str,
        worktree_path: &str,
        force: bool,
    ) -> Result<(), CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let check = worktree_inspect_removal(&sched, transport.as_ref(), worktree_path).await?;
        crate::remote_ops::validate_worktree_removal(&check, force)?;

        // Close any open Space referencing this worktree and drain/prune its terminals before removing the directory.
        let req_norm = worktree_path.trim_end_matches('/');
        let top_norm = check.worktree_top.trim_end_matches('/');
        let (closed_any, doomed_addrs): (bool, Vec<String>) = {
            let mut guard = self.state.lock().unwrap();
            let space_ids: Vec<String> = guard
                .model
                .spaces()
                .iter()
                .filter(|s| {
                    let folder = s.folder.trim_end_matches('/');
                    s.machine_id == machine_id && (folder == req_norm || folder == top_norm)
                })
                .map(|s| s.id.clone())
                .collect();
            let mut addrs = Vec::new();
            let closed = !space_ids.is_empty();
            for space_id in space_ids {
                if let Ok(space_addrs) = guard.model.delete_space(&space_id) {
                    addrs.extend(space_addrs);
                }
            }
            (closed, addrs)
        };

        if closed_any {
            for qaddr in doomed_addrs {
                let raw = local(&qaddr, Some(machine_id));
                let key = TerminalKey::new(machine_id, raw);
                self.terminals.lock().await.detach_terminal(&key);
                let _ = transport.terminal_kill(raw).await;
                let _ = tokio::time::timeout(
                    std::time::Duration::from_secs(2),
                    transport.terminal_wait(&anywhere_protocol::TerminalWaitParams {
                        terminal: Some(raw.to_owned()),
                        timeout: Some(2.0),
                        ..Default::default()
                    }),
                )
                .await;
                let _ = transport.terminal_remove(raw).await;
            }
            let _ = self.flush_machine_doc(machine_id).await;
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        }

        crate::remote_ops::execute_worktree_remove(&sched, transport.as_ref(), &check, force).await
    }

    pub fn read_cached_known_agents(
        &self,
        machine_id: &str,
    ) -> Result<Option<KnownAgentsBundle>, CoreError> {
        read_cached_known_agents_swr(&self.store, self.clock.as_ref(), machine_id)
    }

    pub async fn probe_known_agents(
        &self,
        machine_id: &str,
        force_refresh: bool,
    ) -> Result<KnownAgentsBundle, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        probe_known_agents(
            &sched,
            transport.as_ref(),
            &self.store,
            self.clock.as_ref(),
            machine_id,
            force_refresh,
        )
        .await
    }

    pub async fn discover_machines(
        &self,
        machine_id: &str,
    ) -> Result<Vec<DiscoveredMachine>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        discover_machines(&sched, transport.as_ref()).await
    }

    pub async fn check_host_readiness(
        &self,
        machine_id: &str,
    ) -> Result<Vec<HostReadinessIssue>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        check_host_readiness(&sched, transport.as_ref()).await
    }

    // ---- Drafts, Preferences, Profiles & Config Export/Import ----

    pub fn save_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        text: &str,
    ) -> Result<(), CoreError> {
        self.store
            .save_compose_draft(machine_id, terminal_addr, text, self.clock.now_ms())
    }

    pub fn load_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<Option<String>, CoreError> {
        self.store.load_compose_draft(machine_id, terminal_addr)
    }

    pub fn delete_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<(), CoreError> {
        self.store.delete_compose_draft(machine_id, terminal_addr)
    }

    pub fn preferences(&self) -> UserPreferences {
        self.state.lock().unwrap().preferences.clone()
    }

    pub fn update_preferences(&self, prefs: UserPreferences) -> Result<(), CoreError> {
        self.store.save_preferences(&prefs, self.clock.now_ms())?;
        self.state.lock().unwrap().preferences = prefs;
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn upsert_jump_host(&self, record: &JumpHostRecord) -> Result<(), CoreError> {
        self.store.upsert_jump_host(record)
    }

    pub fn list_jump_hosts(&self) -> Result<Vec<JumpHostRecord>, CoreError> {
        self.store.list_jump_hosts()
    }

    pub fn delete_jump_host(&self, id: &str) -> Result<bool, CoreError> {
        self.store.delete_jump_host(id)
    }

    pub fn upsert_ssh_profile(&self, record: &SshProfileRecord) -> Result<(), CoreError> {
        self.store.upsert_ssh_profile(record)?;
        self.state
            .lock()
            .unwrap()
            .lifecycle
            .register_machine(&record.id, true, record.enabled);
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }

    pub fn list_ssh_profiles(&self) -> Result<Vec<SshProfileRecord>, CoreError> {
        self.store.list_ssh_profiles()
    }

    pub fn delete_ssh_profile(&self, id: &str) -> Result<bool, CoreError> {
        let removed = self.store.delete_ssh_profile(id)?;
        self.detach_machine_internal(id);
        let mut guard = self.state.lock().unwrap();
        guard.lifecycle.unregister_machine(id);
        guard.model.remove_machine_state(id);
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(removed)
    }

    pub fn upsert_credential_meta(&self, record: &SshCredentialMetaRecord) -> Result<(), CoreError> {
        self.store.upsert_credential_meta(record)
    }

    pub fn list_credential_meta(&self) -> Result<Vec<SshCredentialMetaRecord>, CoreError> {
        self.store.list_credential_meta()
    }

    pub fn delete_credential_meta(&self, slot_id: &str) -> Result<bool, CoreError> {
        self.store.delete_credential_meta(slot_id)
    }

    /// Starts a new terminal or agent process, optionally placing it into an existing Space or creating a new Space.
    #[allow(clippy::too_many_arguments)]
    pub async fn run_new_terminal_or_agent(
        &self,
        machine_id: &str,
        cwd: &str,
        argv: Vec<String>,
        name: Option<String>,
        space_id: Option<String>,
        tab_id: Option<String>,
    ) -> Result<String, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let target_space_id = match space_id {
            Some(sid) => Some(sid),
            None => self
                .state
                .lock()
                .unwrap()
                .model
                .spaces()
                .iter()
                .find(|s| {
                    s.machine_id == machine_id
                        && s.folder.trim_end_matches('/') == cwd.trim_end_matches('/')
                })
                .map(|s| s.id.clone()),
        };

        if let Some(sid) = target_space_id {
            let local_space = local(&sid, Some(machine_id)).to_owned();
            let local_tab = tab_id
                .as_deref()
                .map(|t| local(t, Some(machine_id)).to_owned())
                .unwrap_or_else(|| fresh_random_id("tb"));
            let full_tab_id = qualify(&local_tab, Some(machine_id));
            let pane_id = qualify(&fresh_random_id("p"), Some(machine_id));

            let run = transport
                .terminal_run(&TerminalRunParams {
                    argv,
                    cwd: Some(cwd.to_owned()),
                    name: name.clone(),
                    labels: initial_agent_labels(Some(&local_space), Some(&local_tab)),
                    keep: true,
                    ..Default::default()
                })
                .await?;
            let qaddr = qualify(&run.terminal.address, Some(machine_id));
            {
                let mut guard = self.state.lock().unwrap();
                guard.model.mark_just_born(&qaddr);
                if tab_id.is_some()
                    && let Some(existing_tab) = guard.model.tab(&full_tab_id)
                    && let Some(first_pane) = list_panes(&existing_tab.root).first().map(|n| n.id.clone())
                {
                    let _ = guard
                        .model
                        .split_pane(&first_pane, LayoutAxis::Row, Some(pane_id), &qaddr);
                } else {
                    let tab_name = name.as_deref().unwrap_or("");
                    guard
                        .model
                        .create_tab(&sid, Some(full_tab_id), tab_name, &pane_id, &qaddr)?;
                }
            }
            self.flush_machine_doc(machine_id).await?;
            let _ = self.persist_client_view();
            let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
            return Ok(qaddr);
        }

        let space_name = name.as_deref().unwrap_or("");
        let new_space_id = self
            .create_space(
                machine_id,
                space_name,
                cwd,
                argv,
                SpaceColor::Slate,
                None,
                None,
            )
            .await?;
        let guard = self.state.lock().unwrap();
        let qaddr = guard
            .model
            .space(&new_space_id)
            .and_then(|s| s.active_tab())
            .and_then(|t| t.focused_pane())
            .and_then(|p| guard.model.address_of(&p))
            .unwrap_or_default();
        Ok(qaddr)
    }

    pub fn list_known_host_lines(&self) -> Result<Vec<String>, CoreError> {
        self.store.list_known_host_lines()
    }

    pub fn add_known_host_line(&self, line: &str) -> Result<(), CoreError> {
        self.store.add_known_host_line(line, self.clock.now_ms())
    }

    pub fn delete_known_host_line(&self, line: &str) -> Result<bool, CoreError> {
        self.store.delete_known_host_line(line)
    }

    pub fn export_config_json(&self) -> Result<String, CoreError> {
        self.store.export_config_json()
    }

    pub fn import_config_json(&self, json: &str) -> Result<(), CoreError> {
        self.store.import_config_json(json, self.clock.now_ms())?;
        let prefs = self.store.load_preferences()?;
        let profiles = self.store.list_ssh_profiles()?;
        {
            let mut guard = self.state.lock().unwrap();
            guard.preferences = prefs;
            for p in profiles {
                guard.lifecycle.register_machine(&p.id, true, p.enabled);
            }
        }
        let _ = self.updates_tx.send(CoreUpdateEvent::SnapshotChanged);
        Ok(())
    }
}

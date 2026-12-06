//! Authoritative client workspace model: Spaces, Tabs, Panes, Inbox projection, Alerts,
//! `herdr.seen` / `herdr.pinned` / `Settled` sync, Sub-agents, and `doc("herdr-app")` reconciliation.

use crate::clock::Clock;
use crate::error::CoreError;
use crate::programs::{ProgramInfo, agent_display_name, resolve_program};
use crate::store::InboxSortMode;
use crate::transport::{CoreTransport, fresh_random_id};
use anywhere_protocol::{
    BlockedKind, CasDecision, Document, EventApplyDelta, EventNotification, EventState,
    HERDR_APP_DOC, LABEL_PINNED, LABEL_SEEN, LayoutContent, LayoutKind, LayoutNode, ProtocolError,
    SharedSpace, SharedTab, SubscribeResult, Terminal, is_pinned, local, mark_unread_patch,
    qualify, raise_seen_patch, seen_turn, set_pinned_patch, space_label, tab_label,
};
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};
use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::Arc;

/// Maximum number of recently closed tabs/spaces retained for `reopen_recent`.
pub const MAX_RECENT_ENTRIES: usize = 20;

/// Split axis when dividing an existing Pane.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum LayoutAxis {
    Row,
    Column,
}

/// Edge target when moving a Pane relative to another Pane.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum PaneEdge {
    Left,
    Right,
    Top,
    Bottom,
}

/// Space accent color: 6 built-in presets plus arbitrary `#rrggbb` custom hex.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SpaceColor {
    #[default]
    Slate,
    Indigo,
    Teal,
    Amber,
    Rose,
    Moss,
    Custom(String),
}

impl SpaceColor {
    pub fn to_doc_str(&self) -> &str {
        match self {
            Self::Slate => "slate",
            Self::Indigo => "indigo",
            Self::Teal => "teal",
            Self::Amber => "amber",
            Self::Rose => "rose",
            Self::Moss => "moss",
            Self::Custom(hex) => hex.as_str(),
        }
    }

    pub fn from_doc_str(raw: &str) -> Self {
        match raw.trim().to_ascii_lowercase().as_str() {
            "slate" => Self::Slate,
            "indigo" => Self::Indigo,
            "teal" => Self::Teal,
            "amber" => Self::Amber,
            "rose" => Self::Rose,
            "moss" => Self::Moss,
            _ => Self::Custom(raw.trim().to_owned()),
        }
    }
}

/// Priority section bucket in the unified Inbox.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum InboxBucket {
    Idle = 1,
    Working = 2,
    Done = 3,
    NeedsYou = 4,
}

impl InboxBucket {
    pub fn label(self) -> &'static str {
        match self {
            Self::NeedsYou => "Needs you",
            Self::Done => "Done",
            Self::Working => "Working",
            Self::Idle => "Idle",
        }
    }

    pub fn from_status(status: &str) -> Self {
        match status {
            "blocked" | "error" => Self::NeedsYou,
            "done" => Self::Done,
            "working" => Self::Working,
            _ => Self::Idle,
        }
    }

    pub fn status_str(self) -> &'static str {
        match self {
            Self::NeedsYou => "blocked",
            Self::Done => "done",
            Self::Working => "working",
            Self::Idle => "idle",
        }
    }
}

/// Edge-triggered alert kind emitted for human attention.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AlertKind {
    Blocked,
    Done,
}

/// Edge-triggered attention alert deduplicated per `(machine_id, terminal_addr, turn, kind)`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AlertEvent {
    pub machine_id: String,
    pub terminal_addr: String,
    pub qualified_terminal: String,
    pub turn: u64,
    pub kind: AlertKind,
    pub title: String,
    pub body: Option<String>,
    pub timestamp_ms: u64,
}

/// Placement target when promoting (`Keep`) a Sub-agent into a Space.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum KeepPlacement {
    NewTab,
    SplitRight,
    SplitDown,
}

/// Named task unit inside a Space, holding a recursive `LayoutNode` tree of Panes.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Tab {
    pub id: String,
    pub name: String,
    pub root: LayoutNode,
    pub focused: Option<String>,
    pub before: Vec<String>,
    pub zoomed: Option<String>,
    pub settled: Option<u64>,
    pub rest: Map<String, Value>,
}

impl Tab {
    pub fn new(id: &str, name: &str, pane_id: &str, qualified_addr: &str) -> Self {
        Self::with_pane(id, name, LayoutNode::terminal(pane_id, qualified_addr))
    }

    pub fn with_pane(id: &str, name: &str, pane: LayoutNode) -> Self {
        Self {
            id: id.to_owned(),
            name: name.to_owned(),
            focused: Some(pane.id.clone()),
            before: Vec::new(),
            root: LayoutNode::row(id, vec![pane]),
            zoomed: None,
            settled: None,
            rest: Map::new(),
        }
    }

    pub fn focus(&mut self, pane_id: &str) {
        if self.zoomed.is_some() {
            self.zoomed = Some(pane_id.to_owned());
        }
        if let Some(old) = self.focused.take().filter(|o| o != pane_id) {
            self.before.retain(|p| p != &old && p != pane_id);
            self.before.push(old);
            if self.before.len() > 32 {
                self.before.remove(0);
            }
        }
        self.focused = Some(pane_id.to_owned());
    }

    pub fn focused_pane(&self) -> Option<String> {
        self.focused
            .clone()
            .filter(|id| find_node(&self.root, id).is_some())
            .or_else(|| list_panes(&self.root).first().map(|n| n.id.clone()))
    }
}

/// Machine-owned project Space containing one or more Tabs.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Space {
    pub id: String,
    pub name: String,
    pub folder: String,
    pub machine_id: String,
    pub tabs: Vec<Tab>,
    pub active_tab: Option<String>,
    pub rest: Map<String, Value>,
}

impl Space {
    pub fn tab(&self, id: &str) -> Option<&Tab> {
        self.tabs.iter().find(|t| t.id == id)
    }

    pub fn tab_mut(&mut self, id: &str) -> Option<&mut Tab> {
        self.tabs.iter_mut().find(|t| t.id == id)
    }

    pub fn active_tab(&self) -> Option<&Tab> {
        self.active_tab
            .as_deref()
            .and_then(|id| self.tab(id))
            .or_else(|| self.tabs.first())
    }

    pub fn color(&self) -> SpaceColor {
        self.rest
            .get("color")
            .and_then(Value::as_str)
            .map(SpaceColor::from_doc_str)
            .unwrap_or_default()
    }

    pub fn emoji(&self) -> Option<String> {
        self.rest
            .get("emoji")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    }

    pub fn worktree_parent_id(&self) -> Option<String> {
        self.rest
            .get("worktree_parent")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(|raw| qualify(raw, Some(&self.machine_id)))
    }
}

/// Result of idempotently placing a terminal into `AppModel`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PlacedTerminal {
    pub space_id: String,
    pub tab_id: String,
    pub pane_id: String,
    pub already_adopted: bool,
}

/// Target layout destination for [`AppModel::place_terminal`].
#[derive(Debug, Clone)]
pub enum TerminalPlacement {
    NewSpace {
        machine_id: String,
        space_id: String,
        space_name: String,
        folder: String,
        tab_id: String,
        tab_name: String,
        pane_id: String,
    },
    TabInSpace {
        space_id: String,
        tab_id: String,
        tab_name: String,
        pane_id: String,
    },
    SplitInTab {
        space_id: String,
        tab_id: String,
        pane_id: String,
        axis: LayoutAxis,
        fallback_tab_name: String,
    },
    SplitPane {
        target_pane_id: String,
        pane_id: Option<String>,
        axis: LayoutAxis,
    },
}

/// Recently closed Tab or Space record restorable via `reopen_recent` (bounded to 20).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RecentEntry {
    pub machine_id: String,
    pub space_id: String,
    pub space_name: String,
    pub folder: String,
    pub tab_name: String,
    pub closed_ms: u64,
}

/// Result returned when restoring an entry via `reopen_recent`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReopenedTab {
    pub machine_id: String,
    pub space_id: String,
    pub tab_id: String,
    pub pane_id: String,
    pub tab_name: String,
    pub folder: String,
}

/// Tracked attention and status state for a single live terminal.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct AgentState {
    pub word: Option<String>,
    pub blocked_kind: Option<BlockedKind>,
    pub progress: Option<u8>,
    pub app: Option<String>,
    pub title: String,
    pub msg: String,
    pub seen: bool,
    pub turn: u64,
    /// Shared `herdr.seen` turn (`None` when missing — distinct from `Some(0)`!).
    pub seen_turn: Option<u64>,
    pub seq: u64,
    pub since_ms: u64,
    pub pinned: bool,
    pub parent: Option<String>,
    pub reported: bool,
}

/// Sub-agent summary nested under a parent Agent in the Inbox.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InboxSubAgent {
    pub machine_id: String,
    pub terminal_addr: String,
    pub qualified_terminal: String,
    pub name: String,
    pub status: String,
    pub bucket: InboxBucket,
    pub kept: bool,
    pub program: ProgramInfo,
}

/// Single actionable row in the unified cross-machine Inbox.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InboxItem {
    pub machine_id: String,
    pub terminal_addr: String,
    pub qualified_terminal: String,
    pub space_id: String,
    pub space_name: String,
    pub tab_id: String,
    pub tab_name: String,
    pub pane_id: String,
    pub title: String,
    pub status: String,
    pub effective_bucket: InboxBucket,
    pub blocked_kind: Option<BlockedKind>,
    pub progress: Option<u8>,
    pub pinned: bool,
    pub unread: bool,
    pub focused: bool,
    pub since_ms: u64,
    pub seq: u64,
    pub program: ProgramInfo,
    pub sub_agents: Vec<InboxSubAgent>,
}

/// Section header + rows in the projected Inbox.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InboxSection {
    pub id: String,
    pub label: String,
    pub bucket: InboxBucket,
    pub items: Vec<InboxItem>,
}

/// Full Inbox projection returned to UI / FFI layers.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct InboxProjection {
    pub sort_mode: InboxSortMode,
    pub pinned: Vec<InboxItem>,
    pub sections: Vec<InboxSection>,
    /// Canonical ordered list of qualified terminal addresses for `agent.next`/`agent.prev`.
    pub order: Vec<String>,
    pub needs_you_count: usize,
    pub done_count: usize,
}

/// Summary of mutations performed by `reconcile_machine`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ReconcileReport {
    pub pruned_panes: Vec<String>,
    pub adopted_terminals: Vec<String>,
    pub changed: bool,
}

/// Authoritative workspace state across all connected Machines.
pub struct AppModel {
    clock: Arc<dyn Clock>,
    spaces: Vec<Space>,
    active_space: Option<String>,
    recent: Vec<RecentEntry>,
    /// Qualified terminal address -> latest live `Terminal` snapshot from Core.
    live: HashMap<String, Terminal>,
    /// Per-machine event state for incremental `EventNotification` application.
    event_states: HashMap<String, EventState>,
    /// Per-machine unknown top-level `Document.rest` fields preserved across syncs.
    machine_doc_rest: HashMap<String, Map<String, Value>>,
    /// Qualified terminal address -> tracked Agent attention state.
    agents: HashMap<String, AgentState>,
    /// Qualified terminal address -> highest `herdr.seen` turn written by this client.
    written_seen: HashMap<String, u64>,
    /// Terminals currently being born locally (excluded from dead-pane pruning briefly).
    just_born: HashSet<String>,
    /// Terminals explicitly parked so reconcile doesn't immediately re-adopt before label clears.
    parked_pending: HashSet<String>,
    /// Machines that have completed at least one initial snapshot (suppresses boot-time alerts).
    listed_once: HashSet<String>,
    /// Deduplication set for edge-triggered alerts: `(machine_id, terminal_addr, turn, kind)`.
    fired_alerts: HashSet<(String, String, u64, AlertKind)>,
    /// Monotonic sequence counter for activity tie-breaking.
    seq: u64,
    /// Transient Sub-agent Peek target (not persisted to `doc("herdr-app")`).
    peeking_terminal: Option<String>,
    /// Whether the app is currently in foreground (controls foreground alert suppression).
    app_foreground: bool,
    /// Optional home folder path for friendly space naming.
    home_dir: String,
}

impl AppModel {
    pub fn new(clock: Arc<dyn Clock>) -> Self {
        Self {
            clock,
            spaces: Vec::new(),
            active_space: None,
            recent: Vec::new(),
            live: HashMap::new(),
            event_states: HashMap::new(),
            machine_doc_rest: HashMap::new(),
            agents: HashMap::new(),
            written_seen: HashMap::new(),
            just_born: HashSet::new(),
            parked_pending: HashSet::new(),
            listed_once: HashSet::new(),
            fired_alerts: HashSet::new(),
            seq: 0,
            peeking_terminal: None,
            app_foreground: true,
            home_dir: String::new(),
        }
    }

    pub fn set_app_foreground(&mut self, foreground: bool) {
        self.app_foreground = foreground;
    }

    pub fn is_app_foreground(&self) -> bool {
        self.app_foreground
    }

    pub fn set_home_dir(&mut self, home: impl Into<String>) {
        self.home_dir = home.into();
    }

    pub fn spaces(&self) -> &[Space] {
        &self.spaces
    }

    pub fn recent(&self) -> &[RecentEntry] {
        &self.recent
    }

    pub fn set_recent(&mut self, mut entries: Vec<RecentEntry>) {
        entries.truncate(MAX_RECENT_ENTRIES);
        self.recent = entries;
    }

    pub fn live_terminals(&self) -> &HashMap<String, Terminal> {
        &self.live
    }

    pub fn live_terminal(&self, qualified_addr: &str) -> Option<&Terminal> {
        self.live.get(qualified_addr)
    }

    pub fn active_space_id(&self) -> Option<&str> {
        self.active_space.as_deref()
    }

    pub fn active_space(&self) -> Option<&Space> {
        self.active_space
            .as_deref()
            .and_then(|id| self.space(id))
            .or_else(|| self.spaces.first())
    }

    pub fn active_tab(&self) -> Option<&Tab> {
        self.active_space()?.active_tab()
    }

    pub fn focused_pane(&self) -> Option<String> {
        self.active_tab()?.focused_pane()
    }

    pub fn focused_terminal(&self) -> Option<String> {
        if let Some(peek) = &self.peeking_terminal {
            return Some(peek.clone());
        }
        let pane = self.focused_pane()?;
        self.address_of(&pane)
    }

    pub fn space(&self, id: &str) -> Option<&Space> {
        self.spaces.iter().find(|s| s.id == id)
    }

    pub fn space_mut(&mut self, id: &str) -> Option<&mut Space> {
        self.spaces.iter_mut().find(|s| s.id == id)
    }

    pub fn tabs(&self) -> impl Iterator<Item = &Tab> {
        self.spaces.iter().flat_map(|s| s.tabs.iter())
    }

    pub fn tab(&self, id: &str) -> Option<&Tab> {
        self.tabs().find(|t| t.id == id)
    }

    pub fn tab_mut(&mut self, id: &str) -> Option<&mut Tab> {
        self.spaces
            .iter_mut()
            .flat_map(|s| s.tabs.iter_mut())
            .find(|t| t.id == id)
    }

    pub fn space_of(&self, id: &str) -> Option<&Space> {
        self.spaces.iter().find(|s| {
            s.id == id || s.tabs.iter().any(|t| t.id == id || find_node(&t.root, id).is_some())
        })
    }

    pub fn tab_of(&self, node_id: &str) -> Option<&Tab> {
        self.tabs().find(|t| find_node(&t.root, node_id).is_some())
    }

    fn tab_of_mut(&mut self, node_id: &str) -> Option<&mut Tab> {
        self.spaces
            .iter_mut()
            .flat_map(|s| s.tabs.iter_mut())
            .find(|t| find_node(&t.root, node_id).is_some())
    }

    pub fn address_of(&self, pane_id: &str) -> Option<String> {
        self.tabs()
            .find_map(|t| find_node(&t.root, pane_id))
            .and_then(terminal_of_node)
            .map(str::to_owned)
    }

    pub fn pane_of(&self, qualified_addr: &str) -> Option<String> {
        self.tabs()
            .flat_map(|t| list_terminals(&t.root))
            .find(|n| terminal_of_node(n) == Some(qualified_addr))
            .map(|n| n.id.clone())
    }

    pub fn space_display_name(&self, space: &Space) -> String {
        if !space.name.is_empty() {
            return space.name.clone();
        }
        let folder = space
            .tabs
            .iter()
            .flat_map(|t| list_terminals(&t.root))
            .find_map(|n| {
                let addr = terminal_of_node(n)?;
                self.live.get(addr).map(|term| {
                    term.foreground
                        .as_ref()
                        .map(|fg| fg.cwd.clone())
                        .filter(|c| !c.is_empty())
                        .unwrap_or_else(|| term.cwd.clone())
                })
            })
            .unwrap_or_else(|| space.folder.clone());
        folder_name(&folder, &self.home_dir)
    }

    pub fn tab_display_name(space: &Space, tab: &Tab) -> String {
        if !tab.name.is_empty() {
            return tab.name.clone();
        }
        (space
            .tabs
            .iter()
            .position(|x| x.id == tab.id)
            .unwrap_or(0)
            + 1)
        .to_string()
    }

    pub fn mark_just_born(&mut self, qualified_addr: &str) {
        self.just_born.insert(qualified_addr.to_owned());
    }

    pub fn clear_just_born(&mut self, qualified_addr: &str) {
        self.just_born.remove(qualified_addr);
    }

    /// Marks `qualified_addr` as just-born and places it idempotently: if event-stream
    /// reconciliation already adopted the terminal into a pane, fills empty names as needed,
    /// selects its Tab, and focuses that Pane instead of creating a duplicate.
    pub fn place_terminal(
        &mut self,
        qualified_addr: &str,
        spec: TerminalPlacement,
    ) -> Result<PlacedTerminal, CoreError> {
        self.mark_just_born(qualified_addr);

        if let Some(existing_pane) = self.pane_of(qualified_addr)
            && let Some(existing_space_id) = self.space_of(&existing_pane).map(|s| s.id.clone())
            && let Some(existing_tab_id) = self.tab_of(&existing_pane).map(|t| t.id.clone())
        {
            match spec {
                TerminalPlacement::NewSpace {
                    space_name,
                    folder,
                    tab_name,
                    ..
                } => {
                    if let Some(space) = self.space_mut(&existing_space_id) {
                        if space.name.trim().is_empty() && !space_name.trim().is_empty() {
                            space.name = space_name.trim().to_owned();
                        }
                        if space.folder.is_empty() && !folder.is_empty() {
                            space.folder = folder;
                        }
                    }
                    self.fill_empty_tab_name(&existing_tab_id, &tab_name);
                }
                TerminalPlacement::TabInSpace { tab_name, .. } => {
                    self.fill_empty_tab_name(&existing_tab_id, &tab_name);
                }
                TerminalPlacement::SplitInTab { .. } | TerminalPlacement::SplitPane { .. } => {}
            }
            self.focus_pane(&existing_pane);
            return Ok(PlacedTerminal {
                space_id: existing_space_id,
                tab_id: existing_tab_id,
                pane_id: existing_pane,
                already_adopted: true,
            });
        }

        let (space_id, tab_id, pane_id) = match spec {
            TerminalPlacement::NewSpace {
                machine_id,
                space_id,
                space_name,
                folder,
                tab_id,
                tab_name,
                pane_id,
            } => {
                if let Some(existing) = self.space_mut(&space_id) {
                    if existing.name.trim().is_empty() && !space_name.trim().is_empty() {
                        existing.name = space_name.trim().to_owned();
                    }
                    if existing.folder.is_empty() && !folder.is_empty() {
                        existing.folder = folder;
                    }
                    let req_tab = self.tab(&tab_id).is_none().then_some(tab_id);
                    let actual_tab =
                        self.create_tab(&space_id, req_tab, &tab_name, &pane_id, qualified_addr)?;
                    (space_id, actual_tab, pane_id)
                } else {
                    let actual_space = self.create_space(
                        &machine_id,
                        Some(space_id),
                        space_name.trim(),
                        &folder,
                        &tab_id,
                        &tab_name,
                        &pane_id,
                        qualified_addr,
                    );
                    (actual_space, tab_id, pane_id)
                }
            }
            TerminalPlacement::TabInSpace {
                space_id,
                tab_id,
                tab_name,
                pane_id,
            } => {
                let req_tab = self.tab(&tab_id).is_none().then_some(tab_id);
                let actual_tab =
                    self.create_tab(&space_id, req_tab, &tab_name, &pane_id, qualified_addr)?;
                (space_id, actual_tab, pane_id)
            }
            TerminalPlacement::SplitInTab {
                space_id,
                tab_id,
                pane_id,
                axis,
                fallback_tab_name,
            } => {
                if let Some(first_pane) = self
                    .tab(&tab_id)
                    .and_then(|t| list_panes(&t.root).first().map(|n| n.id.clone()))
                {
                    let actual_pane =
                        self.split_pane(&first_pane, axis, Some(pane_id), qualified_addr)?;
                    let actual_space = self
                        .space_of(&actual_pane)
                        .map(|s| s.id.clone())
                        .unwrap_or(space_id);
                    (actual_space, tab_id, actual_pane)
                } else {
                    let req_tab = self.tab(&tab_id).is_none().then_some(tab_id);
                    let actual_tab = self.create_tab(
                        &space_id,
                        req_tab,
                        &fallback_tab_name,
                        &pane_id,
                        qualified_addr,
                    )?;
                    (space_id, actual_tab, pane_id)
                }
            }
            TerminalPlacement::SplitPane {
                target_pane_id,
                pane_id,
                axis,
            } => {
                let actual_pane =
                    self.split_pane(&target_pane_id, axis, pane_id, qualified_addr)?;
                let actual_space = self
                    .space_of(&actual_pane)
                    .ok_or_else(|| CoreError::PaneNotFound(actual_pane.clone()))?
                    .id
                    .clone();
                let actual_tab = self
                    .tab_of(&actual_pane)
                    .ok_or_else(|| CoreError::PaneNotFound(actual_pane.clone()))?
                    .id
                    .clone();
                (actual_space, actual_tab, actual_pane)
            }
        };

        self.focus_pane(&pane_id);
        Ok(PlacedTerminal {
            space_id,
            tab_id,
            pane_id,
            already_adopted: false,
        })
    }

    fn fill_empty_tab_name(&mut self, tab_id: &str, name: &str) {
        if !name.trim().is_empty()
            && self
                .tab(tab_id)
                .is_some_and(|t| t.name.trim().is_empty())
        {
            let _ = self.rename_tab(tab_id, name);
        }
    }

    // ---- Space CRUD ----

    pub fn order_spaces(&mut self) {
        self.spaces.sort_by(|a, b| a.machine_id.cmp(&b.machine_id));
    }

    #[allow(clippy::too_many_arguments)]
    pub fn create_space(
        &mut self,
        machine_id: &str,
        space_id: Option<String>,
        name: &str,
        folder: &str,
        tab_id: &str,
        tab_name: &str,
        pane_id: &str,
        qualified_addr: &str,
    ) -> String {
        let id = space_id.unwrap_or_else(|| qualify(&fresh_random_id("s"), Some(machine_id)));
        let tab = Tab::new(tab_id, tab_name, pane_id, qualified_addr);
        let active_tab = Some(tab.id.clone());
        self.spaces.push(Space {
            id: id.clone(),
            name: name.to_owned(),
            folder: folder.to_owned(),
            machine_id: machine_id.to_owned(),
            tabs: vec![tab],
            active_tab,
            rest: Map::new(),
        });
        self.order_spaces();
        self.active_space = Some(id.clone());
        id
    }

    pub fn rename_space(&mut self, space_id: &str, new_name: &str) -> Result<(), CoreError> {
        let space = self
            .space_mut(space_id)
            .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?;
        space.name = new_name.to_owned();
        Ok(())
    }

    pub fn set_space_appearance(
        &mut self,
        space_id: &str,
        color: SpaceColor,
        emoji: Option<String>,
    ) -> Result<(), CoreError> {
        let space = self
            .space_mut(space_id)
            .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?;
        space
            .rest
            .insert("color".into(), Value::String(color.to_doc_str().to_owned()));
        match emoji.filter(|e| !e.trim().is_empty()) {
            Some(e) => {
                space.rest.insert("emoji".into(), Value::String(e));
            }
            None => {
                space.rest.remove("emoji");
            }
        }
        Ok(())
    }

    pub fn space_appearance(&self, space_id: &str) -> Option<(SpaceColor, Option<String>)> {
        let space = self.space(space_id)?;
        Some((space.color(), space.emoji()))
    }

    pub fn set_space_worktree_parent(
        &mut self,
        space_id: &str,
        parent_space_id: Option<&str>,
    ) -> Result<(), CoreError> {
        let space = self
            .space_mut(space_id)
            .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?;
        match parent_space_id.filter(|p| !p.is_empty()) {
            Some(parent) => {
                let local_parent = local(parent, Some(&space.machine_id)).to_owned();
                space
                    .rest
                    .insert("worktree_parent".into(), Value::String(local_parent));
            }
            None => {
                space.rest.remove("worktree_parent");
            }
        }
        Ok(())
    }

    /// Reorders a Space within its Machine block (1-based index).
    pub fn reorder_space(&mut self, space_id: &str, index_1_based: usize) -> bool {
        self.order_spaces();
        let Some(from) = self.spaces.iter().position(|s| s.id == space_id) else {
            return false;
        };
        let machine = self.spaces[from].machine_id.clone();
        let first = self
            .spaces
            .iter()
            .position(|s| s.machine_id == machine)
            .unwrap();
        let last = self
            .spaces
            .iter()
            .rposition(|s| s.machine_id == machine)
            .unwrap();
        let to = index_1_based.saturating_sub(1).clamp(first, last);
        let space = self.spaces.remove(from);
        self.spaces.insert(to, space);
        true
    }

    pub fn delete_space(&mut self, space_id: &str) -> Result<Vec<String>, CoreError> {
        let Some(idx) = self.spaces.iter().position(|s| s.id == space_id) else {
            return Err(CoreError::SpaceNotFound(space_id.to_owned()));
        };
        let was_active = self.active_space.as_deref() == Some(space_id);
        let removed = self.spaces.remove(idx);
        let now_ms = self.clock.now_ms();
        let space_name = if removed.name.is_empty() {
            folder_name(&removed.folder, &self.home_dir)
        } else {
            removed.name.clone()
        };
        for tab in &removed.tabs {
            self.push_recent(RecentEntry {
                machine_id: removed.machine_id.clone(),
                space_id: removed.id.clone(),
                space_name: space_name.clone(),
                folder: removed.folder.clone(),
                tab_name: Self::tab_display_name(&removed, tab),
                closed_ms: now_ms,
            });
        }
        if was_active {
            self.active_space = self
                .spaces
                .get(idx)
                .or_else(|| self.spaces.last())
                .map(|s| s.id.clone());
        }
        let addrs = removed
            .tabs
            .iter()
            .flat_map(|t| terminal_addresses(&t.root))
            .collect();
        Ok(addrs)
    }

    pub fn select_space(&mut self, space_id: &str) -> bool {
        if self.space(space_id).is_none() {
            return false;
        }
        self.active_space = Some(space_id.to_owned());
        true
    }

    // ---- Tab CRUD ----

    pub fn create_tab(
        &mut self,
        space_id: &str,
        tab_id: Option<String>,
        name: &str,
        pane_id: &str,
        qualified_addr: &str,
    ) -> Result<String, CoreError> {
        let machine_id = self
            .space(space_id)
            .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
            .machine_id
            .clone();
        let tid = tab_id.unwrap_or_else(|| qualify(&fresh_random_id("tb"), Some(&machine_id)));
        let tab = Tab::new(&tid, name, pane_id, qualified_addr);
        let space = self.space_mut(space_id).unwrap();
        let insert_at = space
            .active_tab
            .as_deref()
            .and_then(|active| space.tabs.iter().position(|t| t.id == active))
            .map_or(space.tabs.len(), |i| i + 1);
        space.active_tab = Some(tid.clone());
        space.tabs.insert(insert_at, tab);
        Ok(tid)
    }

    pub fn rename_tab(&mut self, tab_id: &str, new_name: &str) -> Result<(), CoreError> {
        let tab = self
            .tab_mut(tab_id)
            .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?;
        tab.name = new_name.to_owned();
        Ok(())
    }

    pub fn move_tab(&mut self, tab_id: &str, index_1_based: usize) -> bool {
        let Some((space, from)) = self
            .spaces
            .iter_mut()
            .find_map(|s| s.tabs.iter().position(|t| t.id == tab_id).map(|i| (s, i)))
        else {
            return false;
        };
        let tab = space.tabs.remove(from);
        let to = index_1_based.saturating_sub(1).min(space.tabs.len());
        space.tabs.insert(to, tab);
        true
    }

    pub fn shift_tab(&mut self, tab_id: &str, delta: i64) -> bool {
        let Some(space) = self
            .spaces
            .iter()
            .find(|s| s.tabs.iter().any(|t| t.id == tab_id))
        else {
            return false;
        };
        let shown: Vec<usize> = space
            .tabs
            .iter()
            .enumerate()
            .filter(|(_, t)| t.settled.is_none() || t.id == tab_id)
            .map(|(i, _)| i)
            .collect();
        let Some(from) = shown.iter().position(|&i| space.tabs[i].id == tab_id) else {
            return false;
        };
        let n = shown.len() as i64;
        let to = shown[(from as i64 + delta.rem_euclid(n)).rem_euclid(n) as usize];
        self.move_tab(tab_id, to + 1)
    }

    pub fn select_tab(&mut self, tab_id: &str) -> bool {
        let Some(space) = self.spaces.iter_mut().find(|s| s.tab(tab_id).is_some()) else {
            return false;
        };
        space.active_tab = Some(tab_id.to_owned());
        self.active_space = Some(space.id.clone());
        self.unsettle_tab(tab_id);
        true
    }

    pub fn settle_tab(&mut self, tab_id: &str) -> bool {
        let now_ms = self.clock.now_ms();
        let Some(tab) = self.tab_mut(tab_id) else {
            return false;
        };
        tab.settled = Some(now_ms);
        if let Some(space) = self.spaces.iter_mut().find(|s| s.tab(tab_id).is_some())
            && space.active_tab().is_some_and(|t| t.id == tab_id)
        {
            let i = space
                .tabs
                .iter()
                .position(|t| t.id == tab_id)
                .unwrap_or(0);
            let n = space.tabs.len();
            if let Some(next) = (1..n)
                .map(|k| &space.tabs[(i + k) % n])
                .find(|t| t.settled.is_none())
            {
                space.active_tab = Some(next.id.clone());
            }
        }
        true
    }

    pub fn unsettle_tab(&mut self, tab_id: &str) -> bool {
        self.tab_mut(tab_id)
            .is_some_and(|t| t.settled.take().is_some())
    }

    pub fn settled_tabs_map(&self) -> BTreeMap<String, u64> {
        self.tabs()
            .filter_map(|t| t.settled.map(|ts| (t.id.clone(), ts)))
            .collect()
    }

    pub fn apply_settled_tabs(&mut self, settled: &BTreeMap<String, u64>) {
        for space in &mut self.spaces {
            for tab in &mut space.tabs {
                tab.settled = settled.get(&tab.id).copied();
            }
        }
    }

    pub fn close_tab(&mut self, tab_id: &str) -> Result<(Vec<String>, bool), CoreError> {
        let Some(si) = self.spaces.iter().position(|s| s.tab(tab_id).is_some()) else {
            return Err(CoreError::TabNotFound(tab_id.to_owned()));
        };
        let now_ms = self.clock.now_ms();
        let space_id = self.spaces[si].id.clone();
        let machine_id = self.spaces[si].machine_id.clone();
        let folder = self.spaces[si].folder.clone();
        let space_name = self.space_display_name(&self.spaces[si]);
        let ti = self.spaces[si]
            .tabs
            .iter()
            .position(|t| t.id == tab_id)
            .unwrap();
        let tab_name = Self::tab_display_name(&self.spaces[si], &self.spaces[si].tabs[ti]);
        let removed = self.spaces[si].tabs.remove(ti);

        if self.spaces[si].active_tab.as_deref() == Some(tab_id) {
            self.spaces[si].active_tab = self.spaces[si]
                .tabs
                .get(ti)
                .or_else(|| self.spaces[si].tabs.last())
                .map(|t| t.id.clone());
        }

        self.push_recent(RecentEntry {
            machine_id,
            space_id: space_id.clone(),
            space_name,
            folder,
            tab_name,
            closed_ms: now_ms,
        });

        let space_closed = self.spaces[si].tabs.is_empty();
        if space_closed {
            let was_active = self.active_space.as_deref() == Some(space_id.as_str());
            self.spaces.remove(si);
            if was_active {
                self.active_space = self
                    .spaces
                    .get(si)
                    .or_else(|| self.spaces.last())
                    .map(|s| s.id.clone());
            }
        }

        Ok((terminal_addresses(&removed.root), space_closed))
    }

    /// Reopens the most recently closed Tab (recreating its Space if closed) bound to `qualified_addr`.
    pub fn reopen_recent(&mut self, qualified_addr: &str) -> Result<ReopenedTab, CoreError> {
        if self.recent.is_empty() {
            return Err(CoreError::InvalidOperation(
                "no recently closed tabs to reopen".into(),
            ));
        }
        let entry = self.recent.remove(0);
        let pane_id = qualify(&fresh_random_id("p"), Some(&entry.machine_id));
        let tab_id = qualify(&fresh_random_id("tb"), Some(&entry.machine_id));
        let spec = if self.space(&entry.space_id).is_some() {
            TerminalPlacement::TabInSpace {
                space_id: entry.space_id.clone(),
                tab_id,
                tab_name: entry.tab_name.clone(),
                pane_id,
            }
        } else {
            TerminalPlacement::NewSpace {
                machine_id: entry.machine_id.clone(),
                space_id: entry.space_id.clone(),
                space_name: entry.space_name.clone(),
                folder: entry.folder.clone(),
                tab_id,
                tab_name: entry.tab_name.clone(),
                pane_id,
            }
        };
        let placed = self.place_terminal(qualified_addr, spec)?;
        Ok(ReopenedTab {
            machine_id: entry.machine_id,
            space_id: placed.space_id,
            tab_id: placed.tab_id,
            pane_id: placed.pane_id,
            tab_name: entry.tab_name,
            folder: entry.folder,
        })
    }

    fn push_recent(&mut self, entry: RecentEntry) {
        self.recent.insert(0, entry);
        self.recent.truncate(MAX_RECENT_ENTRIES);
    }

    // ---- Pane CRUD ----

    pub fn split_pane(
        &mut self,
        target_pane_id: &str,
        axis: LayoutAxis,
        new_pane_id: Option<String>,
        qualified_addr: &str,
    ) -> Result<String, CoreError> {
        let machine_id = self
            .space_of(target_pane_id)
            .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?
            .machine_id
            .clone();
        let pane_id = new_pane_id.unwrap_or_else(|| qualify(&fresh_random_id("p"), Some(&machine_id)));
        let container_id = qualify(&fresh_random_id("sp"), Some(&machine_id));
        let tab = self
            .tab_of_mut(target_pane_id)
            .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?;
        let block = LayoutNode::terminal(&pane_id, qualified_addr);
        if !split_node(&mut tab.root, target_pane_id, axis, block, container_id) {
            return Err(CoreError::PaneNotFound(target_pane_id.to_owned()));
        }
        tab.zoomed = None;
        tab.focus(&pane_id);
        Ok(pane_id)
    }

    pub fn swap_panes(&mut self, pane_a: &str, pane_b: &str) -> Result<(), CoreError> {
        if pane_a == pane_b {
            return Err(CoreError::InvalidOperation(
                "cannot swap a pane with itself".into(),
            ));
        }
        let tab = self
            .tab_of_mut(pane_a)
            .ok_or_else(|| CoreError::PaneNotFound(pane_a.to_owned()))?;
        if find_node(&tab.root, pane_b).is_none() {
            return Err(CoreError::InvalidOperation(
                "target pane is in another tab".into(),
            ));
        }
        if !swap_nodes(&mut tab.root, pane_a, pane_b) {
            return Err(CoreError::PaneNotFound(pane_b.to_owned()));
        }
        Ok(())
    }

    pub fn move_pane(
        &mut self,
        source: &str,
        target: &str,
        edge: Option<PaneEdge>,
    ) -> Result<(), CoreError> {
        if source == target {
            return Err(CoreError::InvalidOperation(
                "cannot move a pane onto itself".into(),
            ));
        }
        let machine_id = self
            .space_of(source)
            .ok_or_else(|| CoreError::PaneNotFound(source.to_owned()))?
            .machine_id
            .clone();
        let container_id = qualify(&fresh_random_id("sp"), Some(&machine_id));
        let tab = self
            .tab_of_mut(source)
            .ok_or_else(|| CoreError::PaneNotFound(source.to_owned()))?;
        if !find_node(&tab.root, source).is_some_and(is_block)
            || !find_node(&tab.root, target).is_some_and(is_block)
        {
            return Err(CoreError::PaneNotFound(target.to_owned()));
        }
        if let Some(edge) = edge {
            let mut root = tab.root.clone();
            let Some(pane) = remove_node(&mut root, source) else {
                return Err(CoreError::PaneNotFound(source.to_owned()));
            };
            let axis = match edge {
                PaneEdge::Left | PaneEdge::Right => LayoutAxis::Row,
                PaneEdge::Top | PaneEdge::Bottom => LayoutAxis::Column,
            };
            if !split_node(&mut root, target, axis, pane, container_id) {
                return Err(CoreError::PaneNotFound(target.to_owned()));
            }
            if matches!(edge, PaneEdge::Left | PaneEdge::Top) {
                swap_nodes(&mut root, source, target);
            }
            tab.root = root;
        } else {
            swap_nodes(&mut tab.root, source, target);
        }
        tab.focus(source);
        Ok(())
    }

    pub fn rename_pane(&mut self, pane_id: &str, name: &str) -> Result<(), CoreError> {
        let tab = self
            .tab_of_mut(pane_id)
            .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?;
        let node = find_node_mut(&mut tab.root, pane_id)
            .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?;
        if name.trim().is_empty() {
            node.rest.remove("name");
        } else {
            node.rest
                .insert("name".into(), Value::String(name.to_owned()));
        }
        Ok(())
    }

    pub fn pane_name(&self, pane_id: &str) -> Option<String> {
        let tab = self.tab_of(pane_id)?;
        let node = find_node(&tab.root, pane_id)?;
        node.rest
            .get("name")
            .and_then(Value::as_str)
            .map(str::to_owned)
    }

    pub fn close_pane(&mut self, pane_id: &str) -> Result<(Option<String>, bool, bool), CoreError> {
        let addr = self.address_of(pane_id);
        let tab_id = self
            .tab_of(pane_id)
            .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?
            .id
            .clone();
        let tab = self.tab_mut(&tab_id).unwrap();
        remove_node(&mut tab.root, pane_id);
        let remaining = list_panes(&tab.root);
        if tab.zoomed.as_deref() == Some(pane_id) || remaining.len() < 2 {
            tab.zoomed = None;
        }
        if !remaining.is_empty() {
            let here: Vec<String> = remaining.into_iter().map(|n| n.id.clone()).collect();
            tab.before.retain(|p| p != pane_id && here.contains(p));
            if tab.focused.as_deref() == Some(pane_id) {
                tab.focused = tab.before.pop().or_else(|| here.first().cloned());
            }
            return Ok((addr, false, false));
        }
        let (_, space_closed) = self.close_tab(&tab_id)?;
        Ok((addr, true, space_closed))
    }

    pub fn focus_pane(&mut self, pane_id: &str) -> bool {
        let Some(tab_id) = self.tab_of(pane_id).map(|t| t.id.clone()) else {
            return false;
        };
        if let Some(tab) = self.tab_mut(&tab_id) {
            tab.focus(pane_id);
        }
        self.peeking_terminal = None;
        self.select_tab(&tab_id)
    }

    pub fn toggle_zoom(&mut self, pane_id: &str) -> bool {
        let Some(tab) = self.tab_of_mut(pane_id) else {
            return false;
        };
        if list_panes(&tab.root).len() < 2 {
            return false;
        }
        if tab.zoomed.as_deref() == Some(pane_id) {
            tab.zoomed = None;
            return false;
        }
        tab.zoomed = Some(pane_id.to_owned());
        tab.focus(pane_id);
        true
    }

    // ---- Sub-agent Peek / Keep / Park ----

    pub fn peek_sub_agent(&mut self, qualified_addr: &str) -> Result<(), CoreError> {
        if !self.live.contains_key(qualified_addr) {
            return Err(CoreError::TerminalNotFound(qualified_addr.to_owned()));
        }
        self.peeking_terminal = Some(qualified_addr.to_owned());
        Ok(())
    }

    pub fn clear_peek(&mut self) {
        self.peeking_terminal = None;
    }

    pub fn peeking_terminal(&self) -> Option<&str> {
        self.peeking_terminal.as_deref()
    }

    /// Promotes a live Sub-agent (or unplaced terminal) into a full Tab or split Pane.
    pub fn keep_sub_agent(
        &mut self,
        qualified_addr: &str,
        placement: KeepPlacement,
    ) -> Result<String, CoreError> {
        if let Some(existing_pane) = self.pane_of(qualified_addr) {
            self.focus_pane(&existing_pane);
            return Ok(existing_pane);
        }
        let term = self
            .live
            .get(qualified_addr)
            .cloned()
            .ok_or_else(|| CoreError::TerminalNotFound(qualified_addr.to_owned()))?;
        let machine_id = machine_of(qualified_addr)
            .ok_or_else(|| CoreError::InvalidOperation("terminal address lacks machine prefix".into()))?
            .to_owned();

        // Pick parent's space if available, else active space on the same machine, else any space on the machine.
        let parent_space_id = term
            .parent
            .as_deref()
            .map(|p| qualify(p, Some(&machine_id)))
            .and_then(|qp| self.pane_of(&qp))
            .and_then(|pane| self.space_of(&pane).map(|s| s.id.clone()));

        let target_space_id = parent_space_id
            .or_else(|| {
                self.active_space()
                    .filter(|s| s.machine_id == machine_id)
                    .map(|s| s.id.clone())
            })
            .or_else(|| {
                self.spaces
                    .iter()
                    .find(|s| s.machine_id == machine_id)
                    .map(|s| s.id.clone())
            })
            .ok_or_else(|| CoreError::SpaceNotFound(machine_id.clone()))?;

        let pane_id = qualify(&fresh_random_id("p"), Some(&machine_id));
        let tab_name = term
            .name
            .clone()
            .filter(|s| !s.is_empty())
            .or_else(|| term.template.clone())
            .unwrap_or_else(|| local(qualified_addr, Some(&machine_id)).to_owned());

        let result_pane = match placement {
            KeepPlacement::NewTab => {
                let tid = self.create_tab(
                    &target_space_id,
                    None,
                    &tab_name,
                    &pane_id,
                    qualified_addr,
                )?;
                self.select_tab(&tid);
                pane_id
            }
            KeepPlacement::SplitRight | KeepPlacement::SplitDown => {
                let axis = if placement == KeepPlacement::SplitRight {
                    LayoutAxis::Row
                } else {
                    LayoutAxis::Column
                };
                let target_pane = self
                    .space(&target_space_id)
                    .and_then(|s| s.active_tab())
                    .and_then(|t| t.focused_pane())
                    .ok_or_else(|| CoreError::PaneNotFound(target_space_id.clone()))?;
                self.split_pane(&target_pane, axis, Some(pane_id), qualified_addr)?
            }
        };
        self.parked_pending.remove(qualified_addr);
        self.peeking_terminal = None;
        Ok(result_pane)
    }

    /// Detaches/parks a terminal out of its Pane without killing the running process.
    pub fn park_sub_agent(&mut self, qualified_addr: &str) -> Result<bool, CoreError> {
        self.parked_pending.insert(qualified_addr.to_owned());
        if self.peeking_terminal.as_deref() == Some(qualified_addr) {
            self.peeking_terminal = None;
        }
        let Some(pane_id) = self.pane_of(qualified_addr) else {
            return Ok(false);
        };
        let _ = self.close_pane(&pane_id)?;
        Ok(true)
    }

    // ---- Terminal Snapshot / Event Stream Ingestion + Alerts ----

    /// Replaces the tracked live terminals for `machine_id` and returns any edge-triggered alerts.
    pub fn apply_terminal_snapshot(
        &mut self,
        machine_id: &str,
        terminals: Vec<Terminal>,
    ) -> Vec<AlertEvent> {
        let snap = SubscribeResult {
            seq: self
                .event_states
                .get(machine_id)
                .map(|s| s.seq())
                .unwrap_or(0),
            terminals,
            channel: None,
        };
        self.event_states
            .insert(machine_id.to_owned(), EventState::from_snapshot(snap));
        self.sync_from_event_state(machine_id)
    }

    /// Applies one `EventNotification` for `machine_id` and returns any edge-triggered alerts.
    pub fn apply_event_notification(
        &mut self,
        machine_id: &str,
        notification: EventNotification,
    ) -> Vec<AlertEvent> {
        let delta: EventApplyDelta = self
            .event_states
            .entry(machine_id.to_owned())
            .or_default()
            .apply(notification);
        if !delta.terminals_changed {
            return Vec::new();
        }
        self.sync_from_event_state(machine_id)
    }

    fn sync_from_event_state(&mut self, machine_id: &str) -> Vec<AlertEvent> {
        let prefix = format!("{machine_id}/");
        let snapshot: Vec<Terminal> = self
            .event_states
            .get(machine_id)
            .map(|s| s.live_terminals().into_iter().cloned().collect())
            .unwrap_or_default();

        self.live.retain(|addr, _| !addr.starts_with(&prefix));
        let mut live_keys = HashSet::new();
        let mut alerts = Vec::new();
        let emit_alerts = self.listed_once.contains(machine_id);
        let now_ms = self.clock.now_ms();

        for term in snapshot {
            let qaddr = qualify(&term.address, Some(machine_id));
            live_keys.insert(qaddr.clone());
            self.just_born.remove(&qaddr);
            if space_label(&term.labels).is_none() {
                self.parked_pending.remove(&qaddr);
            }

            let word = term
                .status
                .as_ref()
                .map(|s| s.state.as_str().to_owned())
                .filter(|w| w != "clear");
            let app = term
                .status
                .as_ref()
                .map(|s| s.app.clone())
                .filter(|a| !a.is_empty());
            let blocked_kind = term.status.as_ref().and_then(|s| s.kind.clone());
            let progress = term.status.as_ref().and_then(|s| s.progress);
            let msg = term
                .status
                .as_ref()
                .map(|s| s.msg.clone())
                .unwrap_or_default();
            let pinned = is_pinned(&term.labels);
            let parent = term.parent.as_deref().map(|p| qualify(p, Some(machine_id)));
            let label_seen = seen_turn(&term.labels);
            let effective_seen = max_opt(label_seen, self.written_seen.get(&qaddr).copied());
            let looking = self.is_actively_viewing(&qaddr);

            let prev_word = self.agents.get(&qaddr).and_then(|a| a.word.clone());
            let is_sub_agent = parent.is_some() && self.pane_of(&qaddr).is_none();

            // Check status transition for Alert & Settled auto-wake before mutating word.
            if let Some(alert_kind) =
                compute_alert_transition(prev_word.as_deref(), word.as_deref(), looking)
            {
                let in_our_workspace = self.pane_of(&qaddr).is_some()
                    || parent
                        .as_deref()
                        .and_then(|p| self.pane_of(&self.root_agent(p)))
                        .is_some();

                // Always auto-wake settled tabs when an agent or its sub-agent needs attention or finishes unread.
                if in_our_workspace
                    && let Some(tab_id) = self.tab_id_of_root_agent(&qaddr)
                {
                    self.unsettle_tab(&tab_id);
                }

                // Suppress alert if sub-agent, outside workspace, initial snapshot, actively viewing, or duplicate.
                if emit_alerts
                    && !is_sub_agent
                    && self.pane_of(&qaddr).is_some()
                    && !looking
                {
                    let dedup_key = (
                        machine_id.to_owned(),
                        term.address.clone(),
                        term.turn,
                        alert_kind,
                    );
                    if self.fired_alerts.insert(dedup_key) {
                        let display_name = term
                            .name
                            .as_deref()
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned)
                            .or_else(|| app.as_deref().map(agent_display_name))
                            .unwrap_or_else(|| "Agent".into());
                        let title = match alert_kind {
                            AlertKind::Blocked => format!("{display_name} needs you"),
                            AlertKind::Done => format!("{display_name} finished"),
                        };
                        let body = self.place_label_for(&qaddr);
                        alerts.push(AlertEvent {
                            machine_id: machine_id.to_owned(),
                            terminal_addr: term.address.clone(),
                            qualified_terminal: qaddr.clone(),
                            turn: term.turn,
                            kind: alert_kind,
                            title,
                            body,
                            timestamp_ms: now_ms,
                        });
                    }
                }
            }

            let agent = self
                .agents
                .entry(qaddr.clone())
                .or_insert_with(|| AgentState {
                    seen: true,
                    ..Default::default()
                });
            if agent.word != word {
                let was_busy = matches!(
                    agent.word.as_deref(),
                    Some("working" | "blocked" | "error")
                );
                match word.as_deref() {
                    Some("working" | "blocked" | "error") => agent.seen = true,
                    Some(_) if was_busy => agent.seen = looking,
                    Some("done") => agent.seen = looking,
                    _ => {}
                }
                agent.word = word;
                self.seq += 1;
                agent.seq = self.seq;
                agent.since_ms = term.status_ms.filter(|&ms| ms > 0).unwrap_or(now_ms);
            }
            agent.app = app.or(agent.app.take());
            agent.blocked_kind = blocked_kind;
            agent.progress = progress;
            agent.title = term.title.clone();
            agent.msg = msg;
            agent.turn = term.turn;
            agent.seen_turn = effective_seen;
            agent.pinned = pinned;
            agent.parent = parent;
            agent.reported = term.reported || agent.word.is_some();

            // Wake settled tab if unread turn advanced on a settled tab.
            if self.agent_effective_status(&qaddr) == Some("done")
                && let Some(tab_id) = self.tab_id_of_root_agent(&qaddr)
                && emit_alerts
            {
                self.unsettle_tab(&tab_id);
            }

            self.live.insert(qaddr, term);
        }

        // Prune stale written_seen entries for removed terminals on this machine.
        self.written_seen
            .retain(|k, _| !k.starts_with(&prefix) || live_keys.contains(k));
        self.listed_once.insert(machine_id.to_owned());
        alerts
    }

    fn is_actively_viewing(&self, qualified_addr: &str) -> bool {
        if !self.app_foreground {
            return false;
        }
        if self.peeking_terminal.as_deref() == Some(qualified_addr) {
            return true;
        }
        self.focused_terminal().as_deref() == Some(qualified_addr)
    }

    fn root_agent(&self, qualified_addr: &str) -> String {
        let mut cur = qualified_addr.to_owned();
        let mut visited = HashSet::new();
        while let Some(parent) = self
            .agents
            .get(&cur)
            .and_then(|a| a.parent.as_deref())
            .filter(|p| !p.is_empty())
        {
            if !visited.insert(cur.clone()) {
                break;
            }
            cur = parent.to_owned();
        }
        cur
    }

    fn tab_id_of_root_agent(&self, qualified_addr: &str) -> Option<String> {
        let root = self.root_agent(qualified_addr);
        let pane = self.pane_of(&root)?;
        self.tab_of(&pane).map(|t| t.id.clone())
    }

    fn place_label_for(&self, qualified_addr: &str) -> Option<String> {
        let root = self.root_agent(qualified_addr);
        let pane = self.pane_of(&root)?;
        let space = self.space_of(&pane)?;
        let tab = self.tab_of(&pane)?;
        Some(format!(
            "{} / {}",
            self.space_display_name(space),
            Self::tab_display_name(space, tab)
        ))
    }

    // ---- Seen / Unread / Pinned Label Helpers ----

    /// Computes monotonic `herdr.seen` label patch if missing or strictly below terminal's turn.
    /// Missing `herdr.seen` (`None`) is distinct from `Some(0)` and triggers a write even at turn 0.
    pub fn compute_raise_seen_patch(
        &self,
        qualified_addr: &str,
    ) -> Option<BTreeMap<String, String>> {
        let term = self.live.get(qualified_addr)?;
        let written = self.written_seen.get(qualified_addr).copied();
        let effective_seen = max_opt(seen_turn(&term.labels), written);
        let effective_labels = match effective_seen {
            Some(v) => BTreeMap::from([(LABEL_SEEN.to_owned(), v.to_string())]),
            None => BTreeMap::new(),
        };
        raise_seen_patch(&effective_labels, term.turn)
    }

    /// Marks `qualified_addr` as seen locally and returns the `terminal.label` patch to write if needed.
    pub fn mark_terminal_seen(
        &mut self,
        qualified_addr: &str,
    ) -> Option<BTreeMap<String, String>> {
        let patch = self.compute_raise_seen_patch(qualified_addr);
        let turn = self
            .live
            .get(qualified_addr)
            .map(|t| t.turn)
            .or_else(|| self.agents.get(qualified_addr).map(|a| a.turn))
            .unwrap_or(0);
        if let Some(agent) = self.agents.get_mut(qualified_addr) {
            agent.seen = true;
            agent.seen_turn = Some(agent.seen_turn.map_or(turn, |s| s.max(turn)));
        }
        if patch.is_some() {
            self.written_seen.insert(qualified_addr.to_owned(), turn);
            if let Some(term) = self.live.get_mut(qualified_addr) {
                term.labels.insert(LABEL_SEEN.to_owned(), turn.to_string());
            }
        }
        patch
    }

    /// Marks `qualified_addr` as unread (`herdr.seen = turn - 1` when `turn > 0`) and returns label patch.
    pub fn mark_terminal_unread(
        &mut self,
        qualified_addr: &str,
    ) -> Option<BTreeMap<String, String>> {
        let turn = self
            .live
            .get(qualified_addr)
            .map(|t| t.turn)
            .or_else(|| self.agents.get(qualified_addr).map(|a| a.turn))
            .unwrap_or(0);
        let patch = mark_unread_patch(turn);
        if let Some(agent) = self.agents.get_mut(qualified_addr) {
            agent.seen = false;
            agent.seen_turn = turn.checked_sub(1);
        }
        if let Some(lowered) = turn.checked_sub(1) {
            self.written_seen.insert(qualified_addr.to_owned(), lowered);
            if let Some(term) = self.live.get_mut(qualified_addr) {
                term.labels
                    .insert(LABEL_SEEN.to_owned(), lowered.to_string());
            }
        } else {
            self.written_seen.remove(qualified_addr);
        }
        patch
    }

    /// Toggles `herdr.pinned` locally and returns the `terminal.label` patch (`"1"` or `""`).
    pub fn toggle_pinned(
        &mut self,
        qualified_addr: &str,
        pinned: bool,
    ) -> BTreeMap<String, String> {
        if let Some(agent) = self.agents.get_mut(qualified_addr) {
            agent.pinned = pinned;
        }
        if let Some(term) = self.live.get_mut(qualified_addr) {
            if pinned {
                term.labels.insert(LABEL_PINNED.to_owned(), "1".to_owned());
            } else {
                term.labels.remove(LABEL_PINNED);
            }
        }
        set_pinned_patch(pinned)
    }

    /// Effective attention status of an Agent (`blocked`, `done`, `working`, `idle`, or `None`).
    pub fn agent_effective_status(&self, qualified_addr: &str) -> Option<&'static str> {
        let a = self.agents.get(qualified_addr)?;
        let word = a.word.as_deref()?;
        Some(match word {
            "working" => "working",
            "blocked" | "error" => "blocked",
            _ if a
                .seen_turn
                .map_or(!a.seen, |seen_turn| a.turn > seen_turn) =>
            {
                "done"
            }
            _ => "idle",
        })
    }

    /// Most urgent effective status across a Tab's Panes and their unkept Sub-agents.
    pub fn tab_rollup_status(&self, tab: &Tab) -> Option<&'static str> {
        let addrs = terminal_addresses(&tab.root);
        let mut best: Option<&'static str> = None;
        for addr in &addrs {
            if let Some(st) = self.agent_effective_status(addr)
                && status_priority(Some(st)) > status_priority(best)
            {
                best = Some(st);
            }
            for (_, sub) in self.sub_agents_of(addr) {
                let st = self.sub_agent_bubble_status(&sub.address, addr);
                if let Some(st) = st
                    && status_priority(Some(st)) > status_priority(best)
                {
                    best = Some(st);
                }
            }
        }
        best
    }

    fn sub_agents_of(&self, parent_qualified: &str) -> Vec<(String, &Terminal)> {
        let mut out = Vec::new();
        self.collect_sub_agents(parent_qualified, &mut HashSet::new(), &mut out);
        out
    }

    fn collect_sub_agents<'a>(
        &'a self,
        parent_qualified: &str,
        visited: &mut HashSet<String>,
        out: &mut Vec<(String, &'a Terminal)>,
    ) {
        let mut kids: Vec<(&String, &Terminal)> = self
            .live
            .iter()
            .filter(|(addr, term)| {
                let Some(m) = machine_of(addr) else {
                    return false;
                };
                term.parent
                    .as_deref()
                    .is_some_and(|p| qualify(p, Some(m)) == parent_qualified)
            })
            .collect();
        kids.sort_by(|a, b| a.0.cmp(b.0));
        for (qaddr, term) in kids {
            if visited.insert(qaddr.clone()) {
                out.push((qaddr.clone(), term));
                self.collect_sub_agents(qaddr, visited, out);
            }
        }
    }

    fn sub_agent_bubble_status(&self, raw_addr: &str, parent_qualified: &str) -> Option<&'static str> {
        let m = machine_of(parent_qualified)?;
        let qaddr = qualify(raw_addr, Some(m));
        let st = self.sub_agent_display_status(&qaddr)?;
        // A helper's done does not pull a working parent out of Working.
        if st == "done" {
            Some("idle")
        } else {
            Some(st)
        }
    }

    fn sub_agent_display_status(&self, qualified_addr: &str) -> Option<&'static str> {
        if self.pane_of(qualified_addr).is_some() {
            return self.agent_effective_status(qualified_addr);
        }
        let word = self.agents.get(qualified_addr)?.word.as_deref()?;
        Some(match word {
            "error" | "blocked" => "blocked",
            "working" => "working",
            "done" | "idle" => "idle",
            _ => "idle",
        })
    }

    // ---- Unified Inbox Projection & agent.next / agent.prev ----

    /// Projects all reporting Agents across connected Machines into the unified Inbox.
    pub fn project_inbox(&self, sort_mode: InboxSortMode) -> InboxProjection {
        let focused_addr = self.focused_terminal();
        let mut raw_items: Vec<InboxItem> = Vec::new();
        let mut seen_qaddrs: HashSet<String> = HashSet::new();
        let mut nested_sub_addrs: HashSet<String> = HashSet::new();

        // Collect all reporting terminals placed in non-settled tabs (or settled if blocked/done).
        for space in &self.spaces {
            let space_name = self.space_display_name(space);
            for tab in &space.tabs {
                let tab_name = Self::tab_display_name(space, tab);
                for node in list_terminals(&tab.root) {
                    let Some(qaddr) = terminal_of_node(node) else {
                        continue;
                    };
                    if !seen_qaddrs.insert(qaddr.to_owned()) {
                        continue;
                    }
                    let Some(status) = self.agent_effective_status(qaddr) else {
                        continue;
                    };
                    if tab.settled.is_some() && !matches!(status, "blocked" | "done") {
                        continue;
                    }
                    let Some(agent) = self.agents.get(qaddr) else {
                        continue;
                    };
                    let term = self.live.get(qaddr);
                    let argv = term.map(|t| t.argv.as_slice()).unwrap_or(&[]);
                    let program = resolve_program(agent.app.as_deref(), argv);

                    let mut sub_agents = Vec::new();
                    let mut effective_rank = status_priority(Some(status));
                    for (sub_qaddr, sub_term) in self.sub_agents_of(qaddr) {
                        nested_sub_addrs.insert(sub_qaddr.clone());
                        let kept = self.pane_of(&sub_qaddr).is_some();
                        let sub_st = self
                            .sub_agent_display_status(&sub_qaddr)
                            .unwrap_or("idle");
                        let bubble_st = if sub_st == "done" { "idle" } else { sub_st };
                        effective_rank = effective_rank.max(status_priority(Some(bubble_st)));
                        let sub_app = self
                            .agents
                            .get(&sub_qaddr)
                            .and_then(|a| a.app.as_deref());
                        let sub_prog = resolve_program(sub_app, &sub_term.argv);
                        let sub_name = sub_term
                            .name
                            .clone()
                            .filter(|s| !s.is_empty())
                            .or_else(|| sub_term.template.clone())
                            .unwrap_or_else(|| sub_prog.name.clone());
                        sub_agents.push(InboxSubAgent {
                            machine_id: space.machine_id.clone(),
                            terminal_addr: sub_term.address.clone(),
                            qualified_terminal: sub_qaddr,
                            name: sub_name,
                            status: sub_st.to_owned(),
                            bucket: InboxBucket::from_status(sub_st),
                            kept,
                            program: sub_prog,
                        });
                    }

                    let effective_bucket = match effective_rank {
                        4 => InboxBucket::NeedsYou,
                        3 => InboxBucket::Done,
                        2 => InboxBucket::Working,
                        _ => InboxBucket::Idle,
                    };
                    let title = if !agent.title.is_empty() {
                        agent.title.clone()
                    } else if !tab.name.is_empty() {
                        tab.name.clone()
                    } else {
                        program.name.clone()
                    };
                    let local_addr = local(qaddr, Some(&space.machine_id)).to_owned();

                    raw_items.push(InboxItem {
                        machine_id: space.machine_id.clone(),
                        terminal_addr: local_addr,
                        qualified_terminal: qaddr.to_owned(),
                        space_id: space.id.clone(),
                        space_name: space_name.clone(),
                        tab_id: tab.id.clone(),
                        tab_name: tab_name.clone(),
                        pane_id: node.id.clone(),
                        title,
                        status: status.to_owned(),
                        effective_bucket,
                        blocked_kind: agent.blocked_kind.clone(),
                        progress: agent.progress,
                        pinned: agent.pinned,
                        unread: status == "done",
                        focused: focused_addr.as_deref() == Some(qaddr),
                        since_ms: agent.since_ms,
                        seq: agent.seq,
                        program,
                        sub_agents,
                    });
                }
            }
        }

        // Kept sub-agents shown under their parent don't duplicate at top level unless pinned.
        raw_items.retain(|item| item.pinned || !nested_sub_addrs.contains(&item.qualified_terminal));

        let needs_you_count = raw_items
            .iter()
            .filter(|i| i.effective_bucket == InboxBucket::NeedsYou)
            .count();
        let done_count = raw_items
            .iter()
            .filter(|i| i.effective_bucket == InboxBucket::Done)
            .count();

        let mut pinned: Vec<InboxItem> = raw_items.iter().filter(|i| i.pinned).cloned().collect();
        let mut unpinned: Vec<InboxItem> =
            raw_items.into_iter().filter(|i| !i.pinned).collect();

        let cmp_priority = |a: &InboxItem, b: &InboxItem| {
            (b.effective_bucket as u8)
                .cmp(&(a.effective_bucket as u8))
                .then_with(|| b.since_ms.cmp(&a.since_ms))
                .then_with(|| b.seq.cmp(&a.seq))
                .then_with(|| a.qualified_terminal.cmp(&b.qualified_terminal))
        };

        pinned.sort_by(cmp_priority);
        if sort_mode == InboxSortMode::Priority {
            unpinned.sort_by(cmp_priority);
        }

        let mut sections: Vec<InboxSection> = Vec::new();
        for item in unpinned {
            match sort_mode {
                InboxSortMode::Priority => {
                    let sec_id = format!("sec-{}", item.effective_bucket as u8);
                    if let Some(last) = sections.last_mut().filter(|s| s.id == sec_id) {
                        last.items.push(item);
                    } else {
                        sections.push(InboxSection {
                            id: sec_id,
                            label: item.effective_bucket.label().to_owned(),
                            bucket: item.effective_bucket,
                            items: vec![item],
                        });
                    }
                }
                InboxSortMode::GroupedBySpace => {
                    let sec_id = format!("sp-{}", item.space_id);
                    if let Some(last) = sections.last_mut().filter(|s| s.id == sec_id) {
                        if item.effective_bucket > last.bucket {
                            last.bucket = item.effective_bucket;
                        }
                        last.items.push(item);
                    } else {
                        sections.push(InboxSection {
                            id: sec_id,
                            label: item.space_name.clone(),
                            bucket: item.effective_bucket,
                            items: vec![item],
                        });
                    }
                }
            }
        }

        let mut order = Vec::new();
        for item in &pinned {
            order.push(item.qualified_terminal.clone());
        }
        for sec in &sections {
            for item in &sec.items {
                order.push(item.qualified_terminal.clone());
            }
        }

        InboxProjection {
            sort_mode,
            pinned,
            sections,
            order,
            needs_you_count,
            done_count,
        }
    }

    /// Navigates to the next Agent in Inbox order and focuses its Pane.
    pub fn agent_next(&mut self, sort_mode: InboxSortMode) -> Option<String> {
        self.step_agent(sort_mode, true)
    }

    /// Navigates to the previous Agent in Inbox order and focuses its Pane.
    pub fn agent_prev(&mut self, sort_mode: InboxSortMode) -> Option<String> {
        self.step_agent(sort_mode, false)
    }

    fn step_agent(&mut self, sort_mode: InboxSortMode, forward: bool) -> Option<String> {
        let proj = self.project_inbox(sort_mode);
        if proj.order.is_empty() {
            return None;
        }
        let current = self.focused_terminal().map(|a| self.root_agent(&a));
        let n = proj.order.len();
        let next_idx = match current
            .as_deref()
            .and_then(|c| proj.order.iter().position(|a| a == c))
        {
            Some(i) if forward => (i + 1) % n,
            Some(i) => (i + n - 1) % n,
            None if forward => 0,
            None => n - 1,
        };
        let target = proj.order[next_idx].clone();
        if let Some(pane_id) = self.pane_of(&target) {
            self.focus_pane(&pane_id);
        }
        Some(target)
    }

    // ---- Layout Reconciliation & Per-Machine `doc("herdr-app")` Mirror ----

    /// Reconciles local layout against live terminals on `machine_id`:
    /// prunes dead panes and adopts orphan terminals carrying `herdr.space` / `herdr.tab`.
    pub fn reconcile_machine(&mut self, machine_id: &str, doc_available: bool) -> ReconcileReport {
        let mut report = ReconcileReport::default();

        // 1. Prune dead panes on this machine.
        let dead_panes: Vec<String> = self
            .spaces
            .iter()
            .filter(|s| s.machine_id == machine_id)
            .flat_map(|s| s.tabs.iter())
            .flat_map(|t| list_terminals(&t.root))
            .filter_map(|n| {
                let addr = terminal_of_node(n)?;
                if !self.live.contains_key(addr) && !self.just_born.contains(addr) {
                    Some(n.id.clone())
                } else {
                    None
                }
            })
            .collect();

        for pane_id in dead_panes {
            if self.close_pane(&pane_id).is_ok() {
                report.pruned_panes.push(pane_id);
                report.changed = true;
            }
        }

        // 2. Adopt orphan live terminals with `herdr.space` (and optional `herdr.tab`).
        if !doc_available {
            return report;
        }
        let prefix = format!("{machine_id}/");
        let mut orphans: Vec<(String, String, Option<String>, String)> = self
            .live
            .iter()
            .filter(|(qaddr, _)| {
                qaddr.starts_with(&prefix)
                    && self.pane_of(qaddr).is_none()
                    && !self.parked_pending.contains(*qaddr)
            })
            .filter_map(|(qaddr, term)| {
                let sp = space_label(&term.labels)?;
                let tb = tab_label(&term.labels).map(|t| qualify(t, Some(machine_id)));
                let cwd = term
                    .foreground
                    .as_ref()
                    .map(|fg| fg.cwd.clone())
                    .filter(|c| !c.is_empty())
                    .unwrap_or_else(|| term.cwd.clone());
                Some((qaddr.clone(), qualify(sp, Some(machine_id)), tb, cwd))
            })
            .collect();
        orphans.sort_by(|a, b| a.0.cmp(&b.0));

        for (qaddr, space_id, tab_opt, cwd) in orphans {
            let pane_id = qualify(&fresh_random_id("p"), Some(machine_id));
            if let Some(ref tab_id) = tab_opt
                && let Some(existing_tab) = self.tab(tab_id)
                && let Some(first_pane) = list_panes(&existing_tab.root).first().map(|n| n.id.clone())
            {
                let _ = self.split_pane(&first_pane, LayoutAxis::Row, Some(pane_id), &qaddr);
            } else if self.space(&space_id).is_some() {
                let tid = tab_opt.unwrap_or_else(|| qualify(&fresh_random_id("tb"), Some(machine_id)));
                let space = self.space_mut(&space_id).unwrap();
                space.tabs.push(Tab::new(&tid, "", &pane_id, &qaddr));
            } else {
                let tid = tab_opt.unwrap_or_else(|| qualify(&fresh_random_id("tb"), Some(machine_id)));
                let had_active = self.active_space.is_some();
                let tab = Tab::new(&tid, "", &pane_id, &qaddr);
                self.spaces.push(Space {
                    id: space_id.clone(),
                    name: String::new(),
                    folder: cwd,
                    machine_id: machine_id.to_owned(),
                    active_tab: Some(tid),
                    tabs: vec![tab],
                    rest: Map::new(),
                });
                self.order_spaces();
                if !had_active {
                    self.active_space = Some(space_id);
                }
            }
            report.adopted_terminals.push(qaddr);
            report.changed = true;
        }

        report
    }

    /// Captures a single Machine's spaces into a local-ID `Document` preserving all unknown fields.
    pub fn capture_machine_doc(&self, machine_id: &str) -> Document {
        let strip = |id: &str| local(id, Some(machine_id)).to_owned();
        let spaces = self
            .spaces
            .iter()
            .filter(|s| s.machine_id == machine_id)
            .map(|s| SharedSpace {
                id: strip(&s.id),
                name: s.name.clone(),
                folder: s.folder.clone(),
                tabs: s
                    .tabs
                    .iter()
                    .map(|t| {
                        let mut root = t.root.clone();
                        root.map_identities(&strip);
                        SharedTab {
                            id: strip(&t.id),
                            name: t.name.clone(),
                            root,
                            rest: t.rest.clone(),
                        }
                    })
                    .collect(),
                rest: s.rest.clone(),
            })
            .collect();

        Document {
            spaces,
            rest: self
                .machine_doc_rest
                .get(machine_id)
                .cloned()
                .unwrap_or_default(),
        }
    }

    /// Replaces a single Machine's spaces from a fetched `Document`, preserving local view choices.
    pub fn replace_machine_doc(&mut self, machine_id: &str, doc: &Document) {
        // Snapshot client-private view choices before replacing.
        let prev_active_space = self.active_space.clone();
        let prev_space_tabs: HashMap<String, Option<String>> = self
            .spaces
            .iter()
            .filter(|s| s.machine_id == machine_id)
            .map(|s| (s.id.clone(), s.active_tab.clone()))
            .collect();
        #[derive(Clone, Default)]
        struct TabViewBackup {
            focused: Option<String>,
            before: Vec<String>,
            zoomed: Option<String>,
            settled: Option<u64>,
        }
        let prev_tab_views: HashMap<String, TabViewBackup> = self
            .spaces
            .iter()
            .filter(|s| s.machine_id == machine_id)
            .flat_map(|s| s.tabs.iter())
            .map(|t| {
                (
                    t.id.clone(),
                    TabViewBackup {
                        focused: t.focused.clone(),
                        before: t.before.clone(),
                        zoomed: t.zoomed.clone(),
                        settled: t.settled,
                    },
                )
            })
            .collect();

        self.machine_doc_rest
            .insert(machine_id.to_owned(), doc.rest.clone());

        let at = self
            .spaces
            .iter()
            .position(|s| s.machine_id == machine_id)
            .unwrap_or(self.spaces.len());
        self.spaces.retain(|s| s.machine_id != machine_id);

        let qual = |id: &str| qualify(id, Some(machine_id));
        let new_spaces: Vec<Space> = doc
            .spaces
            .iter()
            .map(|s| {
                let sid = qual(&s.id);
                let tabs: Vec<Tab> = s
                    .tabs
                    .iter()
                    .map(|t| {
                        let tid = qual(&t.id);
                        let mut root = t.root.clone();
                        root.map_identities(&qual);
                        let backup = prev_tab_views.get(&tid).cloned().unwrap_or_default();
                        let mut focused = backup.focused.filter(|id| find_node(&root, id).is_some());
                        if focused.is_none() {
                            focused = list_panes(&root).first().map(|n| n.id.clone());
                        }
                        let mut before = backup.before;
                        before.retain(|id| find_node(&root, id).is_some());
                        let zoomed = backup.zoomed.filter(|id| {
                            list_panes(&root).len() >= 2 && find_node(&root, id).is_some()
                        });
                        let settled = backup.settled;
                        Tab {
                            id: tid,
                            name: t.name.clone(),
                            root,
                            focused,
                            before,
                            zoomed,
                            settled,
                            rest: t.rest.clone(),
                        }
                    })
                    .collect();

                let active_tab = prev_space_tabs
                    .get(&sid)
                    .cloned()
                    .flatten()
                    .filter(|id| tabs.iter().any(|t| &t.id == id))
                    .or_else(|| tabs.first().map(|t| t.id.clone()));

                Space {
                    id: sid,
                    name: s.name.clone(),
                    folder: s.folder.clone(),
                    machine_id: machine_id.to_owned(),
                    tabs,
                    active_tab,
                    rest: s.rest.clone(),
                }
            })
            .collect();

        self.spaces.splice(at..at, new_spaces);
        self.order_spaces();

        self.active_space = prev_active_space
            .filter(|id| self.space(id).is_some())
            .or_else(|| self.spaces.first().map(|s| s.id.clone()));
    }

    /// Removes all spaces and live state associated with a disconnected/removed machine.
    pub fn remove_machine_state(&mut self, machine_id: &str) {
        let prefix = format!("{machine_id}/");
        self.spaces.retain(|s| s.machine_id != machine_id);
        self.live.retain(|k, _| !k.starts_with(&prefix));
        self.agents.retain(|k, _| !k.starts_with(&prefix));
        self.written_seen.retain(|k, _| !k.starts_with(&prefix));
        self.event_states.remove(machine_id);
        self.machine_doc_rest.remove(machine_id);
        self.listed_once.remove(machine_id);
        if self
            .active_space
            .as_deref()
            .is_some_and(|id| self.space(id).is_none())
        {
            self.active_space = self.spaces.first().map(|s| s.id.clone());
        }
    }
}

/// Runs an optimistic compare-and-swap read-modify-write loop on `doc("herdr-app")` over any `CoreTransport`.
pub async fn sync_machine_doc_cas<T, F>(
    transport: &T,
    on: Option<&str>,
    max_attempts: usize,
    mutator: F,
) -> Result<(Document, u64), CoreError>
where
    T: CoreTransport + ?Sized,
    F: FnMut(&mut Document) -> CasDecision,
{
    anywhere_protocol::run_doc_cas(
        anywhere_protocol::DocCasConfig { max_attempts },
        || transport.doc_get(HERDR_APP_DOC, on),
        |value, version| transport.doc_set(HERDR_APP_DOC, value, version, on),
        |err| matches!(err, CoreError::Protocol(ProtocolError::Rpc(rpc)) if rpc.is_conflict()),
        mutator,
    )
    .await
}

// ---- Pure Helper Functions & Layout Tree Operations ----

pub fn status_priority(status: Option<&str>) -> u8 {
    match status {
        Some("blocked" | "error") => 4,
        Some("done") => 3,
        Some("working") => 2,
        Some("idle") => 1,
        _ => 0,
    }
}

/// Attention edge transition rule: entering blocked/error rings Blocked;
/// leaving working/blocked/error to non-busy rings Done when not actively viewing.
pub fn compute_alert_transition(
    prev: Option<&str>,
    new: Option<&str>,
    looking: bool,
) -> Option<AlertKind> {
    let is_blocked = |w: Option<&str>| matches!(w, Some("blocked" | "error"));
    let is_busy = |w: Option<&str>| matches!(w, Some("working" | "blocked" | "error"));
    if is_blocked(new) && !is_blocked(prev) {
        Some(AlertKind::Blocked)
    } else if is_busy(prev) && new.is_some() && !is_busy(new) && !looking {
        Some(AlertKind::Done)
    } else {
        None
    }
}

pub fn folder_name(path: &str, home: &str) -> String {
    let full = path;
    let path = path.trim_end_matches(['/', '\\']);
    let home = home.trim_end_matches(['/', '\\']);
    if full.is_empty() || (!home.is_empty() && path == home) {
        return "~".into();
    }
    if path.is_empty() {
        return full[..1].to_owned();
    }
    path.rsplit(['/', '\\'])
        .find(|s| !s.is_empty())
        .unwrap_or(path)
        .to_owned()
}

fn machine_of(qualified_id: &str) -> Option<&str> {
    qualified_id.split_once('/').map(|(m, _)| m)
}

fn max_opt(a: Option<u64>, b: Option<u64>) -> Option<u64> {
    match (a, b) {
        (Some(x), Some(y)) => Some(x.max(y)),
        (Some(x), None) | (None, Some(x)) => Some(x),
        (None, None) => None,
    }
}

fn is_block(node: &LayoutNode) -> bool {
    matches!(node.kind, LayoutKind::Block { .. })
}

pub fn terminal_of_node(node: &LayoutNode) -> Option<&str> {
    match &node.kind {
        LayoutKind::Block {
            content: LayoutContent::Terminal { terminal },
        } => Some(terminal.as_str()),
        _ => None,
    }
}

pub fn find_node<'a>(node: &'a LayoutNode, id: &str) -> Option<&'a LayoutNode> {
    if node.id == id {
        return Some(node);
    }
    for child in node.children() {
        if let Some(found) = find_node(child, id) {
            return Some(found);
        }
    }
    None
}

fn find_node_mut<'a>(node: &'a mut LayoutNode, id: &str) -> Option<&'a mut LayoutNode> {
    if node.id == id {
        return Some(node);
    }
    if let Some(children) = node.children_mut() {
        for child in children {
            if let Some(found) = find_node_mut(child, id) {
                return Some(found);
            }
        }
    }
    None
}

pub fn list_panes(node: &LayoutNode) -> Vec<&LayoutNode> {
    let mut out = Vec::new();
    collect_panes(node, &mut out);
    out
}

fn collect_panes<'a>(node: &'a LayoutNode, out: &mut Vec<&'a LayoutNode>) {
    if is_block(node) {
        out.push(node);
        return;
    }
    for child in node.children() {
        collect_panes(child, out);
    }
}

pub fn list_terminals(node: &LayoutNode) -> Vec<&LayoutNode> {
    list_panes(node)
        .into_iter()
        .filter(|n| terminal_of_node(n).is_some())
        .collect()
}

pub fn terminal_addresses(node: &LayoutNode) -> Vec<String> {
    list_terminals(node)
        .into_iter()
        .filter_map(|n| terminal_of_node(n).map(str::to_owned))
        .collect()
}

fn node_matches_axis(node: &LayoutNode, axis: LayoutAxis) -> bool {
    matches!(
        (&node.kind, axis),
        (LayoutKind::Row { .. }, LayoutAxis::Row)
            | (LayoutKind::Column { .. }, LayoutAxis::Column)
    )
}

fn split_node(
    node: &mut LayoutNode,
    target_id: &str,
    axis: LayoutAxis,
    new_block: LayoutNode,
    container_id: String,
) -> bool {
    let same_axis = node_matches_axis(node, axis);
    if let Some(children) = node.children_mut() {
        if let Some(pos) = children.iter().position(|c| c.id == target_id) {
            if same_axis {
                children.insert(pos + 1, new_block);
            } else {
                let existing = children.remove(pos);
                let wrapper = match axis {
                    LayoutAxis::Row => LayoutNode::row(container_id, vec![existing, new_block]),
                    LayoutAxis::Column => {
                        LayoutNode::column(container_id, vec![existing, new_block])
                    }
                };
                children.insert(pos, wrapper);
            }
            return true;
        }
        let mut block_opt = Some(new_block);
        let mut cid_opt = Some(container_id);
        for child in children.iter_mut() {
            if find_node(child, target_id).is_some() {
                return split_node(
                    child,
                    target_id,
                    axis,
                    block_opt.take().unwrap(),
                    cid_opt.take().unwrap(),
                );
            }
        }
    }
    false
}

fn swap_nodes(root: &mut LayoutNode, a_id: &str, b_id: &str) -> bool {
    let Some(a_clone) = find_node(root, a_id).cloned() else {
        return false;
    };
    let Some(b_clone) = find_node(root, b_id).cloned() else {
        return false;
    };
    replace_node_by_id(root, a_id, &b_clone, b_id, &a_clone);
    true
}

fn replace_node_by_id(
    node: &mut LayoutNode,
    a_id: &str,
    a_replacement: &LayoutNode,
    b_id: &str,
    b_replacement: &LayoutNode,
) {
    if node.id == a_id {
        *node = a_replacement.clone();
        return;
    }
    if node.id == b_id {
        *node = b_replacement.clone();
        return;
    }
    if let Some(children) = node.children_mut() {
        for child in children {
            replace_node_by_id(child, a_id, a_replacement, b_id, b_replacement);
        }
    }
}

fn remove_node(node: &mut LayoutNode, target_id: &str) -> Option<LayoutNode> {
    let children = node.children_mut()?;
    if let Some(pos) = children.iter().position(|c| c.id == target_id) {
        return Some(children.remove(pos));
    }
    let mut removed = None;
    let mut collapse_idx = None;
    for (idx, child) in children.iter_mut().enumerate() {
        if let Some(found) = remove_node(child, target_id) {
            removed = Some(found);
            if !is_block(child) && child.children().len() <= 1 {
                collapse_idx = Some(idx);
            }
            break;
        }
    }
    if let Some(idx) = collapse_idx {
        let mut container = children.remove(idx);
        if let Some(mut sub) = container.children_mut().and_then(|v| {
            if v.is_empty() {
                None
            } else {
                Some(v.remove(0))
            }
        }) {
            let _ = &mut sub;
            children.insert(idx, sub);
        }
    }
    removed
}

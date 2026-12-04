//! Lean, flat FFI data transfer objects for `flutter_rust_bridge v2`.

use anywhere_core::{
    AlertEvent, AlertKind, AppLifecycleState, AppSnapshot, AttachMode, AuthPrompt,
    AuthPromptField, AuthPromptKind, AuthResponse, ChangedFile, CommitResult, ConnectCredentials,
    CoreError, DiffLine, DirectoryListing, DisconnectHint, DiscoveredMachine, DiscoverySource,
    EasyTierNetworkRecord, FileDiff, FileEntry, FilePreview, HostKeyCertDetails, HostKeyDecision,
    HostKeyFailureReason, HostKeyPrompt, HostReadinessIssue, InboxBucket, InboxItem,
    InboxProjection, InboxSection, InboxSortMode, InboxSubAgent, JumpHostRecord, KeepPlacement,
    KeyBarMacro, KnownAgent, KnownAgentsBundle, LayoutAxis, LifecycleInput, MachineConnectionState,
    MachineConnectionStatus, PaneEdge, PaneSnapshot, ProgramInfo, RecentEntry, ReopenedTab,
    RepoStatus, SpaceColor, SpaceSnapshot, SshCredentialMetaRecord, SshProfileRecord, TabSnapshot,
    TerminalFrameOutput, ThemePreset, UserPreferences, VoiceEngine, WorktreeInfo,
    WorktreeRemovalCheck,
};
use anywhere_protocol::{
    InterruptResult, KeysResult, LayoutContent, LayoutKind, LayoutNode, PutResult, SendResult,
    TemplateInfo, local,
};
use anywhere_ssh::{
    CertValidityStatus, CertificateInfo, CertificateKind, CredentialSlotHint, GeneratedKeyPair,
    HopKind, ImportedJumpHost, ImportedSshProfile, KeyAlgorithm, RemoteOs, SecretText,
    SkippedHostEntry, SshConfigImportResult, SshCredential, SshError,
};
use anywhere_vt::{
    CellStyle, ClipboardLocation, ClipboardWriteEvent, CursorState, CursorStyle,
    DesktopNotification, DirtyKind, DirtyRow, ImageLayer, ImagePlacement, KeyAction, KeyCode,
    KeyInput, KittyImageFrame, KittyPlacementKind, LinkHit, LinkTarget, Modifiers, Rgb,
    ScrollViewport, SearchHighlight, SearchState, SearchStatus, SelectionAdjust, SelectionRange,
    StyledRun, TerminalFrameDelta, TerminalTheme, UnderlineStyle,
};
use std::fmt;

/// Structured FFI error returned to Dart callers.
// Dart shows errors with toString; without one a release build prints only the obfuscated class name.
#[flutter_rust_bridge::frb(dart_code = "
  @override
  String toString() => '[$code] $message';
")]
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiError {
    pub code: String,
    pub message: String,
}

impl FfiError {
    pub fn new(code: impl Into<String>, message: impl Into<String>) -> Self {
        Self {
            code: code.into(),
            message: message.into(),
        }
    }
}

impl fmt::Display for FfiError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "[{}] {}", self.code, self.message)
    }
}

impl std::error::Error for FfiError {}

impl From<CoreError> for FfiError {
    fn from(err: CoreError) -> Self {
        if let CoreError::Ssh(ssh_err) = err {
            return Self::from(ssh_err);
        }
        let code = match &err {
            CoreError::Protocol(_) => "protocol",
            CoreError::Ssh(_) => unreachable!(),
            CoreError::Vt(_) => "vt",
            CoreError::Storage(_) => "storage",
            CoreError::Json(_) => "json",
            CoreError::Io(_) => "io",
            CoreError::MachineNotFound(_) => "machine_not_found",
            CoreError::Offline(_) => "offline",
            CoreError::SpaceNotFound(_) => "space_not_found",
            CoreError::TabNotFound(_) => "tab_not_found",
            CoreError::PaneNotFound(_) => "pane_not_found",
            CoreError::TerminalNotFound(_) => "terminal_not_found",
            CoreError::Cancelled => "cancelled",
            CoreError::InvalidConfig(_) => "invalid_config",
            CoreError::InvalidOperation(_) => "invalid_operation",
            CoreError::UnsafeWorktreeRemoval { .. } => "unsafe_worktree_removal",
            CoreError::RemoteCommand(_) => "remote_command",
        };
        Self::new(code, err.to_string())
    }
}

impl From<SshError> for FfiError {
    fn from(err: SshError) -> Self {
        let code = format!("ssh_{:?}", err.stage()).to_ascii_lowercase();
        Self::new(code, err.to_string())
    }
}

// ---- Lifecycle & Machines ----

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiLifecycleInput {
    ForegroundActive,
    BackgroundGrace,
    Suspended,
}

impl From<FfiLifecycleInput> for LifecycleInput {
    fn from(v: FfiLifecycleInput) -> Self {
        match v {
            FfiLifecycleInput::ForegroundActive => Self::ForegroundActive,
            FfiLifecycleInput::BackgroundGrace => Self::BackgroundGrace,
            FfiLifecycleInput::Suspended => Self::Suspended,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiLifecycleKind {
    ForegroundActive,
    BackgroundGrace,
    Suspended,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiAppLifecycleState {
    pub kind: FfiLifecycleKind,
    pub started_ms: Option<u64>,
    pub expires_ms: Option<u64>,
}

impl From<AppLifecycleState> for FfiAppLifecycleState {
    fn from(value: AppLifecycleState) -> Self {
        match value {
            AppLifecycleState::ForegroundActive => Self {
                kind: FfiLifecycleKind::ForegroundActive,
                started_ms: None,
                expires_ms: None,
            },
            AppLifecycleState::BackgroundGrace {
                started_ms,
                expires_ms,
            } => Self {
                kind: FfiLifecycleKind::BackgroundGrace,
                started_ms: Some(started_ms),
                expires_ms: Some(expires_ms),
            },
            AppLifecycleState::Suspended => Self {
                kind: FfiLifecycleKind::Suspended,
                started_ms: None,
                expires_ms: None,
            },
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiMachineConnectionState {
    Disconnected,
    ConnectingJump,
    ConnectingTarget,
    VerifyingHostKey,
    Authenticating,
    Handshaking,
    Connected,
    Degraded,
    AuthPaused,
    Suspended,
}

impl From<MachineConnectionState> for FfiMachineConnectionState {
    fn from(v: MachineConnectionState) -> Self {
        match v {
            MachineConnectionState::Disconnected => Self::Disconnected,
            MachineConnectionState::ConnectingJump => Self::ConnectingJump,
            MachineConnectionState::ConnectingTarget => Self::ConnectingTarget,
            MachineConnectionState::VerifyingHostKey => Self::VerifyingHostKey,
            MachineConnectionState::Authenticating => Self::Authenticating,
            MachineConnectionState::Handshaking => Self::Handshaking,
            MachineConnectionState::Connected => Self::Connected,
            MachineConnectionState::Degraded => Self::Degraded,
            MachineConnectionState::AuthPaused => Self::AuthPaused,
            MachineConnectionState::Suspended => Self::Suspended,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiDisconnectHintKind {
    None,
    RebuiltConnect,
    AuthRequired,
    HostKeyVerification,
    HcMissing,
    NetworkError,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiMachineStatus {
    pub machine_id: String,
    pub name: String,
    pub state: FfiMachineConnectionState,
    pub hint_kind: FfiDisconnectHintKind,
    pub hint_label: Option<String>,
    pub core_id: Option<String>,
    pub is_direct: bool,
    pub enabled: bool,
    pub deduplicated_by: Option<String>,
    pub retry_attempt: u32,
    pub next_retry_at_ms: Option<u64>,
    pub last_inbound_ms: u64,
}

impl From<MachineConnectionStatus> for FfiMachineStatus {
    fn from(v: MachineConnectionStatus) -> Self {
        let hint_kind = match &v.hint {
            DisconnectHint::None => FfiDisconnectHintKind::None,
            DisconnectHint::RebuiltConnect => FfiDisconnectHintKind::RebuiltConnect,
            DisconnectHint::AuthRequired { .. } => FfiDisconnectHintKind::AuthRequired,
            DisconnectHint::HostKeyVerification { .. } => {
                FfiDisconnectHintKind::HostKeyVerification
            }
            DisconnectHint::HcMissing { .. } => FfiDisconnectHintKind::HcMissing,
            DisconnectHint::NetworkError { .. } => FfiDisconnectHintKind::NetworkError,
        };
        let hint_label = v.hint.display_label().map(str::to_owned);
        Self {
            machine_id: v.machine_id,
            name: v.name,
            state: v.state.into(),
            hint_kind,
            hint_label,
            core_id: v.core_id,
            is_direct: v.is_direct,
            enabled: v.enabled,
            deduplicated_by: v.deduplicated_by,
            retry_attempt: v.retry_attempt,
            next_retry_at_ms: v.next_retry_at_ms,
            last_inbound_ms: v.last_inbound_ms,
        }
    }
}

// ---- Spaces, Tabs, Panes, Layout, Inbox, Preferences ----

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiSpaceColorPreset {
    Slate,
    Indigo,
    Teal,
    Amber,
    Rose,
    Moss,
    Custom,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSpaceColor {
    pub preset: FfiSpaceColorPreset,
    pub custom_hex: Option<String>,
}

impl From<SpaceColor> for FfiSpaceColor {
    fn from(v: SpaceColor) -> Self {
        match v {
            SpaceColor::Slate => Self {
                preset: FfiSpaceColorPreset::Slate,
                custom_hex: None,
            },
            SpaceColor::Indigo => Self {
                preset: FfiSpaceColorPreset::Indigo,
                custom_hex: None,
            },
            SpaceColor::Teal => Self {
                preset: FfiSpaceColorPreset::Teal,
                custom_hex: None,
            },
            SpaceColor::Amber => Self {
                preset: FfiSpaceColorPreset::Amber,
                custom_hex: None,
            },
            SpaceColor::Rose => Self {
                preset: FfiSpaceColorPreset::Rose,
                custom_hex: None,
            },
            SpaceColor::Moss => Self {
                preset: FfiSpaceColorPreset::Moss,
                custom_hex: None,
            },
            SpaceColor::Custom(hex) => Self {
                preset: FfiSpaceColorPreset::Custom,
                custom_hex: Some(hex),
            },
        }
    }
}

impl From<FfiSpaceColor> for SpaceColor {
    fn from(v: FfiSpaceColor) -> Self {
        match v.preset {
            FfiSpaceColorPreset::Slate => Self::Slate,
            FfiSpaceColorPreset::Indigo => Self::Indigo,
            FfiSpaceColorPreset::Teal => Self::Teal,
            FfiSpaceColorPreset::Amber => Self::Amber,
            FfiSpaceColorPreset::Rose => Self::Rose,
            FfiSpaceColorPreset::Moss => Self::Moss,
            FfiSpaceColorPreset::Custom => Self::Custom(v.custom_hex.unwrap_or_default()),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiLayoutAxis {
    Row,
    Column,
}

impl From<FfiLayoutAxis> for LayoutAxis {
    fn from(v: FfiLayoutAxis) -> Self {
        match v {
            FfiLayoutAxis::Row => Self::Row,
            FfiLayoutAxis::Column => Self::Column,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiPaneEdge {
    Left,
    Right,
    Top,
    Bottom,
}

impl From<FfiPaneEdge> for PaneEdge {
    fn from(v: FfiPaneEdge) -> Self {
        match v {
            FfiPaneEdge::Left => Self::Left,
            FfiPaneEdge::Right => Self::Right,
            FfiPaneEdge::Top => Self::Top,
            FfiPaneEdge::Bottom => Self::Bottom,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiKeepPlacement {
    NewTab,
    SplitRight,
    SplitDown,
}

impl From<FfiKeepPlacement> for KeepPlacement {
    fn from(v: FfiKeepPlacement) -> Self {
        match v {
            FfiKeepPlacement::NewTab => Self::NewTab,
            FfiKeepPlacement::SplitRight => Self::SplitRight,
            FfiKeepPlacement::SplitDown => Self::SplitDown,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiInboxSortMode {
    Priority,
    GroupedBySpace,
}

impl From<InboxSortMode> for FfiInboxSortMode {
    fn from(v: InboxSortMode) -> Self {
        match v {
            InboxSortMode::Priority => Self::Priority,
            InboxSortMode::GroupedBySpace => Self::GroupedBySpace,
        }
    }
}

impl From<FfiInboxSortMode> for InboxSortMode {
    fn from(v: FfiInboxSortMode) -> Self {
        match v {
            FfiInboxSortMode::Priority => Self::Priority,
            FfiInboxSortMode::GroupedBySpace => Self::GroupedBySpace,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiInboxBucket {
    NeedsYou,
    Done,
    Working,
    Idle,
}

impl From<InboxBucket> for FfiInboxBucket {
    fn from(v: InboxBucket) -> Self {
        match v {
            InboxBucket::NeedsYou => Self::NeedsYou,
            InboxBucket::Done => Self::Done,
            InboxBucket::Working => Self::Working,
            InboxBucket::Idle => Self::Idle,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiLayoutNodeKind {
    Block,
    Row,
    Column,
    Stack,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiLayoutNode {
    pub id: String,
    pub kind: FfiLayoutNodeKind,
    pub terminal_addr: Option<String>,
    pub qualified_terminal: Option<String>,
    pub mod_name: Option<String>,
    pub active_child: Option<String>,
    pub children: Vec<FfiLayoutNode>,
}

impl FfiLayoutNode {
    pub fn from_layout(node: &LayoutNode, machine_id: &str) -> Self {
        match &node.kind {
            LayoutKind::Block { content } => {
                let (terminal_addr, qualified_terminal, mod_name) = match content {
                    LayoutContent::Terminal { terminal } => (
                        Some(local(terminal, Some(machine_id)).to_owned()),
                        Some(terminal.clone()),
                        None,
                    ),
                    LayoutContent::Mod { name, .. } => (None, None, Some(name.clone())),
                    LayoutContent::Context { tab, .. } => (None, None, Some(format!("context:{tab}"))),
                    LayoutContent::Agent { agent } => (None, None, Some(format!("agent:{agent}"))),
                    LayoutContent::Unknown(_) => (None, None, None),
                };
                Self {
                    id: node.id.clone(),
                    kind: FfiLayoutNodeKind::Block,
                    terminal_addr,
                    qualified_terminal,
                    mod_name,
                    active_child: None,
                    children: Vec::new(),
                }
            }
            LayoutKind::Row { children } => Self {
                id: node.id.clone(),
                kind: FfiLayoutNodeKind::Row,
                terminal_addr: None,
                qualified_terminal: None,
                mod_name: None,
                active_child: None,
                children: children
                    .iter()
                    .map(|c| Self::from_layout(c, machine_id))
                    .collect(),
            },
            LayoutKind::Column { children } => Self {
                id: node.id.clone(),
                kind: FfiLayoutNodeKind::Column,
                terminal_addr: None,
                qualified_terminal: None,
                mod_name: None,
                active_child: None,
                children: children
                    .iter()
                    .map(|c| Self::from_layout(c, machine_id))
                    .collect(),
            },
            LayoutKind::Stack {
                children, active, ..
            } => Self {
                id: node.id.clone(),
                kind: FfiLayoutNodeKind::Stack,
                terminal_addr: None,
                qualified_terminal: None,
                mod_name: None,
                active_child: active.clone(),
                children: children
                    .iter()
                    .map(|c| Self::from_layout(c, machine_id))
                    .collect(),
            },
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiPaneSnapshot {
    pub id: String,
    pub terminal_addr: Option<String>,
    pub qualified_terminal: Option<String>,
    pub name: Option<String>,
    pub status: Option<String>,
    pub focused: bool,
}

impl From<PaneSnapshot> for FfiPaneSnapshot {
    fn from(v: PaneSnapshot) -> Self {
        Self {
            id: v.id,
            terminal_addr: v.terminal_addr,
            qualified_terminal: v.qualified_terminal,
            name: v.name,
            status: v.status,
            focused: v.focused,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiTabSnapshot {
    pub id: String,
    pub name: String,
    pub named: bool,
    pub active: bool,
    pub settled: bool,
    pub zoomed_pane: Option<String>,
    pub focused_pane: Option<String>,
    pub status: Option<String>,
    pub panes: Vec<FfiPaneSnapshot>,
    pub root: FfiLayoutNode,
}

impl FfiTabSnapshot {
    fn from_tab(v: TabSnapshot, machine_id: &str) -> Self {
        Self {
            id: v.id,
            name: v.name,
            named: v.named,
            active: v.active,
            settled: v.settled,
            zoomed_pane: v.zoomed_pane,
            focused_pane: v.focused_pane,
            status: v.status,
            panes: v.panes.into_iter().map(Into::into).collect(),
            root: FfiLayoutNode::from_layout(&v.root, machine_id),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSpaceSnapshot {
    pub id: String,
    pub machine_id: String,
    pub name: String,
    pub named: bool,
    pub folder: String,
    pub color: FfiSpaceColor,
    pub emoji: Option<String>,
    pub worktree_parent_id: Option<String>,
    pub git_branch: Option<String>,
    pub git_ahead: u32,
    pub git_behind: u32,
    pub git_dirty_count: u32,
    pub active: bool,
    pub active_tab: Option<String>,
    pub tabs: Vec<FfiTabSnapshot>,
}

impl From<SpaceSnapshot> for FfiSpaceSnapshot {
    fn from(v: SpaceSnapshot) -> Self {
        let mid = v.machine_id.clone();
        Self {
            id: v.id,
            machine_id: v.machine_id,
            name: v.name,
            named: v.named,
            folder: v.folder,
            color: v.color.into(),
            emoji: v.emoji,
            worktree_parent_id: v.worktree_parent_id,
            git_branch: v.git_branch,
            git_ahead: v.git_ahead as u32,
            git_behind: v.git_behind as u32,
            git_dirty_count: v.git_dirty_count as u32,
            active: v.active,
            active_tab: v.active_tab,
            tabs: v
                .tabs
                .into_iter()
                .map(|t| FfiTabSnapshot::from_tab(t, &mid))
                .collect(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiProgramInfo {
    pub key: String,
    pub name: String,
    pub icon: Option<String>,
    pub tint: bool,
    pub tile: Option<String>,
    pub color: Option<String>,
    pub shell: bool,
    pub agent: bool,
}

impl From<ProgramInfo> for FfiProgramInfo {
    fn from(v: ProgramInfo) -> Self {
        Self {
            key: v.key,
            name: v.name,
            icon: v.icon,
            tint: v.tint,
            tile: v.tile,
            color: v.color,
            shell: v.shell,
            agent: v.agent,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiInboxSubAgent {
    pub machine_id: String,
    pub terminal_addr: String,
    pub qualified_terminal: String,
    pub name: String,
    pub status: String,
    pub bucket: FfiInboxBucket,
    pub kept: bool,
    pub program: FfiProgramInfo,
}

impl From<InboxSubAgent> for FfiInboxSubAgent {
    fn from(v: InboxSubAgent) -> Self {
        Self {
            machine_id: v.machine_id,
            terminal_addr: v.terminal_addr,
            qualified_terminal: v.qualified_terminal,
            name: v.name,
            status: v.status,
            bucket: v.bucket.into(),
            kept: v.kept,
            program: v.program.into(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiInboxItem {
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
    pub effective_bucket: FfiInboxBucket,
    pub blocked_kind: Option<String>,
    pub progress: Option<u8>,
    pub pinned: bool,
    pub unread: bool,
    pub focused: bool,
    pub since_ms: u64,
    pub seq: u64,
    pub program: FfiProgramInfo,
    pub sub_agents: Vec<FfiInboxSubAgent>,
}

impl From<InboxItem> for FfiInboxItem {
    fn from(v: InboxItem) -> Self {
        Self {
            machine_id: v.machine_id,
            terminal_addr: v.terminal_addr,
            qualified_terminal: v.qualified_terminal,
            space_id: v.space_id,
            space_name: v.space_name,
            tab_id: v.tab_id,
            tab_name: v.tab_name,
            pane_id: v.pane_id,
            title: v.title,
            status: v.status,
            effective_bucket: v.effective_bucket.into(),
            blocked_kind: v.blocked_kind.map(|k| k.as_str().to_owned()),
            progress: v.progress,
            pinned: v.pinned,
            unread: v.unread,
            focused: v.focused,
            since_ms: v.since_ms,
            seq: v.seq,
            program: v.program.into(),
            sub_agents: v.sub_agents.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiInboxSection {
    pub id: String,
    pub label: String,
    pub bucket: FfiInboxBucket,
    pub items: Vec<FfiInboxItem>,
}

impl From<InboxSection> for FfiInboxSection {
    fn from(v: InboxSection) -> Self {
        Self {
            id: v.id,
            label: v.label,
            bucket: v.bucket.into(),
            items: v.items.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiInboxProjection {
    pub sort_mode: FfiInboxSortMode,
    pub pinned: Vec<FfiInboxItem>,
    pub sections: Vec<FfiInboxSection>,
    pub order: Vec<String>,
    pub needs_you_count: u32,
    pub done_count: u32,
}

impl From<InboxProjection> for FfiInboxProjection {
    fn from(v: InboxProjection) -> Self {
        Self {
            sort_mode: v.sort_mode.into(),
            pinned: v.pinned.into_iter().map(Into::into).collect(),
            sections: v.sections.into_iter().map(Into::into).collect(),
            order: v.order,
            needs_you_count: v.needs_you_count as u32,
            done_count: v.done_count as u32,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiRecentEntry {
    pub machine_id: String,
    pub space_id: String,
    pub space_name: String,
    pub folder: String,
    pub tab_name: String,
    pub closed_ms: u64,
}

impl From<RecentEntry> for FfiRecentEntry {
    fn from(v: RecentEntry) -> Self {
        Self {
            machine_id: v.machine_id,
            space_id: v.space_id,
            space_name: v.space_name,
            folder: v.folder,
            tab_name: v.tab_name,
            closed_ms: v.closed_ms,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiReopenedTab {
    pub machine_id: String,
    pub space_id: String,
    pub tab_id: String,
    pub pane_id: String,
    pub tab_name: String,
    pub folder: String,
}

impl From<ReopenedTab> for FfiReopenedTab {
    fn from(v: ReopenedTab) -> Self {
        Self {
            machine_id: v.machine_id,
            space_id: v.space_id,
            tab_id: v.tab_id,
            pane_id: v.pane_id,
            tab_name: v.tab_name,
            folder: v.folder,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiThemePreset {
    System,
    Graphite,
    Paper,
}

impl From<ThemePreset> for FfiThemePreset {
    fn from(v: ThemePreset) -> Self {
        match v {
            ThemePreset::System => Self::System,
            ThemePreset::Graphite => Self::Graphite,
            ThemePreset::Paper => Self::Paper,
        }
    }
}

impl From<FfiThemePreset> for ThemePreset {
    fn from(v: FfiThemePreset) -> Self {
        match v {
            FfiThemePreset::System => Self::System,
            FfiThemePreset::Graphite => Self::Graphite,
            FfiThemePreset::Paper => Self::Paper,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiVoiceEngine {
    System,
    OfflineWhisper,
    Disabled,
}

impl From<VoiceEngine> for FfiVoiceEngine {
    fn from(v: VoiceEngine) -> Self {
        match v {
            VoiceEngine::System => Self::System,
            VoiceEngine::OfflineWhisper => Self::OfflineWhisper,
            VoiceEngine::Disabled => Self::Disabled,
        }
    }
}

impl From<FfiVoiceEngine> for VoiceEngine {
    fn from(v: FfiVoiceEngine) -> Self {
        match v {
            FfiVoiceEngine::System => Self::System,
            FfiVoiceEngine::OfflineWhisper => Self::OfflineWhisper,
            FfiVoiceEngine::Disabled => Self::Disabled,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKeyBarMacro {
    pub label: String,
    pub send_text: Option<String>,
    pub keys: Vec<String>,
}

impl From<KeyBarMacro> for FfiKeyBarMacro {
    fn from(v: KeyBarMacro) -> Self {
        Self {
            label: v.label,
            send_text: v.send_text,
            keys: v.keys,
        }
    }
}

impl From<FfiKeyBarMacro> for KeyBarMacro {
    fn from(v: FfiKeyBarMacro) -> Self {
        Self {
            label: v.label,
            send_text: v.send_text,
            keys: v.keys,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct FfiUserPreferences {
    pub theme_preset: FfiThemePreset,
    pub ghostty_scheme: String,
    pub font_family: String,
    pub font_size: f32,
    pub ligatures: bool,
    pub high_contrast: bool,
    pub scroll_speed: f32,
    pub key_bar_macros: Vec<FfiKeyBarMacro>,
    pub alert_sound_enabled: bool,
    pub alert_muted: bool,
    pub voice_engine: FfiVoiceEngine,
    pub voice_offline_wifi_only: bool,
    pub default_worktree_dir: String,
    pub demo_mode: bool,
    pub locale: String,
}

impl From<UserPreferences> for FfiUserPreferences {
    fn from(v: UserPreferences) -> Self {
        Self {
            theme_preset: v.theme_preset.into(),
            ghostty_scheme: v.ghostty_scheme,
            font_family: v.font_family,
            font_size: v.font_size,
            ligatures: v.ligatures,
            high_contrast: v.high_contrast,
            scroll_speed: v.scroll_speed,
            key_bar_macros: v.key_bar_macros.into_iter().map(Into::into).collect(),
            alert_sound_enabled: v.alert_sound_enabled,
            alert_muted: v.alert_muted,
            voice_engine: v.voice_engine.into(),
            voice_offline_wifi_only: v.voice_offline_wifi_only,
            default_worktree_dir: v.default_worktree_dir,
            demo_mode: v.demo_mode,
            locale: v.locale,
        }
    }
}

impl From<FfiUserPreferences> for UserPreferences {
    fn from(v: FfiUserPreferences) -> Self {
        Self {
            theme_preset: v.theme_preset.into(),
            ghostty_scheme: v.ghostty_scheme,
            font_family: v.font_family,
            font_size: v.font_size,
            ligatures: v.ligatures,
            high_contrast: v.high_contrast,
            scroll_speed: v.scroll_speed,
            key_bar_macros: v.key_bar_macros.into_iter().map(Into::into).collect(),
            alert_sound_enabled: v.alert_sound_enabled,
            alert_muted: v.alert_muted,
            voice_engine: v.voice_engine.into(),
            voice_offline_wifi_only: v.voice_offline_wifi_only,
            default_worktree_dir: v.default_worktree_dir,
            demo_mode: v.demo_mode,
            locale: v.locale,
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub struct FfiAppSnapshot {
    pub lifecycle: FfiAppLifecycleState,
    pub demo_mode: bool,
    pub idle_collapsed: bool,
    pub machines: Vec<FfiMachineStatus>,
    pub spaces: Vec<FfiSpaceSnapshot>,
    pub inbox: FfiInboxProjection,
    pub inbox_priority: FfiInboxProjection,
    pub inbox_by_space: FfiInboxProjection,
    pub active_space_id: Option<String>,
    pub active_tab_id: Option<String>,
    pub focused_pane_id: Option<String>,
    pub focused_terminal: Option<String>,
    pub peeking_terminal: Option<String>,
    pub recent: Vec<FfiRecentEntry>,
    pub preferences: FfiUserPreferences,
}

impl From<AppSnapshot> for FfiAppSnapshot {
    fn from(v: AppSnapshot) -> Self {
        Self {
            lifecycle: v.lifecycle.into(),
            demo_mode: v.demo_mode,
            idle_collapsed: v.idle_collapsed,
            machines: v.machines.into_iter().map(Into::into).collect(),
            spaces: v.spaces.into_iter().map(Into::into).collect(),
            inbox: v.inbox.into(),
            inbox_priority: v.inbox_priority.into(),
            inbox_by_space: v.inbox_by_space.into(),
            active_space_id: v.active_space_id,
            active_tab_id: v.active_tab_id,
            focused_pane_id: v.focused_pane_id,
            focused_terminal: v.focused_terminal,
            peeking_terminal: v.peeking_terminal,
            recent: v.recent.into_iter().map(Into::into).collect(),
            preferences: v.preferences.into(),
        }
    }
}

// ---- Alerts ----

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiAlertKind {
    Blocked,
    Done,
}

impl From<AlertKind> for FfiAlertKind {
    fn from(v: AlertKind) -> Self {
        match v {
            AlertKind::Blocked => Self::Blocked,
            AlertKind::Done => Self::Done,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiAlertEvent {
    pub kind: FfiAlertKind,
    pub machine_id: String,
    pub space_id: Option<String>,
    pub tab_id: Option<String>,
    pub terminal_addr: String,
    pub qualified_terminal: String,
    pub turn: u64,
    pub title: String,
    pub body: Option<String>,
    pub timestamp_ms: u64,
}

impl FfiAlertEvent {
    pub fn from_alert(v: AlertEvent, space_id: Option<String>, tab_id: Option<String>) -> Self {
        Self {
            kind: v.kind.into(),
            machine_id: v.machine_id,
            space_id,
            tab_id,
            terminal_addr: v.terminal_addr,
            qualified_terminal: v.qualified_terminal,
            turn: v.turn,
            title: v.title,
            body: v.body,
            timestamp_ms: v.timestamp_ms,
        }
    }
}

// ---- SSH Profiles, Jump Hosts, Credentials, Prompts, Keygen, Certs, Config Import ----

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiRemoteOs {
    Unix,
    Windows,
}

impl From<RemoteOs> for FfiRemoteOs {
    fn from(v: RemoteOs) -> Self {
        match v {
            RemoteOs::Unix => Self::Unix,
            RemoteOs::Windows => Self::Windows,
        }
    }
}

impl From<FfiRemoteOs> for RemoteOs {
    fn from(v: FfiRemoteOs) -> Self {
        match v {
            FfiRemoteOs::Unix => Self::Unix,
            FfiRemoteOs::Windows => Self::Windows,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiHopKind {
    JumpHost,
    Target,
}

impl From<HopKind> for FfiHopKind {
    fn from(v: HopKind) -> Self {
        match v {
            HopKind::JumpHost => Self::JumpHost,
            HopKind::Target => Self::Target,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiJumpHostRecord {
    pub id: String,
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub credential_slot_id: Option<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

impl From<JumpHostRecord> for FfiJumpHostRecord {
    fn from(v: JumpHostRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            host: v.host,
            port: v.port,
            username: v.username,
            credential_slot_id: v.credential_slot_id,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

impl From<FfiJumpHostRecord> for JumpHostRecord {
    fn from(v: FfiJumpHostRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            host: v.host,
            port: v.port,
            username: v.username,
            credential_slot_id: v.credential_slot_id,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiEasyTierNetworkRecord {
    pub id: String,
    pub name: String,
    pub network_name: String,
    pub secret_slot_id: Option<String>,
    pub peers: Vec<String>,
    pub ipv4: Option<String>,
    pub encryption_algorithm: String,
    pub disable_p2p: bool,
    pub stun_servers: Vec<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

impl From<EasyTierNetworkRecord> for FfiEasyTierNetworkRecord {
    fn from(v: EasyTierNetworkRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            network_name: v.network_name,
            secret_slot_id: v.secret_slot_id,
            peers: v.peers,
            ipv4: v.ipv4,
            encryption_algorithm: v.encryption_algorithm,
            disable_p2p: v.disable_p2p,
            stun_servers: v.stun_servers,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

impl From<FfiEasyTierNetworkRecord> for EasyTierNetworkRecord {
    fn from(v: FfiEasyTierNetworkRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            network_name: v.network_name,
            secret_slot_id: v.secret_slot_id,
            peers: v.peers,
            ipv4: v.ipv4,
            encryption_algorithm: v.encryption_algorithm,
            disable_p2p: v.disable_p2p,
            stun_servers: v.stun_servers,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSshProfileRecord {
    pub id: String,
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub jump_host_id: Option<String>,
    pub easytier_network_id: Option<String>,
    pub credential_slot_id: Option<String>,
    pub hc_session: Option<String>,
    pub herdr_core_bin: Option<String>,
    pub remote_os: FfiRemoteOs,
    pub enabled: bool,
    pub last_core_id: Option<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

impl From<SshProfileRecord> for FfiSshProfileRecord {
    fn from(v: SshProfileRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            host: v.host,
            port: v.port,
            username: v.username,
            jump_host_id: v.jump_host_id,
            easytier_network_id: v.easytier_network_id,
            credential_slot_id: v.credential_slot_id,
            hc_session: v.hc_session,
            herdr_core_bin: v.herdr_core_bin,
            remote_os: v.remote_os.into(),
            enabled: v.enabled,
            last_core_id: v.last_core_id,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

impl From<FfiSshProfileRecord> for SshProfileRecord {
    fn from(v: FfiSshProfileRecord) -> Self {
        Self {
            id: v.id,
            name: v.name,
            host: v.host,
            port: v.port,
            username: v.username,
            jump_host_id: v.jump_host_id,
            easytier_network_id: v.easytier_network_id,
            credential_slot_id: v.credential_slot_id,
            hc_session: v.hc_session,
            herdr_core_bin: v.herdr_core_bin,
            remote_os: v.remote_os.into(),
            enabled: v.enabled,
            last_core_id: v.last_core_id,
            created_ms: v.created_ms,
            updated_ms: v.updated_ms,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSshCredentialMetaRecord {
    pub slot_id: String,
    pub label: String,
    pub algorithm: String,
    pub fingerprint_sha256: String,
    pub public_key_openssh: String,
    pub cert_key_id: Option<String>,
    pub cert_principals: Vec<String>,
    pub cert_valid_after: Option<u64>,
    pub cert_valid_before: Option<u64>,
    pub cert_ca_fingerprint: Option<String>,
    pub created_ms: u64,
}

impl From<SshCredentialMetaRecord> for FfiSshCredentialMetaRecord {
    fn from(v: SshCredentialMetaRecord) -> Self {
        Self {
            slot_id: v.slot_id,
            label: v.label,
            algorithm: v.algorithm,
            fingerprint_sha256: v.fingerprint_sha256,
            public_key_openssh: v.public_key_openssh,
            cert_key_id: v.cert_key_id,
            cert_principals: v.cert_principals,
            cert_valid_after: v.cert_valid_after,
            cert_valid_before: v.cert_valid_before,
            cert_ca_fingerprint: v.cert_ca_fingerprint,
            created_ms: v.created_ms,
        }
    }
}

impl From<FfiSshCredentialMetaRecord> for SshCredentialMetaRecord {
    fn from(v: FfiSshCredentialMetaRecord) -> Self {
        Self {
            slot_id: v.slot_id,
            label: v.label,
            algorithm: v.algorithm,
            fingerprint_sha256: v.fingerprint_sha256,
            public_key_openssh: v.public_key_openssh,
            cert_key_id: v.cert_key_id,
            cert_principals: v.cert_principals,
            cert_valid_after: v.cert_valid_after,
            cert_valid_before: v.cert_valid_before,
            cert_ca_fingerprint: v.cert_ca_fingerprint,
            created_ms: v.created_ms,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiCredentialKind {
    Interactive,
    PrivateKey,
    Certificate,
    Password,
}

/// Transient in-memory credential material supplied dynamically from platform `CredentialVault`.
#[derive(Clone, PartialEq, Eq)]
pub struct FfiCredentialInput {
    pub kind: FfiCredentialKind,
    pub private_key_pem: Option<String>,
    pub passphrase: Option<String>,
    pub certificate_openssh: Option<String>,
    pub password: Option<String>,
}

impl fmt::Debug for FfiCredentialInput {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FfiCredentialInput")
            .field("kind", &self.kind)
            .field("has_key", &self.private_key_pem.is_some())
            .field("has_passphrase", &self.passphrase.is_some())
            .field("has_cert", &self.certificate_openssh.is_some())
            .field("has_password", &self.password.is_some())
            .finish()
    }
}

impl From<FfiCredentialInput> for SshCredential {
    fn from(v: FfiCredentialInput) -> Self {
        match v.kind {
            FfiCredentialKind::Interactive => Self::Interactive,
            FfiCredentialKind::PrivateKey => Self::PrivateKey {
                private_key_pem: SecretText::new(v.private_key_pem.unwrap_or_default()),
                passphrase: v.passphrase.filter(|p| !p.is_empty()).map(SecretText::new),
            },
            FfiCredentialKind::Certificate => Self::Certificate {
                private_key_pem: SecretText::new(v.private_key_pem.unwrap_or_default()),
                passphrase: v.passphrase.filter(|p| !p.is_empty()).map(SecretText::new),
                certificate_openssh: v.certificate_openssh.unwrap_or_default(),
            },
            FfiCredentialKind::Password => match v.password.filter(|p| !p.is_empty()) {
                Some(password) => Self::Password {
                    password: SecretText::new(password),
                },
                None => Self::Interactive,
            },
        }
    }
}

/// Credential bundle passed in memory when dialing a Machine (target + optional Jump Host + EasyTier secret).
#[derive(Clone, PartialEq, Eq)]
pub struct FfiConnectCredentials {
    pub target: FfiCredentialInput,
    pub jump_host: Option<FfiCredentialInput>,
    pub easytier_network_secret: Option<String>,
}

impl fmt::Debug for FfiConnectCredentials {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FfiConnectCredentials")
            .field("target", &self.target)
            .field("jump_host", &self.jump_host)
            .field(
                "has_easytier_secret",
                &self
                    .easytier_network_secret
                    .as_deref()
                    .is_some_and(|s| !s.is_empty()),
            )
            .finish()
    }
}

impl From<FfiConnectCredentials> for ConnectCredentials {
    fn from(v: FfiConnectCredentials) -> Self {
        Self {
            target: v.target.into(),
            jump_host: v.jump_host.map(Into::into),
            easytier_network_secret: v.easytier_network_secret.map(SecretText::new),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiHostKeyFailureReason {
    Unknown,
    KeyChanged,
    Revoked,
    CertificateInvalid,
}

impl From<HostKeyFailureReason> for FfiHostKeyFailureReason {
    fn from(v: HostKeyFailureReason) -> Self {
        match v {
            HostKeyFailureReason::Unknown => Self::Unknown,
            HostKeyFailureReason::KeyChanged => Self::KeyChanged,
            HostKeyFailureReason::Revoked => Self::Revoked,
            HostKeyFailureReason::CertificateInvalid => Self::CertificateInvalid,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiHostKeyCertDetails {
    pub key_id: String,
    pub serial: u64,
    pub valid_principals: Vec<String>,
    pub valid_after: u64,
    pub valid_before: u64,
    pub ca_fingerprint_sha256: String,
}

impl From<HostKeyCertDetails> for FfiHostKeyCertDetails {
    fn from(v: HostKeyCertDetails) -> Self {
        Self {
            key_id: v.key_id,
            serial: v.serial,
            valid_principals: v.valid_principals,
            valid_after: v.valid_after,
            valid_before: v.valid_before,
            ca_fingerprint_sha256: v.ca_fingerprint_sha256,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiHostKeyPrompt {
    pub request_id: String,
    pub machine_id: String,
    pub hop: FfiHopKind,
    pub host: String,
    pub port: u16,
    pub key_type: String,
    pub fingerprint_sha256: String,
    pub public_key_openssh: String,
    pub failure_reason: FfiHostKeyFailureReason,
    pub expected_fingerprints: Vec<String>,
    pub cert_details: Option<FfiHostKeyCertDetails>,
}

impl From<HostKeyPrompt> for FfiHostKeyPrompt {
    fn from(v: HostKeyPrompt) -> Self {
        Self {
            request_id: v.request_id,
            machine_id: v.machine_id,
            hop: v.hop.into(),
            host: v.host,
            port: v.port,
            key_type: v.key_type,
            fingerprint_sha256: v.fingerprint_sha256,
            public_key_openssh: v.public_key_openssh,
            failure_reason: v.failure_reason.into(),
            expected_fingerprints: v.expected_fingerprints,
            cert_details: v.cert_details.map(Into::into),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiHostKeyDecision {
    Reject,
    AcceptOnce,
    AcceptAndTrust,
}

impl From<FfiHostKeyDecision> for HostKeyDecision {
    fn from(v: FfiHostKeyDecision) -> Self {
        match v {
            FfiHostKeyDecision::Reject => Self::Reject,
            FfiHostKeyDecision::AcceptOnce => Self::AcceptOnce,
            FfiHostKeyDecision::AcceptAndTrust => Self::AcceptAndTrust,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiAuthPromptKind {
    Passphrase,
    Password,
    KeyboardInteractive,
}

impl From<AuthPromptKind> for FfiAuthPromptKind {
    fn from(v: AuthPromptKind) -> Self {
        match v {
            AuthPromptKind::Passphrase => Self::Passphrase,
            AuthPromptKind::Password => Self::Password,
            AuthPromptKind::KeyboardInteractive => Self::KeyboardInteractive,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiAuthPromptField {
    pub prompt: String,
    pub echo: bool,
}

impl From<AuthPromptField> for FfiAuthPromptField {
    fn from(v: AuthPromptField) -> Self {
        Self {
            prompt: v.prompt,
            echo: v.echo,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiAuthPrompt {
    pub request_id: String,
    pub machine_id: String,
    pub hop: FfiHopKind,
    pub host: String,
    pub username: String,
    pub kind: FfiAuthPromptKind,
    pub title: String,
    pub instructions: String,
    pub fields: Vec<FfiAuthPromptField>,
}

impl From<AuthPrompt> for FfiAuthPrompt {
    fn from(v: AuthPrompt) -> Self {
        Self {
            request_id: v.request_id,
            machine_id: v.machine_id,
            hop: v.hop.into(),
            host: v.host,
            username: v.username,
            kind: v.kind.into(),
            title: v.title,
            instructions: v.instructions,
            fields: v.fields.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Clone, PartialEq, Eq)]
pub struct FfiAuthResponse {
    pub cancelled: bool,
    pub answers: Vec<String>,
}

impl From<FfiAuthResponse> for AuthResponse {
    fn from(v: FfiAuthResponse) -> Self {
        Self {
            cancelled: v.cancelled,
            answers: v.answers,
        }
    }
}

impl fmt::Debug for FfiAuthResponse {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FfiAuthResponse")
            .field("cancelled", &self.cancelled)
            .field("answers_count", &self.answers.len())
            .finish()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiKeyAlgorithm {
    Ed25519,
    EcdsaP256,
}

impl From<KeyAlgorithm> for FfiKeyAlgorithm {
    fn from(v: KeyAlgorithm) -> Self {
        match v {
            KeyAlgorithm::Ed25519 => Self::Ed25519,
            KeyAlgorithm::EcdsaP256 => Self::EcdsaP256,
        }
    }
}

impl From<FfiKeyAlgorithm> for KeyAlgorithm {
    fn from(v: FfiKeyAlgorithm) -> Self {
        match v {
            FfiKeyAlgorithm::Ed25519 => Self::Ed25519,
            FfiKeyAlgorithm::EcdsaP256 => Self::EcdsaP256,
        }
    }
}

#[derive(Clone, PartialEq, Eq)]
pub struct FfiGeneratedKeyPair {
    pub algorithm: FfiKeyAlgorithm,
    pub private_key_pem: String,
    pub public_key_openssh: String,
    pub fingerprint_sha256: String,
    pub encrypted: bool,
    pub ssh_copy_id_example: String,
}

impl fmt::Debug for FfiGeneratedKeyPair {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("FfiGeneratedKeyPair")
            .field("algorithm", &self.algorithm)
            .field("private_key_pem", &"[REDACTED]")
            .field("fingerprint_sha256", &self.fingerprint_sha256)
            .field("encrypted", &self.encrypted)
            .finish()
    }
}

impl FfiGeneratedKeyPair {
    pub fn from_generated(v: GeneratedKeyPair) -> Self {
        let example = v.ssh_copy_id_command("user@host");
        Self {
            algorithm: v.algorithm.into(),
            private_key_pem: v.private_key_pem.expose().to_owned(),
            public_key_openssh: v.public_key_openssh,
            fingerprint_sha256: v.fingerprint_sha256,
            encrypted: v.encrypted,
            ssh_copy_id_example: example,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiCertificateKind {
    User,
    Host,
}

impl From<CertificateKind> for FfiCertificateKind {
    fn from(v: CertificateKind) -> Self {
        match v {
            CertificateKind::User => Self::User,
            CertificateKind::Host => Self::Host,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiCertValidityStatus {
    Valid,
    ExpiringSoon,
    Expired,
    NotYetValid,
}

impl From<CertValidityStatus> for FfiCertValidityStatus {
    fn from(v: CertValidityStatus) -> Self {
        match v {
            CertValidityStatus::Valid => Self::Valid,
            CertValidityStatus::ExpiringSoon => Self::ExpiringSoon,
            CertValidityStatus::Expired => Self::Expired,
            CertValidityStatus::NotYetValid => Self::NotYetValid,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiCertificateInfo {
    pub key_id: String,
    pub serial: u64,
    pub cert_type: FfiCertificateKind,
    pub valid_principals: Vec<String>,
    pub valid_after: u64,
    pub valid_before: u64,
    pub ca_fingerprint_sha256: String,
    pub public_key_fingerprint_sha256: String,
    pub algorithm: String,
    pub validity_status: FfiCertValidityStatus,
    pub remaining_seconds: Option<u64>,
}

impl From<CertificateInfo> for FfiCertificateInfo {
    fn from(v: CertificateInfo) -> Self {
        Self {
            key_id: v.key_id,
            serial: v.serial,
            cert_type: v.cert_type.into(),
            valid_principals: v.valid_principals,
            valid_after: v.valid_after,
            valid_before: v.valid_before,
            ca_fingerprint_sha256: v.ca_fingerprint_sha256,
            public_key_fingerprint_sha256: v.public_key_fingerprint_sha256,
            algorithm: v.algorithm,
            validity_status: v.validity_status.into(),
            remaining_seconds: v.remaining_seconds,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiCredentialSlotHint {
    pub identity_files: Vec<String>,
    pub certificate_files: Vec<String>,
}

impl From<CredentialSlotHint> for FfiCredentialSlotHint {
    fn from(v: CredentialSlotHint) -> Self {
        Self {
            identity_files: v.identity_files,
            certificate_files: v.certificate_files,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiImportedJumpHost {
    pub id: String,
    pub host: String,
    pub user: Option<String>,
    pub port: u16,
    pub credentials: FfiCredentialSlotHint,
}

impl From<ImportedJumpHost> for FfiImportedJumpHost {
    fn from(v: ImportedJumpHost) -> Self {
        Self {
            id: v.id,
            host: v.host,
            user: v.user,
            port: v.port,
            credentials: v.credentials.into(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiImportedSshProfile {
    pub alias: String,
    pub aliases: Vec<String>,
    pub host: String,
    pub user: Option<String>,
    pub port: u16,
    pub jump_host_id: Option<String>,
    pub credentials: FfiCredentialSlotHint,
}

impl From<ImportedSshProfile> for FfiImportedSshProfile {
    fn from(v: ImportedSshProfile) -> Self {
        Self {
            alias: v.alias,
            aliases: v.aliases,
            host: v.host,
            user: v.user,
            port: v.port,
            jump_host_id: v.jump_host_id,
            credentials: v.credentials.into(),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSkippedHostEntry {
    pub alias: String,
    pub stage: String,
    pub reason: String,
}

impl From<SkippedHostEntry> for FfiSkippedHostEntry {
    fn from(v: SkippedHostEntry) -> Self {
        Self {
            alias: v.alias,
            stage: format!("{:?}", v.stage).to_ascii_lowercase(),
            reason: v.reason,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSshConfigImportResult {
    pub jump_hosts: Vec<FfiImportedJumpHost>,
    pub profiles: Vec<FfiImportedSshProfile>,
    pub skipped: Vec<FfiSkippedHostEntry>,
}

impl From<SshConfigImportResult> for FfiSshConfigImportResult {
    fn from(v: SshConfigImportResult) -> Self {
        Self {
            jump_hosts: v.jump_hosts.into_iter().map(Into::into).collect(),
            profiles: v.profiles.into_iter().map(Into::into).collect(),
            skipped: v.skipped.into_iter().map(Into::into).collect(),
        }
    }
}

// ---- Terminal Frames, Input, Search, Selection, Links, Kitty ----

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiAttachMode {
    Observer,
    FitPhone,
}

impl FfiAttachMode {
    pub fn to_core(self, cols: u16, rows: u16) -> AttachMode {
        match self {
            Self::Observer => AttachMode::Observer,
            Self::FitPhone => AttachMode::FitPhone {
                cols: cols.max(1),
                rows: rows.max(1),
            },
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiRgb {
    pub r: u8,
    pub g: u8,
    pub b: u8,
}

impl From<Rgb> for FfiRgb {
    fn from(v: Rgb) -> Self {
        Self {
            r: v.r,
            g: v.g,
            b: v.b,
        }
    }
}

impl From<FfiRgb> for Rgb {
    fn from(v: FfiRgb) -> Self {
        Self {
            r: v.r,
            g: v.g,
            b: v.b,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiDirtyKind {
    Clean,
    Partial,
    Full,
}

impl From<DirtyKind> for FfiDirtyKind {
    fn from(v: DirtyKind) -> Self {
        match v {
            DirtyKind::Clean => Self::Clean,
            DirtyKind::Partial => Self::Partial,
            DirtyKind::Full => Self::Full,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiCursorStyle {
    Bar,
    Block,
    Underline,
    BlockHollow,
}

impl From<CursorStyle> for FfiCursorStyle {
    fn from(v: CursorStyle) -> Self {
        match v {
            CursorStyle::Bar => Self::Bar,
            CursorStyle::Block => Self::Block,
            CursorStyle::Underline => Self::Underline,
            CursorStyle::BlockHollow => Self::BlockHollow,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiCursorState {
    pub visible: bool,
    pub blinking: bool,
    pub password_input: bool,
    pub style: FfiCursorStyle,
    pub viewport_col: Option<u16>,
    pub viewport_row: Option<u16>,
    pub wide_tail: bool,
}

impl From<CursorState> for FfiCursorState {
    fn from(v: CursorState) -> Self {
        Self {
            visible: v.visible,
            blinking: v.blinking,
            password_input: v.password_input,
            style: v.style.into(),
            viewport_col: v.viewport_pos.map(|(c, _)| c),
            viewport_row: v.viewport_pos.map(|(_, r)| r),
            wide_tail: v.wide_tail,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiUnderlineStyle {
    None,
    Single,
    Double,
    Curly,
    Dotted,
    Dashed,
}

impl From<UnderlineStyle> for FfiUnderlineStyle {
    fn from(v: UnderlineStyle) -> Self {
        match v {
            UnderlineStyle::None => Self::None,
            UnderlineStyle::Single => Self::Single,
            UnderlineStyle::Double => Self::Double,
            UnderlineStyle::Curly => Self::Curly,
            UnderlineStyle::Dotted => Self::Dotted,
            UnderlineStyle::Dashed => Self::Dashed,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiCellStyle {
    pub fg: Option<FfiRgb>,
    pub bg: Option<FfiRgb>,
    pub underline_color: Option<FfiRgb>,
    pub underline: FfiUnderlineStyle,
    pub bold: bool,
    pub italic: bool,
    pub faint: bool,
    pub blink: bool,
    pub inverse: bool,
    pub invisible: bool,
    pub strikethrough: bool,
    pub overline: bool,
}

impl From<CellStyle> for FfiCellStyle {
    fn from(v: CellStyle) -> Self {
        Self {
            fg: v.fg.map(Into::into),
            bg: v.bg.map(Into::into),
            underline_color: v.underline_color.map(Into::into),
            underline: v.underline.into(),
            bold: v.bold,
            italic: v.italic,
            faint: v.faint,
            blink: v.blink,
            inverse: v.inverse,
            invisible: v.invisible,
            strikethrough: v.strikethrough,
            overline: v.overline,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiSelectionRange {
    pub row: u16,
    pub start_col: u16,
    pub end_col: u16,
}

impl From<SelectionRange> for FfiSelectionRange {
    fn from(v: SelectionRange) -> Self {
        Self {
            row: v.row,
            start_col: v.start_col,
            end_col: v.end_col,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiStyledRun {
    pub start_col: u16,
    pub col_width: u16,
    pub text: String,
    pub style: FfiCellStyle,
    pub hyperlink_id: Option<u32>,
    pub wide: bool,
    pub grapheme: bool,
}

impl From<StyledRun> for FfiStyledRun {
    fn from(v: StyledRun) -> Self {
        Self {
            start_col: v.start_col,
            col_width: v.col_width,
            text: v.text,
            style: v.style.into(),
            hyperlink_id: v.hyperlink_id,
            wide: v.wide,
            grapheme: v.grapheme,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiDirtyRow {
    pub y: u16,
    pub wrapped: bool,
    pub selection: Option<FfiSelectionRange>,
    pub runs: Vec<FfiStyledRun>,
}

impl From<DirtyRow> for FfiDirtyRow {
    fn from(v: DirtyRow) -> Self {
        Self {
            y: v.y,
            wrapped: v.wrapped,
            selection: v.selection.map(Into::into),
            runs: v.runs.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiImageLayer {
    BelowBackground,
    BelowText,
    AboveText,
}

impl From<ImageLayer> for FfiImageLayer {
    fn from(v: ImageLayer) -> Self {
        match v {
            ImageLayer::BelowBackground => Self::BelowBackground,
            ImageLayer::BelowText => Self::BelowText,
            ImageLayer::AboveText => Self::AboveText,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiKittyPlacementKind {
    Virtual,
    Relative,
    Fixed,
}

impl From<KittyPlacementKind> for FfiKittyPlacementKind {
    fn from(v: KittyPlacementKind) -> Self {
        match v {
            KittyPlacementKind::Virtual => Self::Virtual,
            KittyPlacementKind::Relative => Self::Relative,
            KittyPlacementKind::Fixed => Self::Fixed,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiImagePlacement {
    pub image_id: u32,
    pub image_generation: u64,
    pub placement_id: u32,
    pub kind: FfiKittyPlacementKind,
    pub layer: FfiImageLayer,
    pub z: i32,
    pub viewport_col: i32,
    pub viewport_row: i32,
    pub grid_cols: u32,
    pub grid_rows: u32,
    pub cell_offset_x: u32,
    pub cell_offset_y: u32,
    pub pixel_width: u32,
    pub pixel_height: u32,
    pub source_x: u32,
    pub source_y: u32,
    pub source_width: u32,
    pub source_height: u32,
}

impl From<ImagePlacement> for FfiImagePlacement {
    fn from(v: ImagePlacement) -> Self {
        Self {
            image_id: v.image_id,
            image_generation: v.image_generation,
            placement_id: v.placement_id,
            kind: v.kind.into(),
            layer: v.layer.into(),
            z: v.z,
            viewport_col: v.viewport_col,
            viewport_row: v.viewport_row,
            grid_cols: v.grid_cols,
            grid_rows: v.grid_rows,
            cell_offset_x: v.cell_offset_x,
            cell_offset_y: v.cell_offset_y,
            pixel_width: v.pixel_width,
            pixel_height: v.pixel_height,
            source_x: v.source_x,
            source_y: v.source_y,
            source_width: v.source_width,
            source_height: v.source_height,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKittyImageFrame {
    pub image_id: u32,
    pub generation: u64,
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

impl From<KittyImageFrame> for FfiKittyImageFrame {
    fn from(v: KittyImageFrame) -> Self {
        Self {
            image_id: v.image_id,
            generation: v.generation,
            width: v.width,
            height: v.height,
            rgba: v.rgba,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiSearchHighlight {
    pub row: u16,
    pub start_col: u16,
    pub end_col: u16,
    pub is_selected: bool,
}

impl From<SearchHighlight> for FfiSearchHighlight {
    fn from(v: SearchHighlight) -> Self {
        Self {
            row: v.row,
            start_col: v.start_col,
            end_col: v.end_col,
            is_selected: v.is_selected,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiSearchStatus {
    Running,
    FeedRequired,
    Complete,
}

impl From<SearchStatus> for FfiSearchStatus {
    fn from(v: SearchStatus) -> Self {
        match v {
            SearchStatus::Running => Self::Running,
            SearchStatus::FeedRequired => Self::FeedRequired,
            SearchStatus::Complete => Self::Complete,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSearchState {
    pub query: Option<String>,
    pub status: FfiSearchStatus,
    pub total_matches: u32,
    pub selected_index: Option<u32>,
    pub viewport_highlights: Vec<FfiSearchHighlight>,
}

impl From<SearchState> for FfiSearchState {
    fn from(v: SearchState) -> Self {
        Self {
            query: v.query,
            status: v.status.into(),
            total_matches: v.total_matches as u32,
            selected_index: v.selected_index.map(|i| i as u32),
            viewport_highlights: v.viewport_highlights.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiClipboardLocation {
    Standard,
    Selection,
    Primary,
}

impl From<ClipboardLocation> for FfiClipboardLocation {
    fn from(v: ClipboardLocation) -> Self {
        match v {
            ClipboardLocation::Standard => Self::Standard,
            ClipboardLocation::Selection => Self::Selection,
            ClipboardLocation::Primary => Self::Primary,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiClipboardWriteEvent {
    pub location: FfiClipboardLocation,
    pub text: Option<String>,
    pub clear: bool,
    pub program_name: String,
}

impl From<ClipboardWriteEvent> for FfiClipboardWriteEvent {
    fn from(v: ClipboardWriteEvent) -> Self {
        let text = v.text().map(str::to_owned);
        Self {
            location: v.location.into(),
            text,
            clear: v.clear,
            program_name: v.program_name,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiDesktopNotification {
    pub title: String,
    pub body: String,
}

impl From<DesktopNotification> for FfiDesktopNotification {
    fn from(v: DesktopNotification) -> Self {
        Self {
            title: v.title,
            body: v.body,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiTerminalFrameDelta {
    pub dirty: FfiDirtyKind,
    pub cols: u16,
    pub rows: u16,
    pub default_fg: FfiRgb,
    pub default_bg: FfiRgb,
    pub cursor_color: Option<FfiRgb>,
    pub cursor: FfiCursorState,
    pub dirty_rows: Vec<FfiDirtyRow>,
    pub hyperlinks: Vec<String>,
    pub selection_ranges: Vec<FfiSelectionRange>,
    pub search_matches: Vec<FfiSearchHighlight>,
    pub scroll_offset: u64,
    pub total_lines: u64,
    pub is_alt_screen: bool,
    pub image_placements_generation: u64,
    pub image_placements: Vec<FfiImagePlacement>,
    pub kitty_frames: Vec<FfiKittyImageFrame>,
    pub removed_image_ids: Vec<u32>,
}

impl From<TerminalFrameDelta> for FfiTerminalFrameDelta {
    fn from(v: TerminalFrameDelta) -> Self {
        Self {
            dirty: v.dirty.into(),
            cols: v.cols,
            rows: v.rows,
            default_fg: v.default_fg.into(),
            default_bg: v.default_bg.into(),
            cursor_color: v.cursor_color.map(Into::into),
            cursor: v.cursor.into(),
            dirty_rows: v.dirty_rows.into_iter().map(Into::into).collect(),
            hyperlinks: v.hyperlinks,
            selection_ranges: v.selection_ranges.into_iter().map(Into::into).collect(),
            search_matches: v.search_matches.into_iter().map(Into::into).collect(),
            scroll_offset: v.scroll_offset,
            total_lines: v.total_lines,
            is_alt_screen: v.is_alt_screen,
            image_placements_generation: v.image_placements_generation,
            image_placements: v.image_placements.into_iter().map(Into::into).collect(),
            kitty_frames: v.kitty_frames.into_iter().map(Into::into).collect(),
            removed_image_ids: v.removed_image_ids,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiTerminalFrame {
    pub machine_id: String,
    pub terminal_addr: String,
    pub is_thumbnail: bool,
    pub delta: FfiTerminalFrameDelta,
    pub clipboard_writes: Vec<FfiClipboardWriteEvent>,
    pub notifications: Vec<FfiDesktopNotification>,
    pub bell_count: u64,
    pub stream_closed: bool,
}

impl From<TerminalFrameOutput> for FfiTerminalFrame {
    fn from(v: TerminalFrameOutput) -> Self {
        Self {
            machine_id: v.key.machine_id,
            terminal_addr: v.key.terminal_addr,
            is_thumbnail: v.is_thumbnail,
            delta: v.delta.into(),
            clipboard_writes: v.clipboard_writes.into_iter().map(Into::into).collect(),
            notifications: v.notifications.into_iter().map(Into::into).collect(),
            bell_count: v.bell_count,
            stream_closed: v.stream_closed,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiKeyAction {
    Release,
    Press,
    Repeat,
}

impl From<FfiKeyAction> for KeyAction {
    fn from(v: FfiKeyAction) -> Self {
        match v {
            FfiKeyAction::Release => Self::Release,
            FfiKeyAction::Press => Self::Press,
            FfiKeyAction::Repeat => Self::Repeat,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKeyInput {
    pub action: FfiKeyAction,
    /// Named key token (e.g. `"enter"`, `"backspace"`, `"arrow_up"`, `"escape"`, `"a"`, `"f1"`, or `"raw:123"`).
    pub key: String,
    pub mods_bits: u16,
    pub consumed_mods_bits: u16,
    pub composing: bool,
    pub text: Option<String>,
    pub unshifted_codepoint: u32,
}

impl FfiKeyInput {
    pub fn to_vt(&self) -> KeyInput {
        KeyInput {
            action: self.action.into(),
            key: parse_key_code(&self.key),
            mods: Modifiers::from_bits(self.mods_bits),
            consumed_mods: Modifiers::from_bits(self.consumed_mods_bits),
            composing: self.composing,
            text: self.text.clone(),
            unshifted_codepoint: self.unshifted_codepoint,
        }
    }
}

pub fn parse_key_code(name: &str) -> KeyCode {
    if let Some(raw) = name.strip_prefix("raw:")
        && let Ok(code) = raw.parse::<i32>()
    {
        return KeyCode::Raw(code);
    }
    match name.to_ascii_lowercase().as_str() {
        "backquote" | "`" => KeyCode::Backquote,
        "backslash" | "\\" => KeyCode::Backslash,
        "bracket_left" | "[" => KeyCode::BracketLeft,
        "bracket_right" | "]" => KeyCode::BracketRight,
        "comma" | "," => KeyCode::Comma,
        "0" | "digit0" => KeyCode::Digit0,
        "1" | "digit1" => KeyCode::Digit1,
        "2" | "digit2" => KeyCode::Digit2,
        "3" | "digit3" => KeyCode::Digit3,
        "4" | "digit4" => KeyCode::Digit4,
        "5" | "digit5" => KeyCode::Digit5,
        "6" | "digit6" => KeyCode::Digit6,
        "7" | "digit7" => KeyCode::Digit7,
        "8" | "digit8" => KeyCode::Digit8,
        "9" | "digit9" => KeyCode::Digit9,
        "equal" | "=" => KeyCode::Equal,
        "a" => KeyCode::A,
        "b" => KeyCode::B,
        "c" => KeyCode::C,
        "d" => KeyCode::D,
        "e" => KeyCode::E,
        "f" => KeyCode::F,
        "g" => KeyCode::G,
        "h" => KeyCode::H,
        "i" => KeyCode::I,
        "j" => KeyCode::J,
        "k" => KeyCode::K,
        "l" => KeyCode::L,
        "m" => KeyCode::M,
        "n" => KeyCode::N,
        "o" => KeyCode::O,
        "p" => KeyCode::P,
        "q" => KeyCode::Q,
        "r" => KeyCode::R,
        "s" => KeyCode::S,
        "t" => KeyCode::T,
        "u" => KeyCode::U,
        "v" => KeyCode::V,
        "w" => KeyCode::W,
        "x" => KeyCode::X,
        "y" => KeyCode::Y,
        "z" => KeyCode::Z,
        "minus" | "-" => KeyCode::Minus,
        "period" | "." => KeyCode::Period,
        "quote" | "'" => KeyCode::Quote,
        "semicolon" | ";" => KeyCode::Semicolon,
        "slash" | "/" => KeyCode::Slash,
        "backspace" => KeyCode::Backspace,
        "enter" | "return" => KeyCode::Enter,
        "space" | " " => KeyCode::Space,
        "tab" => KeyCode::Tab,
        "delete" => KeyCode::Delete,
        "end" => KeyCode::End,
        "home" => KeyCode::Home,
        "insert" => KeyCode::Insert,
        "page_down" | "pagedown" => KeyCode::PageDown,
        "page_up" | "pageup" => KeyCode::PageUp,
        "arrow_down" | "down" => KeyCode::ArrowDown,
        "arrow_left" | "left" => KeyCode::ArrowLeft,
        "arrow_right" | "right" => KeyCode::ArrowRight,
        "arrow_up" | "up" => KeyCode::ArrowUp,
        "escape" | "esc" => KeyCode::Escape,
        "f1" => KeyCode::F1,
        "f2" => KeyCode::F2,
        "f3" => KeyCode::F3,
        "f4" => KeyCode::F4,
        "f5" => KeyCode::F5,
        "f6" => KeyCode::F6,
        "f7" => KeyCode::F7,
        "f8" => KeyCode::F8,
        "f9" => KeyCode::F9,
        "f10" => KeyCode::F10,
        "f11" => KeyCode::F11,
        "f12" => KeyCode::F12,
        _ => KeyCode::Unidentified,
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiScrollKind {
    Top,
    Bottom,
    Delta,
    Row,
    DeltaPrompt,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiScrollCommand {
    pub kind: FfiScrollKind,
    pub value: i32,
}

impl From<FfiScrollCommand> for ScrollViewport {
    fn from(v: FfiScrollCommand) -> Self {
        match v.kind {
            FfiScrollKind::Top => Self::Top,
            FfiScrollKind::Bottom => Self::Bottom,
            FfiScrollKind::Delta => Self::Delta(v.value as isize),
            FfiScrollKind::Row => Self::Row(v.value.max(0) as usize),
            FfiScrollKind::DeltaPrompt => Self::DeltaPrompt(v.value as isize),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiSelectionAdjust {
    Left,
    Right,
    Up,
    Down,
    Home,
    End,
    PageUp,
    PageDown,
    BeginningOfLine,
    EndOfLine,
}

impl From<FfiSelectionAdjust> for SelectionAdjust {
    fn from(v: FfiSelectionAdjust) -> Self {
        match v {
            FfiSelectionAdjust::Left => Self::Left,
            FfiSelectionAdjust::Right => Self::Right,
            FfiSelectionAdjust::Up => Self::Up,
            FfiSelectionAdjust::Down => Self::Down,
            FfiSelectionAdjust::Home => Self::Home,
            FfiSelectionAdjust::End => Self::End,
            FfiSelectionAdjust::PageUp => Self::PageUp,
            FfiSelectionAdjust::PageDown => Self::PageDown,
            FfiSelectionAdjust::BeginningOfLine => Self::BeginningOfLine,
            FfiSelectionAdjust::EndOfLine => Self::EndOfLine,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiSelectionKind {
    Cells,
    Word,
    Line,
    All,
    Adjust,
    Clear,
    Copy,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct FfiSelectionCommand {
    pub kind: FfiSelectionKind,
    pub start_col: u16,
    pub start_row: u16,
    pub end_col: u16,
    pub end_row: u16,
    pub rectangle: bool,
    pub adjust: Option<FfiSelectionAdjust>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiLinkHitKind {
    Osc8Hyperlink,
    Url,
    FilePath,
    TerminalAddress,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiLinkHit {
    pub kind: FfiLinkHitKind,
    pub raw_text: String,
    pub uri: Option<String>,
    pub file_path: Option<String>,
    pub line: Option<u32>,
    pub end_line: Option<u32>,
    pub column: Option<u32>,
    pub terminal_machine: Option<String>,
    pub terminal_id: Option<String>,
    pub qualified_terminal: Option<String>,
    pub spans: Vec<FfiSelectionRange>,
}

impl From<LinkHit> for FfiLinkHit {
    fn from(v: LinkHit) -> Self {
        let spans = v.spans.into_iter().map(Into::into).collect();
        match v.target {
            LinkTarget::Osc8Hyperlink(uri) => Self {
                kind: FfiLinkHitKind::Osc8Hyperlink,
                raw_text: v.raw_text,
                uri: Some(uri),
                file_path: None,
                line: None,
                end_line: None,
                column: None,
                terminal_machine: None,
                terminal_id: None,
                qualified_terminal: None,
                spans,
            },
            LinkTarget::Url(uri) => Self {
                kind: FfiLinkHitKind::Url,
                raw_text: v.raw_text,
                uri: Some(uri),
                file_path: None,
                line: None,
                end_line: None,
                column: None,
                terminal_machine: None,
                terminal_id: None,
                qualified_terminal: None,
                spans,
            },
            LinkTarget::FilePath(fp) => Self {
                kind: FfiLinkHitKind::FilePath,
                raw_text: v.raw_text,
                uri: None,
                file_path: Some(fp.path),
                line: fp.line,
                end_line: fp.end_line,
                column: fp.column,
                terminal_machine: None,
                terminal_id: None,
                qualified_terminal: None,
                spans,
            },
            LinkTarget::TerminalAddress(ta) => Self {
                kind: FfiLinkHitKind::TerminalAddress,
                raw_text: v.raw_text,
                uri: None,
                file_path: None,
                line: None,
                end_line: None,
                column: None,
                terminal_machine: ta.machine,
                terminal_id: Some(ta.terminal_id),
                qualified_terminal: Some(ta.qualified),
                spans,
            },
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiTerminalTheme {
    pub foreground: FfiRgb,
    pub background: FfiRgb,
    pub cursor: Option<FfiRgb>,
    pub palette: Option<Vec<FfiRgb>>,
}

impl TryFrom<FfiTerminalTheme> for TerminalTheme {
    type Error = FfiError;

    fn try_from(v: FfiTerminalTheme) -> Result<Self, Self::Error> {
        let palette = match v.palette {
            Some(list) => {
                if list.len() != 256 {
                    return Err(FfiError::new(
                        "invalid_argument",
                        format!("terminal palette must contain 256 colors, got {}", list.len()),
                    ));
                }
                let arr: [Rgb; 256] = std::array::from_fn(|i| list[i].into());
                Some(Box::new(arr))
            }
            None => None,
        };
        Ok(Self {
            foreground: v.foreground.into(),
            background: v.background.into(),
            cursor: v.cursor.map(Into::into),
            palette,
        })
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSendResult {
    pub started: Option<bool>,
    pub status: Option<String>,
    pub turn: u64,
}

impl From<SendResult> for FfiSendResult {
    fn from(v: SendResult) -> Self {
        Self {
            started: v.started,
            status: v.status,
            turn: v.turn,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKeysResult {
    pub status: Option<String>,
    pub turn: u64,
}

impl From<KeysResult> for FfiKeysResult {
    fn from(v: KeysResult) -> Self {
        Self {
            status: v.status,
            turn: v.turn,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiInterruptResult {
    pub outcome: String,
    pub key: String,
}

impl From<InterruptResult> for FfiInterruptResult {
    fn from(v: InterruptResult) -> Self {
        Self {
            outcome: v.outcome,
            key: v.key,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiPutResult {
    pub path: String,
    pub bytes: u64,
}

impl From<PutResult> for FfiPutResult {
    fn from(v: PutResult) -> Self {
        Self {
            path: v.path,
            bytes: v.bytes as u64,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiSearchStepResult {
    pub state: FfiSearchState,
    pub delta: FfiTerminalFrameDelta,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKittyTickResult {
    pub next_due_ms: Option<u64>,
    pub updated_frames: Vec<FfiTerminalFrame>,
}

// ---- Remote Ops ----

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiFileEntry {
    pub name: String,
    pub rel_path: String,
    pub is_dir: bool,
}

impl From<FileEntry> for FfiFileEntry {
    fn from(v: FileEntry) -> Self {
        Self {
            name: v.name,
            rel_path: v.rel_path,
            is_dir: v.is_dir,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiDirectoryListing {
    pub root: String,
    pub rel_path: String,
    pub entries: Vec<FfiFileEntry>,
    pub limited: bool,
}

impl From<DirectoryListing> for FfiDirectoryListing {
    fn from(v: DirectoryListing) -> Self {
        Self {
            root: v.root,
            rel_path: v.rel_path,
            entries: v.entries.into_iter().map(Into::into).collect(),
            limited: v.limited,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiFilePreview {
    pub path: String,
    pub language: String,
    pub is_binary: bool,
    pub truncated: bool,
    pub total_lines: u32,
    pub content: Option<String>,
}

impl From<FilePreview> for FfiFilePreview {
    fn from(v: FilePreview) -> Self {
        Self {
            path: v.path,
            language: v.language,
            is_binary: v.is_binary,
            truncated: v.truncated,
            total_lines: v.total_lines as u32,
            content: v.content,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiChangedFile {
    pub path: String,
    pub status: String,
    pub staged: bool,
    pub unstaged: bool,
    pub untracked: bool,
    pub additions: u32,
    pub deletions: u32,
    pub binary: bool,
}

impl From<ChangedFile> for FfiChangedFile {
    fn from(v: ChangedFile) -> Self {
        Self {
            path: v.path,
            status: v.status,
            staged: v.staged,
            unstaged: v.unstaged,
            untracked: v.untracked,
            additions: v.additions as u32,
            deletions: v.deletions as u32,
            binary: v.binary,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiRepoStatus {
    pub root: String,
    pub branch: Option<String>,
    pub ahead: u32,
    pub behind: u32,
    pub dirty_count: u32,
    pub staged_count: u32,
    pub unstaged_count: u32,
    pub untracked_count: u32,
    pub has_head: bool,
    pub files: Vec<FfiChangedFile>,
    pub limited: bool,
}

impl From<RepoStatus> for FfiRepoStatus {
    fn from(v: RepoStatus) -> Self {
        Self {
            root: v.root,
            branch: v.branch,
            ahead: v.ahead as u32,
            behind: v.behind as u32,
            dirty_count: v.dirty_count as u32,
            staged_count: v.staged_count as u32,
            unstaged_count: v.unstaged_count as u32,
            untracked_count: v.untracked_count as u32,
            has_head: v.has_head,
            files: v.files.into_iter().map(Into::into).collect(),
            limited: v.limited,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiDiffLine {
    pub kind: String,
    pub line_number: Option<u32>,
    pub text: String,
}

impl From<DiffLine> for FfiDiffLine {
    fn from(v: DiffLine) -> Self {
        Self {
            kind: v.kind,
            line_number: v.line_number.map(|n| n as u32),
            text: v.text,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiFileDiff {
    pub path: String,
    pub lines: Vec<FfiDiffLine>,
    pub truncated: bool,
    pub is_binary: bool,
}

impl From<FileDiff> for FfiFileDiff {
    fn from(v: FileDiff) -> Self {
        Self {
            path: v.path,
            lines: v.lines.into_iter().map(Into::into).collect(),
            truncated: v.truncated,
            is_binary: v.is_binary,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiCommitResult {
    pub hash: String,
    pub summary: String,
}

impl From<CommitResult> for FfiCommitResult {
    fn from(v: CommitResult) -> Self {
        Self {
            hash: v.hash,
            summary: v.summary,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiWorktreeInfo {
    pub path: String,
    pub branch: Option<String>,
    pub is_main: bool,
    pub locked: Option<String>,
    pub committed_at_unix: u64,
}

impl From<WorktreeInfo> for FfiWorktreeInfo {
    fn from(v: WorktreeInfo) -> Self {
        Self {
            path: v.path,
            branch: v.branch,
            is_main: v.is_main,
            locked: v.locked,
            committed_at_unix: v.committed_at_unix,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiWorktreeRemovalCheck {
    pub repo_main: String,
    pub worktree_top: String,
    pub is_linked: bool,
    pub dirty: bool,
    pub has_submodules: bool,
    pub unpushed_submodules: Vec<String>,
    pub locked: Option<String>,
}

impl From<WorktreeRemovalCheck> for FfiWorktreeRemovalCheck {
    fn from(v: WorktreeRemovalCheck) -> Self {
        Self {
            repo_main: v.repo_main,
            worktree_top: v.worktree_top,
            is_linked: v.is_linked,
            dirty: v.dirty,
            has_submodules: v.has_submodules,
            unpushed_submodules: v.unpushed_submodules,
            locked: v.locked,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKnownAgent {
    pub key: String,
    pub name: String,
    pub icon: Option<String>,
    pub tint: bool,
    pub tile: Option<String>,
    pub color: Option<String>,
    pub run: Vec<String>,
    pub installed: bool,
}

impl From<KnownAgent> for FfiKnownAgent {
    fn from(v: KnownAgent) -> Self {
        Self {
            key: v.key,
            name: v.name,
            icon: v.icon,
            tint: v.tint,
            tile: v.tile,
            color: v.color,
            run: v.run,
            installed: v.installed,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiTemplateInfo {
    pub name: String,
    pub description: String,
    pub command: String,
    pub error: Option<String>,
}

impl From<TemplateInfo> for FfiTemplateInfo {
    fn from(v: TemplateInfo) -> Self {
        Self {
            name: v.name,
            description: v.description,
            command: v.command,
            error: v.error,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiKnownAgentsBundle {
    pub agents: Vec<FfiKnownAgent>,
    pub templates: Vec<FfiTemplateInfo>,
    pub from_cache: bool,
    pub stale: bool,
}

impl From<KnownAgentsBundle> for FfiKnownAgentsBundle {
    fn from(v: KnownAgentsBundle) -> Self {
        Self {
            agents: v.agents.into_iter().map(Into::into).collect(),
            templates: v.templates.into_iter().map(Into::into).collect(),
            from_cache: v.from_cache,
            stale: v.stale,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiDiscoverySource {
    HcMachine,
    SshConfig,
    Tailscale,
}

impl From<DiscoverySource> for FfiDiscoverySource {
    fn from(v: DiscoverySource) -> Self {
        match v {
            DiscoverySource::HcMachine => Self::HcMachine,
            DiscoverySource::SshConfig => Self::SshConfig,
            DiscoverySource::Tailscale => Self::Tailscale,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiDiscoveredMachine {
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: Option<String>,
    pub core_id: Option<String>,
    pub jump_host_hint: Option<String>,
    pub online: Option<bool>,
    pub sources: Vec<FfiDiscoverySource>,
}

impl From<DiscoveredMachine> for FfiDiscoveredMachine {
    fn from(v: DiscoveredMachine) -> Self {
        Self {
            name: v.name,
            host: v.host,
            port: v.port,
            username: v.username,
            core_id: v.core_id,
            jump_host_hint: v.jump_host_hint,
            online: v.online,
            sources: v.sources.into_iter().map(Into::into).collect(),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FfiHostReadinessKind {
    LinuxLingerDisabled,
    MacOsFullDiskAccess,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FfiHostReadinessIssue {
    pub kind: FfiHostReadinessKind,
    pub user: Option<String>,
    pub command: Option<String>,
    pub binary_path: Option<String>,
    pub settings_url: Option<String>,
}

impl From<HostReadinessIssue> for FfiHostReadinessIssue {
    fn from(v: HostReadinessIssue) -> Self {
        match v {
            HostReadinessIssue::LinuxLingerDisabled { user, command } => Self {
                kind: FfiHostReadinessKind::LinuxLingerDisabled,
                user: Some(user),
                command: Some(command),
                binary_path: None,
                settings_url: None,
            },
            HostReadinessIssue::MacOsFullDiskAccess {
                binary_path,
                settings_url,
            } => Self {
                kind: FfiHostReadinessKind::MacOsFullDiskAccess,
                user: None,
                command: None,
                binary_path: Some(binary_path),
                settings_url: Some(settings_url),
            },
        }
    }
}

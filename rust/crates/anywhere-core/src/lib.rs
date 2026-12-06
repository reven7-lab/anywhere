//! Shared client state model, reconciliation, persistence, and machine lifecycle orchestration.

pub mod clock;
pub mod core;
pub mod demo;
pub mod dialer;
pub mod easytier;
pub mod error;
pub mod lifecycle;
pub mod model;
pub mod programs;
pub mod prompts;
pub mod remote_ops;
pub mod runtime;
pub mod store;
pub mod terminal;
pub mod transport;

pub use clock::{Clock, FakeClock, SystemClock};
pub use core::{AnywhereCore, AppSnapshot, PaneSnapshot, SpaceSnapshot, TabSnapshot};
pub use demo::{DEMO_CORE_ID, DEMO_MACHINE_ID, DemoTransport};
pub use dialer::{
    ConnectCredentials, DialAuthCallbacks, DialHostKeyVerifier, DialRequest, DialedMachine,
    FakeDialHandler, FakeMachineDialer, MachineDialer, RusshDialer, ensure_key_unlocked,
};
pub use easytier::{
    ALLOWED_ENCRYPTION_ALGORITHMS, ALLOWED_PEER_SCHEMES, EasyTierPool, EasyTierStreamDialer,
    build_hardened_toml_config, validate_easytier_network,
};
pub use error::CoreError;
pub use lifecycle::{
    AppLifecycleState, BACKOFF_BASE_MS, BACKOFF_MAX_MS, BACKGROUND_GRACE_MS, CoreRegistration,
    DEAD_LINK_SILENCE_MS, DEGRADED_SILENCE_MS, DisconnectHint, HEARTBEAT_INTERVAL_MS,
    LifecycleAction, MachineConnectionManager, MachineConnectionState, MachineConnectionStatus,
};
pub use model::{
    AgentState, AlertEvent, AlertKind, AppModel, InboxBucket, InboxItem, InboxProjection,
    InboxSection, InboxSubAgent, KeepPlacement, LayoutAxis, MAX_RECENT_ENTRIES, PaneEdge,
    PlacedTerminal, RecentEntry, ReconcileReport, ReopenedTab, Space, SpaceColor, Tab,
    TerminalPlacement, sync_machine_doc_cas,
};
pub use programs::{KnownAgent, ProgramInfo, StartableAgent};
pub use prompts::{
    AuthPrompt, AuthPromptField, AuthPromptKind, AuthResponse, DEFAULT_PROMPT_TIMEOUT,
    HostKeyCertDetails, HostKeyDecision, HostKeyFailureReason, HostKeyPrompt, PromptBroker,
};
pub use remote_ops::{
    CHANGES_MAX_FILES, ChangedFile, CommitResult, DIFF_MAX_LINE_CHARS, DIFF_MAX_LINES, DecodedExec,
    DiffLine, DirectoryListing, DiscoveredMachine, DiscoverySource, FILE_PREVIEW_MAX_BYTES,
    FILES_PER_DIR_CAP, FILES_TOTAL_CAP, FileDiff, FileEntry, FilePreview, HostReadinessIssue,
    KnownAgentsBundle, MAX_REMOTE_OP_CONCURRENCY, RemoteOpScheduler, RepoStatus, WorktreeInfo,
    WorktreeOpenTarget, WorktreeRemovalCheck, check_host_readiness, discover_machines, file_diff,
    git_commit, list_directory, preview_file, probe_known_agents, repo_status, slugify_branch,
    validate_safe_remote_path, worktree_inspect_removal,
    worktree_list, worktree_new, worktree_open_target, worktree_remove,
};
pub use runtime::{CancellableOpRegistry, LifecycleInput};
pub use store::{
    CachedKnownAgentsRecord, ClientViewRecord, EasyTierNetworkRecord, ExportedConfig,
    AgentLaunchArg, InboxSortMode, JumpHostRecord, KNOWN_AGENTS_TTL_MS, LocalStore,
    SshCredentialMetaRecord, SshProfileRecord, ThemePreset, UserPreferences, VoiceEngine,
};
pub use terminal::{
    AttachMode, DEFAULT_MAX_ACTIVE_TERMINALS, DEFAULT_MAX_THUMBNAIL_PREVIEWS,
    PUT_CHUNK_SIZE_BYTES, PUT_CHUNK_THRESHOLD_BYTES, TerminalFrameOutput, TerminalKey,
    TerminalManager,
};
pub use transport::{
    AttachedSink, AttachedStreamHandle, BoxFuture, CancellableCall, CoreTransport,
    EventStreamHandle, FakeCoreTransport, FakeExecHandler, FakeFileReadHandler, FakeRecordedInput,
    FakeRecordedPut, ProtocolCoreTransport,
};

pub fn vt_library_version() -> &'static str {
    anywhere_vt::library_version()
}

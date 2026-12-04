//! Framed wire protocol, OpenRPC client, event stream, and layout document sync.

pub mod client;
pub mod doc;
pub mod events;
pub mod labels;
pub mod types;
pub mod wire;

pub use client::{
    AttachedTerminal, EventSubscription, HandshakeConfig, PendingCall, ProtocolClient,
    TerminalStreamEvent,
};
pub use doc::{
    CasDecision, DocCasConfig, Document, HERDR_APP_DOC, LayoutContent, LayoutFloat, LayoutKind,
    LayoutNode, SharedSpace, SharedTab, local, qualify, run_doc_cas, update_doc_cas,
    update_herdr_app_doc,
};
pub use events::{
    CoreEvent, EventApplyDelta, EventKind, EventLineDecoder, EventNotification, EventState,
    LabelsEventData, StatusEventData, TerminalEndData,
};
pub use labels::{
    LABEL_PINNED, LABEL_SEEN, LABEL_SPACE, LABEL_TAB, initial_agent_labels, is_pinned,
    mark_unread_patch, placement_labels, raise_seen_patch, seen_turn, set_pinned_patch,
    set_seen_patch, space_label, tab_label,
};
pub use types::{
    AttachResult, BlockedKind, Capabilities, CapabilityMismatch, ChildrenWait, CoreInfo, Display,
    DocGetResult, DocSetResult, EventsSubscribeParams, ExecResult, FEATURE_ATTACH,
    FEATURE_AUTOMATIC_INPUT, FEATURE_EVENTS, FEATURE_FRAMED, FEATURE_PUT_CHUNKS,
    FEATURE_RESIZE_NOTIFICATIONS, FEATURE_RESTART_ENVIRONMENT, FEATURE_SHELL, FEATURE_STATUS,
    FileEdit, FileEditParams, FileReadParams, FileReadResult, FileResult, FileWriteParams,
    FirstMessage, Foreground, HandshakeError, HelloResult, HolderInfo, IdleOrWorking, InitialSize,
    InterruptResult, KeysResult, ListResult, LoginSession, MIN_CORE_VERSION, Machine,
    MachineAddParams, MachineExecParams, MachineListResult, MachineView, PROTOCOL_GENERATION,
    ProtocolError, PutBeginResult, PutPieceResult, PutResult, REQUIRED_METHODS, ReadResult,
    RemoveResult, RpcError, RpcErrorData, RunResult, SendResult, Status, StatusResult, StatusState,
    StopResult, SubscribeResult, TemplateInfo, TemplatesResult, Terminal, TerminalAttachParams,
    TerminalListParams, TerminalPutBeginParams, TerminalPutChunkParams, TerminalPutParams,
    TerminalReadParams, TerminalRunParams, TerminalSendParams, TerminalWaitParams, WaitResult,
    negotiate_capabilities, parse_semver,
};
pub use wire::{
    CONTROL_CHANNEL, ClosePayload, Frame, FrameKind, HEADER_LEN, INITIAL_CREDIT_WINDOW,
    MAX_FRAME_LEN, WireError, encode_frame, read_frame, read_plain_line, write_frame,
    write_plain_json,
};

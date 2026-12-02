//! Unified domain error type for `anywhere-core`.

use anywhere_protocol::ProtocolError;
use anywhere_ssh::SshError;
use anywhere_vt::VtError;
use thiserror::Error;

/// Unified error type returned by `anywhere-core` operations.
#[derive(Debug, Error)]
pub enum CoreError {
    #[error("protocol error: {0}")]
    Protocol(#[from] ProtocolError),

    #[error("ssh error: {0}")]
    Ssh(#[from] SshError),

    #[error("terminal emulation error: {0}")]
    Vt(#[from] VtError),

    #[error("storage error: {0}")]
    Storage(#[from] rusqlite::Error),

    #[error("json error: {0}")]
    Json(#[from] serde_json::Error),

    #[error("i/o error: {0}")]
    Io(#[from] std::io::Error),

    #[error("machine not found: {0}")]
    MachineNotFound(String),

    #[error("machine is offline: {0}")]
    Offline(String),

    #[error("space not found: {0}")]
    SpaceNotFound(String),

    #[error("tab not found: {0}")]
    TabNotFound(String),

    #[error("pane not found: {0}")]
    PaneNotFound(String),

    #[error("terminal not found: {0}")]
    TerminalNotFound(String),

    #[error("operation cancelled")]
    Cancelled,

    #[error("invalid configuration: {0}")]
    InvalidConfig(String),

    #[error("invalid operation: {0}")]
    InvalidOperation(String),

    #[error("unsafe worktree removal: {reason}")]
    UnsafeWorktreeRemoval {
        reason: String,
        dirty: bool,
        unpushed_submodules: Vec<String>,
        locked: Option<String>,
    },

    #[error("remote command failed: {0}")]
    RemoteCommand(String),
}

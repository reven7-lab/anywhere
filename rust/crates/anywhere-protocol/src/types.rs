//! OpenRPC 1.3.2 domain types, OSC 7501 status types, errors, and capability negotiation.

use crate::wire::WireError;
use serde::{Deserialize, Serialize};
use serde_json::{Map, Value};
use std::collections::{BTreeMap, BTreeSet};
use thiserror::Error;

/// Supported protocol generation.
pub const PROTOCOL_GENERATION: u32 = 1;
/// Minimum compatible core semantic version.
pub const MIN_CORE_VERSION: &str = "0.1.11";
/// Default core RPC methods required by a full client.
pub const REQUIRED_METHODS: &[&str] = &[
    "terminal.run",
    "terminal.list",
    "terminal.kill",
    "terminal.label",
    "terminal.attach",
    "terminal.keep",
    "doc.get",
    "doc.set",
    "events.subscribe",
];

/// Feature name constants advertised in `hello.features`.
pub const FEATURE_FRAMED: &str = "framed";
pub const FEATURE_ATTACH: &str = "attach";
pub const FEATURE_EVENTS: &str = "events";
pub const FEATURE_STATUS: &str = "status";
pub const FEATURE_SHELL: &str = "shell";
pub const FEATURE_RESIZE_NOTIFICATIONS: &str = "resize_notifications";
pub const FEATURE_AUTOMATIC_INPUT: &str = "automatic_input";
pub const FEATURE_RESTART_ENVIRONMENT: &str = "restart_environment";
pub const FEATURE_PUT_CHUNKS: &str = "put_chunks";

/// Structured error metadata attached to a JSON-RPC error response.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct RpcErrorData {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub kind: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub hint: Option<String>,
    #[serde(flatten)]
    pub extra: Map<String, Value>,
}

/// JSON-RPC 2.0 error object returned by the core.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, Error)]
#[error("{}", self.display_message())]
pub struct RpcError {
    pub code: i64,
    pub message: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub data: Option<RpcErrorData>,
}

impl RpcError {
    pub fn kind(&self) -> Option<&str> {
        self.data.as_ref().and_then(|d| d.kind.as_deref())
    }

    pub fn hint(&self) -> Option<&str> {
        self.data.as_ref().and_then(|d| d.hint.as_deref())
    }

    pub fn is_conflict(&self) -> bool {
        self.kind() == Some("conflict")
    }

    pub fn is_not_found(&self) -> bool {
        self.kind() == Some("not_found")
    }

    pub fn is_cancelled(&self) -> bool {
        self.kind() == Some("cancelled")
    }

    fn display_message(&self) -> String {
        match self.hint() {
            Some(hint) if !hint.is_empty() => format!("{} ({hint})", self.message),
            _ => self.message.clone(),
        }
    }
}

/// Capability mismatch discovered during the `hello` handshake.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum CapabilityMismatch {
    #[error("core version {have} is older than minimum required {need}")]
    CoreTooOld { have: String, need: String },
    #[error(
        "core protocol generation {generation} is newer than supported generation {PROTOCOL_GENERATION}"
    )]
    GenerationTooNew { generation: u32 },
    #[error("core is missing required methods: {}", .0.join(", "))]
    MissingMethods(Vec<String>),
    #[error("core refused framed mode during hello")]
    NotFramed,
}

/// Diagnostic details captured when the Plain->Framed `hello` handshake fails.
#[derive(Debug, Clone, PartialEq, Eq, Error)]
#[error("{}", self.display_message())]
pub struct HandshakeError {
    pub message: String,
    pub stderr: String,
    pub banner_lines_skipped: usize,
    pub hc_missing: bool,
}

impl HandshakeError {
    fn display_message(&self) -> String {
        if self.stderr.trim().is_empty() {
            self.message.clone()
        } else {
            format!("{}: {}", self.message, self.stderr.trim())
        }
    }
}

/// Unified error type returned by `anywhere-protocol`.
#[derive(Debug, Error)]
pub enum ProtocolError {
    #[error("wire error: {0}")]
    Wire(#[from] WireError),
    #[error("rpc error: {0}")]
    Rpc(#[from] RpcError),
    #[error("capability mismatch: {0}")]
    CapabilityMismatch(#[from] CapabilityMismatch),
    #[error("handshake failed: {0}")]
    Handshake(#[from] HandshakeError),
    #[error("request `{method}` timed out")]
    Timeout { method: String },
    #[error("connection closed")]
    Closed,
    #[error("invalid response payload for `{context}`: {detail}")]
    InvalidPayload { context: String, detail: String },
    #[error("document CAS update failed after {attempts} conflict(s)")]
    ConflictExhausted { attempts: usize },
    #[error("json error: {0}")]
    Json(#[from] serde_json::Error),
}

impl ProtocolError {
    pub fn rpc_kind(&self) -> Option<&str> {
        match self {
            Self::Rpc(err) => err.kind(),
            _ => None,
        }
    }
}

/// Permanent core identity.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct CoreInfo {
    pub id: String,
    pub name: String,
}

/// OS login session metadata reported by `hello`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LoginSession {
    pub id: u32,
    pub user: u32,
    #[serde(default)]
    pub gui: Option<bool>,
}

/// Response returned by `hello`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HelloResult {
    pub generation: u32,
    pub version: String,
    pub core: CoreInfo,
    pub framed: bool,
    #[serde(default)]
    pub methods: Vec<String>,
    #[serde(default)]
    pub features: Vec<String>,
    #[serde(default)]
    pub keeps_running_after_logout: Option<bool>,
    #[serde(default)]
    pub logout_linger_user: Option<String>,
    #[serde(default)]
    pub login_session: Option<LoginSession>,
}

/// Verified three-layer capabilities derived from `HelloResult`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Capabilities {
    pub generation: u32,
    pub version: String,
    pub core: CoreInfo,
    pub methods: BTreeSet<String>,
    pub features: BTreeSet<String>,
    pub keeps_running_after_logout: Option<bool>,
    pub logout_linger_user: Option<String>,
}

impl Capabilities {
    pub fn has_method(&self, method: &str) -> bool {
        self.methods.contains(method)
    }

    pub fn has_feature(&self, feature: &str) -> bool {
        self.features.contains(feature)
    }

    pub fn supports_automatic_input(&self) -> bool {
        self.has_feature(FEATURE_AUTOMATIC_INPUT)
    }

    pub fn supports_resize_notifications(&self) -> bool {
        self.has_feature(FEATURE_RESIZE_NOTIFICATIONS)
    }

    pub fn supports_put_chunks(&self) -> bool {
        self.has_feature(FEATURE_PUT_CHUNKS)
    }

    pub fn supports_restart_environment(&self) -> bool {
        self.has_feature(FEATURE_RESTART_ENVIRONMENT)
    }
}

/// Parses a semantic version prefix (`major.minor.patch`) numerically.
pub fn parse_semver(version: &str) -> (u64, u64, u64) {
    let mut parts = version
        .trim()
        .trim_start_matches("hc ")
        .trim_start_matches('v')
        .split(['.', '-'])
        .map(|part| part.parse::<u64>().unwrap_or(0));
    (
        parts.next().unwrap_or(0),
        parts.next().unwrap_or(0),
        parts.next().unwrap_or(0),
    )
}

/// Verifies generation, minimum version / required methods, and extracts feature flags.
pub fn negotiate_capabilities(
    hello: &HelloResult,
    required_methods: &[&str],
) -> Result<Capabilities, CapabilityMismatch> {
    if hello.generation > PROTOCOL_GENERATION {
        return Err(CapabilityMismatch::GenerationTooNew {
            generation: hello.generation,
        });
    }
    if hello.generation < PROTOCOL_GENERATION
        || parse_semver(&hello.version) < parse_semver(MIN_CORE_VERSION)
    {
        return Err(CapabilityMismatch::CoreTooOld {
            have: hello.version.clone(),
            need: MIN_CORE_VERSION.to_owned(),
        });
    }
    if !hello.framed {
        return Err(CapabilityMismatch::NotFramed);
    }

    let methods: BTreeSet<String> = hello.methods.iter().cloned().collect();
    let missing: Vec<String> = required_methods
        .iter()
        .filter(|method| !methods.contains(**method))
        .map(|method| (*method).to_owned())
        .collect();
    if !missing.is_empty() {
        return Err(CapabilityMismatch::MissingMethods(missing));
    }

    let features: BTreeSet<String> = hello.features.iter().cloned().collect();
    Ok(Capabilities {
        generation: hello.generation,
        version: hello.version.clone(),
        core: hello.core.clone(),
        methods,
        features,
        keeps_running_after_logout: hello.keeps_running_after_logout,
        logout_linger_user: hello.logout_linger_user.clone(),
    })
}

/// OSC 7501 Program Status state word.
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum StatusState {
    Idle,
    Working,
    Done,
    Blocked,
    Error,
    Clear,
    Other(String),
}

impl StatusState {
    pub fn as_str(&self) -> &str {
        match self {
            Self::Idle => "idle",
            Self::Working => "working",
            Self::Done => "done",
            Self::Blocked => "blocked",
            Self::Error => "error",
            Self::Clear => "clear",
            Self::Other(s) => s.as_str(),
        }
    }

    pub fn is_needs_attention(&self) -> bool {
        matches!(self, Self::Blocked | Self::Error)
    }
}

impl From<&str> for StatusState {
    fn from(value: &str) -> Self {
        match value {
            "idle" => Self::Idle,
            "working" => Self::Working,
            "done" => Self::Done,
            "blocked" => Self::Blocked,
            "error" => Self::Error,
            "clear" => Self::Clear,
            other => Self::Other(other.to_owned()),
        }
    }
}

impl Serialize for StatusState {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_str(self.as_str())
    }
}

impl<'de> Deserialize<'de> for StatusState {
    fn deserialize<D: serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let s = String::deserialize(deserializer)?;
        Ok(Self::from(s.as_str()))
    }
}

/// Reason qualifier for an OSC 7501 `blocked` state.
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum BlockedKind {
    Permission,
    Question,
    Auth,
    Other(String),
}

impl BlockedKind {
    pub fn as_str(&self) -> &str {
        match self {
            Self::Permission => "permission",
            Self::Question => "question",
            Self::Auth => "auth",
            Self::Other(s) => s.as_str(),
        }
    }
}

impl From<&str> for BlockedKind {
    fn from(value: &str) -> Self {
        match value {
            "permission" => Self::Permission,
            "question" => Self::Question,
            "auth" => Self::Auth,
            other => Self::Other(other.to_owned()),
        }
    }
}

impl Serialize for BlockedKind {
    fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        serializer.serialize_str(self.as_str())
    }
}

impl<'de> Deserialize<'de> for BlockedKind {
    fn deserialize<D: serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let s = String::deserialize(deserializer)?;
        Ok(Self::from(s.as_str()))
    }
}

/// Single OSC 7501 status record reported by a program.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Status {
    pub state: StatusState,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub kind: Option<BlockedKind>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub progress: Option<u8>,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub app: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub title: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub msg: String,
}

/// Foreground process metadata sampled for a terminal.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Foreground {
    pub pid: u32,
    pub name: String,
    #[serde(default)]
    pub argv: Vec<String>,
    pub cwd: String,
}

/// Outcome of a template launch first message.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FirstMessage {
    pub sent: bool,
    #[serde(default)]
    pub started: Option<bool>,
    #[serde(default)]
    pub turn: Option<u64>,
    #[serde(default)]
    pub reason: Option<String>,
}

/// Viewer display attributes answered on behalf of programs.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Display {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub fg: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bg: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cursor: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cell: Option<[u32; 2]>,
}

/// Initial terminal grid dimensions passed to `terminal.run`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct InitialSize {
    pub cols: u16,
    pub rows: u16,
}

/// Core terminal snapshot model.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Terminal {
    pub address: String,
    #[serde(default)]
    pub name: Option<String>,
    #[serde(default)]
    pub labels: BTreeMap<String, String>,
    #[serde(default)]
    pub argv: Vec<String>,
    pub cwd: String,
    #[serde(default)]
    pub identity: String,
    pub state: String,
    #[serde(default)]
    pub pid: Option<u32>,
    #[serde(default)]
    pub exit_code: Option<i32>,
    #[serde(default)]
    pub signal: Option<i32>,
    #[serde(default)]
    pub reason: Option<String>,
    pub created_ms: u64,
    #[serde(default)]
    pub finished_ms: Option<u64>,
    #[serde(default)]
    pub screen: String,
    pub cols: u16,
    pub rows: u16,
    #[serde(default)]
    pub title: String,
    #[serde(default)]
    pub keep: bool,
    #[serde(default)]
    pub rm: bool,
    #[serde(default)]
    pub parent: Option<String>,
    #[serde(default)]
    pub notify: bool,
    #[serde(default)]
    pub die_with_parent: bool,
    #[serde(default)]
    pub template: Option<String>,
    #[serde(default)]
    pub first_message: Option<FirstMessage>,
    #[serde(default)]
    pub submit: Option<String>,
    #[serde(default)]
    pub stop: Option<String>,
    #[serde(default)]
    pub paste_gap_ms: Option<u64>,
    #[serde(default)]
    pub status: Option<Status>,
    #[serde(default)]
    pub status_ms: Option<u64>,
    #[serde(default)]
    pub records: BTreeMap<String, Status>,
    #[serde(default)]
    pub reported: bool,
    #[serde(default)]
    pub turn: u64,
    #[serde(default)]
    pub foreground: Option<Foreground>,
}

/// Holder process summary in `server.status`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HolderInfo {
    pub pid: u32,
    pub instance: String,
    pub current: bool,
    pub terminals: usize,
}

/// Result of `server.status`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StatusResult {
    pub core: CoreInfo,
    pub version: String,
    pub pid: u32,
    pub uptime_ms: u64,
    #[serde(default)]
    pub holder: Option<HolderInfo>,
    #[serde(default)]
    pub holders: Vec<HolderInfo>,
    pub live: usize,
    pub finished: usize,
    #[serde(default)]
    pub installed_by: Option<String>,
    #[serde(default)]
    pub keeps_running_after_logout: Option<bool>,
    #[serde(default)]
    pub logout_linger_user: Option<String>,
}

/// Result of `server.stop` and `server.restart`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StopResult {
    pub stopped: bool,
}

/// Result of `terminal.rm` and `machine.rm`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RemoveResult {
    pub removed: String,
}

/// Parameters for `terminal.run`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct TerminalRunParams {
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub argv: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub line: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on: Option<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub env: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub size: Option<InitialSize>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub display: Option<Display>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub labels: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub parent: Option<String>,
    #[serde(default, skip_serializing_if = "is_false")]
    pub no_parent: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub no_notify: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub outlive_parent: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub die_with_parent: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub rm: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub keep: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub wait: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub timeout: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub caller: Option<String>,
}

/// Result of `terminal.run`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct RunResult {
    #[serde(flatten)]
    pub terminal: Terminal,
    #[serde(default)]
    pub output: Option<String>,
    #[serde(default)]
    pub wait: Option<WaitResult>,
}

/// Parameters for `terminal.list`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalListParams {
    #[serde(default, skip_serializing_if = "is_false")]
    pub all: bool,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub labels: BTreeMap<String, String>,
}

/// Result of `terminal.list`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ListResult {
    #[serde(default)]
    pub terminals: Vec<Terminal>,
    #[serde(default)]
    pub hidden_finished: usize,
    #[serde(default)]
    pub machines: Vec<MachineView>,
}

/// Parameters for `terminal.attach`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalAttachParams {
    pub terminal: String,
    pub cols: u16,
    pub rows: u16,
    #[serde(default, skip_serializing_if = "is_false")]
    pub observe: bool,
    #[serde(default, skip_serializing_if = "is_false")]
    pub resize_notifications: bool,
    #[serde(default, skip_serializing_if = "is_zero_usize")]
    pub history: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub display: Option<Display>,
    #[serde(default, skip_serializing_if = "is_false")]
    pub resumed: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub caller: Option<String>,
}

impl TerminalAttachParams {
    pub fn interactive(terminal: impl Into<String>, cols: u16, rows: u16) -> Self {
        Self {
            terminal: terminal.into(),
            cols,
            rows,
            observe: false,
            resize_notifications: false,
            history: 0,
            display: None,
            resumed: false,
            caller: None,
        }
    }

    pub fn observer(terminal: impl Into<String>, cols: u16, rows: u16) -> Self {
        Self {
            terminal: terminal.into(),
            cols,
            rows,
            observe: true,
            resize_notifications: true,
            history: 0,
            display: None,
            resumed: false,
            caller: None,
        }
    }
}

/// Result of `terminal.attach`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AttachResult {
    pub channel: u32,
    pub terminal: Terminal,
    #[serde(default)]
    pub resize_notifications: bool,
    #[serde(default)]
    pub automatic_input: bool,
}

/// Parameters for `terminal.read`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalReadParams {
    pub terminal: String,
    #[serde(default, skip_serializing_if = "is_zero_usize")]
    pub lines: usize,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub caller: Option<String>,
}

/// Result of `terminal.read`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ReadResult {
    pub text: String,
    pub complete: bool,
    pub how: String,
    #[serde(default)]
    pub why: Option<String>,
}

/// Conditional precondition for `terminal.send`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum IdleOrWorking {
    Idle,
    Working,
}

/// Parameters for `terminal.send`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TerminalSendParams {
    pub terminal: String,
    pub text: String,
    #[serde(default, skip_serializing_if = "is_false")]
    pub force: bool,
    #[serde(rename = "if", default, skip_serializing_if = "Option::is_none")]
    pub only_if: Option<IdleOrWorking>,
    #[serde(default, skip_serializing_if = "is_false")]
    pub wait: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub timeout: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub caller: Option<String>,
}

/// Result of `terminal.send`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SendResult {
    #[serde(default)]
    pub started: Option<bool>,
    #[serde(default)]
    pub status: Option<String>,
    pub turn: u64,
    #[serde(default)]
    pub wait: Option<WaitResult>,
}

/// Result of `terminal.keys`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KeysResult {
    #[serde(default)]
    pub status: Option<String>,
    pub turn: u64,
}

/// Result of `terminal.interrupt`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct InterruptResult {
    pub outcome: String,
    pub key: String,
}

/// Child waiting mode for `terminal.wait`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum ChildrenWait {
    Any,
    All,
}

/// Parameters for `terminal.wait`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct TerminalWaitParams {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub terminal: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub children: Option<ChildrenWait>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub output: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub timeout: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub caller: Option<String>,
}

/// Result of `terminal.wait`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WaitResult {
    pub terminal: String,
    pub ended: bool,
    pub reason: String,
    #[serde(default)]
    pub status: Option<String>,
    #[serde(default)]
    pub exit_code: Option<i32>,
    #[serde(default)]
    pub signal: Option<i32>,
    pub turn: u64,
    #[serde(default)]
    pub from: Option<String>,
    #[serde(default)]
    pub children: Vec<WaitResult>,
}

/// Parameters for `terminal.put`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalPutParams {
    pub terminal: String,
    pub name: String,
    /// Base64-encoded file bytes.
    pub data: String,
}

/// Result of `terminal.put` and `terminal.put_finish`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PutResult {
    pub path: String,
    pub bytes: usize,
}

/// Parameters for `terminal.put_begin`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalPutBeginParams {
    pub terminal: String,
    pub name: String,
    pub bytes: usize,
    pub transfer: String,
}

/// Result of `terminal.put_begin`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PutBeginResult {
    pub transfer: String,
}

/// Parameters for `terminal.put_chunk`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TerminalPutChunkParams {
    pub transfer: String,
    pub offset: usize,
    /// Base64-encoded chunk bytes.
    pub data: String,
}

/// Result of `terminal.put_chunk`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PutPieceResult {
    pub bytes: usize,
}

/// Single role template entry from `templates.list`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TemplateInfo {
    pub name: String,
    pub description: String,
    pub command: String,
    #[serde(default)]
    pub error: Option<String>,
}

/// Result of `templates.list`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct TemplatesResult {
    #[serde(default)]
    pub templates: Vec<TemplateInfo>,
}

/// Parameters for `machine.exec`.
#[derive(Debug, Clone, Default, PartialEq, Serialize, Deserialize)]
pub struct MachineExecParams {
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub argv: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub line: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub env: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub timeout: Option<f64>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub input: Option<String>,
}

/// Result of `machine.exec`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExecResult {
    #[serde(default)]
    pub code: Option<i32>,
    #[serde(default)]
    pub signal: Option<i32>,
    pub stdout: String,
    pub stderr: String,
    pub truncated: bool,
    pub timed_out: bool,
    pub ms: u64,
}

/// Parameters for `machine.add`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineAddParams {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub via: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub session: Option<String>,
    #[serde(default, skip_serializing_if = "is_false")]
    pub temporary: bool,
}

/// Saved remote machine record.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Machine {
    pub name: String,
    pub target: String,
    pub id: String,
    pub host: String,
    pub version: String,
    #[serde(default)]
    pub session: Option<String>,
    #[serde(default)]
    pub temporary: bool,
    #[serde(default)]
    pub via: bool,
    #[serde(default)]
    pub keeps_running_after_logout: Option<bool>,
    #[serde(default)]
    pub logout_linger_user: Option<String>,
}

/// Remote machine profile combined with live link state.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineView {
    pub name: String,
    pub target: String,
    pub id: String,
    pub host: String,
    pub version: String,
    pub state: String,
    #[serde(default)]
    pub session: Option<String>,
    #[serde(default)]
    pub temporary: bool,
    #[serde(default)]
    pub via: bool,
    #[serde(default)]
    pub since_ms: Option<u64>,
    #[serde(default)]
    pub why: Option<String>,
    #[serde(default)]
    pub keeps_running_after_logout: Option<bool>,
    #[serde(default)]
    pub logout_linger_user: Option<String>,
}

/// Result of `machine.list`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineListResult {
    #[serde(default)]
    pub machines: Vec<MachineView>,
}

/// Parameters for `file.read`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileReadParams {
    pub path: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub offset: Option<usize>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub limit: Option<usize>,
}

/// Result of `file.read`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileReadResult {
    pub text: String,
    pub first: usize,
    pub last: usize,
    pub lines: usize,
}

/// Parameters for `file.write`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileWriteParams {
    pub path: String,
    /// Base64-encoded file content.
    pub data: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
}

/// Single exact replacement for `file.edit`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileEdit {
    pub old: String,
    pub new: String,
}

/// Parameters for `file.edit`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileEditParams {
    pub path: String,
    pub edits: Vec<FileEdit>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub on: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub cwd: Option<String>,
}

/// Result of `file.write` and `file.edit`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileResult {
    pub path: String,
    pub bytes: usize,
}

/// Result of `doc.get`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct DocGetResult {
    pub value: Value,
    pub version: u64,
}

/// Result of `doc.set`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DocSetResult {
    pub version: u64,
}

/// Parameters for `events.subscribe`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct EventsSubscribeParams {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub terminal: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub children_of: Option<String>,
    #[serde(default, skip_serializing_if = "BTreeMap::is_empty")]
    pub labels: BTreeMap<String, String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub docs: Vec<String>,
}

/// Result of `events.subscribe`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SubscribeResult {
    pub seq: u64,
    #[serde(default)]
    pub terminals: Vec<Terminal>,
    #[serde(default)]
    pub channel: Option<u32>,
}

fn is_false(value: &bool) -> bool {
    !*value
}

fn is_zero_usize(value: &usize) -> bool {
    *value == 0
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn sample_hello(
        generation: u32,
        version: &str,
        framed: bool,
        methods: &[&str],
        features: &[&str],
    ) -> HelloResult {
        HelloResult {
            generation,
            version: version.into(),
            core: CoreInfo {
                id: "core-1".into(),
                name: "devbox".into(),
            },
            framed,
            methods: methods.iter().map(|s| (*s).to_owned()).collect(),
            features: features.iter().map(|s| (*s).to_owned()).collect(),
            keeps_running_after_logout: Some(false),
            logout_linger_user: Some("alice".into()),
            login_session: None,
        }
    }

    #[test]
    fn three_layer_capability_negotiation_checks_generation_version_methods_and_features() {
        let ok_hello = sample_hello(
            1,
            "0.1.22",
            true,
            REQUIRED_METHODS,
            &[
                FEATURE_FRAMED,
                FEATURE_AUTOMATIC_INPUT,
                FEATURE_RESIZE_NOTIFICATIONS,
                FEATURE_PUT_CHUNKS,
            ],
        );
        let caps = negotiate_capabilities(&ok_hello, REQUIRED_METHODS).unwrap();
        assert_eq!(caps.generation, 1);
        assert!(caps.supports_automatic_input());
        assert!(caps.supports_resize_notifications());
        assert!(caps.supports_put_chunks());
        assert!(!caps.supports_restart_environment());
        assert_eq!(caps.keeps_running_after_logout, Some(false));
        assert_eq!(caps.logout_linger_user.as_deref(), Some("alice"));

        // Layer 1: generation checks
        assert_eq!(
            negotiate_capabilities(
                &sample_hello(2, "1.0.0", true, REQUIRED_METHODS, &[]),
                REQUIRED_METHODS
            ),
            Err(CapabilityMismatch::GenerationTooNew { generation: 2 })
        );
        assert_eq!(
            negotiate_capabilities(
                &sample_hello(0, "0.1.22", true, REQUIRED_METHODS, &[]),
                REQUIRED_METHODS
            ),
            Err(CapabilityMismatch::CoreTooOld {
                have: "0.1.22".into(),
                need: MIN_CORE_VERSION.into(),
            })
        );

        // Framed negotiation required
        assert_eq!(
            negotiate_capabilities(
                &sample_hello(1, "0.1.22", false, REQUIRED_METHODS, &[]),
                REQUIRED_METHODS
            ),
            Err(CapabilityMismatch::NotFramed)
        );

        // Layer 2: minimum semantic version & required methods
        assert!(parse_semver("0.10.0") > parse_semver("0.9.9"));
        assert_eq!(
            negotiate_capabilities(
                &sample_hello(1, "0.1.10", true, REQUIRED_METHODS, &[]),
                REQUIRED_METHODS
            ),
            Err(CapabilityMismatch::CoreTooOld {
                have: "0.1.10".into(),
                need: MIN_CORE_VERSION.into(),
            })
        );
        assert_eq!(
            negotiate_capabilities(
                &sample_hello(1, "0.1.22", true, &["terminal.run"], REQUIRED_METHODS),
                REQUIRED_METHODS
            ),
            Err(CapabilityMismatch::MissingMethods(
                REQUIRED_METHODS[1..]
                    .iter()
                    .map(|s| (*s).to_owned())
                    .collect()
            ))
        );
    }

    #[test]
    fn osc_7501_status_deserializes_known_states_blocked_kinds_and_unknown_forward_values() {
        let blocked: Status = serde_json::from_value(json!({
            "state": "blocked",
            "kind": "permission",
            "progress": 42,
            "app": "codex",
            "title": "Approve write",
            "msg": "Allow editing Cargo.toml?"
        }))
        .unwrap();
        assert_eq!(blocked.state, StatusState::Blocked);
        assert!(blocked.state.is_needs_attention());
        assert_eq!(blocked.kind, Some(BlockedKind::Permission));
        assert_eq!(blocked.progress, Some(42));
        assert_eq!(blocked.app, "codex");

        let future: Status = serde_json::from_value(json!({
            "state": "queued",
            "kind": "confirm"
        }))
        .unwrap();
        assert_eq!(future.state, StatusState::Other("queued".into()));
        assert_eq!(future.kind, Some(BlockedKind::Other("confirm".into())));
        assert_eq!(serde_json::to_value(&future).unwrap()["state"], "queued");
    }
}

use serde::{Deserialize, Serialize};
use thiserror::Error;

/// Connection phase at which an SSH operation failed.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DiagnosticStage {
    Dns,
    Tcp,
    JumpHandshake,
    TargetHandshake,
    HostKey,
    Auth,
    HcMissing,
    Exec,
    Config,
}

/// Which hop in a 0-hop or 1-hop connection encountered an error.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum HopKind {
    JumpHost,
    Target,
}

/// Specific reason host key verification rejected a server identity.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum HostKeyFailure {
    Revoked {
        fingerprint: String,
    },
    KeyChanged {
        expected_fingerprints: Vec<String>,
        actual_fingerprint: String,
    },
    CertificateInvalid {
        reason: String,
    },
    RejectedByUser {
        fingerprint: String,
    },
    Untrusted {
        fingerprint: String,
    },
}

/// Structured, staged error type for SSH connectivity, credentials, and configuration.
#[derive(Debug, Error)]
pub enum SshError {
    #[error("DNS lookup failed for {host}: {message}")]
    Dns { host: String, message: String },

    #[error("TCP connection failed for {host}:{port}: {message}")]
    Tcp {
        host: String,
        port: u16,
        message: String,
    },

    #[error("Jump Host handshake failed for {jump_host}: {message}")]
    JumpHandshake { jump_host: String, message: String },

    #[error("Target Machine handshake failed for {host}:{port}: {message}")]
    TargetHandshake {
        host: String,
        port: u16,
        message: String,
    },

    #[error("Host key verification failed for {host}:{port}: {reason:?}")]
    HostKey {
        host: String,
        port: u16,
        reason: HostKeyFailure,
    },

    #[error("Authentication failed on {hop:?}: {message}")]
    Auth { hop: HopKind, message: String },

    #[error("Certificate '{key_id}' expired at unix timestamp {valid_before}")]
    CertificateExpired { key_id: String, valid_before: u64 },

    #[error("Certificate '{key_id}' is not valid until unix timestamp {valid_after}")]
    CertificateNotYetValid { key_id: String, valid_after: u64 },

    #[error(
        "Certificate public key ({cert_fingerprint}) does not match private key ({key_fingerprint})"
    )]
    CertificateKeyMismatch {
        cert_fingerprint: String,
        key_fingerprint: String,
    },

    #[error("Invalid credential: {0}")]
    InvalidCredential(String),

    #[error("herdr-core is not installed or not executable on remote machine: {stderr}")]
    HcMissing { stderr: String },

    #[error("Multi-hop ProxyJump is unsupported (only 0-hop or 1-hop Jump Host allowed): {spec}")]
    MultiHopUnsupported { spec: String },

    #[error("Jump Host '{jump_host}' disconnected")]
    JumpDisconnected { jump_host: String },

    #[error("Remote exec channel failed: {message}")]
    Channel { message: String },

    #[error("Invalid SSH configuration: {0}")]
    Config(String),

    #[error("I/O error: {0}")]
    Io(#[from] std::io::Error),
}

impl SshError {
    /// Returns the coarse connection stage for user-facing diagnostics.
    pub fn stage(&self) -> DiagnosticStage {
        match self {
            Self::Dns { .. } => DiagnosticStage::Dns,
            Self::Tcp { .. } => DiagnosticStage::Tcp,
            Self::JumpHandshake { .. } | Self::JumpDisconnected { .. } => {
                DiagnosticStage::JumpHandshake
            }
            Self::TargetHandshake { .. } => DiagnosticStage::TargetHandshake,
            Self::HostKey { .. } => DiagnosticStage::HostKey,
            Self::Auth { .. }
            | Self::CertificateExpired { .. }
            | Self::CertificateNotYetValid { .. }
            | Self::CertificateKeyMismatch { .. }
            | Self::InvalidCredential(_) => DiagnosticStage::Auth,
            Self::HcMissing { .. } => DiagnosticStage::HcMissing,
            Self::Channel { .. } | Self::Io(_) => DiagnosticStage::Exec,
            Self::MultiHopUnsupported { .. } | Self::Config(_) => DiagnosticStage::Config,
        }
    }

    /// Returns true when automatic reconnect backoff should pause for human action.
    pub fn should_pause_retry(&self) -> bool {
        matches!(
            self.stage(),
            DiagnosticStage::HostKey
                | DiagnosticStage::Auth
                | DiagnosticStage::HcMissing
                | DiagnosticStage::Config
        )
    }
}

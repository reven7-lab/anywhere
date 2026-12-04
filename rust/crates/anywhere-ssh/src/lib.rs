//! Direct SSH and single-hop Jump Host transport with key and CA certificate auth.

pub mod bootstrap;
pub mod credential;
pub mod error;
pub mod known_hosts;
pub mod ssh_config;
pub mod transport;

pub use bootstrap::{BootstrapOptions, RemoteOs, build_connect_command, classify_exec_failure};
pub use credential::{
    CertValidityStatus, CertificateInfo, CertificateKind, GeneratedKeyPair, KeyAlgorithm,
    SecretText, SshCredential, decode_private_key, generate_keypair, inspect_certificate,
    verify_certificate_matches_key,
};
pub use error::{DiagnosticStage, HopKind, HostKeyFailure, SshError};
pub use known_hosts::{
    HostKeyDecision, HostKeyPrompt, HostKeyVerifier, HostVerificationResult, KnownHostsStore,
    KnownHostsVerifier,
};
pub use ssh_config::{
    CredentialSlotHint, ImportedJumpHost, ImportedSshProfile, MAX_INCLUDE_DEPTH,
    ProxyJumpEndpoint, SkippedHostEntry, SshConfigImportResult, parse_single_proxy_jump,
    parse_ssh_config_file, parse_ssh_config_text, parse_ssh_config_with_loader,
};
pub use transport::{
    AsyncStream, AuthCallbacks, AuthFuture, BoxAsyncStream, ConnectPolicy, DisconnectEvent,
    ExecBridge, ExecDiagnostics, ExecOutput, JumpHostPool, JumpHostSpec, KeyboardInteractivePrompt,
    KeyboardInteractiveRequest, NoopAuthCallbacks, PasswordPrompt, SshConnection, SshProfile,
    StreamDialer, validate_hop_chain,
};

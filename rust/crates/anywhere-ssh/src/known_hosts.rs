use std::future::Future;
use std::pin::Pin;
use std::str::FromStr;
use std::sync::{Arc, RwLock};

use hmac::{Hmac, KeyInit, Mac};
use russh::keys::PublicKeyOrCertificate;
use russh::keys::ssh_key::certificate::CertType;
use russh::keys::ssh_key::known_hosts::{Entry, HostPatterns, KnownHosts, Marker};
use russh::keys::ssh_key::{Certificate, HashAlg, PublicKey};
use serde::{Deserialize, Serialize};
use sha1::Sha1;

use crate::credential::current_unix_secs;
use crate::error::{HopKind, HostKeyFailure, SshError};

/// Outcome of verifying a server's public key or host certificate against `known_hosts`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum HostVerificationResult {
    Trusted,
    Unknown {
        host: String,
        port: u16,
        fingerprint_sha256: String,
        algorithm: String,
        public_key_openssh: String,
    },
    Revoked {
        host: String,
        port: u16,
        fingerprint_sha256: String,
    },
    KeyChanged {
        host: String,
        port: u16,
        expected_fingerprints: Vec<String>,
        actual_fingerprint: String,
        actual_public_key_openssh: String,
    },
    CertificateInvalid {
        host: String,
        port: u16,
        reason: String,
    },
}

/// Information shown to the user during a first-use (TOFU) host key prompt.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HostKeyPrompt {
    pub host: String,
    pub port: u16,
    pub algorithm: String,
    pub fingerprint_sha256: String,
    pub public_key_openssh: String,
}

/// User decision returned from a TOFU host key prompt.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum HostKeyDecision {
    AcceptAndRemember,
    AcceptOnce,
    Reject,
}

/// In-memory store backed by `ssh_key::known_hosts::KnownHosts` with full `@cert-authority`
/// and `@revoked` support.
#[derive(Debug, Clone, Default)]
pub struct KnownHostsStore {
    entries: Vec<Entry>,
}

impl KnownHostsStore {
    pub fn new() -> Self {
        Self::default()
    }

    /// Parses OpenSSH `known_hosts` text using `ssh_key::known_hosts::KnownHosts`.
    pub fn parse(input: &str) -> Result<Self, SshError> {
        let mut entries = Vec::new();
        for item in KnownHosts::new(input) {
            let entry = item.map_err(|e| {
                SshError::Config(format!("failed to parse known_hosts entry: {e}"))
            })?;
            entries.push(entry);
        }
        Ok(Self { entries })
    }

    pub fn entries(&self) -> &[Entry] {
        &self.entries
    }

    /// Appends a trusted plain host key entry.
    pub fn add_host_key(
        &mut self,
        host: &str,
        port: u16,
        public_key: &PublicKey,
    ) -> Result<(), SshError> {
        let line = format!(
            "{} {}",
            canonical_host_port(host, port),
            public_key
                .to_openssh()
                .map_err(|e| SshError::Config(format!("failed to encode host key: {e}")))?
        );
        let entry = Entry::from_str(&line)
            .map_err(|e| SshError::Config(format!("failed to construct known_hosts entry: {e}")))?;
        self.entries.push(entry);
        Ok(())
    }

    /// Replaces any existing plain host key entries for `(host, port)` with `public_key`.
    pub fn replace_host_key(
        &mut self,
        host: &str,
        port: u16,
        public_key: &PublicKey,
    ) -> Result<(), SshError> {
        self.entries.retain(|entry| {
            !(entry.marker().is_none() && host_patterns_match(entry.host_patterns(), host, port))
        });
        self.add_host_key(host, port, public_key)
    }

    /// Appends a `@cert-authority` entry trusting a host CA for `host_patterns`.
    pub fn add_cert_authority(
        &mut self,
        host_patterns: &str,
        ca_public_key: &PublicKey,
    ) -> Result<(), SshError> {
        let line = format!(
            "@cert-authority {host_patterns} {}",
            ca_public_key
                .to_openssh()
                .map_err(|e| SshError::Config(format!("failed to encode CA key: {e}")))?
        );
        let entry = Entry::from_str(&line)
            .map_err(|e| SshError::Config(format!("failed to construct CA entry: {e}")))?;
        self.entries.push(entry);
        Ok(())
    }

    /// Serializes all stored entries back into OpenSSH `known_hosts` format.
    pub fn to_openssh_text(&self) -> String {
        let mut out = String::new();
        for entry in &self.entries {
            out.push_str(&entry.to_string());
            out.push('\n');
        }
        out
    }

    /// Verifies a server's public key or host certificate at `now_unix`.
    pub fn verify(
        &self,
        host: &str,
        port: u16,
        presented: &PublicKeyOrCertificate,
        now_unix: u64,
    ) -> HostVerificationResult {
        match presented {
            PublicKeyOrCertificate::PublicKey { key, .. } => {
                self.verify_plain_key(host, port, key)
            }
            PublicKeyOrCertificate::Certificate(cert) => {
                self.verify_host_cert(host, port, cert, now_unix)
            }
        }
    }

    fn verify_plain_key(&self, host: &str, port: u16, key: &PublicKey) -> HostVerificationResult {
        let fingerprint = key.fingerprint(HashAlg::Sha256).to_string();

        if self.is_revoked(host, port, key.key_data()) {
            return HostVerificationResult::Revoked {
                host: host.to_owned(),
                port,
                fingerprint_sha256: fingerprint,
            };
        }

        let mut known_for_host = Vec::new();
        for entry in &self.entries {
            if entry.marker().is_none() && host_patterns_match(entry.host_patterns(), host, port) {
                if entry.public_key().key_data() == key.key_data() {
                    return HostVerificationResult::Trusted;
                }
                known_for_host.push(entry.public_key().fingerprint(HashAlg::Sha256).to_string());
            }
        }

        let public_key_openssh = key.to_openssh().unwrap_or_default();
        if !known_for_host.is_empty() {
            return HostVerificationResult::KeyChanged {
                host: host.to_owned(),
                port,
                expected_fingerprints: known_for_host,
                actual_fingerprint: fingerprint,
                actual_public_key_openssh: public_key_openssh,
            };
        }

        HostVerificationResult::Unknown {
            host: host.to_owned(),
            port,
            fingerprint_sha256: fingerprint,
            algorithm: key.algorithm().as_str().to_owned(),
            public_key_openssh,
        }
    }

    fn verify_host_cert(
        &self,
        host: &str,
        port: u16,
        cert: &Certificate,
        now_unix: u64,
    ) -> HostVerificationResult {
        let key_fp = cert.public_key().fingerprint(HashAlg::Sha256).to_string();
        let ca_fp = cert.signature_key().fingerprint(HashAlg::Sha256).to_string();

        if self.is_revoked(host, port, cert.public_key()) {
            return HostVerificationResult::Revoked {
                host: host.to_owned(),
                port,
                fingerprint_sha256: key_fp,
            };
        }
        if self.is_revoked(host, port, cert.signature_key()) {
            return HostVerificationResult::Revoked {
                host: host.to_owned(),
                port,
                fingerprint_sha256: ca_fp,
            };
        }

        if cert.cert_type() != CertType::Host {
            return HostVerificationResult::CertificateInvalid {
                host: host.to_owned(),
                port,
                reason: "certificate is not a host certificate".to_owned(),
            };
        }

        if !cert.critical_options().is_empty() {
            return HostVerificationResult::CertificateInvalid {
                host: host.to_owned(),
                port,
                reason: "host certificate contains unrecognized critical options".to_owned(),
            };
        }

        if !cert_matches_host_principal(cert, host) {
            return HostVerificationResult::CertificateInvalid {
                host: host.to_owned(),
                port,
                reason: format!("host certificate principals do not authorize '{host}'"),
            };
        }

        let trusted_cas: Vec<_> = self
            .entries
            .iter()
            .filter(|entry| {
                entry.marker() == Some(&Marker::CertAuthority)
                    && host_patterns_match(entry.host_patterns(), host, port)
            })
            .map(|entry| entry.public_key().fingerprint(HashAlg::Sha256))
            .collect();

        if trusted_cas.is_empty() {
            // Fall back to plain host key verification when no @cert-authority matches this host.
            let plain = PublicKey::new(cert.public_key().clone(), "");
            return self.verify_plain_key(host, port, &plain);
        }

        match cert.validate_at(now_unix, trusted_cas.iter()) {
            Ok(()) => HostVerificationResult::Trusted,
            Err(e) => HostVerificationResult::CertificateInvalid {
                host: host.to_owned(),
                port,
                reason: format!("host certificate validation failed: {e}"),
            },
        }
    }

    fn is_revoked(
        &self,
        host: &str,
        port: u16,
        key_data: &russh::keys::ssh_key::public::KeyData,
    ) -> bool {
        self.entries.iter().any(|entry| {
            entry.marker() == Some(&Marker::Revoked)
                && host_patterns_match(entry.host_patterns(), host, port)
                && entry.public_key().key_data() == key_data
        })
    }
}

/// Async host key verifier plugged into `russh`'s `Handler::check_server_key` on every hop.
pub trait HostKeyVerifier: Send + Sync {
    fn verify_server_key<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>>;

    /// Verifies a server host key with explicit hop context (Jump Host vs target Machine).
    fn verify_hop_server_key<'a>(
        &'a self,
        _hop: HopKind,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
        self.verify_server_key(host, port, presented)
    }
}

type TofuCallback = Arc<
    dyn Fn(HostKeyPrompt) -> Pin<Box<dyn Future<Output = HostKeyDecision> + Send>> + Send + Sync,
>;

/// Thread-safe `known_hosts` verifier with an injectable TOFU prompt callback.
pub struct KnownHostsVerifier {
    store: Arc<RwLock<KnownHostsStore>>,
    on_unknown: TofuCallback,
    clock: Arc<dyn Fn() -> u64 + Send + Sync>,
}

impl KnownHostsVerifier {
    pub fn new<F, Fut>(store: KnownHostsStore, on_unknown: F) -> Self
    where
        F: Fn(HostKeyPrompt) -> Fut + Send + Sync + 'static,
        Fut: Future<Output = HostKeyDecision> + Send + 'static,
    {
        Self {
            store: Arc::new(RwLock::new(store)),
            on_unknown: Arc::new(move |prompt| Box::pin(on_unknown(prompt))),
            clock: Arc::new(current_unix_secs),
        }
    }

    /// Creates a strict verifier that rejects unknown host keys without prompting.
    pub fn strict(store: KnownHostsStore) -> Self {
        Self::new(store, |_| async { HostKeyDecision::Reject })
    }

    /// Overrides the clock used for host certificate validity checks (useful in deterministic tests).
    pub fn with_clock<C>(mut self, clock: C) -> Self
    where
        C: Fn() -> u64 + Send + Sync + 'static,
    {
        self.clock = Arc::new(clock);
        self
    }

    /// Returns a snapshot of the underlying `KnownHostsStore`.
    pub fn snapshot(&self) -> KnownHostsStore {
        self.store
            .read()
            .expect("known_hosts lock poisoned")
            .clone()
    }
}

impl HostKeyVerifier for KnownHostsVerifier {
    fn verify_server_key<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
        Box::pin(async move {
            let now = (self.clock)();
            let outcome = {
                let guard = self.store.read().expect("known_hosts lock poisoned");
                guard.verify(host, port, presented, now)
            };

            match outcome {
                HostVerificationResult::Trusted => Ok(()),
                HostVerificationResult::Revoked {
                    host,
                    port,
                    fingerprint_sha256,
                } => Err(SshError::HostKey {
                    host,
                    port,
                    reason: HostKeyFailure::Revoked {
                        fingerprint: fingerprint_sha256,
                    },
                }),
                HostVerificationResult::KeyChanged {
                    host,
                    port,
                    expected_fingerprints,
                    actual_fingerprint,
                    ..
                } => Err(SshError::HostKey {
                    host,
                    port,
                    reason: HostKeyFailure::KeyChanged {
                        expected_fingerprints,
                        actual_fingerprint,
                    },
                }),
                HostVerificationResult::CertificateInvalid { host, port, reason } => {
                    Err(SshError::HostKey {
                        host,
                        port,
                        reason: HostKeyFailure::CertificateInvalid { reason },
                    })
                }
                HostVerificationResult::Unknown {
                    host,
                    port,
                    fingerprint_sha256,
                    algorithm,
                    public_key_openssh,
                } => {
                    let prompt = HostKeyPrompt {
                        host: host.clone(),
                        port,
                        algorithm,
                        fingerprint_sha256: fingerprint_sha256.clone(),
                        public_key_openssh,
                    };
                    match (self.on_unknown)(prompt).await {
                        HostKeyDecision::AcceptAndRemember => {
                            let mut guard = self.store.write().expect("known_hosts lock poisoned");
                            guard.add_host_key(&host, port, &presented.public_key())?;
                            Ok(())
                        }
                        HostKeyDecision::AcceptOnce => Ok(()),
                        HostKeyDecision::Reject => Err(SshError::HostKey {
                            host,
                            port,
                            reason: HostKeyFailure::RejectedByUser {
                                fingerprint: fingerprint_sha256,
                            },
                        }),
                    }
                }
            }
        })
    }
}

fn canonical_host_port(host: &str, port: u16) -> String {
    let normalized = host.to_ascii_lowercase();
    if port == 22 {
        normalized
    } else {
        format!("[{normalized}]:{port}")
    }
}

fn cert_matches_host_principal(cert: &Certificate, host: &str) -> bool {
    let principals = cert.valid_principals();
    if principals.is_empty() {
        return true;
    }
    let host_lower = host.to_ascii_lowercase();
    principals
        .iter()
        .any(|p| p.to_ascii_lowercase() == host_lower)
}

fn host_patterns_match(patterns: &HostPatterns, host: &str, port: u16) -> bool {
    let canonical = canonical_host_port(host, port);
    match patterns {
        HostPatterns::HashedName { salt, hash } => {
            let Ok(mut mac) = Hmac::<Sha1>::new_from_slice(salt) else {
                return false;
            };
            mac.update(canonical.as_bytes());
            mac.verify_slice(hash).is_ok()
        }
        HostPatterns::Patterns(list) => {
            let host_lower = host.to_ascii_lowercase();
            let bracketed = format!("[{host_lower}]:{port}");
            let mut matched = false;
            for raw in list {
                let (negated, pat) = match raw.strip_prefix('!') {
                    Some(p) => (true, p.to_ascii_lowercase()),
                    None => (false, raw.to_ascii_lowercase()),
                };
                let is_hit = match_single_pattern(&pat, &host_lower, &bracketed, port);
                if is_hit {
                    if negated {
                        return false;
                    }
                    matched = true;
                }
            }
            matched
        }
    }
}

fn match_single_pattern(pattern: &str, host_lower: &str, bracketed: &str, port: u16) -> bool {
    if pattern == "*" {
        return true;
    }
    if pattern.starts_with('[') {
        return glob_match(pattern, bracketed);
    }
    if port != 22 {
        return false;
    }
    glob_match(pattern, host_lower)
}

fn glob_match(pattern: &str, text: &str) -> bool {
    let p: Vec<char> = pattern.chars().collect();
    let t: Vec<char> = text.chars().collect();
    let (mut pi, mut ti) = (0usize, 0usize);
    let mut star_idx: Option<usize> = None;
    let mut match_ti = 0usize;

    while ti < t.len() {
        if pi < p.len() && (p[pi] == '?' || p[pi] == t[ti]) {
            pi += 1;
            ti += 1;
        } else if pi < p.len() && p[pi] == '*' {
            star_idx = Some(pi);
            match_ti = ti;
            pi += 1;
        } else if let Some(si) = star_idx {
            pi = si + 1;
            match_ti += 1;
            ti = match_ti;
        } else {
            return false;
        }
    }

    while pi < p.len() && p[pi] == '*' {
        pi += 1;
    }
    pi == p.len()
}

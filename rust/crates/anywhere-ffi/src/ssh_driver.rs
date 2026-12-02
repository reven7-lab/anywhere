//! Live SSH dial driver bridging `anywhere-ssh` (`JumpHostPool`, `HostKeyVerifier`,
//! `AuthCallbacks`) with `AnywhereCore` and interactive FFI prompt streams.

use crate::types::{
    FfiAuthPrompt, FfiAuthPromptField, FfiAuthPromptKind, FfiAuthResponse, FfiConnectCredentials,
    FfiError, FfiHopKind, FfiHostKeyCertDetails, FfiHostKeyDecision, FfiHostKeyFailureReason,
    FfiHostKeyPrompt,
};
use anywhere_core::{
    AnywhereCore, LocalStore, MachineConnectionState, ProtocolCoreTransport, SshProfileRecord,
};
use anywhere_protocol::HandshakeConfig;
use anywhere_ssh::{
    AuthCallbacks, AuthFuture, BootstrapOptions, ConnectPolicy, HopKind, HostKeyFailure,
    HostKeyVerifier, HostVerificationResult, JumpHostPool, JumpHostSpec,
    KeyboardInteractiveRequest, KnownHostsStore, PasswordPrompt, SecretText, SshConnection,
    SshCredential, SshError, SshProfile, decode_private_key,
};
use russh::keys::PublicKeyOrCertificate;
use russh::keys::ssh_key::HashAlg;
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::time::{SystemTime, UNIX_EPOCH};
use tokio::sync::{broadcast, oneshot};
use tokio::task::JoinHandle;

fn now_unix_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn now_unix_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(0)
}

struct PendingHostKey {
    prompt: FfiHostKeyPrompt,
    tx: oneshot::Sender<FfiHostKeyDecision>,
}

struct PendingAuth {
    prompt: FfiAuthPrompt,
    tx: oneshot::Sender<FfiAuthResponse>,
}

/// Coordinates asynchronous host-key and interactive-auth prompt round-trips across FFI streams.
pub struct PromptBroker {
    next_id: AtomicU64,
    host_key_tx: broadcast::Sender<FfiHostKeyPrompt>,
    auth_tx: broadcast::Sender<FfiAuthPrompt>,
    pending_host_keys: Mutex<HashMap<String, PendingHostKey>>,
    pending_auth: Mutex<HashMap<String, PendingAuth>>,
}

impl Default for PromptBroker {
    fn default() -> Self {
        Self::new()
    }
}

impl PromptBroker {
    pub fn new() -> Self {
        let (host_key_tx, _) = broadcast::channel(64);
        let (auth_tx, _) = broadcast::channel(64);
        Self {
            next_id: AtomicU64::new(1),
            host_key_tx,
            auth_tx,
            pending_host_keys: Mutex::new(HashMap::new()),
            pending_auth: Mutex::new(HashMap::new()),
        }
    }

    pub fn next_request_id(&self, prefix: &str) -> String {
        let n = self.next_id.fetch_add(1, Ordering::Relaxed);
        format!("{prefix}-{n}")
    }

    pub fn subscribe_host_key_prompts(
        &self,
    ) -> (Vec<FfiHostKeyPrompt>, broadcast::Receiver<FfiHostKeyPrompt>) {
        let pending = self
            .pending_host_keys
            .lock()
            .unwrap()
            .values()
            .map(|p| p.prompt.clone())
            .collect();
        (pending, self.host_key_tx.subscribe())
    }

    pub fn subscribe_auth_prompts(
        &self,
    ) -> (Vec<FfiAuthPrompt>, broadcast::Receiver<FfiAuthPrompt>) {
        let pending = self
            .pending_auth
            .lock()
            .unwrap()
            .values()
            .map(|p| p.prompt.clone())
            .collect();
        (pending, self.auth_tx.subscribe())
    }

    pub async fn request_host_key(&self, prompt: FfiHostKeyPrompt) -> FfiHostKeyDecision {
        let (tx, rx) = oneshot::channel();
        let id = prompt.request_id.clone();
        {
            self.pending_host_keys.lock().unwrap().insert(
                id.clone(),
                PendingHostKey {
                    prompt: prompt.clone(),
                    tx,
                },
            );
        }
        let _ = self.host_key_tx.send(prompt);
        let decision = rx.await.unwrap_or(FfiHostKeyDecision::Reject);
        self.pending_host_keys.lock().unwrap().remove(&id);
        decision
    }

    pub fn resolve_host_key(&self, request_id: &str, decision: FfiHostKeyDecision) -> bool {
        let entry = self.pending_host_keys.lock().unwrap().remove(request_id);
        match entry {
            Some(pending) => pending.tx.send(decision).is_ok(),
            None => false,
        }
    }

    pub async fn request_auth(&self, prompt: FfiAuthPrompt) -> FfiAuthResponse {
        let (tx, rx) = oneshot::channel();
        let id = prompt.request_id.clone();
        {
            self.pending_auth.lock().unwrap().insert(
                id.clone(),
                PendingAuth {
                    prompt: prompt.clone(),
                    tx,
                },
            );
        }
        let _ = self.auth_tx.send(prompt);
        let response = rx.await.unwrap_or(FfiAuthResponse {
            cancelled: true,
            answers: Vec::new(),
        });
        self.pending_auth.lock().unwrap().remove(&id);
        response
    }

    pub fn resolve_auth(&self, request_id: &str, response: FfiAuthResponse) -> bool {
        let entry = self.pending_auth.lock().unwrap().remove(request_id);
        match entry {
            Some(pending) => pending.tx.send(response).is_ok(),
            None => false,
        }
    }

    pub fn cancel_all_pending(&self) {
        let hk_entries: Vec<PendingHostKey> = self
            .pending_host_keys
            .lock()
            .unwrap()
            .drain()
            .map(|(_, v)| v)
            .collect();
        for item in hk_entries {
            let _ = item.tx.send(FfiHostKeyDecision::Reject);
        }

        let auth_entries: Vec<PendingAuth> = self
            .pending_auth
            .lock()
            .unwrap()
            .drain()
            .map(|(_, v)| v)
            .collect();
        for item in auth_entries {
            let _ = item.tx.send(FfiAuthResponse {
                cancelled: true,
                answers: Vec::new(),
            });
        }
    }
}

#[derive(Debug, Clone)]
struct ActiveDialContext {
    machine_id: String,
    hop: HopKind,
}

/// Host key verifier backed by `LocalStore` + `KnownHostsStore` and `PromptBroker`.
pub struct DriverHostKeyVerifier {
    known_hosts: Arc<RwLock<KnownHostsStore>>,
    store: Arc<LocalStore>,
    broker: Arc<PromptBroker>,
    active_dials: Arc<Mutex<HashMap<(String, u16), ActiveDialContext>>>,
}

impl DriverHostKeyVerifier {
    fn new(
        known_hosts: Arc<RwLock<KnownHostsStore>>,
        store: Arc<LocalStore>,
        broker: Arc<PromptBroker>,
        active_dials: Arc<Mutex<HashMap<(String, u16), ActiveDialContext>>>,
    ) -> Self {
        Self {
            known_hosts,
            store,
            broker,
            active_dials,
        }
    }

    fn lookup_context(&self, host: &str, port: u16) -> (String, FfiHopKind) {
        let guard = self.active_dials.lock().unwrap();
        match guard.get(&(host.to_ascii_lowercase(), port)) {
            Some(ctx) => (ctx.machine_id.clone(), ctx.hop.into()),
            None => (host.to_owned(), FfiHopKind::Target),
        }
    }
}

fn extract_cert_details(presented: &PublicKeyOrCertificate) -> Option<FfiHostKeyCertDetails> {
    let PublicKeyOrCertificate::Certificate(cert) = presented else {
        return None;
    };
    Some(FfiHostKeyCertDetails {
        key_id: cert.key_id().to_owned(),
        serial: cert.serial(),
        valid_principals: cert.valid_principals().to_vec(),
        valid_after: cert.valid_after(),
        valid_before: cert.valid_before(),
        ca_fingerprint_sha256: cert.signature_key().fingerprint(HashAlg::Sha256).to_string(),
    })
}

impl HostKeyVerifier for DriverHostKeyVerifier {
    fn verify_server_key<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
        Box::pin(async move {
            let now = now_unix_secs();
            let outcome = {
                let guard = self.known_hosts.read().unwrap();
                guard.verify(host, port, presented, now)
            };
            let cert_details = extract_cert_details(presented);
            let (machine_id, hop) = self.lookup_context(host, port);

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
                    let prompt = FfiHostKeyPrompt {
                        request_id: self.broker.next_request_id("hk"),
                        machine_id,
                        hop,
                        host: host.clone(),
                        port,
                        key_type: algorithm,
                        fingerprint_sha256: fingerprint_sha256.clone(),
                        public_key_openssh,
                        failure_reason: FfiHostKeyFailureReason::Unknown,
                        expected_fingerprints: Vec::new(),
                        cert_details,
                    };
                    match self.broker.request_host_key(prompt).await {
                        FfiHostKeyDecision::AcceptAndTrust => {
                            let snapshot = {
                                let mut guard = self.known_hosts.write().unwrap();
                                guard.add_host_key(&host, port, &presented.public_key())?;
                                guard.clone()
                            };
                            let _ = self.store.save_known_hosts_store(&snapshot, now_unix_ms());
                            Ok(())
                        }
                        FfiHostKeyDecision::AcceptOnce => Ok(()),
                        FfiHostKeyDecision::Reject => Err(SshError::HostKey {
                            host,
                            port,
                            reason: HostKeyFailure::RejectedByUser {
                                fingerprint: fingerprint_sha256,
                            },
                        }),
                    }
                }
                HostVerificationResult::KeyChanged {
                    host,
                    port,
                    expected_fingerprints,
                    actual_fingerprint,
                    actual_public_key_openssh,
                } => {
                    let prompt = FfiHostKeyPrompt {
                        request_id: self.broker.next_request_id("hk"),
                        machine_id,
                        hop,
                        host: host.clone(),
                        port,
                        key_type: presented.public_key().algorithm().as_str().to_owned(),
                        fingerprint_sha256: actual_fingerprint.clone(),
                        public_key_openssh: actual_public_key_openssh,
                        failure_reason: FfiHostKeyFailureReason::KeyChanged,
                        expected_fingerprints: expected_fingerprints.clone(),
                        cert_details,
                    };
                    match self.broker.request_host_key(prompt).await {
                        FfiHostKeyDecision::AcceptAndTrust => {
                            let snapshot = {
                                let mut guard = self.known_hosts.write().unwrap();
                                guard.replace_host_key(&host, port, &presented.public_key())?;
                                guard.clone()
                            };
                            let _ = self.store.save_known_hosts_store(&snapshot, now_unix_ms());
                            Ok(())
                        }
                        FfiHostKeyDecision::AcceptOnce | FfiHostKeyDecision::Reject => {
                            Err(SshError::HostKey {
                                host,
                                port,
                                reason: HostKeyFailure::KeyChanged {
                                    expected_fingerprints,
                                    actual_fingerprint,
                                },
                            })
                        }
                    }
                }
            }
        })
    }
}

/// Interactive authentication callbacks routing password and MFA/OTP challenges through `PromptBroker`.
pub struct DriverAuthCallbacks {
    broker: Arc<PromptBroker>,
    active_hosts: Arc<Mutex<HashMap<String, String>>>,
}

impl DriverAuthCallbacks {
    pub fn new(
        broker: Arc<PromptBroker>,
        active_hosts: Arc<Mutex<HashMap<String, String>>>,
    ) -> Self {
        Self {
            broker,
            active_hosts,
        }
    }

    fn machine_for_host(&self, host: &str) -> String {
        self.active_hosts
            .lock()
            .unwrap()
            .get(&host.to_ascii_lowercase())
            .cloned()
            .unwrap_or_else(|| host.to_owned())
    }
}

impl AuthCallbacks for DriverAuthCallbacks {
    fn keyboard_interactive<'a>(
        &'a self,
        request: KeyboardInteractiveRequest,
    ) -> AuthFuture<'a, Option<Vec<SecretText>>> {
        Box::pin(async move {
            let machine_id = self.machine_for_host(&request.host);
            let prompt = FfiAuthPrompt {
                request_id: self.broker.next_request_id("auth"),
                machine_id,
                hop: request.hop.into(),
                host: request.host,
                username: String::new(),
                kind: FfiAuthPromptKind::KeyboardInteractive,
                title: request.name,
                instructions: request.instructions,
                fields: request
                    .prompts
                    .into_iter()
                    .map(|p| FfiAuthPromptField {
                        prompt: p.prompt,
                        echo: p.echo,
                    })
                    .collect(),
            };
            let resp = self.broker.request_auth(prompt).await;
            if resp.cancelled {
                return Ok(None);
            }
            Ok(Some(
                resp.answers.into_iter().map(SecretText::new).collect(),
            ))
        })
    }

    fn password<'a>(&'a self, prompt: PasswordPrompt) -> AuthFuture<'a, Option<SecretText>> {
        Box::pin(async move {
            let machine_id = self.machine_for_host(&prompt.host);
            let ffi_prompt = FfiAuthPrompt {
                request_id: self.broker.next_request_id("auth"),
                machine_id,
                hop: prompt.hop.into(),
                host: prompt.host,
                username: prompt.username.clone(),
                kind: FfiAuthPromptKind::Password,
                title: format!("Password for {}", prompt.username),
                instructions: String::new(),
                fields: vec![FfiAuthPromptField {
                    prompt: "Password".into(),
                    echo: false,
                }],
            };
            let resp = self.broker.request_auth(ffi_prompt).await;
            if resp.cancelled {
                return Ok(None);
            }
            Ok(resp.answers.into_iter().next().map(SecretText::new))
        })
    }
}

struct LiveConnectionEntry {
    conn: Arc<SshConnection>,
    disconnect_watch: JoinHandle<()>,
}

struct SessionCredentials {
    target: SshCredential,
    jump_host: Option<SshCredential>,
}

/// Manages live SSH connections, Jump Host pooling, known_hosts verification, and auth prompts.
pub struct SshDialDriver {
    store: Arc<LocalStore>,
    broker: Arc<PromptBroker>,
    known_hosts: Arc<RwLock<KnownHostsStore>>,
    verifier: Arc<DriverHostKeyVerifier>,
    auth_callbacks: Arc<DriverAuthCallbacks>,
    pool: JumpHostPool,
    active_dials: Arc<Mutex<HashMap<(String, u16), ActiveDialContext>>>,
    active_hosts: Arc<Mutex<HashMap<String, String>>>,
    connections: Mutex<HashMap<String, LiveConnectionEntry>>,
    /// Transient in-memory credentials (zeroized on drop via `SecretText`), never written to SQLite.
    session_creds: Mutex<HashMap<String, SessionCredentials>>,
}

impl SshDialDriver {
    pub fn new(
        store: Arc<LocalStore>,
        broker: Arc<PromptBroker>,
        policy: ConnectPolicy,
    ) -> Result<Self, FfiError> {
        let initial_kh = store.load_known_hosts_store()?;
        let known_hosts = Arc::new(RwLock::new(initial_kh));
        let active_dials = Arc::new(Mutex::new(HashMap::new()));
        let active_hosts = Arc::new(Mutex::new(HashMap::new()));
        let verifier = Arc::new(DriverHostKeyVerifier::new(
            Arc::clone(&known_hosts),
            Arc::clone(&store),
            Arc::clone(&broker),
            Arc::clone(&active_dials),
        ));
        let auth_callbacks = Arc::new(DriverAuthCallbacks::new(
            Arc::clone(&broker),
            Arc::clone(&active_hosts),
        ));
        let pool = JumpHostPool::new(policy, verifier.clone(), auth_callbacks.clone());
        Ok(Self {
            store,
            broker,
            known_hosts,
            verifier,
            auth_callbacks,
            pool,
            active_dials,
            active_hosts,
            connections: Mutex::new(HashMap::new()),
            session_creds: Mutex::new(HashMap::new()),
        })
    }

    pub fn broker(&self) -> &Arc<PromptBroker> {
        &self.broker
    }

    pub fn verifier(&self) -> Arc<DriverHostKeyVerifier> {
        Arc::clone(&self.verifier)
    }

    pub fn auth_callbacks(&self) -> Arc<DriverAuthCallbacks> {
        Arc::clone(&self.auth_callbacks)
    }

    pub fn sync_known_hosts(&self) -> Result<(), FfiError> {
        let reloaded = self.store.load_known_hosts_store()?;
        *self.known_hosts.write().unwrap() = reloaded;
        Ok(())
    }

    async fn unlock_private_key(
        &self,
        machine_id: &str,
        hop: HopKind,
        host: &str,
        username: &str,
        private_key_pem: &SecretText,
        passphrase: Option<SecretText>,
    ) -> Result<Option<SecretText>, SshError> {
        if decode_private_key(
            private_key_pem.expose(),
            passphrase.as_ref().map(|p| p.expose()),
        )
        .is_ok()
        {
            return Ok(passphrase);
        }
        let supplied = self
            .prompt_passphrase(machine_id, hop, host, username)
            .await?;
        decode_private_key(private_key_pem.expose(), Some(supplied.expose()))?;
        Ok(Some(supplied))
    }

    /// Prompts for a transient key passphrase when an encrypted private key has no passphrase supplied.
    pub async fn ensure_key_unlocked(
        &self,
        machine_id: &str,
        hop: HopKind,
        host: &str,
        username: &str,
        cred: SshCredential,
    ) -> Result<SshCredential, SshError> {
        match cred {
            SshCredential::Interactive => Ok(SshCredential::Interactive),
            SshCredential::PrivateKey {
                private_key_pem,
                passphrase,
            } => {
                let passphrase = self
                    .unlock_private_key(
                        machine_id,
                        hop,
                        host,
                        username,
                        &private_key_pem,
                        passphrase,
                    )
                    .await?;
                Ok(SshCredential::PrivateKey {
                    private_key_pem,
                    passphrase,
                })
            }
            SshCredential::Certificate {
                private_key_pem,
                passphrase,
                certificate_openssh,
            } => {
                let passphrase = self
                    .unlock_private_key(
                        machine_id,
                        hop,
                        host,
                        username,
                        &private_key_pem,
                        passphrase,
                    )
                    .await?;
                Ok(SshCredential::Certificate {
                    private_key_pem,
                    passphrase,
                    certificate_openssh,
                })
            }
        }
    }

    async fn prompt_passphrase(
        &self,
        machine_id: &str,
        hop: HopKind,
        host: &str,
        username: &str,
    ) -> Result<SecretText, SshError> {
        let prompt = FfiAuthPrompt {
            request_id: self.broker.next_request_id("auth"),
            machine_id: machine_id.to_owned(),
            hop: hop.into(),
            host: host.to_owned(),
            username: username.to_owned(),
            kind: FfiAuthPromptKind::Passphrase,
            title: format!("Unlock SSH key for {host}"),
            instructions: "Enter the passphrase for your encrypted SSH private key.".into(),
            fields: vec![FfiAuthPromptField {
                prompt: "Passphrase".into(),
                echo: false,
            }],
        };
        let resp = self.broker.request_auth(prompt).await;
        if resp.cancelled {
            return Err(SshError::Auth {
                hop,
                message: "passphrase prompt cancelled by user".into(),
            });
        }
        let pass = resp.answers.into_iter().next().unwrap_or_default();
        if pass.is_empty() {
            return Err(SshError::Auth {
                hop,
                message: "empty passphrase provided".into(),
            });
        }
        Ok(SecretText::new(pass))
    }

    /// Dials a configured Machine over direct SSH or a single-hop Jump Host, bootstraps `herdr-core`,
    /// and attaches the resulting `ProtocolCoreTransport` to `core`.
    pub async fn connect_machine(
        &self,
        core: &Arc<AnywhereCore>,
        machine_id: &str,
        credentials: Option<FfiConnectCredentials>,
    ) -> Result<(), FfiError> {
        let profile = self
            .store
            .list_ssh_profiles()?
            .into_iter()
            .find(|p| p.id == machine_id)
            .ok_or_else(|| FfiError::new("machine_not_found", format!("unknown machine '{machine_id}'")))?;

        let (raw_target_cred, raw_jump_cred) = match credentials {
            Some(c) => {
                let target: SshCredential = c.target.into();
                let jump: Option<SshCredential> = c.jump_host.map(Into::into);
                self.session_creds.lock().unwrap().insert(
                    machine_id.to_owned(),
                    SessionCredentials {
                        target: target.clone(),
                        jump_host: jump.clone(),
                    },
                );
                (target, jump)
            }
            None => {
                let guard = self.session_creds.lock().unwrap();
                match guard.get(machine_id) {
                    Some(existing) => (existing.target.clone(), existing.jump_host.clone()),
                    None => (SshCredential::Interactive, None),
                }
            }
        };

        let jump_spec = self
            .resolve_jump_host(&profile, machine_id, raw_jump_cred)
            .await
            .map_err(|err| {
                self.record_error_and_prune_creds(core, machine_id, &err);
                FfiError::from(err)
            })?;

        let target_cred = self
            .ensure_key_unlocked(
                machine_id,
                HopKind::Target,
                &profile.host,
                &profile.username,
                raw_target_cred,
            )
            .await
            .map_err(|err| {
                self.record_error_and_prune_creds(core, machine_id, &err);
                FfiError::from(err)
            })?;

        // Retain unlocked credentials in memory for seamless transient reconnects.
        if !matches!(target_cred, SshCredential::Interactive)
            || jump_spec
                .as_ref()
                .is_some_and(|j| !matches!(j.credential, SshCredential::Interactive))
        {
            self.session_creds.lock().unwrap().insert(
                machine_id.to_owned(),
                SessionCredentials {
                    target: target_cred.clone(),
                    jump_host: jump_spec.as_ref().map(|j| j.credential.clone()),
                },
            );
        }

        if jump_spec.is_some() {
            core.transition_machine(machine_id, MachineConnectionState::ConnectingJump);
        } else {
            core.transition_machine(machine_id, MachineConnectionState::ConnectingTarget);
        }

        // Register dial context so HostKeyVerifier and AuthCallbacks tag prompts with machine_id & hop.
        {
            let mut dials = self.active_dials.lock().unwrap();
            let mut hosts = self.active_hosts.lock().unwrap();
            dials.insert(
                (profile.host.to_ascii_lowercase(), profile.port),
                ActiveDialContext {
                    machine_id: machine_id.to_owned(),
                    hop: HopKind::Target,
                },
            );
            hosts.insert(profile.host.to_ascii_lowercase(), machine_id.to_owned());
            if let Some(ref jump) = jump_spec {
                dials.insert(
                    (jump.host.to_ascii_lowercase(), jump.port),
                    ActiveDialContext {
                        machine_id: machine_id.to_owned(),
                        hop: HopKind::JumpHost,
                    },
                );
                hosts.insert(jump.host.to_ascii_lowercase(), machine_id.to_owned());
            }
        }

        let mut bootstrap = BootstrapOptions {
            os: profile.remote_os,
            session: profile.hc_session.clone(),
            binary_path: profile.herdr_core_bin.clone(),
            extra_env: Vec::new(),
        };
        if bootstrap.session.as_deref().is_some_and(str::is_empty) {
            bootstrap.session = None;
        }
        if bootstrap.binary_path.as_deref().is_some_and(str::is_empty) {
            bootstrap.binary_path = None;
        }

        let ssh_profile = SshProfile {
            id: profile.id.clone(),
            host: profile.host.clone(),
            port: profile.port,
            username: profile.username.clone(),
            credential: target_cred,
            jump_host: jump_spec.clone(),
            bootstrap: bootstrap.clone(),
        };

        let dial_result = self.pool.connect(&ssh_profile).await;

        // Clean up active dial context regardless of outcome.
        {
            let mut dials = self.active_dials.lock().unwrap();
            dials.remove(&(profile.host.to_ascii_lowercase(), profile.port));
            if let Some(ref jump) = jump_spec {
                dials.remove(&(jump.host.to_ascii_lowercase(), jump.port));
            }
        }

        let conn = match dial_result {
            Ok(c) => Arc::new(c),
            Err(err) => {
                self.record_error_and_prune_creds(core, machine_id, &err);
                return Err(err.into());
            }
        };

        core.transition_machine(machine_id, MachineConnectionState::Handshaking);
        let transport = match ProtocolCoreTransport::connect_ssh(
            &conn,
            &bootstrap,
            HandshakeConfig::default(),
        )
        .await
        {
            Ok(t) => Arc::new(t),
            Err(err) => {
                conn.disconnect().await;
                if let anywhere_core::CoreError::Ssh(ref ssh_err) = err {
                    self.record_error_and_prune_creds(core, machine_id, ssh_err);
                } else {
                    self.record_error_and_prune_creds(
                        core,
                        machine_id,
                        &SshError::Channel {
                            message: err.to_string(),
                        },
                    );
                }
                return Err(err.into());
            }
        };

        core.attach_transport(machine_id, transport, true).await?;

        // Watch for unexpected SSH or Jump Host disconnects.
        let mut disc_rx = conn.subscribe_disconnect();
        let core_weak = Arc::downgrade(core);
        let mid = machine_id.to_owned();
        let disconnect_watch = tokio::spawn(async move {
            while disc_rx.changed().await.is_ok() {
                if disc_rx.borrow().is_some() {
                    if let Some(core_strong) = core_weak.upgrade() {
                        core_strong.disconnect_machine(&mid, false);
                    }
                    break;
                }
            }
        });

        let old = self.connections.lock().unwrap().insert(
            machine_id.to_owned(),
            LiveConnectionEntry {
                conn,
                disconnect_watch,
            },
        );
        if let Some(prev) = old {
            prev.disconnect_watch.abort();
            prev.conn.disconnect().await;
        }
        Ok(())
    }

    async fn resolve_jump_host(
        &self,
        profile: &SshProfileRecord,
        machine_id: &str,
        raw_jump_cred: Option<SshCredential>,
    ) -> Result<Option<JumpHostSpec>, SshError> {
        let Some(ref jump_id) = profile.jump_host_id else {
            return Ok(None);
        };
        let jump_rec = self
            .store
            .list_jump_hosts()
            .map_err(|e| SshError::Config(e.to_string()))?
            .into_iter()
            .find(|j| &j.id == jump_id)
            .ok_or_else(|| SshError::Config(format!("missing jump host '{jump_id}'")))?;
        let cred = self
            .ensure_key_unlocked(
                machine_id,
                HopKind::JumpHost,
                &jump_rec.host,
                &jump_rec.username,
                raw_jump_cred.unwrap_or(SshCredential::Interactive),
            )
            .await?;
        Ok(Some(JumpHostSpec {
            id: jump_rec.id,
            host: jump_rec.host,
            port: jump_rec.port,
            username: jump_rec.username,
            credential: cred,
        }))
    }

    fn record_error_and_prune_creds(
        &self,
        core: &AnywhereCore,
        machine_id: &str,
        err: &SshError,
    ) {
        if err.should_pause_retry() {
            self.clear_session_credentials(machine_id);
        }
        core.record_connect_error(machine_id, err);
    }

    /// Zeroizes and removes cached in-memory credentials for one Machine.
    pub fn clear_session_credentials(&self, machine_id: &str) {
        self.session_creds.lock().unwrap().remove(machine_id);
    }

    /// Zeroizes and removes all cached in-memory credentials across all Machines.
    pub fn clear_all_session_credentials(&self) {
        self.session_creds.lock().unwrap().clear();
    }

    pub async fn disconnect_machine(&self, machine_id: &str) {
        let entry = self.connections.lock().unwrap().remove(machine_id);
        if let Some(entry) = entry {
            entry.disconnect_watch.abort();
            entry.conn.disconnect().await;
        }
    }

    pub async fn disconnect_all(&self) {
        self.broker.cancel_all_pending();
        let entries: Vec<LiveConnectionEntry> = self
            .connections
            .lock()
            .unwrap()
            .drain()
            .map(|(_, v)| v)
            .collect();
        for entry in entries {
            entry.disconnect_watch.abort();
            entry.conn.disconnect().await;
        }
        self.pool.disconnect_all().await;
    }
}

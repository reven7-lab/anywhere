//! Machine SSH dialing abstraction (`MachineDialer`), live `russh` adapter, in-memory fake
//! adapter, per-dial host-key/auth callbacks, and session-only credential & abort management.

use crate::clock::Clock;
use crate::easytier::{EasyTierPool, EasyTierStreamDialer};
use crate::error::CoreError;
use crate::prompts::{
    AuthPrompt, AuthPromptField, AuthPromptKind, HostKeyCertDetails, HostKeyDecision,
    HostKeyFailureReason, HostKeyPrompt, PromptBroker,
};
use crate::store::{EasyTierNetworkRecord, LocalStore};
use crate::transport::{BoxFuture, CoreTransport, ProtocolCoreTransport};
use anywhere_protocol::HandshakeConfig;
use anywhere_ssh::{
    AuthCallbacks, AuthFuture, ConnectPolicy, DisconnectEvent, HopKind, HostKeyFailure,
    HostKeyVerifier, HostVerificationResult, JumpHostPool, KeyboardInteractiveRequest,
    KnownHostsStore, PasswordPrompt, SecretText, SshConnection, SshCredential, SshError,
    SshProfile, decode_private_key,
};
use russh::keys::PublicKeyOrCertificate;
use russh::keys::ssh_key::HashAlg;
use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use tokio::sync::{oneshot, watch};
use tokio::task::JoinHandle;

/// Transient in-memory credential bundle passed when dialing a Machine
/// (target + optional Jump Host + optional EasyTier network secret).
#[derive(Debug, Clone)]
pub struct ConnectCredentials {
    pub target: SshCredential,
    pub jump_host: Option<SshCredential>,
    pub easytier_network_secret: Option<SecretText>,
}

/// Per-dial request carrying profile details and isolated host-key/auth callback instances.
pub struct DialRequest {
    pub machine_id: String,
    pub profile: SshProfile,
    pub easytier_network: Option<(EasyTierNetworkRecord, Option<SecretText>)>,
    pub verifier: Arc<dyn HostKeyVerifier>,
    pub auth_callbacks: Arc<dyn AuthCallbacks>,
}

/// Result returned by a `MachineDialer` once transport bootstrap succeeds.
pub struct DialedMachine {
    pub transport: Arc<dyn CoreTransport>,
    pub disconnect_rx: watch::Receiver<Option<DisconnectEvent>>,
}

/// Seam abstracting SSH + `herdr-core` transport dialing behind live and fake adapters.
pub trait MachineDialer: Send + Sync {
    /// Dials the target Machine (direct or via Jump Host), bootstraps `herdr-core`,
    /// invokes `on_handshaking` before protocol handshake, and returns a live transport.
    fn dial<'a>(
        &'a self,
        req: DialRequest,
        on_handshaking: Box<dyn FnOnce() + Send + 'a>,
    ) -> BoxFuture<'a, Result<DialedMachine, CoreError>>;

    /// Gracefully disconnects an established transport for `machine_id`, if any.
    fn disconnect_machine<'a>(&'a self, machine_id: &'a str) -> BoxFuture<'a, ()>;

    /// Gracefully disconnects all established transports and pooled Jump Hosts.
    fn disconnect_all<'a>(&'a self) -> BoxFuture<'a, ()>;

    /// Gracefully disconnects a pooled Jump Host session, if active.
    fn disconnect_jump_host<'a>(&'a self, _jump_host_id: &'a str) -> BoxFuture<'a, ()> {
        Box::pin(async {})
    }

    /// Stops a pooled EasyTier network instance, if active.
    fn stop_easytier_network<'a>(&'a self, _network_id: &'a str) -> BoxFuture<'a, ()> {
        Box::pin(async {})
    }
}

/// Per-dial host key verifier bound directly to one `machine_id` (no global host lookup maps).
pub struct DialHostKeyVerifier {
    machine_id: String,
    default_hop: HopKind,
    known_hosts: Arc<RwLock<KnownHostsStore>>,
    store: Arc<LocalStore>,
    broker: Arc<PromptBroker>,
    clock: Arc<dyn Clock>,
}

impl DialHostKeyVerifier {
    pub fn new(
        machine_id: impl Into<String>,
        default_hop: HopKind,
        known_hosts: Arc<RwLock<KnownHostsStore>>,
        store: Arc<LocalStore>,
        broker: Arc<PromptBroker>,
        clock: Arc<dyn Clock>,
    ) -> Self {
        Self {
            machine_id: machine_id.into(),
            default_hop,
            known_hosts,
            store,
            broker,
            clock,
        }
    }
}

fn extract_cert_details(presented: &PublicKeyOrCertificate) -> Option<HostKeyCertDetails> {
    let PublicKeyOrCertificate::Certificate(cert) = presented else {
        return None;
    };
    Some(HostKeyCertDetails {
        key_id: cert.key_id().to_owned(),
        serial: cert.serial(),
        valid_principals: cert.valid_principals().to_vec(),
        valid_after: cert.valid_after(),
        valid_before: cert.valid_before(),
        ca_fingerprint_sha256: cert.signature_key().fingerprint(HashAlg::Sha256).to_string(),
    })
}

impl HostKeyVerifier for DialHostKeyVerifier {
    fn verify_server_key<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
        self.verify_hop_server_key(self.default_hop, host, port, presented)
    }

    fn verify_hop_server_key<'a>(
        &'a self,
        hop: HopKind,
        host: &'a str,
        port: u16,
        presented: &'a PublicKeyOrCertificate,
    ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
        Box::pin(async move {
            let now = self.clock.now_unix_secs();
            let outcome = {
                let guard = self.known_hosts.read().unwrap();
                guard.verify(host, port, presented, now)
            };
            let cert_details = extract_cert_details(presented);
            let machine_id = self.machine_id.clone();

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
                    let prompt = HostKeyPrompt {
                        request_id: self.broker.next_request_id("hk"),
                        machine_id,
                        hop,
                        host: host.clone(),
                        port,
                        key_type: algorithm,
                        fingerprint_sha256: fingerprint_sha256.clone(),
                        public_key_openssh,
                        failure_reason: HostKeyFailureReason::Unknown,
                        expected_fingerprints: Vec::new(),
                        cert_details,
                    };
                    match self.broker.request_host_key(prompt).await {
                        HostKeyDecision::AcceptAndTrust => {
                            let snapshot = {
                                let mut guard = self.known_hosts.write().unwrap();
                                guard.add_host_key(&host, port, &presented.public_key())?;
                                guard.clone()
                            };
                            let _ = self
                                .store
                                .save_known_hosts_store(&snapshot, self.clock.now_ms());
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
                HostVerificationResult::KeyChanged {
                    host,
                    port,
                    expected_fingerprints,
                    actual_fingerprint,
                    actual_public_key_openssh,
                } => {
                    let prompt = HostKeyPrompt {
                        request_id: self.broker.next_request_id("hk"),
                        machine_id,
                        hop,
                        host: host.clone(),
                        port,
                        key_type: presented.public_key().algorithm().as_str().to_owned(),
                        fingerprint_sha256: actual_fingerprint.clone(),
                        public_key_openssh: actual_public_key_openssh,
                        failure_reason: HostKeyFailureReason::KeyChanged,
                        expected_fingerprints: expected_fingerprints.clone(),
                        cert_details,
                    };
                    match self.broker.request_host_key(prompt).await {
                        HostKeyDecision::AcceptAndTrust => {
                            let snapshot = {
                                let mut guard = self.known_hosts.write().unwrap();
                                guard.replace_host_key(&host, port, &presented.public_key())?;
                                guard.clone()
                            };
                            let _ = self
                                .store
                                .save_known_hosts_store(&snapshot, self.clock.now_ms());
                            Ok(())
                        }
                        HostKeyDecision::AcceptOnce | HostKeyDecision::Reject => {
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

/// Per-dial interactive auth callbacks bound directly to one `machine_id`.
pub struct DialAuthCallbacks {
    machine_id: String,
    broker: Arc<PromptBroker>,
}

impl DialAuthCallbacks {
    pub fn new(machine_id: impl Into<String>, broker: Arc<PromptBroker>) -> Self {
        Self {
            machine_id: machine_id.into(),
            broker,
        }
    }
}

impl AuthCallbacks for DialAuthCallbacks {
    fn keyboard_interactive<'a>(
        &'a self,
        request: KeyboardInteractiveRequest,
    ) -> AuthFuture<'a, Option<Vec<SecretText>>> {
        Box::pin(async move {
            let prompt = AuthPrompt {
                request_id: self.broker.next_request_id("auth"),
                machine_id: self.machine_id.clone(),
                hop: request.hop,
                host: request.host,
                username: request.username,
                kind: AuthPromptKind::KeyboardInteractive,
                title: request.name,
                instructions: request.instructions,
                fields: request
                    .prompts
                    .into_iter()
                    .map(|p| AuthPromptField {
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
            let auth_prompt = AuthPrompt {
                request_id: self.broker.next_request_id("auth"),
                machine_id: self.machine_id.clone(),
                hop: prompt.hop,
                host: prompt.host,
                username: prompt.username.clone(),
                kind: AuthPromptKind::Password,
                title: format!("Password for {}", prompt.username),
                instructions: String::new(),
                fields: vec![AuthPromptField {
                    prompt: "Password".into(),
                    echo: false,
                }],
            };
            let resp = self.broker.request_auth(auth_prompt).await;
            if resp.cancelled {
                return Ok(None);
            }
            Ok(resp.answers.into_iter().next().map(SecretText::new))
        })
    }
}

/// Prompts for a transient passphrase when an encrypted private key has no passphrase supplied.
pub async fn ensure_key_unlocked(
    broker: &PromptBroker,
    machine_id: &str,
    hop: HopKind,
    host: &str,
    username: &str,
    cred: SshCredential,
) -> Result<SshCredential, SshError> {
    match cred {
        cred @ (SshCredential::Interactive | SshCredential::Password { .. }) => Ok(cred),
        SshCredential::PrivateKey {
            private_key_pem,
            passphrase,
        } => {
            let passphrase = unlock_private_key(
                broker,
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
            let passphrase = unlock_private_key(
                broker,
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

async fn unlock_private_key(
    broker: &PromptBroker,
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

    let prompt = AuthPrompt {
        request_id: broker.next_request_id("auth"),
        machine_id: machine_id.to_owned(),
        hop,
        host: host.to_owned(),
        username: username.to_owned(),
        kind: AuthPromptKind::Passphrase,
        title: format!("Unlock SSH key for {host}"),
        instructions: "Enter the passphrase for your encrypted SSH private key.".into(),
        fields: vec![AuthPromptField {
            prompt: "Passphrase".into(),
            echo: false,
        }],
    };
    let resp = broker.request_auth(prompt).await;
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
    let supplied = SecretText::new(pass);
    decode_private_key(private_key_pem.expose(), Some(supplied.expose()))?;
    Ok(Some(supplied))
}

/// Live `MachineDialer` backed by `anywhere_ssh::JumpHostPool`, `EasyTierPool`, and `ProtocolCoreTransport`.
pub struct RusshDialer {
    pool: JumpHostPool,
    easytier_pool: Arc<EasyTierPool>,
    connections: Mutex<HashMap<String, Arc<SshConnection>>>,
}

impl Default for RusshDialer {
    fn default() -> Self {
        Self::new(ConnectPolicy::default())
    }
}

impl RusshDialer {
    pub fn new(policy: ConnectPolicy) -> Self {
        Self {
            pool: JumpHostPool::new(policy),
            easytier_pool: Arc::new(EasyTierPool::new()),
            connections: Mutex::new(HashMap::new()),
        }
    }
}

impl MachineDialer for RusshDialer {
    fn dial<'a>(
        &'a self,
        req: DialRequest,
        on_handshaking: Box<dyn FnOnce() + Send + 'a>,
    ) -> BoxFuture<'a, Result<DialedMachine, CoreError>> {
        Box::pin(async move {
            let stream_dialer = req.easytier_network.map(|(record, secret)| {
                Arc::new(EasyTierStreamDialer::new(
                    Arc::clone(&self.easytier_pool),
                    record,
                    secret,
                )) as Arc<dyn anywhere_ssh::StreamDialer>
            });
            let conn = Arc::new(
                self.pool
                    .connect(
                        &req.profile,
                        req.verifier,
                        req.auth_callbacks,
                        stream_dialer,
                    )
                    .await?,
            );
            on_handshaking();
            let transport = match ProtocolCoreTransport::connect_ssh(
                &conn,
                &req.profile.bootstrap,
                HandshakeConfig::default(),
            )
            .await
            {
                Ok(t) => Arc::new(t),
                Err(err) => {
                    conn.disconnect().await;
                    return Err(err);
                }
            };
            let disconnect_rx = conn.subscribe_disconnect();
            let prev = self
                .connections
                .lock()
                .unwrap()
                .insert(req.machine_id, conn);
            if let Some(old) = prev {
                old.disconnect().await;
            }
            Ok(DialedMachine {
                transport,
                disconnect_rx,
            })
        })
    }

    fn disconnect_machine<'a>(&'a self, machine_id: &'a str) -> BoxFuture<'a, ()> {
        let machine_id = machine_id.to_owned();
        Box::pin(async move {
            let conn = self.connections.lock().unwrap().remove(&machine_id);
            if let Some(conn) = conn {
                conn.disconnect().await;
            }
        })
    }

    fn disconnect_all<'a>(&'a self) -> BoxFuture<'a, ()> {
        Box::pin(async move {
            let conns: Vec<Arc<SshConnection>> = self
                .connections
                .lock()
                .unwrap()
                .drain()
                .map(|(_, c)| c)
                .collect();
            for conn in conns {
                conn.disconnect().await;
            }
            self.pool.disconnect_all().await;
            self.easytier_pool.stop_all().await;
        })
    }

    fn disconnect_jump_host<'a>(&'a self, jump_host_id: &'a str) -> BoxFuture<'a, ()> {
        let jump_host_id = jump_host_id.to_owned();
        Box::pin(async move {
            self.pool.disconnect_jump_host(&jump_host_id).await;
        })
    }

    fn stop_easytier_network<'a>(&'a self, network_id: &'a str) -> BoxFuture<'a, ()> {
        let network_id = network_id.to_owned();
        Box::pin(async move {
            self.easytier_pool.stop_network(&network_id).await;
        })
    }
}

/// Async handler plugged into `FakeMachineDialer` to simulate host-key/auth/network behavior offline.
pub type FakeDialHandler =
    Arc<dyn Fn(DialRequest) -> BoxFuture<'static, Result<DialedMachine, CoreError>> + Send + Sync>;

/// In-memory `MachineDialer` adapter for deterministic offline tests in `anywhere-core`.
pub struct FakeMachineDialer {
    handler: FakeDialHandler,
    dialed_profiles: Mutex<Vec<SshProfile>>,
    disconnected_machines: Mutex<Vec<String>>,
    disconnected_jump_hosts: Mutex<Vec<String>>,
    stopped_easytier_networks: Mutex<Vec<String>>,
    disconnect_all_count: AtomicUsize,
}

impl FakeMachineDialer {
    pub fn new<F, Fut>(handler: F) -> Self
    where
        F: Fn(DialRequest) -> Fut + Send + Sync + 'static,
        Fut: Future<Output = Result<DialedMachine, CoreError>> + Send + 'static,
    {
        Self {
            handler: Arc::new(move |req| Box::pin(handler(req))),
            dialed_profiles: Mutex::new(Vec::new()),
            disconnected_machines: Mutex::new(Vec::new()),
            disconnected_jump_hosts: Mutex::new(Vec::new()),
            stopped_easytier_networks: Mutex::new(Vec::new()),
            disconnect_all_count: AtomicUsize::new(0),
        }
    }

    pub fn dialed_profiles(&self) -> Vec<SshProfile> {
        self.dialed_profiles.lock().unwrap().clone()
    }

    pub fn disconnected_machines(&self) -> Vec<String> {
        self.disconnected_machines.lock().unwrap().clone()
    }

    pub fn disconnected_jump_hosts(&self) -> Vec<String> {
        self.disconnected_jump_hosts.lock().unwrap().clone()
    }

    pub fn stopped_easytier_networks(&self) -> Vec<String> {
        self.stopped_easytier_networks.lock().unwrap().clone()
    }

    pub fn disconnect_all_count(&self) -> usize {
        self.disconnect_all_count.load(Ordering::SeqCst)
    }
}

impl MachineDialer for FakeMachineDialer {
    fn dial<'a>(
        &'a self,
        req: DialRequest,
        on_handshaking: Box<dyn FnOnce() + Send + 'a>,
    ) -> BoxFuture<'a, Result<DialedMachine, CoreError>> {
        self.dialed_profiles
            .lock()
            .unwrap()
            .push(req.profile.clone());
        let handler = Arc::clone(&self.handler);
        Box::pin(async move {
            on_handshaking();
            handler(req).await
        })
    }

    fn disconnect_machine<'a>(&'a self, machine_id: &'a str) -> BoxFuture<'a, ()> {
        self.disconnected_machines
            .lock()
            .unwrap()
            .push(machine_id.to_owned());
        Box::pin(async {})
    }

    fn disconnect_all<'a>(&'a self) -> BoxFuture<'a, ()> {
        self.disconnect_all_count.fetch_add(1, Ordering::SeqCst);
        Box::pin(async {})
    }

    fn disconnect_jump_host<'a>(&'a self, jump_host_id: &'a str) -> BoxFuture<'a, ()> {
        self.disconnected_jump_hosts
            .lock()
            .unwrap()
            .push(jump_host_id.to_owned());
        Box::pin(async {})
    }

    fn stop_easytier_network<'a>(&'a self, network_id: &'a str) -> BoxFuture<'a, ()> {
        self.stopped_easytier_networks
            .lock()
            .unwrap()
            .push(network_id.to_owned());
        Box::pin(async {})
    }
}

/// RAII guard removing an active dial entry only if it still owns the slot's `dial_id`.
pub(crate) struct ActiveDialGuard<'a> {
    active_dials: &'a Mutex<HashMap<String, (u64, oneshot::Sender<()>)>>,
    machine_id: String,
    dial_id: u64,
}

impl Drop for ActiveDialGuard<'_> {
    fn drop(&mut self) {
        if let Ok(mut guard) = self.active_dials.lock()
            && guard
                .get(&self.machine_id)
                .is_some_and(|(id, _)| *id == self.dial_id)
        {
            guard.remove(&self.machine_id);
        }
    }
}

/// Internal dial session manager owned by `AnywhereCore`.
pub(crate) struct DialManager {
    dialer: Arc<dyn MachineDialer>,
    known_hosts: Arc<RwLock<KnownHostsStore>>,
    broker: Arc<PromptBroker>,
    clock: Arc<dyn Clock>,
    session_creds: Mutex<HashMap<String, ConnectCredentials>>,
    next_dial_id: AtomicU64,
    active_dials: Mutex<HashMap<String, (u64, oneshot::Sender<()>)>>,
    disconnect_watchers: Mutex<HashMap<String, JoinHandle<()>>>,
}

impl DialManager {
    pub(crate) fn new(
        store: &LocalStore,
        dialer: Arc<dyn MachineDialer>,
        broker: Arc<PromptBroker>,
        clock: Arc<dyn Clock>,
    ) -> Result<Self, CoreError> {
        let initial_kh = store.load_known_hosts_store()?;
        Ok(Self {
            dialer,
            known_hosts: Arc::new(RwLock::new(initial_kh)),
            broker,
            clock,
            session_creds: Mutex::new(HashMap::new()),
            next_dial_id: AtomicU64::new(1),
            active_dials: Mutex::new(HashMap::new()),
            disconnect_watchers: Mutex::new(HashMap::new()),
        })
    }

    pub(crate) fn dialer(&self) -> &Arc<dyn MachineDialer> {
        &self.dialer
    }

    pub(crate) fn broker(&self) -> &Arc<PromptBroker> {
        &self.broker
    }

    pub(crate) fn sync_known_hosts(&self, store: &LocalStore) -> Result<(), CoreError> {
        let reloaded = store.load_known_hosts_store()?;
        *self.known_hosts.write().unwrap() = reloaded;
        Ok(())
    }

    pub(crate) fn verifier_for(
        &self,
        store: Arc<LocalStore>,
        machine_id: &str,
        default_hop: HopKind,
    ) -> Arc<DialHostKeyVerifier> {
        Arc::new(DialHostKeyVerifier::new(
            machine_id,
            default_hop,
            Arc::clone(&self.known_hosts),
            store,
            Arc::clone(&self.broker),
            Arc::clone(&self.clock),
        ))
    }

    pub(crate) fn auth_callbacks_for(&self, machine_id: &str) -> Arc<DialAuthCallbacks> {
        Arc::new(DialAuthCallbacks::new(machine_id, Arc::clone(&self.broker)))
    }

    pub(crate) fn begin_dial(&self, machine_id: &str) -> (ActiveDialGuard<'_>, oneshot::Receiver<()>) {
        let dial_id = self.next_dial_id.fetch_add(1, Ordering::Relaxed);
        let (tx, rx) = oneshot::channel();
        if let Some((_, prev_tx)) = self
            .active_dials
            .lock()
            .unwrap()
            .insert(machine_id.to_owned(), (dial_id, tx))
        {
            let _ = prev_tx.send(());
        }
        (
            ActiveDialGuard {
                active_dials: &self.active_dials,
                machine_id: machine_id.to_owned(),
                dial_id,
            },
            rx,
        )
    }

    pub(crate) fn abort_dial(&self, machine_id: &str) {
        if let Some((_, tx)) = self.active_dials.lock().unwrap().remove(machine_id) {
            let _ = tx.send(());
        }
        self.broker.cancel_pending_for_machine(machine_id);
    }

    pub(crate) fn abort_all_dials(&self) {
        let txs: Vec<oneshot::Sender<()>> = self
            .active_dials
            .lock()
            .unwrap()
            .drain()
            .map(|(_, (_, tx))| tx)
            .collect();
        for tx in txs {
            let _ = tx.send(());
        }
        self.broker.cancel_all_pending();
    }

    pub(crate) fn resolve_or_store_credentials(
        &self,
        machine_id: &str,
        supplied: Option<ConnectCredentials>,
    ) -> (SshCredential, Option<SshCredential>, Option<SecretText>) {
        match supplied {
            Some(creds) => {
                let triple = (
                    creds.target.clone(),
                    creds.jump_host.clone(),
                    creds.easytier_network_secret.clone(),
                );
                self.session_creds
                    .lock()
                    .unwrap()
                    .insert(machine_id.to_owned(), creds);
                triple
            }
            None => {
                let guard = self.session_creds.lock().unwrap();
                match guard.get(machine_id) {
                    Some(existing) => (
                        existing.target.clone(),
                        existing.jump_host.clone(),
                        existing.easytier_network_secret.clone(),
                    ),
                    None => (SshCredential::Interactive, None, None),
                }
            }
        }
    }

    pub(crate) fn save_session_credentials(&self, machine_id: &str, creds: ConnectCredentials) {
        self.session_creds
            .lock()
            .unwrap()
            .insert(machine_id.to_owned(), creds);
    }

    pub(crate) fn clear_session_credentials(&self, machine_id: &str) {
        self.session_creds.lock().unwrap().remove(machine_id);
    }

    pub(crate) fn clear_all_session_credentials(&self) {
        self.session_creds.lock().unwrap().clear();
    }

    pub(crate) fn has_session_credentials(&self, machine_id: &str) -> bool {
        self.session_creds.lock().unwrap().contains_key(machine_id)
    }

    pub(crate) fn set_disconnect_watcher(&self, machine_id: &str, handle: JoinHandle<()>) {
        if let Some(prev) = self
            .disconnect_watchers
            .lock()
            .unwrap()
            .insert(machine_id.to_owned(), handle)
        {
            prev.abort();
        }
    }

    pub(crate) fn abort_disconnect_watcher(&self, machine_id: &str) {
        if let Some(handle) = self.disconnect_watchers.lock().unwrap().remove(machine_id) {
            handle.abort();
        }
    }

    pub(crate) fn abort_all_disconnect_watchers(&self) {
        let handles: Vec<JoinHandle<()>> = self
            .disconnect_watchers
            .lock()
            .unwrap()
            .drain()
            .map(|(_, h)| h)
            .collect();
        for handle in handles {
            handle.abort();
        }
    }
}

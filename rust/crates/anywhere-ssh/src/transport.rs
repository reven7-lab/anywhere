use std::collections::HashMap;
use std::future::Future;
use std::pin::Pin;
use std::sync::atomic::{AtomicI64, AtomicU8, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::task::{Context, Poll};
use std::time::Duration;

use russh::client::{
    self, AuthResult, Config, DisconnectReason, Handle, Handler, KeyboardInteractiveAuthResponse,
};
use russh::keys::agent::AgentIdentity;
use russh::keys::signature::Signer as KeySigner;
use russh::keys::ssh_encoding::Encode;
use russh::keys::ssh_key::{self, Certificate, HashAlg, PrivateKey};
use russh::keys::{PrivateKeyWithHashAlg, PublicKeyOrCertificate};
use russh::{ChannelMsg, Disconnect, MethodKind, MethodSet};
use tokio::io::{AsyncRead, AsyncWrite, AsyncWriteExt, DuplexStream, ReadBuf};
use tokio::net::TcpStream;
use tokio::sync::{Mutex as AsyncMutex, watch};
use tokio::task::JoinHandle;
use zeroize::Zeroizing;

use crate::bootstrap::{BootstrapOptions, build_connect_command, classify_exec_failure};
use crate::credential::{
    SshCredential, current_unix_secs, decode_private_key, parse_certificate,
};
use crate::error::{HopKind, SshError};
use crate::known_hosts::HostKeyVerifier;

/// Connection timeouts and keepalive parameters applied to every SSH hop.
#[derive(Debug, Clone)]
pub struct ConnectPolicy {
    pub connect_timeout: Duration,
    pub keepalive_interval: Option<Duration>,
    pub keepalive_max: usize,
    pub inactivity_timeout: Option<Duration>,
}

impl Default for ConnectPolicy {
    fn default() -> Self {
        Self {
            connect_timeout: Duration::from_secs(10),
            keepalive_interval: Some(Duration::from_secs(15)),
            keepalive_max: 4,
            inactivity_timeout: Some(Duration::from_secs(45)),
        }
    }
}

/// Named reusable single-hop Jump Host specification.
#[derive(Debug, Clone)]
pub struct JumpHostSpec {
    pub id: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub credential: SshCredential,
}

/// Complete SSH access profile for one target Machine (0-hop direct or 1-hop via Jump Host).
#[derive(Debug, Clone)]
pub struct SshProfile {
    pub id: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub credential: SshCredential,
    pub jump_host: Option<JumpHostSpec>,
    pub bootstrap: BootstrapOptions,
}

/// Validates that a hop chain has at most one Jump Host (0-hop direct or 1-hop Jump Host).
pub fn validate_hop_chain(jump_hosts: &[JumpHostSpec]) -> Result<(), SshError> {
    if jump_hosts.len() > 1 {
        let spec = jump_hosts
            .iter()
            .map(|j| j.id.as_str())
            .collect::<Vec<_>>()
            .join(",");
        return Err(SshError::MultiHopUnsupported { spec });
    }
    Ok(())
}

/// Single prompt item received during `keyboard-interactive` (MFA/OTP) authentication.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KeyboardInteractivePrompt {
    pub prompt: String,
    pub echo: bool,
}

/// Challenge sent by an SSH server during `keyboard-interactive` authentication.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KeyboardInteractiveRequest {
    pub hop: HopKind,
    pub host: String,
    pub username: String,
    pub name: String,
    pub instructions: String,
    pub prompts: Vec<KeyboardInteractivePrompt>,
}

/// Context passed to a transient in-memory password callback.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PasswordPrompt {
    pub hop: HopKind,
    pub host: String,
    pub username: String,
}

/// Boxed future type returned by [`AuthCallbacks`] methods.
pub type AuthFuture<'a, T> = Pin<Box<dyn Future<Output = Result<T, SshError>> + Send + 'a>>;

/// Type-erased async byte stream used as the underlying transport for an SSH session.
pub trait AsyncStream: AsyncRead + AsyncWrite + Unpin + Send + 'static {}

impl<T: AsyncRead + AsyncWrite + Unpin + Send + 'static> AsyncStream for T {}

/// Owned boxed [`AsyncStream`] returned by custom [`StreamDialer`] implementations.
pub type BoxAsyncStream = Box<dyn AsyncStream>;

/// Custom transport dialer (for example, an in-process virtual network data plane)
/// used in place of OS `TcpStream::connect`.
pub trait StreamDialer: Send + Sync {
    /// Stable cache key distinguishing this transport (used to isolate pooled Jump Hosts).
    fn cache_key(&self) -> String;

    fn dial<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        timeout: Duration,
    ) -> Pin<Box<dyn Future<Output = Result<BoxAsyncStream, SshError>> + Send + 'a>>;
}

/// Transient, in-memory interactive authentication callbacks (never persisted to disk).
pub trait AuthCallbacks: Send + Sync {
    fn keyboard_interactive<'a>(
        &'a self,
        request: KeyboardInteractiveRequest,
    ) -> AuthFuture<'a, Option<Vec<crate::SecretText>>>;

    fn password<'a>(&'a self, prompt: PasswordPrompt) -> AuthFuture<'a, Option<crate::SecretText>>;
}

/// Default interactive callback handler that declines interactive fallback challenges.
#[derive(Debug, Default, Clone, Copy)]
pub struct NoopAuthCallbacks;

impl AuthCallbacks for NoopAuthCallbacks {
    fn keyboard_interactive<'a>(
        &'a self,
        _request: KeyboardInteractiveRequest,
    ) -> AuthFuture<'a, Option<Vec<crate::SecretText>>> {
        Box::pin(async { Ok(None) })
    }

    fn password<'a>(&'a self, _prompt: PasswordPrompt) -> AuthFuture<'a, Option<crate::SecretText>> {
        Box::pin(async { Ok(None) })
    }
}

/// Disconnect notification emitted when a target connection or its outer Jump Host drops.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DisconnectEvent {
    pub hop: HopKind,
    pub reason: String,
}

/// Reusable single-hop Jump Host pool multiplexing `direct-tcpip` channels across target Machines.
pub struct JumpHostPool {
    policy: ConnectPolicy,
    slots: Arc<Mutex<HashMap<String, Arc<JumpSlot>>>>,
    jump_dial_count: Arc<AtomicUsize>,
}

struct JumpSlot {
    dial_lock: AsyncMutex<()>,
    active: Mutex<Option<Arc<JumpSession>>>,
}

struct JumpSession {
    spec_key: (String, u16, String, Option<String>),
    handle: Arc<Handle<AnywhereClientHandler>>,
    disconnect_rx: watch::Receiver<Option<DisconnectEvent>>,
}

impl JumpSession {
    fn is_alive(&self) -> bool {
        !self.handle.is_closed() && self.disconnect_rx.borrow().is_none()
    }
}

impl JumpHostPool {
    pub fn new(policy: ConnectPolicy) -> Self {
        Self {
            policy,
            slots: Arc::new(Mutex::new(HashMap::new())),
            jump_dial_count: Arc::new(AtomicUsize::new(0)),
        }
    }

    /// Number of currently live outer Jump Host sessions cached in the pool.
    pub fn active_jump_host_count(&self) -> usize {
        let slots = self.slots.lock().expect("jump pool lock poisoned");
        slots
            .values()
            .filter(|slot| {
                slot.active
                    .lock()
                    .expect("jump slot lock poisoned")
                    .as_ref()
                    .is_some_and(|s| s.is_alive())
            })
            .count()
    }

    /// Total number of outer Jump Host handshakes established by this pool.
    pub fn jump_dial_count(&self) -> usize {
        self.jump_dial_count.load(Ordering::SeqCst)
    }

    /// Connects to a target Machine directly (0-hop) or via a pooled single-hop Jump Host (1-hop)
    /// using per-dial host-key verification, interactive auth callbacks, and an optional custom [`StreamDialer`].
    pub async fn connect(
        &self,
        profile: &SshProfile,
        verifier: Arc<dyn HostKeyVerifier>,
        auth_callbacks: Arc<dyn AuthCallbacks>,
        stream_dialer: Option<Arc<dyn StreamDialer>>,
    ) -> Result<SshConnection, SshError> {
        // Validate credentials locally before touching the network so expired certs fail fast.
        let now = current_unix_secs();
        let target_cred = prepare_credential(&profile.credential, now)?;
        let jump_cred = match &profile.jump_host {
            Some(jump) => Some(prepare_credential(&jump.credential, now)?),
            None => None,
        };

        let (target_handle, target_disc_rx, jump_session) = match (&profile.jump_host, jump_cred) {
            (None, _) => {
                let stream = dial_stream(
                    stream_dialer.as_deref(),
                    &profile.host,
                    profile.port,
                    self.policy.connect_timeout,
                )
                .await?;
                let (handle, disc_rx) = self
                    .handshake_and_authenticate(
                        stream,
                        HopKind::Target,
                        &profile.host,
                        profile.port,
                        &profile.username,
                        target_cred,
                        verifier,
                        auth_callbacks,
                        None,
                    )
                    .await?;
                (Arc::new(handle), disc_rx, None)
            }
            (Some(jump_spec), Some(prepared_jump_cred)) => {
                let jump = self
                    .acquire_jump_session(
                        jump_spec,
                        prepared_jump_cred,
                        Arc::clone(&verifier),
                        Arc::clone(&auth_callbacks),
                        stream_dialer.as_deref(),
                    )
                    .await?;
                let direct_channel = tokio::time::timeout(
                    self.policy.connect_timeout,
                    jump.handle.channel_open_direct_tcpip(
                        profile.host.clone(),
                        u32::from(profile.port),
                        "127.0.0.1",
                        0,
                    ),
                )
                .await
                .map_err(|_| SshError::JumpHandshake {
                    jump_host: jump_spec.id.clone(),
                    message: "timed out opening direct-tcpip tunnel to target".to_owned(),
                })?
                .map_err(|e| SshError::JumpHandshake {
                    jump_host: jump_spec.id.clone(),
                    message: format!("failed to open direct-tcpip tunnel: {e}"),
                })?;

                let tunnel_stream = direct_channel.into_stream();
                let (handle, disc_rx) = self
                    .handshake_and_authenticate(
                        tunnel_stream,
                        HopKind::Target,
                        &profile.host,
                        profile.port,
                        &profile.username,
                        target_cred,
                        verifier,
                        auth_callbacks,
                        None,
                    )
                    .await?;
                (Arc::new(handle), disc_rx, Some(jump))
            }
            (Some(_), None) => unreachable!(),
        };

        let (merged_tx, merged_rx) = watch::channel(None);
        let target_handle_for_cascade = Arc::clone(&target_handle);
        let outer_disc_rx = jump_session.as_ref().map(|j| j.disconnect_rx.clone());
        let cascade_task = tokio::spawn(async move {
            let event = watch_merged_disconnect(target_disc_rx, outer_disc_rx).await;
            if let Some(ev) = event {
                let is_jump_loss = ev.hop == HopKind::JumpHost;
                let _ = merged_tx.send(Some(ev));
                if is_jump_loss {
                    let _ = target_handle_for_cascade
                        .disconnect(Disconnect::ConnectionLost, "Jump Host disconnected", "en")
                        .await;
                }
            }
        });

        Ok(SshConnection {
            profile_id: profile.id.clone(),
            handle: target_handle,
            disconnect_rx: merged_rx,
            _jump_session: jump_session,
            cascade_task,
        })
    }

    /// Gracefully disconnects a cached Jump Host, cascading disconnect notifications to dependents.
    pub async fn disconnect_jump_host(&self, jump_id: &str) {
        let prefix = format!("{jump_id}::");
        let sessions: Vec<Arc<JumpSession>> = {
            let slots = self.slots.lock().expect("jump pool lock poisoned");
            slots
                .iter()
                .filter(|(k, _)| k.as_str() == jump_id || k.starts_with(&prefix))
                .filter_map(|(_, slot)| {
                    slot.active
                        .lock()
                        .expect("jump slot lock poisoned")
                        .take()
                })
                .collect()
        };
        for session in sessions {
            let _ = session
                .handle
                .disconnect(Disconnect::ByApplication, "Jump Host closed by client", "en")
                .await;
        }
    }

    /// Disconnects all cached Jump Host sessions.
    pub async fn disconnect_all(&self) {
        let ids: Vec<String> = {
            let slots = self.slots.lock().expect("jump pool lock poisoned");
            slots.keys().cloned().collect()
        };
        for id in ids {
            self.disconnect_jump_host(&id).await;
        }
    }

    async fn acquire_jump_session(
        &self,
        spec: &JumpHostSpec,
        cred: PreparedCredential,
        verifier: Arc<dyn HostKeyVerifier>,
        auth_callbacks: Arc<dyn AuthCallbacks>,
        stream_dialer: Option<&dyn StreamDialer>,
    ) -> Result<Arc<JumpSession>, SshError> {
        let dialer_key = stream_dialer.map(|d| d.cache_key());
        let slot_key = match &dialer_key {
            Some(dk) => format!("{}::{}", spec.id, dk),
            None => spec.id.clone(),
        };
        let slot = {
            let mut slots = self.slots.lock().expect("jump pool lock poisoned");
            Arc::clone(slots.entry(slot_key).or_insert_with(|| {
                Arc::new(JumpSlot {
                    dial_lock: AsyncMutex::new(()),
                    active: Mutex::new(None),
                })
            }))
        };

        let spec_key = (
            spec.host.clone(),
            spec.port,
            spec.username.clone(),
            dialer_key,
        );

        // Fast path: reuse healthy existing Jump Host handle without taking dial_lock.
        if let Some(existing) = slot
            .active
            .lock()
            .expect("jump slot lock poisoned")
            .clone()
            && existing.spec_key == spec_key
            && existing.is_alive()
        {
            return Ok(existing);
        }

        // Serialize concurrent dials to the same Jump Host so parallel targets share one Handle.
        let _guard = slot.dial_lock.lock().await;
        if let Some(existing) = slot
            .active
            .lock()
            .expect("jump slot lock poisoned")
            .clone()
            && existing.spec_key == spec_key
            && existing.is_alive()
        {
            return Ok(existing);
        }

        let stream = dial_stream(
            stream_dialer,
            &spec.host,
            spec.port,
            self.policy.connect_timeout,
        )
        .await?;
        let slot_for_evict = Arc::clone(&slot);
        let session_holder: Arc<Mutex<Option<std::sync::Weak<JumpSession>>>> =
            Arc::new(Mutex::new(None));
        let holder_for_evict = Arc::clone(&session_holder);
        let on_disconnect: Arc<dyn Fn() + Send + Sync> = Arc::new(move || {
            let weak = holder_for_evict
                .lock()
                .expect("jump weak holder poisoned")
                .clone();
            if let Some(weak) = weak {
                let mut active = slot_for_evict.active.lock().expect("jump slot lock poisoned");
                if let (Some(current), Some(dead)) = (active.as_ref(), weak.upgrade())
                    && Arc::ptr_eq(current, &dead)
                {
                    *active = None;
                }
            }
        });

        let (handle, disconnect_rx) = self
            .handshake_and_authenticate(
                stream,
                HopKind::JumpHost,
                &spec.host,
                spec.port,
                &spec.username,
                cred,
                verifier,
                auth_callbacks,
                Some(on_disconnect),
            )
            .await?;

        let session = Arc::new(JumpSession {
            spec_key,
            handle: Arc::new(handle),
            disconnect_rx,
        });
        *session_holder.lock().expect("jump weak holder poisoned") = Some(Arc::downgrade(&session));
        *slot.active.lock().expect("jump slot lock poisoned") = Some(Arc::clone(&session));
        self.jump_dial_count.fetch_add(1, Ordering::SeqCst);
        Ok(session)
    }

    #[allow(clippy::too_many_arguments)]
    async fn handshake_and_authenticate<S>(
        &self,
        stream: S,
        hop: HopKind,
        host: &str,
        port: u16,
        username: &str,
        cred: PreparedCredential,
        verifier: Arc<dyn HostKeyVerifier>,
        auth_callbacks: Arc<dyn AuthCallbacks>,
        on_disconnect: Option<Arc<dyn Fn() + Send + Sync>>,
    ) -> Result<
        (
            Handle<AnywhereClientHandler>,
            watch::Receiver<Option<DisconnectEvent>>,
        ),
        SshError,
    >
    where
        S: AsyncRead + AsyncWrite + Unpin + Send + 'static,
    {
        // Advertise OpenSSH host certificate algorithms ahead of bare keys so servers
        // configured with HostCertificate present certificates for @cert-authority checks.
        let config = Config {
            keepalive_interval: self.policy.keepalive_interval,
            keepalive_max: self.policy.keepalive_max,
            inactivity_timeout: self.policy.inactivity_timeout,
            nodelay: true,
            preferred: russh::Preferred {
                host_key_certificates: std::borrow::Cow::Borrowed(&[
                    ssh_key::Algorithm::Ed25519,
                    ssh_key::Algorithm::Ecdsa {
                        curve: ssh_key::EcdsaCurve::NistP256,
                    },
                    ssh_key::Algorithm::Ecdsa {
                        curve: ssh_key::EcdsaCurve::NistP384,
                    },
                    ssh_key::Algorithm::Ecdsa {
                        curve: ssh_key::EcdsaCurve::NistP521,
                    },
                    ssh_key::Algorithm::Rsa {
                        hash: Some(HashAlg::Sha512),
                    },
                    ssh_key::Algorithm::Rsa {
                        hash: Some(HashAlg::Sha256),
                    },
                ]),
                ..russh::Preferred::default()
            },
            ..Config::default()
        };

        let (disconnect_tx, disconnect_rx) = watch::channel(None);
        let host_key_check = Arc::new(AtomicU8::new(HOST_KEY_NOT_CHECKED));
        let handler = AnywhereClientHandler {
            hop,
            host: host.to_owned(),
            port,
            verifier,
            disconnect_tx,
            notified: false,
            on_disconnect,
            host_key_check: Arc::clone(&host_key_check),
        };

        let mut handle = handshake_timeout(
            self.policy.connect_timeout,
            &host_key_check,
            client::connect_stream(Arc::new(config), stream, handler),
        )
        .await
        .map_err(|()| handshake_error(hop, host, port, "SSH handshake timed out"))?
        .map_err(|err| match err {
            HandlerError::HostKey(ssh_err) => ssh_err,
            HandlerError::Russh(russh_err) => {
                handshake_error(hop, host, port, &russh_err.to_string())
            }
        })?;

        authenticate_session(
            &mut handle,
            hop,
            host,
            username,
            cred,
            auth_callbacks.as_ref(),
        )
        .await?;

        Ok((handle, disconnect_rx))
    }
}

/// Established SSH connection to a target Machine (direct or tunneled via a Jump Host).
pub struct SshConnection {
    profile_id: String,
    handle: Arc<Handle<AnywhereClientHandler>>,
    disconnect_rx: watch::Receiver<Option<DisconnectEvent>>,
    _jump_session: Option<Arc<JumpSession>>,
    cascade_task: JoinHandle<()>,
}

impl Drop for SshConnection {
    fn drop(&mut self) {
        self.cascade_task.abort();
    }
}

impl SshConnection {
    pub fn profile_id(&self) -> &str {
        &self.profile_id
    }

    pub fn is_closed(&self) -> bool {
        self.handle.is_closed() || self.disconnect_rx.borrow().is_some()
    }

    /// Returns a watch receiver notified when either the target or its Jump Host disconnects.
    pub fn subscribe_disconnect(&self) -> watch::Receiver<Option<DisconnectEvent>> {
        self.disconnect_rx.clone()
    }

    /// Opens a no-PTY `exec` channel running `herdr-core connect` for framed protocol bridging.
    pub async fn open_herdr_core(
        &self,
        options: &BootstrapOptions,
    ) -> Result<ExecBridge, SshError> {
        let cmd = build_connect_command(options)?;
        self.open_exec(&cmd).await
    }

    /// Opens a no-PTY `exec` channel executing `command` and returning an async byte stream.
    pub async fn open_exec(&self, command: &str) -> Result<ExecBridge, SshError> {
        let channel = self
            .handle
            .channel_open_session()
            .await
            .map_err(|e| SshError::Channel {
                message: format!("failed to open session channel: {e}"),
            })?;

        // Never allocate a PTY; raw binary framing requires an unmangled exec stream.
        channel
            .exec(true, command.as_bytes())
            .await
            .map_err(|e| SshError::Channel {
                message: format!("failed to send exec request: {e}"),
            })?;

        let (mut read_half, write_half) = channel.split();
        let (mut stdout_tx, stdout_rx) = tokio::io::duplex(256 * 1024);
        let stderr_buf = Arc::new(Mutex::new(Vec::<u8>::new()));
        let exit_code = Arc::new(AtomicI64::new(-1));
        let (closed_tx, closed_rx) = watch::channel(false);

        // Wait for Exec confirmation while preserving any early stdout/stderr/exit messages.
        // Cap early stdout to avoid unbounded buffering and flush inside `pump_task` so writing
        // >256 KiB before the caller reads `stdout_rx` cannot deadlock.
        const MAX_EARLY_STDOUT_BYTES: usize = 256 * 1024;
        let mut early_stdout = Vec::new();
        let mut early_eof = false;
        let mut early_closed = false;
        loop {
            match read_half.wait().await {
                Some(ChannelMsg::Success) => break,
                Some(ChannelMsg::Failure) => {
                    return Err(SshError::Channel {
                        message: "remote server rejected exec request".to_owned(),
                    });
                }
                Some(ChannelMsg::Data { data }) => {
                    if early_stdout.len() < MAX_EARLY_STDOUT_BYTES {
                        let take = (MAX_EARLY_STDOUT_BYTES - early_stdout.len()).min(data.len());
                        early_stdout.extend_from_slice(&data[..take]);
                    }
                }
                Some(ChannelMsg::ExtendedData { data, ext: 1 }) => {
                    append_capped_stderr(&stderr_buf, &data);
                }
                Some(ChannelMsg::ExitStatus { exit_status }) => {
                    exit_code.store(i64::from(exit_status), Ordering::SeqCst);
                }
                Some(ChannelMsg::Eof) => {
                    early_eof = true;
                }
                Some(ChannelMsg::Close) | None => {
                    early_eof = true;
                    early_closed = true;
                    break;
                }
                _ => {}
            }
        }

        let stderr_for_task = Arc::clone(&stderr_buf);
        let exit_for_task = Arc::clone(&exit_code);
        let pump_task = tokio::spawn(async move {
            let mut stdout_closed = false;
            if !early_stdout.is_empty() && stdout_tx.write_all(&early_stdout).await.is_err() {
                stdout_closed = true;
            }
            if early_eof && !stdout_closed {
                let _ = stdout_tx.shutdown().await;
                stdout_closed = true;
            }
            if !early_closed {
                while let Some(msg) = read_half.wait().await {
                    match msg {
                        ChannelMsg::Data { data } => {
                            if !stdout_closed && stdout_tx.write_all(&data).await.is_err() {
                                stdout_closed = true;
                            }
                        }
                        ChannelMsg::ExtendedData { data, ext: 1 } => {
                            append_capped_stderr(&stderr_for_task, &data);
                        }
                        ChannelMsg::ExitStatus { exit_status } => {
                            exit_for_task.store(i64::from(exit_status), Ordering::SeqCst);
                        }
                        ChannelMsg::Eof => {
                            if !stdout_closed {
                                let _ = stdout_tx.shutdown().await;
                                stdout_closed = true;
                            }
                        }
                        ChannelMsg::Close => break,
                        _ => {}
                    }
                }
            }
            if !stdout_closed {
                let _ = stdout_tx.shutdown().await;
            }
            let _ = closed_tx.send(true);
        });

        let writer: Box<dyn AsyncWrite + Unpin + Send> = Box::new(write_half.make_writer());
        Ok(ExecBridge {
            reader: stdout_rx,
            writer,
            diagnostics: ExecDiagnostics {
                stderr_buf,
                exit_code,
                closed_rx,
            },
            pump_task,
        })
    }

    /// Runs a one-shot remote command without a PTY and collects stdout, stderr, and exit code.
    pub async fn exec_once(&self, command: &str) -> Result<ExecOutput, SshError> {
        let mut bridge = self.open_exec(command).await?;
        let mut stdout = Vec::new();
        tokio::io::AsyncReadExt::read_to_end(&mut bridge, &mut stdout).await?;
        bridge.wait_closed().await;
        Ok(ExecOutput {
            stdout,
            stderr: bridge.stderr_snapshot(),
            exit_status: bridge.exit_status(),
        })
    }

    /// Gracefully disconnects the target Machine SSH session.
    pub async fn disconnect(&self) {
        let _ = self
            .handle
            .disconnect(Disconnect::ByApplication, "closed by client", "en")
            .await;
    }
}

/// Output captured from `SshConnection::exec_once`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ExecOutput {
    pub stdout: Vec<u8>,
    pub stderr: String,
    pub exit_status: Option<u32>,
}

/// Cloneable diagnostic handle for inspecting stderr and exit status after splitting an [`ExecBridge`].
#[derive(Clone)]
pub struct ExecDiagnostics {
    stderr_buf: Arc<Mutex<Vec<u8>>>,
    exit_code: Arc<AtomicI64>,
    closed_rx: watch::Receiver<bool>,
}

impl ExecDiagnostics {
    /// Returns captured stderr text (capped to prevent unbounded memory growth).
    pub fn stderr_snapshot(&self) -> String {
        let guard = self.stderr_buf.lock().expect("stderr lock poisoned");
        String::from_utf8_lossy(&guard).into_owned()
    }

    /// Returns the remote process exit code once received.
    pub fn exit_status(&self) -> Option<u32> {
        let code = self.exit_code.load(Ordering::SeqCst);
        u32::try_from(code).ok()
    }

    /// Returns true once the SSH exec channel pump has observed channel close or EOF.
    pub fn is_closed(&self) -> bool {
        *self.closed_rx.borrow()
    }

    /// Waits up to `timeout` for the SSH exec channel to finish draining stderr and exit status.
    pub async fn wait_closed(&self, timeout: Duration) -> bool {
        if *self.closed_rx.borrow() {
            return true;
        }
        let mut rx = self.closed_rx.clone();
        let _ = tokio::time::timeout(timeout, async {
            while !*rx.borrow() {
                if rx.changed().await.is_err() {
                    break;
                }
            }
        })
        .await;
        *self.closed_rx.borrow()
    }

    /// Classifies an exec failure when exit status, stderr, or channel closure has been observed.
    pub fn diagnose_close(&self) -> Option<SshError> {
        let exit = self.exit_status();
        let stderr = self.stderr_snapshot();
        if exit.is_none() && stderr.trim().is_empty() && !self.is_closed() {
            return None;
        }
        Some(classify_exec_failure(exit, &stderr))
    }

    /// Waits briefly for remote exit status/stderr to settle, then classifies the close if observed.
    pub async fn wait_and_diagnose(&self, timeout: Duration) -> Option<SshError> {
        let _ = self.wait_closed(timeout).await;
        self.diagnose_close()
    }
}

/// Bidirectional no-PTY SSH `exec` byte stream with side-channel stderr and exit-status capture.
pub struct ExecBridge {
    reader: DuplexStream,
    writer: Box<dyn AsyncWrite + Unpin + Send>,
    diagnostics: ExecDiagnostics,
    pump_task: JoinHandle<()>,
}

impl Drop for ExecBridge {
    fn drop(&mut self) {
        self.pump_task.abort();
    }
}

impl ExecBridge {
    /// Returns a cloneable handle to inspect stderr and exit status after splitting the stream.
    pub fn diagnostics(&self) -> ExecDiagnostics {
        self.diagnostics.clone()
    }

    /// Returns captured stderr text (capped to prevent unbounded memory growth).
    pub fn stderr_snapshot(&self) -> String {
        self.diagnostics.stderr_snapshot()
    }

    /// Returns the remote process exit code once received.
    pub fn exit_status(&self) -> Option<u32> {
        self.diagnostics.exit_status()
    }

    /// Waits for the background channel reader task to observe channel close/EOF.
    pub async fn wait_closed(&mut self) {
        let _ = (&mut self.pump_task).await;
    }

    /// Classifies an unexpectedly closed exec bridge (e.g. `HcMissing` on exit code 127).
    pub fn diagnose_close(&self) -> SshError {
        classify_exec_failure(self.exit_status(), &self.stderr_snapshot())
    }
}

impl AsyncRead for ExecBridge {
    fn poll_read(
        mut self: Pin<&mut Self>,
        cx: &mut Context<'_>,
        buf: &mut ReadBuf<'_>,
    ) -> Poll<std::io::Result<()>> {
        Pin::new(&mut self.reader).poll_read(cx, buf)
    }
}

impl AsyncWrite for ExecBridge {
    fn poll_write(
        mut self: Pin<&mut Self>,
        cx: &mut Context<'_>,
        buf: &[u8],
    ) -> Poll<std::io::Result<usize>> {
        Pin::new(&mut *self.writer).poll_write(cx, buf)
    }

    fn poll_flush(mut self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<std::io::Result<()>> {
        Pin::new(&mut *self.writer).poll_flush(cx)
    }

    fn poll_shutdown(mut self: Pin<&mut Self>, cx: &mut Context<'_>) -> Poll<std::io::Result<()>> {
        Pin::new(&mut *self.writer).poll_shutdown(cx)
    }
}

const MAX_STDERR_BYTES: usize = 64 * 1024;

fn append_capped_stderr(buf: &Mutex<Vec<u8>>, chunk: &[u8]) {
    let mut guard = buf.lock().expect("stderr lock poisoned");
    let remaining = MAX_STDERR_BYTES.saturating_sub(guard.len());
    if remaining > 0 {
        let take = remaining.min(chunk.len());
        guard.extend_from_slice(&chunk[..take]);
    }
}

enum PreparedCredential {
    PrivateKey(Arc<PrivateKey>),
    Certificate {
        key: Arc<PrivateKey>,
        cert: Box<Certificate>,
    },
    Password(crate::SecretText),
    Interactive,
}

fn prepare_credential(
    cred: &SshCredential,
    now_unix: u64,
) -> Result<PreparedCredential, SshError> {
    match cred {
        SshCredential::Interactive => Ok(PreparedCredential::Interactive),
        SshCredential::Password { password } => Ok(PreparedCredential::Password(password.clone())),
        SshCredential::PrivateKey {
            private_key_pem,
            passphrase,
        } => {
            let key = decode_private_key(
                private_key_pem.expose(),
                passphrase.as_ref().map(|p| p.expose()),
            )?;
            Ok(PreparedCredential::PrivateKey(Arc::new(key)))
        }
        SshCredential::Certificate {
            private_key_pem,
            passphrase,
            certificate_openssh,
        } => {
            let cert = parse_certificate(certificate_openssh)?;
            if now_unix < cert.valid_after() {
                return Err(SshError::CertificateNotYetValid {
                    key_id: cert.key_id().to_owned(),
                    valid_after: cert.valid_after(),
                });
            }
            if now_unix >= cert.valid_before() {
                return Err(SshError::CertificateExpired {
                    key_id: cert.key_id().to_owned(),
                    valid_before: cert.valid_before(),
                });
            }
            let key = decode_private_key(
                private_key_pem.expose(),
                passphrase.as_ref().map(|p| p.expose()),
            )?;
            let cert_fp = cert.public_key().fingerprint(HashAlg::Sha256).to_string();
            let key_fp = key.fingerprint(HashAlg::Sha256).to_string();
            if cert_fp != key_fp {
                return Err(SshError::CertificateKeyMismatch {
                    cert_fingerprint: cert_fp,
                    key_fingerprint: key_fp,
                });
            }
            Ok(PreparedCredential::Certificate {
                key: Arc::new(key),
                cert: Box::new(cert),
            })
        }
    }
}

async fn dial_stream(
    dialer: Option<&dyn StreamDialer>,
    host: &str,
    port: u16,
    timeout: Duration,
) -> Result<BoxAsyncStream, SshError> {
    match dialer {
        Some(custom) => custom.dial(host, port, timeout).await,
        None => Ok(Box::new(dial_tcp(host, port, timeout).await?)),
    }
}

async fn dial_tcp(host: &str, port: u16, timeout: Duration) -> Result<TcpStream, SshError> {
    let addrs: Vec<std::net::SocketAddr> =
        tokio::time::timeout(timeout, tokio::net::lookup_host((host, port)))
            .await
            .map_err(|_| SshError::Dns {
                host: host.to_owned(),
                message: "DNS lookup timed out".to_owned(),
            })?
            .map_err(|e| SshError::Dns {
                host: host.to_owned(),
                message: e.to_string(),
            })?
            .collect();

    if addrs.is_empty() {
        return Err(SshError::Dns {
            host: host.to_owned(),
            message: "DNS returned no addresses".to_owned(),
        });
    }

    let mut last_err = None;
    for addr in addrs {
        match tokio::time::timeout(timeout, TcpStream::connect(addr)).await {
            Ok(Ok(stream)) => {
                let _ = stream.set_nodelay(true);
                return Ok(stream);
            }
            Ok(Err(e)) => last_err = Some(e.to_string()),
            Err(_) => last_err = Some("TCP connect timed out".to_owned()),
        }
    }

    Err(SshError::Tcp {
        host: host.to_owned(),
        port,
        message: last_err.unwrap_or_else(|| "unable to connect".to_owned()),
    })
}

fn handshake_error(hop: HopKind, host: &str, port: u16, message: &str) -> SshError {
    match hop {
        HopKind::JumpHost => SshError::JumpHandshake {
            jump_host: host.to_owned(),
            message: message.to_owned(),
        },
        HopKind::Target => SshError::TargetHandshake {
            host: host.to_owned(),
            port,
            message: message.to_owned(),
        },
    }
}

#[derive(Debug)]
enum HandlerError {
    HostKey(SshError),
    Russh(russh::Error),
}

impl From<russh::Error> for HandlerError {
    fn from(value: russh::Error) -> Self {
        Self::Russh(value)
    }
}

struct AnywhereClientHandler {
    hop: HopKind,
    host: String,
    port: u16,
    verifier: Arc<dyn HostKeyVerifier>,
    disconnect_tx: watch::Sender<Option<DisconnectEvent>>,
    notified: bool,
    on_disconnect: Option<Arc<dyn Fn() + Send + Sync>>,
    host_key_check: Arc<AtomicU8>,
}

const HOST_KEY_NOT_CHECKED: u8 = 0;
const HOST_KEY_CHECKING: u8 = 1;
const HOST_KEY_CHECKED: u8 = 2;
const HOST_KEY_CHECKED_GRACE_USED: u8 = 3;

/// `tokio::time::timeout` for the SSH handshake, except that time spent on
/// the host key check (where a person may be reading a fingerprint) does not
/// count: the clock keeps restarting while it runs, and the handshake gets
/// one fresh window once it finishes. The prompt bounds the wait itself.
async fn handshake_timeout<F: Future>(
    limit: Duration,
    host_key_check: &AtomicU8,
    fut: F,
) -> Result<F::Output, ()> {
    tokio::pin!(fut);
    let mut deadline = tokio::time::Instant::now() + limit;
    loop {
        tokio::select! {
            out = &mut fut => return Ok(out),
            () = tokio::time::sleep_until(deadline) => {
                match host_key_check.load(Ordering::SeqCst) {
                    HOST_KEY_CHECKING => {}
                    HOST_KEY_CHECKED => {
                        host_key_check.store(HOST_KEY_CHECKED_GRACE_USED, Ordering::SeqCst);
                    }
                    _ => return Err(()),
                }
                deadline = tokio::time::Instant::now() + limit;
            }
        }
    }
}

impl AnywhereClientHandler {
    fn notify_disconnect(&mut self, reason: String) {
        if !self.notified {
            self.notified = true;
            let _ = self.disconnect_tx.send(Some(DisconnectEvent {
                hop: self.hop,
                reason,
            }));
            if let Some(cb) = &self.on_disconnect {
                cb();
            }
        }
    }
}

impl Drop for AnywhereClientHandler {
    fn drop(&mut self) {
        self.notify_disconnect("SSH transport closed".to_owned());
    }
}

impl Handler for AnywhereClientHandler {
    type Error = HandlerError;

    async fn check_server_key(
        &mut self,
        server_public_key: &PublicKeyOrCertificate,
    ) -> Result<bool, Self::Error> {
        self.host_key_check.store(HOST_KEY_CHECKING, Ordering::SeqCst);
        let verdict = self
            .verifier
            .verify_hop_server_key(self.hop, &self.host, self.port, server_public_key)
            .await;
        self.host_key_check.store(HOST_KEY_CHECKED, Ordering::SeqCst);
        verdict.map(|()| true).map_err(HandlerError::HostKey)
    }

    async fn disconnected(
        &mut self,
        reason: DisconnectReason<Self::Error>,
    ) -> Result<(), Self::Error> {
        match reason {
            DisconnectReason::ReceivedDisconnect(info) => {
                self.notify_disconnect(format!("{:?}: {}", info.reason_code, info.message));
                Ok(())
            }
            DisconnectReason::Error(err) => {
                self.notify_disconnect(format!("{err:?}"));
                Err(err)
            }
        }
    }
}

async fn watch_merged_disconnect(
    mut target_rx: watch::Receiver<Option<DisconnectEvent>>,
    outer_rx: Option<watch::Receiver<Option<DisconnectEvent>>>,
) -> Option<DisconnectEvent> {
    if let Some(ev) = target_rx.borrow().clone() {
        return Some(ev);
    }
    match outer_rx {
        None => {
            while target_rx.changed().await.is_ok() {
                if let Some(ev) = target_rx.borrow().clone() {
                    return Some(ev);
                }
            }
            None
        }
        Some(mut outer_rx) => {
            if let Some(ev) = outer_rx.borrow().clone() {
                return Some(ev);
            }
            tokio::select! {
                res = wait_for_event(&mut target_rx) => res,
                res = wait_for_event(&mut outer_rx) => res,
            }
        }
    }
}

async fn wait_for_event(
    rx: &mut watch::Receiver<Option<DisconnectEvent>>,
) -> Option<DisconnectEvent> {
    while rx.changed().await.is_ok() {
        if let Some(ev) = rx.borrow().clone() {
            return Some(ev);
        }
    }
    None
}

async fn negotiate_rsa_hash(handle: &Handle<AnywhereClientHandler>) -> Option<HashAlg> {
    match handle.best_supported_rsa_hash().await {
        Ok(Some(alg)) => alg,
        // Default to SHA-256 on modern servers that omit EXT_INFO rather than legacy SHA-1.
        _ => Some(HashAlg::Sha256),
    }
}

async fn authenticate_session(
    handle: &mut Handle<AnywhereClientHandler>,
    hop: HopKind,
    host: &str,
    username: &str,
    cred: PreparedCredential,
    callbacks: &dyn AuthCallbacks,
) -> Result<(), SshError> {
    let mut remaining_methods: Option<MethodSet> = None;
    let mut saved_password: Option<crate::SecretText> = None;

    match cred {
        PreparedCredential::PrivateKey(key) => {
            let hash_alg = if key.algorithm().is_rsa() {
                negotiate_rsa_hash(handle).await
            } else {
                None
            };
            let res = handle
                .authenticate_publickey(username, PrivateKeyWithHashAlg::new(key, hash_alg))
                .await
                .map_err(|e| SshError::Auth {
                    hop,
                    message: format!("publickey authentication error: {e}"),
                })?;
            match res {
                AuthResult::Success => return Ok(()),
                AuthResult::Failure {
                    remaining_methods: rem,
                    ..
                } => {
                    remaining_methods = Some(rem);
                }
            }
        }
        PreparedCredential::Certificate { key, cert } => {
            let cert = *cert;
            let res = if key.algorithm().is_rsa() {
                let hash_alg = negotiate_rsa_hash(handle).await;
                let mut signer = LocalRsaCertSigner { key };
                handle
                    .authenticate_certificate_with(username, cert, hash_alg, &mut signer)
                    .await
                    .map_err(|e| SshError::Auth {
                        hop,
                        message: format!("RSA certificate authentication error: {e}"),
                    })?
            } else {
                handle
                    .authenticate_openssh_cert(username, key, cert)
                    .await
                    .map_err(|e| SshError::Auth {
                        hop,
                        message: format!("certificate authentication error: {e}"),
                    })?
            };
            match res {
                AuthResult::Success => return Ok(()),
                AuthResult::Failure {
                    remaining_methods: rem,
                    ..
                } => {
                    remaining_methods = Some(rem);
                }
            }
        }
        PreparedCredential::Password(secret) => {
            let res = handle
                .authenticate_password(username, secret.expose())
                .await
                .map_err(|e| SshError::Auth {
                    hop,
                    message: format!("password authentication error: {e}"),
                })?;
            match res {
                AuthResult::Success => return Ok(()),
                AuthResult::Failure {
                    remaining_methods: rem,
                    ..
                } => remaining_methods = Some(rem),
            }
            saved_password = Some(secret);
        }
        PreparedCredential::Interactive => {}
    }

    let can_kb = remaining_methods
        .as_ref()
        .is_none_or(|m| m.contains(&MethodKind::KeyboardInteractive));
    if can_kb {
        match try_keyboard_interactive(
            handle,
            hop,
            host,
            username,
            callbacks,
            saved_password.as_ref(),
        )
        .await?
        {
            None => return Ok(()),
            // A rejected saved password gets one more round where the user answers.
            Some(rem)
                if saved_password.is_some()
                    && rem.contains(&MethodKind::KeyboardInteractive) =>
            {
                match try_keyboard_interactive(handle, hop, host, username, callbacks, None)
                    .await?
                {
                    None => return Ok(()),
                    Some(rem) => remaining_methods = Some(rem),
                }
            }
            Some(rem) => remaining_methods = Some(rem),
        }
    }

    let can_pw = remaining_methods
        .as_ref()
        .is_none_or(|m| m.contains(&MethodKind::Password));
    if can_pw
        && let Some(secret) = callbacks
            .password(PasswordPrompt {
                hop,
                host: host.to_owned(),
                username: username.to_owned(),
            })
            .await?
    {
        let pw = Zeroizing::new(secret.expose().to_owned());
        let res = handle
            .authenticate_password(username, pw.as_str())
            .await
            .map_err(|e| SshError::Auth {
                hop,
                message: format!("password authentication error: {e}"),
            })?;
        drop(pw);
        drop(secret);
        if res.success() {
            return Ok(());
        }
    }

    Err(SshError::Auth {
        hop,
        message: format!("authentication rejected for '{username}' on '{host}'"),
    })
}

/// Returns `Ok(None)` when keyboard-interactive succeeded, or `Ok(Some(remaining))` on failure.
/// With [saved_password], a first round that is a single hidden prompt (the
/// usual PAM `Password:`) is answered without asking the user.
async fn try_keyboard_interactive(
    handle: &mut Handle<AnywhereClientHandler>,
    hop: HopKind,
    host: &str,
    username: &str,
    callbacks: &dyn AuthCallbacks,
    saved_password: Option<&crate::SecretText>,
) -> Result<Option<MethodSet>, SshError> {
    let mut saved_password = saved_password;
    let mut state = handle
        .authenticate_keyboard_interactive_start(username, None)
        .await
        .map_err(|e| SshError::Auth {
            hop,
            message: format!("keyboard-interactive start error: {e}"),
        })?;

    loop {
        match state {
            KeyboardInteractiveAuthResponse::Success => return Ok(None),
            KeyboardInteractiveAuthResponse::Failure {
                remaining_methods, ..
            } => return Ok(Some(remaining_methods)),
            KeyboardInteractiveAuthResponse::InfoRequest {
                name,
                instructions,
                prompts,
            } => {
                let saved = saved_password
                    .take()
                    .filter(|_| prompts.len() == 1 && !prompts[0].echo);
                let responses: Vec<Zeroizing<String>> = if prompts.is_empty() {
                    Vec::new()
                } else if let Some(secret) = saved {
                    vec![Zeroizing::new(secret.expose().to_owned())]
                } else {
                    let req = KeyboardInteractiveRequest {
                        hop,
                        host: host.to_owned(),
                        username: username.to_owned(),
                        name,
                        instructions,
                        prompts: prompts
                            .into_iter()
                            .map(|p| KeyboardInteractivePrompt {
                                prompt: p.prompt,
                                echo: p.echo,
                            })
                            .collect(),
                    };
                    match callbacks.keyboard_interactive(req).await? {
                        Some(answers) => answers
                            .into_iter()
                            .map(|s| Zeroizing::new(s.expose().to_owned()))
                            .collect(),
                        None => return Ok(Some(MethodSet::empty())),
                    }
                };

                let plain: Vec<String> = responses.iter().map(|r| r.as_str().to_owned()).collect();
                let next = handle
                    .authenticate_keyboard_interactive_respond(plain)
                    .await
                    .map_err(|e| SshError::Auth {
                        hop,
                        message: format!("keyboard-interactive response error: {e}"),
                    })?;
                drop(responses);
                state = next;
            }
        }
    }
}

struct LocalRsaCertSigner {
    key: Arc<PrivateKey>,
}

#[derive(Debug, thiserror::Error)]
enum CertSignError {
    #[error(transparent)]
    Send(#[from] russh::SendError),
    #[error("{0}")]
    Crypto(String),
}

impl russh::Signer for LocalRsaCertSigner {
    type Error = CertSignError;

    async fn auth_sign(
        &mut self,
        _key: &AgentIdentity,
        hash_alg: Option<HashAlg>,
        mut to_sign: Vec<u8>,
    ) -> Result<Vec<u8>, Self::Error> {
        let sig_bytes = match self.key.key_data() {
            ssh_key::private::KeypairData::Rsa(rsa_keypair) => {
                let sig = KeySigner::try_sign(&(rsa_keypair, hash_alg), &to_sign)
                    .map_err(|e| CertSignError::Crypto(e.to_string()))?;
                sig.encode_vec()
                    .map_err(|e| CertSignError::Crypto(e.to_string()))?
            }
            other => {
                let sig = KeySigner::try_sign(other, &to_sign)
                    .map_err(|e| CertSignError::Crypto(e.to_string()))?;
                sig.encode_vec()
                    .map_err(|e| CertSignError::Crypto(e.to_string()))?
            }
        };
        sig_bytes
            .encode(&mut to_sign)
            .map_err(|e| CertSignError::Crypto(e.to_string()))?;
        Ok(to_sign)
    }
}

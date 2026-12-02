//! Domain host-key and interactive authentication prompt brokering.

use anywhere_ssh::HopKind;
use std::collections::HashMap;
use std::fmt;
use std::sync::Mutex;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;
use tokio::sync::{broadcast, oneshot};

/// Default upper bound for waiting on an interactive host-key or authentication prompt.
pub const DEFAULT_PROMPT_TIMEOUT: Duration = Duration::from_secs(300);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HostKeyFailureReason {
    Unknown,
    KeyChanged,
    Revoked,
    CertificateInvalid,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HostKeyCertDetails {
    pub key_id: String,
    pub serial: u64,
    pub valid_principals: Vec<String>,
    pub valid_after: u64,
    pub valid_before: u64,
    pub ca_fingerprint_sha256: String,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HostKeyPrompt {
    pub request_id: String,
    pub machine_id: String,
    pub hop: HopKind,
    pub host: String,
    pub port: u16,
    pub key_type: String,
    pub fingerprint_sha256: String,
    pub public_key_openssh: String,
    pub failure_reason: HostKeyFailureReason,
    pub expected_fingerprints: Vec<String>,
    pub cert_details: Option<HostKeyCertDetails>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HostKeyDecision {
    Reject,
    AcceptOnce,
    AcceptAndTrust,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AuthPromptKind {
    Passphrase,
    Password,
    KeyboardInteractive,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthPromptField {
    pub prompt: String,
    pub echo: bool,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AuthPrompt {
    pub request_id: String,
    pub machine_id: String,
    pub hop: HopKind,
    pub host: String,
    pub username: String,
    pub kind: AuthPromptKind,
    pub title: String,
    pub instructions: String,
    pub fields: Vec<AuthPromptField>,
}

#[derive(Clone, PartialEq, Eq)]
pub struct AuthResponse {
    pub cancelled: bool,
    pub answers: Vec<String>,
}

impl AuthResponse {
    pub fn cancelled() -> Self {
        Self {
            cancelled: true,
            answers: Vec::new(),
        }
    }
}

impl fmt::Debug for AuthResponse {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("AuthResponse")
            .field("cancelled", &self.cancelled)
            .field("answers_count", &self.answers.len())
            .finish()
    }
}

struct PendingHostKey {
    prompt: HostKeyPrompt,
    tx: oneshot::Sender<HostKeyDecision>,
}

struct PendingAuth {
    prompt: AuthPrompt,
    tx: oneshot::Sender<AuthResponse>,
}

struct MapCleanupGuard<'a, V> {
    map: &'a Mutex<HashMap<String, V>>,
    key: String,
}

impl<V> Drop for MapCleanupGuard<'_, V> {
    fn drop(&mut self) {
        if let Ok(mut guard) = self.map.lock() {
            guard.remove(&self.key);
        }
    }
}

/// Coordinates asynchronous host-key and interactive authentication prompt round-trips.
pub struct PromptBroker {
    next_id: AtomicU64,
    timeout: Duration,
    host_key_tx: broadcast::Sender<HostKeyPrompt>,
    auth_tx: broadcast::Sender<AuthPrompt>,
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
        Self::with_timeout(DEFAULT_PROMPT_TIMEOUT)
    }

    pub fn with_timeout(timeout: Duration) -> Self {
        let (host_key_tx, _) = broadcast::channel(64);
        let (auth_tx, _) = broadcast::channel(64);
        Self {
            next_id: AtomicU64::new(1),
            timeout,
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
    ) -> (Vec<HostKeyPrompt>, broadcast::Receiver<HostKeyPrompt>) {
        let pending = self
            .pending_host_keys
            .lock()
            .unwrap()
            .values()
            .map(|p| p.prompt.clone())
            .collect();
        (pending, self.host_key_tx.subscribe())
    }

    pub fn subscribe_auth_prompts(&self) -> (Vec<AuthPrompt>, broadcast::Receiver<AuthPrompt>) {
        let pending = self
            .pending_auth
            .lock()
            .unwrap()
            .values()
            .map(|p| p.prompt.clone())
            .collect();
        (pending, self.auth_tx.subscribe())
    }

    pub async fn request_host_key(&self, prompt: HostKeyPrompt) -> HostKeyDecision {
        let (tx, rx) = oneshot::channel();
        let id = prompt.request_id.clone();
        self.pending_host_keys.lock().unwrap().insert(
            id.clone(),
            PendingHostKey {
                prompt: prompt.clone(),
                tx,
            },
        );
        let _guard = MapCleanupGuard {
            map: &self.pending_host_keys,
            key: id,
        };
        let _ = self.host_key_tx.send(prompt);
        match tokio::time::timeout(self.timeout, rx).await {
            Ok(Ok(decision)) => decision,
            Ok(Err(_)) | Err(_) => HostKeyDecision::Reject,
        }
    }

    pub fn resolve_host_key(&self, request_id: &str, decision: HostKeyDecision) -> bool {
        let entry = self.pending_host_keys.lock().unwrap().remove(request_id);
        match entry {
            Some(pending) => pending.tx.send(decision).is_ok(),
            None => false,
        }
    }

    pub async fn request_auth(&self, prompt: AuthPrompt) -> AuthResponse {
        let (tx, rx) = oneshot::channel();
        let id = prompt.request_id.clone();
        self.pending_auth.lock().unwrap().insert(
            id.clone(),
            PendingAuth {
                prompt: prompt.clone(),
                tx,
            },
        );
        let _guard = MapCleanupGuard {
            map: &self.pending_auth,
            key: id,
        };
        let _ = self.auth_tx.send(prompt);
        match tokio::time::timeout(self.timeout, rx).await {
            Ok(Ok(response)) => response,
            Ok(Err(_)) | Err(_) => AuthResponse::cancelled(),
        }
    }

    pub fn resolve_auth(&self, request_id: &str, response: AuthResponse) -> bool {
        let entry = self.pending_auth.lock().unwrap().remove(request_id);
        match entry {
            Some(pending) => pending.tx.send(response).is_ok(),
            None => false,
        }
    }

    /// Cancels all pending host-key and auth prompts belonging to a single Machine.
    pub fn cancel_pending_for_machine(&self, machine_id: &str) {
        let hk_entries: Vec<PendingHostKey> = {
            let mut guard = self.pending_host_keys.lock().unwrap();
            let keys: Vec<String> = guard
                .iter()
                .filter(|(_, v)| v.prompt.machine_id == machine_id)
                .map(|(k, _)| k.clone())
                .collect();
            keys.into_iter().filter_map(|k| guard.remove(&k)).collect()
        };
        for item in hk_entries {
            let _ = item.tx.send(HostKeyDecision::Reject);
        }

        let auth_entries: Vec<PendingAuth> = {
            let mut guard = self.pending_auth.lock().unwrap();
            let keys: Vec<String> = guard
                .iter()
                .filter(|(_, v)| v.prompt.machine_id == machine_id)
                .map(|(k, _)| k.clone())
                .collect();
            keys.into_iter().filter_map(|k| guard.remove(&k)).collect()
        };
        for item in auth_entries {
            let _ = item.tx.send(AuthResponse::cancelled());
        }
    }

    /// Cancels all pending prompts across all Machines.
    pub fn cancel_all_pending(&self) {
        let hk_entries: Vec<PendingHostKey> = self
            .pending_host_keys
            .lock()
            .unwrap()
            .drain()
            .map(|(_, v)| v)
            .collect();
        for item in hk_entries {
            let _ = item.tx.send(HostKeyDecision::Reject);
        }

        let auth_entries: Vec<PendingAuth> = self
            .pending_auth
            .lock()
            .unwrap()
            .drain()
            .map(|(_, v)| v)
            .collect();
        for item in auth_entries {
            let _ = item.tx.send(AuthResponse::cancelled());
        }
    }
}

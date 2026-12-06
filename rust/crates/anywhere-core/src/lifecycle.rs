//! Per-Machine connection state machine, exponential backoff with jitter, mobile background
//! grace/suspend lifecycle, dual 15s heartbeat dead-link detection, and `core.id` deduplication.

use crate::clock::Clock;
use anywhere_ssh::SshError;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashMap};
use std::sync::Arc;

/// Duration the control plane stays warm after entering background before suspending (15s).
pub const BACKGROUND_GRACE_MS: u64 = 15_000;
/// Active heartbeat probe interval (15s).
pub const HEARTBEAT_INTERVAL_MS: u64 = 15_000;
/// Silence threshold before marking a connected Machine as `Degraded` (2 missed intervals = 30s).
pub const DEGRADED_SILENCE_MS: u64 = 30_000;
/// Silence threshold before declaring a link dead and triggering reconnect (45s).
pub const DEAD_LINK_SILENCE_MS: u64 = 45_000;
/// Base backoff delay for reconnect retries (1s).
pub const BACKOFF_BASE_MS: u64 = 1_000;
/// Maximum backoff cap for reconnect retries (30s).
pub const BACKOFF_MAX_MS: u64 = 30_000;

/// Connection FSM state for one Machine.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum MachineConnectionState {
    #[default]
    Disconnected,
    ConnectingJump,
    ConnectingTarget,
    VerifyingHostKey,
    Authenticating,
    Handshaking,
    Connected,
    Degraded,
    AuthPaused,
    Suspended,
}

/// User-facing hint explaining why a Machine disconnected or paused.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum DisconnectHint {
    #[default]
    None,
    /// Server exited cleanly or restarted; show `rebuilt · Connect`.
    RebuiltConnect,
    AuthRequired {
        message: String,
    },
    HostKeyVerification {
        message: String,
    },
    HcMissing {
        message: String,
    },
    NetworkError {
        message: String,
    },
}

impl DisconnectHint {
    pub fn display_label(&self) -> Option<&str> {
        match self {
            Self::None => None,
            Self::RebuiltConnect => Some("rebuilt · Connect"),
            Self::AuthRequired { message }
            | Self::HostKeyVerification { message }
            | Self::HcMissing { message }
            | Self::NetworkError { message } => Some(message.as_str()),
        }
    }
}

/// Mobile application lifecycle state governing PTY streaming and SSH sleep.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "state", rename_all = "snake_case")]
pub enum AppLifecycleState {
    #[default]
    ForegroundActive,
    BackgroundGrace {
        started_ms: u64,
        expires_ms: u64,
    },
    Suspended,
}

/// Result of registering a connected Machine's `core.id` against active connections.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CoreRegistration {
    /// Accepted as the unique active owner of this `core.id`.
    Accepted,
    /// Another connection (typically direct SSH) already owns this `core.id`.
    DuplicateOf { primary_machine_id: String },
    /// Direct SSH replaced an earlier Hub-proxied link for the same `core.id`.
    PromotedOverHub { replaced_hub_id: String },
}

/// Imperative side-effect emitted by the pure lifecycle/FSM tick engine.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LifecycleAction {
    /// Immediately detach all active and thumbnail PTY streams (keep control plane warm).
    DetachAllPtyStreams,
    /// Gracefully close all SSH connections upon entering `Suspended`.
    CloseAllConnections,
    /// Connect or reconnect these enabled Machines in parallel.
    ConnectMachines(Vec<String>),
    /// Send a lightweight control-plane heartbeat probe (`server.status`) to this Machine.
    SendHeartbeatProbe(String),
    /// Tear down dead transport for this Machine and reconnect.
    DisconnectAndReconnect(String),
}

/// Read-only status summary of one Machine for UI / FFI snapshots.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct MachineConnectionStatus {
    pub machine_id: String,
    /// What to call the Machine: its SSH Profile name, or the id when it has none.
    pub name: String,
    pub state: MachineConnectionState,
    pub hint: DisconnectHint,
    pub core_id: Option<String>,
    pub is_direct: bool,
    pub enabled: bool,
    pub deduplicated_by: Option<String>,
    pub retry_attempt: u32,
    pub next_retry_at_ms: Option<u64>,
    pub last_inbound_ms: u64,
}

struct MachineSlot {
    machine_id: String,
    name: String,
    is_direct: bool,
    enabled: bool,
    managed: bool,
    state: MachineConnectionState,
    hint: DisconnectHint,
    core_id: Option<String>,
    deduplicated_by: Option<String>,
    retry_attempt: u32,
    next_retry_at_ms: Option<u64>,
    last_inbound_ms: u64,
    last_probe_ms: u64,
    manually_disconnected: bool,
}

/// Deterministic orchestrator for per-Machine reconnect FSM, lifecycle grace timer,
/// heartbeat dead-link checks, and `core.id` deduplication.
pub struct MachineConnectionManager {
    clock: Arc<dyn Clock>,
    lifecycle: AppLifecycleState,
    machines: BTreeMap<String, MachineSlot>,
    /// `core.id` -> primary `machine_id`.
    core_owners: HashMap<String, String>,
    /// Optional fixed jitter delta in milliseconds for deterministic tests.
    fixed_jitter_ms: Option<i64>,
}

impl MachineConnectionManager {
    pub fn new(clock: Arc<dyn Clock>) -> Self {
        Self {
            clock,
            lifecycle: AppLifecycleState::ForegroundActive,
            machines: BTreeMap::new(),
            core_owners: HashMap::new(),
            fixed_jitter_ms: None,
        }
    }

    pub fn with_deterministic_jitter(mut self, jitter_ms: i64) -> Self {
        self.fixed_jitter_ms = Some(jitter_ms);
        self
    }

    pub fn lifecycle_state(&self) -> AppLifecycleState {
        self.lifecycle
    }

    pub fn register_machine(&mut self, machine_id: &str, is_direct: bool, enabled: bool) {
        let now = self.clock.now_ms();
        self.machines
            .entry(machine_id.to_owned())
            .and_modify(|slot| {
                slot.is_direct = is_direct;
                slot.enabled = enabled;
            })
            .or_insert_with(|| MachineSlot {
                machine_id: machine_id.to_owned(),
                name: machine_id.to_owned(),
                is_direct,
                enabled,
                managed: true,
                state: MachineConnectionState::Disconnected,
                hint: DisconnectHint::None,
                core_id: None,
                deduplicated_by: None,
                retry_attempt: 0,
                next_retry_at_ms: None,
                last_inbound_ms: now,
                last_probe_ms: now,
                manually_disconnected: false,
            });
    }

    /// Registers an unmanaged in-process local Machine (e.g. Demo Mode) exempt from
    /// heartbeat probing, silence timeouts, and automatic reconnect scheduling.
    pub fn register_local_machine(&mut self, machine_id: &str) {
        self.register_machine(machine_id, true, true);
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.managed = false;
        }
    }

    /// Names a registered Machine after its SSH Profile.
    pub fn name_machine(&mut self, machine_id: &str, name: &str) {
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.name = name.to_owned();
        }
    }

    pub fn unregister_machine(&mut self, machine_id: &str) {
        self.release_core(machine_id);
        self.machines.remove(machine_id);
    }

    /// A Machine that goes offline stops owning its Core, so another profile
    /// reaching the same Core can connect, and none stays marked its duplicate.
    fn release_core(&mut self, machine_id: &str) {
        self.core_owners.retain(|_, owner| owner != machine_id);
        for slot in self.machines.values_mut() {
            if slot.deduplicated_by.as_deref() == Some(machine_id) {
                slot.deduplicated_by = None;
            }
        }
    }

    pub fn state(&self, machine_id: &str) -> Option<MachineConnectionState> {
        self.machines.get(machine_id).map(|m| m.state)
    }

    pub fn disconnect_hint(&self, machine_id: &str) -> Option<&DisconnectHint> {
        self.machines.get(machine_id).map(|m| &m.hint)
    }

    pub fn next_retry_at_ms(&self, machine_id: &str) -> Option<u64> {
        self.machines.get(machine_id).and_then(|m| m.next_retry_at_ms)
    }

    pub fn primary_machine_for_core(&self, core_id: &str) -> Option<&str> {
        self.core_owners.get(core_id).map(String::as_str)
    }

    pub fn statuses(&self) -> Vec<MachineConnectionStatus> {
        self.machines
            .values()
            .map(|s| MachineConnectionStatus {
                machine_id: s.machine_id.clone(),
                name: s.name.clone(),
                state: s.state,
                hint: s.hint.clone(),
                core_id: s.core_id.clone(),
                is_direct: s.is_direct,
                enabled: s.enabled,
                deduplicated_by: s.deduplicated_by.clone(),
                retry_attempt: s.retry_attempt,
                next_retry_at_ms: s.next_retry_at_ms,
                last_inbound_ms: s.last_inbound_ms,
            })
            .collect()
    }

    pub fn transition(&mut self, machine_id: &str, state: MachineConnectionState) {
        if state == MachineConnectionState::Disconnected {
            self.release_core(machine_id);
        }
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.state = state;
            if matches!(
                state,
                MachineConnectionState::ConnectingJump
                    | MachineConnectionState::ConnectingTarget
                    | MachineConnectionState::VerifyingHostKey
                    | MachineConnectionState::Authenticating
                    | MachineConnectionState::Handshaking
            ) {
                slot.next_retry_at_ms = None;
                slot.manually_disconnected = false;
            }
        }
    }

    /// Marks `machine_id` as `Connected` and deduplicates against any existing connection with the same `core_id`.
    pub fn mark_connected(&mut self, machine_id: &str, core_id: &str) -> CoreRegistration {
        let now = self.clock.now_ms();
        let is_direct = self
            .machines
            .get(machine_id)
            .map(|s| s.is_direct)
            .unwrap_or(true);

        if let Some(existing_owner) = self.core_owners.get(core_id).cloned()
            && existing_owner != machine_id
        {
            let owner_is_direct = self
                .machines
                .get(&existing_owner)
                .map(|s| s.is_direct)
                .unwrap_or(false);
            if owner_is_direct || !is_direct {
                if let Some(slot) = self.machines.get_mut(machine_id) {
                    slot.core_id = Some(core_id.to_owned());
                    slot.deduplicated_by = Some(existing_owner.clone());
                    slot.state = MachineConnectionState::Disconnected;
                    // It did reach the Core, so an earlier failure no longer applies.
                    slot.hint = DisconnectHint::None;
                    slot.retry_attempt = 0;
                    slot.next_retry_at_ms = None;
                }
                return CoreRegistration::DuplicateOf {
                    primary_machine_id: existing_owner,
                };
            }
            // Direct SSH overrides a previous Hub-proxied entry for the same Core.
            if let Some(old_slot) = self.machines.get_mut(&existing_owner) {
                old_slot.deduplicated_by = Some(machine_id.to_owned());
                old_slot.state = MachineConnectionState::Disconnected;
                old_slot.next_retry_at_ms = None;
            }
            self.core_owners
                .insert(core_id.to_owned(), machine_id.to_owned());
            if let Some(slot) = self.machines.get_mut(machine_id) {
                slot.state = MachineConnectionState::Connected;
                slot.hint = DisconnectHint::None;
                slot.core_id = Some(core_id.to_owned());
                slot.deduplicated_by = None;
                slot.retry_attempt = 0;
                slot.next_retry_at_ms = None;
                slot.last_inbound_ms = now;
                slot.last_probe_ms = now;
                slot.manually_disconnected = false;
            }
            return CoreRegistration::PromotedOverHub {
                replaced_hub_id: existing_owner,
            };
        }

        self.core_owners
            .insert(core_id.to_owned(), machine_id.to_owned());
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.state = MachineConnectionState::Connected;
            slot.hint = DisconnectHint::None;
            slot.core_id = Some(core_id.to_owned());
            slot.deduplicated_by = None;
            slot.retry_attempt = 0;
            slot.next_retry_at_ms = None;
            slot.last_inbound_ms = now;
            slot.last_probe_ms = now;
            slot.manually_disconnected = false;
        }
        CoreRegistration::Accepted
    }

    /// Records clean server exit / restart so UI displays the `rebuilt · Connect` hint.
    pub fn mark_rebuilt_disconnect(&mut self, machine_id: &str) {
        self.release_core(machine_id);
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.state = MachineConnectionState::Disconnected;
            slot.hint = DisconnectHint::RebuiltConnect;
            slot.next_retry_at_ms = None;
            slot.retry_attempt = 0;
        }
    }

    /// Records an explicit user-initiated disconnect, suppressing automatic
    /// foreground/network reconnect until the user initiates a new connection.
    pub fn mark_manual_disconnect(&mut self, machine_id: &str) {
        self.release_core(machine_id);
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.state = MachineConnectionState::Disconnected;
            slot.hint = DisconnectHint::None;
            slot.next_retry_at_ms = None;
            slot.retry_attempt = 0;
            slot.manually_disconnected = true;
        }
    }

    /// Records an unexpected connection drop and schedules exponential backoff while foregrounded.
    pub fn mark_unexpected_disconnect(&mut self, machine_id: &str, reason: &str) {
        let now = self.clock.now_ms();
        let delay = self
            .machines
            .get(machine_id)
            .map(|s| self.compute_backoff_ms(s.retry_attempt))
            .unwrap_or(BACKOFF_BASE_MS);
        self.release_core(machine_id);
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.state = MachineConnectionState::Disconnected;
            slot.hint = DisconnectHint::NetworkError {
                message: reason.to_owned(),
            };
            slot.retry_attempt = slot.retry_attempt.saturating_add(1);
            slot.next_retry_at_ms = if slot.managed
                && slot.enabled
                && self.lifecycle == AppLifecycleState::ForegroundActive
            {
                Some(now.saturating_add(delay))
            } else {
                None
            };
        }
    }

    /// Processes a connection failure: pauses retries on auth/host-key/config/hc-missing errors,
    /// otherwise schedules exponential backoff with jitter.
    pub fn handle_connect_error(&mut self, machine_id: &str, err: &SshError) {
        let now = self.clock.now_ms();
        let delay = self
            .machines
            .get(machine_id)
            .map(|s| self.compute_backoff_ms(s.retry_attempt))
            .unwrap_or(BACKOFF_BASE_MS);

        if let Some(slot) = self.machines.get_mut(machine_id) {
            if err.should_pause_retry() {
                slot.state = MachineConnectionState::AuthPaused;
                slot.next_retry_at_ms = None;
                slot.hint = match err {
                    SshError::HostKey { .. } => DisconnectHint::HostKeyVerification {
                        message: err.to_string(),
                    },
                    SshError::HcMissing { .. } => DisconnectHint::HcMissing {
                        message: err.to_string(),
                    },
                    _ => DisconnectHint::AuthRequired {
                        message: err.to_string(),
                    },
                };
            } else {
                slot.state = MachineConnectionState::Disconnected;
                slot.hint = DisconnectHint::NetworkError {
                    message: err.to_string(),
                };
                slot.retry_attempt = slot.retry_attempt.saturating_add(1);
                if slot.managed
                    && slot.enabled
                    && self.lifecycle == AppLifecycleState::ForegroundActive
                {
                    slot.next_retry_at_ms = Some(now.saturating_add(delay));
                }
            }
        }
    }

    /// Explicitly unpauses an `AuthPaused` Machine after the user provides updated credentials/OTP/host-key approval.
    pub fn resume_after_auth(&mut self, machine_id: &str) -> Vec<LifecycleAction> {
        let Some(slot) = self.machines.get_mut(machine_id) else {
            return Vec::new();
        };
        slot.state = MachineConnectionState::Disconnected;
        slot.hint = DisconnectHint::None;
        slot.retry_attempt = 0;
        slot.next_retry_at_ms = None;
        slot.manually_disconnected = false;
        if slot.managed && slot.enabled && slot.deduplicated_by.is_none() {
            vec![LifecycleAction::ConnectMachines(vec![machine_id.to_owned()])]
        } else {
            Vec::new()
        }
    }

    /// Records inbound control/event/heartbeat traffic, recovering `Degraded` -> `Connected`.
    pub fn record_inbound(&mut self, machine_id: &str) {
        let now = self.clock.now_ms();
        if let Some(slot) = self.machines.get_mut(machine_id) {
            slot.last_inbound_ms = now;
            if slot.state == MachineConnectionState::Degraded {
                slot.state = MachineConnectionState::Connected;
            }
        }
    }

    /// App moved to background: immediately detach live PTY streams and begin 15s grace timer.
    pub fn on_enter_background(&mut self) -> Vec<LifecycleAction> {
        let now = self.clock.now_ms();
        self.lifecycle = AppLifecycleState::BackgroundGrace {
            started_ms: now,
            expires_ms: now.saturating_add(BACKGROUND_GRACE_MS),
        };
        vec![LifecycleAction::DetachAllPtyStreams]
    }

    /// App suspended immediately: transition active/connecting machines to `Suspended` and emit
    /// both PTY stream detach and SSH teardown actions.
    pub fn on_enter_suspended(&mut self) -> Vec<LifecycleAction> {
        self.suspend_all_machines();
        vec![
            LifecycleAction::DetachAllPtyStreams,
            LifecycleAction::CloseAllConnections,
        ]
    }

    fn suspend_all_machines(&mut self) {
        self.lifecycle = AppLifecycleState::Suspended;
        for slot in self.machines.values_mut() {
            if !matches!(
                slot.state,
                MachineConnectionState::AuthPaused | MachineConnectionState::Disconnected
            ) {
                slot.state = MachineConnectionState::Suspended;
            }
            slot.next_retry_at_ms = None;
        }
    }

    /// App returned to foreground: cancel grace timer, probe warm connections or tear down
    /// connections whose grace window expired while OS timers were paused, and reconnect
    /// all eligible enabled Machines in parallel.
    pub fn on_enter_foreground(&mut self) -> Vec<LifecycleAction> {
        let now = self.clock.now_ms();
        let grace_expired = matches!(
            self.lifecycle,
            AppLifecycleState::BackgroundGrace { expires_ms, .. } if now >= expires_ms
        );
        self.lifecycle = AppLifecycleState::ForegroundActive;

        let mut actions = Vec::new();
        let mut to_connect = Vec::new();
        for slot in self.machines.values_mut() {
            if !slot.managed
                || !slot.enabled
                || slot.deduplicated_by.is_some()
                || slot.manually_disconnected
            {
                continue;
            }
            match slot.state {
                MachineConnectionState::Disconnected | MachineConnectionState::Suspended => {
                    slot.retry_attempt = 0;
                    slot.next_retry_at_ms = None;
                    to_connect.push(slot.machine_id.clone());
                }
                MachineConnectionState::Degraded if grace_expired => {
                    slot.retry_attempt = 0;
                    slot.next_retry_at_ms = None;
                    actions.push(LifecycleAction::DisconnectAndReconnect(
                        slot.machine_id.clone(),
                    ));
                }
                MachineConnectionState::Degraded => {
                    slot.retry_attempt = 0;
                    slot.next_retry_at_ms = None;
                    to_connect.push(slot.machine_id.clone());
                }
                MachineConnectionState::Connected => {
                    if grace_expired {
                        slot.retry_attempt = 0;
                        slot.next_retry_at_ms = None;
                        actions.push(LifecycleAction::DisconnectAndReconnect(
                            slot.machine_id.clone(),
                        ));
                    } else {
                        slot.last_probe_ms = now;
                        actions.push(LifecycleAction::SendHeartbeatProbe(
                            slot.machine_id.clone(),
                        ));
                    }
                }
                MachineConnectionState::ConnectingJump
                | MachineConnectionState::ConnectingTarget
                | MachineConnectionState::Handshaking
                    if grace_expired =>
                {
                    slot.retry_attempt = 0;
                    slot.next_retry_at_ms = None;
                    actions.push(LifecycleAction::DisconnectAndReconnect(
                        slot.machine_id.clone(),
                    ));
                }
                // Preserve VerifyingHostKey / Authenticating so copying an OTP or passphrase
                // from another app never discards an open prompt, and keep AuthPaused halted.
                _ => {}
            }
        }
        if !to_connect.is_empty() {
            actions.push(LifecycleAction::ConnectMachines(to_connect));
        }
        actions
    }

    /// Network interface changed (Wi-Fi <-> cellular / VPN): trigger parallel reconnect across eligible Machines.
    pub fn on_network_changed(&mut self) -> Vec<LifecycleAction> {
        if self.lifecycle != AppLifecycleState::ForegroundActive {
            return Vec::new();
        }
        let to_connect = self.collect_parallel_reconnect_targets();
        if to_connect.is_empty() {
            Vec::new()
        } else {
            vec![LifecycleAction::ConnectMachines(to_connect)]
        }
    }

    pub fn collect_parallel_reconnect_targets(&mut self) -> Vec<String> {
        let mut targets = Vec::new();
        for slot in self.machines.values_mut() {
            if !slot.managed
                || !slot.enabled
                || slot.deduplicated_by.is_some()
                || slot.manually_disconnected
            {
                continue;
            }
            if matches!(
                slot.state,
                MachineConnectionState::Disconnected
                    | MachineConnectionState::Degraded
                    | MachineConnectionState::Suspended
            ) {
                slot.retry_attempt = 0;
                slot.next_retry_at_ms = None;
                targets.push(slot.machine_id.clone());
            }
        }
        targets
    }

    /// Advances timers (15s background grace, retry backoff, 15s heartbeat probes, 30s degraded, 45s dead-link).
    pub fn tick(&mut self) -> Vec<LifecycleAction> {
        let now = self.clock.now_ms();
        let mut actions = Vec::new();

        // 1. Background 15s grace timer expiration -> transition to Suspended and close SSH cleanly.
        if let AppLifecycleState::BackgroundGrace { expires_ms, .. } = self.lifecycle {
            if now >= expires_ms {
                self.suspend_all_machines();
                actions.push(LifecycleAction::CloseAllConnections);
            }
            return actions;
        }

        if self.lifecycle == AppLifecycleState::Suspended {
            return actions;
        }

        // 2. ForegroundActive: evaluate backoff retries and dual 15s heartbeat dead-link checks.
        let mut due_connect = Vec::new();
        for slot in self.machines.values_mut() {
            if !slot.managed
                || !slot.enabled
                || slot.deduplicated_by.is_some()
                || slot.manually_disconnected
            {
                continue;
            }
            match slot.state {
                MachineConnectionState::Disconnected => {
                    if let Some(retry_at) = slot.next_retry_at_ms
                        && now >= retry_at
                    {
                        slot.next_retry_at_ms = None;
                        due_connect.push(slot.machine_id.clone());
                    }
                }
                MachineConnectionState::Connected | MachineConnectionState::Degraded => {
                    let silence = now.saturating_sub(slot.last_inbound_ms);
                    if silence >= DEAD_LINK_SILENCE_MS {
                        slot.state = MachineConnectionState::Disconnected;
                        slot.hint = DisconnectHint::NetworkError {
                            message: "connection heartbeat timed out".into(),
                        };
                        slot.retry_attempt = 1;
                        slot.next_retry_at_ms = None;
                        actions.push(LifecycleAction::DisconnectAndReconnect(
                            slot.machine_id.clone(),
                        ));
                    } else if silence >= DEGRADED_SILENCE_MS {
                        slot.state = MachineConnectionState::Degraded;
                        if now.saturating_sub(slot.last_probe_ms) >= HEARTBEAT_INTERVAL_MS {
                            slot.last_probe_ms = now;
                            actions.push(LifecycleAction::SendHeartbeatProbe(
                                slot.machine_id.clone(),
                            ));
                        }
                    } else if silence >= HEARTBEAT_INTERVAL_MS
                        && now.saturating_sub(slot.last_probe_ms) >= HEARTBEAT_INTERVAL_MS
                    {
                        slot.last_probe_ms = now;
                        actions.push(LifecycleAction::SendHeartbeatProbe(
                            slot.machine_id.clone(),
                        ));
                    }
                }
                _ => {}
            }
        }

        if !due_connect.is_empty() {
            actions.push(LifecycleAction::ConnectMachines(due_connect));
        }

        actions
    }

    fn compute_backoff_ms(&self, attempt: u32) -> u64 {
        let exp = 1u64.checked_shl(attempt.min(10)).unwrap_or(1024);
        let base = BACKOFF_BASE_MS.saturating_mul(exp).min(BACKOFF_MAX_MS);
        let jitter = match self.fixed_jitter_ms {
            Some(fixed) => fixed,
            None => {
                use std::hash::{BuildHasher, Hasher};
                let max_j = (base / 5).max(1) as i64; // +/- 20%
                let h = std::collections::hash_map::RandomState::new()
                    .build_hasher()
                    .finish();
                ((h % (2 * max_j as u64 + 1)) as i64) - max_j
            }
        };
        (base as i64 + jitter).max(250) as u64
    }
}

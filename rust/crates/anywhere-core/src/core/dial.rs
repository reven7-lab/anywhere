//! SSH dialing, transport attachment, event stream pumping, disconnect handling, and Demo Mode.

use super::{AnywhereCore, bump_snapshot};
use crate::demo::{DEMO_MACHINE_ID, DemoTransport};
use crate::dialer::{ConnectCredentials, DialRequest, ensure_key_unlocked};
use crate::easytier::prepare_easytier_for_dial;
use crate::error::CoreError;
use crate::lifecycle::{CoreRegistration, MachineConnectionState};
use crate::store::SshProfileRecord;
use crate::transport::CoreTransport;
use anywhere_protocol::{
    Document, EventKind, EventNotification, EventsSubscribeParams, HERDR_APP_DOC,
};
use anywhere_ssh::{BootstrapOptions, HopKind, JumpHostSpec, SshCredential, SshError, SshProfile};
use std::sync::Arc;

impl AnywhereCore {
    pub fn transition_machine(&self, machine_id: &str, state: MachineConnectionState) {
        {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.transition(machine_id, state);
        }
        self.notify_snapshot();
    }

    pub fn record_connect_error(&self, machine_id: &str, err: &SshError) {
        {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.handle_connect_error(machine_id, err);
        }
        self.notify_snapshot();
    }

    fn record_error_and_prune_creds(&self, machine_id: &str, err: &SshError) {
        if err.should_pause_retry() {
            self.dial.clear_session_credentials(machine_id);
        }
        self.record_connect_error(machine_id, err);
    }

    /// Dials a configured Machine through the configured `MachineDialer`, attaches its
    /// `CoreTransport`, starts its event stream pump, and watches for unexpected disconnects.
    pub async fn connect_machine_with_secrets(
        self: &Arc<Self>,
        machine_id: &str,
        credentials: Option<ConnectCredentials>,
    ) -> Result<(), CoreError> {
        let profile = self
            .store
            .list_ssh_profiles()?
            .into_iter()
            .find(|p| p.id == machine_id)
            .ok_or_else(|| CoreError::MachineNotFound(machine_id.to_owned()))?;

        let (_dial_guard, mut cancel_rx) = self.dial.begin_dial(machine_id);
        let (raw_target_cred, raw_jump_cred, raw_easytier_secret) =
            self.dial.resolve_or_store_credentials(machine_id, credentials);

        let dial_fut = async {
            let jump_spec = self
                .resolve_jump_host(&profile, machine_id, raw_jump_cred)
                .await
                .map_err(|err| {
                    self.record_error_and_prune_creds(machine_id, &err);
                    CoreError::Ssh(err)
                })?;

            let target_cred = ensure_key_unlocked(
                self.dial.broker(),
                machine_id,
                HopKind::Target,
                &profile.host,
                &profile.username,
                raw_target_cred,
            )
            .await
            .map_err(|err| {
                self.record_error_and_prune_creds(machine_id, &err);
                CoreError::Ssh(err)
            })?;

            if !matches!(target_cred, SshCredential::Interactive)
                || jump_spec
                    .as_ref()
                    .is_some_and(|j| !matches!(j.credential, SshCredential::Interactive))
                || raw_easytier_secret.is_some()
            {
                self.dial.save_session_credentials(
                    machine_id,
                    ConnectCredentials {
                        target: target_cred.clone(),
                        jump_host: jump_spec.as_ref().map(|j| j.credential.clone()),
                        easytier_network_secret: raw_easytier_secret.clone(),
                    },
                );
            }

            let easytier_network = prepare_easytier_for_dial(
                &self.store,
                profile.easytier_network_id.as_deref(),
                raw_easytier_secret.as_ref(),
            )
            .map_err(|boxed| {
                let (core_err, ssh_err) = *boxed;
                self.record_error_and_prune_creds(machine_id, &ssh_err);
                core_err
            })?;

            if jump_spec.is_some() {
                self.transition_machine(machine_id, MachineConnectionState::ConnectingJump);
            } else {
                self.transition_machine(machine_id, MachineConnectionState::ConnectingTarget);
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
                jump_host: jump_spec,
                bootstrap,
            };

            let verifier =
                self.dial
                    .verifier_for(Arc::clone(&self.store), machine_id, HopKind::Target);
            let auth_callbacks = self.dial.auth_callbacks_for(machine_id);

            let core_for_hs = Arc::clone(self);
            let mid_for_hs = machine_id.to_owned();
            let dialed = match self
                .dial
                .dialer()
                .dial(
                    DialRequest {
                        machine_id: machine_id.to_owned(),
                        profile: ssh_profile,
                        verifier,
                        auth_callbacks,
                        easytier_network,
                    },
                    Box::new(move || {
                        core_for_hs
                            .transition_machine(&mid_for_hs, MachineConnectionState::Handshaking);
                    }),
                )
                .await
            {
                Ok(d) => d,
                Err(err) => {
                    if let CoreError::Ssh(ref ssh_err) = err {
                        self.record_error_and_prune_creds(machine_id, ssh_err);
                    } else {
                        self.record_error_and_prune_creds(
                            machine_id,
                            &SshError::Channel {
                                message: err.to_string(),
                            },
                        );
                    }
                    return Err(err);
                }
            };

            let expected_transport = Arc::clone(&dialed.transport);
            let registration = self
                .attach_transport(machine_id, dialed.transport, true)
                .await?;
            if matches!(registration, CoreRegistration::DuplicateOf { .. }) {
                // The other profile already shows this Core; don't hold a second session open.
                self.dial.dialer().disconnect_machine(machine_id).await;
                return Ok(());
            }

            let mut disc_rx = dialed.disconnect_rx;
            let core_weak = Arc::downgrade(self);
            let mid = machine_id.to_owned();
            let watcher = tokio::spawn(async move {
                while disc_rx.changed().await.is_ok() {
                    let reason = disc_rx.borrow().as_ref().map(|ev| ev.reason.clone());
                    if let Some(reason) = reason {
                        if let Some(core_strong) = core_weak.upgrade() {
                            let _guard = core_strong.runtime().lifecycle_lock().lock().await;
                            let _ = core_strong
                                .handle_unexpected_disconnect(
                                    &mid,
                                    &expected_transport,
                                    &reason,
                                    true,
                                )
                                .await;
                        }
                        break;
                    }
                }
            });
            self.dial.set_disconnect_watcher(machine_id, watcher);
            Ok(())
        };

        tokio::select! {
            biased;
            _ = &mut cancel_rx => Err(CoreError::Cancelled),
            res = dial_fut => res,
        }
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
        let cred = ensure_key_unlocked(
            self.dial.broker(),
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

    pub async fn send_heartbeat_probe(&self, machine_id: &str) -> Result<(), CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.server_status().await?;
        self.state.lock().unwrap().lifecycle.record_inbound(machine_id);
        Ok(())
    }

    /// Attaches a connected `CoreTransport` (real Protocol, Demo, or Fake), performs `core.id`
    /// deduplication, fetches `doc("herdr-app")`, subscribes to `events.subscribe`, and starts streaming.
    pub async fn attach_transport(
        &self,
        machine_id: &str,
        transport: Arc<dyn CoreTransport>,
        is_direct: bool,
    ) -> Result<CoreRegistration, CoreError> {
        let core_id = transport.hello().core.id.clone();

        let registration = {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.register_machine(machine_id, is_direct, true);
            guard.lifecycle.mark_connected(machine_id, &core_id)
        };

        match &registration {
            CoreRegistration::DuplicateOf { .. } => {
                self.notify_snapshot();
                return Ok(registration);
            }
            CoreRegistration::PromotedOverHub { replaced_hub_id } => {
                self.detach_machine_internal(replaced_hub_id);
            }
            CoreRegistration::Accepted => {}
        }

        // Load remote `doc("herdr-app")` and open unfiltered event subscription
        // so both terminal snapshots/events and document updates arrive.
        let doc_res = transport.doc_get(HERDR_APP_DOC, None).await?;
        let doc = Document::parse_value(&doc_res.value)?;
        let mut events = transport
            .open_events(EventsSubscribeParams::default())
            .await?;
        let initial_terminals = events
            .take_snapshot()
            .map(|s| s.terminals)
            .unwrap_or_default();

        // Apply loaded document, persisted settled tabs, initial terminal snapshot, and reconcile.
        let settled_saved = self
            .store
            .load_client_view()
            .map(|v| v.settled_tabs)
            .unwrap_or_default();
        {
            let mut guard = self.state.lock().unwrap();
            if let Some(old_task) = guard.event_tasks.remove(machine_id) {
                old_task.abort();
            }
            guard
                .transports
                .insert(machine_id.to_owned(), Arc::clone(&transport));
            guard
                .schedulers
                .entry(machine_id.to_owned())
                .or_default();
            guard.doc_versions.insert(machine_id.to_owned(), doc_res.version);
            guard.doc_local_gen.entry(machine_id.to_owned()).or_insert(0);
            guard.model.replace_machine_doc(machine_id, &doc);
            guard.model.apply_settled_tabs(&settled_saved);
            guard
                .model
                .apply_terminal_snapshot(machine_id, initial_terminals);
            guard.model.reconcile_machine(machine_id, true);
        }

        // Spawn background event stream pump for this machine.
        let state_arc = Arc::clone(&self.state);
        let alerts_tx = self.alerts_tx.clone();
        let snapshot_rev_tx = self.snapshot_rev_tx.clone();
        let mid = machine_id.to_owned();
        let transport_for_doc = Arc::clone(&transport);
        let task = tokio::spawn(async move {
            while let Some(item) = events.next().await {
                match item {
                    Ok(notif) => {
                        let is_doc_dirty = match &notif {
                            EventNotification::Missed { .. } => true,
                            EventNotification::Event(ev) => {
                                matches!(&ev.kind, EventKind::Doc { name, .. } if name == HERDR_APP_DOC)
                            }
                            EventNotification::Heartbeat { .. } => false,
                        };
                        let (alerts, gen_before) = {
                            let mut guard = state_arc.lock().unwrap();
                            guard.lifecycle.record_inbound(&mid);
                            let alerts = guard.model.apply_event_notification(&mid, notif);
                            guard.model.reconcile_machine(&mid, true);
                            let gen_before = guard.doc_local_gen.get(&mid).copied().unwrap_or(0);
                            (alerts, gen_before)
                        };
                        if is_doc_dirty
                            && let Ok(fresh) = transport_for_doc.doc_get(HERDR_APP_DOC, None).await
                            && let Ok(parsed) = Document::parse_value(&fresh.value)
                        {
                            let mut guard = state_arc.lock().unwrap();
                            let cur_gen = guard.doc_local_gen.get(&mid).copied().unwrap_or(0);
                            let cur_ver = guard.doc_versions.get(&mid).copied().unwrap_or(0);
                            if cur_gen == gen_before && fresh.version > cur_ver {
                                guard.doc_versions.insert(mid.clone(), fresh.version);
                                guard.model.replace_machine_doc(&mid, &parsed);
                            }
                        }
                        for alert in alerts {
                            let _ = alerts_tx.send(alert);
                        }
                        bump_snapshot(&snapshot_rev_tx);
                    }
                    Err(_) => break,
                }
            }
        });

        {
            let mut guard = self.state.lock().unwrap();
            guard.event_tasks.insert(machine_id.to_owned(), task);
        }

        self.notify_snapshot();
        Ok(registration)
    }

    /// Returns the initial connecting state and whether auto-reconnect requires at least one
    /// device-vault secret (target credential, jump-host credential, or EasyTier network secret).
    pub(crate) fn auto_connect_plan(
        &self,
        machine_id: &str,
    ) -> Option<(MachineConnectionState, bool)> {
        let profile = self
            .store
            .list_ssh_profiles()
            .ok()?
            .into_iter()
            .find(|p| p.id == machine_id)?;
        let non_empty = |opt: &Option<String>| opt.as_deref().is_some_and(|s| !s.trim().is_empty());
        let target_needs_vault = non_empty(&profile.credential_slot_id);
        let jump_needs_vault = profile.jump_host_id.as_deref().is_some_and(|jump_id| {
            self.store
                .list_jump_hosts()
                .ok()
                .into_iter()
                .flatten()
                .find(|j| j.id == jump_id)
                .is_some_and(|j| non_empty(&j.credential_slot_id))
        });
        let easytier_needs_vault = profile.easytier_network_id.as_deref().is_some_and(|net_id| {
            self.store
                .get_easytier_network(net_id)
                .ok()
                .flatten()
                .is_some_and(|n| non_empty(&n.secret_slot_id))
        });
        let initial_state = if profile.jump_host_id.is_some() {
            MachineConnectionState::ConnectingJump
        } else {
            MachineConnectionState::ConnectingTarget
        };
        Some((
            initial_state,
            target_needs_vault || jump_needs_vault || easytier_needs_vault,
        ))
    }

    /// Tears down `expected_transport` only if it is still the active transport for `machine_id`,
    /// recording an unexpected disconnect with backoff retry while foregrounded.
    pub(crate) async fn handle_unexpected_disconnect(
        &self,
        machine_id: &str,
        expected_transport: &Arc<dyn CoreTransport>,
        reason: &str,
        from_watcher: bool,
    ) -> bool {
        let matches_active = {
            let guard = self.state.lock().unwrap();
            matches!(
                guard.lifecycle.state(machine_id),
                Some(MachineConnectionState::Connected | MachineConnectionState::Degraded)
            ) && guard
                .transports
                .get(machine_id)
                .is_some_and(|cur| Arc::ptr_eq(cur, expected_transport))
        };
        if !matches_active {
            return false;
        }
        self.dial.abort_dial(machine_id);
        if !from_watcher {
            self.dial.abort_disconnect_watcher(machine_id);
        }
        self.dial.dialer().disconnect_machine(machine_id).await;
        self.detach_machine_internal(machine_id);
        {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.mark_unexpected_disconnect(machine_id, reason);
        }
        self.notify_snapshot();
        true
    }

    /// Atomically aborts active dials, disconnects transport/SSH, and updates machine state.
    pub async fn disconnect_machine(&self, machine_id: &str, rebuilt: bool) {
        self.disconnect_machine_inner(machine_id, rebuilt, false).await;
    }

    /// Explicit user-initiated disconnect: closes transport while keeping cached session
    /// credentials intact, and suppresses automatic foreground/network reconnect until
    /// the user connects this Machine again.
    pub async fn disconnect_machine_by_user(&self, machine_id: &str) {
        self.disconnect_machine_inner(machine_id, false, true).await;
    }

    async fn disconnect_machine_inner(&self, machine_id: &str, rebuilt: bool, manual: bool) {
        self.dial.abort_dial(machine_id);
        self.dial.abort_disconnect_watcher(machine_id);
        self.dial.dialer().disconnect_machine(machine_id).await;
        self.detach_machine_internal(machine_id);
        {
            let mut guard = self.state.lock().unwrap();
            if rebuilt {
                guard.lifecycle.mark_rebuilt_disconnect(machine_id);
            } else if manual {
                guard.lifecycle.mark_manual_disconnect(machine_id);
            } else {
                guard
                    .lifecycle
                    .transition(machine_id, MachineConnectionState::Disconnected);
            }
        }
        self.notify_snapshot();
    }

    pub(super) fn detach_machine_internal(&self, machine_id: &str) {
        let mut guard = self.state.lock().unwrap();
        if let Some(task) = guard.event_tasks.remove(machine_id) {
            task.abort();
        }
        guard.transports.remove(machine_id);
        guard.doc_versions.remove(machine_id);
        guard.doc_local_gen.remove(machine_id);
    }

    /// Brings back what the saved preferences ask for after a restart: Demo
    /// Mode reattaches its workspace, since only the switch is stored.
    pub async fn resume(&self) -> Result<(), CoreError> {
        let demo = self.state.lock().unwrap().preferences.demo_mode;
        if demo {
            self.enable_demo_mode().await?;
        }
        Ok(())
    }

    /// Enables offline Demo Mode by attaching `DemoTransport` through the exact same transport path.
    pub async fn enable_demo_mode(&self) -> Result<(), CoreError> {
        let demo = Arc::new(DemoTransport::new());
        self.attach_transport(DEMO_MACHINE_ID, demo, true).await?;
        let now_ms = self.clock.now_ms();
        let prefs = {
            let mut guard = self.state.lock().unwrap();
            guard.preferences.demo_mode = true;
            guard.preferences.clone()
        };
        self.store.save_preferences(&prefs, now_ms)?;
        self.notify_snapshot();
        Ok(())
    }

    /// Disables offline Demo Mode and removes Demo workspace state.
    pub async fn disable_demo_mode(&self) -> Result<(), CoreError> {
        self.detach_machine_internal(DEMO_MACHINE_ID);
        self.terminals.lock().await.detach_all_streams();
        let now_ms = self.clock.now_ms();
        let prefs = {
            let mut guard = self.state.lock().unwrap();
            guard.model.remove_machine_state(DEMO_MACHINE_ID);
            guard.lifecycle.unregister_machine(DEMO_MACHINE_ID);
            guard.preferences.demo_mode = false;
            guard.preferences.clone()
        };
        self.store.save_preferences(&prefs, now_ms)?;
        self.notify_snapshot();
        Ok(())
    }
}

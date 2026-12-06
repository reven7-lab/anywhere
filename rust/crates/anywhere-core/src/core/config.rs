//! Drafts, preferences, SSH profiles, Jump Hosts, EasyTier networks, known hosts, and JSON import/export.

use super::dial::TeardownMode;
use super::AnywhereCore;
use crate::error::CoreError;
use crate::store::{
    EasyTierNetworkRecord, ExportedConfig, JumpHostRecord, SshCredentialMetaRecord,
    SshProfileRecord, UserPreferences,
};
use anywhere_ssh::KnownHostsStore;
use std::collections::BTreeSet;

impl AnywhereCore {
    pub fn save_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        text: &str,
    ) -> Result<(), CoreError> {
        self.store
            .save_compose_draft(machine_id, terminal_addr, text, self.clock.now_ms())
    }

    pub fn load_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<Option<String>, CoreError> {
        self.store.load_compose_draft(machine_id, terminal_addr)
    }

    pub fn delete_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<(), CoreError> {
        self.store.delete_compose_draft(machine_id, terminal_addr)
    }

    pub fn preferences(&self) -> UserPreferences {
        self.state.lock().unwrap().preferences.clone()
    }

    pub fn update_preferences(&self, prefs: UserPreferences) -> Result<(), CoreError> {
        self.store.save_preferences(&prefs, self.clock.now_ms())?;
        self.state.lock().unwrap().preferences = prefs;
        self.notify_snapshot();
        Ok(())
    }

    pub async fn upsert_jump_host(&self, record: &JumpHostRecord) -> Result<(), CoreError> {
        self.store.upsert_jump_host(record)?;
        self.dial.dialer().disconnect_jump_host(&record.id).await;
        self.clear_session_creds_matching(|p| p.jump_host_id.as_deref() == Some(&record.id));
        Ok(())
    }

    pub fn list_jump_hosts(&self) -> Result<Vec<JumpHostRecord>, CoreError> {
        self.store.list_jump_hosts()
    }

    pub async fn delete_jump_host(&self, id: &str) -> Result<bool, CoreError> {
        self.dial.dialer().disconnect_jump_host(id).await;
        self.clear_session_creds_matching(|p| p.jump_host_id.as_deref() == Some(id));
        self.store.delete_jump_host(id)
    }

    fn clear_session_creds_matching(&self, predicate: impl Fn(&SshProfileRecord) -> bool) {
        if let Ok(profiles) = self.store.list_ssh_profiles() {
            for p in profiles {
                if predicate(&p) {
                    self.dial.clear_session_credentials(&p.id);
                }
            }
        }
    }

    pub async fn upsert_easytier_network(
        &self,
        record: &EasyTierNetworkRecord,
    ) -> Result<(), CoreError> {
        crate::easytier::validate_easytier_network(record)?;
        self.store.upsert_easytier_network(record)?;
        self.dial.dialer().stop_easytier_network(&record.id).await;
        self.clear_session_creds_matching(|p| {
            p.easytier_network_id.as_deref() == Some(record.id.as_str())
        });
        Ok(())
    }

    pub fn list_easytier_networks(&self) -> Result<Vec<EasyTierNetworkRecord>, CoreError> {
        self.store.list_easytier_networks()
    }

    pub async fn delete_easytier_network(&self, id: &str) -> Result<bool, CoreError> {
        self.dial.dialer().stop_easytier_network(id).await;
        self.clear_session_creds_matching(|p| p.easytier_network_id.as_deref() == Some(id));
        self.store.delete_easytier_network(id)
    }

    pub fn upsert_ssh_profile(&self, record: &SshProfileRecord) -> Result<(), CoreError> {
        let prev = self.store.get_ssh_profile(&record.id)?;
        self.store.upsert_ssh_profile(record)?;
        if let Some(old) = prev
            && (old.credential_slot_id != record.credential_slot_id
                || old.jump_host_id != record.jump_host_id
                || old.easytier_network_id != record.easytier_network_id
                || old.host != record.host
                || old.port != record.port
                || old.username != record.username)
        {
            self.dial.clear_session_credentials(&record.id);
        }
        {
            let lifecycle = &mut self.state.lock().unwrap().lifecycle;
            lifecycle.register_machine(&record.id, true, record.enabled);
            lifecycle.name_machine(&record.id, &record.name);
        }
        self.notify_snapshot();
        Ok(())
    }

    pub fn list_ssh_profiles(&self) -> Result<Vec<SshProfileRecord>, CoreError> {
        self.store.list_ssh_profiles()
    }

    /// Atomically aborts active dials, disconnects the machine, wipes session credentials,
    /// deletes the SSH Profile from `LocalStore`, and removes in-memory machine state.
    pub async fn delete_ssh_profile(&self, id: &str) -> Result<bool, CoreError> {
        let _guard = self.runtime().lifecycle_lock().lock().await;
        self.dial.clear_session_credentials(id);
        self.teardown_machine_unlocked(id, None, true, TeardownMode::Disconnected, true)
            .await;
        let removed = self.store.delete_ssh_profile(id)?;
        {
            let mut guard = self.state.lock().unwrap();
            guard.lifecycle.unregister_machine(id);
            guard.model.remove_machine_state(id);
        }
        self.notify_snapshot();
        Ok(removed)
    }

    pub fn upsert_credential_meta(&self, record: &SshCredentialMetaRecord) -> Result<(), CoreError> {
        self.store.upsert_credential_meta(record)
    }

    pub fn list_credential_meta(&self) -> Result<Vec<SshCredentialMetaRecord>, CoreError> {
        self.store.list_credential_meta()
    }

    pub fn delete_credential_meta(&self, slot_id: &str) -> Result<bool, CoreError> {
        self.store.delete_credential_meta(slot_id)
    }

    pub fn list_known_host_lines(&self) -> Result<Vec<String>, CoreError> {
        self.store.list_known_host_lines()
    }

    pub fn add_known_host_line(&self, line: &str) -> Result<(), CoreError> {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            return Ok(());
        }
        // Validate syntax before persisting so malformed entries never poison SQLite.
        let _ = KnownHostsStore::parse(trimmed)?;
        self.store
            .add_known_host_line(trimmed, self.clock.now_ms())?;
        self.dial.sync_known_hosts(&self.store)?;
        Ok(())
    }

    pub fn delete_known_host_line(&self, line: &str) -> Result<bool, CoreError> {
        let deleted = self.store.delete_known_host_line(line)?;
        self.dial.sync_known_hosts(&self.store)?;
        Ok(deleted)
    }

    pub fn export_config_json(&self) -> Result<String, CoreError> {
        self.store.export_config_json()
    }

    pub async fn import_config_json(&self, json: &str) -> Result<(), CoreError> {
        let exported: ExportedConfig = serde_json::from_str(json)?;

        // Capture previously configured overlays and Jump Hosts before overwriting SQLite so
        // removed or mutated instances are torn down atomically alongside the import.
        let mut easytier_ids: BTreeSet<String> = self
            .store
            .list_easytier_networks()?
            .into_iter()
            .map(|n| n.id)
            .collect();
        for net in &exported.easytier_networks {
            easytier_ids.insert(net.id.clone());
        }
        let mut jump_host_ids: BTreeSet<String> = self
            .store
            .list_jump_hosts()?
            .into_iter()
            .map(|j| j.id)
            .collect();
        for jump in &exported.jump_hosts {
            jump_host_ids.insert(jump.id.clone());
        }

        self.store.import_config(&exported, self.clock.now_ms())?;

        for net_id in easytier_ids {
            self.dial.dialer().stop_easytier_network(&net_id).await;
        }
        for jump_id in jump_host_ids {
            self.dial.dialer().disconnect_jump_host(&jump_id).await;
        }
        self.dial.clear_all_session_credentials();
        self.dial.sync_known_hosts(&self.store)?;

        let prefs = self.store.load_preferences()?;
        let profiles = self.store.list_ssh_profiles()?;
        {
            let mut guard = self.state.lock().unwrap();
            guard.preferences = prefs;
            for p in profiles {
                guard.lifecycle.register_machine(&p.id, true, p.enabled);
                guard.lifecycle.name_machine(&p.id, &p.name);
            }
        }
        self.notify_snapshot();
        Ok(())
    }
}

//! Local SQLite WAL persistence for profiles, metadata, drafts, view state, and preferences.
//!
//! Private key bytes, passphrases, and auth tokens are never stored in this database.

use crate::error::CoreError;
use anywhere_ssh::{KnownHostsStore, RemoteOs};
use rusqlite::{Connection, OptionalExtension, params};
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashSet};
use std::path::Path;
use std::sync::Mutex;

/// Cache time-to-live for probed `known_agents` results (60 seconds).
pub const KNOWN_AGENTS_TTL_MS: u64 = 60_000;

/// Current schema migration version.
const CURRENT_SCHEMA_VERSION: u32 = 3;

/// Inbox display ordering preference.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum InboxSortMode {
    #[default]
    Priority,
    GroupedBySpace,
}

impl InboxSortMode {
    fn as_str(self) -> &'static str {
        match self {
            Self::Priority => "priority",
            Self::GroupedBySpace => "grouped_by_space",
        }
    }

    fn parse(raw: &str) -> Self {
        match raw {
            "grouped_by_space" | "grouped" => Self::GroupedBySpace,
            _ => Self::Priority,
        }
    }
}

/// UI color theme presets.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum ThemePreset {
    /// Follows the device's light/dark setting.
    #[default]
    System,
    /// Retired dark presets (`ink`, `moss`) load as the one dark theme.
    #[serde(alias = "ink", alias = "moss")]
    Graphite,
    Paper,
}

/// Voice dictation backend selection.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum VoiceEngine {
    #[default]
    System,
    OfflineWhisper,
    Disabled,
}

/// Customizable key bar button entry.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KeyBarMacro {
    pub label: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub send_text: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub keys: Vec<String>,
}

/// User-facing client preferences persisted locally.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct UserPreferences {
    pub theme_preset: ThemePreset,
    pub ghostty_scheme: String,
    pub font_family: String,
    pub font_size: f32,
    pub ligatures: bool,
    pub high_contrast: bool,
    pub scroll_speed: f32,
    pub key_bar_macros: Vec<KeyBarMacro>,
    pub alert_sound_enabled: bool,
    pub alert_muted: bool,
    pub voice_engine: VoiceEngine,
    pub voice_offline_wifi_only: bool,
    pub default_worktree_dir: String,
    pub demo_mode: bool,
    /// UI language: empty follows the device, otherwise a language code (`en`, `zh`).
    pub locale: String,
}

impl Default for UserPreferences {
    fn default() -> Self {
        Self {
            theme_preset: ThemePreset::System,
            ghostty_scheme: "Default".into(),
            font_family: "JetBrains Mono".into(),
            font_size: 13.0,
            ligatures: true,
            high_contrast: false,
            scroll_speed: 1.0,
            key_bar_macros: vec![
                KeyBarMacro {
                    label: "esc".into(),
                    send_text: None,
                    keys: vec!["escape".into()],
                },
                KeyBarMacro {
                    label: "tab".into(),
                    send_text: None,
                    keys: vec!["tab".into()],
                },
                KeyBarMacro {
                    label: "^C".into(),
                    send_text: None,
                    keys: vec!["ctrl+c".into()],
                },
            ],
            alert_sound_enabled: true,
            alert_muted: false,
            voice_engine: VoiceEngine::System,
            voice_offline_wifi_only: true,
            default_worktree_dir: "~/.herdr/worktrees".into(),
            demo_mode: false,
            locale: String::new(),
        }
    }
}

/// Reusable single-hop Jump Host definition (references a credential slot, never raw secrets).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct JumpHostRecord {
    pub id: String,
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub credential_slot_id: Option<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

/// App-scoped EasyTier virtual network configuration (secret lives in CredentialVault, never SQLite).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EasyTierNetworkRecord {
    pub id: String,
    pub name: String,
    pub network_name: String,
    pub secret_slot_id: Option<String>,
    pub peers: Vec<String>,
    pub ipv4: Option<String>,
    #[serde(default = "default_easytier_encryption")]
    pub encryption_algorithm: String,
    #[serde(default)]
    pub disable_p2p: bool,
    #[serde(default)]
    pub stun_servers: Vec<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

fn default_easytier_encryption() -> String {
    "aes-gcm".to_owned()
}

/// Target Machine SSH access profile (0-hop direct or 1-hop via a single Jump Host, optionally over EasyTier).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SshProfileRecord {
    pub id: String,
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: String,
    pub jump_host_id: Option<String>,
    #[serde(default)]
    pub easytier_network_id: Option<String>,
    pub credential_slot_id: Option<String>,
    pub hc_session: Option<String>,
    pub herdr_core_bin: Option<String>,
    pub remote_os: RemoteOs,
    pub enabled: bool,
    pub last_core_id: Option<String>,
    pub created_ms: u64,
    pub updated_ms: u64,
}

/// Non-secret SSH credential metadata (public key + optional OpenSSH CA certificate summary).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SshCredentialMetaRecord {
    pub slot_id: String,
    pub label: String,
    pub algorithm: String,
    pub fingerprint_sha256: String,
    pub public_key_openssh: String,
    pub cert_key_id: Option<String>,
    pub cert_principals: Vec<String>,
    pub cert_valid_after: Option<u64>,
    pub cert_valid_before: Option<u64>,
    pub cert_ca_fingerprint: Option<String>,
    pub created_ms: u64,
}

/// Client-private UI view state persisted across app restarts.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct ClientViewRecord {
    pub active_machine_id: Option<String>,
    pub active_space_id: Option<String>,
    pub active_tab_id: Option<String>,
    pub active_pane_id: Option<String>,
    pub inbox_sort_mode: InboxSortMode,
    pub idle_collapsed: bool,
    pub settled_tabs: BTreeMap<String, u64>,
    pub recent_json: String,
    pub updated_ms: u64,
}

/// Cached per-machine known agents entry with staleness flag.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CachedKnownAgentsRecord {
    pub machine_id: String,
    pub agents_json: String,
    pub fetched_ms: u64,
    pub is_stale: bool,
}

/// Non-secret configuration export envelope.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct ExportedConfig {
    pub format_version: u32,
    pub jump_hosts: Vec<JumpHostRecord>,
    #[serde(default)]
    pub easytier_networks: Vec<EasyTierNetworkRecord>,
    pub ssh_profiles: Vec<SshProfileRecord>,
    pub credential_meta: Vec<SshCredentialMetaRecord>,
    pub known_hosts: Vec<String>,
    pub preferences: UserPreferences,
}

/// Thread-safe SQLite WAL local persistence store.
pub struct LocalStore {
    conn: Mutex<Connection>,
}

impl LocalStore {
    /// Opens (or creates) a WAL-enabled SQLite store at `path` and applies pending migrations.
    pub fn open(path: impl AsRef<Path>) -> Result<Self, CoreError> {
        let conn = Connection::open(path)?;
        Self::init(conn, true)
    }

    /// Opens an in-memory SQLite store with foreign keys enabled and schema applied.
    pub fn open_in_memory() -> Result<Self, CoreError> {
        let conn = Connection::open_in_memory()?;
        Self::init(conn, false)
    }

    fn init(conn: Connection, enable_wal: bool) -> Result<Self, CoreError> {
        conn.execute_batch("PRAGMA foreign_keys = ON;")?;
        if enable_wal {
            conn.execute_batch("PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;")?;
        }
        apply_migrations(&conn)?;
        Ok(Self {
            conn: Mutex::new(conn),
        })
    }

    pub fn journal_mode(&self) -> Result<String, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mode: String = conn.query_row("PRAGMA journal_mode;", [], |r| r.get(0))?;
        Ok(mode)
    }

    pub fn foreign_keys_enabled(&self) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let enabled: i64 = conn.query_row("PRAGMA foreign_keys;", [], |r| r.get(0))?;
        Ok(enabled != 0)
    }

    pub fn schema_version(&self) -> Result<u32, CoreError> {
        let conn = self.conn.lock().unwrap();
        let version: u32 = conn.query_row(
            "SELECT COALESCE(MAX(version), 0) FROM schema_migrations;",
            [],
            |r| r.get(0),
        )?;
        Ok(version)
    }

    // ---- Jump Hosts ----

    pub fn upsert_jump_host(&self, record: &JumpHostRecord) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "INSERT INTO jump_hosts (id, name, host, port, username, credential_slot_id, created_ms, updated_ms)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
             ON CONFLICT(id) DO UPDATE SET
               name = excluded.name,
               host = excluded.host,
               port = excluded.port,
               username = excluded.username,
               credential_slot_id = excluded.credential_slot_id,
               updated_ms = excluded.updated_ms;",
            params![
                record.id,
                record.name,
                record.host,
                i64::from(record.port),
                record.username,
                record.credential_slot_id,
                record.created_ms as i64,
                record.updated_ms as i64,
            ],
        )?;
        Ok(())
    }

    pub fn delete_jump_host(&self, id: &str) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let rows = conn.execute("DELETE FROM jump_hosts WHERE id = ?1;", params![id])?;
        Ok(rows > 0)
    }

    pub fn list_jump_hosts(&self) -> Result<Vec<JumpHostRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, name, host, port, username, credential_slot_id, created_ms, updated_ms
             FROM jump_hosts ORDER BY name ASC, id ASC;",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(JumpHostRecord {
                id: row.get(0)?,
                name: row.get(1)?,
                host: row.get(2)?,
                port: row.get::<_, i64>(3)? as u16,
                username: row.get(4)?,
                credential_slot_id: row.get(5)?,
                created_ms: row.get::<_, i64>(6)? as u64,
                updated_ms: row.get::<_, i64>(7)? as u64,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    // ---- EasyTier Networks (app-scoped no-tun overlays; secrets stay in CredentialVault) ----

    pub fn upsert_easytier_network(&self, record: &EasyTierNetworkRecord) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        let peers_json = serde_json::to_string(&record.peers)?;
        let stun_servers_json = serde_json::to_string(&record.stun_servers)?;
        conn.execute(
            "INSERT INTO easytier_networks (
               id, name, network_name, secret_slot_id, peers_json, ipv4,
               encryption_algorithm, disable_p2p, stun_servers_json, created_ms, updated_ms
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
             ON CONFLICT(id) DO UPDATE SET
               name = excluded.name,
               network_name = excluded.network_name,
               secret_slot_id = excluded.secret_slot_id,
               peers_json = excluded.peers_json,
               ipv4 = excluded.ipv4,
               encryption_algorithm = excluded.encryption_algorithm,
               disable_p2p = excluded.disable_p2p,
               stun_servers_json = excluded.stun_servers_json,
               updated_ms = excluded.updated_ms;",
            params![
                record.id,
                record.name,
                record.network_name,
                record.secret_slot_id,
                peers_json,
                record.ipv4,
                record.encryption_algorithm,
                i64::from(record.disable_p2p),
                stun_servers_json,
                record.created_ms as i64,
                record.updated_ms as i64,
            ],
        )?;
        Ok(())
    }

    pub fn delete_easytier_network(&self, id: &str) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let rows = conn.execute("DELETE FROM easytier_networks WHERE id = ?1;", params![id])?;
        Ok(rows > 0)
    }

    pub fn get_easytier_network(
        &self,
        id: &str,
    ) -> Result<Option<EasyTierNetworkRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, name, network_name, secret_slot_id, peers_json, ipv4,
                    encryption_algorithm, disable_p2p, stun_servers_json, created_ms, updated_ms
             FROM easytier_networks WHERE id = ?1;",
        )?;
        stmt.query_row(params![id], |row| {
            let peers_json: String = row.get(4)?;
            let peers: Vec<String> = serde_json::from_str(&peers_json).unwrap_or_default();
            let stun_json: String = row.get(8)?;
            let stun_servers: Vec<String> = serde_json::from_str(&stun_json).unwrap_or_default();
            Ok(EasyTierNetworkRecord {
                id: row.get(0)?,
                name: row.get(1)?,
                network_name: row.get(2)?,
                secret_slot_id: row.get(3)?,
                peers,
                ipv4: row.get(5)?,
                encryption_algorithm: row.get(6)?,
                disable_p2p: row.get::<_, i64>(7)? != 0,
                stun_servers,
                created_ms: row.get::<_, i64>(9)? as u64,
                updated_ms: row.get::<_, i64>(10)? as u64,
            })
        })
        .optional()
        .map_err(CoreError::from)
    }

    pub fn list_easytier_networks(&self) -> Result<Vec<EasyTierNetworkRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, name, network_name, secret_slot_id, peers_json, ipv4,
                    encryption_algorithm, disable_p2p, stun_servers_json, created_ms, updated_ms
             FROM easytier_networks ORDER BY name ASC, id ASC;",
        )?;
        let rows = stmt.query_map([], |row| {
            let peers_json: String = row.get(4)?;
            let peers: Vec<String> = serde_json::from_str(&peers_json).unwrap_or_default();
            let stun_json: String = row.get(8)?;
            let stun_servers: Vec<String> = serde_json::from_str(&stun_json).unwrap_or_default();
            Ok(EasyTierNetworkRecord {
                id: row.get(0)?,
                name: row.get(1)?,
                network_name: row.get(2)?,
                secret_slot_id: row.get(3)?,
                peers,
                ipv4: row.get(5)?,
                encryption_algorithm: row.get(6)?,
                disable_p2p: row.get::<_, i64>(7)? != 0,
                stun_servers,
                created_ms: row.get::<_, i64>(9)? as u64,
                updated_ms: row.get::<_, i64>(10)? as u64,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    // ---- SSH Profiles ----

    pub fn upsert_ssh_profile(&self, record: &SshProfileRecord) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        let remote_os = match record.remote_os {
            RemoteOs::Unix => "unix",
            RemoteOs::Windows => "windows",
        };
        conn.execute(
            "INSERT INTO ssh_profiles (
               id, name, host, port, username, jump_host_id, easytier_network_id, credential_slot_id,
               hc_session, herdr_core_bin, remote_os, enabled, last_core_id, created_ms, updated_ms
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15)
             ON CONFLICT(id) DO UPDATE SET
               name = excluded.name,
               host = excluded.host,
               port = excluded.port,
               username = excluded.username,
               jump_host_id = excluded.jump_host_id,
               easytier_network_id = excluded.easytier_network_id,
               credential_slot_id = excluded.credential_slot_id,
               hc_session = excluded.hc_session,
               herdr_core_bin = excluded.herdr_core_bin,
               remote_os = excluded.remote_os,
               enabled = excluded.enabled,
               last_core_id = excluded.last_core_id,
               updated_ms = excluded.updated_ms;",
            params![
                record.id,
                record.name,
                record.host,
                i64::from(record.port),
                record.username,
                record.jump_host_id,
                record.easytier_network_id,
                record.credential_slot_id,
                record.hc_session,
                record.herdr_core_bin,
                remote_os,
                i64::from(record.enabled),
                record.last_core_id,
                record.created_ms as i64,
                record.updated_ms as i64,
            ],
        )?;
        Ok(())
    }

    pub fn delete_ssh_profile(&self, id: &str) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let rows = conn.execute("DELETE FROM ssh_profiles WHERE id = ?1;", params![id])?;
        Ok(rows > 0)
    }

    pub fn list_ssh_profiles(&self) -> Result<Vec<SshProfileRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, name, host, port, username, jump_host_id, easytier_network_id, credential_slot_id,
                    hc_session, herdr_core_bin, remote_os, enabled, last_core_id, created_ms, updated_ms
             FROM ssh_profiles ORDER BY name ASC, id ASC;",
        )?;
        let rows = stmt.query_map([], |row| {
            let os_raw: String = row.get(10)?;
            let remote_os = if os_raw == "windows" {
                RemoteOs::Windows
            } else {
                RemoteOs::Unix
            };
            Ok(SshProfileRecord {
                id: row.get(0)?,
                name: row.get(1)?,
                host: row.get(2)?,
                port: row.get::<_, i64>(3)? as u16,
                username: row.get(4)?,
                jump_host_id: row.get(5)?,
                easytier_network_id: row.get(6)?,
                credential_slot_id: row.get(7)?,
                hc_session: row.get(8)?,
                herdr_core_bin: row.get(9)?,
                remote_os,
                enabled: row.get::<_, i64>(11)? != 0,
                last_core_id: row.get(12)?,
                created_ms: row.get::<_, i64>(13)? as u64,
                updated_ms: row.get::<_, i64>(14)? as u64,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    // ---- SSH Credential Metadata (strictly non-secret) ----

    pub fn upsert_credential_meta(&self, record: &SshCredentialMetaRecord) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        let principals_json = serde_json::to_string(&record.cert_principals)?;
        conn.execute(
            "INSERT INTO ssh_credential_meta (
               slot_id, label, algorithm, fingerprint_sha256, public_key_openssh,
               cert_key_id, cert_principals_json, cert_valid_after, cert_valid_before,
               cert_ca_fingerprint, created_ms
             ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
             ON CONFLICT(slot_id) DO UPDATE SET
               label = excluded.label,
               algorithm = excluded.algorithm,
               fingerprint_sha256 = excluded.fingerprint_sha256,
               public_key_openssh = excluded.public_key_openssh,
               cert_key_id = excluded.cert_key_id,
               cert_principals_json = excluded.cert_principals_json,
               cert_valid_after = excluded.cert_valid_after,
               cert_valid_before = excluded.cert_valid_before,
               cert_ca_fingerprint = excluded.cert_ca_fingerprint;",
            params![
                record.slot_id,
                record.label,
                record.algorithm,
                record.fingerprint_sha256,
                record.public_key_openssh,
                record.cert_key_id,
                principals_json,
                record.cert_valid_after.map(|v| v as i64),
                record.cert_valid_before.map(|v| v as i64),
                record.cert_ca_fingerprint,
                record.created_ms as i64,
            ],
        )?;
        Ok(())
    }

    pub fn delete_credential_meta(&self, slot_id: &str) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let rows = conn.execute(
            "DELETE FROM ssh_credential_meta WHERE slot_id = ?1;",
            params![slot_id],
        )?;
        Ok(rows > 0)
    }

    pub fn list_credential_meta(&self) -> Result<Vec<SshCredentialMetaRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT slot_id, label, algorithm, fingerprint_sha256, public_key_openssh,
                    cert_key_id, cert_principals_json, cert_valid_after, cert_valid_before,
                    cert_ca_fingerprint, created_ms
             FROM ssh_credential_meta ORDER BY label ASC, slot_id ASC;",
        )?;
        let rows = stmt.query_map([], |row| {
            let principals_raw: String = row.get(6)?;
            let cert_principals =
                serde_json::from_str::<Vec<String>>(&principals_raw).unwrap_or_default();
            Ok(SshCredentialMetaRecord {
                slot_id: row.get(0)?,
                label: row.get(1)?,
                algorithm: row.get(2)?,
                fingerprint_sha256: row.get(3)?,
                public_key_openssh: row.get(4)?,
                cert_key_id: row.get(5)?,
                cert_principals,
                cert_valid_after: row.get::<_, Option<i64>>(7)?.map(|v| v as u64),
                cert_valid_before: row.get::<_, Option<i64>>(8)?.map(|v| v as u64),
                cert_ca_fingerprint: row.get(9)?,
                created_ms: row.get::<_, i64>(10)? as u64,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    // ---- Known Hosts ----

    pub fn add_known_host_line(&self, line: &str, now_ms: u64) -> Result<(), CoreError> {
        let trimmed = line.trim();
        if trimmed.is_empty() {
            return Ok(());
        }
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "INSERT OR IGNORE INTO known_hosts (entry_line, created_ms) VALUES (?1, ?2);",
            params![trimmed, now_ms as i64],
        )?;
        Ok(())
    }

    pub fn list_known_host_lines(&self) -> Result<Vec<String>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("SELECT entry_line FROM known_hosts ORDER BY id ASC;")?;
        let rows = stmt.query_map([], |row| row.get::<_, String>(0))?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    pub fn delete_known_host_line(&self, line: &str) -> Result<bool, CoreError> {
        let conn = self.conn.lock().unwrap();
        let rows = conn.execute(
            "DELETE FROM known_hosts WHERE entry_line = ?1;",
            params![line.trim()],
        )?;
        Ok(rows > 0)
    }

    pub fn load_known_hosts_store(&self) -> Result<KnownHostsStore, CoreError> {
        let text = self.list_known_host_lines()?.join("\n");
        if text.trim().is_empty() {
            return Ok(KnownHostsStore::new());
        }
        Ok(KnownHostsStore::parse(&text)?)
    }

    pub fn save_known_hosts_store(
        &self,
        store: &KnownHostsStore,
        now_ms: u64,
    ) -> Result<(), CoreError> {
        let text = store.to_openssh_text();
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        tx.execute("DELETE FROM known_hosts;", [])?;
        for line in text.lines() {
            let trimmed = line.trim();
            if !trimmed.is_empty() {
                tx.execute(
                    "INSERT OR IGNORE INTO known_hosts (entry_line, created_ms) VALUES (?1, ?2);",
                    params![trimmed, now_ms as i64],
                )?;
            }
        }
        tx.commit()?;
        Ok(())
    }

    // ---- Client View ----

    pub fn save_client_view(&self, view: &ClientViewRecord) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        let settled_json = serde_json::to_string(&view.settled_tabs)?;
        conn.execute(
            "INSERT INTO client_view (
               singleton, active_machine_id, active_space_id, active_tab_id, active_pane_id,
               inbox_sort_mode, idle_collapsed, settled_tabs_json, recent_json, updated_ms
             ) VALUES (1, ?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)
             ON CONFLICT(singleton) DO UPDATE SET
               active_machine_id = excluded.active_machine_id,
               active_space_id = excluded.active_space_id,
               active_tab_id = excluded.active_tab_id,
               active_pane_id = excluded.active_pane_id,
               inbox_sort_mode = excluded.inbox_sort_mode,
               idle_collapsed = excluded.idle_collapsed,
               settled_tabs_json = excluded.settled_tabs_json,
               recent_json = excluded.recent_json,
               updated_ms = excluded.updated_ms;",
            params![
                view.active_machine_id,
                view.active_space_id,
                view.active_tab_id,
                view.active_pane_id,
                view.inbox_sort_mode.as_str(),
                i64::from(view.idle_collapsed),
                settled_json,
                view.recent_json,
                view.updated_ms as i64,
            ],
        )?;
        Ok(())
    }

    pub fn load_client_view(&self) -> Result<ClientViewRecord, CoreError> {
        let conn = self.conn.lock().unwrap();
        let record = conn
            .query_row(
                "SELECT active_machine_id, active_space_id, active_tab_id, active_pane_id,
                        inbox_sort_mode, idle_collapsed, settled_tabs_json, recent_json, updated_ms
                 FROM client_view WHERE singleton = 1;",
                [],
                |row| {
                    let sort_raw: String = row.get(4)?;
                    let settled_raw: String = row.get(6)?;
                    let settled_tabs =
                        serde_json::from_str::<BTreeMap<String, u64>>(&settled_raw)
                            .unwrap_or_default();
                    Ok(ClientViewRecord {
                        active_machine_id: row.get(0)?,
                        active_space_id: row.get(1)?,
                        active_tab_id: row.get(2)?,
                        active_pane_id: row.get(3)?,
                        inbox_sort_mode: InboxSortMode::parse(&sort_raw),
                        idle_collapsed: row.get::<_, i64>(5)? != 0,
                        settled_tabs,
                        recent_json: row.get(7)?,
                        updated_ms: row.get::<_, i64>(8)? as u64,
                    })
                },
            )
            .optional()?;
        Ok(record.unwrap_or_else(|| ClientViewRecord {
            recent_json: "[]".into(),
            ..Default::default()
        }))
    }

    // ---- Compose Drafts ----

    pub fn save_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        text: &str,
        now_ms: u64,
    ) -> Result<(), CoreError> {
        if text.is_empty() {
            return self.delete_compose_draft(machine_id, terminal_addr);
        }
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "INSERT INTO compose_drafts (machine_id, terminal_addr, text, updated_ms)
             VALUES (?1, ?2, ?3, ?4)
             ON CONFLICT(machine_id, terminal_addr) DO UPDATE SET
               text = excluded.text,
               updated_ms = excluded.updated_ms;",
            params![machine_id, terminal_addr, text, now_ms as i64],
        )?;
        Ok(())
    }

    pub fn load_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<Option<String>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let text = conn
            .query_row(
                "SELECT text FROM compose_drafts WHERE machine_id = ?1 AND terminal_addr = ?2;",
                params![machine_id, terminal_addr],
                |row| row.get::<_, String>(0),
            )
            .optional()?;
        Ok(text)
    }

    pub fn delete_compose_draft(
        &self,
        machine_id: &str,
        terminal_addr: &str,
    ) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "DELETE FROM compose_drafts WHERE machine_id = ?1 AND terminal_addr = ?2;",
            params![machine_id, terminal_addr],
        )?;
        Ok(())
    }

    // ---- Cached Known Agents (60s TTL) ----

    pub fn save_cached_known_agents(
        &self,
        machine_id: &str,
        agents_json: &str,
        fetched_ms: u64,
    ) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "INSERT INTO cached_known_agents (machine_id, agents_json, fetched_ms)
             VALUES (?1, ?2, ?3)
             ON CONFLICT(machine_id) DO UPDATE SET
               agents_json = excluded.agents_json,
               fetched_ms = excluded.fetched_ms;",
            params![machine_id, agents_json, fetched_ms as i64],
        )?;
        Ok(())
    }

    pub fn load_cached_known_agents(
        &self,
        machine_id: &str,
        now_ms: u64,
    ) -> Result<Option<CachedKnownAgentsRecord>, CoreError> {
        let conn = self.conn.lock().unwrap();
        let row = conn
            .query_row(
                "SELECT agents_json, fetched_ms FROM cached_known_agents WHERE machine_id = ?1;",
                params![machine_id],
                |row| Ok((row.get::<_, String>(0)?, row.get::<_, i64>(1)? as u64)),
            )
            .optional()?;
        Ok(row.map(|(agents_json, fetched_ms)| CachedKnownAgentsRecord {
            machine_id: machine_id.to_owned(),
            agents_json,
            fetched_ms,
            is_stale: now_ms.saturating_sub(fetched_ms) >= KNOWN_AGENTS_TTL_MS,
        }))
    }

    // ---- Preferences ----

    pub fn save_preferences(
        &self,
        prefs: &UserPreferences,
        now_ms: u64,
    ) -> Result<(), CoreError> {
        let conn = self.conn.lock().unwrap();
        let json = serde_json::to_string(prefs)?;
        conn.execute(
            "INSERT INTO preferences (singleton, json, updated_ms)
             VALUES (1, ?1, ?2)
             ON CONFLICT(singleton) DO UPDATE SET
               json = excluded.json,
               updated_ms = excluded.updated_ms;",
            params![json, now_ms as i64],
        )?;
        Ok(())
    }

    pub fn load_preferences(&self) -> Result<UserPreferences, CoreError> {
        let conn = self.conn.lock().unwrap();
        let raw: Option<String> = conn
            .query_row(
                "SELECT json FROM preferences WHERE singleton = 1;",
                [],
                |row| row.get(0),
            )
            .optional()?;
        match raw {
            Some(text) => Ok(serde_json::from_str(&text)?),
            None => Ok(UserPreferences::default()),
        }
    }

    // ---- Non-Secret JSON Export / Import ----

    /// Exports non-secret configuration as pretty JSON (strictly excluding private keys/tokens).
    pub fn export_config_json(&self) -> Result<String, CoreError> {
        let payload = ExportedConfig {
            format_version: 1,
            jump_hosts: self.list_jump_hosts()?,
            easytier_networks: self.list_easytier_networks()?,
            ssh_profiles: self.list_ssh_profiles()?,
            credential_meta: self.list_credential_meta()?,
            known_hosts: self.list_known_host_lines()?,
            preferences: self.load_preferences()?,
        };
        Ok(serde_json::to_string_pretty(&payload)?)
    }

    /// Imports non-secret configuration atomically, enforcing referential integrity.
    pub fn import_config_json(&self, json_text: &str, now_ms: u64) -> Result<(), CoreError> {
        // Parse strictly into typed ExportedConfig so any extra secret fields are dropped.
        let cfg: ExportedConfig = serde_json::from_str(json_text)?;
        if cfg.format_version == 0 || cfg.format_version > 1 {
            return Err(CoreError::InvalidConfig(format!(
                "unsupported config export format version {}",
                cfg.format_version
            )));
        }

        let jump_ids: HashSet<&str> = cfg.jump_hosts.iter().map(|j| j.id.as_str()).collect();
        let easytier_ids: HashSet<&str> = cfg
            .easytier_networks
            .iter()
            .map(|n| n.id.as_str())
            .collect();
        for profile in &cfg.ssh_profiles {
            if let Some(jump_id) = profile.jump_host_id.as_deref()
                && !jump_ids.contains(jump_id)
            {
                return Err(CoreError::InvalidConfig(format!(
                    "ssh profile '{}' references missing jump host '{jump_id}'",
                    profile.id
                )));
            }
            if let Some(net_id) = profile.easytier_network_id.as_deref()
                && !easytier_ids.contains(net_id)
            {
                return Err(CoreError::InvalidConfig(format!(
                    "ssh profile '{}' references missing EasyTier network '{net_id}'",
                    profile.id
                )));
            }
        }

        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;

        for meta in &cfg.credential_meta {
            let principals_json = serde_json::to_string(&meta.cert_principals)?;
            tx.execute(
                "INSERT INTO ssh_credential_meta (
                   slot_id, label, algorithm, fingerprint_sha256, public_key_openssh,
                   cert_key_id, cert_principals_json, cert_valid_after, cert_valid_before,
                   cert_ca_fingerprint, created_ms
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
                 ON CONFLICT(slot_id) DO UPDATE SET
                   label = excluded.label,
                   algorithm = excluded.algorithm,
                   fingerprint_sha256 = excluded.fingerprint_sha256,
                   public_key_openssh = excluded.public_key_openssh,
                   cert_key_id = excluded.cert_key_id,
                   cert_principals_json = excluded.cert_principals_json,
                   cert_valid_after = excluded.cert_valid_after,
                   cert_valid_before = excluded.cert_valid_before,
                   cert_ca_fingerprint = excluded.cert_ca_fingerprint;",
                params![
                    meta.slot_id,
                    meta.label,
                    meta.algorithm,
                    meta.fingerprint_sha256,
                    meta.public_key_openssh,
                    meta.cert_key_id,
                    principals_json,
                    meta.cert_valid_after.map(|v| v as i64),
                    meta.cert_valid_before.map(|v| v as i64),
                    meta.cert_ca_fingerprint,
                    meta.created_ms as i64,
                ],
            )?;
        }

        for jump in &cfg.jump_hosts {
            tx.execute(
                "INSERT INTO jump_hosts (id, name, host, port, username, credential_slot_id, created_ms, updated_ms)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
                 ON CONFLICT(id) DO UPDATE SET
                   name = excluded.name,
                   host = excluded.host,
                   port = excluded.port,
                   username = excluded.username,
                   credential_slot_id = excluded.credential_slot_id,
                   updated_ms = excluded.updated_ms;",
                params![
                    jump.id,
                    jump.name,
                    jump.host,
                    i64::from(jump.port),
                    jump.username,
                    jump.credential_slot_id,
                    jump.created_ms as i64,
                    now_ms as i64,
                ],
            )?;
        }

        for net in &cfg.easytier_networks {
            let peers_json = serde_json::to_string(&net.peers)?;
            let stun_servers_json = serde_json::to_string(&net.stun_servers)?;
            tx.execute(
                "INSERT INTO easytier_networks (
                   id, name, network_name, secret_slot_id, peers_json, ipv4,
                   encryption_algorithm, disable_p2p, stun_servers_json, created_ms, updated_ms
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11)
                 ON CONFLICT(id) DO UPDATE SET
                   name = excluded.name,
                   network_name = excluded.network_name,
                   secret_slot_id = excluded.secret_slot_id,
                   peers_json = excluded.peers_json,
                   ipv4 = excluded.ipv4,
                   encryption_algorithm = excluded.encryption_algorithm,
                   disable_p2p = excluded.disable_p2p,
                   stun_servers_json = excluded.stun_servers_json,
                   updated_ms = excluded.updated_ms;",
                params![
                    net.id,
                    net.name,
                    net.network_name,
                    net.secret_slot_id,
                    peers_json,
                    net.ipv4,
                    net.encryption_algorithm,
                    i64::from(net.disable_p2p),
                    stun_servers_json,
                    net.created_ms as i64,
                    now_ms as i64,
                ],
            )?;
        }

        for profile in &cfg.ssh_profiles {
            let remote_os = match profile.remote_os {
                RemoteOs::Unix => "unix",
                RemoteOs::Windows => "windows",
            };
            tx.execute(
                "INSERT INTO ssh_profiles (
                   id, name, host, port, username, jump_host_id, easytier_network_id, credential_slot_id,
                   hc_session, herdr_core_bin, remote_os, enabled, last_core_id, created_ms, updated_ms
                 ) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15)
                 ON CONFLICT(id) DO UPDATE SET
                   name = excluded.name,
                   host = excluded.host,
                   port = excluded.port,
                   username = excluded.username,
                   jump_host_id = excluded.jump_host_id,
                   easytier_network_id = excluded.easytier_network_id,
                   credential_slot_id = excluded.credential_slot_id,
                   hc_session = excluded.hc_session,
                   herdr_core_bin = excluded.herdr_core_bin,
                   remote_os = excluded.remote_os,
                   enabled = excluded.enabled,
                   last_core_id = excluded.last_core_id,
                   updated_ms = excluded.updated_ms;",
                params![
                    profile.id,
                    profile.name,
                    profile.host,
                    i64::from(profile.port),
                    profile.username,
                    profile.jump_host_id,
                    profile.easytier_network_id,
                    profile.credential_slot_id,
                    profile.hc_session,
                    profile.herdr_core_bin,
                    remote_os,
                    i64::from(profile.enabled),
                    profile.last_core_id,
                    profile.created_ms as i64,
                    now_ms as i64,
                ],
            )?;
        }

        for line in &cfg.known_hosts {
            let trimmed = line.trim();
            if !trimmed.is_empty() {
                tx.execute(
                    "INSERT OR IGNORE INTO known_hosts (entry_line, created_ms) VALUES (?1, ?2);",
                    params![trimmed, now_ms as i64],
                )?;
            }
        }

        let prefs_json = serde_json::to_string(&cfg.preferences)?;
        tx.execute(
            "INSERT INTO preferences (singleton, json, updated_ms)
             VALUES (1, ?1, ?2)
             ON CONFLICT(singleton) DO UPDATE SET
               json = excluded.json,
               updated_ms = excluded.updated_ms;",
            params![prefs_json, now_ms as i64],
        )?;

        tx.commit()?;
        Ok(())
    }
}

fn apply_migrations(conn: &Connection) -> Result<(), CoreError> {
    conn.execute_batch(
        "CREATE TABLE IF NOT EXISTS schema_migrations (
           version INTEGER PRIMARY KEY,
           applied_at INTEGER NOT NULL
         );",
    )?;

    let current: u32 = conn.query_row(
        "SELECT COALESCE(MAX(version), 0) FROM schema_migrations;",
        [],
        |r| r.get(0),
    )?;

    if current < 1 {
        conn.execute_batch(
            "BEGIN;
             CREATE TABLE IF NOT EXISTS jump_hosts (
               id TEXT PRIMARY KEY,
               name TEXT NOT NULL,
               host TEXT NOT NULL,
               port INTEGER NOT NULL DEFAULT 22,
               username TEXT NOT NULL,
               credential_slot_id TEXT,
               created_ms INTEGER NOT NULL,
               updated_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS ssh_profiles (
               id TEXT PRIMARY KEY,
               name TEXT NOT NULL,
               host TEXT NOT NULL,
               port INTEGER NOT NULL DEFAULT 22,
               username TEXT NOT NULL,
               jump_host_id TEXT REFERENCES jump_hosts(id) ON DELETE SET NULL,
               credential_slot_id TEXT,
               hc_session TEXT,
               herdr_core_bin TEXT,
               remote_os TEXT NOT NULL DEFAULT 'unix',
               enabled INTEGER NOT NULL DEFAULT 1,
               last_core_id TEXT,
               created_ms INTEGER NOT NULL,
               updated_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS ssh_credential_meta (
               slot_id TEXT PRIMARY KEY,
               label TEXT NOT NULL,
               algorithm TEXT NOT NULL,
               fingerprint_sha256 TEXT NOT NULL,
               public_key_openssh TEXT NOT NULL,
               cert_key_id TEXT,
               cert_principals_json TEXT NOT NULL DEFAULT '[]',
               cert_valid_after INTEGER,
               cert_valid_before INTEGER,
               cert_ca_fingerprint TEXT,
               created_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS known_hosts (
               id INTEGER PRIMARY KEY AUTOINCREMENT,
               entry_line TEXT NOT NULL UNIQUE,
               created_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS client_view (
               singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
               active_machine_id TEXT,
               active_space_id TEXT,
               active_tab_id TEXT,
               active_pane_id TEXT,
               inbox_sort_mode TEXT NOT NULL DEFAULT 'priority',
               idle_collapsed INTEGER NOT NULL DEFAULT 0,
               settled_tabs_json TEXT NOT NULL DEFAULT '{}',
               recent_json TEXT NOT NULL DEFAULT '[]',
               updated_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS compose_drafts (
               machine_id TEXT NOT NULL,
               terminal_addr TEXT NOT NULL,
               text TEXT NOT NULL,
               updated_ms INTEGER NOT NULL,
               PRIMARY KEY (machine_id, terminal_addr)
             );

             CREATE TABLE IF NOT EXISTS cached_known_agents (
               machine_id TEXT PRIMARY KEY,
               agents_json TEXT NOT NULL,
               fetched_ms INTEGER NOT NULL
             );

             CREATE TABLE IF NOT EXISTS preferences (
               singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
               json TEXT NOT NULL,
               updated_ms INTEGER NOT NULL
             );

             INSERT INTO schema_migrations (version, applied_at) VALUES (1, strftime('%s','now') * 1000);
             COMMIT;",
        )?;
    }

    if current < 2 {
        conn.execute_batch(
            "BEGIN;
             CREATE TABLE IF NOT EXISTS easytier_networks (
               id TEXT PRIMARY KEY,
               name TEXT NOT NULL,
               network_name TEXT NOT NULL,
               secret_slot_id TEXT,
               peers_json TEXT NOT NULL DEFAULT '[]',
               ipv4 TEXT,
               encryption_algorithm TEXT NOT NULL DEFAULT 'aes-gcm',
               disable_p2p INTEGER NOT NULL DEFAULT 0,
               created_ms INTEGER NOT NULL,
               updated_ms INTEGER NOT NULL
             );

             ALTER TABLE ssh_profiles
               ADD COLUMN easytier_network_id TEXT REFERENCES easytier_networks(id) ON DELETE SET NULL;

             INSERT INTO schema_migrations (version, applied_at) VALUES (2, strftime('%s','now') * 1000);
             COMMIT;",
        )?;
    }

    if current < 3 {
        conn.execute_batch(
            "BEGIN;
             ALTER TABLE easytier_networks
               ADD COLUMN stun_servers_json TEXT NOT NULL DEFAULT '[]';

             INSERT INTO schema_migrations (version, applied_at) VALUES (3, strftime('%s','now') * 1000);
             COMMIT;",
        )?;
    }

    debug_assert_eq!(CURRENT_SCHEMA_VERSION, 3);
    Ok(())
}

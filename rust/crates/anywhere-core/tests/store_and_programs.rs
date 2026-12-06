use anywhere_core::clock::{Clock, FakeClock};
use anywhere_core::programs::{
    agent_display_name, build_powershell_agent_probe_argv, build_unix_agent_probe_argv,
    parse_installed_probe_output, resolve_program, startable_agents,
};
use anywhere_core::store::{
    AgentLaunchArg, ClientViewRecord, InboxSortMode, JumpHostRecord, KNOWN_AGENTS_TTL_MS,
    LocalStore, SshCredentialMetaRecord, SshProfileRecord, ThemePreset, UserPreferences,
    VoiceEngine,
};
use anywhere_ssh::RemoteOs;
use std::collections::BTreeMap;

#[test]
fn fake_clock_advances_deterministically() {
    let clock = FakeClock::new(10_000);
    assert_eq!(clock.now_ms(), 10_000);
    assert_eq!(clock.now_unix_secs(), 10);
    clock.advance_ms(2_500);
    assert_eq!(clock.now_ms(), 12_500);
    assert_eq!(clock.now_unix_secs(), 12);
}

#[test]
fn programs_resolves_agents_shells_interpreters_and_probe_scripts() {
    assert_eq!(resolve_program(Some("claude-code"), &[]).key, "claude");
    assert_eq!(resolve_program(Some("codex"), &[]).key, "codex");
    assert_eq!(resolve_program(None, &["agent".into()]).key, "cursor");
    assert_eq!(resolve_program(None, &["/bin/zsh".into()]).key, "shell");
    assert_eq!(
        resolve_program(
            None,
            &[
                "/bin/zsh".into(),
                "-lic".into(),
                "\"$@\"; exec \"$0\" -li".into(),
                "/bin/zsh".into(),
                "pi".into(),
            ]
        )
        .key,
        "pi"
    );
    assert_eq!(
        resolve_program(None, &["uv".into(), "run".into(), "pytest".into()]).key,
        "pytest"
    );
    assert_eq!(agent_display_name("claude-code"), "Claude Code");
    assert_eq!(agent_display_name("unknown-custom"), "unknown-custom");

    let startable = startable_agents();
    assert_eq!(startable[0].key, "claude");
    assert_eq!(startable[1].key, "codex");
    assert_eq!(startable[2].key, "pi");

    let cmds = vec!["pi".to_owned(), "codex".to_owned(), "missing".to_owned()];
    let unix_argv = build_unix_agent_probe_argv(&cmds);
    assert_eq!(unix_argv[0], "sh");
    assert_eq!(&unix_argv[4..], cmds.as_slice());

    let ps_argv = build_powershell_agent_probe_argv(&cmds);
    assert_eq!(ps_argv[0], "-NoLogo");
    assert!(ps_argv[2].contains("'pi','codex','missing'"));

    let found = parse_installed_probe_output(
        &cmds,
        0,
        "greeting\nherdr-has:pi\nherdr-has:codex\n\nherdr-check-complete\n",
        "",
    )
    .unwrap();
    assert_eq!(found, vec!["pi", "codex"]);

    // Missing completion marker must error instead of falsely reporting zero agents.
    assert!(parse_installed_probe_output(&cmds, 0, "herdr-has:pi\n", "").is_err());
    assert!(parse_installed_probe_output(&cmds, 1, "herdr-check-complete\n", "boom").is_err());
}

#[test]
fn sqlite_wal_store_migrations_crud_drafts_cache_and_non_secret_export_import() {
    let dir = std::env::temp_dir().join(format!(
        "aw-store-test-{}-{}",
        std::process::id(),
        1
    ));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let db_path = dir.join("state.db");

    let store = LocalStore::open(&db_path).unwrap();
    assert_eq!(store.journal_mode().unwrap().to_ascii_lowercase(), "wal");
    assert!(store.foreign_keys_enabled().unwrap());
    assert!(store.schema_version().unwrap() >= 1);

    // Jump host & credential metadata (zero private key bytes stored).
    let cred = SshCredentialMetaRecord {
        slot_id: "cred-1".into(),
        label: "Work Ed25519 + CA".into(),
        algorithm: "ssh-ed25519".into(),
        fingerprint_sha256: "SHA256:abcdef123456".into(),
        public_key_openssh: "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITest user@host".into(),
        cert_key_id: Some("alice-2026".into()),
        cert_principals: vec!["alice".into(), "deploy".into()],
        cert_valid_after: Some(1_700_000_000),
        cert_valid_before: Some(1_800_000_000),
        cert_ca_fingerprint: Some("SHA256:cafingerprint".into()),
        created_ms: 100,
    };
    store.upsert_credential_meta(&cred).unwrap();
    assert_eq!(store.list_credential_meta().unwrap(), vec![cred.clone()]);

    let jump = JumpHostRecord {
        id: "jump-prod".into(),
        name: "Prod Jump".into(),
        host: "jump.example.com".into(),
        port: 2222,
        username: "ops".into(),
        credential_slot_id: Some("cred-1".into()),
        created_ms: 100,
        updated_ms: 100,
    };
    store.upsert_jump_host(&jump).unwrap();

    let profile = SshProfileRecord {
        id: "box-1".into(),
        name: "Studio".into(),
        host: "10.0.0.12".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: Some("jump-prod".into()),
        easytier_network_id: None,
        credential_slot_id: Some("cred-1".into()),
        hc_session: Some("work".into()),
        herdr_core_bin: None,
        remote_os: RemoteOs::Unix,
        enabled: true,
        last_core_id: Some("core-studio-1".into()),
        created_ms: 100,
        updated_ms: 100,
    };
    store.upsert_ssh_profile(&profile).unwrap();
    assert_eq!(store.list_ssh_profiles().unwrap(), vec![profile.clone()]);

    // Known hosts persistence round-trip.
    let kp = anywhere_ssh::generate_keypair(anywhere_ssh::KeyAlgorithm::Ed25519, "kh-test", None)
        .unwrap();
    let kh_line = format!("jump.example.com {}", kp.public_key_openssh);
    store.add_known_host_line(&kh_line, 100).unwrap();
    store.add_known_host_line(&kh_line, 101).unwrap(); // idempotent
    assert_eq!(store.list_known_host_lines().unwrap(), vec![kh_line.clone()]);

    // Client view persistence.
    let view = ClientViewRecord {
        active_machine_id: Some("box-1".into()),
        active_space_id: Some("box-1/s1".into()),
        active_tab_id: Some("box-1/tb1".into()),
        active_pane_id: Some("box-1/p1".into()),
        inbox_sort_mode: InboxSortMode::GroupedBySpace,
        idle_collapsed: true,
        settled_tabs: BTreeMap::from([("box-1/tb2".into(), 5_000)]),
        recent_json: "[]".into(),
        updated_ms: 200,
    };
    store.save_client_view(&view).unwrap();
    assert_eq!(store.load_client_view().unwrap(), view);

    // Compose drafts keyed by (machine_id, terminal_addr).
    store.save_compose_draft("box-1", "t7", "Please fix retry jitter", 300).unwrap();
    store.save_compose_draft("box-1", "t8", "Run cargo test", 301).unwrap();
    assert_eq!(
        store.load_compose_draft("box-1", "t7").unwrap().as_deref(),
        Some("Please fix retry jitter")
    );
    store.delete_compose_draft("box-1", "t7").unwrap();
    assert_eq!(store.load_compose_draft("box-1", "t7").unwrap(), None);

    // Cached known agents with 60s TTL check.
    store
        .save_cached_known_agents("box-1", r#"[{"key":"pi","installed":true}]"#, 1_000)
        .unwrap();
    let fresh = store
        .load_cached_known_agents("box-1", 1_000 + KNOWN_AGENTS_TTL_MS - 1)
        .unwrap()
        .unwrap();
    assert!(!fresh.is_stale);
    let stale = store
        .load_cached_known_agents("box-1", 1_000 + KNOWN_AGENTS_TTL_MS + 1)
        .unwrap()
        .unwrap();
    assert!(stale.is_stale);

    // Preferences round-trip.
    let prefs = UserPreferences {
        theme_preset: ThemePreset::Paper,
        ghostty_scheme: "TokyoNight".into(),
        font_family: "JetBrains Mono".into(),
        font_size: 13.5,
        ligatures: true,
        high_contrast: true,
        scroll_speed: 1.25,
        agent_launch_args: vec![AgentLaunchArg {
            key: "claude".into(),
            args: "--dangerously-skip-permissions --verbose".into(),
        }],
        alert_sound_enabled: true,
        alert_muted: false,
        voice_engine: VoiceEngine::OfflineWhisper,
        voice_offline_wifi_only: true,
        default_worktree_dir: "~/.herdr/worktrees".into(),
        demo_mode: false,
        locale: "zh".into(),
    };
    store.save_preferences(&prefs, 400).unwrap();
    assert_eq!(store.load_preferences().unwrap(), prefs);

    // Export config JSON must exclude any secret fields and preserve referential integrity on import.
    let exported = store.export_config_json().unwrap();
    assert!(!exported.contains("private_key"));
    assert!(!exported.contains("passphrase"));
    assert!(!exported.contains("secret"));

    // Import into a clean database verifies full round-trip + referential integrity.
    let store2 = LocalStore::open_in_memory().unwrap();
    store2.import_config_json(&exported, 500).unwrap();
    assert_eq!(store2.list_jump_hosts().unwrap().len(), 1);
    assert_eq!(store2.list_ssh_profiles().unwrap().len(), 1);
    assert_eq!(store2.list_credential_meta().unwrap().len(), 1);
    assert_eq!(store2.list_known_host_lines().unwrap(), vec![kh_line.to_owned()]);
    assert_eq!(store2.load_preferences().unwrap(), prefs);

    // Broken jump_host_id reference must be rejected by import_config_json.
    let broken = exported.replace("\"jump-prod\"", "\"missing-jump\"");
    let store3 = LocalStore::open_in_memory().unwrap();
    // Only replace jump_host_id in ssh_profiles while keeping jump_hosts empty.
    let mut val: serde_json::Value = serde_json::from_str(&exported).unwrap();
    val["jump_hosts"] = serde_json::json!([]);
    assert!(store3.import_config_json(&val.to_string(), 600).is_err());
    let _ = broken;

    drop(store);
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn preferences_default_to_system_theme_and_system_locale() {
    let prefs = UserPreferences::default();
    assert_eq!(prefs.theme_preset, ThemePreset::System);
    assert_eq!(prefs.locale, "");
}

#[test]
fn retired_dark_presets_load_as_graphite_and_missing_locale_follows_system() {
    for retired in ["ink", "moss"] {
        let json = format!(r#"{{"theme_preset":"{retired}"}}"#);
        let prefs: UserPreferences = serde_json::from_str(&json).unwrap();
        assert_eq!(prefs.theme_preset, ThemePreset::Graphite);
        assert_eq!(prefs.locale, "");
    }
    let prefs: UserPreferences =
        serde_json::from_str(r#"{"theme_preset":"paper","locale":"zh"}"#).unwrap();
    assert_eq!(prefs.theme_preset, ThemePreset::Paper);
    assert_eq!(prefs.locale, "zh");
}

#[test]
fn easytier_networks_crud_fk_migration_and_export_integrity() {
    use anywhere_core::EasyTierNetworkRecord;
    use rusqlite::Connection;

    // 1. Verify v1 -> v2 schema migration preserves existing profiles with easytier_network_id = None.
    let dir = std::env::temp_dir().join(format!(
        "anywhere-store-v1-mig-{}",
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    std::fs::create_dir_all(&dir).unwrap();
    let db_path = dir.join("v1.sqlite");
    {
        let conn = Connection::open(&db_path).unwrap();
        conn.execute_batch(
            "CREATE TABLE schema_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
             INSERT INTO schema_meta (key, value) VALUES ('schema_version', '1');
             CREATE TABLE jump_hosts (
                 id TEXT PRIMARY KEY, name TEXT NOT NULL, host TEXT NOT NULL,
                 port INTEGER NOT NULL, username TEXT NOT NULL, credential_slot_id TEXT,
                 created_ms INTEGER NOT NULL, updated_ms INTEGER NOT NULL
             );
             CREATE TABLE ssh_profiles (
                 id TEXT PRIMARY KEY, name TEXT NOT NULL, host TEXT NOT NULL,
                 port INTEGER NOT NULL, username TEXT NOT NULL,
                 jump_host_id TEXT REFERENCES jump_hosts(id) ON DELETE SET NULL,
                 credential_slot_id TEXT, hc_session TEXT, herdr_core_bin TEXT,
                 remote_os TEXT NOT NULL, enabled INTEGER NOT NULL DEFAULT 1,
                 last_core_id TEXT, created_ms INTEGER NOT NULL, updated_ms INTEGER NOT NULL
             );
             INSERT INTO ssh_profiles
             (id, name, host, port, username, remote_os, enabled, created_ms, updated_ms)
             VALUES ('p-old', 'Legacy', '10.0.0.5', 22, 'dev', 'unix', 1, 10, 10);",
        )
        .unwrap();
    }
    let store = LocalStore::open(&db_path).unwrap();
    let profiles = store.list_ssh_profiles().unwrap();
    assert_eq!(profiles.len(), 1);
    assert_eq!(profiles[0].id, "p-old");
    assert_eq!(profiles[0].easytier_network_id, None);

    // 2. CRUD + binding to ssh_profiles + export/import referential integrity.
    let net = EasyTierNetworkRecord {
        id: "et-home".into(),
        name: "Home Mesh".into(),
        network_name: "home-lab".into(),
        secret_slot_id: Some("slot-et-1".into()),
        peers: vec!["tcp://198.51.100.10:11010".into()],
        ipv4: Some("10.144.144.2/24".into()),
        encryption_algorithm: "aes-gcm".into(),
        disable_p2p: false,
        stun_servers: vec!["stun.example.com:3478".into()],
        created_ms: 100,
        updated_ms: 100,
    };
    store.upsert_easytier_network(&net).unwrap();
    assert_eq!(store.get_easytier_network("et-home").unwrap(), Some(net.clone()));
    assert_eq!(store.list_easytier_networks().unwrap(), vec![net.clone()]);

    let mut bound_profile = profiles[0].clone();
    bound_profile.easytier_network_id = Some("et-home".into());
    store.upsert_ssh_profile(&bound_profile).unwrap();
    assert_eq!(
        store.list_ssh_profiles().unwrap()[0].easytier_network_id.as_deref(),
        Some("et-home")
    );

    let exported = store.export_config_json().unwrap();
    assert!(exported.contains("home-lab"));
    assert!(exported.contains("slot-et-1"));

    let store2 = LocalStore::open_in_memory().unwrap();
    store2.import_config_json(&exported, 500).unwrap();
    let mut expected_imported = net.clone();
    expected_imported.updated_ms = 500;
    assert_eq!(store2.list_easytier_networks().unwrap(), vec![expected_imported]);
    assert_eq!(
        store2.list_ssh_profiles().unwrap()[0].easytier_network_id.as_deref(),
        Some("et-home")
    );

    // Dangling easytier_network_id must be rejected by import_config_json.
    let mut val: serde_json::Value = serde_json::from_str(&exported).unwrap();
    val["easytier_networks"] = serde_json::json!([]);
    let store3 = LocalStore::open_in_memory().unwrap();
    assert!(store3.import_config_json(&val.to_string(), 600).is_err());

    // Deleting the EasyTier network clears ssh_profiles.easytier_network_id (ON DELETE SET NULL).
    assert!(store.delete_easytier_network("et-home").unwrap());
    assert!(store.list_easytier_networks().unwrap().is_empty());
    assert!(store.list_ssh_profiles().unwrap()[0].easytier_network_id.is_none());

    drop(store);
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn default_agent_launch_args_bypass_permission_prompts_for_the_known_agents() {
    let defaults = UserPreferences::default();
    let args_of = |key: &str| {
        defaults
            .agent_launch_args
            .iter()
            .find(|a| a.key == key)
            .map(|a| a.args.as_str())
            .unwrap_or("")
    };

    assert_eq!(args_of("claude"), "--dangerously-skip-permissions");
    assert_eq!(
        args_of("codex"),
        "--dangerously-bypass-approvals-and-sandbox"
    );
    assert_eq!(args_of("antigravity"), "--dangerously-skip-permissions");
    assert_eq!(args_of("pi"), "");

    // Preferences saved before this field existed still load with the defaults.
    let legacy = serde_json::json!({
        "theme_preset": "paper",
        "ghostty_scheme": "Default",
        "font_family": "JetBrains Mono",
        "font_size": 13.0,
        "ligatures": true,
        "high_contrast": false,
        "scroll_speed": 1.0,
        "alert_sound_enabled": true,
        "alert_muted": false,
        "voice_engine": "system",
        "voice_offline_wifi_only": true,
        "default_worktree_dir": "~/.herdr/worktrees",
        "demo_mode": false,
        "locale": ""
    });
    let decoded: UserPreferences = serde_json::from_value(legacy).unwrap();
    assert_eq!(decoded.agent_launch_args.len(), 3);
    assert!(
        decoded
            .agent_launch_args
            .iter()
            .any(|a| a.key == "codex" && a.args.contains("dangerously-bypass"))
    );
}

#[test]
fn import_config_json_rejects_invalid_known_hosts_and_easytier_networks() {
    let base = LocalStore::open_in_memory().unwrap();
    let exported = base.export_config_json().unwrap();

    // Malformed known_hosts line is rejected directly at LocalStore seam.
    let mut bad_kh: serde_json::Value = serde_json::from_str(&exported).unwrap();
    bad_kh["known_hosts"] = serde_json::json!(["not-a-valid-known-host-line"]);
    let target1 = LocalStore::open_in_memory().unwrap();
    assert!(
        target1.import_config_json(&bad_kh.to_string(), 100).is_err(),
        "invalid known_hosts entry must be rejected"
    );

    // Disallowed EasyTier peer scheme / cipher is rejected directly at LocalStore seam.
    let mut bad_et: serde_json::Value = serde_json::from_str(&exported).unwrap();
    bad_et["easytier_networks"] = serde_json::json!([{
        "id": "et-bad",
        "name": "Bad",
        "network_name": "bad-net",
        "secret_slot_id": null,
        "peers": ["http://example.com:80"],
        "ipv4": null,
        "encryption_algorithm": "aes-gcm",
        "disable_p2p": false,
        "stun_servers": [],
        "created_ms": 1,
        "updated_ms": 1
    }]);
    let target2 = LocalStore::open_in_memory().unwrap();
    assert!(
        target2.import_config_json(&bad_et.to_string(), 100).is_err(),
        "invalid EasyTier network must be rejected"
    );
}

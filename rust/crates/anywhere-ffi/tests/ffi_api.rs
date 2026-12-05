use anywhere_core::DEMO_MACHINE_ID;
use anywhere_ffi::api;
use anywhere_ffi::types::*;

#[tokio::test]
async fn ffi_api_end_to_end_demo_commands_terminal_remote_ops_and_persistence() {
    assert_eq!(api::vt_library_version(), "1.0.2");

    // 1. Initialize in-memory core and verify clean initial snapshot.
    let initial = api::init_core(":memory:".into()).await.unwrap();
    assert!(!initial.demo_mode);
    assert_eq!(initial.lifecycle.kind, FfiLifecycleKind::ForegroundActive);

    // 2. Enable Demo Mode and verify dual Inbox projections + spaces + machines.
    let demo = api::enable_demo_mode().await.unwrap();
    assert!(demo.demo_mode);
    assert!(demo.spaces.len() >= 3);
    assert!(demo.inbox.needs_you_count >= 1);
    assert!(demo.inbox_priority.sort_mode == FfiInboxSortMode::Priority);
    assert!(demo.inbox_by_space.sort_mode == FfiInboxSortMode::GroupedBySpace);

    // 3. Inbox sort, idle collapse, pinned, seen/unread, agent next/prev.
    api::set_inbox_sort(FfiInboxSortMode::GroupedBySpace)
        .await
        .unwrap();
    api::set_idle_collapsed(true).await.unwrap();
    let after_sort = api::get_snapshot().await.unwrap();
    assert_eq!(after_sort.inbox.sort_mode, FfiInboxSortMode::GroupedBySpace);
    assert!(after_sort.idle_collapsed);

    let q_t1 = format!("{DEMO_MACHINE_ID}/t1");
    api::toggle_pinned(q_t1.clone(), true).await.unwrap();
    assert!(
        api::get_snapshot()
            .await
            .unwrap()
            .inbox
            .pinned
            .iter()
            .any(|i| i.qualified_terminal == q_t1)
    );
    api::mark_seen(q_t1.clone()).await.unwrap();
    api::mark_unread(q_t1.clone()).await.unwrap();
    assert!(api::agent_next().await.unwrap().is_some());
    assert!(api::agent_prev().await.unwrap().is_some());

    // 4. Terminal attach, mode switch, resize, direct key, paste, scroll, search, select, thumbnails, detach.
    let frame = api::attach_terminal(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        FfiAttachMode::Observer,
        48,
        22,
    )
    .await
    .unwrap();
    assert!(!frame.is_thumbnail);
    assert!(frame.delta.cols >= 80);

    let fit = api::set_terminal_mode(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        FfiAttachMode::FitPhone,
        64,
        24,
    )
    .await
    .unwrap();
    assert_eq!(fit.cols, 64);

    let resized = api::resize_terminal(DEMO_MACHINE_ID.into(), "t1".into(), 72, 26, 9, 18)
        .await
        .unwrap();
    assert_eq!(resized.cols, 72);

    let key_bytes = api::send_terminal_key_event(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        FfiKeyInput {
            action: FfiKeyAction::Press,
            key: "enter".into(),
            mods_bits: 0,
            consumed_mods_bits: 0,
            composing: false,
            text: None,
            unshifted_codepoint: 0,
        },
    )
    .await
    .unwrap();
    assert!(!key_bytes.is_empty());

    let pasted = api::paste_terminal_text(DEMO_MACHINE_ID.into(), "t1".into(), "echo ok".into())
        .await
        .unwrap();
    assert!(!pasted.is_empty());

    let put = api::paste_terminal_image(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        "shot.png".into(),
        vec![0x89, 0x50, 0x4E, 0x47],
        false,
    )
    .await
    .unwrap();
    assert_eq!(put.bytes, 4);

    let _scroll = api::scroll_terminal(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        FfiScrollCommand {
            kind: FfiScrollKind::Bottom,
            value: 0,
        },
    )
    .await
    .unwrap();

    let search = api::search_terminal(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        Some("retry".into()),
    )
    .await
    .unwrap();
    assert_eq!(search.query.as_deref(), Some("retry"));
    let _step = api::search_next(DEMO_MACHINE_ID.into(), "t1".into())
        .await
        .unwrap();
    let _step_prev = api::search_prev(DEMO_MACHINE_ID.into(), "t1".into())
        .await
        .unwrap();

    let selected = api::select_terminal(
        DEMO_MACHINE_ID.into(),
        "t1".into(),
        FfiSelectionCommand {
            kind: FfiSelectionKind::All,
            start_col: 0,
            start_row: 0,
            end_col: 0,
            end_row: 0,
            rectangle: false,
            adjust: None,
        },
    )
    .await
    .unwrap();
    assert!(selected.is_some());
    assert_eq!(
        api::select_terminal(
            DEMO_MACHINE_ID.into(),
            "t1".into(),
            FfiSelectionCommand {
                kind: FfiSelectionKind::Copy,
                start_col: 0,
                start_row: 0,
                end_col: 0,
                end_row: 0,
                rectangle: false,
                adjust: None,
            },
        )
        .await
        .unwrap(),
        selected
    );

    let _hit = api::hit_test_terminal_link(DEMO_MACHINE_ID.into(), "t1".into(), 0, 0)
        .await
        .unwrap();
    let _anim = api::tick_kitty_animations(1_000).await.unwrap();

    let thumbs = api::attach_overview_thumbnails(
        DEMO_MACHINE_ID.into(),
        vec!["t2".into(), "t3".into()],
        40,
        12,
    )
    .await
    .unwrap();
    assert_eq!(thumbs.len(), 2);
    assert!(thumbs.iter().all(|f| f.is_thumbnail));
    api::clear_overview_thumbnails().await.unwrap();
    assert!(
        api::detach_terminal(DEMO_MACHINE_ID.into(), "t1".into())
            .await
            .unwrap()
    );

    // 5. Compose draft, send_terminal_text, send_terminal_keys, interrupt.
    api::save_compose_draft(DEMO_MACHINE_ID.into(), "t1".into(), "1".into())
        .await
        .unwrap();
    assert_eq!(
        api::get_compose_draft(DEMO_MACHINE_ID.into(), "t1".into())
            .await
            .unwrap()
            .as_deref(),
        Some("1")
    );
    api::send_terminal_text(DEMO_MACHINE_ID.into(), "t1".into(), "1".into(), true)
        .await
        .unwrap();
    assert_eq!(
        api::get_compose_draft(DEMO_MACHINE_ID.into(), "t1".into())
            .await
            .unwrap(),
        None
    );
    api::send_terminal_keys(DEMO_MACHINE_ID.into(), "t1".into(), vec!["escape".into()])
        .await
        .unwrap();
    api::interrupt_terminal(DEMO_MACHINE_ID.into(), "t1".into(), None)
        .await
        .unwrap();

    // 6. Remote ops (Files, Changes, Diff, Commit, Worktrees, Known Agents, New Menu).
    let dir = api::list_remote_directory(
        Some("op-dir".into()),
        DEMO_MACHINE_ID.into(),
        "/home/demo/lumen-api".into(),
        String::new(),
        0,
    )
    .await
    .unwrap();
    assert!(!dir.entries.is_empty());

    let preview = api::preview_remote_file(
        None,
        DEMO_MACHINE_ID.into(),
        "/home/demo/lumen-api/src/retry.py".into(),
    )
    .await
    .unwrap();
    assert!(preview.content.unwrap().contains("RetryPolicy"));

    let status = api::get_repo_status(None, DEMO_MACHINE_ID.into(), "/home/demo/lumen-api".into())
        .await
        .unwrap();
    assert_eq!(status.branch.as_deref(), Some("main"));

    let diff = api::get_file_diff(
        None,
        DEMO_MACHINE_ID.into(),
        status.root.clone(),
        "src/retry.py".into(),
        false,
        true,
    )
    .await
    .unwrap();
    assert!(!diff.lines.is_empty());

    let commit = api::git_commit_all(None, DEMO_MACHINE_ID.into(), status.root, "feat: test".into())
        .await
        .unwrap();
    assert!(!commit.summary.is_empty());

    let wts = api::list_worktrees(None, DEMO_MACHINE_ID.into(), "/home/demo/lumen-api".into())
        .await
        .unwrap();
    assert!(!wts.is_empty());

    let agents = api::get_known_agents_and_templates(None, DEMO_MACHINE_ID.into(), false)
        .await
        .unwrap();
    assert!(agents.agents.iter().any(|a| a.key == "pi" && a.installed));
    assert!(!api::cancel_remote_op("non-existent".into()).await.unwrap());

    // 7. Spaces, Tabs, Panes, Sub-agents, Reopen Recent.
    let space_id = format!("{DEMO_MACHINE_ID}/s-lumen");
    api::space_recolor(
        space_id.clone(),
        FfiSpaceColor {
            preset: FfiSpaceColorPreset::Amber,
            custom_hex: None,
        },
        Some("🚀".into()),
    )
    .await
    .unwrap();
    let new_tab = api::tab_create(space_id.clone(), "extra".into(), vec!["sh".into()])
        .await
        .unwrap();
    api::tab_rename(new_tab.clone(), "renamed".into())
        .await
        .unwrap();
    api::tab_move(new_tab.clone(), 1).await.unwrap();
    assert!(api::toggle_settled(new_tab.clone()).await.unwrap());
    assert!(api::toggle_settled(new_tab.clone()).await.unwrap());
    api::tab_close(new_tab).await.unwrap();
    let reopened = api::reopen_recent().await.unwrap();
    assert_eq!(reopened.tab_name, "renamed");

    let q_sub = format!("{DEMO_MACHINE_ID}/t4");
    api::sub_agent_peek(q_sub.clone()).await.unwrap();
    assert_eq!(
        api::get_snapshot()
            .await
            .unwrap()
            .peeking_terminal
            .as_deref(),
        Some(q_sub.as_str())
    );
    api::sub_agent_clear_peek().await.unwrap();
    let kept_pane = api::sub_agent_keep(q_sub.clone(), FfiKeepPlacement::SplitRight)
        .await
        .unwrap();
    assert!(!kept_pane.is_empty());
    api::pane_rename(kept_pane.clone(), "worker".into())
        .await
        .unwrap();
    assert!(api::sub_agent_park(q_sub).await.unwrap());

    // 8. SSH CRUD, keypair generation, ssh_config parsing, non-secret config export/import.
    let kp = api::generate_ssh_keypair(FfiKeyAlgorithm::Ed25519, "phone@anywhere".into(), None)
        .await
        .unwrap();
    assert!(kp.public_key_openssh.starts_with("ssh-ed25519 "));
    assert!(!kp.private_key_pem.is_empty());

    api::upsert_jump_host(FfiJumpHostRecord {
        id: "jh-1".into(),
        name: "Bastion".into(),
        host: "jump.example.com".into(),
        port: 22,
        username: "ops".into(),
        credential_slot_id: Some("slot-1".into()),
        created_ms: 100,
        updated_ms: 100,
    })
    .await
    .unwrap();
    api::upsert_easytier_network(FfiEasyTierNetworkRecord {
        id: "et-1".into(),
        name: "Home Mesh".into(),
        network_name: "home-mesh".into(),
        secret_slot_id: Some("slot-et-1".into()),
        peers: vec!["tcp://198.51.100.10:11010".into()],
        ipv4: None,
        encryption_algorithm: "aes-gcm".into(),
        disable_p2p: false,
        stun_servers: Vec::new(),
        created_ms: 100,
        updated_ms: 100,
    })
    .await
    .unwrap();
    assert_eq!(api::list_easytier_networks().await.unwrap().len(), 1);
    assert!(
        api::upsert_easytier_network(FfiEasyTierNetworkRecord {
            id: "et-bad".into(),
            name: "Bad".into(),
            network_name: "bad".into(),
            secret_slot_id: None,
            peers: vec!["wg://1.2.3.4:11010".into()],
            ipv4: None,
            encryption_algorithm: "aes-gcm".into(),
            disable_p2p: false,
            stun_servers: Vec::new(),
            created_ms: 100,
            updated_ms: 100,
        })
        .await
        .is_err()
    );
    let redacted_creds = FfiConnectCredentials {
        target: FfiCredentialInput {
            kind: FfiCredentialKind::Interactive,
            private_key_pem: None,
            passphrase: None,
            certificate_openssh: None,
            password: None,
        },
        jump_host: None,
        easytier_network_secret: Some("super-secret-easytier-key".into()),
    };
    let dbg_str = format!("{redacted_creds:?}");
    assert!(!dbg_str.contains("super-secret-easytier-key"));
    assert!(dbg_str.contains("has_easytier_secret: true"));

    api::upsert_ssh_profile(FfiSshProfileRecord {
        id: "box-1".into(),
        name: "Workstation".into(),
        host: "10.0.0.10".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: Some("jh-1".into()),
        easytier_network_id: Some("et-1".into()),
        credential_slot_id: Some("slot-1".into()),
        hc_session: None,
        herdr_core_bin: None,
        remote_os: FfiRemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 100,
        updated_ms: 100,
    })
    .await
    .unwrap();
    api::upsert_credential_meta(FfiSshCredentialMetaRecord {
        slot_id: "slot-1".into(),
        label: "Phone Ed25519".into(),
        algorithm: "ssh-ed25519".into(),
        fingerprint_sha256: kp.fingerprint_sha256.clone(),
        public_key_openssh: kp.public_key_openssh.clone(),
        cert_key_id: None,
        cert_principals: Vec::new(),
        cert_valid_after: None,
        cert_valid_before: None,
        cert_ca_fingerprint: None,
        created_ms: 100,
    })
    .await
    .unwrap();

    assert_eq!(api::list_jump_hosts().await.unwrap().len(), 1);
    assert_eq!(api::list_ssh_profiles().await.unwrap().len(), 1);
    assert_eq!(api::list_credential_meta().await.unwrap().len(), 1);

    let exported = api::export_config_json().await.unwrap();
    assert!(!exported.contains("PRIVATE KEY"));
    assert!(exported.contains("jump.example.com"));
    api::import_config_json(exported).await.unwrap();

    let parsed = api::parse_ssh_config_text(
        "Host jump\n  HostName jump.internal\n  User ops\n\nHost dev\n  HostName 10.0.0.9\n  User alice\n  ProxyJump jump\n"
            .into(),
    )
    .await
    .unwrap();
    assert_eq!(parsed.jump_hosts.len(), 1);
    assert_eq!(parsed.profiles.len(), 2);

    // 9. Lifecycle transitions & clean shutdown.
    api::app_lifecycle_changed(FfiLifecycleInput::BackgroundGrace)
        .await
        .unwrap();
    assert_eq!(
        api::get_snapshot().await.unwrap().lifecycle.kind,
        FfiLifecycleKind::BackgroundGrace
    );
    api::app_lifecycle_changed(FfiLifecycleInput::ForegroundActive)
        .await
        .unwrap();
    assert_eq!(
        api::get_snapshot().await.unwrap().lifecycle.kind,
        FfiLifecycleKind::ForegroundActive
    );
    api::network_connectivity_changed(false).await.unwrap();
    api::network_connectivity_changed(true).await.unwrap();
    api::tick_lifecycle().await.unwrap();

    let after_disable = api::disable_demo_mode().await.unwrap();
    assert!(!after_disable.demo_mode);
    api::shutdown_core().await.unwrap();
}

#[tokio::test]
async fn ffi_dto_conversions_and_certificate_validation_round_trip() {
    let custom_color = FfiSpaceColor {
        preset: FfiSpaceColorPreset::Custom,
        custom_hex: Some("#336699".into()),
    };
    let core_color: anywhere_core::SpaceColor = custom_color.clone().into();
    let back_color: FfiSpaceColor = core_color.into();
    assert_eq!(back_color, custom_color);

    assert_eq!(parse_key_code("enter"), anywhere_vt::KeyCode::Enter);
    assert_eq!(parse_key_code("arrow_up"), anywhere_vt::KeyCode::ArrowUp);
    assert_eq!(parse_key_code("raw:42"), anywhere_vt::KeyCode::Raw(42));

    let bad_theme = FfiTerminalTheme {
        foreground: FfiRgb { r: 255, g: 255, b: 255 },
        background: FfiRgb { r: 0, g: 0, b: 0 },
        cursor: None,
        palette: Some(vec![FfiRgb { r: 0, g: 0, b: 0 }]),
    };
    let err = anywhere_vt::TerminalTheme::try_from(bad_theme).unwrap_err();
    assert_eq!(err.code, "invalid_argument");

    let cert_err = api::inspect_ssh_certificate("not-a-valid-cert".into(), Some(1_700_000_000))
        .await
        .unwrap_err();
    assert!(cert_err.code.starts_with("ssh_"));
}

#[test]
fn saved_password_input_becomes_a_password_credential_and_never_prints() {
    let input = FfiCredentialInput {
        kind: FfiCredentialKind::Password,
        private_key_pem: None,
        passphrase: None,
        certificate_openssh: None,
        password: Some("hunter2".into()),
    };
    assert!(!format!("{input:?}").contains("hunter2"));
    match anywhere_ssh::SshCredential::from(input) {
        anywhere_ssh::SshCredential::Password { password } => {
            assert_eq!(password.expose(), "hunter2");
        }
        other => panic!("expected a password credential, got {other:?}"),
    }

    let empty = FfiCredentialInput {
        kind: FfiCredentialKind::Password,
        private_key_pem: None,
        passphrase: None,
        certificate_openssh: None,
        password: Some(String::new()),
    };
    assert!(matches!(
        anywhere_ssh::SshCredential::from(empty),
        anywhere_ssh::SshCredential::Interactive
    ));
}

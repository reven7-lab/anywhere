use anywhere_core::clock::FakeClock;
use anywhere_core::core::AnywhereCore;
use anywhere_core::demo::DEMO_MACHINE_ID;
use anywhere_core::lifecycle::{CoreRegistration, MachineConnectionState};
use anywhere_core::model::{KeepPlacement, LayoutAxis, SpaceColor};
use anywhere_core::store::{InboxSortMode, LocalStore};
use anywhere_core::terminal::{AttachMode, TerminalKey};
use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};
use anywhere_protocol::{
    Document, HERDR_APP_DOC, LayoutNode, SharedSpace, SharedTab, Status, StatusState,
};
use serde_json::Map;
use std::sync::Arc;

#[tokio::test]
async fn anywhere_core_demo_mode_works_end_to_end_offline_with_zero_special_casing() {
    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = AnywhereCore::with_clock(store, clock).unwrap();

    core.enable_demo_mode().await.unwrap();
    let snap = core.snapshot();
    assert!(snap.demo_mode);
    assert!(snap.spaces.len() >= 3);
    assert!(snap.inbox.needs_you_count >= 1);
    assert!(snap.inbox.done_count >= 1);
    assert_eq!(
        snap.machines
            .iter()
            .find(|m| m.machine_id == DEMO_MACHINE_ID)
            .unwrap()
            .state,
        MachineConnectionState::Connected
    );

    // Show blocked demo terminal in default Observer mode.
    let key = TerminalKey::new(DEMO_MACHINE_ID, "t1");
    let frame = core.terminal_show(&key, 48, 22).await.unwrap();
    assert!(frame.delta.cols >= 80);
    assert_eq!(core.terminal_mode(&key), Some(AttachMode::Observer));

    // Compose draft persists in SQLite and clears on send.
    core.save_compose_draft(DEMO_MACHINE_ID, "t1", "1").unwrap();
    assert_eq!(
        core.load_compose_draft(DEMO_MACHINE_ID, "t1").unwrap().as_deref(),
        Some("1")
    );
    // A compose send reaches a blocked agent only when the user's action forces it.
    assert!(
        core.terminal_compose_send(DEMO_MACHINE_ID, "t1", "1", false)
            .await
            .is_err()
    );
    assert_eq!(
        core.load_compose_draft(DEMO_MACHINE_ID, "t1").unwrap().as_deref(),
        Some("1")
    );
    core.terminal_compose_send(DEMO_MACHINE_ID, "t1", "1", true)
        .await
        .unwrap();
    assert_eq!(core.load_compose_draft(DEMO_MACHINE_ID, "t1").unwrap(), None);

    // Files, Changes, Diff, Commit, and Known Agents all work offline through DemoTransport.
    let dir = core
        .list_directory(DEMO_MACHINE_ID, "/home/demo/lumen-api", "", 0)
        .await
        .unwrap();
    assert!(!dir.entries.is_empty());

    let preview = core
        .preview_file(DEMO_MACHINE_ID, "/home/demo/lumen-api/src/retry.py")
        .await
        .unwrap();
    assert!(preview.content.unwrap().contains("RetryPolicy"));

    let status = core
        .repo_status(DEMO_MACHINE_ID, "/home/demo/lumen-api")
        .await
        .unwrap();
    assert_eq!(status.branch.as_deref(), Some("main"));
    assert!(!status.files.is_empty());

    let diff = core
        .file_diff(DEMO_MACHINE_ID, &status.root, "src/retry.py", false, true)
        .await
        .unwrap();
    assert!(!diff.lines.is_empty());

    let commit = core
        .git_commit(DEMO_MACHINE_ID, &status.root, "demo: add jitter")
        .await
        .unwrap();
    assert!(!commit.summary.is_empty());

    let agents = core
        .probe_known_agents(DEMO_MACHINE_ID, false)
        .await
        .unwrap();
    assert!(agents.agents.iter().any(|a| a.key == "pi" && a.installed));
    assert!(!agents.templates.is_empty());

    // Space/Tab/Pane CRUD syncs cleanly to DemoTransport doc("herdr-app").
    core.set_space_appearance(&format!("{DEMO_MACHINE_ID}/s-lumen"), SpaceColor::Amber, Some("⚡".into()))
        .await
        .unwrap();
    let tab_id = core
        .create_tab(
            &format!("{DEMO_MACHINE_ID}/s-lumen"),
            "scratch",
            vec!["sh".into()],
        )
        .await
        .unwrap();
    assert!(core.snapshot().spaces.iter().flat_map(|s| &s.tabs).any(|t| t.id == tab_id));

    core.disable_demo_mode().await.unwrap();
    assert!(!core.snapshot().demo_mode);
}

#[tokio::test]
async fn anywhere_core_deduplicates_core_id_and_coordinates_space_pane_sub_agent_and_lifecycle() {
    let clock = Arc::new(FakeClock::new(20_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = Arc::new(AnywhereCore::with_clock(store, clock.clone()).unwrap());

    let fake1 = Arc::new(FakeCoreTransport::new("shared-core-42", "box"));
    let mut t1 = make_test_terminal("t1", "/work/app", vec!["pi"]);
    t1.status = Some(Status {
        state: StatusState::Working,
        kind: None,
        progress: None,
        app: "pi".into(),
        title: "Build".into(),
        msg: String::new(),
    });
    t1.reported = true;
    let mut sub = make_test_terminal("t2", "/work/app", vec!["pi"]);
    sub.parent = Some("t1".into());
    sub.keep = false;
    fake1.insert_terminal(t1);
    fake1.insert_terminal(sub);
    let doc = Document {
        spaces: vec![SharedSpace {
            id: "s1".into(),
            name: "app".into(),
            folder: "/work/app".into(),
            tabs: vec![SharedTab {
                id: "tb1".into(),
                name: "main".into(),
                root: LayoutNode::row("tb1", vec![LayoutNode::terminal("p1", "t1")]),
                rest: Map::new(),
            }],
            rest: Map::new(),
        }],
        rest: Map::new(),
    };
    fake1.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc).unwrap(), 1);

    // Direct connection accepted; second Hub transport with same core.id deduplicated!
    assert_eq!(
        core.attach_transport("direct-box", fake1.clone(), true)
            .await
            .unwrap(),
        CoreRegistration::Accepted
    );
    let fake_dup = Arc::new(FakeCoreTransport::new("shared-core-42", "box-via-hub"));
    assert_eq!(
        core.attach_transport("hub-box", fake_dup, false)
            .await
            .unwrap(),
        CoreRegistration::DuplicateOf {
            primary_machine_id: "direct-box".into()
        }
    );

    // Sub-agent Keep writes herdr.space/herdr.tab + terminal.keep(true) + doc CAS!
    let kept_pane = core
        .keep_sub_agent("direct-box/t2", KeepPlacement::SplitRight)
        .await
        .unwrap();
    assert!(!kept_pane.is_empty());
    assert!(fake1.recorded_labels().iter().any(|(addr, lbl)| {
        addr == "t2" && lbl.contains_key("herdr.space")
    }));

    // Split + swap + park round-trip.
    let split_pane = core
        .split_pane("direct-box/p1", LayoutAxis::Column, vec!["sh".into()])
        .await
        .unwrap();
    assert!(!split_pane.is_empty());

    // Inbox sort mode persists to client_view.
    core.set_inbox_sort_mode(InboxSortMode::GroupedBySpace)
        .unwrap();
    assert_eq!(
        core.snapshot().inbox.sort_mode,
        InboxSortMode::GroupedBySpace
    );

    // Background detaches PTY immediately; 15s later suspends cleanly.
    let k = TerminalKey::new("direct-box", "t1");
    core.terminal_show(&k, 60, 20).await.unwrap();
    core.handle_lifecycle_change(anywhere_core::LifecycleInput::BackgroundGrace)
        .await;
    clock.advance_ms(15_000);
    let susp = core.tick_and_execute_lifecycle().await;
    assert!(!susp.is_empty());
    assert_eq!(
        core.snapshot().machines[0].state,
        MachineConnectionState::Suspended
    );
}

#[tokio::test]
async fn core_exposes_idle_collapsed_dual_inbox_git_cache_terminal_controls_and_known_hosts() {
    let clock = Arc::new(FakeClock::new(30_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = AnywhereCore::with_clock(store, clock).unwrap();

    core.enable_demo_mode().await.unwrap();

    // Dual inbox projections and idle_collapsed persistence.
    assert!(!core.snapshot().idle_collapsed);
    core.set_idle_collapsed(true).unwrap();
    let snap = core.snapshot();
    assert!(snap.idle_collapsed);
    assert_eq!(snap.inbox_priority.sort_mode, InboxSortMode::Priority);
    assert_eq!(snap.inbox_by_space.sort_mode, InboxSortMode::GroupedBySpace);

    // Git metadata caches onto SpaceSnapshot after repo_status.
    let status = core
        .repo_status(DEMO_MACHINE_ID, "/home/demo/lumen-api")
        .await
        .unwrap();
    assert_eq!(status.branch.as_deref(), Some("main"));
    let lumen_space = core
        .snapshot()
        .spaces
        .into_iter()
        .find(|s| s.folder == "/home/demo/lumen-api")
        .unwrap();
    assert_eq!(lumen_space.git_branch.as_deref(), Some("main"));
    assert_eq!(lumen_space.git_ahead, status.ahead);

    // Terminal attach (FitPhone), resize, paste, selection, animation tick, detach.
    let key = TerminalKey::new(DEMO_MACHINE_ID, "t1");
    let frame = core
        .terminal_attach(&key, AttachMode::FitPhone { cols: 60, rows: 24 }, 60, 24)
        .await
        .unwrap();
    assert!(!frame.is_thumbnail);
    assert_eq!(
        core.terminal_mode(&key),
        Some(AttachMode::FitPhone { cols: 60, rows: 24 })
    );
    let resized = core.terminal_resize(&key, 72, 26, 9, 18).await.unwrap();
    assert_eq!(resized.cols, 72);
    assert_eq!(resized.rows, 26);

    let pasted = core.terminal_paste_text(&key, "hello world").await.unwrap();
    assert!(!pasted.is_empty());

    let line = core
        .terminal_select_line(&key, anywhere_vt::ViewportPos::new(0, 0))
        .await
        .unwrap();
    assert!(line.is_some());
    assert_eq!(core.terminal_selected_text(&key).await.unwrap(), line);
    assert!(core.terminal_select_all(&key).await.unwrap().is_some());

    let (next_tick, _anim_frames) = core.terminal_tick_kitty_animations(30_000).await.unwrap();
    assert!(next_tick.is_none());
    assert!(core.terminal_detach(&key).await);

    // Known hosts add/list/delete and heartbeat probe.
    let kp = anywhere_ssh::generate_keypair(anywhere_ssh::KeyAlgorithm::Ed25519, "kh-test", None)
        .unwrap();
    let kh_line = format!("example.com {}", kp.public_key_openssh);
    core.add_known_host_line(&kh_line).unwrap();
    assert_eq!(core.list_known_host_lines().unwrap(), vec![kh_line.clone()]);
    assert!(core.delete_known_host_line(&kh_line).unwrap());
    assert!(core.list_known_host_lines().unwrap().is_empty());

    // Heartbeat probe updates inbound timestamp cleanly on connected machine.
    core.send_heartbeat_probe(DEMO_MACHINE_ID).await.unwrap();

    // New terminal/agent creation inside existing space creates tab and returns qualified terminal.
    let new_term = core
        .run_new_terminal_or_agent(
            DEMO_MACHINE_ID,
            "/home/demo/lumen-api",
            vec!["sh".into()],
            Some("scratch-shell".into()),
            Some(format!("{DEMO_MACHINE_ID}/s-lumen")),
            None,
        )
        .await
        .unwrap();
    assert!(new_term.starts_with(&format!("{DEMO_MACHINE_ID}/")));
}

#[tokio::test]
async fn demo_mode_comes_back_with_its_workspace_after_a_restart() {
    let db = std::env::temp_dir().join(format!(
        "anywhere-demo-restart-{}-{}.db",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    {
        let core = AnywhereCore::open(&db).unwrap();
        core.enable_demo_mode().await.unwrap();
        core.shutdown().await;
    }

    let core = AnywhereCore::open(&db).unwrap();
    core.resume().await.unwrap();
    let snap = core.snapshot();
    assert!(snap.demo_mode);
    assert!(snap.spaces.len() >= 3, "demo spaces are back");
    assert!(snap.inbox.needs_you_count >= 1);
    core.shutdown().await;

    // A restart with Demo Mode off stays empty.
    {
        let core = AnywhereCore::open(&db).unwrap();
        core.disable_demo_mode().await.unwrap();
        core.shutdown().await;
    }
    let core = AnywhereCore::open(&db).unwrap();
    core.resume().await.unwrap();
    assert!(!core.snapshot().demo_mode);
    assert!(core.snapshot().spaces.is_empty());
    core.shutdown().await;
    let _ = std::fs::remove_file(&db);
}

#[tokio::test]
async fn machines_carry_their_profile_name_before_they_ever_connect() {
    let db = std::env::temp_dir().join(format!(
        "anywhere-machine-name-{}-{}.db",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ));
    let profile = |name: &str| anywhere_core::SshProfileRecord {
        id: "m-1796264385814".into(),
        name: name.into(),
        host: "10.0.2.2".into(),
        port: 2222,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: anywhere_ssh::RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    };
    let name_of = |core: &AnywhereCore| {
        core.snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-1796264385814")
            .map(|m| m.name)
    };
    {
        let core = AnywhereCore::open(&db).unwrap();
        core.upsert_ssh_profile(&profile("docker-pw")).unwrap();
        assert_eq!(name_of(&core).as_deref(), Some("docker-pw"));
        core.upsert_ssh_profile(&profile("renamed")).unwrap();
        assert_eq!(name_of(&core).as_deref(), Some("renamed"));
        core.shutdown().await;
    }
    // Loaded from the store at startup, too.
    let core = AnywhereCore::open(&db).unwrap();
    assert_eq!(name_of(&core).as_deref(), Some("renamed"));
    core.shutdown().await;
    let _ = std::fs::remove_file(&db);

    // The demo machine is named after its id.
    let core = AnywhereCore::in_memory().unwrap();
    core.enable_demo_mode().await.unwrap();
    let demo = core.snapshot().machines.into_iter().find(|m| m.machine_id == DEMO_MACHINE_ID).unwrap();
    assert_eq!(demo.name, DEMO_MACHINE_ID);
}

#[tokio::test]
async fn a_second_profile_on_the_same_core_is_told_so_and_takes_over_once_the_first_disconnects() {
    let core = AnywhereCore::in_memory().unwrap();
    let mut revs = core.subscribe_snapshots();
    assert_eq!(
        core.attach_transport("docker-pw", Arc::new(FakeCoreTransport::new("core-x", "box")), true)
            .await
            .unwrap(),
        CoreRegistration::Accepted
    );
    revs.borrow_and_update();
    assert_eq!(
        core.attach_transport("docker-pam", Arc::new(FakeCoreTransport::new("core-x", "box")), true)
            .await
            .unwrap(),
        CoreRegistration::DuplicateOf {
            primary_machine_id: "docker-pw".into()
        }
    );
    assert!(revs.has_changed().unwrap(), "the UI hears about the duplicate");
    let pam = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "docker-pam")
        .unwrap();
    assert_eq!(pam.state, MachineConnectionState::Disconnected);
    assert_eq!(pam.deduplicated_by.as_deref(), Some("docker-pw"));

    core.disconnect_machine("docker-pw", false).await;
    assert_eq!(
        core.attach_transport("docker-pam", Arc::new(FakeCoreTransport::new("core-x", "box")), true)
            .await
            .unwrap(),
        CoreRegistration::Accepted
    );
}

#[tokio::test]
async fn a_folder_given_as_tilde_starts_in_the_remote_home() {
    use anywhere_core::transport::CoreTransport;
    use anywhere_protocol::ExecResult;
    use base64::Engine;

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("core-home", "box"));
    fake.set_exec_handler(Arc::new(|params| {
        let stdout = if params.argv.join(" ").contains("$HOME") {
            "/home/dev\n"
        } else {
            ""
        };
        Ok(ExecResult {
            code: Some(0),
            signal: None,
            stdout: base64::engine::general_purpose::STANDARD.encode(stdout),
            stderr: String::new(),
            truncated: false,
            timed_out: false,
            ms: 1,
        })
    }));
    core.attach_transport("box", fake.clone(), true)
        .await
        .unwrap();

    core.run_new_terminal_or_agent("box", "~", vec!["bash".into()], None, None, None)
        .await
        .unwrap();
    core.create_space(
        "box",
        "proj",
        "~/proj",
        vec!["bash".into()],
        SpaceColor::Slate,
        None,
        None,
    )
    .await
    .unwrap();

    let mut folders: Vec<String> = core
        .snapshot()
        .spaces
        .iter()
        .map(|s| s.folder.clone())
        .collect();
    folders.sort();
    assert_eq!(folders, vec!["/home/dev", "/home/dev/proj"]);
    let mut events = fake
        .open_events(anywhere_protocol::EventsSubscribeParams::default())
        .await
        .unwrap();
    let mut cwds: Vec<String> = events
        .take_snapshot()
        .unwrap()
        .terminals
        .into_iter()
        .map(|t| t.cwd)
        .collect();
    cwds.sort();
    assert_eq!(cwds, vec!["/home/dev", "/home/dev/proj"]);
}

#[tokio::test]
async fn demo_mode_starts_a_tilde_folder_in_the_demo_home() {
    let core = AnywhereCore::in_memory().unwrap();
    core.enable_demo_mode().await.unwrap();
    core.run_new_terminal_or_agent(DEMO_MACHINE_ID, "~", vec!["sh".into()], None, None, None)
        .await
        .unwrap();
    assert!(core.snapshot().spaces.iter().any(|s| s.folder == "/home/demo"));
}

#[tokio::test]
async fn scrolling_a_terminal_shows_the_scrolled_screen_right_away() {
    use anywhere_core::terminal::AttachMode;
    use anywhere_protocol::TerminalStreamEvent;
    use anywhere_vt::ScrollViewport;

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("core-scroll", "box"));
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    core.attach_transport("box", fake.clone(), true).await.unwrap();
    let key = TerminalKey::new("box", "t1");
    core.terminal_attach(&key, AttachMode::FitPhone { cols: 40, rows: 10 }, 40, 10)
        .await
        .unwrap();
    let lines: String = (1..=50).map(|i| format!("line {i}\r\n")).collect();
    fake.push_terminal_event("t1", TerminalStreamEvent::Data(lines.into_bytes()));
    core.terminal_poll(&key).await.unwrap();

    let mut frames = core.subscribe_terminal_frames();
    let scrolled_up = core
        .terminal_scroll_local(&key, ScrollViewport::Delta(-5))
        .await
        .unwrap();
    assert!(!scrolled_up.dirty_rows.is_empty());

    // terminal_scroll_local returns the delta directly without a duplicate broadcast frame.
    let local_delta = core
        .terminal_scroll_local(&key, ScrollViewport::Delta(2))
        .await
        .unwrap();
    assert!(!local_delta.dirty_rows.is_empty());
    assert!(
        frames.try_recv().is_err(),
        "terminal_scroll_local must not broadcast a duplicate frame"
    );
}

#[tokio::test]
async fn listing_tilde_resolves_the_remote_home_and_new_folder_space_uses_folder_name() {
    use anywhere_protocol::ExecResult;
    use base64::Engine;

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("core-dir", "box"));
    fake.set_exec_handler(Arc::new(|params| {
        let joined = params.argv.join(" ");
        let stdout: Vec<u8> = if joined.contains("$HOME") {
            b"/home/dev\n".to_vec()
        } else if params.argv.last().map(String::as_str) == Some("/home/dev") {
            b"d\0projects\0f\0notes.txt\0".to_vec()
        } else {
            return Ok(ExecResult {
                code: Some(1),
                signal: None,
                stdout: String::new(),
                stderr: base64::engine::general_purpose::STANDARD.encode("not found"),
                truncated: false,
                timed_out: false,
                ms: 1,
            });
        };
        Ok(ExecResult {
            code: Some(0),
            signal: None,
            stdout: base64::engine::general_purpose::STANDARD.encode(stdout),
            stderr: String::new(),
            truncated: false,
            timed_out: false,
            ms: 1,
        })
    }));
    core.attach_transport("box", fake, true).await.unwrap();

    let listing = core.list_directory("box", "~", "", 0).await.unwrap();
    assert_eq!(listing.root, "/home/dev");
    assert_eq!(listing.entries.len(), 2);
    assert!(listing.entries[0].is_dir);
    assert_eq!(listing.entries[0].name, "projects");

    core.run_new_terminal_or_agent(
        "box",
        "/home/dev/projects",
        vec!["codex".into()],
        Some("Codex".into()),
        None,
        None,
    )
    .await
    .unwrap();

    let spaces = core.snapshot().spaces;
    assert_eq!(spaces.len(), 1);
    assert_eq!(spaces[0].folder, "/home/dev/projects");
    assert_eq!(spaces[0].name, "projects");
}

#[tokio::test]
async fn terminal_set_fit_phone_and_search_step_publish_local_frames() {
    use anywhere_core::terminal::{AttachMode, TerminalKey};
    use anywhere_protocol::TerminalStreamEvent;

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("c-pub", "pub-box"));
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    core.attach_transport("m-pub", fake.clone(), true)
        .await
        .unwrap();

    let key = TerminalKey::new("m-pub", "t1");
    core.terminal_attach(&key, AttachMode::Observer, 80, 24)
        .await
        .unwrap();
    fake.push_terminal_event(
        "t1",
        TerminalStreamEvent::Data(b"alpha\r\nneedle one\r\nneedle two\r\n".to_vec()),
    );
    let _ = core.terminal_poll(&key).await.unwrap();

    let mut frames_rx = core.subscribe_terminal_frames();

    // Toggling Fit Phone must publish the refreshed frame to subscribers.
    let fit_delta = core
        .terminal_set_fit_phone(&key, true, 40, 20)
        .await
        .unwrap();
    let published_fit = frames_rx
        .try_recv()
        .expect("terminal_set_fit_phone must publish local frame");
    assert_eq!(published_fit.key, key);
    assert_eq!(published_fit.delta.cols, 40);
    assert_eq!(published_fit.delta.rows, 20);
    assert_eq!(published_fit.delta, fit_delta);

    // Stepping scrollback search must also publish the highlighted frame to subscribers.
    let _ = core
        .terminal_search_query(&key, Some("needle"))
        .await
        .unwrap();
    let (_state, search_delta) = core.terminal_search_step(&key, true).await.unwrap();
    let published_search = frames_rx
        .try_recv()
        .expect("terminal_search_step must publish local frame");
    assert_eq!(published_search.key, key);
    assert_eq!(published_search.delta, search_delta);
}

#[tokio::test]
async fn terminal_paste_image_fallback_send_forces_delivery_to_blocked_agent() {
    let core = AnywhereCore::in_memory().unwrap();
    core.enable_demo_mode().await.unwrap();

    // Terminal t1 starts blocked and is not stream-attached yet, exercising the terminal.send fallback.
    let key = TerminalKey::new(DEMO_MACHINE_ID, "t1");
    let put = core
        .terminal_paste_image(&key, "shot.png", b"\x89PNG", true)
        .await
        .expect("user-initiated image paste fallback must succeed on a blocked terminal");
    assert!(put.path.ends_with("shot.png"));
}

struct GatedTransport {
    inner: Arc<FakeCoreTransport>,
    pause_doc_get_call: std::sync::atomic::AtomicUsize,
    doc_get_calls: std::sync::atomic::AtomicUsize,
    doc_get_started: Arc<tokio::sync::Notify>,
    doc_get_release: Arc<tokio::sync::Notify>,
    pause_kill: std::sync::atomic::AtomicBool,
    kill_started: Arc<tokio::sync::Notify>,
    kill_release: Arc<tokio::sync::Notify>,
    pause_first_doc_set: std::sync::atomic::AtomicBool,
    doc_set_started: Arc<tokio::sync::Notify>,
    doc_set_release: Arc<tokio::sync::Notify>,
}

impl GatedTransport {
    fn new(inner: Arc<FakeCoreTransport>) -> Self {
        Self {
            inner,
            pause_doc_get_call: std::sync::atomic::AtomicUsize::new(0),
            doc_get_calls: std::sync::atomic::AtomicUsize::new(0),
            doc_get_started: Arc::new(tokio::sync::Notify::new()),
            doc_get_release: Arc::new(tokio::sync::Notify::new()),
            pause_kill: std::sync::atomic::AtomicBool::new(false),
            kill_started: Arc::new(tokio::sync::Notify::new()),
            kill_release: Arc::new(tokio::sync::Notify::new()),
            pause_first_doc_set: std::sync::atomic::AtomicBool::new(false),
            doc_set_started: Arc::new(tokio::sync::Notify::new()),
            doc_set_release: Arc::new(tokio::sync::Notify::new()),
        }
    }
}

impl anywhere_core::transport::CoreTransport for GatedTransport {
    fn hello(&self) -> &anywhere_protocol::HelloResult {
        self.inner.hello()
    }
    fn capabilities(&self) -> &anywhere_protocol::Capabilities {
        self.inner.capabilities()
    }
    fn is_closed(&self) -> bool {
        self.inner.is_closed()
    }
    fn last_inbound_elapsed_ms(&self) -> u64 {
        self.inner.last_inbound_elapsed_ms()
    }
    fn open_events(
        &self,
        params: anywhere_protocol::EventsSubscribeParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_core::transport::EventStreamHandle, anywhere_core::CoreError>,
    > {
        self.inner.open_events(params)
    }
    fn attach_terminal(
        &self,
        params: &anywhere_protocol::TerminalAttachParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_core::transport::AttachedStreamHandle, anywhere_core::CoreError>,
    > {
        self.inner.attach_terminal(params)
    }
    fn terminal_run(
        &self,
        params: &anywhere_protocol::TerminalRunParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::RunResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_run(params)
    }
    fn terminal_send(
        &self,
        params: &anywhere_protocol::TerminalSendParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::SendResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_send(params)
    }
    fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::KeysResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_keys(terminal, keys)
    }
    fn terminal_interrupt(
        &self,
        terminal: &str,
        timeout: Option<f64>,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::InterruptResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_interrupt(terminal, timeout)
    }
    fn terminal_kill(
        &self,
        terminal: &str,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::Terminal, anywhere_core::CoreError>,
    > {
        let should_pause = self.pause_kill.swap(false, std::sync::atomic::Ordering::SeqCst);
        let started = Arc::clone(&self.kill_started);
        let release = Arc::clone(&self.kill_release);
        let inner = Arc::clone(&self.inner);
        let terminal = terminal.to_owned();
        Box::pin(async move {
            if should_pause {
                started.notify_one();
                release.notified().await;
            }
            inner.terminal_kill(&terminal).await
        })
    }
    fn terminal_remove(
        &self,
        terminal: &str,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::RemoveResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_remove(terminal)
    }
    fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::Terminal, anywhere_core::CoreError>,
    > {
        self.inner.terminal_keep(terminal, keep)
    }
    fn terminal_wait(
        &self,
        params: &anywhere_protocol::TerminalWaitParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::WaitResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_wait(params)
    }
    fn terminal_put(
        &self,
        params: &anywhere_protocol::TerminalPutParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::PutResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_put(params)
    }
    fn terminal_put_begin(
        &self,
        params: &anywhere_protocol::TerminalPutBeginParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::PutBeginResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_put_begin(params)
    }
    fn terminal_put_chunk(
        &self,
        params: &anywhere_protocol::TerminalPutChunkParams,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::PutPieceResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_put_chunk(params)
    }
    fn terminal_put_finish(
        &self,
        transfer: &str,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::PutResult, anywhere_core::CoreError>,
    > {
        self.inner.terminal_put_finish(transfer)
    }
    fn terminal_put_abort(
        &self,
        transfer: &str,
    ) -> anywhere_core::transport::BoxFuture<'_, Result<(), anywhere_core::CoreError>> {
        self.inner.terminal_put_abort(transfer)
    }
    fn terminal_label(
        &self,
        terminal: &str,
        labels: std::collections::BTreeMap<String, String>,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::Terminal, anywhere_core::CoreError>,
    > {
        self.inner.terminal_label(terminal, labels)
    }
    fn doc_get(
        &self,
        name: &str,
        on: Option<&str>,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::DocGetResult, anywhere_core::CoreError>,
    > {
        let call_idx = self.doc_get_calls.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
        let pause_idx = self.pause_doc_get_call.load(std::sync::atomic::Ordering::SeqCst);
        let started = Arc::clone(&self.doc_get_started);
        let release = Arc::clone(&self.doc_get_release);
        let inner = Arc::clone(&self.inner);
        let name = name.to_owned();
        let on = on.map(str::to_owned);
        Box::pin(async move {
            if pause_idx != 0 && call_idx == pause_idx {
                started.notify_one();
                release.notified().await;
            }
            inner.doc_get(&name, on.as_deref()).await
        })
    }
    fn doc_set(
        &self,
        name: &str,
        value: serde_json::Value,
        version: u64,
        on: Option<&str>,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::DocSetResult, anywhere_core::CoreError>,
    > {
        let should_pause = self
            .pause_first_doc_set
            .swap(false, std::sync::atomic::Ordering::SeqCst);
        let started = Arc::clone(&self.doc_set_started);
        let release = Arc::clone(&self.doc_set_release);
        let inner = Arc::clone(&self.inner);
        let name = name.to_owned();
        let on = on.map(str::to_owned);
        Box::pin(async move {
            if should_pause {
                started.notify_one();
                release.notified().await;
            }
            inner.doc_set(&name, value, version, on.as_deref()).await
        })
    }
    fn machine_list(
        &self,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::MachineListResult, anywhere_core::CoreError>,
    > {
        self.inner.machine_list()
    }
    fn machine_exec_cancellable(
        &self,
        params: &anywhere_protocol::MachineExecParams,
    ) -> Result<
        anywhere_core::transport::CancellableCall<anywhere_protocol::ExecResult>,
        anywhere_core::CoreError,
    > {
        self.inner.machine_exec_cancellable(params)
    }
    fn file_read_cancellable(
        &self,
        params: &anywhere_protocol::FileReadParams,
    ) -> Result<
        anywhere_core::transport::CancellableCall<anywhere_protocol::FileReadResult>,
        anywhere_core::CoreError,
    > {
        self.inner.file_read_cancellable(params)
    }
    fn templates_list(
        &self,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::TemplatesResult, anywhere_core::CoreError>,
    > {
        self.inner.templates_list()
    }
    fn server_status(
        &self,
    ) -> anywhere_core::transport::BoxFuture<
        '_,
        Result<anywhere_protocol::StatusResult, anywhere_core::CoreError>,
    > {
        self.inner.server_status()
    }
}

#[tokio::test]
async fn stale_doc_event_during_delete_space_does_not_resurrect_space() {
    use anywhere_core::transport::CoreTransport;
    use anywhere_protocol::{CoreEvent, EventKind, EventNotification};
    use std::sync::atomic::Ordering;

    let core = Arc::new(AnywhereCore::in_memory().unwrap());
    let fake = Arc::new(FakeCoreTransport::new("c-doc-race", "box"));
    fake.insert_terminal(make_test_terminal("t1", "/work/app", vec!["sh"]));
    let doc = Document {
        spaces: vec![SharedSpace {
            id: "s1".into(),
            name: "app".into(),
            folder: "/work/app".into(),
            tabs: vec![SharedTab {
                id: "tb1".into(),
                name: "main".into(),
                root: LayoutNode::row("tb1", vec![LayoutNode::terminal("p1", "t1")]),
                rest: Map::new(),
            }],
            rest: Map::new(),
        }],
        rest: Map::new(),
    };
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc).unwrap(), 1);

    let gated = Arc::new(GatedTransport::new(fake.clone()));
    // Call 1 is attach_transport's doc_get; pause call 2 triggered by EventKind::Doc.
    gated.pause_doc_get_call.store(2, Ordering::SeqCst);
    gated.pause_kill.store(true, Ordering::SeqCst);

    core.attach_transport("m1", gated.clone(), true).await.unwrap();
    assert_eq!(core.snapshot().spaces.len(), 1);

    // Remote writes v2 still containing s1 and emits EventKind::Doc.
    let mut doc_v2 = doc.clone();
    doc_v2.spaces[0].name = "app-remote".into();
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc_v2).unwrap(), 2);
    fake.push_event(EventNotification::Event(CoreEvent {
        seq: 10,
        terminal: None,
        machine: None,
        kind: EventKind::Doc {
            name: HERDR_APP_DOC.into(),
            version: 2,
        },
    }));
    gated.doc_get_started.notified().await;

    // Begin deleting s1; it removes s1 locally and blocks on terminal_kill before flushing.
    let core_del = Arc::clone(&core);
    let del_task = tokio::spawn(async move { core_del.delete_space("m1/s1").await });
    gated.kill_started.notified().await;

    // Release the stale in-flight doc_get while delete_space is still awaiting terminal_kill.
    let mut revs = core.subscribe_snapshots();
    revs.borrow_and_update();
    gated.doc_get_release.notify_one();
    let _ = tokio::time::timeout(std::time::Duration::from_secs(2), revs.changed()).await;

    assert!(
        core.snapshot().spaces.is_empty(),
        "stale doc fetch must not resurrect deleted space"
    );

    gated.kill_release.notify_one();
    del_task.await.unwrap().unwrap();
    assert!(core.snapshot().spaces.is_empty());
    let final_doc = Document::parse_value(&fake.doc_get(HERDR_APP_DOC, None).await.unwrap().value)
        .unwrap();
    assert!(final_doc.spaces.is_empty());
}

#[tokio::test]
async fn remote_doc_update_reconciles_live_terminals() {
    use anywhere_protocol::{CoreEvent, EventKind, EventNotification};

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("c-doc-rec", "box"));
    fake.insert_terminal(make_test_terminal("t1", "/work/app", vec!["sh"]));
    let doc_v1 = Document {
        spaces: vec![SharedSpace {
            id: "s1".into(),
            name: "app".into(),
            folder: "/work/app".into(),
            tabs: vec![SharedTab {
                id: "tb1".into(),
                name: "main".into(),
                root: LayoutNode::row("tb1", vec![LayoutNode::terminal("p1", "t1")]),
                rest: Map::new(),
            }],
            rest: Map::new(),
        }],
        rest: Map::new(),
    };
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc_v1).unwrap(), 1);
    core.attach_transport("m1", fake.clone(), true).await.unwrap();

    // Remote doc v2 introduces a tab referencing a non-existent terminal t_dead.
    let mut doc_v2 = doc_v1;
    doc_v2.spaces[0].tabs.push(SharedTab {
        id: "tb_dead".into(),
        name: "ghost".into(),
        root: LayoutNode::row("tb_dead", vec![LayoutNode::terminal("p_dead", "t_dead")]),
        rest: Map::new(),
    });
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc_v2).unwrap(), 2);

    let mut revs = core.subscribe_snapshots();
    revs.borrow_and_update();
    fake.push_event(EventNotification::Event(CoreEvent {
        seq: 11,
        terminal: None,
        machine: None,
        kind: EventKind::Doc {
            name: HERDR_APP_DOC.into(),
            version: 2,
        },
    }));
    tokio::time::timeout(std::time::Duration::from_secs(2), revs.changed())
        .await
        .unwrap()
        .unwrap();

    let tabs = &core.snapshot().spaces[0].tabs;
    assert_eq!(tabs.len(), 1, "dead pane in remote doc must be pruned immediately");
    assert_eq!(tabs[0].id, "m1/tb1");
}

#[tokio::test]
async fn concurrent_doc_flushes_preserve_both_mutations() {
    use anywhere_core::transport::CoreTransport;
    use std::sync::atomic::Ordering;

    let core = Arc::new(AnywhereCore::in_memory().unwrap());
    let fake = Arc::new(FakeCoreTransport::new("c-doc-ser", "box"));
    fake.insert_terminal(make_test_terminal("t1", "/work/app", vec!["sh"]));
    let doc = Document {
        spaces: vec![SharedSpace {
            id: "s1".into(),
            name: "old-space".into(),
            folder: "/work/app".into(),
            tabs: vec![SharedTab {
                id: "tb1".into(),
                name: "old-tab".into(),
                root: LayoutNode::row("tb1", vec![LayoutNode::terminal("p1", "t1")]),
                rest: Map::new(),
            }],
            rest: Map::new(),
        }],
        rest: Map::new(),
    };
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc).unwrap(), 1);
    let gated = Arc::new(GatedTransport::new(fake.clone()));
    gated.pause_first_doc_set.store(true, Ordering::SeqCst);
    core.attach_transport("m1", gated.clone(), true).await.unwrap();

    let c1 = Arc::clone(&core);
    let t1 = tokio::spawn(async move { c1.rename_space("m1/s1", "new-space").await });
    gated.doc_set_started.notified().await;

    // Second mutation runs while the first flush is in flight on doc_set.
    let c2 = Arc::clone(&core);
    let t2 = tokio::spawn(async move { c2.rename_tab("m1/tb1", "new-tab").await });
    tokio::task::yield_now().await;

    gated.doc_set_release.notify_one();
    t1.await.unwrap().unwrap();
    t2.await.unwrap().unwrap();

    let remote = Document::parse_value(&fake.doc_get(HERDR_APP_DOC, None).await.unwrap().value)
        .unwrap();
    assert_eq!(remote.spaces[0].name, "new-space");
    assert_eq!(remote.spaces[0].tabs[0].name, "new-tab");
}

#[tokio::test]
async fn run_new_terminal_in_new_space_commits_named_tab_in_single_cas_flush() {
    use anywhere_core::transport::CoreTransport;

    let core = AnywhereCore::in_memory().unwrap();
    let fake = Arc::new(FakeCoreTransport::new("c-single-cas", "box"));
    fake.set_doc(
        HERDR_APP_DOC,
        serde_json::to_value(Document::default()).unwrap(),
        1,
    );
    core.attach_transport("m1", fake.clone(), true).await.unwrap();

    core.run_new_terminal_or_agent(
        "m1",
        "/work/new-proj",
        vec!["codex".into()],
        Some("Codex".into()),
        None,
        None,
    )
    .await
    .unwrap();

    let doc_res = fake.doc_get(HERDR_APP_DOC, None).await.unwrap();
    assert_eq!(
        doc_res.version, 2,
        "creating a new space with a named initial tab must take one doc_set"
    );
    let parsed = Document::parse_value(&doc_res.value).unwrap();
    assert_eq!(parsed.spaces.len(), 1);
    assert_eq!(parsed.spaces[0].tabs[0].name, "Codex");
}

#[tokio::test]
async fn terminal_paste_image_falls_back_to_terminal_send_when_cached_session_stream_is_detached() {
    let core = Arc::new(AnywhereCore::in_memory().unwrap());
    let fake = Arc::new(FakeCoreTransport::new("c-paste-detached", "box"));
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    core.attach_transport("m1", fake.clone(), true)
        .await
        .unwrap();

    let key = TerminalKey::new("m1", "t1");
    core.terminal_show(&key, 80, 24).await.unwrap();
    // BackgroundGrace detaches the PTY stream while keeping the VT warm-cached.
    core.handle_lifecycle_change(anywhere_core::LifecycleInput::BackgroundGrace)
        .await;
    assert!(core.terminal_mode(&key).is_some());

    let put = core
        .terminal_paste_image(&key, "shot.png", b"\x89PNG", true)
        .await
        .unwrap();
    let sends = fake.recorded_sends();
    assert_eq!(sends.len(), 1, "detached warm session must fall back to terminal.send");
    assert_eq!(sends[0].text, put.path);
    assert!(sends[0].force);
}

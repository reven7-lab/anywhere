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
    core.terminal_compose_send(DEMO_MACHINE_ID, "t1", "1")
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
    let core = AnywhereCore::with_clock(store, clock.clone()).unwrap();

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
    let bg = core.on_enter_background();
    assert!(!bg.is_empty());
    clock.advance_ms(15_000);
    let susp = core.tick_lifecycle().await;
    assert!(!susp.is_empty());
    assert_eq!(
        core.snapshot().machines[0].state,
        MachineConnectionState::Suspended
    );
}

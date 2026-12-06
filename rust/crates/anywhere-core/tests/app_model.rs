use anywhere_core::clock::FakeClock;
use anywhere_core::model::{
    AlertKind, AppModel, InboxBucket, KeepPlacement, LayoutAxis, SpaceColor,
    sync_machine_doc_cas,
};
use anywhere_core::store::InboxSortMode;
use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};
use anywhere_protocol::{
    BlockedKind, CasDecision, CoreEvent, Document, EventKind, EventNotification, HERDR_APP_DOC,
    LABEL_PINNED, LABEL_SEEN, LABEL_SPACE, LABEL_TAB, LayoutNode, SharedSpace, SharedTab, Status,
    StatusEventData, StatusState,
};
use serde_json::{Map, json};
use std::collections::BTreeMap;
use std::sync::Arc;

fn status(state: StatusState, app: &str) -> Status {
    let is_blocked = state == StatusState::Blocked;
    Status {
        state,
        kind: is_blocked.then_some(BlockedKind::Permission),
        progress: None,
        app: app.to_owned(),
        title: String::new(),
        msg: String::new(),
    }
}

#[test]
fn inbox_priority_and_space_grouped_sorts_respect_pins_urgency_activity_and_sub_agent_bubbling() {
    let clock = Arc::new(FakeClock::new(1_000));
    let mut model = AppModel::new(clock.clone());

    model.create_space("m1", Some("m1/s1".into()), "api", "/work/api", "m1/tb1", "task1", "m1/p1", "m1/t1");
    model.create_tab("m1/s1", Some("m1/tb2".into()), "task2", "m1/p2", "m1/t2").unwrap();
    model.create_space("m1", Some("m1/s2".into()), "web", "/work/web", "m1/tb3", "task3", "m1/p3", "m1/t3");
    model.create_tab("m1/s2", Some("m1/tb4".into()), "task4", "m1/p4", "m1/t4").unwrap();

    // Seed terminals with statuses: t1=idle (pinned), t2=working, t3=done (unread), t4=blocked
    let mut t1 = make_test_terminal("t1", "/work/api", vec!["claude"]);
    t1.status = Some(status(StatusState::Idle, "claude-code"));
    t1.reported = true;
    t1.turn = 1;
    t1.labels.insert(LABEL_SEEN.into(), "1".into());
    t1.labels.insert(LABEL_PINNED.into(), "1".into());

    let mut t2 = make_test_terminal("t2", "/work/api", vec!["pi"]);
    t2.status = Some(status(StatusState::Working, "pi"));
    t2.reported = true;

    let mut t3 = make_test_terminal("t3", "/work/web", vec!["codex"]);
    t3.status = Some(status(StatusState::Done, "codex"));
    t3.reported = true;
    t3.turn = 2;
    t3.labels.insert(LABEL_SEEN.into(), "1".into());

    let mut t4 = make_test_terminal("t4", "/work/web", vec!["claude"]);
    t4.status = Some(status(StatusState::Blocked, "claude-code"));
    t4.reported = true;

    // Sub-agent of t2 that becomes blocked must bubble NeedsYou urgency to t2!
    let mut sub = make_test_terminal("t5", "/work/api", vec!["pi"]);
    sub.parent = Some("t2".into());
    sub.status = Some(status(StatusState::Blocked, "pi"));
    sub.reported = true;
    sub.keep = false;

    clock.advance_ms(500);
    model.apply_terminal_snapshot("m1", vec![t1, t2, t3, t4, sub]);

    let priority = model.project_inbox(InboxSortMode::Priority);
    // Pinned t1 comes first.
    assert_eq!(priority.pinned.len(), 1);
    assert_eq!(priority.pinned[0].qualified_terminal, "m1/t1");
    // Unpinned priority sections: NeedsYou (t4 and t2 via blocked sub-agent) > Done (t3).
    assert_eq!(priority.sections[0].bucket, InboxBucket::NeedsYou);
    let needs_addrs: Vec<&str> = priority.sections[0]
        .items
        .iter()
        .map(|i| i.qualified_terminal.as_str())
        .collect();
    assert!(needs_addrs.contains(&"m1/t4"));
    assert!(needs_addrs.contains(&"m1/t2"));
    assert_eq!(priority.sections[1].bucket, InboxBucket::Done);
    assert_eq!(priority.sections[1].items[0].qualified_terminal, "m1/t3");

    // Sub-agent nested under t2 rather than top-level duplicate row.
    let t2_row = priority.sections[0]
        .items
        .iter()
        .find(|i| i.qualified_terminal == "m1/t2")
        .unwrap();
    assert_eq!(t2_row.sub_agents.len(), 1);
    assert_eq!(t2_row.sub_agents[0].qualified_terminal, "m1/t5");

    // Space-grouped sort groups unpinned items by Space.
    let grouped = model.project_inbox(InboxSortMode::GroupedBySpace);
    assert_eq!(grouped.pinned.len(), 1);
    assert_eq!(grouped.sections.len(), 2);
    assert_eq!(grouped.sections[0].label, "api");
    assert_eq!(grouped.sections[1].label, "web");

    // agent_next / agent_prev cycles deterministically through inbox order.
    let first = model.agent_next(InboxSortMode::Priority).unwrap();
    let second = model.agent_next(InboxSortMode::Priority).unwrap();
    assert_ne!(first, second);
    let back = model.agent_prev(InboxSortMode::Priority).unwrap();
    assert_eq!(back, first);
}

#[test]
fn herdr_seen_distinguishes_missing_from_zero_handles_mark_unread_and_wakes_settled_tabs() {
    let clock = Arc::new(FakeClock::new(10_000));
    let mut model = AppModel::new(clock.clone());

    model.create_space("m1", Some("m1/s1".into()), "api", "/work/api", "m1/tb1", "t1", "m1/p1", "m1/t1");
    model.create_tab("m1/s1", Some("m1/tb2".into()), "t2", "m1/p2", "m1/t2").unwrap();
    // Focus tb1 so tb2 is NOT being viewed.
    model.select_tab("m1/tb1");
    model.set_app_foreground(true);

    // Terminal with NO herdr.seen label at turn 0 vs terminal WITH herdr.seen="0" at turn 0.
    let mut t1 = make_test_terminal("t1", "/work/api", vec!["pi"]);
    t1.status = Some(status(StatusState::Working, "pi"));
    t1.reported = true;
    t1.turn = 0;
    // t1 has NO herdr.seen label!

    let mut t2 = make_test_terminal("t2", "/work/api", vec!["codex"]);
    t2.status = Some(status(StatusState::Working, "codex"));
    t2.reported = true;
    t2.turn = 0;
    t2.labels.insert(LABEL_SEEN.into(), "0".into());

    // Initial snapshot does NOT emit alerts.
    let initial_alerts = model.apply_terminal_snapshot("m1", vec![t1.clone(), t2.clone()]);
    assert!(initial_alerts.is_empty());

    // Even at turn 0, missing herdr.seen label requires a write when marked seen.
    assert_eq!(
        model.compute_raise_seen_patch("m1/t1"),
        Some(BTreeMap::from([(LABEL_SEEN.into(), "0".into())]))
    );
    // Already having herdr.seen="0" at turn 0 does NOT write again.
    assert_eq!(model.compute_raise_seen_patch("m1/t2"), None);

    // Settle tb2 while working.
    assert!(model.settle_tab("m1/tb2"));
    assert!(model.tab("m1/tb2").unwrap().settled.is_some());

    // t2 finishes turn 1 while NOT being looked at -> emits Done alert AND auto-wakes settled tab!
    let ev_done = EventNotification::Event(CoreEvent {
        seq: 2,
        terminal: Some("t2".into()),
        machine: None,
        kind: EventKind::Status(StatusEventData {
            status: Some(status(StatusState::Done, "codex")),
            records: BTreeMap::new(),
            reported: true,
            status_ms: Some(11_000),
        }),
    });
    let ev_turn = EventNotification::Event(CoreEvent {
        seq: 3,
        terminal: Some("t2".into()),
        machine: None,
        kind: EventKind::Turn {
            turn: 1,
            state: Some(StatusState::Done),
        },
    });
    clock.advance_ms(1_000);
    let mut alerts = model.apply_event_notification("m1", ev_done);
    alerts.extend(model.apply_event_notification("m1", ev_turn));
    assert_eq!(alerts.len(), 1);
    assert_eq!(alerts[0].kind, AlertKind::Done);
    assert_eq!(alerts[0].terminal_addr, "t2");
    assert!(model.tab("m1/tb2").unwrap().settled.is_none());

    // Replaying the same (machine, terminal, turn, kind) transition is deduplicated!
    let mut t2_replay = t2.clone();
    t2_replay.status = Some(status(StatusState::Done, "codex"));
    t2_replay.turn = 1;
    let dup_alerts = model.apply_terminal_snapshot("m1", vec![t1.clone(), t2_replay]);
    assert!(dup_alerts.is_empty());

    // Viewing t1 in foreground suppresses Done alert when t1 finishes!
    let t1_done = EventNotification::Event(CoreEvent {
        seq: 4,
        terminal: Some("t1".into()),
        machine: None,
        kind: EventKind::Status(StatusEventData {
            status: Some(status(StatusState::Done, "pi")),
            records: BTreeMap::new(),
            reported: true,
            status_ms: Some(12_000),
        }),
    });
    assert!(model.apply_event_notification("m1", t1_done).is_empty());

    // Mark t2 seen at turn 1 -> status becomes Idle; mark_unread lowers seen to turn 0 -> Done!
    let seen_patch = model.mark_terminal_seen("m1/t2");
    assert_eq!(
        seen_patch,
        Some(BTreeMap::from([(LABEL_SEEN.into(), "1".into())]))
    );
    assert_eq!(model.agent_effective_status("m1/t2"), Some("idle"));

    let unread_patch = model.mark_terminal_unread("m1/t2");
    assert_eq!(
        unread_patch,
        Some(BTreeMap::from([(LABEL_SEEN.into(), "0".into())]))
    );
    assert_eq!(model.agent_effective_status("m1/t2"), Some("done"));
}

#[test]
fn missing_herdr_seen_label_is_not_treated_as_zero_for_idle_agents() {
    let clock = Arc::new(FakeClock::new(10_000));
    let mut model = AppModel::new(clock);

    model.create_space(
        "m1",
        Some("m1/s1".into()),
        "api",
        "/work/api",
        "m1/tb1",
        "t1",
        "m1/p1",
        "m1/t1",
    );
    model
        .create_tab("m1/s1", Some("m1/tb2".into()), "t2", "m1/p2", "m1/t2")
        .unwrap();
    model.select_tab("m1/tb1");
    model.set_app_foreground(true);

    // Idle agent with turn > 0 and NO herdr.seen label must stay idle, not falsely unread "done".
    let mut t_idle = make_test_terminal("t1", "/work/api", vec!["codex"]);
    t_idle.status = Some(status(StatusState::Idle, "codex"));
    t_idle.reported = true;
    t_idle.turn = 4;

    // Working agent with NO herdr.seen label that later finishes while unfocused becomes unread "done".
    let mut t_work = make_test_terminal("t2", "/work/api", vec!["pi"]);
    t_work.status = Some(status(StatusState::Working, "pi"));
    t_work.reported = true;
    t_work.turn = 0;

    model.apply_terminal_snapshot("m1", vec![t_idle, t_work]);
    assert_eq!(model.agent_effective_status("m1/t1"), Some("idle"));
    assert_eq!(model.agent_effective_status("m1/t2"), Some("working"));

    let ev_done = EventNotification::Event(CoreEvent {
        seq: 2,
        terminal: Some("t2".into()),
        machine: None,
        kind: EventKind::Status(StatusEventData {
            status: Some(status(StatusState::Done, "pi")),
            records: BTreeMap::new(),
            reported: true,
            status_ms: Some(11_000),
        }),
    });
    model.apply_event_notification("m1", ev_done);
    assert_eq!(model.agent_effective_status("m1/t2"), Some("done"));
}

#[tokio::test]
async fn rapid_pane_switching_debounces_auto_seen_for_300ms_while_explicit_mark_seen_is_immediate() {
    use anywhere_core::{AnywhereCore, DEMO_MACHINE_ID, LocalStore, TerminalKey};

    let clock = Arc::new(FakeClock::new(20_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = AnywhereCore::with_clock(store, clock.clone()).unwrap();
    core.enable_demo_mode().await.unwrap();

    let status_of = |c: &AnywhereCore, qaddr: &str| -> Option<String> {
        c.snapshot()
            .spaces
            .into_iter()
            .flat_map(|s| s.tabs)
            .flat_map(|t| t.panes)
            .find(|p| p.qualified_terminal.as_deref() == Some(qaddr))
            .and_then(|p| p.status)
    };

    let t2_q = format!("{DEMO_MACHINE_ID}/t2");
    let t1_key = TerminalKey::new(DEMO_MACHINE_ID, "t1");
    let t2_key = TerminalKey::new(DEMO_MACHINE_ID, "t2");

    // Demo t2 starts unread ("done", turn 3 > seen 2).
    assert_eq!(status_of(&core, &t2_q).as_deref(), Some("done"));

    // Show t2 and advance only 200ms -> still unread.
    core.terminal_show(&t2_key, 80, 24).await.unwrap();
    clock.advance_ms(200);
    core.terminal_poll_all().await.unwrap();
    assert_eq!(
        status_of(&core, &t2_q).as_deref(),
        Some("done"),
        "brief focus under 300ms must not prematurely clear unread badge"
    );

    // Switch away to t1 before 300ms and wait 500ms -> t2 must remain unread.
    core.terminal_show(&t1_key, 80, 24).await.unwrap();
    clock.advance_ms(500);
    core.terminal_poll_all().await.unwrap();
    assert_eq!(
        status_of(&core, &t2_q).as_deref(),
        Some("done"),
        "switching away before 300ms must keep prior pane unread"
    );

    // Focus t2 again and dwell for 300ms -> marked seen ("idle").
    core.terminal_show(&t2_key, 80, 24).await.unwrap();
    clock.advance_ms(300);
    core.terminal_poll_all().await.unwrap();
    assert_eq!(
        status_of(&core, &t2_q).as_deref(),
        Some("idle"),
        "dwelling >= 300ms must mark pane seen"
    );

    // Explicit mark_terminal_unread / mark_terminal_seen take effect immediately with 0ms dwell.
    core.mark_terminal_unread(&t2_q).await.unwrap();
    assert_eq!(status_of(&core, &t2_q).as_deref(), Some("done"));
    core.mark_terminal_seen(&t2_q).await.unwrap();
    assert_eq!(status_of(&core, &t2_q).as_deref(), Some("idle"));
}

#[test]
fn reconcile_adopts_orphans_prunes_dead_panes_bounds_recent_to_20_and_supports_sub_agent_ops() {
    let clock = Arc::new(FakeClock::new(1_000));
    let mut model = AppModel::new(clock);

    // Space with 25 tabs closed -> recent bounded to 20 and restorable via reopen_recent.
    model.create_space("m1", Some("m1/s1".into()), "work", "/work", "m1/tb0", "base", "m1/p0", "m1/t0");
    for i in 1..=25 {
        let tid = format!("m1/tb{i}");
        let pid = format!("m1/p{i}");
        let addr = format!("m1/t{i}");
        model.create_tab("m1/s1", Some(tid.clone()), &format!("tab-{i}"), &pid, &addr).unwrap();
        model.close_tab(&tid).unwrap();
    }
    assert_eq!(model.recent().len(), 20);
    assert_eq!(model.recent()[0].tab_name, "tab-25");

    let reopened = model.reopen_recent("m1/t-reopen").unwrap();
    assert_eq!(reopened.tab_name, "tab-25");
    assert_eq!(model.recent().len(), 19);

    // Appearance + worktree nesting + pane split/swap/rename/close.
    model
        .set_space_appearance("m1/s1", SpaceColor::Custom("#ff6600".into()), Some("🚀".into()))
        .unwrap();
    let (color, emoji) = model.space_appearance("m1/s1").unwrap();
    assert_eq!(color, SpaceColor::Custom("#ff6600".into()));
    assert_eq!(emoji.as_deref(), Some("🚀"));

    let split_pane_id = model
        .split_pane("m1/p0", LayoutAxis::Column, Some("m1/p-split".into()), "m1/t-split")
        .unwrap();
    assert_eq!(split_pane_id, "m1/p-split");
    model.swap_panes("m1/p0", "m1/p-split").unwrap();
    model.rename_pane("m1/p-split", "logs").unwrap();
    assert_eq!(model.pane_name("m1/p-split").as_deref(), Some("logs"));

    // Reconcile: prune dead terminal m1/t-split & m1/t-reopen, adopt orphan t-orphan with herdr.space/tab.
    let t0 = make_test_terminal("t0", "/work", vec!["zsh"]);
    let mut orphan = make_test_terminal("t99", "/work/new", vec!["pi"]);
    orphan.labels.insert(LABEL_SPACE.into(), "s-adopted".into());
    orphan.labels.insert(LABEL_TAB.into(), "tb-adopted".into());

    let mut sub = make_test_terminal("t-sub", "/work", vec!["pi"]);
    sub.parent = Some("t0".into());
    sub.keep = false;

    model.apply_terminal_snapshot("m1", vec![t0, orphan, sub]);
    let report = model.reconcile_machine("m1", true);
    assert!(report.pruned_panes.contains(&"m1/p-split".to_owned()));
    assert!(report.adopted_terminals.contains(&"m1/t99".to_owned()));
    assert!(model.space("m1/s-adopted").is_some());
    assert!(model.pane_of("m1/t99").is_some());

    // Sub-agent Peek -> Keep -> Park lifecycle.
    model.peek_sub_agent("m1/t-sub").unwrap();
    assert_eq!(model.peeking_terminal(), Some("m1/t-sub"));
    model.clear_peek();
    assert_eq!(model.peeking_terminal(), None);

    let kept_pane = model
        .keep_sub_agent("m1/t-sub", KeepPlacement::NewTab)
        .unwrap();
    assert_eq!(model.pane_of("m1/t-sub").as_deref(), Some(kept_pane.as_str()));

    let parked = model.park_sub_agent("m1/t-sub").unwrap();
    assert!(parked);
    assert_eq!(model.pane_of("m1/t-sub"), None);
}

#[tokio::test]
async fn doc_cas_sync_retries_on_conflict_and_preserves_unknown_fields() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let raw = json!({
        "desktop_flag": true,
        "spaces": [{
            "id": "s1",
            "name": "repo",
            "folder": "/work/repo",
            "color": "teal",
            "custom_extra": 42,
            "tabs": [{
                "id": "tb1",
                "name": "main",
                "desktop_tab_ext": {"x": 1},
                "root": {
                    "id": "tb1",
                    "type": "row",
                    "gap": 8.0,
                    "children": [{"id": "p1", "type": "block", "content": {"terminal": "t1"}}]
                }
            }]
        }]
    });
    fake.set_doc(HERDR_APP_DOC, raw, 1);
    fake.set_doc_conflict_once(true);

    let (updated, ver) = sync_machine_doc_cas(&fake, None, 5, |doc: &mut Document| {
        doc.spaces[0].name = "repo-renamed".into();
        CasDecision::Commit
    })
    .await
    .unwrap();

    assert_eq!(ver, 2);
    assert_eq!(updated.spaces[0].name, "repo-renamed");
    assert_eq!(updated.rest.get("desktop_flag"), Some(&json!(true)));
    assert_eq!(updated.spaces[0].rest.get("custom_extra"), Some(&json!(42)));
    assert_eq!(
        updated.spaces[0].tabs[0].rest.get("desktop_tab_ext"),
        Some(&json!({"x": 1}))
    );

    // Replace + capture round-trip through AppModel preserves every unknown field.
    let mut model = AppModel::new(Arc::new(FakeClock::new(1_000)));
    model.replace_machine_doc("m1", &updated);
    let captured = model.capture_machine_doc("m1");
    assert_eq!(captured, updated);
    let _ = (SharedSpace::default(), SharedTab { id: String::new(), name: String::new(), root: LayoutNode::empty_row(), rest: Map::new() });
}

#[test]
fn reopen_recent_reuses_already_adopted_terminal_without_duplicating_tab() {
    let mut model = AppModel::new(Arc::new(FakeClock::new(1_000)));
    let space_id = model.create_space(
        "m1",
        Some("m1/s1".into()),
        "repo",
        "/work/repo",
        "m1/tb1",
        "main",
        "m1/p1",
        "m1/t1",
    );
    let tab2 = model
        .create_tab(&space_id, Some("m1/tb2".into()), "worker", "m1/p2", "m1/t2")
        .unwrap();
    let _ = model.close_tab(&tab2).unwrap();

    // Simulate reconcile adopting the newly spawned terminal m1/t3 before reopen_recent mutates model.
    let mut t3 = make_test_terminal("t3", "/work/repo", vec!["bash"]);
    t3.labels.insert(LABEL_SPACE.into(), "s1".into());
    model.apply_terminal_snapshot(
        "m1",
        vec![make_test_terminal("t1", "/work/repo", vec!["bash"]), t3],
    );
    model.reconcile_machine("m1", true);
    assert!(model.pane_of("m1/t3").is_some());

    let reopened = model.reopen_recent("m1/t3").unwrap();
    let sp = model.space(&space_id).unwrap();
    let matches: Vec<_> = sp
        .tabs
        .iter()
        .filter(|t| {
            anywhere_core::model::list_terminals(&t.root)
                .iter()
                .any(|n| anywhere_core::model::terminal_of_node(n) == Some("m1/t3"))
        })
        .collect();
    assert_eq!(matches.len(), 1, "m1/t3 must appear in exactly one tab");
    assert_eq!(matches[0].id, reopened.tab_id);
    assert_eq!(matches[0].name, "worker");
}

#[test]
fn project_inbox_deduplicates_duplicate_terminal_references_in_doc() {
    let mut model = AppModel::new(Arc::new(FakeClock::new(1_000)));
    let dup_doc: Document = serde_json::from_value(json!({
        "spaces": [{
            "id": "s1",
            "name": "repo",
            "folder": "/work/repo",
            "color": "slate",
            "tabs": [
                {
                    "id": "tb2",
                    "name": "codex-main",
                    "root": {
                        "id": "tb2",
                        "type": "row",
                        "children": [{"id": "p1", "type": "block", "content": {"terminal": "t2"}}]
                    }
                },
                {
                    "id": "tb2",
                    "name": "",
                    "root": {
                        "id": "tb2",
                        "type": "row",
                        "children": [{"id": "p2", "type": "block", "content": {"terminal": "t2"}}]
                    }
                }
            ]
        }]
    }))
    .unwrap();
    model.replace_machine_doc("m1", &dup_doc);
    let mut t2 = make_test_terminal("t2", "/work/repo", vec!["codex"]);
    t2.status = Some(status(StatusState::Done, "codex"));
    t2.reported = true;
    t2.turn = 1;
    model.apply_terminal_snapshot("m1", vec![t2]);
    model.reconcile_machine("m1", false);

    let proj = model.project_inbox(InboxSortMode::Priority);
    let count = proj
        .pinned
        .iter()
        .chain(proj.sections.iter().flat_map(|s| s.items.iter()))
        .filter(|item| item.qualified_terminal == "m1/t2")
        .count();
    assert_eq!(count, 1, "inbox must not emit duplicate items for the same terminal");
}

#[test]
fn place_terminal_reuses_preadopted_terminals_across_new_space_tab_and_split_variants() {
    use anywhere_core::model::{TerminalPlacement, list_terminals};

    let mut model = AppModel::new(Arc::new(FakeClock::new(1_000)));

    // 1. Pre-adopted NewSpace: reconcile creates unnamed space & unnamed tab first.
    let mut t1 = make_test_terminal("t1", "/work/api", vec!["sh"]);
    t1.labels.insert(LABEL_SPACE.into(), "s1".into());
    t1.labels.insert(LABEL_TAB.into(), "tb1".into());
    model.apply_terminal_snapshot("m1", vec![t1.clone()]);
    model.reconcile_machine("m1", true);

    let placed_space = model
        .place_terminal(
            "m1/t1",
            TerminalPlacement::NewSpace {
                machine_id: "m1".into(),
                space_id: "m1/s1".into(),
                space_name: "API".into(),
                folder: "/work/api".into(),
                tab_id: "m1/tb1".into(),
                tab_name: "Codex".into(),
                pane_id: "m1/p-unused".into(),
            },
        )
        .unwrap();
    assert!(placed_space.already_adopted);
    assert_eq!(model.spaces().len(), 1);
    assert_eq!(model.space("m1/s1").unwrap().name, "API");
    assert_eq!(model.tab("m1/tb1").unwrap().name, "Codex");
    assert_eq!(model.focused_pane().as_deref(), Some(placed_space.pane_id.as_str()));

    // 2. Pre-adopted TabInSpace: fills empty tab name without duplicating, and preserves non-empty names.
    let mut t2 = make_test_terminal("t2", "/work/api", vec!["sh"]);
    t2.labels.insert(LABEL_SPACE.into(), "s1".into());
    t2.labels.insert(LABEL_TAB.into(), "tb2".into());
    model.apply_terminal_snapshot("m1", vec![t1.clone(), t2.clone()]);
    model.reconcile_machine("m1", true);

    let placed_tab = model
        .place_terminal(
            "m1/t2",
            TerminalPlacement::TabInSpace {
                space_id: "m1/s1".into(),
                tab_id: "m1/tb2".into(),
                tab_name: "Worker".into(),
                pane_id: "m1/p-unused-2".into(),
            },
        )
        .unwrap();
    assert!(placed_tab.already_adopted);
    assert_eq!(model.space("m1/s1").unwrap().tabs.len(), 2);
    assert_eq!(model.tab("m1/tb2").unwrap().name, "Worker");
    assert_eq!(model.active_tab().unwrap().id, "m1/tb2");

    // Calling again on the same already-named tab does not overwrite its non-empty name.
    let placed_again = model
        .place_terminal(
            "m1/t2",
            TerminalPlacement::TabInSpace {
                space_id: "m1/s1".into(),
                tab_id: "m1/tb2".into(),
                tab_name: "Other".into(),
                pane_id: "m1/p-unused-3".into(),
            },
        )
        .unwrap();
    assert!(placed_again.already_adopted);
    assert_eq!(model.tab("m1/tb2").unwrap().name, "Worker");

    // 3. Pre-adopted SplitPane: selects tab, focuses existing pane, leaves pane count at 2.
    let mut t3 = make_test_terminal("t3", "/work/api", vec!["sh"]);
    t3.labels.insert(LABEL_SPACE.into(), "s1".into());
    t3.labels.insert(LABEL_TAB.into(), "tb1".into());
    model.apply_terminal_snapshot("m1", vec![t1, t2, t3]);
    model.reconcile_machine("m1", true);

    let placed_split = model
        .place_terminal(
            "m1/t3",
            TerminalPlacement::SplitPane {
                target_pane_id: placed_space.pane_id.clone(),
                pane_id: None,
                axis: LayoutAxis::Row,
            },
        )
        .unwrap();
    assert!(placed_split.already_adopted);
    assert_eq!(placed_split.tab_id, "m1/tb1");
    assert_eq!(list_terminals(&model.tab("m1/tb1").unwrap().root).len(), 2);
    assert_eq!(model.active_tab().unwrap().id, "m1/tb1");
    assert_eq!(model.focused_pane().as_deref(), Some(placed_split.pane_id.as_str()));

    // 4. Fresh SplitInTab places into existing tab without overwriting its name, and marks just_born.
    let fresh_split = model
        .place_terminal(
            "m1/t4",
            TerminalPlacement::SplitInTab {
                space_id: "m1/s1".into(),
                tab_id: "m1/tb2".into(),
                pane_id: "m1/p4".into(),
                axis: LayoutAxis::Column,
                fallback_tab_name: "Fallback".into(),
            },
        )
        .unwrap();
    assert!(!fresh_split.already_adopted);
    assert_eq!(model.tab("m1/tb2").unwrap().name, "Worker");
    assert_eq!(list_terminals(&model.tab("m1/tb2").unwrap().root).len(), 2);
    // Reconcile before t4 appears in live terminals must preserve it because it is marked just_born.
    model.reconcile_machine("m1", true);
    assert!(model.pane_of("m1/t4").is_some());
}

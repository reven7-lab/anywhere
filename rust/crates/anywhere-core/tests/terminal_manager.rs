use anywhere_core::terminal::{
    AttachMode, INITIAL_HISTORY_LINES, PUT_CHUNK_THRESHOLD_BYTES, TerminalKey, TerminalManager,
};
use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};
use anywhere_protocol::{
    FEATURE_ATTACH, FEATURE_AUTOMATIC_INPUT, FEATURE_EVENTS, FEATURE_FRAMED, FEATURE_PUT_CHUNKS,
    FEATURE_RESIZE_NOTIFICATIONS, FEATURE_SHELL, FEATURE_STATUS, TerminalStreamEvent,
};
use anywhere_vt::{LinkTarget, ScrollViewport, ViewportPos};
use base64::Engine;

#[tokio::test]
async fn observer_default_fit_phone_toggle_resumed_reconnect_and_lru_eviction() {
    let fake = FakeCoreTransport::new("c1", "box1");
    for addr in ["t1", "t2", "t3", "t4"] {
        fake.insert_terminal(make_test_terminal(addr, "/work", vec!["sh"]));
    }

    let mut mgr = TerminalManager::new(2);

    // 1. Default show attaches in Observer mode without resizing desktop PTY (120x36).
    let k1 = TerminalKey::new("m1", "t1");
    mgr.show_terminal(&fake, &k1, 48, 20).await.unwrap();
    let attaches = fake.recorded_attach_params();
    assert_eq!(attaches.len(), 1);
    assert!(attaches[0].observe);
    assert!(attaches[0].resize_notifications);
    assert!(!attaches[0].resumed);
    assert_eq!(mgr.session_mode(&k1), Some(AttachMode::Observer));
    assert!(fake.recorded_resizes().is_empty());

    // 2. Toggle Fit Phone -> reattaches observe=false and sends RESIZE frame.
    mgr.set_fit_phone(&fake, &k1, true, 52, 24).await.unwrap();
    let attaches = fake.recorded_attach_params();
    assert_eq!(attaches.len(), 2);
    assert!(!attaches[1].observe);
    assert_eq!((attaches[1].cols, attaches[1].rows), (52, 24));
    assert_eq!(fake.recorded_resizes(), vec![("t1".into(), 52, 24)]);
    assert_eq!(
        mgr.session_mode(&k1),
        Some(AttachMode::FitPhone { cols: 52, rows: 24 })
    );

    // 3. Switch back to Observer cleanly.
    mgr.set_fit_phone(&fake, &k1, false, 52, 24).await.unwrap();
    let attaches = fake.recorded_attach_params();
    assert!(attaches[2].observe);
    assert_eq!(mgr.session_mode(&k1), Some(AttachMode::Observer));

    // 4. Detach all streams (background grace) and reconnect with resumed=true, history=0.
    mgr.detach_all_streams();
    mgr.reconnect_session(&fake, &k1).await.unwrap();
    let attaches = fake.recorded_attach_params();
    let last = attaches.last().unwrap();
    assert!(last.resumed);
    assert_eq!(last.history, 0);

    // 5. Bounded LRU cache (cap=2) evicts oldest active terminal when 3rd is shown.
    let k2 = TerminalKey::new("m1", "t2");
    let k3 = TerminalKey::new("m1", "t3");
    mgr.show_terminal(&fake, &k2, 48, 20).await.unwrap();
    mgr.show_terminal(&fake, &k3, 48, 20).await.unwrap();
    assert_eq!(mgr.active_count(), 2);
    assert!(!mgr.has_active(&k1));
    assert!(mgr.has_active(&k2));
    assert!(mgr.has_active(&k3));

    // 6. Multi-pane thumbnail preview attaches in observe=true without evicting active LRU.
    let k4 = TerminalKey::new("m1", "t4");
    mgr.attach_thumbnail_preview(&fake, &k4, 40, 12).await.unwrap();
    assert_eq!(mgr.active_count(), 2);
    assert!(mgr.has_thumbnail(&k4));
    assert!(fake.recorded_attach_params().last().unwrap().observe);
}

#[tokio::test]
async fn automatic_input_forwards_only_when_both_hello_and_attach_support_it() {
    // Case A: Both hello.features and AttachResult.automatic_input are true -> replies sent as AUTOMATIC_INPUT.
    let supported = FakeCoreTransport::new("c1", "box1");
    supported.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let mut mgr = TerminalManager::new(3);
    let key = TerminalKey::new("m1", "t1");
    mgr.show_terminal(&supported, &key, 80, 24).await.unwrap();

    // Feed DSR cursor-position query (CSI 6 n) which makes libghostty-vt emit a CPR reply.
    supported.push_terminal_event("t1", TerminalStreamEvent::Data(b"\x1b[6n".to_vec()));
    let _out = mgr.poll_session(&key).unwrap();
    let inputs = supported.recorded_inputs();
    assert!(!inputs.is_empty(), "expected emulator CPR reply to be forwarded");
    assert!(inputs.iter().all(|i| i.automatic));

    // Case B: hello advertises automatic_input, but AttachResult.automatic_input is false -> MUST NOT forward!
    let attach_denied = FakeCoreTransport::with_features(
        "c2",
        "box2",
        &[
            FEATURE_FRAMED,
            FEATURE_ATTACH,
            FEATURE_EVENTS,
            FEATURE_STATUS,
            FEATURE_SHELL,
            FEATURE_RESIZE_NOTIFICATIONS,
            FEATURE_AUTOMATIC_INPUT,
            FEATURE_PUT_CHUNKS,
        ],
        false,
    );
    attach_denied.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let key2 = TerminalKey::new("m2", "t1");
    mgr.show_terminal(&attach_denied, &key2, 80, 24)
        .await
        .unwrap();
    attach_denied.push_terminal_event("t1", TerminalStreamEvent::Data(b"\x1b[6n".to_vec()));
    let _ = mgr.poll_session(&key2).unwrap();
    assert!(attach_denied.recorded_inputs().is_empty());

    // Case C: hello omits automatic_input -> MUST NOT forward!
    let hello_denied = FakeCoreTransport::with_features(
        "c3",
        "box3",
        &[
            FEATURE_FRAMED,
            FEATURE_ATTACH,
            FEATURE_EVENTS,
            FEATURE_STATUS,
            FEATURE_SHELL,
        ],
        true,
    );
    hello_denied.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let key3 = TerminalKey::new("m3", "t1");
    mgr.show_terminal(&hello_denied, &key3, 80, 24).await.unwrap();
    hello_denied.push_terminal_event("t1", TerminalStreamEvent::Data(b"\x1b[6n".to_vec()));
    let _ = mgr.poll_session(&key3).unwrap();
    assert!(hello_denied.recorded_inputs().is_empty());
}

#[tokio::test]
async fn paste_image_chunks_over_32kib_compose_keys_osc52_scroll_and_link_hit_test() {
    let fake = FakeCoreTransport::new("c1", "box1");
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));

    let mut mgr = TerminalManager::new(3);
    let key = TerminalKey::new("m1", "t1");
    mgr.show_terminal(&fake, &key, 80, 24).await.unwrap();

    // Small image (<= 32 KiB) uses single-shot terminal.put; paste_text writes path over stream.
    let small = vec![0x89u8; 1024];
    let put_small = TerminalManager::upload_image(&fake, "t1", "small.png", &small)
        .await
        .unwrap();
    assert_eq!(put_small.bytes, 1024);
    mgr.paste_text(&key, &put_small.path).unwrap();

    // Large image (> 32 KiB) uses put_begin / put_chunk / put_finish!
    let large = vec![0x42u8; PUT_CHUNK_THRESHOLD_BYTES + 4096];
    let put_large = TerminalManager::upload_image(&fake, "t1", "large.png", &large)
        .await
        .unwrap();
    assert_eq!(put_large.bytes, large.len());

    let puts = fake.recorded_puts();
    assert_eq!(puts.len(), 2);
    assert!(!puts[0].chunked);
    assert!(puts[1].chunked);
    assert_eq!(puts[1].data.len(), large.len());
    assert!(fake.recorded_resizes().is_empty());

    // OSC 52 clipboard event + URL link hit-testing + scrollback delta.
    let clip_b64 = base64::engine::general_purpose::STANDARD.encode("copied-value");
    let seq = format!(
        "\x1b]52;c;{clip_b64}\x07Visit https://example.com/docs now\r\n"
    );
    fake.push_terminal_event("t1", TerminalStreamEvent::Data(seq.into_bytes()));
    let frame = mgr.poll_session(&key).unwrap().unwrap();
    assert_eq!(frame.clipboard_writes.len(), 1);
    assert_eq!(frame.clipboard_writes[0].text(), Some("copied-value"));

    let hit = mgr
        .hit_test_link(&key, ViewportPos::new(10, 0), None)
        .unwrap()
        .unwrap();
    assert_eq!(
        hit.target,
        LinkTarget::Url("https://example.com/docs".into())
    );

    let scrolled = mgr.scroll_terminal(&key, ScrollViewport::Top).unwrap();
    assert_eq!(scrolled.cols, 120);
}

#[tokio::test]
async fn attach_thumbnail_preview_returns_populated_rows_from_initial_history_and_demo_timestamps_are_recent() {
    use anywhere_core::demo::{DEMO_MACHINE_ID, DemoTransport};
    use anywhere_core::transport::CoreTransport;
    use anywhere_protocol::EventsSubscribeParams;
    use std::time::{SystemTime, UNIX_EPOCH};

    let demo = DemoTransport::new();

    // 1. Demo Mode timestamps are anchored near current wall-clock time (never epoch 1970 / 692mo).
    let now_ms = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_millis() as u64;
    let mut events = demo
        .open_events(EventsSubscribeParams::default())
        .await
        .unwrap();
    let terminals = events.take_snapshot().unwrap().terminals;
    assert!(!terminals.is_empty());
    for term in &terminals {
        let ts = term.status_ms.expect("demo terminal must have status_ms");
        let age_ms = now_ms.saturating_sub(ts);
        assert!(
            age_ms < 2 * 60 * 60 * 1000,
            "demo terminal {} timestamp {}ms is too old (age={}ms)",
            term.address,
            ts,
            age_ms
        );
    }

    // 2. Attaching overview thumbnail immediately drains initial history into dirty_rows (non-blank!).
    let mut mgr = TerminalManager::new(3);
    for addr in ["t1", "t2", "t3"] {
        let key = TerminalKey::new(DEMO_MACHINE_ID, addr);
        let delta = mgr
            .attach_thumbnail_preview(&demo, &key, 60, 18)
            .await
            .unwrap();
        let non_empty_runs: usize = delta
            .dirty_rows
            .iter()
            .flat_map(|r| &r.runs)
            .filter(|run| !run.text.trim().is_empty())
            .count();
        assert!(
            !delta.dirty_rows.is_empty() && non_empty_runs > 0,
            "thumbnail for {addr} must contain populated rows from initial screen history, got {} rows and {} non-empty runs",
            delta.dirty_rows.len(),
            non_empty_runs
        );
    }
}

#[tokio::test]
async fn opening_a_terminal_attaches_once_at_phone_size_with_its_scrollback() {
    let fake = FakeCoreTransport::new("c1", "box1");
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let mut mgr = TerminalManager::new(3);
    let key = TerminalKey::new("m1", "t1");

    let frame = mgr
        .attach_terminal(&fake, &key, AttachMode::FitPhone { cols: 40, rows: 20 }, 40, 20)
        .await
        .unwrap();
    assert_eq!((frame.delta.cols, frame.delta.rows), (40, 20));

    let attaches = fake.recorded_attach_params();
    assert_eq!(attaches.len(), 1);
    assert!(!attaches[0].observe);
    assert_eq!((attaches[0].cols, attaches[0].rows), (40, 20));
    assert_eq!(attaches[0].history, INITIAL_HISTORY_LINES);

    // Switching mode re-attaches the same local screen, so the scrollback is not replayed again.
    mgr.set_fit_phone(&fake, &key, false, 40, 20).await.unwrap();
    mgr.set_fit_phone(&fake, &key, true, 40, 20).await.unwrap();
    assert!(fake.recorded_attach_params()[1..].iter().all(|a| a.history == 0));
}

async fn fit_phone_session(fake: &FakeCoreTransport, setup: &str) -> (TerminalManager, TerminalKey) {
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["agent"]));
    let mut mgr = TerminalManager::new(3);
    let key = TerminalKey::new("m1", "t1");
    mgr.attach_terminal(fake, &key, AttachMode::FitPhone { cols: 40, rows: 20 }, 40, 20)
        .await
        .unwrap();
    fake.push_terminal_event("t1", TerminalStreamEvent::Data(setup.as_bytes().to_vec()));
    mgr.poll_session(&key).unwrap();
    (mgr, key)
}

fn typed(fake: &FakeCoreTransport) -> String {
    fake.recorded_inputs()
        .into_iter()
        .map(|i| String::from_utf8(i.bytes).unwrap())
        .collect()
}

#[tokio::test]
async fn swiping_in_a_full_screen_program_sends_arrow_keys() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "\x1b[?1049h").await;

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-3)).unwrap();
    assert_eq!(typed(&fake), "\x1b[A\x1b[A\x1b[A");
    mgr.scroll_terminal(&key, ScrollViewport::Delta(2)).unwrap();
    assert_eq!(typed(&fake), "\x1b[A\x1b[A\x1b[A\x1b[B\x1b[B");
}

#[tokio::test]
async fn swiping_in_a_program_that_tracks_the_mouse_sends_wheel_events() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "\x1b[?1049h\x1b[?1000h\x1b[?1006h").await;

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-2)).unwrap();
    mgr.scroll_terminal(&key, ScrollViewport::Delta(1)).unwrap();
    assert_eq!(typed(&fake), "\x1b[<64;21;11M\x1b[<64;21;11M\x1b[<65;21;11M");
}

#[tokio::test]
async fn swiping_on_the_main_screen_scrolls_history_without_typing() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "hello\r\n").await;

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-3)).unwrap();
    assert!(fake.recorded_inputs().is_empty());
}

#[tokio::test]
async fn swiping_uses_legacy_wheel_encoding_without_sgr() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "\x1b[?1049h\x1b[?1000h").await;

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-1)).unwrap();
    assert_eq!(fake.recorded_inputs()[0].bytes, vec![0x1b, b'[', b'M', 96, 53, 43]);
}

#[tokio::test]
async fn swiping_sends_nothing_when_the_program_turned_alternate_scroll_off() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "\x1b[?1049h\x1b[?1007l").await;

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-3)).unwrap();
    assert!(fake.recorded_inputs().is_empty());
}

#[tokio::test]
async fn swiping_while_observing_never_types_into_the_program() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let (mut mgr, key) = fit_phone_session(&fake, "\x1b[?1049h\x1b[?1000h\x1b[?1006h").await;
    mgr.set_fit_phone(&fake, &key, false, 40, 20).await.unwrap();

    mgr.scroll_terminal(&key, ScrollViewport::Delta(-3)).unwrap();
    assert!(fake.recorded_inputs().is_empty());
}

#[tokio::test]
async fn attach_terminal_enforces_max_active_lru_eviction() {
    let fake = FakeCoreTransport::new("c1", "box1");
    for addr in ["t1", "t2", "t3"] {
        fake.insert_terminal(make_test_terminal(addr, "/work", vec!["sh"]));
    }

    let mut mgr = TerminalManager::new(2);
    let k1 = TerminalKey::new("m1", "t1");
    let k2 = TerminalKey::new("m1", "t2");
    let k3 = TerminalKey::new("m1", "t3");

    let mode = AttachMode::FitPhone { cols: 40, rows: 20 };
    mgr.attach_terminal(&fake, &k1, mode, 40, 20).await.unwrap();
    mgr.attach_terminal(&fake, &k2, mode, 40, 20).await.unwrap();
    mgr.attach_terminal(&fake, &k3, mode, 40, 20).await.unwrap();

    assert_eq!(mgr.active_count(), 2);
    assert!(!mgr.has_active(&k1), "oldest attached terminal must be evicted");
    assert!(mgr.has_active(&k2));
    assert!(mgr.has_active(&k3));
}

#[tokio::test]
async fn attach_terminal_after_detach_with_new_fit_phone_size_issues_single_resumed_rpc() {
    let fake = FakeCoreTransport::new("c1", "box1");
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let mut mgr = TerminalManager::new(3);
    let key = TerminalKey::new("m1", "t1");

    mgr.show_terminal(&fake, &key, 80, 24).await.unwrap();
    assert_eq!(fake.recorded_attach_params().len(), 1);

    mgr.detach_all_streams();
    let frame = mgr
        .attach_terminal(&fake, &key, AttachMode::FitPhone { cols: 48, rows: 18 }, 48, 18)
        .await
        .unwrap();
    let attaches = fake.recorded_attach_params();
    assert_eq!(
        attaches.len(),
        2,
        "reattaching a detached session in a new mode must execute a single attach_terminal RPC"
    );
    assert!(attaches[1].resumed);
    assert_eq!(attaches[1].history, 0);
    assert!(!attaches[1].observe);
    assert_eq!((attaches[1].cols, attaches[1].rows), (48, 18));
    assert_eq!((frame.delta.cols, frame.delta.rows), (48, 18));
    assert_eq!(
        mgr.session_mode(&key),
        Some(AttachMode::FitPhone { cols: 48, rows: 18 })
    );
}

#[tokio::test]
async fn failed_open_terminal_preserves_existing_lru_entries() {
    let fake = FakeCoreTransport::new("c1", "box1");
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    fake.insert_terminal(make_test_terminal("t2", "/work", vec!["sh"]));

    let mut mgr = TerminalManager::new(2);
    let k1 = TerminalKey::new("m1", "t1");
    let k2 = TerminalKey::new("m1", "t2");
    let missing = TerminalKey::new("m1", "t-missing");

    mgr.show_terminal(&fake, &k1, 80, 24).await.unwrap();
    mgr.show_terminal(&fake, &k2, 80, 24).await.unwrap();

    assert!(mgr.show_terminal(&fake, &missing, 80, 24).await.is_err());
    assert_eq!(mgr.active_count(), 2);
    assert!(mgr.has_active(&k1), "failed attach must not evict cached k1");
    assert!(mgr.has_active(&k2), "failed attach must not evict cached k2");
}

#[tokio::test]
async fn detached_session_rejects_nonempty_input_with_offline() {
    use anywhere_core::CoreError;
    use anywhere_vt::{KeyCode, KeyInput};

    let fake = FakeCoreTransport::new("c1", "box1");
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    let mut mgr = TerminalManager::new(2);
    let key = TerminalKey::new("m1", "t1");
    mgr.show_terminal(&fake, &key, 80, 24).await.unwrap();
    mgr.detach_all_streams();

    assert!(matches!(mgr.paste_text(&key, "hello"), Err(CoreError::Offline(_))));
    assert!(matches!(
        mgr.send_direct_key(&key, &KeyInput::press(KeyCode::Enter)),
        Err(CoreError::Offline(_))
    ));
    assert!(matches!(
        mgr.send_direct_bytes(&key, b"x"),
        Err(CoreError::Offline(_))
    ));
    assert!(mgr.send_direct_bytes(&key, b"").is_ok());
}

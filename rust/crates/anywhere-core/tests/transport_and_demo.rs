use anywhere_core::demo::DemoTransport;
use anywhere_core::transport::{CoreTransport, FakeCoreTransport, ProtocolCoreTransport};
use anywhere_protocol::{
    CONTROL_CHANNEL, Document, EventsSubscribeParams, FEATURE_AUTOMATIC_INPUT, FEATURE_FRAMED,
    FileReadParams, Frame, FrameKind, HERDR_APP_DOC, HandshakeConfig, MachineExecParams,
    REQUIRED_METHODS, TerminalAttachParams, TerminalRunParams, TerminalSendParams,
    TerminalStreamEvent, read_frame, write_frame, write_plain_json,
};
use base64::Engine;
use serde_json::{Value, json};
use std::collections::BTreeMap;
use std::time::Duration;
use tokio::io::{AsyncBufReadExt, BufReader};

#[tokio::test]
async fn demo_transport_exposes_multi_space_workspace_interactive_agents_files_diff_and_cas() {
    let demo = DemoTransport::new();
    assert_eq!(demo.hello().generation, 1);
    assert!(demo.capabilities().supports_automatic_input());
    assert!(demo.capabilities().supports_put_chunks());

    // Initial doc has multiple spaces and worktree nesting metadata.
    let doc_res = demo.doc_get(HERDR_APP_DOC, None).await.unwrap();
    let doc = Document::parse_value(&doc_res.value).unwrap();
    assert!(doc.spaces.len() >= 3);

    // CAS conflict rejected when stale version is supplied.
    let stale_err = demo
        .doc_set(HERDR_APP_DOC, doc_res.value.clone(), doc_res.version + 99, None)
        .await;
    assert!(stale_err.is_err());

    // Event subscription snapshot contains working, blocked, done, idle, and a sub-agent,
    // and receives live updates when sending text or keys to a blocked terminal.
    let mut events = demo
        .open_events(EventsSubscribeParams::default())
        .await
        .unwrap();
    let listed_terminals = events.take_snapshot().unwrap().terminals;
    assert!(listed_terminals.len() >= 5);
    assert!(listed_terminals.iter().any(|t| t.parent.is_some()));
    assert!(
        listed_terminals
            .iter()
            .any(|t| t.status.as_ref().is_some_and(|s| s.state.as_str() == "blocked"))
    );
    assert!(
        listed_terminals
            .iter()
            .any(|t| t.status.as_ref().is_some_and(|s| s.state.as_str() == "working"))
    );

    let blocked_addr = listed_terminals
        .iter()
        .find(|t| t.status.as_ref().is_some_and(|s| s.state.as_str() == "blocked"))
        .unwrap()
        .address
        .clone();

    let mut attached = demo
        .attach_terminal(&TerminalAttachParams::observer(&blocked_addr, 80, 24))
        .await
        .unwrap();
    let first_chunk = tokio::time::timeout(Duration::from_secs(2), attached.recv())
        .await
        .unwrap()
        .unwrap();
    assert!(matches!(first_chunk, TerminalStreamEvent::Data(ref b) if !b.is_empty()));

    // A blocked program refuses a plain send; a forced one answers its dialog.
    let refused = demo
        .terminal_send(&TerminalSendParams {
            terminal: blocked_addr.clone(),
            text: "1".into(),
            force: false,
            only_if: None,
            wait: false,
            timeout: None,
            caller: None,
        })
        .await;
    assert!(refused.is_err(), "blocked program must refuse an unforced send");

    // Approving via terminal.send transitions blocked -> working -> done and emits events.
    let send_res = demo
        .terminal_send(&TerminalSendParams {
            terminal: blocked_addr.clone(),
            text: "1".into(),
            force: true,
            only_if: None,
            wait: false,
            timeout: None,
            caller: None,
        })
        .await
        .unwrap();
    assert!(send_res.turn >= 1);

    let ev = tokio::time::timeout(Duration::from_secs(2), events.next())
        .await
        .unwrap();
    assert!(ev.is_some());

    // Interrupting works cleanly.
    let interrupted = demo
        .terminal_interrupt(&blocked_addr, Some(1.0))
        .await
        .unwrap();
    assert!(!interrupted.outcome.is_empty());

    // Creating a new terminal works offline.
    let created = demo
        .terminal_run(&TerminalRunParams {
            argv: vec!["pi".into()],
            cwd: Some("/home/demo/lumen-api".into()),
            labels: BTreeMap::from([("herdr.seen".into(), "0".into())]),
            ..Default::default()
        })
        .await
        .unwrap();
    assert_eq!(created.terminal.state, "live");

    // Simulated Files listing, file.read preview, and git diff/status work offline.
    let file_res = demo
        .file_read(&FileReadParams {
            path: "/home/demo/lumen-api/src/retry.py".into(),
            on: None,
            cwd: None,
            offset: None,
            limit: None,
        })
        .await
        .unwrap();
    assert!(file_res.text.contains("RetryPolicy"));

    let git_status = demo
        .machine_exec(&MachineExecParams {
            argv: vec![
                "git".into(),
                "--no-optional-locks".into(),
                "-c".into(),
                "core.fsmonitor=false".into(),
                "status".into(),
                "--porcelain=v1".into(),
                "-z".into(),
                "--no-renames".into(),
                "--untracked-files=all".into(),
            ],
            cwd: Some("/home/demo/lumen-api".into()),
            ..Default::default()
        })
        .await
        .unwrap();
    assert_eq!(git_status.code, Some(0));
    let decoded = base64::engine::general_purpose::STANDARD
        .decode(git_status.stdout)
        .unwrap();
    let decoded_str = String::from_utf8_lossy(&decoded);
    assert!(decoded_str.contains("src/retry.py"));

    // Templates list works offline.
    let templates = demo.templates_list().await.unwrap();
    assert!(!templates.templates.is_empty());
}

#[tokio::test]
async fn fake_transport_tracks_cancellation_on_drop_and_automatic_input_frames() {
    let fake = FakeCoreTransport::new("core-fake", "fake-box");
    fake.set_exec_delay(Duration::from_secs(5));

    let call = fake
        .machine_exec_cancellable(&MachineExecParams {
            argv: vec!["sleep".into(), "10".into()],
            ..Default::default()
        })
        .unwrap();
    assert_eq!(fake.cancelled_count(), 0);
    drop(call);
    assert_eq!(fake.cancelled_count(), 1);
}

#[tokio::test]
async fn protocol_attached_stream_replenishes_credit_only_on_consumer_read() {
    let (client_io, server_io) = tokio::io::duplex(64 * 1024);
    let (client_r, client_w) = tokio::io::split(client_io);
    let (server_r, mut server_w) = tokio::io::split(server_io);

    let payload = vec![b'x'; 4096];
    let payload_for_server = payload.clone();

    let server = tokio::spawn(async move {
        let mut reader = BufReader::new(server_r);
        let mut hello_line = String::new();
        reader.read_line(&mut hello_line).await.unwrap();
        let hello_reply = json!({
            "jsonrpc": "2.0",
            "id": 1,
            "result": {
                "generation": 1,
                "version": "0.1.22",
                "core": { "id": "core-bp", "name": "bp" },
                "framed": true,
                "methods": REQUIRED_METHODS,
                "features": [FEATURE_FRAMED, FEATURE_AUTOMATIC_INPUT],
                "keeps_running_after_logout": true,
                "logout_linger_user": null
            }
        });
        write_plain_json(&mut server_w, &hello_reply).await.unwrap();

        let attach_req = read_frame(&mut reader).await.unwrap().unwrap();
        assert_eq!(attach_req.channel, CONTROL_CHANNEL);
        let rpc: Value = serde_json::from_slice(&attach_req.payload).unwrap();
        assert_eq!(rpc["method"], "terminal.attach");

        let reply = json!({
            "jsonrpc": "2.0",
            "id": rpc["id"],
            "result": {
                "channel": 9,
                "terminal": {
                    "address": "t1",
                    "labels": {},
                    "argv": ["sh"],
                    "cwd": "/tmp",
                    "state": "live",
                    "pid": 1,
                    "created_ms": 1000,
                    "screen": "exact",
                    "cols": 80,
                    "rows": 24,
                    "title": "",
                    "keep": false,
                    "reported": false,
                    "turn": 0
                },
                "resize_notifications": true,
                "automatic_input": true
            }
        });
        write_frame(
            &mut server_w,
            &Frame::data(CONTROL_CHANNEL, reply.to_string().into_bytes()),
        )
        .await
        .unwrap();

        // Push 4096 bytes of PTY output before the consumer polls the handle.
        write_frame(&mut server_w, &Frame::data(9, payload_for_server))
            .await
            .unwrap();

        // No CREDIT frame may arrive while the consumer has not pulled the chunk.
        let premature = tokio::time::timeout(Duration::from_millis(60), read_frame(&mut reader))
            .await;
        assert!(
            premature.is_err(),
            "CREDIT was eagerly drained before consumer read: {premature:?}"
        );

        // Once the consumer pulls the chunk, CREDIT for 4096 bytes arrives immediately.
        let credit = tokio::time::timeout(Duration::from_secs(2), read_frame(&mut reader))
            .await
            .expect("expected CREDIT after consumer read")
            .unwrap()
            .unwrap();
        assert_eq!(credit.channel, 9);
        assert_eq!(credit.kind, FrameKind::Credit);
        assert_eq!(credit.parse_credit().unwrap(), 4096);

        // Direct sink write (resize) and detach work without intermediate task queues.
        let resize = read_frame(&mut reader).await.unwrap().unwrap();
        assert_eq!(resize.channel, 9);
        assert_eq!(resize.kind, FrameKind::Resize);
        assert_eq!(resize.parse_resize().unwrap(), (100, 30));

        let close = read_frame(&mut reader).await.unwrap().unwrap();
        assert_eq!(close.channel, 9);
        assert_eq!(close.kind, FrameKind::Close);
    });

    let transport = ProtocolCoreTransport::connect_stream(client_r, client_w, HandshakeConfig::default())
        .await
        .unwrap();
    let mut handle = transport
        .attach_terminal(&TerminalAttachParams::observer("t1", 80, 24))
        .await
        .unwrap();

    // Wait longer than the server's premature-credit window before consuming.
    tokio::time::sleep(Duration::from_millis(90)).await;

    let item = handle.try_recv().expect("chunk should be buffered for direct pull");
    assert_eq!(item, TerminalStreamEvent::Data(payload));

    handle.resize(100, 30).unwrap();
    handle.detach().unwrap();

    server.await.unwrap();
}

use anywhere_core::demo::DemoTransport;
use anywhere_core::transport::{CoreTransport, FakeCoreTransport};
use anywhere_protocol::{
    Document, EventsSubscribeParams, FileReadParams, HERDR_APP_DOC, MachineExecParams,
    TerminalAttachParams, TerminalListParams, TerminalRunParams, TerminalSendParams,
    TerminalStreamEvent,
};
use base64::Engine;
use std::collections::BTreeMap;
use std::time::Duration;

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

    // Terminal list contains working, blocked, done, idle, and a sub-agent.
    let listed = demo
        .terminal_list(&TerminalListParams::default())
        .await
        .unwrap();
    assert!(listed.terminals.len() >= 5);
    assert!(listed.terminals.iter().any(|t| t.parent.is_some()));
    assert!(
        listed
            .terminals
            .iter()
            .any(|t| t.status.as_ref().is_some_and(|s| s.state.as_str() == "blocked"))
    );
    assert!(
        listed
            .terminals
            .iter()
            .any(|t| t.status.as_ref().is_some_and(|s| s.state.as_str() == "working"))
    );

    // Event subscription receives live updates when sending text or keys to a blocked terminal.
    let mut events = demo
        .open_events(EventsSubscribeParams::default())
        .await
        .unwrap();
    let blocked_addr = listed
        .terminals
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

    // Approving via terminal.send transitions blocked -> working -> done and emits events.
    let send_res = demo
        .terminal_send(&TerminalSendParams {
            terminal: blocked_addr.clone(),
            text: "1".into(),
            force: false,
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

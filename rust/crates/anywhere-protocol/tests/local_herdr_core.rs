//! Integration tests against the host `herdr-core` binary inside an isolated short-path temp dir.

use anywhere_protocol::*;
use serde_json::{Map, json};
use std::collections::BTreeMap;
use std::path::{Path, PathBuf};
use std::process::Stdio;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;
use tokio::process::{Child, Command};

static NEXT_TEST_ID: AtomicU64 = AtomicU64::new(1);

fn herdr_core_bin() -> PathBuf {
    if let Ok(path) = std::env::var("ANYWHERE_TEST_HERDR_CORE") {
        let p = PathBuf::from(path);
        if p.is_file() {
            return p;
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        let local = PathBuf::from(home).join(".local/bin/herdr-core");
        if local.is_file() {
            return local;
        }
    }
    PathBuf::from("herdr-core")
}

/// Isolated `herdr-core` test environment with guaranteed process stop and temp-dir cleanup on drop.
struct IsolatedCore {
    bin: PathBuf,
    root: PathBuf,
    session: String,
    socket: PathBuf,
    state_dir: PathBuf,
    config_dir: PathBuf,
    runtime_dir: PathBuf,
    children: Vec<Child>,
}

impl IsolatedCore {
    fn new() -> Self {
        let pid = std::process::id();
        let seq = NEXT_TEST_ID.fetch_add(1, Ordering::Relaxed);
        // Short path under /tmp keeps unix socket sun_path well below the 107-byte limit.
        let session = format!("awp-{pid}-{seq}");
        let root = PathBuf::from(format!("/tmp/{session}"));
        let state_dir = root.join("st");
        let config_dir = root.join("cfg");
        let runtime_dir = root.join("run");
        let socket = root.join("hc.sock");

        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&state_dir).unwrap();
        std::fs::create_dir_all(&config_dir).unwrap();
        std::fs::create_dir_all(&runtime_dir).unwrap();

        Self {
            bin: herdr_core_bin(),
            root,
            session,
            socket,
            state_dir,
            config_dir,
            runtime_dir,
            children: Vec::new(),
        }
    }

    fn apply_env_tokio(&self, cmd: &mut Command) {
        cmd.env("HC_SESSION", &self.session)
            .env("HC_SOCKET", &self.socket)
            .env("XDG_STATE_HOME", &self.state_dir)
            .env("XDG_CONFIG_HOME", &self.config_dir)
            .env("XDG_RUNTIME_DIR", &self.runtime_dir);
    }

    fn apply_env_std(&self, cmd: &mut std::process::Command) {
        cmd.env("HC_SESSION", &self.session)
            .env("HC_SOCKET", &self.socket)
            .env("XDG_STATE_HOME", &self.state_dir)
            .env("XDG_CONFIG_HOME", &self.config_dir)
            .env("XDG_RUNTIME_DIR", &self.runtime_dir);
    }

    async fn connect(&mut self) -> ProtocolClient {
        self.connect_with_banner(None).await
    }

    async fn connect_with_banner(&mut self, banner: Option<&str>) -> ProtocolClient {
        let mut cmd = match banner {
            Some(noise) => {
                let mut c = Command::new("sh");
                c.arg("-c")
                    .arg("printf '%s\\n' \"$1\"; exec \"$2\" connect")
                    .arg("sh")
                    .arg(noise)
                    .arg(&self.bin);
                c
            }
            None => {
                let mut c = Command::new(&self.bin);
                c.arg("connect");
                c
            }
        };
        self.apply_env_tokio(&mut cmd);
        cmd.stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true);

        let mut child = cmd.spawn().expect("spawn isolated herdr-core connect");
        let stdin = child.stdin.take().unwrap();
        let stdout = child.stdout.take().unwrap();
        let stderr = child.stderr.take().unwrap();
        self.children.push(child);

        ProtocolClient::connect_with_stderr(stdout, stdin, Some(stderr), HandshakeConfig::default())
            .await
            .expect("handshake with isolated herdr-core")
    }

    fn root(&self) -> &Path {
        &self.root
    }
}

impl Drop for IsolatedCore {
    fn drop(&mut self) {
        for child in &mut self.children {
            let _ = child.start_kill();
        }
        let mut stop = std::process::Command::new(&self.bin);
        stop.args(["server", "stop"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        self.apply_env_std(&mut stop);
        let _ = stop.status();
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

#[tokio::test]
async fn handshake_openrpc_lifecycle_and_file_exec_against_isolated_core() {
    let mut env = IsolatedCore::new();
    let client = env
        .connect_with_banner(Some("Remote login banner line"))
        .await;

    assert_eq!(client.banner_lines_skipped(), 1);
    assert_eq!(client.hello().generation, PROTOCOL_GENERATION);
    assert!(client.capabilities().has_feature(FEATURE_FRAMED));
    assert!(client.capabilities().supports_automatic_input());
    assert!(client.capabilities().supports_resize_notifications());
    assert!(client.capabilities().supports_put_chunks());

    let status = client.server_status().await.unwrap();
    assert_eq!(status.core.id, client.hello().core.id);
    assert_eq!(status.live, 0);

    let templates = client.templates_list().await.unwrap();
    assert!(templates.templates.is_empty());

    let machines = client.machine_list().await.unwrap();
    assert!(machines.machines.is_empty());

    // Execute a one-shot command via machine.exec and verify base64 stdout.
    let exec = client
        .machine_exec(&MachineExecParams {
            argv: vec!["printf".into(), "hello-exec".into()],
            ..Default::default()
        })
        .await
        .unwrap();
    assert_eq!(exec.code, Some(0));
    assert_eq!(exec.stdout, "aGVsbG8tZXhlYw=="); // base64("hello-exec")

    // Verify $/cancelRequest terminates an in-flight slow machine.exec process group.
    let pid_file = env.root().join("slow.pid");
    let slow = client
        .start_call(
            "machine.exec",
            &MachineExecParams {
                argv: vec![
                    "sh".into(),
                    "-c".into(),
                    format!("echo $$ > {}; exec sleep 30", pid_file.display()),
                ],
                ..Default::default()
            },
        )
        .unwrap();

    let mut slow_pid: Option<u32> = None;
    for _ in 0..40 {
        if let Ok(text) = std::fs::read_to_string(&pid_file)
            && let Ok(pid) = text.trim().parse::<u32>()
        {
            slow_pid = Some(pid);
            break;
        }
        tokio::time::sleep(Duration::from_millis(25)).await;
    }
    let slow_pid = slow_pid.expect("slow machine.exec should record its pid");
    assert!(Path::new(&format!("/proc/{slow_pid}")).exists());

    slow.cancel_and_drop().unwrap();
    let mut terminated = false;
    for _ in 0..40 {
        if !Path::new(&format!("/proc/{slow_pid}")).exists() {
            terminated = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    assert!(
        terminated,
        "expected $/cancelRequest to terminate slow exec pid {slow_pid}"
    );
    // Control plane remains healthy immediately after cancellation.
    assert!(client.templates_list().await.unwrap().templates.is_empty());

    // Verify file.write, file.read, and file.edit inside the isolated temp dir.
    let sample_file = env.root().join("sample.txt");
    let written = client
        .file_write(&FileWriteParams {
            path: sample_file.to_string_lossy().into_owned(),
            data: "bGluZTEKbGluZTIK".into(), // base64("line1\nline2\n")
            on: None,
            cwd: None,
        })
        .await
        .unwrap();
    assert_eq!(written.bytes, 12);

    let edited = client
        .file_edit(&FileEditParams {
            path: sample_file.to_string_lossy().into_owned(),
            edits: vec![FileEdit {
                old: "line2".into(),
                new: "line2-edited".into(),
            }],
            on: None,
            cwd: None,
        })
        .await
        .unwrap();
    assert_eq!(edited.bytes, 19);

    let read = client
        .file_read(&FileReadParams {
            path: sample_file.to_string_lossy().into_owned(),
            on: None,
            cwd: None,
            offset: Some(1),
            limit: Some(2),
        })
        .await
        .unwrap();
    assert_eq!(read.text, "line1\nline2-edited\n");
    assert_eq!(read.lines, 2);

    // Verify terminal lifecycle: run -> list -> get -> label -> keep -> read -> put -> put_chunks -> kill -> rm.
    let run = client
        .terminal_run(&TerminalRunParams {
            argv: vec![
                "sh".into(),
                "-c".into(),
                "printf 'READY-MARK\\n'; sleep 30".into(),
            ],
            cwd: Some(env.root().to_string_lossy().into_owned()),
            size: Some(InitialSize { cols: 90, rows: 28 }),
            labels: initial_agent_labels(Some("space-1"), Some("tab-1")),
            ..Default::default()
        })
        .await
        .unwrap();
    let addr = run.terminal.address.clone();
    assert_eq!((run.terminal.cols, run.terminal.rows), (90, 28));
    assert_eq!(seen_turn(&run.terminal.labels), Some(0));
    assert_eq!(space_label(&run.terminal.labels), Some("space-1"));
    assert_eq!(tab_label(&run.terminal.labels), Some("tab-1"));

    let list = client
        .terminal_list(&TerminalListParams::default())
        .await
        .unwrap();
    assert!(list.terminals.iter().any(|t| t.address == addr));

    let labeled = client
        .terminal_label(&addr, set_pinned_patch(true))
        .await
        .unwrap();
    assert!(is_pinned(&labeled.labels));

    let kept = client.terminal_keep(&addr, true).await.unwrap();
    assert!(kept.keep);
    let unkept = client.terminal_keep(&addr, false).await.unwrap();
    assert!(!unkept.keep);

    // Wait briefly until READY-MARK appears on screen.
    let mut saw_mark = false;
    for _ in 0..30 {
        let screen = client
            .terminal_read(&TerminalReadParams {
                terminal: addr.clone(),
                lines: 20,
                caller: None,
            })
            .await
            .unwrap();
        if screen.text.contains("READY-MARK") {
            saw_mark = true;
            break;
        }
        tokio::time::sleep(Duration::from_millis(50)).await;
    }
    assert!(
        saw_mark,
        "expected terminal output to appear in terminal.read"
    );

    // Verify single-shot terminal.put and chunked put_begin/chunk/finish.
    let put = client
        .terminal_put(&TerminalPutParams {
            terminal: addr.clone(),
            name: "note.txt".into(),
            data: "aGk=".into(), // base64("hi")
        })
        .await
        .unwrap();
    assert_eq!(put.bytes, 2);
    assert!(put.path.ends_with("note.txt"));

    let transfer_id = "0123456789abcdef0123456789abcdef";
    client
        .terminal_put_begin(&TerminalPutBeginParams {
            terminal: addr.clone(),
            name: "chunked.bin".into(),
            bytes: 6,
            transfer: transfer_id.into(),
        })
        .await
        .unwrap();
    client
        .terminal_put_chunk(&TerminalPutChunkParams {
            transfer: transfer_id.into(),
            offset: 0,
            data: "YWJj".into(), // base64("abc")
        })
        .await
        .unwrap();
    client
        .terminal_put_chunk(&TerminalPutChunkParams {
            transfer: transfer_id.into(),
            offset: 3,
            data: "ZGVm".into(), // base64("def")
        })
        .await
        .unwrap();
    let chunked = client.terminal_put_finish(transfer_id).await.unwrap();
    assert_eq!(chunked.bytes, 6);

    let killed = client.terminal_kill(&addr).await.unwrap();
    assert_eq!(killed.state, "finished");

    let fetched = client.terminal_get(&addr).await.unwrap();
    assert_eq!(fetched.state, "finished");

    let removed = client.terminal_rm(&addr).await.unwrap();
    assert_eq!(removed.removed, addr);

    // Verify terminal.send, terminal.wait(output), terminal.keys, and terminal.interrupt against a live shell.
    let shell_run = client
        .terminal_run(&TerminalRunParams {
            argv: vec!["sh".into()],
            cwd: Some(env.root().to_string_lossy().into_owned()),
            ..Default::default()
        })
        .await
        .unwrap();
    let shell_addr = shell_run.terminal.address;
    let wait_client = client.clone();
    let wait_addr = shell_addr.clone();
    let wait_task = tokio::spawn(async move {
        wait_client
            .terminal_wait(&TerminalWaitParams {
                terminal: Some(wait_addr),
                output: Some("SENT-OK".into()),
                timeout: Some(5.0),
                ..Default::default()
            })
            .await
    });
    tokio::time::sleep(Duration::from_millis(80)).await;
    client
        .terminal_send(&TerminalSendParams {
            terminal: shell_addr.clone(),
            text: "printf '%s%s\\n' 'SENT-' 'OK'; sleep 30".into(),
            force: false,
            only_if: None,
            wait: false,
            timeout: None,
            caller: None,
        })
        .await
        .unwrap();
    let waited = wait_task.await.unwrap().unwrap();
    assert_eq!(waited.reason, "output");

    let interrupted = client
        .terminal_interrupt(&shell_addr, Some(2.0))
        .await
        .unwrap();
    assert!(!interrupted.key.is_empty());

    client
        .terminal_keys(&shell_addr, vec!["ctrl+c".into()])
        .await
        .unwrap();
    client.terminal_kill(&shell_addr).await.unwrap();

    client.server_stop().await.unwrap();
}

#[tokio::test]
async fn attached_pty_stream_observer_mode_and_credit_flow_against_isolated_core() {
    let mut env = IsolatedCore::new();
    let client = env.connect().await;

    let run = client
        .terminal_run(&TerminalRunParams {
            argv: vec!["sh".into()],
            cwd: Some(env.root().to_string_lossy().into_owned()),
            size: Some(InitialSize {
                cols: 100,
                rows: 30,
            }),
            ..Default::default()
        })
        .await
        .unwrap();
    let addr = run.terminal.address;

    let mut active = client
        .terminal_attach(&TerminalAttachParams::interactive(&addr, 100, 30))
        .await
        .unwrap();
    assert!(active.supports_automatic_input());

    let mut observer = client
        .terminal_attach(&TerminalAttachParams::observer(&addr, 40, 12))
        .await
        .unwrap();
    assert!(observer.resize_notifications());

    // Observer must not shrink the terminal away from the active viewer's 100x30 dimensions.
    let snap = client.terminal_get(&addr).await.unwrap();
    assert_eq!((snap.cols, snap.rows), (100, 30));

    // Resizing the active viewer must send a core-to-observer RESIZE frame.
    active.resize(112, 34).unwrap();
    let observed_resize = tokio::time::timeout(Duration::from_secs(5), async {
        while let Some(ev) = observer.recv().await {
            if let TerminalStreamEvent::Resize { cols, rows } = ev
                && (cols, rows) == (112, 34)
            {
                return true;
            }
        }
        false
    })
    .await
    .unwrap();
    assert!(observed_resize, "observer should receive RESIZE(112, 34)");

    // Resumed attach must not steal size from the active 112x34 viewer.
    let mut resumed_params = TerminalAttachParams::interactive(&addr, 50, 20);
    resumed_params.resumed = true;
    let resumed = client.terminal_attach(&resumed_params).await.unwrap();
    let after_resume = client.terminal_get(&addr).await.unwrap();
    assert_eq!((after_resume.cols, after_resume.rows), (112, 34));
    resumed.detach().unwrap();
    observer.detach().unwrap();

    // Stream > 300 KiB (exceeding the initial 256 KiB credit window) through the active PTY stream
    // and ensure credit replenishment delivers all bytes without stalling channel 0 RPCs.
    // Split the sentinel literal in the command so PTY echo does not match before awk finishes.
    active
        .send_input(
            b"awk 'BEGIN { for (i=0; i<4800; i++) printf \"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef\\n\"; print \"FLOW-\" \"END\" }'\n",
        )
        .unwrap();

    let mut total_bytes = 0usize;
    let mut tail = Vec::new();
    let reached_end = tokio::time::timeout(Duration::from_secs(10), async {
        while let Some(ev) = active.recv().await {
            if let TerminalStreamEvent::Data(chunk) = ev {
                total_bytes += chunk.len();
                tail.extend_from_slice(&chunk);
                if tail.len() > 4096 {
                    let drop_n = tail.len() - 4096;
                    tail.drain(..drop_n);
                }
                if String::from_utf8_lossy(&tail).contains("FLOW-END") {
                    return true;
                }
            }
        }
        false
    })
    .await
    .unwrap();

    assert!(
        reached_end,
        "expected to receive full >300 KiB burst through credit replenishment"
    );
    assert!(
        total_bytes > INITIAL_CREDIT_WINDOW as usize,
        "expected {total_bytes} > {INITIAL_CREDIT_WINDOW}"
    );
    // Control plane remains responsive after sustained streaming.
    assert_eq!(client.server_status().await.unwrap().live, 1);

    active.detach().unwrap();
    client.terminal_kill(&addr).await.unwrap();
    client.server_stop().await.unwrap();
}

#[tokio::test]
async fn events_subscribe_osc_7501_status_turn_and_doc_events_against_isolated_core() {
    let mut env = IsolatedCore::new();
    let client = env.connect().await;

    let mut sub = client
        .events_subscribe(&EventsSubscribeParams::default())
        .await
        .unwrap();
    let mut state = EventState::from_snapshot(sub.take_snapshot());

    // Spawn a terminal that emits real OSC 7501 status transitions: working -> blocked -> done.
    let script = concat!(
        "printf '\\033]7501;state=working:app=codex\\033\\\\'; sleep 0.15; ",
        "printf '\\033]7501;state=blocked:kind=permission:progress=50:app=codex\\033\\\\'; sleep 0.15; ",
        "printf '\\033]7501;state=done:app=codex\\033\\\\'; sleep 0.3"
    );
    let run = client
        .terminal_run(&TerminalRunParams {
            argv: vec!["sh".into(), "-c".into(), script.into()],
            cwd: Some(env.root().to_string_lossy().into_owned()),
            labels: initial_agent_labels(None, None),
            ..Default::default()
        })
        .await
        .unwrap();
    let addr = run.terminal.address;

    // Trigger labels and doc events as well.
    client
        .terminal_label(&addr, BTreeMap::from([(LABEL_PINNED.into(), "1".into())]))
        .await
        .unwrap();
    client
        .doc_set(HERDR_APP_DOC, json!({"spaces": []}), 0, None)
        .await
        .unwrap();

    let mut saw_created = false;
    let mut saw_working = false;
    let mut saw_blocked = false;
    let mut saw_done = false;
    let mut saw_turn_increment = false;
    let mut saw_labels = false;
    let mut saw_doc = false;
    let mut saw_finished = false;

    tokio::time::timeout(Duration::from_secs(10), async {
        while !(saw_created
            && saw_working
            && saw_blocked
            && saw_done
            && saw_turn_increment
            && saw_labels
            && saw_doc
            && saw_finished)
        {
            let notif = sub.next().await.expect("event stream ended early").unwrap();
            if let EventNotification::Event(ref ev) = notif {
                match &ev.kind {
                    EventKind::Created(t) if t.address == addr => saw_created = true,
                    EventKind::Status(s) if ev.terminal.as_deref() == Some(addr.as_str()) => {
                        if let Some(st) = &s.status {
                            match st.state {
                                StatusState::Working => saw_working = true,
                                StatusState::Blocked => {
                                    assert_eq!(st.kind, Some(BlockedKind::Permission));
                                    assert_eq!(st.progress, Some(50));
                                    assert_eq!(st.app, "codex");
                                    saw_blocked = true;
                                }
                                StatusState::Done => saw_done = true,
                                _ => {}
                            }
                        }
                    }
                    EventKind::Turn { turn, .. }
                        if ev.terminal.as_deref() == Some(addr.as_str()) && *turn >= 1 =>
                    {
                        saw_turn_increment = true;
                    }
                    EventKind::Labels(l)
                        if ev.terminal.as_deref() == Some(addr.as_str())
                            && is_pinned(&l.labels) =>
                    {
                        saw_labels = true;
                    }
                    EventKind::Doc { name, version } if name == HERDR_APP_DOC && *version == 1 => {
                        saw_doc = true;
                    }
                    EventKind::Finished(_) if ev.terminal.as_deref() == Some(addr.as_str()) => {
                        saw_finished = true;
                    }
                    _ => {}
                }
            }
            state.apply(notif);
        }
    })
    .await
    .expect("expected all real-time core events within timeout");

    let tracked = state
        .terminals()
        .iter()
        .find(|t| t.address == addr)
        .unwrap();
    assert_eq!(tracked.state, "finished");
    assert!(tracked.reported);
    assert!(tracked.turn >= 1);

    sub.close().unwrap();
    client.server_stop().await.unwrap();
}

#[tokio::test]
async fn herdr_app_document_unknown_field_preservation_and_concurrent_cas_against_isolated_core() {
    let mut env = IsolatedCore::new();
    let client_a = env.connect().await;
    let client_b = env.connect().await;

    // Client A writes a document containing desktop-only extension fields at multiple nesting levels.
    let initial_payload = json!({
        "desktop_meta": {"version": 1},
        "spaces": [{
            "id": "s1",
            "name": "repo",
            "folder": "/work/repo",
            "color": "moss",
            "tabs": [{
                "id": "tab1",
                "name": "editor",
                "floating": [{"pane": {"id": "f1", "type": "block", "content": {"terminal": "t9"}}, "rect": [0.1, 0.1, 0.5, 0.5]}],
                "root": {
                    "id": "r1",
                    "type": "row",
                    "gap": 6.0,
                    "children": [
                        {"id": "p1", "type": "block", "content": {"terminal": "t1"}}
                    ]
                }
            }]
        }]
    });
    let set1 = client_a
        .doc_set(HERDR_APP_DOC, initial_payload.clone(), 0, None)
        .await
        .unwrap();
    assert_eq!(set1.version, 1);

    // Force a real CAS conflict against herdr-core: during Client B's first mutator call,
    // Client A advances the document to version 2 before Client B calls doc.set(version=1).
    let client_a_race = client_a.clone();
    let mut attempts = 0usize;
    let (merged, final_version) = {
        let mut raced = false;
        let client_b_loop = client_b.clone();
        loop {
            attempts += 1;
            let got = client_b_loop.doc_get(HERDR_APP_DOC, None).await.unwrap();
            let mut doc = Document::parse_value(&got.value).unwrap();

            if !raced {
                raced = true;
                // Client A concurrently updates space s1's name to trigger version=2.
                let mut doc_a = doc.clone();
                doc_a.spaces[0].name = "repo-renamed-by-desktop".into();
                let set2 = client_a_race
                    .doc_set(
                        HERDR_APP_DOC,
                        serde_json::to_value(&doc_a).unwrap(),
                        got.version,
                        None,
                    )
                    .await
                    .unwrap();
                assert_eq!(set2.version, 2);
            }

            // Client B appends a second space and writes with stale version first; must get conflict.
            if doc.spaces.iter().all(|s| s.id != "s2") {
                doc.spaces.push(SharedSpace {
                    id: "s2".into(),
                    name: "mobile-space".into(),
                    folder: "/work/mobile".into(),
                    tabs: vec![SharedTab {
                        id: "tab2".into(),
                        name: "agent".into(),
                        root: LayoutNode::terminal("p2", "t2"),
                        rest: Map::new(),
                    }],
                    rest: Map::new(),
                });
            }
            match client_b_loop
                .doc_set(
                    HERDR_APP_DOC,
                    serde_json::to_value(&doc).unwrap(),
                    got.version,
                    None,
                )
                .await
            {
                Ok(saved) => break (doc, saved.version),
                Err(ProtocolError::Rpc(err)) if err.is_conflict() => continue,
                Err(err) => panic!("unexpected doc.set error: {err}"),
            }
        }
    };
    assert_eq!(attempts, 2);
    assert_eq!(final_version, 3);
    assert_eq!(merged.spaces.len(), 2);

    // Also exercise update_herdr_app_doc helper directly against live core.
    let (_updated, v4) = update_herdr_app_doc(&client_b, None, DocCasConfig::default(), |doc| {
        doc.spaces[1].name = "mobile-space-updated".into();
        CasDecision::Commit
    })
    .await
    .unwrap();
    assert_eq!(v4, 4);

    // Verify every unknown field written by Client A survived all round-trips intact.
    let final_raw = client_a.doc_get(HERDR_APP_DOC, None).await.unwrap();
    assert_eq!(final_raw.version, 4);
    assert_eq!(final_raw.value["desktop_meta"], json!({"version": 1}));
    assert_eq!(
        final_raw.value["spaces"][0]["name"],
        "repo-renamed-by-desktop"
    );
    assert_eq!(final_raw.value["spaces"][0]["color"], "moss");
    assert_eq!(
        final_raw.value["spaces"][0]["tabs"][0]["floating"],
        initial_payload["spaces"][0]["tabs"][0]["floating"]
    );
    assert_eq!(final_raw.value["spaces"][0]["tabs"][0]["root"]["gap"], 6.0);
    assert_eq!(final_raw.value["spaces"][1]["name"], "mobile-space-updated");

    client_a.server_stop().await.unwrap();
}

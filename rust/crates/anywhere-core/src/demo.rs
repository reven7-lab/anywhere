//! In-memory offline `DemoTransport` implementing `CoreTransport` for zero-special-casing demo mode.

use crate::error::CoreError;
use crate::transport::{
    AttachedSink, AttachedStreamHandle, BoxFuture, CancellableCall, CoreTransport,
    EventStreamHandle, conflict_rpc_error,
};
use anywhere_protocol::{
    AttachResult, BlockedKind, Capabilities, CoreEvent, CoreInfo, Display, DocGetResult,
    DocSetResult, Document, EventKind, EventNotification, EventsSubscribeParams, ExecResult,
    FEATURE_ATTACH, FEATURE_AUTOMATIC_INPUT, FEATURE_EVENTS, FEATURE_FRAMED, FEATURE_PUT_CHUNKS,
    FEATURE_RESIZE_NOTIFICATIONS, FEATURE_SHELL, FEATURE_STATUS, FileReadParams, FileReadResult,
    HERDR_APP_DOC, HelloResult, InterruptResult, KeysResult, LabelsEventData, LayoutNode,
    ListResult, Machine, MachineAddParams, MachineExecParams, MachineListResult,
    PROTOCOL_GENERATION, PutBeginResult, PutPieceResult, PutResult, REQUIRED_METHODS, ReadResult,
    RemoveResult, RunResult, SendResult, SharedSpace, SharedTab, Status, StatusEventData,
    StatusResult, StatusState, StopResult, SubscribeResult, TemplateInfo, TemplatesResult,
    Terminal, TerminalAttachParams, TerminalListParams, TerminalPutBeginParams,
    TerminalPutChunkParams, TerminalPutParams, TerminalReadParams, TerminalRunParams,
    TerminalSendParams, TerminalStreamEvent, TerminalWaitParams, WaitResult,
    negotiate_capabilities,
};
use base64::Engine;
use serde_json::{Map, Value, json};
use std::collections::{BTreeMap, HashMap};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::sync::{Arc, Mutex};
use tokio::sync::mpsc;

/// Stable machine identifier used when demo mode is enabled.
pub const DEMO_MACHINE_ID: &str = "demo-studio";
/// Stable Core identity reported by `DemoTransport`.
pub const DEMO_CORE_ID: &str = "core-demo-studio-001";

struct DemoInner {
    seq: u64,
    next_term_id: u64,
    terminals: BTreeMap<String, Terminal>,
    screens: HashMap<String, Vec<u8>>,
    files: BTreeMap<String, String>,
    committed: bool,
    doc_value: Value,
    doc_version: u64,
    event_subs: Vec<mpsc::UnboundedSender<Result<EventNotification, CoreError>>>,
    pty_subs: HashMap<String, Vec<mpsc::UnboundedSender<TerminalStreamEvent>>>,
    transfers: HashMap<String, (String, String, Vec<u8>)>,
}

/// Complete offline `herdr-core` simulator implementing `CoreTransport`.
pub struct DemoTransport {
    hello: HelloResult,
    capabilities: Capabilities,
    closed: AtomicBool,
    next_channel: AtomicU32,
    inner: Arc<Mutex<DemoInner>>,
}

struct DemoAttachedSink {
    terminal: String,
    inner: Arc<Mutex<DemoInner>>,
}

impl AttachedSink for DemoAttachedSink {
    fn send_input(&self, bytes: &[u8]) -> Result<(), CoreError> {
        let text = String::from_utf8_lossy(bytes);
        let mut inner = self.inner.lock().unwrap();
        let reply = format!("\r\n\x1b[36m> {}\x1b[0m\r\n", text.trim_end());
        inner.append_screen(&self.terminal, reply.as_bytes());
        if text.contains('\r') || text.contains('\n') || text.trim() == "1" {
            inner.simulate_agent_turn(&self.terminal, text.trim());
        }
        Ok(())
    }

    fn send_automatic_input(&self, _bytes: &[u8]) -> Result<(), CoreError> {
        Ok(())
    }

    fn resize(&self, cols: u16, rows: u16) -> Result<(), CoreError> {
        let mut inner = self.inner.lock().unwrap();
        if let Some(term) = inner.terminals.get_mut(&self.terminal) {
            term.cols = cols;
            term.rows = rows;
        }
        inner.broadcast_pty(&self.terminal, TerminalStreamEvent::Resize { cols, rows });
        Ok(())
    }

    fn focus(&self, _focused: bool) -> Result<(), CoreError> {
        Ok(())
    }

    fn send_facts(&self, _display: &Display) -> Result<(), CoreError> {
        Ok(())
    }

    fn detach(&self) -> Result<(), CoreError> {
        Ok(())
    }
}

impl Default for DemoTransport {
    fn default() -> Self {
        Self::new()
    }
}

impl DemoTransport {
    pub fn new() -> Self {
        let hello = HelloResult {
            generation: PROTOCOL_GENERATION,
            version: "0.1.22".into(),
            core: CoreInfo {
                id: DEMO_CORE_ID.into(),
                name: "studio".into(),
            },
            framed: true,
            methods: REQUIRED_METHODS.iter().map(|s| (*s).to_owned()).collect(),
            features: vec![
                FEATURE_FRAMED.into(),
                FEATURE_ATTACH.into(),
                FEATURE_EVENTS.into(),
                FEATURE_STATUS.into(),
                FEATURE_SHELL.into(),
                FEATURE_RESIZE_NOTIFICATIONS.into(),
                FEATURE_AUTOMATIC_INPUT.into(),
                FEATURE_PUT_CHUNKS.into(),
            ],
            keeps_running_after_logout: Some(true),
            logout_linger_user: None,
            login_session: None,
        };
        let capabilities = negotiate_capabilities(&hello, REQUIRED_METHODS)
            .expect("demo hello capabilities must be valid");
        Self {
            hello,
            capabilities,
            closed: AtomicBool::new(false),
            next_channel: AtomicU32::new(1),
            inner: Arc::new(Mutex::new(DemoInner::seeded())),
        }
    }
}

impl DemoInner {
    fn seeded() -> Self {
        let mut terminals = BTreeMap::new();
        let mut screens = HashMap::new();

        let now_ms = now_unix_ms();

        // t1: Needs you (blocked permission prompt with diff)
        let mut t1 = demo_terminal(
            "t1",
            Some("RetryPolicy optional jitter"),
            "/home/demo/lumen-api",
            vec!["claude"],
            Some(Status {
                state: StatusState::Blocked,
                kind: Some(BlockedKind::Permission),
                progress: None,
                app: "claude-code".into(),
                title: "Approve edit to src/retry.py".into(),
                msg: "Allow editing src/retry.py?".into(),
            }),
            2,
            Some(1),
            BTreeMap::from([
                ("herdr.space".into(), "s-lumen".into()),
                ("herdr.tab".into(), "tb-retry".into()),
                ("herdr.seen".into(), "1".into()),
            ]),
            None,
            now_ms.saturating_sub(2 * 60_000),
        );
        t1.title = "RetryPolicy optional jitter".into();
        t1.reported = true;
        terminals.insert("t1".into(), t1);
        screens.insert(
            "t1".into(),
            concat!(
                "\x1b[1;37mClaude Code\x1b[0m · lumen-api (main)\r\n",
                "\x1b[90m── Edit src/retry.py ─────────────────────────────\x1b[0m\r\n",
                "\x1b[31m-    delay = self.base_delay * (2 ** attempt)\x1b[0m\r\n",
                "\x1b[32m+    delay = self.base_delay * (2 ** attempt)\x1b[0m\r\n",
                "\x1b[32m+    if self.jitter:\x1b[0m\r\n",
                "\x1b[32m+        delay += random.uniform(0, self.base_delay)\x1b[0m\r\n",
                "\r\n\x1b[33mDo you want to make this edit to src/retry.py?\x1b[0m\r\n",
                "  > 1. Yes\r\n",
                "    2. Yes, and allow edits during this session\r\n",
                "    3. No\r\n"
            )
            .as_bytes()
            .to_vec(),
        );

        // t2: Done (unread turn 3 > seen 2)
        let mut t2 = demo_terminal(
            "t2",
            Some("Flaky billing retry test"),
            "/home/demo/lumen-api",
            vec!["codex", "--no-daemon"],
            Some(Status {
                state: StatusState::Done,
                kind: None,
                progress: None,
                app: "codex".into(),
                title: "Flaky billing retry test".into(),
                msg: "All 28 retry tests passing".into(),
            }),
            3,
            Some(2),
            BTreeMap::from([
                ("herdr.space".into(), "s-lumen".into()),
                ("herdr.tab".into(), "tb-retry".into()),
                ("herdr.seen".into(), "2".into()),
            ]),
            None,
            now_ms.saturating_sub(6 * 60_000),
        );
        t2.title = "Flaky billing retry test".into();
        t2.reported = true;
        terminals.insert("t2".into(), t2);
        screens.insert(
            "t2".into(),
            concat!(
                "\x1b[1;32m✓ Ran pytest tests/test_retry.py\x1b[0m\r\n",
                "28 passed in 1.42s\r\n",
                "Refactored clock injection in tests/test_retry.py:42\r\n",
                "\x1b[90m* Cooked for 15s · done\x1b[0m\r\n> "
            )
            .as_bytes()
            .to_vec(),
        );

        // t3: Plain shell pane inside tb-retry
        let t3 = demo_terminal(
            "t3",
            Some("zsh"),
            "/home/demo/lumen-api",
            vec!["/bin/zsh"],
            None,
            0,
            Some(0),
            BTreeMap::from([
                ("herdr.space".into(), "s-lumen".into()),
                ("herdr.tab".into(), "tb-retry".into()),
                ("herdr.seen".into(), "0".into()),
            ]),
            None,
            now_ms.saturating_sub(14 * 60_000),
        );
        terminals.insert("t3".into(), t3);
        screens.insert(
            "t3".into(),
            b"demo@studio ~/lumen-api (main) % git status -sb\r\n## main...origin/main\r\n M src/retry.py\r\n M tests/test_retry.py\r\n".to_vec(),
        );

        // t4: Sub-agent of t1 (Working, no pane of its own yet)
        let mut t4 = demo_terminal(
            "t4",
            Some("regression-check"),
            "/home/demo/lumen-api",
            vec!["pi"],
            Some(Status {
                state: StatusState::Working,
                kind: None,
                progress: Some(40),
                app: "pi".into(),
                title: "Running integration matrix".into(),
                msg: "Checking billing webhooks".into(),
            }),
            0,
            None,
            BTreeMap::new(),
            Some("t1".into()),
            now_ms.saturating_sub(90_000),
        );
        t4.keep = false;
        t4.reported = true;
        terminals.insert("t4".into(), t4);
        screens.insert(
            "t4".into(),
            b"\x1b[34m[sub-agent pi]\x1b[0m Running regression matrix (40%)...\r\n".to_vec(),
        );

        // t5: Working agent in nested worktree space
        let mut t5 = demo_terminal(
            "t5",
            Some("Jitter backoff experiment"),
            "/home/demo/.herdr/worktrees/lumen-api/jitter",
            vec!["pi"],
            Some(Status {
                state: StatusState::Working,
                kind: None,
                progress: Some(65),
                app: "pi".into(),
                title: "Benchmarking exponential jitter".into(),
                msg: "Running 10k simulations".into(),
            }),
            1,
            Some(1),
            BTreeMap::from([
                ("herdr.space".into(), "s-lumen-wt".into()),
                ("herdr.tab".into(), "tb-wt".into()),
                ("herdr.seen".into(), "1".into()),
            ]),
            None,
            now_ms.saturating_sub(4 * 60_000),
        );
        t5.reported = true;
        terminals.insert("t5".into(), t5);
        screens.insert(
            "t5".into(),
            b"\x1b[36mpi\x1b[0m Benchmarking jitter distributions [######....] 65%\r\n".to_vec(),
        );

        // t6: Idle agent in second repo space
        let mut t6 = demo_terminal(
            "t6",
            Some("Terminal viewport"),
            "/home/demo/anywhere-mobile",
            vec!["codex"],
            Some(Status {
                state: StatusState::Idle,
                kind: None,
                progress: None,
                app: "codex".into(),
                title: "Terminal viewport".into(),
                msg: String::new(),
            }),
            1,
            Some(1),
            BTreeMap::from([
                ("herdr.space".into(), "s-mobile".into()),
                ("herdr.tab".into(), "tb-ui".into()),
                ("herdr.seen".into(), "1".into()),
            ]),
            None,
            now_ms.saturating_sub(28 * 60_000),
        );
        t6.reported = true;
        terminals.insert("t6".into(), t6);
        screens.insert(
            "t6".into(),
            b"codex ready in /home/demo/anywhere-mobile\r\n> ".to_vec(),
        );

        let doc = Document {
            spaces: vec![
                SharedSpace {
                    id: "s-lumen".into(),
                    name: "lumen-api".into(),
                    folder: "/home/demo/lumen-api".into(),
                    tabs: vec![SharedTab {
                        id: "tb-retry".into(),
                        name: "agents".into(),
                        root: LayoutNode::row(
                            "tb-retry",
                            vec![
                                LayoutNode::terminal("p1", "t1"),
                                LayoutNode::column(
                                    "split-r",
                                    vec![
                                        LayoutNode::terminal("p2", "t2"),
                                        LayoutNode::terminal("p3", "t3"),
                                    ],
                                ),
                            ],
                        ),
                        rest: Map::new(),
                    }],
                    rest: Map::from_iter([("color".into(), json!("indigo"))]),
                },
                SharedSpace {
                    id: "s-lumen-wt".into(),
                    name: "jitter".into(),
                    folder: "/home/demo/.herdr/worktrees/lumen-api/jitter".into(),
                    tabs: vec![SharedTab {
                        id: "tb-wt".into(),
                        name: "bench".into(),
                        root: LayoutNode::row("tb-wt", vec![LayoutNode::terminal("p5", "t5")]),
                        rest: Map::new(),
                    }],
                    rest: Map::from_iter([
                        ("color".into(), json!("teal")),
                        ("worktree_parent".into(), json!("s-lumen")),
                    ]),
                },
                SharedSpace {
                    id: "s-mobile".into(),
                    name: "anywhere-mobile".into(),
                    folder: "/home/demo/anywhere-mobile".into(),
                    tabs: vec![SharedTab {
                        id: "tb-ui".into(),
                        name: "viewport".into(),
                        root: LayoutNode::row("tb-ui", vec![LayoutNode::terminal("p6", "t6")]),
                        rest: Map::from_iter([]),
                    }],
                    rest: Map::from_iter([("color".into(), json!("moss"))]),
                },
            ],
            rest: Map::new(),
        };

        let files = BTreeMap::from([
            (
                "/home/demo/lumen-api/README.md".into(),
                "# lumen-api\n\nBilling & retry service demo workspace.\n".into(),
            ),
            (
                "/home/demo/lumen-api/src/retry.py".into(),
                "import random\n\nclass RetryPolicy:\n    def __init__(self, base_delay: float = 0.5, jitter: bool = True):\n        self.base_delay = base_delay\n        self.jitter = jitter\n\n    def compute_delay(self, attempt: int) -> float:\n        delay = self.base_delay * (2 ** attempt)\n        if self.jitter:\n            delay += random.uniform(0, self.base_delay)\n        return delay\n".into(),
            ),
            (
                "/home/demo/lumen-api/tests/test_retry.py".into(),
                "from src.retry import RetryPolicy\n\ndef test_retries_then_succeeds():\n    policy = RetryPolicy(base_delay=0.25, jitter=False)\n    assert policy.compute_delay(2) == 1.0\n".into(),
            ),
        ]);

        Self {
            seq: 1,
            next_term_id: 7,
            terminals,
            screens,
            files,
            committed: false,
            doc_value: serde_json::to_value(&doc).unwrap(),
            doc_version: 1,
            event_subs: Vec::new(),
            pty_subs: HashMap::new(),
            transfers: HashMap::new(),
        }
    }

    fn emit_event(&mut self, terminal: Option<String>, kind: EventKind) {
        self.seq += 1;
        let ev = EventNotification::Event(CoreEvent {
            seq: self.seq,
            terminal,
            machine: None,
            kind,
        });
        self.event_subs.retain(|tx| tx.send(Ok(ev.clone())).is_ok());
    }

    fn broadcast_pty(&mut self, addr: &str, ev: TerminalStreamEvent) {
        if let Some(subs) = self.pty_subs.get_mut(addr) {
            subs.retain(|tx| tx.send(ev.clone()).is_ok());
        }
    }

    fn append_screen(&mut self, addr: &str, bytes: &[u8]) {
        self.screens
            .entry(addr.to_owned())
            .or_default()
            .extend_from_slice(bytes);
        self.broadcast_pty(addr, TerminalStreamEvent::Data(bytes.to_vec()));
    }

    fn simulate_agent_turn(&mut self, addr: &str, prompt: &str) {
        let Some(term) = self.terminals.get_mut(addr) else {
            return;
        };
        let app = term
            .status
            .as_ref()
            .map(|s| s.app.clone())
            .unwrap_or_else(|| "pi".into());
        let next_turn = term.turn + 1;
        let done_status = Status {
            state: StatusState::Done,
            kind: None,
            progress: None,
            app,
            title: term.title.clone(),
            msg: format!("Completed response for: {prompt}"),
        };
        term.status = Some(done_status.clone());
        term.turn = next_turn;
        term.reported = true;
        let msg = format!(
            "\x1b[32m✓ Applied update for {:?}\x1b[0m\r\n",
            prompt
        );
        self.append_screen(addr, msg.as_bytes());
        self.emit_event(
            Some(addr.to_owned()),
            EventKind::Status(StatusEventData {
                status: Some(done_status),
                records: BTreeMap::new(),
                reported: true,
                status_ms: Some(now_unix_ms()),
            }),
        );
        self.emit_event(
            Some(addr.to_owned()),
            EventKind::Turn {
                turn: next_turn,
                state: Some(StatusState::Done),
            },
        );
    }

    fn handle_exec(&mut self, params: &MachineExecParams) -> ExecResult {
        let b64 = |s: &str| base64::engine::general_purpose::STANDARD.encode(s.as_bytes());
        let argv = &params.argv;
        let joined = argv.join(" ");

        // Known agents probe
        if joined.contains("herdr-check-complete") {
            let out = "herdr-has:claude\nherdr-has:codex\nherdr-has:pi\n\nherdr-check-complete\n";
            return ok_exec(b64(out));
        }

        if joined == "sh -c printf %s \"$HOME\"" {
            return ok_exec(b64("/home/demo"));
        }

        // Files directory listing script
        if argv.first().map(String::as_str) == Some("sh")
            && argv.get(2).is_some_and(|s| s.contains("printf \"%s\\0%s\\0\""))
        {
            let dir = argv.get(4).map(String::as_str).unwrap_or("/home/demo/lumen-api");
            let trimmed = dir.trim_end_matches('/');
            let mut entries = BTreeMap::<String, bool>::new();
            for path in self.files.keys() {
                if let Some(rest) = path.strip_prefix(&format!("{trimmed}/")) {
                    if let Some((first, _)) = rest.split_once('/') {
                        entries.insert(first.to_owned(), true);
                    } else {
                        entries.insert(rest.to_owned(), false);
                    }
                }
            }
            let mut out = String::new();
            for (name, is_dir) in entries {
                out.push_str(if is_dir { "d" } else { "f" });
                out.push('\0');
                out.push_str(&name);
                out.push('\0');
            }
            return ok_exec(b64(&out));
        }

        // Git commands
        if argv.first().map(String::as_str) == Some("git") {
            if joined.contains("rev-parse --show-toplevel") {
                return ok_exec(b64("/home/demo/lumen-api\n"));
            }
            if joined.contains("--git-common-dir") {
                return ok_exec(b64("/home/demo/lumen-api/.git\n"));
            }
            if joined.contains("rev-parse --abbrev-ref HEAD") {
                return ok_exec(b64("main\n"));
            }
            if joined.contains("rev-list --left-right --count") {
                return ok_exec(b64("0\t2\n"));
            }
            if joined.contains("rev-parse --verify HEAD") {
                return ok_exec(b64("a1b2c3d4e5f6\n"));
            }
            if joined.contains("status --porcelain") {
                if self.committed {
                    return ok_exec(b64(""));
                }
                if joined.contains("-z") {
                    return ok_exec(b64(" M src/retry.py\0 M tests/test_retry.py\0"));
                }
                return ok_exec(b64(" M src/retry.py\n M tests/test_retry.py\n"));
            }
            if joined.contains("--numstat") {
                if self.committed {
                    return ok_exec(b64(""));
                }
                return ok_exec(b64("4\t1\tsrc/retry.py\x003\t1\ttests/test_retry.py\0"));
            }
            if joined.contains(" diff ") {
                let diff = concat!(
                    "diff --git a/src/retry.py b/src/retry.py\n",
                    "--- a/src/retry.py\n",
                    "+++ b/src/retry.py\n",
                    "@@ -6,3 +6,6 @@ class RetryPolicy:\n",
                    "     def compute_delay(self, attempt: int) -> float:\n",
                    "-        return self.base_delay * (2 ** attempt)\n",
                    "+        delay = self.base_delay * (2 ** attempt)\n",
                    "+        if self.jitter:\n",
                    "+            delay += random.uniform(0, self.base_delay)\n",
                    "+        return delay\n",
                );
                return ok_exec(b64(diff));
            }
            if argv.get(1).map(String::as_str) == Some("add") {
                return ok_exec(b64(""));
            }
            if argv.get(1).map(String::as_str) == Some("commit") {
                self.committed = true;
                return ok_exec(b64("[main 9f8e7d6] Demo commit\n 2 files changed, 7 insertions(+), 2 deletions(-)\n"));
            }
            if joined.contains("worktree list --porcelain") {
                let wt = concat!(
                    "worktree /home/demo/lumen-api\n",
                    "HEAD a1b2c3d4e5f6\n",
                    "branch refs/heads/main\n\n",
                    "worktree /home/demo/.herdr/worktrees/lumen-api/jitter\n",
                    "HEAD b2c3d4e5f6a1\n",
                    "branch refs/heads/feat/jitter\n",
                );
                return ok_exec(b64(wt));
            }
            if joined.contains("for-each-ref") {
                return ok_exec(b64("main\t1760000000\nfeat/jitter\t1760003600\n"));
            }
        }

        if joined.contains("uname") {
            return ok_exec(b64("Linux\n/home/demo/.local/bin/herdr-core\n"));
        }

        ok_exec(b64(""))
    }
}

fn ok_exec(stdout_b64: String) -> ExecResult {
    ExecResult {
        code: Some(0),
        signal: None,
        stdout: stdout_b64,
        stderr: String::new(),
        truncated: false,
        timed_out: false,
        ms: 4,
    }
}

fn now_unix_ms() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as u64)
        .unwrap_or(1_700_000_000_000)
}

#[allow(clippy::too_many_arguments)]
fn demo_terminal(
    address: &str,
    name: Option<&str>,
    cwd: &str,
    argv: Vec<&str>,
    status: Option<Status>,
    turn: u64,
    _seen: Option<u64>,
    labels: BTreeMap<String, String>,
    parent: Option<String>,
    status_ms: u64,
) -> Terminal {
    Terminal {
        address: address.to_owned(),
        name: name.map(str::to_owned),
        labels,
        argv: argv.into_iter().map(str::to_owned).collect(),
        cwd: cwd.to_owned(),
        identity: String::new(),
        state: "live".into(),
        pid: Some(1000),
        exit_code: None,
        signal: None,
        reason: None,
        created_ms: status_ms.saturating_sub(30_000),
        finished_ms: None,
        screen: "exact".into(),
        cols: 120,
        rows: 36,
        title: name.unwrap_or("").to_owned(),
        keep: true,
        rm: false,
        parent,
        notify: false,
        die_with_parent: false,
        template: None,
        first_message: None,
        submit: None,
        stop: None,
        paste_gap_ms: None,
        status,
        status_ms: Some(status_ms),
        records: BTreeMap::new(),
        reported: false,
        turn,
        foreground: None,
    }
}

impl CoreTransport for DemoTransport {
    fn hello(&self) -> &HelloResult {
        &self.hello
    }

    fn capabilities(&self) -> &Capabilities {
        &self.capabilities
    }

    fn is_closed(&self) -> bool {
        self.closed.load(Ordering::SeqCst)
    }

    fn last_inbound_elapsed_ms(&self) -> u64 {
        0
    }

    fn open_events(
        &self,
        _params: EventsSubscribeParams,
    ) -> BoxFuture<'_, Result<EventStreamHandle, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let (tx, rx) = mpsc::unbounded_channel();
        inner.event_subs.push(tx);
        let snap = SubscribeResult {
            seq: inner.seq,
            terminals: inner.terminals.values().cloned().collect(),
            channel: Some(self.next_channel.fetch_add(1, Ordering::Relaxed)),
        };
        Box::pin(async move { Ok(EventStreamHandle::new(snap, rx, None)) })
    }

    fn attach_terminal(
        &self,
        params: &TerminalAttachParams,
    ) -> BoxFuture<'_, Result<AttachedStreamHandle, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let Some(term) = inner.terminals.get(&params.terminal).cloned() else {
            return Box::pin(async { Err(CoreError::TerminalNotFound("unknown demo terminal".into())) });
        };
        let (tx, rx) = mpsc::unbounded_channel();
        if let Some(buf) = inner.screens.get(&params.terminal).cloned()
            && !buf.is_empty()
        {
            let _ = tx.send(TerminalStreamEvent::Data(buf));
        }
        inner
            .pty_subs
            .entry(params.terminal.clone())
            .or_default()
            .push(tx);
        let channel = self.next_channel.fetch_add(1, Ordering::Relaxed);
        let sink = Arc::new(DemoAttachedSink {
            terminal: params.terminal.clone(),
            inner: Arc::clone(&self.inner),
        });
        let result = AttachResult {
            channel,
            terminal: term,
            resize_notifications: params.resize_notifications,
            automatic_input: true,
        };
        Box::pin(async move { Ok(AttachedStreamHandle::new(result, true, rx, sink)) })
    }

    fn terminal_list(
        &self,
        params: &TerminalListParams,
    ) -> BoxFuture<'_, Result<ListResult, CoreError>> {
        let inner = self.inner.lock().unwrap();
        let terminals = inner
            .terminals
            .values()
            .filter(|t| params.all || t.state == "live")
            .cloned()
            .collect();
        Box::pin(async move {
            Ok(ListResult {
                terminals,
                hidden_finished: 0,
                machines: Vec::new(),
            })
        })
    }

    fn terminal_get(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let res = self
            .inner
            .lock()
            .unwrap()
            .terminals
            .get(terminal)
            .cloned()
            .ok_or_else(|| CoreError::TerminalNotFound(terminal.to_owned()));
        Box::pin(async move { res })
    }

    fn terminal_run(
        &self,
        params: &TerminalRunParams,
    ) -> BoxFuture<'_, Result<RunResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let id = inner.next_term_id;
        inner.next_term_id += 1;
        let addr = format!("t{id}");
        let argv_refs: Vec<&str> = params.argv.iter().map(String::as_str).collect();
        let mut term = demo_terminal(
            &addr,
            params.name.as_deref(),
            params.cwd.as_deref().unwrap_or("/home/demo/lumen-api"),
            if argv_refs.is_empty() {
                vec!["/bin/zsh"]
            } else {
                argv_refs
            },
            None,
            0,
            Some(0),
            params.labels.clone(),
            params.parent.clone(),
            now_unix_ms(),
        );
        term.keep = params.keep;
        if let Some(sz) = params.size {
            term.cols = sz.cols;
            term.rows = sz.rows;
        }
        inner.terminals.insert(addr.clone(), term.clone());
        inner.screens.insert(
            addr.clone(),
            format!("Started demo session {addr} in {}\r\n$ ", term.cwd).into_bytes(),
        );
        inner.emit_event(Some(addr), EventKind::Created(Box::new(term.clone())));
        Box::pin(async move {
            Ok(RunResult {
                terminal: term,
                output: None,
                wait: None,
            })
        })
    }

    fn terminal_send(
        &self,
        params: &TerminalSendParams,
    ) -> BoxFuture<'_, Result<SendResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        if !inner.terminals.contains_key(&params.terminal) {
            return Box::pin(async { Err(CoreError::TerminalNotFound("unknown terminal".into())) });
        }
        inner.simulate_agent_turn(&params.terminal, &params.text);
        let turn = inner.terminals[&params.terminal].turn;
        Box::pin(async move {
            Ok(SendResult {
                started: Some(true),
                status: Some("done".into()),
                turn,
                wait: None,
            })
        })
    }

    fn terminal_keys(
        &self,
        terminal: &str,
        keys: Vec<String>,
    ) -> BoxFuture<'_, Result<KeysResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        if !inner.terminals.contains_key(terminal) {
            return Box::pin(async { Err(CoreError::TerminalNotFound("unknown terminal".into())) });
        }
        let summary = keys.join(" ");
        if keys.iter().any(|k| k == "enter" || k == "1") {
            inner.simulate_agent_turn(terminal, &summary);
        } else {
            let line = format!("\x1b[90m[keys: {summary}]\x1b[0m\r\n");
            inner.append_screen(terminal, line.as_bytes());
        }
        let turn = inner.terminals[terminal].turn;
        Box::pin(async move {
            Ok(KeysResult {
                status: Some("idle".into()),
                turn,
            })
        })
    }

    fn terminal_interrupt(
        &self,
        terminal: &str,
        _timeout: Option<f64>,
    ) -> BoxFuture<'_, Result<InterruptResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        if let Some(term) = inner.terminals.get_mut(terminal) {
            if let Some(st) = &mut term.status {
                st.state = StatusState::Idle;
                st.kind = None;
            }
            let st_clone = term.status.clone();
            inner.append_screen(terminal, b"^C\r\n");
            inner.emit_event(
                Some(terminal.to_owned()),
                EventKind::Status(StatusEventData {
                    status: st_clone,
                    records: BTreeMap::new(),
                    reported: true,
                    status_ms: Some(now_unix_ms()),
                }),
            );
        }
        Box::pin(async {
            Ok(InterruptResult {
                outcome: "interrupted".into(),
                key: "ctrl+c".into(),
            })
        })
    }

    fn terminal_kill(&self, terminal: &str) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            term.state = "finished".into();
            let clone = term.clone();
            inner.emit_event(
                Some(terminal.to_owned()),
                EventKind::Finished(Default::default()),
            );
            Ok(clone)
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_remove(&self, terminal: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        inner.terminals.remove(terminal);
        inner.screens.remove(terminal);
        inner.emit_event(Some(terminal.to_owned()), EventKind::Removed);
        let removed = terminal.to_owned();
        Box::pin(async move { Ok(RemoveResult { removed }) })
    }

    fn terminal_keep(
        &self,
        terminal: &str,
        keep: bool,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            term.keep = keep;
            let clone = term.clone();
            inner.emit_event(Some(terminal.to_owned()), EventKind::Keep { keep });
            Ok(clone)
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_wait(
        &self,
        params: &TerminalWaitParams,
    ) -> BoxFuture<'_, Result<WaitResult, CoreError>> {
        let terminal = params.terminal.clone().unwrap_or_default();
        Box::pin(async move {
            Ok(WaitResult {
                terminal,
                ended: false,
                reason: "done".into(),
                status: Some("done".into()),
                exit_code: None,
                signal: None,
                turn: 1,
                from: None,
                children: Vec::new(),
            })
        })
    }

    fn terminal_put(
        &self,
        params: &TerminalPutParams,
    ) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let decoded = base64::engine::general_purpose::STANDARD
            .decode(&params.data)
            .unwrap_or_default();
        let path = format!("/tmp/demo-uploads/{}", params.name);
        let bytes = decoded.len();
        Box::pin(async move { Ok(PutResult { path, bytes }) })
    }

    fn terminal_put_begin(
        &self,
        params: &TerminalPutBeginParams,
    ) -> BoxFuture<'_, Result<PutBeginResult, CoreError>> {
        self.inner.lock().unwrap().transfers.insert(
            params.transfer.clone(),
            (params.terminal.clone(), params.name.clone(), Vec::new()),
        );
        let transfer = params.transfer.clone();
        Box::pin(async move { Ok(PutBeginResult { transfer }) })
    }

    fn terminal_put_chunk(
        &self,
        params: &TerminalPutChunkParams,
    ) -> BoxFuture<'_, Result<PutPieceResult, CoreError>> {
        let decoded = base64::engine::general_purpose::STANDARD
            .decode(&params.data)
            .unwrap_or_default();
        let bytes = decoded.len();
        if let Some((_, _, buf)) = self.inner.lock().unwrap().transfers.get_mut(&params.transfer) {
            buf.extend_from_slice(&decoded);
        }
        Box::pin(async move { Ok(PutPieceResult { bytes }) })
    }

    fn terminal_put_finish(&self, transfer: &str) -> BoxFuture<'_, Result<PutResult, CoreError>> {
        let Some((_, name, data)) = self.inner.lock().unwrap().transfers.remove(transfer) else {
            return Box::pin(async { Err(CoreError::InvalidOperation("missing transfer".into())) });
        };
        let path = format!("/tmp/demo-uploads/{name}");
        let bytes = data.len();
        Box::pin(async move { Ok(PutResult { path, bytes }) })
    }

    fn terminal_put_abort(&self, transfer: &str) -> BoxFuture<'_, Result<(), CoreError>> {
        self.inner.lock().unwrap().transfers.remove(transfer);
        Box::pin(async { Ok(()) })
    }

    fn terminal_label(
        &self,
        terminal: &str,
        labels: BTreeMap<String, String>,
    ) -> BoxFuture<'_, Result<Terminal, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        let res = if let Some(term) = inner.terminals.get_mut(terminal) {
            for (k, v) in labels {
                if v.is_empty() {
                    term.labels.remove(&k);
                } else {
                    term.labels.insert(k, v);
                }
            }
            let clone = term.clone();
            inner.emit_event(
                Some(terminal.to_owned()),
                EventKind::Labels(LabelsEventData {
                    labels: clone.labels.clone(),
                    record: Some(Box::new(clone.clone())),
                }),
            );
            Ok(clone)
        } else {
            Err(CoreError::TerminalNotFound(terminal.to_owned()))
        };
        Box::pin(async move { res })
    }

    fn terminal_read(
        &self,
        params: &TerminalReadParams,
    ) -> BoxFuture<'_, Result<ReadResult, CoreError>> {
        let text = self
            .inner
            .lock()
            .unwrap()
            .screens
            .get(&params.terminal)
            .map(|b| String::from_utf8_lossy(b).into_owned())
            .unwrap_or_default();
        Box::pin(async move {
            Ok(ReadResult {
                text,
                complete: true,
                how: "screen".into(),
                why: None,
            })
        })
    }

    fn doc_get(
        &self,
        name: &str,
        _on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocGetResult, CoreError>> {
        let inner = self.inner.lock().unwrap();
        let res = if name == HERDR_APP_DOC {
            DocGetResult {
                value: inner.doc_value.clone(),
                version: inner.doc_version,
            }
        } else {
            DocGetResult {
                value: Value::Null,
                version: 0,
            }
        };
        Box::pin(async move { Ok(res) })
    }

    fn doc_set(
        &self,
        name: &str,
        value: Value,
        version: u64,
        _on: Option<&str>,
    ) -> BoxFuture<'_, Result<DocSetResult, CoreError>> {
        let mut inner = self.inner.lock().unwrap();
        if name != HERDR_APP_DOC {
            return Box::pin(async { Ok(DocSetResult { version: 1 }) });
        }
        if version != inner.doc_version {
            return Box::pin(async { Err(conflict_rpc_error()) });
        }
        inner.doc_version += 1;
        inner.doc_value = value;
        let v = inner.doc_version;
        inner.emit_event(
            None,
            EventKind::Doc {
                name: HERDR_APP_DOC.into(),
                version: v,
            },
        );
        Box::pin(async move { Ok(DocSetResult { version: v }) })
    }

    fn machine_list(&self) -> BoxFuture<'_, Result<MachineListResult, CoreError>> {
        Box::pin(async { Ok(MachineListResult { machines: Vec::new() }) })
    }

    fn machine_add(
        &self,
        params: &MachineAddParams,
    ) -> BoxFuture<'_, Result<Machine, CoreError>> {
        let target = params.target.clone().unwrap_or_else(|| "demo".into());
        Box::pin(async move {
            Ok(Machine {
                name: target.clone(),
                target: target.clone(),
                id: DEMO_CORE_ID.into(),
                host: target,
                version: "0.1.22".into(),
                session: None,
                temporary: false,
                via: false,
                keeps_running_after_logout: Some(true),
                logout_linger_user: None,
            })
        })
    }

    fn machine_remove(&self, machine: &str) -> BoxFuture<'_, Result<RemoveResult, CoreError>> {
        let removed = machine.to_owned();
        Box::pin(async move { Ok(RemoveResult { removed }) })
    }

    fn machine_exec_cancellable(
        &self,
        params: &MachineExecParams,
    ) -> Result<CancellableCall<ExecResult>, CoreError> {
        let res = self.inner.lock().unwrap().handle_exec(params);
        Ok(CancellableCall::ready(Ok(res)))
    }

    fn file_read_cancellable(
        &self,
        params: &FileReadParams,
    ) -> Result<CancellableCall<FileReadResult>, CoreError> {
        let inner = self.inner.lock().unwrap();
        let res = if let Some(text) = inner.files.get(&params.path) {
            let lines = text.lines().count();
            Ok(FileReadResult {
                text: text.clone(),
                first: 1,
                last: lines,
                lines,
            })
        } else {
            Err(CoreError::RemoteCommand(format!(
                "file not found: {}",
                params.path
            )))
        };
        Ok(CancellableCall::ready(res))
    }

    fn templates_list(&self) -> BoxFuture<'_, Result<TemplatesResult, CoreError>> {
        Box::pin(async {
            Ok(TemplatesResult {
                templates: vec![
                    TemplateInfo {
                        name: "reviewer".into(),
                        description: "Review recent diff and report risks".into(),
                        command: "codex --no-daemon".into(),
                        error: None,
                    },
                    TemplateInfo {
                        name: "investigator".into(),
                        description: "Trace flaky test root causes".into(),
                        command: "pi".into(),
                        error: None,
                    },
                ],
            })
        })
    }

    fn server_status(&self) -> BoxFuture<'_, Result<StatusResult, CoreError>> {
        let live = self
            .inner
            .lock()
            .unwrap()
            .terminals
            .values()
            .filter(|t| t.state == "live")
            .count();
        let core = self.hello.core.clone();
        Box::pin(async move {
            Ok(StatusResult {
                core,
                version: "0.1.22".into(),
                pid: 1,
                uptime_ms: 86_400_000,
                holder: None,
                holders: Vec::new(),
                live,
                finished: 0,
                installed_by: Some("demo".into()),
                keeps_running_after_logout: Some(true),
                logout_linger_user: None,
            })
        })
    }

    fn server_stop(&self) -> BoxFuture<'_, Result<StopResult, CoreError>> {
        self.closed.store(true, Ordering::SeqCst);
        Box::pin(async { Ok(StopResult { stopped: true }) })
    }
}

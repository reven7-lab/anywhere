//! Integration tests against the host `herdr-core` binary inside an isolated short-path temp dir.

use anywhere_core::core::AnywhereCore;
use anywhere_core::error::CoreError;
use anywhere_core::model::{LayoutAxis, SpaceColor};
use anywhere_core::terminal::TerminalKey;
use anywhere_core::transport::{CoreTransport, ProtocolCoreTransport};
use anywhere_protocol::{
    Document, HERDR_APP_DOC, HandshakeConfig, InitialSize, TerminalListParams, TerminalRunParams,
    initial_agent_labels,
};
use serde_json::json;
use std::path::{Path, PathBuf};
use std::process::{Command as StdCommand, Stdio};
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;
use tokio::process::{Child, Command};

static NEXT_ISO_ID: AtomicU64 = AtomicU64::new(1);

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

/// Isolated `herdr-core` runtime inside `/tmp/aw-core-*` with guaranteed stop + cleanup on drop.
struct IsolatedHerdrCore {
    bin: PathBuf,
    root: PathBuf,
    session: String,
    socket: PathBuf,
    state_dir: PathBuf,
    config_dir: PathBuf,
    runtime_dir: PathBuf,
    children: Vec<Child>,
}

impl IsolatedHerdrCore {
    fn new() -> Self {
        let pid = std::process::id();
        let seq = NEXT_ISO_ID.fetch_add(1, Ordering::Relaxed);
        let session = format!("aw-core-{pid}-{seq}");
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

    fn apply_env_std(&self, cmd: &mut StdCommand) {
        cmd.env("HC_SESSION", &self.session)
            .env("HC_SOCKET", &self.socket)
            .env("XDG_STATE_HOME", &self.state_dir)
            .env("XDG_CONFIG_HOME", &self.config_dir)
            .env("XDG_RUNTIME_DIR", &self.runtime_dir);
    }

    /// Starts isolated `herdr-core` via `connect` subprocess and returns a `ProtocolCoreTransport`.
    async fn connect_stdio(&mut self) -> Arc<ProtocolCoreTransport> {
        let mut cmd = Command::new(&self.bin);
        cmd.arg("connect");
        self.apply_env_tokio(&mut cmd);
        cmd.stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .kill_on_drop(true);

        let mut child = cmd.spawn().expect("spawn isolated herdr-core connect");
        let stdin = child.stdin.take().unwrap();
        let stdout = child.stdout.take().unwrap();
        self.children.push(child);

        let transport =
            ProtocolCoreTransport::connect_stream(stdout, stdin, HandshakeConfig::default())
                .await
                .expect("handshake with isolated herdr-core");
        Arc::new(transport)
    }

    /// Connects directly to the isolated Unix domain socket (`HC_SOCKET`).
    #[cfg(unix)]
    async fn connect_uds(&self) -> Arc<ProtocolCoreTransport> {
        let transport =
            ProtocolCoreTransport::connect_local_uds(&self.socket, HandshakeConfig::default())
                .await
                .expect("connect directly to isolated herdr-core UDS socket");
        Arc::new(transport)
    }

    fn root(&self) -> &Path {
        &self.root
    }
}

impl Drop for IsolatedHerdrCore {
    fn drop(&mut self) {
        for child in &mut self.children {
            let _ = child.start_kill();
        }
        let mut stop = StdCommand::new(&self.bin);
        stop.args(["server", "stop"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null());
        self.apply_env_std(&mut stop);
        let _ = stop.status();
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

fn run_std_git(cwd: &Path, args: &[&str]) {
    let status = StdCommand::new("git")
        .args(args)
        .current_dir(cwd)
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status()
        .expect("run git setup command");
    assert!(status.success(), "git {args:?} failed in {}", cwd.display());
}

#[tokio::test]
async fn live_core_doc_cas_files_git_diff_commit_and_worktree_guards() {
    let mut env = IsolatedHerdrCore::new();
    let repo_dir = env.root().join("repo");
    let wt_root = env.root().join("wts");
    std::fs::create_dir_all(repo_dir.join("src")).unwrap();
    std::fs::create_dir_all(&wt_root).unwrap();
    std::fs::write(repo_dir.join("README.md"), "# Test Repo\n").unwrap();
    std::fs::write(repo_dir.join("src/main.rs"), "fn main() {\n    println!(\"v1\");\n}\n").unwrap();

    run_std_git(&repo_dir, &["init", "-b", "main"]);
    run_std_git(&repo_dir, &["config", "user.name", "Anywhere Test"]);
    run_std_git(&repo_dir, &["config", "user.email", "test@anywhere.local"]);
    run_std_git(&repo_dir, &["add", "-A"]);
    run_std_git(&repo_dir, &["commit", "-m", "initial commit"]);

    // Modify one tracked file and add one untracked file to exercise Changes + Diff + Commit.
    std::fs::write(
        repo_dir.join("src/main.rs"),
        "fn main() {\n    println!(\"v2\");\n}\n",
    )
    .unwrap();
    std::fs::write(repo_dir.join("src/extra.txt"), "hello preview\n").unwrap();

    // Start isolated core via stdio connect, then ALSO verify direct UDS connection!
    let _bootstrap_transport = env.connect_stdio().await;
    let uds_transport = env.connect_uds().await;

    // Seed unknown desktop field in doc("herdr-app") to verify preservation across CAS writes.
    uds_transport
        .doc_set(
            HERDR_APP_DOC,
            json!({ "desktop_meta": { "layout": "split" }, "spaces": [] }),
            0,
            None,
        )
        .await
        .unwrap();

    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("local-iso", uds_transport.clone(), true)
        .await
        .unwrap();

    // 1. Space & Pane CRUD -> CAS sync preserving unknown doc fields.
    let repo_str = repo_dir.to_string_lossy().into_owned();
    let space_id = core
        .create_space(
            "local-iso",
            "repo",
            &repo_str,
            vec!["sh".into()],
            SpaceColor::Teal,
            Some("🧪".into()),
            None,
        )
        .await
        .unwrap();
    let first_pane = core
        .snapshot()
        .spaces
        .iter()
        .find(|s| s.id == space_id)
        .unwrap()
        .tabs[0]
        .panes[0]
        .id
        .clone();
    let _split_pane = core
        .split_pane(&first_pane, LayoutAxis::Row, vec!["sh".into()])
        .await
        .unwrap();

    let fetched = uds_transport.doc_get(HERDR_APP_DOC, None).await.unwrap();
    assert_eq!(fetched.value["desktop_meta"], json!({ "layout": "split" }));
    let parsed_doc = Document::parse_value(&fetched.value).unwrap();
    assert_eq!(parsed_doc.spaces.len(), 1);
    assert_eq!(parsed_doc.spaces[0].rest.get("color"), Some(&json!("teal")));

    // 2. Files lazy tree & read-only preview.
    let listing = core
        .list_directory("local-iso", &repo_str, "", 0)
        .await
        .unwrap();
    assert!(listing.entries.iter().any(|e| e.name == "src" && e.is_dir));
    assert!(listing.entries.iter().any(|e| e.name == "README.md" && !e.is_dir));

    let preview = core
        .preview_file("local-iso", &repo_dir.join("src/extra.txt").to_string_lossy())
        .await
        .unwrap();
    assert!(!preview.is_binary);
    assert_eq!(preview.content.as_deref(), Some("hello preview\n"));

    // 3. Git repo status, unified diff, and commit.
    let status = core.repo_status("local-iso", &repo_str).await.unwrap();
    assert_eq!(status.branch.as_deref(), Some("main"));
    assert_eq!(status.dirty_count, 2);

    let diff = core
        .file_diff("local-iso", &status.root, "src/main.rs", false, status.has_head)
        .await
        .unwrap();
    assert!(diff.lines.iter().any(|l| l.kind == "+" && l.text.contains("v2")));

    let commit = core
        .git_commit("local-iso", &status.root, "feat: update greeting")
        .await
        .unwrap();
    assert!(!commit.hash.is_empty());

    let clean_status = core.repo_status("local-iso", &repo_str).await.unwrap();
    assert_eq!(clean_status.dirty_count, 0);

    // 4. Git Worktree new -> list -> open -> dirty guard -> locked guard -> unlock + forced remove.
    let wt_root_str = wt_root.to_string_lossy().into_owned();
    let created_wt = core
        .worktree_new(
            "local-iso",
            &repo_str,
            "feat/wt-test",
            Some("HEAD"),
            Some(&wt_root_str),
        )
        .await
        .unwrap();
    assert!(Path::new(&created_wt.path).is_dir());

    let wt_list = core.worktree_list("local-iso", &repo_str).await.unwrap();
    assert_eq!(wt_list.len(), 2);
    assert!(wt_list.iter().any(|w| w.path == created_wt.path));

    let wt_space_id = core
        .worktree_open("local-iso", &created_wt.path, Some(&repo_str))
        .await
        .unwrap();
    assert_eq!(
        core.snapshot()
            .spaces
            .iter()
            .find(|s| s.id == wt_space_id)
            .unwrap()
            .worktree_parent_id
            .as_deref(),
        Some(space_id.as_str())
    );

    // Dirty tree guard refuses removal unless force=true.
    std::fs::write(Path::new(&created_wt.path).join("dirty.tmp"), "unsaved").unwrap();
    let dirty_err = core
        .worktree_remove("local-iso", &created_wt.path, false)
        .await
        .unwrap_err();
    assert!(matches!(
        dirty_err,
        CoreError::UnsafeWorktreeRemoval { dirty: true, .. }
    ));

    // Locked worktree guard refuses removal even when force=true until unlocked.
    run_std_git(
        &repo_dir,
        &["worktree", "lock", "--reason", "in-use", &created_wt.path],
    );
    let locked_err = core
        .worktree_remove("local-iso", &created_wt.path, true)
        .await
        .unwrap_err();
    assert!(matches!(
        locked_err,
        CoreError::UnsafeWorktreeRemoval {
            locked: Some(ref r),
            ..
        } if r == "in-use"
    ));

    // Unlock, close worktree space terminals, then force-remove cleanly.
    run_std_git(&repo_dir, &["worktree", "unlock", &created_wt.path]);
    core.delete_space(&wt_space_id).await.unwrap();
    core.worktree_remove("local-iso", &created_wt.path, true)
        .await
        .unwrap();
    assert!(!Path::new(&created_wt.path).exists());

    core.delete_space(&space_id).await.unwrap();
    uds_transport.client().server_stop().await.unwrap();
}

#[tokio::test]
async fn live_core_known_agents_probe_and_real_pi_and_codex_lifecycle() {
    let mut env = IsolatedHerdrCore::new();
    let transport = env.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("local-agents", transport.clone(), true)
        .await
        .unwrap();

    // 1. Probe installed known agents against live host PATH inside isolated Core.
    let probed = core
        .probe_known_agents("local-agents", true)
        .await
        .unwrap();
    assert!(!probed.from_cache);
    assert!(
        probed.agents.iter().any(|a| a.key == "pi" && a.installed),
        "expected host-installed pi to be detected"
    );
    assert!(
        probed.agents.iter().any(|a| a.key == "codex" && a.installed),
        "expected host-installed codex to be detected"
    );

    // Cached call immediately hits 60s SQLite cache.
    let cached = core
        .probe_known_agents("local-agents", false)
        .await
        .unwrap();
    assert!(cached.from_cache);

    // 2. Test ONLY `pi` and `codex` inside isolated temp directory (never any other CLI agent).
    let work_dir = env.root().join("agent-work");
    std::fs::create_dir_all(&work_dir).unwrap();
    let work_str = work_dir.to_string_lossy().into_owned();

    // Deterministic version check + live interactive startup + clean interrupt/kill/remove for `pi` and `codex`.
    for (agent_bin, version_arg) in [("pi", "--version"), ("codex", "--version")] {
        // Fast version verification inside isolated terminal.run.
        let ver_run = transport
            .terminal_run(&TerminalRunParams {
                argv: vec![agent_bin.into(), version_arg.into()],
                cwd: Some(work_str.clone()),
                size: Some(InitialSize { cols: 100, rows: 30 }),
                labels: initial_agent_labels(None, None),
                wait: true,
                timeout: Some(10.0),
                ..Default::default()
            })
            .await
            .unwrap();
        let ver_addr = ver_run.terminal.address.clone();
        let _ = transport.terminal_remove(&ver_addr).await;

        // Live interactive startup inside isolated Core + Observer attach + clean teardown.
        let live_run = transport
            .terminal_run(&TerminalRunParams {
                argv: vec![agent_bin.into()],
                cwd: Some(work_str.clone()),
                size: Some(InitialSize { cols: 100, rows: 30 }),
                labels: initial_agent_labels(None, None),
                ..Default::default()
            })
            .await
            .unwrap();
        let live_addr = live_run.terminal.address.clone();

        let listed = transport
            .client()
            .terminal_list(&TerminalListParams {
                all: true,
                ..Default::default()
            })
            .await
            .unwrap();
        assert!(
            listed.terminals.iter().any(|t| t.address == live_addr),
            "expected {agent_bin} terminal {live_addr} in terminal.list"
        );

        let key = TerminalKey::new("local-agents", &live_addr);
        let frame = core.terminal_show(&key, 60, 20).await.unwrap();
        assert_eq!(frame.delta.cols, 100);
        assert_eq!(frame.delta.rows, 30);

        tokio::time::sleep(Duration::from_millis(150)).await;
        let _ = core.terminal_poll(&key).await;
        let _ = transport.terminal_interrupt(&live_addr, Some(1.0)).await;
        let _ = transport.terminal_kill(&live_addr).await;
        let removed = transport.terminal_remove(&live_addr).await.unwrap();
        assert_eq!(removed.removed, live_addr);
    }

    transport.client().server_stop().await.unwrap();
}

#[tokio::test]
async fn live_herdr_core_events_subscribe_adopts_labeled_terminals_into_spaces() {
    let mut env = IsolatedHerdrCore::new();
    let seed = env.connect_stdio().await;
    let run_res = seed
        .terminal_run(&TerminalRunParams {
            argv: vec!["bash".into(), "-c".into(), "sleep 30".into()],
            cwd: Some(env.root().to_string_lossy().into_owned()),
            labels: initial_agent_labels(Some("live-adopt"), Some("tb-live")),
            ..Default::default()
        })
        .await
        .expect("spawn labeled terminal");
    let addr = run_res.terminal.address.clone();

    let transport = env.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-sub", transport.clone(), true)
        .await
        .unwrap();

    let snap = core.snapshot();
    assert!(
        snap.spaces.iter().any(|s| s.id == "live-sub/live-adopt"),
        "expected unfiltered events.subscribe snapshot to adopt herdr.space terminal {addr}; got spaces={:?}",
        snap.spaces.iter().map(|s| &s.id).collect::<Vec<_>>()
    );

    let _ = transport.terminal_kill(&addr).await;
    let _ = transport.terminal_remove(&addr).await;
    transport.client().server_stop().await.unwrap();
}

#[tokio::test]
async fn live_core_starts_a_shell_when_the_folder_is_tilde() {
    let mut env = IsolatedHerdrCore::new();
    let transport = env.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-home", transport.clone(), true)
        .await
        .unwrap();

    let addr = core
        .run_new_terminal_or_agent("live-home", "~", vec!["bash".into()], None, None, None)
        .await
        .expect("a shell starts in the remote home");

    let home = std::env::var("HOME").unwrap();
    let space = core.snapshot().spaces.into_iter().next().expect("a space");
    assert_eq!(space.folder, home.trim_end_matches('/'));
    let local = addr.rsplit('/').next().unwrap().to_owned();
    let _ = transport.terminal_kill(&local).await;
    let _ = transport.terminal_remove(&local).await;
}

async fn poll_until<F: Fn(&anywhere_core::terminal::TerminalFrameOutput) -> bool>(
    core: &AnywhereCore,
    key: &TerminalKey,
    done: F,
) -> anywhere_core::terminal::TerminalFrameOutput {
    for _ in 0..50 {
        if let Some(frame) = core.terminal_poll(key).await.unwrap()
            && done(&frame)
        {
            return frame;
        }
        tokio::time::sleep(Duration::from_millis(100)).await;
    }
    panic!("terminal never reached the expected state");
}

#[tokio::test]
async fn live_core_opens_at_phone_size_with_scrollback_and_swipes_reach_full_screen_programs() {
    use anywhere_core::terminal::AttachMode;
    use anywhere_vt::ScrollViewport;

    let mut env = IsolatedHerdrCore::new();
    let transport = env.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-fit", transport.clone(), true)
        .await
        .unwrap();
    let phone = AttachMode::FitPhone { cols: 40, rows: 20 };

    // A shell that printed more than a screen: opened at phone width, its earlier output is scrollable.
    let shell = transport
        .terminal_run(&TerminalRunParams {
            argv: vec!["bash".into(), "-c".into(), "seq 1 300; sleep 30".into()],
            ..Default::default()
        })
        .await
        .unwrap()
        .terminal
        .address;
    tokio::time::sleep(Duration::from_millis(300)).await;
    let key = TerminalKey::new("live-fit", &shell);
    let opened = core.terminal_attach(&key, phone, 40, 20).await.unwrap();
    assert_eq!((opened.delta.cols, opened.delta.rows), (40, 20));
    let frame = if opened.delta.total_lines > 200 {
        opened
    } else {
        poll_until(&core, &key, |f| f.delta.total_lines > 200).await
    };
    assert!(!frame.delta.is_alt_screen);

    // A full-screen program tracking the mouse: a swipe up reaches it as an SGR wheel event.
    let tui = transport
        .terminal_run(&TerminalRunParams {
            argv: vec![
                "bash".into(),
                "-c".into(),
                r"printf '\e[?1049h\e[?1000h\e[?1006h'; stty -echo raw; exec cat -v".into(),
            ],
            ..Default::default()
        })
        .await
        .unwrap()
        .terminal
        .address;
    tokio::time::sleep(Duration::from_millis(300)).await;
    let tui_key = TerminalKey::new("live-fit", &tui);
    let opened_tui = core.terminal_attach(&tui_key, phone, 40, 20).await.unwrap();
    if !opened_tui.delta.is_alt_screen {
        poll_until(&core, &tui_key, |f| f.delta.is_alt_screen).await;
    }
    core.terminal_scroll_local(&tui_key, ScrollViewport::Delta(-1))
        .await
        .unwrap();
    tokio::time::sleep(Duration::from_millis(300)).await;
    let _ = core.terminal_poll(&tui_key).await;
    let echoed = core.terminal_select_all(&tui_key).await.unwrap().unwrap_or_default();
    assert!(echoed.contains("^[[<64;21;11M"), "program received: {echoed:?}");

    for addr in [shell, tui] {
        let _ = transport.terminal_kill(&addr).await;
        let _ = transport.terminal_remove(&addr).await;
    }
}

#[tokio::test]
async fn rapid_workspace_mutations_do_not_revert_on_stale_doc_changed_events() {
    let mut iso = IsolatedHerdrCore::new();
    let transport = iso.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-race", transport.clone(), true)
        .await
        .unwrap();

    let cwd = iso.root.to_string_lossy().into_owned();
    for i in 0..5 {
        let space_id = core
            .create_space(
                "live-race",
                &format!("sp-{i}"),
                &cwd,
                vec!["bash".into()],
                SpaceColor::Teal,
                None,
                None,
            )
            .await
            .unwrap();
        let renamed_space = format!("sp-renamed-{i}");
        core.rename_space(&space_id, &renamed_space).await.unwrap();
        let tab_id = core
            .create_tab(&space_id, &format!("tab-{i}"), vec!["bash".into()])
            .await
            .unwrap();
        let renamed_tab = format!("tab-renamed-{i}");
        core.rename_tab(&tab_id, &renamed_tab).await.unwrap();

        tokio::time::sleep(Duration::from_millis(120)).await;
        let snap = core.snapshot();
        let sp = snap.spaces.iter().find(|s| s.id == space_id).unwrap();
        assert_eq!(sp.name, renamed_space);
        let tb = sp.tabs.iter().find(|t| t.id == tab_id).unwrap();
        assert_eq!(tb.name, renamed_tab);
    }

    // Real herdr-core rejects non-UTF-8 binary files on file.read; preview_file maps it to is_binary=true.
    let bin_path = iso.root.join("sample.bin");
    std::fs::write(&bin_path, b"\x89PNG\r\n\x1a\n\x00\x00\x00\x0dIHDR\xff\xfe").unwrap();
    let preview = core
        .preview_file("live-race", &bin_path.to_string_lossy())
        .await
        .unwrap();
    assert!(preview.is_binary);
    assert!(preview.content.is_none());
}

#[tokio::test]
async fn run_new_terminal_or_agent_and_reopen_recent_do_not_create_duplicate_tabs() {
    let mut iso = IsolatedHerdrCore::new();
    let transport = iso.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-dup", transport.clone(), true)
        .await
        .unwrap();

    let cwd = iso.root.to_string_lossy().into_owned();
    let first_qaddr = core
        .run_new_terminal_or_agent(
            "live-dup",
            &cwd,
            vec!["bash".into()],
            Some("first".into()),
            None,
            None,
        )
        .await
        .unwrap();
    let space_id = core
        .snapshot()
        .spaces
        .iter()
        .find(|s| {
            s.tabs
                .iter()
                .any(|t| t.panes.iter().any(|p| p.qualified_terminal.as_deref() == Some(&first_qaddr)))
        })
        .unwrap()
        .id
        .clone();

    let mut tab_ids_created = Vec::new();
    for i in 0..6 {
        let qaddr = core
            .run_new_terminal_or_agent(
                "live-dup",
                &cwd,
                vec!["bash".into()],
                Some(format!("agent-{i}")),
                Some(space_id.clone()),
                None,
            )
            .await
            .unwrap();
        let snap = core.snapshot();
        let sp = snap.spaces.iter().find(|s| s.id == space_id).unwrap();
        let mut seen_tab_ids = std::collections::HashSet::new();
        let mut seen_terms = std::collections::HashSet::new();
        for tab in &sp.tabs {
            assert!(
                seen_tab_ids.insert(tab.id.clone()),
                "duplicate tab id {} in space {:?}",
                tab.id,
                sp.tabs
            );
            for pane in &tab.panes {
                if let Some(q) = pane.qualified_terminal.as_ref() {
                    assert!(
                        seen_terms.insert(q.clone()),
                        "duplicate terminal {q} in space {:?}",
                        sp.tabs
                    );
                }
            }
        }
        let matching_tab = sp
            .tabs
            .iter()
            .find(|t| t.panes.iter().any(|p| p.qualified_terminal.as_deref() == Some(&qaddr)))
            .unwrap();
        tab_ids_created.push(matching_tab.id.clone());
    }

    // Close and reopen a tab under live event stream: still zero duplicate tabs or terminals.
    core.close_tab(&tab_ids_created[0]).await.unwrap();
    let _ = core.reopen_recent().await.unwrap();
    tokio::time::sleep(Duration::from_millis(120)).await;
    let snap = core.snapshot();
    let sp = snap.spaces.iter().find(|s| s.id == space_id).unwrap();
    let mut seen_tab_ids = std::collections::HashSet::new();
    let mut seen_terms = std::collections::HashSet::new();
    for tab in &sp.tabs {
        assert!(seen_tab_ids.insert(tab.id.clone()), "duplicate tab id after reopen");
        for pane in &tab.panes {
            if let Some(q) = pane.qualified_terminal.as_ref() {
                assert!(seen_terms.insert(q.clone()), "duplicate terminal after reopen");
            }
        }
    }
}

#[tokio::test]
async fn display_names_with_spaces_and_uppercase_launch_repeatedly_without_name_errors() {
    let mut iso = IsolatedHerdrCore::new();
    let transport = iso.connect_stdio().await;
    let core = AnywhereCore::in_memory().unwrap();
    core.attach_transport("live-names", transport.clone(), true)
        .await
        .unwrap();

    let cwd = iso.root.to_string_lossy().into_owned();
    let expected_names = ["Pi", "Pi", "Claude Code"];
    // "Pi" and "Claude Code" are illegal as herdr terminal names; they must only label the Tab.
    let mut launched_qaddrs = Vec::new();
    for (i, display) in expected_names.iter().enumerate() {
        let qaddr = core
            .run_new_terminal_or_agent(
                "live-names",
                &cwd,
                vec!["bash".into()],
                Some((*display).to_string()),
                None,
                None,
            )
            .await
            .unwrap_or_else(|e| panic!("launch {i} with display name {display:?} failed: {e}"));
        assert!(qaddr.starts_with("live-names/"));
        launched_qaddrs.push(qaddr);
    }

    let snap = core.snapshot();
    let space = snap
        .spaces
        .iter()
        .find(|s| s.machine_id == "live-names" && s.folder.trim_end_matches('/') == cwd.trim_end_matches('/'))
        .expect("space for launched cwd must exist");
    for (qaddr, expected) in launched_qaddrs.iter().zip(expected_names.iter()) {
        let tab = space
            .tabs
            .iter()
            .find(|t| t.panes.iter().any(|p| p.qualified_terminal.as_deref() == Some(qaddr.as_str())))
            .unwrap_or_else(|| panic!("tab for {qaddr} missing in {:?}", space.tabs));
        assert_eq!(tab.name, *expected, "tab for {qaddr} must carry display name {expected:?}");
    }
}

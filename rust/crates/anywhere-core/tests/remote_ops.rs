use anywhere_core::clock::FakeClock;
use anywhere_core::error::CoreError;
use anywhere_core::remote_ops::{
    DIFF_MAX_LINES, DiscoverySource, FILE_PREVIEW_MAX_BYTES, FILES_PER_DIR_CAP, HostReadinessIssue,
    MAX_REMOTE_OP_CONCURRENCY, RemoteOpScheduler, check_host_readiness, discover_machines,
    file_diff, git_commit, list_directory, preview_file, probe_known_agents, repo_status,
    worktree_remove,
};
use anywhere_core::store::LocalStore;
use anywhere_core::transport::FakeCoreTransport;
use anywhere_protocol::{ExecResult, FileReadResult, MachineView, TemplateInfo};
use base64::Engine;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

fn b64(s: &str) -> String {
    base64::engine::general_purpose::STANDARD.encode(s.as_bytes())
}

fn ok_exec(stdout: &str) -> ExecResult {
    ExecResult {
        code: Some(0),
        signal: None,
        stdout: b64(stdout),
        stderr: String::new(),
        truncated: false,
        timed_out: false,
        ms: 2,
    }
}

#[tokio::test]
async fn remote_op_scheduler_enforces_concurrency_cap_4_and_cancels_on_drop() {
    let fake = Arc::new(FakeCoreTransport::new("c1", "box1"));
    fake.set_exec_delay(Duration::from_millis(80));
    let scheduler = Arc::new(RemoteOpScheduler::new(MAX_REMOTE_OP_CONCURRENCY));

    let mut handles = Vec::new();
    for _ in 0..8 {
        let f = Arc::clone(&fake);
        let s = Arc::clone(&scheduler);
        handles.push(tokio::spawn(async move {
            s.exec_decoded(
                f.as_ref(),
                &anywhere_protocol::MachineExecParams {
                    argv: vec!["true".into()],
                    ..Default::default()
                },
            )
            .await
            .unwrap()
        }));
    }
    for h in handles {
        let _ = h.await.unwrap();
    }
    assert!(
        fake.peak_concurrent_execs() <= 4,
        "peak concurrent execs {} exceeded cap 4",
        fake.peak_concurrent_execs()
    );
    assert_eq!(fake.peak_concurrent_execs(), 4);

    // Dropping an in-flight scheduled op fires $/cancelRequest on the underlying transport.
    fake.set_exec_delay(Duration::from_secs(5));
    let task = {
        let f = Arc::clone(&fake);
        let s = Arc::clone(&scheduler);
        tokio::spawn(async move {
            let _ = s
                .exec_decoded(
                    f.as_ref(),
                    &anywhere_protocol::MachineExecParams {
                        argv: vec!["sleep".into(), "5".into()],
                        ..Default::default()
                    },
                )
                .await;
        })
    };
    tokio::time::sleep(Duration::from_millis(30)).await;
    task.abort();
    let _ = task.await;
    assert!(fake.cancelled_count() >= 1);
}

#[tokio::test]
async fn files_listing_caps_500_guards_windows_unc_and_previews_400kib_and_binary() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let sched = RemoteOpScheduler::default();

    // Windows UNC path must be rejected before touching remote exec/file_read.
    assert!(list_directory(&sched, &fake, r"\\fileserver\share", "", 0).await.is_err());
    assert!(list_directory(&sched, &fake, "//fileserver/share", "", 0).await.is_err());
    assert!(preview_file(&sched, &fake, r"\\fileserver\share\secret.txt").await.is_err());

    // Simulate 505 entries returned from remote shell -> capped at 500 with limited=true.
    let mut big_out = String::new();
    for i in 0..505 {
        big_out.push_str(&format!("f\0file-{i:04}.rs\0"));
    }
    big_out.push_str("d\0src\0");
    fake.set_exec_handler(Arc::new(move |_| Ok(ok_exec(&big_out))));

    let listing = list_directory(&sched, &fake, "/work/repo", "", 0)
        .await
        .unwrap();
    assert_eq!(listing.entries.len(), FILES_PER_DIR_CAP);
    assert!(listing.limited);
    assert!(listing.entries[0].is_dir);
    assert_eq!(listing.entries[0].name, "src");

    // Binary file detection and 400 KiB preview truncation.
    fake.set_file_read_handler(Arc::new(|p| {
        if p.path.ends_with(".bin") {
            Ok(FileReadResult {
                text: "PNG\0binary".into(),
                first: 1,
                last: 1,
                lines: 1,
            })
        } else {
            Ok(FileReadResult {
                text: "a".repeat(FILE_PREVIEW_MAX_BYTES + 123),
                first: 1,
                last: 1,
                lines: 1,
            })
        }
    }));

    let bin = preview_file(&sched, &fake, "/work/repo/img.bin").await.unwrap();
    assert!(bin.is_binary);
    assert!(bin.content.is_none());

    let large = preview_file(&sched, &fake, "/work/repo/big.rs").await.unwrap();
    assert!(!large.is_binary);
    assert!(large.truncated);
    assert_eq!(large.content.as_ref().unwrap().len(), FILE_PREVIEW_MAX_BYTES);
    assert_eq!(large.language, "rs");
}

#[tokio::test]
async fn changes_status_diff_1500_cap_commit_and_worktree_dirty_submodule_locked_guards() {
    let fake = FakeCoreTransport::new("c1", "box1");
    let sched = RemoteOpScheduler::default();

    let commit_msgs = Arc::new(std::sync::Mutex::new(Vec::<Vec<String>>::new()));
    let commit_msgs_clone = Arc::clone(&commit_msgs);

    fake.set_exec_handler(Arc::new(move |params| {
        let joined = params.argv.join(" ");
        if joined.contains("rev-parse --show-toplevel") {
            return Ok(ok_exec("/work/repo\n"));
        }
        if joined.contains("--git-common-dir") {
            return Ok(ok_exec("/work/main/.git\n"));
        }
        if joined.contains("--absolute-git-dir") {
            return Ok(ok_exec("/work/main/.git/worktrees/wt1\n"));
        }
        if joined.contains("rev-parse --abbrev-ref HEAD") {
            return Ok(ok_exec("feat/core\n"));
        }
        if joined.contains("rev-list --left-right --count") {
            return Ok(ok_exec("1\t3\n"));
        }
        if joined.contains("rev-parse --verify HEAD") {
            return Ok(ok_exec("deadbeef\n"));
        }
        if joined.contains("rev-parse --short HEAD") {
            return Ok(ok_exec("abc1234\n"));
        }
        if joined.contains("status --porcelain=v1 -z") {
            return Ok(ok_exec("M  src/a.rs\0 M src/b.rs\0?? src/new.rs\0"));
        }
        if joined.contains("status --porcelain") {
            return Ok(ok_exec(" M src/b.rs\n"));
        }
        if joined.contains("--numstat") {
            return Ok(ok_exec("5\t2\tsrc/a.rs\x001\t0\tsrc/b.rs\0"));
        }
        if joined.contains("--no-ext-diff") {
            let mut diff = String::from("@@ -1,1 +1,1600 @@\n");
            for i in 0..1600 {
                diff.push_str(&format!("+line {i}\n"));
            }
            return Ok(ok_exec(&diff));
        }
        if params.argv.get(1).map(String::as_str) == Some("add")
            || params.argv.get(1).map(String::as_str) == Some("commit")
        {
            commit_msgs_clone.lock().unwrap().push(params.argv.clone());
            return Ok(ok_exec("[feat/core abc1234] committed\n"));
        }
        if joined.contains("config --file") && joined.contains("submodule") {
            return Ok(ok_exec("submodule.subA.path\nlibs/subA\0"));
        }
        if joined.contains("rev-parse --git-dir") {
            return Ok(ok_exec("/work/main/.git/worktrees/wt1/modules/subA\n"));
        }
        if joined.contains("rev-parse HEAD:libs/subA") {
            return Ok(ok_exec("111111\n"));
        }
        if joined.contains("rev-list -n1 --all --not --remotes") {
            return Ok(ok_exec("999999\n"));
        }
        if joined.contains("cat-file -e HEAD:.gitmodules") {
            return Ok(ExecResult {
                code: Some(1),
                signal: None,
                stdout: String::new(),
                stderr: String::new(),
                truncated: false,
                timed_out: false,
                ms: 1,
            });
        }
        if joined.contains("worktree list --porcelain") {
            return Ok(ok_exec(
                "worktree /work/main\nHEAD aaa\nbranch refs/heads/main\n\nworktree /work/repo\nHEAD bbb\nbranch refs/heads/wt1\nlocked on-usb-drive\n",
            ));
        }
        Ok(ok_exec(""))
    }));

    let status = repo_status(&sched, &fake, "/work/repo").await.unwrap();
    assert_eq!(status.branch.as_deref(), Some("feat/core"));
    assert_eq!((status.behind, status.ahead), (1, 3));
    assert_eq!(status.staged_count, 1);
    assert_eq!(status.unstaged_count, 1);
    assert_eq!(status.untracked_count, 1);
    assert_eq!(status.files.len(), 3);

    // Diff capped at 1500 lines with truncated=true.
    let diff = file_diff(&sched, &fake, "/work/repo", "src/a.rs", false, true)
        .await
        .unwrap();
    assert_eq!(diff.lines.len(), DIFF_MAX_LINES);
    assert!(diff.truncated);

    // Commit passes message safely via argv without shell interpolation.
    let commit = git_commit(&sched, &fake, "/work/repo", "fix: handle \"quotes\" & $(cmd)")
        .await
        .unwrap();
    assert_eq!(commit.hash, "abc1234");
    assert_eq!(
        commit_msgs.lock().unwrap()[1],
        vec!["git", "commit", "-m", "fix: handle \"quotes\" & $(cmd)"]
    );

    // Worktree remove refuses dirty + unpushed submodule + locked worktree!
    let err = worktree_remove(&sched, &fake, "/work/repo", false)
        .await
        .unwrap_err();
    match err {
        CoreError::UnsafeWorktreeRemoval {
            dirty,
            unpushed_submodules,
            locked,
            ..
        } => {
            assert!(dirty);
            assert_eq!(unpushed_submodules, vec!["subA"]);
            assert_eq!(locked.as_deref(), Some("on-usb-drive"));
        }
        other => panic!("expected UnsafeWorktreeRemoval, got {other:?}"),
    }
}

#[tokio::test]
async fn known_agents_60s_cache_three_source_discovery_and_platform_readiness() {
    let clock = FakeClock::new(10_000);
    let store = LocalStore::open_in_memory().unwrap();
    let sched = RemoteOpScheduler::default();
    let exec_calls = Arc::new(AtomicUsize::new(0));
    let exec_calls_c = Arc::clone(&exec_calls);

    let fake = FakeCoreTransport::new("c1", "hub").with_logout_linger(Some(false), Some("alice".into()));
    fake.set_templates(vec![TemplateInfo {
        name: "reviewer".into(),
        description: "Review PRs".into(),
        command: "codex".into(),
        error: None,
    }]);
    fake.set_machines(vec![MachineView {
        name: "studio".into(),
        target: "dev@100.64.0.10".into(),
        id: "core-studio".into(),
        host: "100.64.0.10".into(),
        version: "0.1.22".into(),
        state: "connected".into(),
        session: None,
        temporary: false,
        via: false,
        since_ms: None,
        why: None,
        keeps_running_after_logout: Some(true),
        logout_linger_user: None,
    }]);

    fake.set_exec_handler(Arc::new(move |params| {
        let joined = params.argv.join(" ");
        if joined.contains("herdr-check-complete") {
            exec_calls_c.fetch_add(1, Ordering::SeqCst);
            return Ok(ok_exec("herdr-has:pi\nherdr-has:codex\n\nherdr-check-complete\n"));
        }
        if joined.contains("tailscale status --json") {
            let ts = r#"{
              "Peer": {
                "p1": {"HostName": "studio", "DNSName": "studio.ts.net.", "TailscaleIPs": ["100.64.0.10"], "Online": true},
                "p2": {"HostName": "gpu-box", "DNSName": "gpu-box.ts.net.", "TailscaleIPs": ["100.64.0.22"], "Online": true}
              }
            }"#;
            return Ok(ok_exec(ts));
        }
        if joined.contains(".ssh/config") {
            return Ok(ok_exec(
                "Host studio\n  HostName 100.64.0.10\n  User dev\n\nHost staging\n  HostName 10.1.2.3\n  User ops\n",
            ));
        }
        if joined.contains("uname") {
            return Ok(ok_exec("Darwin\n/Users/alice/.local/bin/herdr-core\n"));
        }
        Ok(ok_exec(""))
    }));

    // First probe hits remote exec and populates 60s SQLite cache.
    let first = probe_known_agents(&sched, &fake, &store, &clock, "m1", false)
        .await
        .unwrap();
    assert!(!first.from_cache);
    assert_eq!(exec_calls.load(Ordering::SeqCst), 1);
    assert!(first.agents.iter().any(|a| a.key == "pi" && a.installed));
    assert!(first.agents.iter().any(|a| a.key == "codex" && a.installed));
    assert_eq!(first.templates.len(), 1);

    // Second call within 60s hits SQLite cache without running machine.exec again.
    clock.advance_ms(30_000);
    let second = probe_known_agents(&sched, &fake, &store, &clock, "m1", false)
        .await
        .unwrap();
    assert!(second.from_cache);
    assert_eq!(exec_calls.load(Ordering::SeqCst), 1);

    // After 60s TTL expires, probes remote exec again.
    clock.advance_ms(35_000);
    let third = probe_known_agents(&sched, &fake, &store, &clock, "m1", false)
        .await
        .unwrap();
    assert!(!third.from_cache);
    assert_eq!(exec_calls.load(Ordering::SeqCst), 2);

    // 3-source cascade discovery merges & deduplicates studio across hc machine + ssh_config + tailscale!
    let discovered = discover_machines(&sched, &fake).await.unwrap();
    assert_eq!(discovered.len(), 3); // studio (merged), staging (ssh_config), gpu-box (tailscale)
    let studio = discovered.iter().find(|d| d.name == "studio").unwrap();
    assert!(studio.sources.contains(&DiscoverySource::HcMachine));
    assert!(studio.sources.contains(&DiscoverySource::SshConfig));
    assert!(studio.sources.contains(&DiscoverySource::Tailscale));

    // Readiness check reports BOTH Linux linger disabled (from hello) and macOS FDA (from uname=Darwin).
    let issues = check_host_readiness(&sched, &fake).await.unwrap();
    assert!(issues.iter().any(|i| matches!(
        i,
        HostReadinessIssue::LinuxLingerDisabled { user, .. } if user == "alice"
    )));
    assert!(issues.iter().any(|i| matches!(
        i,
        HostReadinessIssue::MacOsFullDiskAccess { binary_path, .. } if binary_path == "/Users/alice/.local/bin/herdr-core"
    )));
}

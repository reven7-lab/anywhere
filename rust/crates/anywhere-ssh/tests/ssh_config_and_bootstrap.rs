use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};

use anywhere_ssh::{
    BootstrapOptions, DiagnosticStage, SshError, build_connect_command, classify_exec_failure,
    parse_single_proxy_jump, parse_ssh_config_file, parse_ssh_config_text,
};

struct TempDirGuard(PathBuf);

impl TempDirGuard {
    fn new(prefix: &str) -> Self {
        static SEQ: AtomicU64 = AtomicU64::new(0);
        let id = SEQ.fetch_add(1, Ordering::Relaxed);
        let path = std::env::temp_dir().join(format!("{prefix}-{}-{id}", std::process::id()));
        fs::create_dir_all(&path).expect("create temp dir");
        Self(path)
    }
}

impl Drop for TempDirGuard {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn parses_named_hosts_filters_wildcards_maps_single_hop_and_skips_multi_hop() {
    let config = r#"
# Global defaults
Host *
    User default-user
    Port 2222

Match host *.ignored
    User match-user

Host jump-eu
    HostName 203.0.113.10
    User ops
    Port 2200
    IdentityFile ~/.ssh/id_jump_eu
    CertificateFile ~/.ssh/id_jump_eu-cert.pub

Host app-1 app-primary
    HostName 10.0.1.10
    ProxyJump jump-eu
    IdentityFile ~/.ssh/id_app

Host app-2
    HostName=10.0.1.11
    User=deploy
    ProxyJump=jump-eu

Host inline-jumped
    HostName 10.0.2.5
    ProxyJump gate@198.51.100.7:2220

Host direct-box
    HostName 192.0.2.9
    ProxyJump none

Host chained-box
    HostName 10.0.9.9
    ProxyJump jump-eu,inner-jump

Host *.wildcard-only
    HostName 10.9.9.9
"#;

    let result = parse_ssh_config_text(config).expect("parse ssh config");

    // Wildcard, Match, and multi-hop entries are excluded from profiles.
    let aliases: Vec<&str> = result.profiles.iter().map(|p| p.alias.as_str()).collect();
    assert!(aliases.contains(&"jump-eu"));
    assert!(aliases.contains(&"app-1"));
    assert!(aliases.contains(&"app-2"));
    assert!(aliases.contains(&"inline-jumped"));
    assert!(aliases.contains(&"direct-box"));
    assert!(!aliases.contains(&"chained-box"));
    assert!(!aliases.contains(&"*.wildcard-only"));

    // Multi-hop host is explicitly reported as skipped with MultiHopUnsupported.
    assert_eq!(result.skipped.len(), 1);
    assert_eq!(result.skipped[0].alias, "chained-box");
    assert_eq!(result.skipped[0].stage, DiagnosticStage::Config);
    assert!(result.skipped[0].reason.contains("jump-eu,inner-jump"));

    // Both app-1 and app-2 share the single deduplicated "jump-eu" Jump Host.
    assert_eq!(result.jump_hosts.len(), 2);
    let eu_jump = result
        .jump_hosts
        .iter()
        .find(|j| j.id == "jump-eu")
        .expect("jump-eu jump host");
    assert_eq!(eu_jump.host, "203.0.113.10");
    assert_eq!(eu_jump.user.as_deref(), Some("ops"));
    assert_eq!(eu_jump.port, 2200);
    assert_eq!(
        eu_jump.credentials.identity_files,
        vec!["~/.ssh/id_jump_eu"]
    );
    assert_eq!(
        eu_jump.credentials.certificate_files,
        vec!["~/.ssh/id_jump_eu-cert.pub"]
    );

    let app1 = result.profiles.iter().find(|p| p.alias == "app-1").unwrap();
    assert_eq!(app1.aliases, vec!["app-primary"]);
    assert_eq!(app1.host, "10.0.1.10");
    assert_eq!(app1.user.as_deref(), Some("default-user"));
    assert_eq!(app1.port, 2222);
    assert_eq!(app1.jump_host_id.as_deref(), Some("jump-eu"));

    let app2 = result.profiles.iter().find(|p| p.alias == "app-2").unwrap();
    assert_eq!(app2.user.as_deref(), Some("deploy"));
    assert_eq!(app2.jump_host_id.as_deref(), Some("jump-eu"));

    let inline = result
        .profiles
        .iter()
        .find(|p| p.alias == "inline-jumped")
        .unwrap();
    let inline_jump_id = inline.jump_host_id.as_deref().expect("inline jump id");
    let inline_jump = result
        .jump_hosts
        .iter()
        .find(|j| j.id == inline_jump_id)
        .unwrap();
    assert_eq!(inline_jump.host, "198.51.100.7");
    assert_eq!(inline_jump.user.as_deref(), Some("gate"));
    assert_eq!(inline_jump.port, 2220);

    let direct = result
        .profiles
        .iter()
        .find(|p| p.alias == "direct-box")
        .unwrap();
    assert_eq!(direct.jump_host_id, None);
}

#[test]
fn single_proxy_jump_parser_rejects_multi_hop() {
    assert!(parse_single_proxy_jump("none").unwrap().is_none());
    let single = parse_single_proxy_jump("alice@jump.example.com:2222")
        .unwrap()
        .unwrap();
    assert_eq!(single.user.as_deref(), Some("alice"));
    assert_eq!(single.host, "jump.example.com");
    assert_eq!(single.port, Some(2222));

    let err = parse_single_proxy_jump("jump1,jump2").expect_err("multi-hop rejected");
    assert!(matches!(err, SshError::MultiHopUnsupported { .. }));
    assert_eq!(err.stage(), DiagnosticStage::Config);
}

#[test]
fn recursive_include_supports_globs_and_caps_depth_at_16() {
    let dir = TempDirGuard::new("aw-sshcfg");
    let ssh_dir = dir.0.join(".ssh");
    let conf_d = ssh_dir.join("conf.d");
    fs::create_dir_all(&conf_d).unwrap();

    // Build a 19-level deep chain: config -> d1 -> d2 -> ... -> d19.
    // Level 0 is the root config, depth 16 is included, depth 17+ must be ignored.
    fs::write(
        ssh_dir.join("config"),
        "Include conf.d/*.conf\nInclude chain-1.conf\n",
    )
    .unwrap();
    fs::write(
        conf_d.join("01-work.conf"),
        "Host glob-host\n  HostName 10.10.0.1\n  User dev\n",
    )
    .unwrap();

    for depth in 1..=19 {
        let next_line = if depth < 19 {
            format!("Include chain-{}.conf\n", depth + 1)
        } else {
            String::new()
        };
        let body = format!("{next_line}Host depth-{depth}\n  HostName 10.0.0.{depth}\n");
        fs::write(ssh_dir.join(format!("chain-{depth}.conf")), body).unwrap();
    }

    let imported =
        parse_ssh_config_file(&ssh_dir.join("config"), &dir.0).expect("parse recursive config");
    let aliases: Vec<&str> = imported.profiles.iter().map(|p| p.alias.as_str()).collect();
    assert!(aliases.contains(&"glob-host"));
    assert!(aliases.contains(&"depth-1"));
    assert!(aliases.contains(&"depth-16"));
    assert!(!aliases.contains(&"depth-17"));
    assert!(!aliases.contains(&"depth-19"));
}

#[test]
fn builds_unix_and_windows_herdr_core_connect_commands_and_classifies_missing() {
    let unix_default = build_connect_command(&BootstrapOptions::unix()).unwrap();
    assert!(unix_default.starts_with("sh -c "));
    assert!(unix_default.contains("command -v herdr-core"));
    assert!(unix_default.contains("$HOME/.local/bin/herdr-core"));
    assert!(unix_default.contains("exit 127"));
    assert!(unix_default.contains("exec \"$p\" connect"));

    let unix_custom = build_connect_command(
        &BootstrapOptions::unix()
            .with_session("work-2")
            .with_binary_path("/opt/custom/herdr-core")
            .with_env("HC_SOCKET", "/tmp/aw-1/hc.sock"),
    )
    .unwrap();
    assert!(unix_custom.contains("/opt/custom/herdr-core"));
    assert!(unix_custom.contains("HC_SESSION=work-2"));
    assert!(unix_custom.contains("HC_SOCKET=/tmp/aw-1/hc.sock"));

    // Reject shell injection in session names
    assert!(
        build_connect_command(&BootstrapOptions::unix().with_session("bad;rm -rf /")).is_err()
    );

    let win_default = build_connect_command(&BootstrapOptions::windows()).unwrap();
    assert!(win_default.starts_with("cmd /d /c "));
    assert!(win_default.contains("herdr-core.exe\" connect"));
    assert!(win_default.contains("exit /b 127"));

    let win_custom = build_connect_command(
        &BootstrapOptions::windows()
            .with_session("dev")
            .with_binary_path(r"C:\Tools\herdr-core.exe"),
    )
    .unwrap();
    assert!(win_custom.contains(r"C:\Tools\herdr-core.exe"));
    assert!(win_custom.contains("--session dev"));

    let missing = classify_exec_failure(Some(127), "herdr-core is not installed here\n");
    assert_eq!(missing.stage(), DiagnosticStage::HcMissing);
    assert!(missing.should_pause_retry());

    let other = classify_exec_failure(Some(1), "permission denied");
    assert_eq!(other.stage(), DiagnosticStage::Exec);
}

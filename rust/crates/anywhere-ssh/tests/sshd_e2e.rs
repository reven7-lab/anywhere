#![cfg(unix)]

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, AtomicUsize, Ordering};
use std::time::Duration;

use anywhere_ssh::{
    BootstrapOptions, ConnectPolicy, DiagnosticStage, HopKind, HostKeyDecision, HostKeyFailure,
    HostKeyPrompt, JumpHostPool, JumpHostSpec, KeyAlgorithm, KnownHostsStore, KnownHostsVerifier,
    NoopAuthCallbacks, SecretText, SshCredential, SshError, SshProfile, generate_keypair,
};
use tokio::io::{AsyncBufReadExt, AsyncReadExt, AsyncWriteExt, BufReader};

fn resolve_herdr_core_bin() -> Option<PathBuf> {
    if let Ok(explicit) = std::env::var("HERDR_CORE_BIN") {
        let p = PathBuf::from(explicit.trim());
        if !explicit.trim().is_empty() && p.is_file() {
            return Some(p);
        }
    }
    if let Ok(home) = std::env::var("HOME") {
        let local = PathBuf::from(home).join(".local/bin/herdr-core");
        if local.is_file() {
            return Some(local);
        }
    }
    if let Some(paths) = std::env::var_os("PATH") {
        for dir in std::env::split_paths(&paths) {
            let candidate = dir.join("herdr-core");
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }
    None
}

struct SshdHarness {
    root: PathBuf,
    hc_session: String,
    hc_socket: PathBuf,
    xdg_state: PathBuf,
    xdg_config: PathBuf,
    xdg_runtime: PathBuf,
    username: String,
    jump_port: u16,
    target_port: u16,
    host_ca_pub: String,
    jump_user_pem: String,
    jump_user_pass: String,
    jump_user_cert: String,
    target_rsa_pem: String,
    target_rsa_pass: String,
    target_rsa_cert: String,
    direct_ecdsa_pem: String,
    direct_ecdsa_pass: String,
    jump_proc: Option<Child>,
    target_proc: Option<Child>,
}

impl Drop for SshdHarness {
    fn drop(&mut self) {
        // 1. Stop any isolated herdr-core instance spawned inside this temporary directory.
        if let Some(bin) = resolve_herdr_core_bin() {
            let _ = Command::new(bin)
                .arg("stop")
                .env("HC_SESSION", &self.hc_session)
                .env("HC_SOCKET", &self.hc_socket)
                .env("XDG_STATE_HOME", &self.xdg_state)
                .env("XDG_CONFIG_HOME", &self.xdg_config)
                .env("XDG_RUNTIME_DIR", &self.xdg_runtime)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status();
        }

        // 2. Kill both unprivileged sshd daemons.
        for proc in [&mut self.jump_proc, &mut self.target_proc] {
            if let Some(mut child) = proc.take() {
                let _ = child.kill();
                let _ = child.wait();
            }
        }

        // 3. Remove the isolated temporary directory completely.
        let _ = fs::remove_dir_all(&self.root);
    }
}

impl SshdHarness {
    async fn start() -> Self {
        static SEQ: AtomicU64 = AtomicU64::new(0);
        let id = SEQ.fetch_add(1, Ordering::Relaxed);
        let root = PathBuf::from(format!("/tmp/aw-ssh-{}-{id}", std::process::id()));
        let xdg_state = root.join("state");
        let xdg_config = root.join("config");
        let xdg_runtime = root.join("run");
        for dir in [&root, &xdg_state, &xdg_config, &xdg_runtime] {
            fs::create_dir_all(dir).expect("create isolated test dir");
            fs::set_permissions(dir, fs::Permissions::from_mode(0o700)).expect("chmod 0700");
        }
        let hc_session = format!("awtest-{}-{id}", std::process::id());
        let hc_socket = root.join("hc.sock");

        let username = current_username();

        // Generate Host CA and User CA via ssh-keygen.
        let host_ca = root.join("host_ca");
        let user_ca = root.join("user_ca");
        run_ssh_keygen(&["-q", "-t", "ed25519", "-N", "", "-f", path_str(&host_ca)]);
        run_ssh_keygen(&["-q", "-t", "ed25519", "-N", "", "-f", path_str(&user_ca)]);

        // Generate host keys and sign host certificates with Host CA.
        let jump_host_key = root.join("jump_host");
        let target_host_key = root.join("target_host");
        run_ssh_keygen(&[
            "-q",
            "-t",
            "ed25519",
            "-N",
            "",
            "-f",
            path_str(&jump_host_key),
        ]);
        run_ssh_keygen(&[
            "-q",
            "-t",
            "ed25519",
            "-N",
            "",
            "-f",
            path_str(&target_host_key),
        ]);
        run_ssh_keygen(&[
            "-q",
            "-s",
            path_str(&host_ca),
            "-I",
            "jump-host-cert",
            "-h",
            "-n",
            "127.0.0.1,localhost",
            "-V",
            "-5m:+1h",
            path_str(&root.join("jump_host.pub")),
        ]);
        run_ssh_keygen(&[
            "-q",
            "-s",
            path_str(&host_ca),
            "-I",
            "target-host-cert",
            "-h",
            "-n",
            "127.0.0.1,localhost",
            "-V",
            "-5m:+1h",
            path_str(&root.join("target_host.pub")),
        ]);

        // Generate passphrase-protected Ed25519 user key + cert for Jump Host.
        let jump_user_key = root.join("jump_user");
        let jump_user_pass = "jump-pass-123".to_owned();
        run_ssh_keygen(&[
            "-q",
            "-t",
            "ed25519",
            "-N",
            &jump_user_pass,
            "-f",
            path_str(&jump_user_key),
        ]);
        run_ssh_keygen(&[
            "-q",
            "-s",
            path_str(&user_ca),
            "-I",
            "jump-user-cert",
            "-n",
            &username,
            "-V",
            "-5m:+1h",
            path_str(&root.join("jump_user.pub")),
        ]);

        // Generate passphrase-protected RSA-2048 user key + cert for Target Machine
        // (verifies RSA-SHA2 certificate negotiation against modern OpenSSH sshd).
        let target_rsa_key = root.join("target_rsa");
        let target_rsa_pass = "target-rsa-456".to_owned();
        run_ssh_keygen(&[
            "-q",
            "-t",
            "rsa",
            "-b",
            "2048",
            "-N",
            &target_rsa_pass,
            "-f",
            path_str(&target_rsa_key),
        ]);
        run_ssh_keygen(&[
            "-q",
            "-s",
            path_str(&user_ca),
            "-I",
            "target-rsa-cert",
            "-n",
            &username,
            "-V",
            "-5m:+1h",
            path_str(&root.join("target_rsa.pub")),
        ]);

        // Generate an ECDSA-P256 keypair with our own generator for authorized_keys testing.
        let direct_ecdsa_pass = "ecdsa-pass-789".to_owned();
        let direct_ecdsa = generate_keypair(
            KeyAlgorithm::EcdsaP256,
            "anywhere-e2e",
            Some(&direct_ecdsa_pass),
        )
        .expect("generate ecdsa keypair");
        let auth_keys_path = root.join("authorized_keys");
        fs::write(
            &auth_keys_path,
            format!("{}\n", direct_ecdsa.public_key_openssh),
        )
        .expect("write authorized_keys");
        fs::set_permissions(&auth_keys_path, fs::Permissions::from_mode(0o600)).unwrap();

        let jump_port = reserve_ephemeral_port();
        let target_port = reserve_ephemeral_port();

        let jump_conf = root.join("jump_sshd_config");
        let target_conf = root.join("target_sshd_config");
        let user_ca_pub_path = root.join("user_ca.pub");

        fs::write(
            &jump_conf,
            format!(
                "Port {jump_port}\n\
                 ListenAddress 127.0.0.1\n\
                 HostKey {}\n\
                 HostCertificate {}\n\
                 TrustedUserCAKeys {}\n\
                 AuthorizedKeysFile /dev/null\n\
                 PidFile {}\n\
                 UsePAM no\n\
                 PasswordAuthentication no\n\
                 KbdInteractiveAuthentication no\n\
                 PermitRootLogin no\n\
                 StrictModes no\n\
                 AllowTcpForwarding yes\n\
                 PermitOpen any\n\
                 LogLevel VERBOSE\n",
                jump_host_key.display(),
                root.join("jump_host-cert.pub").display(),
                user_ca_pub_path.display(),
                root.join("jump.pid").display(),
            ),
        )
        .expect("write jump sshd_config");

        fs::write(
            &target_conf,
            format!(
                "Port {target_port}\n\
                 ListenAddress 127.0.0.1\n\
                 HostKey {}\n\
                 HostCertificate {}\n\
                 TrustedUserCAKeys {}\n\
                 AuthorizedKeysFile {}\n\
                 PidFile {}\n\
                 UsePAM no\n\
                 PasswordAuthentication no\n\
                 KbdInteractiveAuthentication no\n\
                 PermitRootLogin no\n\
                 StrictModes no\n\
                 AllowTcpForwarding no\n\
                 LogLevel VERBOSE\n",
                target_host_key.display(),
                root.join("target_host-cert.pub").display(),
                user_ca_pub_path.display(),
                auth_keys_path.display(),
                root.join("target.pid").display(),
            ),
        )
        .expect("write target sshd_config");

        let jump_proc = spawn_sshd(&jump_conf, &root.join("jump.log"));
        let target_proc = spawn_sshd(&target_conf, &root.join("target.log"));

        let harness = Self {
            host_ca_pub: fs::read_to_string(root.join("host_ca.pub"))
                .expect("read host_ca.pub")
                .trim()
                .to_owned(),
            jump_user_pem: fs::read_to_string(&jump_user_key).expect("read jump_user key"),
            jump_user_pass,
            jump_user_cert: fs::read_to_string(root.join("jump_user-cert.pub"))
                .expect("read jump_user cert"),
            target_rsa_pem: fs::read_to_string(&target_rsa_key).expect("read target_rsa key"),
            target_rsa_pass,
            target_rsa_cert: fs::read_to_string(root.join("target_rsa-cert.pub"))
                .expect("read target_rsa cert"),
            direct_ecdsa_pem: direct_ecdsa.private_key_pem.expose().to_owned(),
            direct_ecdsa_pass,
            root,
            hc_session,
            hc_socket,
            xdg_state,
            xdg_config,
            xdg_runtime,
            username,
            jump_port,
            target_port,
            jump_proc: Some(jump_proc),
            target_proc: Some(target_proc),
        };

        wait_port_ready(harness.jump_port, &harness.root.join("jump.log")).await;
        wait_port_ready(harness.target_port, &harness.root.join("target.log")).await;
        harness
    }

    fn ca_known_hosts(&self) -> KnownHostsStore {
        let text = format!("@cert-authority [127.0.0.1]:* {}\n", self.host_ca_pub);
        KnownHostsStore::parse(&text).expect("parse @cert-authority known_hosts")
    }

    fn jump_spec(&self) -> JumpHostSpec {
        JumpHostSpec {
            id: "jump-1".into(),
            host: "127.0.0.1".into(),
            port: self.jump_port,
            username: self.username.clone(),
            credential: SshCredential::Certificate {
                private_key_pem: SecretText::new(self.jump_user_pem.clone()),
                passphrase: Some(SecretText::new(self.jump_user_pass.clone())),
                certificate_openssh: self.jump_user_cert.clone(),
            },
        }
    }

    fn target_bootstrap(&self) -> BootstrapOptions {
        let bin = resolve_herdr_core_bin()
            .expect("herdr-core binary not found via HERDR_CORE_BIN, $HOME/.local/bin/herdr-core, or PATH");
        BootstrapOptions::unix()
            .with_session(&self.hc_session)
            .with_binary_path(bin.to_string_lossy().into_owned())
            .with_env("HC_SOCKET", self.hc_socket.to_string_lossy().into_owned())
            .with_env(
                "XDG_STATE_HOME",
                self.xdg_state.to_string_lossy().into_owned(),
            )
            .with_env(
                "XDG_CONFIG_HOME",
                self.xdg_config.to_string_lossy().into_owned(),
            )
            .with_env(
                "XDG_RUNTIME_DIR",
                self.xdg_runtime.to_string_lossy().into_owned(),
            )
    }

    fn jumped_target_profile(&self, id: &str) -> SshProfile {
        SshProfile {
            id: id.into(),
            host: "127.0.0.1".into(),
            port: self.target_port,
            username: self.username.clone(),
            credential: SshCredential::Certificate {
                private_key_pem: SecretText::new(self.target_rsa_pem.clone()),
                passphrase: Some(SecretText::new(self.target_rsa_pass.clone())),
                certificate_openssh: self.target_rsa_cert.clone(),
            },
            jump_host: Some(self.jump_spec()),
            bootstrap: self.target_bootstrap(),
        }
    }
}

fn path_str(p: &Path) -> &str {
    p.to_str().expect("utf-8 temp path")
}

fn current_username() -> String {
    if let Ok(user) = std::env::var("USER")
        && !user.is_empty()
    {
        return user;
    }
    let out = Command::new("id").arg("-un").output().expect("run id -un");
    String::from_utf8_lossy(&out.stdout).trim().to_owned()
}

fn run_ssh_keygen(args: &[&str]) {
    let output = Command::new("ssh-keygen")
        .args(args)
        .stdin(Stdio::null())
        .output()
        .expect("spawn ssh-keygen");
    assert!(
        output.status.success(),
        "ssh-keygen {:?} failed: {}",
        args,
        String::from_utf8_lossy(&output.stderr)
    );
}

fn reserve_ephemeral_port() -> u16 {
    let listener = std::net::TcpListener::bind("127.0.0.1:0").expect("bind ephemeral port");
    listener.local_addr().unwrap().port()
}

fn spawn_sshd(config: &Path, log_path: &Path) -> Child {
    let log = fs::File::create(log_path).expect("create sshd log");
    let log_err = log.try_clone().expect("clone sshd log fd");
    Command::new("/usr/sbin/sshd")
        .args(["-D", "-e", "-f", path_str(config)])
        .stdin(Stdio::null())
        .stdout(Stdio::from(log))
        .stderr(Stdio::from(log_err))
        .spawn()
        .expect("spawn /usr/sbin/sshd")
}

async fn wait_port_ready(port: u16, log_path: &Path) {
    let deadline = tokio::time::Instant::now() + Duration::from_secs(5);
    loop {
        if tokio::net::TcpStream::connect(("127.0.0.1", port))
            .await
            .is_ok()
        {
            return;
        }
        if tokio::time::Instant::now() >= deadline {
            let log = fs::read_to_string(log_path).unwrap_or_default();
            panic!("sshd on port {port} did not become ready in time. Log:\n{log}");
        }
        tokio::time::sleep(Duration::from_millis(40)).await;
    }
}

#[tokio::test]
async fn single_hop_jump_host_ca_cert_bridges_to_isolated_herdr_core_hello() {
    let harness = SshdHarness::start().await;
    let verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> =
        Arc::new(KnownHostsVerifier::strict(harness.ca_known_hosts()));
    let auth: Arc<dyn anywhere_ssh::AuthCallbacks> = Arc::new(NoopAuthCallbacks);
    let pool = JumpHostPool::new(ConnectPolicy::default());

    let profile = harness.jumped_target_profile("target-main");
    let conn = pool
        .connect(&profile, verifier, auth, None)
        .await
        .expect("connect to target via single-hop Jump Host with CA certs");

    let bridge = conn
        .open_herdr_core(&profile.bootstrap)
        .await
        .expect("open no-PTY herdr-core connect stream");
    let (read_half, mut write_half) = tokio::io::split(bridge);
    let mut lines = BufReader::new(read_half);

    // Send a plain-mode JSON-RPC hello handshake and verify core response.
    write_half
        .write_all(
            b"{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"hello\",\"params\":{\"generation\":1,\"framed\":false}}\n",
        )
        .await
        .expect("write hello request");
    write_half.flush().await.expect("flush hello request");

    let hello_json: serde_json::Value = tokio::time::timeout(Duration::from_secs(15), async {
        let mut line = String::new();
        loop {
            line.clear();
            let n = lines.read_line(&mut line).await.expect("read hello line");
            assert!(n > 0, "herdr-core connect closed before replying to hello");
            if let Ok(val) = serde_json::from_str::<serde_json::Value>(line.trim())
                && val.get("id").and_then(|v| v.as_u64()) == Some(1)
            {
                return val;
            }
        }
    })
    .await
    .expect("timed out waiting for herdr-core hello response");

    assert_eq!(hello_json["jsonrpc"], "2.0");
    assert_eq!(hello_json["result"]["generation"], 1);
    assert!(
        hello_json["result"]["core"]["id"]
            .as_str()
            .is_some_and(|s| !s.is_empty()),
        "expected non-empty core.id in hello result: {hello_json}"
    );

    // Explicitly stop the isolated Core before closing the channel.
    write_half
        .write_all(b"{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"server.stop\",\"params\":{}}\n")
        .await
        .expect("write server.stop");
    write_half.flush().await.expect("flush server.stop");
    let mut stop_line = String::new();
    let _ = tokio::time::timeout(Duration::from_secs(5), lines.read_line(&mut stop_line)).await;

    drop(lines);
    drop(write_half);
    conn.disconnect().await;
    pool.disconnect_all().await;
}

#[tokio::test]
async fn jump_host_pool_multiplexes_concurrent_targets_and_cascades_disconnect() {
    let harness = SshdHarness::start().await;
    let verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> =
        Arc::new(KnownHostsVerifier::strict(harness.ca_known_hosts()));
    let auth: Arc<dyn anywhere_ssh::AuthCallbacks> = Arc::new(NoopAuthCallbacks);
    let pool = JumpHostPool::new(ConnectPolicy::default());

    let p1 = harness.jumped_target_profile("target-a");
    let p2 = harness.jumped_target_profile("target-b");

    // Connect two targets concurrently over the same named Jump Host.
    let (c1, c2) = tokio::try_join!(
        pool.connect(&p1, Arc::clone(&verifier), Arc::clone(&auth), None),
        pool.connect(&p2, Arc::clone(&verifier), Arc::clone(&auth), None),
    )
        .expect("concurrent targets should share single Jump Host");

    assert_eq!(pool.jump_dial_count(), 1);
    assert_eq!(pool.active_jump_host_count(), 1);

    let (o1, o2) = tokio::try_join!(c1.exec_once("printf one"), c2.exec_once("printf two"))
        .expect("concurrent execs over multiplexed Jump Host");
    assert_eq!(o1.stdout, b"one");
    assert_eq!(o2.stdout, b"two");

    let mut d1 = c1.subscribe_disconnect();
    let mut d2 = c2.subscribe_disconnect();

    // Closing the outer Jump Host must cascade disconnect notifications to both targets.
    pool.disconnect_jump_host("jump-1").await;

    let ev1 = tokio::time::timeout(Duration::from_secs(5), async {
        loop {
            if let Some(ev) = d1.borrow().clone() {
                return ev;
            }
            d1.changed().await.expect("d1 watch open");
        }
    })
    .await
    .expect("target-a cascade disconnect");
    let ev2 = tokio::time::timeout(Duration::from_secs(5), async {
        loop {
            if let Some(ev) = d2.borrow().clone() {
                return ev;
            }
            d2.changed().await.expect("d2 watch open");
        }
    })
    .await
    .expect("target-b cascade disconnect");

    assert_eq!(ev1.hop, HopKind::JumpHost);
    assert_eq!(ev2.hop, HopKind::JumpHost);
    assert_eq!(pool.active_jump_host_count(), 0);
}

#[tokio::test]
async fn real_sshd_host_key_revocation_tofu_passphrase_key_and_hc_missing_diagnostics() {
    let harness = SshdHarness::start().await;

    // 1. @revoked on the host CA hard-blocks connection to real sshd.
    let revoked_store =
        KnownHostsStore::parse(&format!("@revoked [127.0.0.1]:* {}\n", harness.host_ca_pub))
            .unwrap();
    let revoked_pool = JumpHostPool::new(ConnectPolicy::default());
    let revoked_verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> =
        Arc::new(KnownHostsVerifier::strict(revoked_store));
    let noop_auth: Arc<dyn anywhere_ssh::AuthCallbacks> = Arc::new(NoopAuthCallbacks);
    let direct_profile = SshProfile {
        id: "direct-ecdsa".into(),
        host: "127.0.0.1".into(),
        port: harness.target_port,
        username: harness.username.clone(),
        credential: SshCredential::PrivateKey {
            private_key_pem: SecretText::new(harness.direct_ecdsa_pem.clone()),
            passphrase: Some(SecretText::new(harness.direct_ecdsa_pass.clone())),
        },
        jump_host: None,
        bootstrap: BootstrapOptions::unix().with_binary_path("/nonexistent/herdr-core-missing"),
    };
    let revoked_err = match revoked_pool
        .connect(&direct_profile, revoked_verifier, Arc::clone(&noop_auth), None)
        .await
    {
        Ok(_) => panic!("revoked host CA must block connection"),
        Err(err) => err,
    };
    assert_eq!(revoked_err.stage(), DiagnosticStage::HostKey);
    assert!(matches!(
        revoked_err,
        SshError::HostKey {
            reason: HostKeyFailure::Revoked { .. },
            ..
        }
    ));

    // 2. Empty known_hosts triggers TOFU SHA-256 fingerprint prompt once, then trusts on reconnect.
    let tofu_prompts = Arc::new(AtomicUsize::new(0));
    let counter = Arc::clone(&tofu_prompts);
    let tofu_verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> = Arc::new(KnownHostsVerifier::new(
        KnownHostsStore::new(),
        move |prompt: HostKeyPrompt| {
            let counter = Arc::clone(&counter);
            async move {
                assert!(prompt.fingerprint_sha256.starts_with("SHA256:"));
                counter.fetch_add(1, Ordering::SeqCst);
                HostKeyDecision::AcceptAndRemember
            }
        },
    ));
    let pool = JumpHostPool::new(ConnectPolicy::default());

    let conn1 = pool
        .connect(
            &direct_profile,
            Arc::clone(&tofu_verifier),
            Arc::clone(&noop_auth),
            None,
        )
        .await
        .expect("first connection accepted via TOFU with encrypted ECDSA key");
    assert_eq!(tofu_prompts.load(Ordering::SeqCst), 1);

    // 3. Missing herdr-core binary on remote host diagnoses as HcMissing (exit 127).
    let mut bridge = conn1
        .open_herdr_core(&direct_profile.bootstrap)
        .await
        .expect("exec channel opens before remote shell exits 127");
    let mut buf = Vec::new();
    let _ = bridge.read_to_end(&mut buf).await;
    bridge.wait_closed().await;
    let hc_err = bridge.diagnose_close();
    assert_eq!(hc_err.stage(), DiagnosticStage::HcMissing);
    assert!(hc_err.should_pause_retry());
    conn1.disconnect().await;

    // Reconnect reuses persisted TOFU host key without prompting again.
    let conn2 = pool
        .connect(&direct_profile, tofu_verifier, noop_auth, None)
        .await
        .expect("second connection trusted without TOFU prompt");
    assert_eq!(tofu_prompts.load(Ordering::SeqCst), 1);
    conn2.disconnect().await;
}

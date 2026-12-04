use std::borrow::Cow;
use std::future::Future;
use std::pin::Pin;
use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Duration;

use anywhere_ssh::{
    AuthCallbacks, BootstrapOptions, ConnectPolicy, DiagnosticStage, JumpHostPool, JumpHostSpec,
    KeyboardInteractiveRequest, KnownHostsStore, KnownHostsVerifier, NoopAuthCallbacks,
    PasswordPrompt, SecretText, SshCredential, SshError, SshProfile, validate_hop_chain,
};
use russh::keys::ssh_key::{self, Algorithm, PrivateKey, certificate};
use russh::server::{self, Auth, ChannelOpenHandle, Msg, Response, Server as _, Session, VerifiedPublicKey};
use russh::{Channel, ChannelId, MethodKind, MethodSet};

fn dummy_jump(id: &str) -> JumpHostSpec {
    JumpHostSpec {
        id: id.into(),
        host: "127.0.0.1".into(),
        port: 22,
        username: "user".into(),
        credential: SshCredential::Interactive,
    }
}

#[test]
fn hop_chain_allows_zero_or_one_jump_and_rejects_multi_hop() {
    assert!(validate_hop_chain(&[]).is_ok());
    assert!(validate_hop_chain(&[dummy_jump("jump-1")]).is_ok());

    let err = validate_hop_chain(&[dummy_jump("jump-1"), dummy_jump("jump-2")])
        .expect_err("multi-hop chain must be rejected");
    assert!(matches!(err, SshError::MultiHopUnsupported { .. }));
    assert_eq!(err.stage(), DiagnosticStage::Config);
}

#[tokio::test]
async fn unresolvable_host_reports_dns_stage_and_refused_port_reports_tcp_stage() {
    let verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> =
        Arc::new(KnownHostsVerifier::strict(KnownHostsStore::new()));
    let auth: Arc<dyn AuthCallbacks> = Arc::new(NoopAuthCallbacks);
    let pool = JumpHostPool::new(ConnectPolicy {
        connect_timeout: Duration::from_secs(3),
        ..ConnectPolicy::default()
    });

    // .invalid is reserved by RFC 2606 and must fail DNS resolution.
    let dns_profile = SshProfile {
        id: "dns-fail".into(),
        host: "nonexistent.anywhere.invalid".into(),
        port: 22,
        username: "alice".into(),
        credential: SshCredential::Interactive,
        jump_host: None,
        bootstrap: BootstrapOptions::unix(),
    };
    let dns_err = match pool
        .connect(&dns_profile, Arc::clone(&verifier), Arc::clone(&auth), None)
        .await
    {
        Ok(_) => panic!("DNS should fail for .invalid domain"),
        Err(err) => err,
    };
    assert_eq!(dns_err.stage(), DiagnosticStage::Dns);
    assert!(!dns_err.should_pause_retry());

    // Bind an ephemeral port and immediately drop the listener to guarantee connection refused.
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let unused_port = listener.local_addr().unwrap().port();
    drop(listener);

    let tcp_profile = SshProfile {
        id: "tcp-fail".into(),
        host: "127.0.0.1".into(),
        port: unused_port,
        username: "alice".into(),
        credential: SshCredential::Interactive,
        jump_host: None,
        bootstrap: BootstrapOptions::unix(),
    };
    let tcp_err = match pool.connect(&tcp_profile, verifier, auth, None).await {
        Ok(_) => panic!("TCP connection should fail on closed port"),
        Err(err) => err,
    };
    assert_eq!(tcp_err.stage(), DiagnosticStage::Tcp);
    assert!(!tcp_err.should_pause_retry());
}

#[tokio::test]
async fn expired_user_certificate_is_rejected_locally_before_network_dial() {
    let ca = PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let user = PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let mut builder = certificate::Builder::new_with_random_nonce(
        &mut russh::keys::key::safe_rng(),
        user.public_key(),
        1_000,
        2_000,
    )
    .unwrap();
    builder.serial(1).unwrap();
    builder.key_id("expired-local").unwrap();
    builder.cert_type(certificate::CertType::User).unwrap();
    builder.valid_principal("alice").unwrap();
    let cert = builder.sign(&ca).unwrap().to_openssh().unwrap();
    let pem = user.to_openssh(ssh_key::LineEnding::LF).unwrap();

    let verifier: Arc<dyn anywhere_ssh::HostKeyVerifier> =
        Arc::new(KnownHostsVerifier::strict(KnownHostsStore::new()));
    let pool = JumpHostPool::new(ConnectPolicy::default());

    // Even with a closed port, expired certificate fails locally at Auth stage before dialing.
    let profile = SshProfile {
        id: "expired-cert".into(),
        host: "127.0.0.1".into(),
        port: 1,
        username: "alice".into(),
        credential: SshCredential::Certificate {
            private_key_pem: SecretText::new(pem.as_str()),
            passphrase: None,
            certificate_openssh: cert,
        },
        jump_host: None,
        bootstrap: BootstrapOptions::unix(),
    };
    let err = match pool
        .connect(&profile, verifier, Arc::new(NoopAuthCallbacks), None)
        .await
    {
        Ok(_) => panic!("expired certificate must be blocked locally"),
        Err(err) => err,
    };
    assert!(matches!(err, SshError::CertificateExpired { .. }));
    assert_eq!(err.stage(), DiagnosticStage::Auth);
    assert!(err.should_pause_retry());
}

#[derive(Clone)]
enum MockAuthMode {
    KeyboardInteractiveOtp(&'static str),
    PasswordOnly(&'static str),
    /// PAM-style: only keyboard-interactive, one hidden `Password:` prompt.
    PamPassword(&'static str),
    PubkeyThenOtp {
        expected_key: ssh_key::PublicKey,
        otp: &'static str,
    },
}

#[derive(Clone)]
struct MockServer {
    mode: MockAuthMode,
}

struct MockHandler {
    mode: MockAuthMode,
    pubkey_passed: bool,
}

impl server::Server for MockServer {
    type Handler = MockHandler;

    fn new_client(&mut self, _peer_addr: Option<std::net::SocketAddr>) -> Self::Handler {
        MockHandler {
            mode: self.mode.clone(),
            pubkey_passed: false,
        }
    }
}

impl server::Handler for MockHandler {
    type Error = russh::Error;

    async fn auth_publickey(
        &mut self,
        _user: &str,
        public_key: VerifiedPublicKey<'_>,
    ) -> Result<Auth, Self::Error> {
        if let MockAuthMode::PubkeyThenOtp { expected_key, .. } = &self.mode
            && public_key.public_key.key_data() == expected_key.key_data()
        {
            self.pubkey_passed = true;
            let mut methods = MethodSet::empty();
            methods.push(MethodKind::KeyboardInteractive);
            return Ok(Auth::Reject {
                proceed_with_methods: Some(methods),
                partial_success: true,
            });
        }
        Ok(Auth::reject())
    }

    async fn auth_keyboard_interactive<'a>(
        &'a mut self,
        _user: &str,
        _submethods: &str,
        response: Option<Response<'a>>,
    ) -> Result<Auth, Self::Error> {
        if let MockAuthMode::PamPassword(expected) = &self.mode {
            return Ok(match response {
                None => Auth::Partial {
                    name: Cow::Borrowed(""),
                    instructions: Cow::Borrowed(""),
                    prompts: Cow::Owned(vec![(Cow::Borrowed("Password: "), false)]),
                },
                Some(mut resp) => {
                    let first = resp
                        .next()
                        .map(|b| String::from_utf8_lossy(b.as_ref()).into_owned());
                    if first.as_deref() == Some(*expected) {
                        Auth::Accept
                    } else {
                        Auth::reject()
                    }
                }
            });
        }
        let expected = match &self.mode {
            MockAuthMode::KeyboardInteractiveOtp(otp) => *otp,
            MockAuthMode::PubkeyThenOtp { otp, .. } if self.pubkey_passed => *otp,
            _ => {
                let mut methods = MethodSet::empty();
                methods.push(MethodKind::Password);
                return Ok(Auth::Reject {
                    proceed_with_methods: Some(methods),
                    partial_success: false,
                });
            }
        };

        match response {
            None => Ok(Auth::Partial {
                name: Cow::Borrowed("MFA"),
                instructions: Cow::Borrowed("Enter OTP"),
                prompts: Cow::Owned(vec![(Cow::Borrowed("Verification code: "), false)]),
            }),
            Some(mut resp) => {
                let first = resp
                    .next()
                    .map(|b| String::from_utf8_lossy(b.as_ref()).into_owned());
                if first.as_deref() == Some(expected) {
                    Ok(Auth::Accept)
                } else {
                    Ok(Auth::reject())
                }
            }
        }
    }

    async fn auth_password(&mut self, _user: &str, password: &str) -> Result<Auth, Self::Error> {
        match &self.mode {
            MockAuthMode::PasswordOnly(expected) if password == *expected => Ok(Auth::Accept),
            _ => Ok(Auth::reject()),
        }
    }

    async fn channel_open_session(
        &mut self,
        _channel: Channel<Msg>,
        reply: ChannelOpenHandle,
        _session: &mut Session,
    ) -> Result<(), Self::Error> {
        reply.accept().await;
        Ok(())
    }

    async fn exec_request(
        &mut self,
        channel: ChannelId,
        data: &[u8],
        session: &mut Session,
    ) -> Result<(), Self::Error> {
        session.channel_success(channel)?;
        let reply = format!("ok:{}", String::from_utf8_lossy(data));
        session.data(channel, reply.into_bytes())?;
        session.exit_status_request(channel, 0)?;
        session.eof(channel)?;
        session.close(channel)?;
        Ok(())
    }
}

struct TestInteractiveCallbacks {
    otp: Option<&'static str>,
    password: Option<&'static str>,
    kb_calls: AtomicUsize,
    pw_calls: AtomicUsize,
}

impl AuthCallbacks for TestInteractiveCallbacks {
    fn keyboard_interactive<'a>(
        &'a self,
        request: KeyboardInteractiveRequest,
    ) -> Pin<Box<dyn Future<Output = Result<Option<Vec<SecretText>>, SshError>> + Send + 'a>> {
        Box::pin(async move {
            self.kb_calls.fetch_add(1, Ordering::SeqCst);
            let Some(otp) = self.otp else {
                return Ok(None);
            };
            let answers = request
                .prompts
                .iter()
                .map(|_| SecretText::new(otp))
                .collect();
            Ok(Some(answers))
        })
    }

    fn password<'a>(
        &'a self,
        _prompt: PasswordPrompt,
    ) -> Pin<Box<dyn Future<Output = Result<Option<SecretText>, SshError>> + Send + 'a>> {
        Box::pin(async move {
            self.pw_calls.fetch_add(1, Ordering::SeqCst);
            Ok(self.password.map(SecretText::new))
        })
    }
}

async fn start_mock_server(mode: MockAuthMode) -> (u16, ssh_key::PublicKey, tokio::task::JoinHandle<()>) {
    let host_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let host_pub = host_key.public_key().clone();
    let cfg = server::Config {
        auth_rejection_time: Duration::from_millis(10),
        auth_rejection_time_initial: Some(Duration::from_millis(0)),
        keys: vec![host_key],
        ..server::Config::default()
    };

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let handle = tokio::spawn(async move {
        let mut srv = MockServer { mode };
        let _ = srv.run_on_socket(Arc::new(cfg), &listener).await;
    });
    (port, host_pub, handle)
}

#[tokio::test]
async fn interactive_auth_chain_supports_keyboard_interactive_password_and_pubkey_mfa() {
    // 1. Standalone keyboard-interactive OTP
    let (port_kb, host_pub_kb, srv_kb) =
        start_mock_server(MockAuthMode::KeyboardInteractiveOtp("654321")).await;
    let mut store = KnownHostsStore::new();
    store.add_host_key("127.0.0.1", port_kb, &host_pub_kb).unwrap();
    let cbs = Arc::new(TestInteractiveCallbacks {
        otp: Some("654321"),
        password: None,
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool = JumpHostPool::new(ConnectPolicy::default());
    let conn = pool
        .connect(
            &SshProfile {
                id: "kb-only".into(),
                host: "127.0.0.1".into(),
                port: port_kb,
                username: "alice".into(),
                credential: SshCredential::Interactive,
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store)),
            Arc::clone(&cbs) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("keyboard-interactive auth should succeed");
    let out = conn.exec_once("ping").await.unwrap();
    assert_eq!(out.stdout, b"ok:ping");
    assert_eq!(cbs.kb_calls.load(Ordering::SeqCst), 1);
    conn.disconnect().await;
    srv_kb.abort();

    // 2. Password callback fallback when keyboard-interactive is rejected
    let (port_pw, host_pub_pw, srv_pw) =
        start_mock_server(MockAuthMode::PasswordOnly("hunter2")).await;
    let mut store = KnownHostsStore::new();
    store.add_host_key("127.0.0.1", port_pw, &host_pub_pw).unwrap();
    let cbs = Arc::new(TestInteractiveCallbacks {
        otp: None,
        password: Some("hunter2"),
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool = JumpHostPool::new(ConnectPolicy::default());
    let conn = pool
        .connect(
            &SshProfile {
                id: "pw-fallback".into(),
                host: "127.0.0.1".into(),
                port: port_pw,
                username: "alice".into(),
                credential: SshCredential::Interactive,
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store)),
            Arc::clone(&cbs) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("password fallback auth should succeed");
    assert_eq!(cbs.pw_calls.load(Ordering::SeqCst), 1);
    conn.disconnect().await;
    srv_pw.abort();

    // 3. Public key partial_success chaining into keyboard-interactive OTP
    let user_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let pem = user_key.to_openssh(ssh_key::LineEnding::LF).unwrap();
    let (port_mfa, host_pub_mfa, srv_mfa) = start_mock_server(MockAuthMode::PubkeyThenOtp {
        expected_key: user_key.public_key().clone(),
        otp: "998877",
    })
    .await;
    let mut store = KnownHostsStore::new();
    store
        .add_host_key("127.0.0.1", port_mfa, &host_pub_mfa)
        .unwrap();
    let cbs = Arc::new(TestInteractiveCallbacks {
        otp: Some("998877"),
        password: None,
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool = JumpHostPool::new(ConnectPolicy::default());
    let conn = pool
        .connect(
            &SshProfile {
                id: "pubkey-plus-otp".into(),
                host: "127.0.0.1".into(),
                port: port_mfa,
                username: "alice".into(),
                credential: SshCredential::PrivateKey {
                    private_key_pem: SecretText::new(pem.as_str()),
                    passphrase: None,
                },
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store)),
            Arc::clone(&cbs) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("pubkey partial_success + OTP should succeed");
    assert_eq!(cbs.kb_calls.load(Ordering::SeqCst), 1);
    conn.disconnect().await;
    srv_mfa.abort();
}

#[tokio::test]
async fn rejected_pubkey_and_certificate_fall_back_to_keyboard_interactive_and_password() {
    let wrong_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let wrong_pem = wrong_key.to_openssh(ssh_key::LineEnding::LF).unwrap();

    // 1. Pubkey rejected (partial_success: false) -> falls back to keyboard-interactive OTP.
    let (port_kb, host_pub_kb, srv_kb) =
        start_mock_server(MockAuthMode::KeyboardInteractiveOtp("112233")).await;
    let mut store_kb = KnownHostsStore::new();
    store_kb
        .add_host_key("127.0.0.1", port_kb, &host_pub_kb)
        .unwrap();
    let cbs_kb = Arc::new(TestInteractiveCallbacks {
        otp: Some("112233"),
        password: None,
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool_kb = JumpHostPool::new(ConnectPolicy::default());
    let conn_kb = pool_kb
        .connect(
            &SshProfile {
                id: "pubkey-reject-to-otp".into(),
                host: "127.0.0.1".into(),
                port: port_kb,
                username: "alice".into(),
                credential: SshCredential::PrivateKey {
                    private_key_pem: SecretText::new(wrong_pem.as_str()),
                    passphrase: None,
                },
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store_kb)),
            Arc::clone(&cbs_kb) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("rejected pubkey should fall back to keyboard-interactive");
    assert_eq!(cbs_kb.kb_calls.load(Ordering::SeqCst), 1);
    conn_kb.disconnect().await;
    srv_kb.abort();

    // 2. Pubkey rejected (partial_success: false) -> falls back through keyboard-interactive to password.
    let (port_pw, host_pub_pw, srv_pw) =
        start_mock_server(MockAuthMode::PasswordOnly("fallback-pw")).await;
    let mut store_pw = KnownHostsStore::new();
    store_pw
        .add_host_key("127.0.0.1", port_pw, &host_pub_pw)
        .unwrap();
    let cbs_pw = Arc::new(TestInteractiveCallbacks {
        otp: None,
        password: Some("fallback-pw"),
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool_pw = JumpHostPool::new(ConnectPolicy::default());
    let conn_pw = pool_pw
        .connect(
            &SshProfile {
                id: "pubkey-reject-to-pw".into(),
                host: "127.0.0.1".into(),
                port: port_pw,
                username: "alice".into(),
                credential: SshCredential::PrivateKey {
                    private_key_pem: SecretText::new(wrong_pem.as_str()),
                    passphrase: None,
                },
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store_pw)),
            Arc::clone(&cbs_pw) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("rejected pubkey should fall back to password");
    assert_eq!(cbs_pw.pw_calls.load(Ordering::SeqCst), 1);
    conn_pw.disconnect().await;
    srv_pw.abort();

    // 3. Valid-window certificate rejected by server -> falls back to password.
    let ca = PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .unwrap()
        .as_secs();
    let mut builder = certificate::Builder::new_with_random_nonce(
        &mut russh::keys::key::safe_rng(),
        wrong_key.public_key(),
        now.saturating_sub(60),
        now + 3600,
    )
    .unwrap();
    builder.serial(7).unwrap();
    builder.key_id("fallback-cert").unwrap();
    builder.cert_type(certificate::CertType::User).unwrap();
    builder.valid_principal("alice").unwrap();
    let cert_openssh = builder.sign(&ca).unwrap().to_openssh().unwrap();

    let (port_cert, host_pub_cert, srv_cert) =
        start_mock_server(MockAuthMode::PasswordOnly("cert-fallback")).await;
    let mut store_cert = KnownHostsStore::new();
    store_cert
        .add_host_key("127.0.0.1", port_cert, &host_pub_cert)
        .unwrap();
    let cbs_cert = Arc::new(TestInteractiveCallbacks {
        otp: None,
        password: Some("cert-fallback"),
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool_cert = JumpHostPool::new(ConnectPolicy::default());
    let conn_cert = pool_cert
        .connect(
            &SshProfile {
                id: "cert-reject-to-pw".into(),
                host: "127.0.0.1".into(),
                port: port_cert,
                username: "alice".into(),
                credential: SshCredential::Certificate {
                    private_key_pem: SecretText::new(wrong_pem.as_str()),
                    passphrase: None,
                    certificate_openssh: cert_openssh,
                },
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store_cert)),
            Arc::clone(&cbs_cert) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await
        .expect("rejected certificate should fall back to password");
    assert_eq!(cbs_cert.pw_calls.load(Ordering::SeqCst), 1);
    conn_cert.disconnect().await;
    srv_cert.abort();
}

#[tokio::test]
async fn connect_with_callbacks_isolates_per_dial_verifier_and_auth_on_shared_target() {
    use anywhere_ssh::{HopKind, HostKeyVerifier};
    use russh::keys::PublicKeyOrCertificate;
    use std::sync::Mutex;

    struct RecordingVerifier {
        inner: KnownHostsVerifier,
        hops: Mutex<Vec<HopKind>>,
    }

    impl HostKeyVerifier for RecordingVerifier {
        fn verify_server_key<'a>(
            &'a self,
            host: &'a str,
            port: u16,
            presented: &'a PublicKeyOrCertificate,
        ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
            self.inner.verify_server_key(host, port, presented)
        }

        fn verify_hop_server_key<'a>(
            &'a self,
            hop: HopKind,
            host: &'a str,
            port: u16,
            presented: &'a PublicKeyOrCertificate,
        ) -> Pin<Box<dyn Future<Output = Result<(), SshError>> + Send + 'a>> {
            self.hops.lock().unwrap().push(hop);
            self.inner.verify_server_key(host, port, presented)
        }
    }

    let (port, host_pub, srv) = start_mock_server(MockAuthMode::PasswordOnly("shared-pw")).await;
    let mut store = KnownHostsStore::new();
    store.add_host_key("127.0.0.1", port, &host_pub).unwrap();

    let pool = JumpHostPool::new(ConnectPolicy::default());

    let v1 = Arc::new(RecordingVerifier {
        inner: KnownHostsVerifier::strict(store.clone()),
        hops: Mutex::new(Vec::new()),
    });
    let v2 = Arc::new(RecordingVerifier {
        inner: KnownHostsVerifier::strict(store),
        hops: Mutex::new(Vec::new()),
    });
    let cb1 = Arc::new(TestInteractiveCallbacks {
        otp: None,
        password: Some("shared-pw"),
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let cb2 = Arc::new(TestInteractiveCallbacks {
        otp: None,
        password: Some("shared-pw"),
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });

    let p1 = SshProfile {
        id: "m1".into(),
        host: "127.0.0.1".into(),
        port,
        username: "alice".into(),
        credential: SshCredential::Interactive,
        jump_host: None,
        bootstrap: BootstrapOptions::unix(),
    };
    let p2 = SshProfile {
        id: "m2".into(),
        ..p1.clone()
    };

    let (r1, r2) = tokio::join!(
        pool.connect(&p1, Arc::clone(&v1) as Arc<dyn HostKeyVerifier>, Arc::clone(&cb1) as Arc<dyn AuthCallbacks>, None),
        pool.connect(&p2, Arc::clone(&v2) as Arc<dyn HostKeyVerifier>, Arc::clone(&cb2) as Arc<dyn AuthCallbacks>, None),
    );
    let c1 = r1.expect("first dial succeeds");
    let c2 = r2.expect("second dial succeeds");

    assert_eq!(*v1.hops.lock().unwrap(), vec![HopKind::Target]);
    assert_eq!(*v2.hops.lock().unwrap(), vec![HopKind::Target]);
    assert_eq!(cb1.pw_calls.load(Ordering::SeqCst), 1);
    assert_eq!(cb2.pw_calls.load(Ordering::SeqCst), 1);

    c1.disconnect().await;
    c2.disconnect().await;
    srv.abort();
}

async fn connect_with_credential(
    mode: MockAuthMode,
    credential: SshCredential,
    fallback_password: Option<&'static str>,
) -> (Result<(), SshError>, usize, usize) {
    connect_with_answers(mode, credential, None, fallback_password).await
}

async fn connect_with_answers(
    mode: MockAuthMode,
    credential: SshCredential,
    fallback_answer: Option<&'static str>,
    fallback_password: Option<&'static str>,
) -> (Result<(), SshError>, usize, usize) {
    let (port, host_pub, srv) = start_mock_server(mode).await;
    let mut store = KnownHostsStore::new();
    store.add_host_key("127.0.0.1", port, &host_pub).unwrap();
    let cbs = Arc::new(TestInteractiveCallbacks {
        otp: fallback_answer,
        password: fallback_password,
        kb_calls: AtomicUsize::new(0),
        pw_calls: AtomicUsize::new(0),
    });
    let pool = JumpHostPool::new(ConnectPolicy::default());
    let result = pool
        .connect(
            &SshProfile {
                id: "saved-password".into(),
                host: "127.0.0.1".into(),
                port,
                username: "alice".into(),
                credential,
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(KnownHostsVerifier::strict(store)),
            Arc::clone(&cbs) as Arc<dyn AuthCallbacks>,
            None,
        )
        .await;
    let outcome = match result {
        Ok(conn) => {
            conn.disconnect().await;
            Ok(())
        }
        Err(err) => Err(err),
    };
    srv.abort();
    (
        outcome,
        cbs.kb_calls.load(Ordering::SeqCst),
        cbs.pw_calls.load(Ordering::SeqCst),
    )
}

#[tokio::test]
async fn saved_password_signs_in_without_prompting() {
    let (result, kb, pw) = connect_with_credential(
        MockAuthMode::PasswordOnly("hunter2"),
        SshCredential::Password {
            password: SecretText::new("hunter2"),
        },
        None,
    )
    .await;
    result.expect("saved password should authenticate");
    assert_eq!((kb, pw), (0, 0));
}

#[tokio::test]
async fn saved_password_answers_a_pam_keyboard_interactive_prompt() {
    let (result, kb, pw) = connect_with_credential(
        MockAuthMode::PamPassword("hunter2"),
        SshCredential::Password {
            password: SecretText::new("hunter2"),
        },
        None,
    )
    .await;
    result.expect("saved password should answer the PAM prompt");
    assert_eq!((kb, pw), (0, 0));
}

#[tokio::test]
async fn rejected_saved_password_falls_back_to_asking() {
    let (result, _kb, pw) = connect_with_credential(
        MockAuthMode::PasswordOnly("right"),
        SshCredential::Password {
            password: SecretText::new("stale"),
        },
        Some("right"),
    )
    .await;
    result.expect("the prompted password should still get in");
    assert_eq!(pw, 1);
}

#[tokio::test]
async fn rejected_saved_password_on_pam_asks_the_user_once() {
    let (result, kb, _pw) = connect_with_answers(
        MockAuthMode::PamPassword("right"),
        SshCredential::Password {
            password: SecretText::new("stale"),
        },
        Some("right"),
        None,
    )
    .await;
    result.expect("the prompted answer should still get in");
    assert_eq!(kb, 1);
}

#[tokio::test]
async fn time_spent_checking_an_unknown_host_key_does_not_count_against_the_handshake() {
    let (port, _host_pub, srv) = start_mock_server(MockAuthMode::PasswordOnly("hunter2")).await;
    // The person reading the fingerprint takes longer than the handshake timeout.
    let verifier = KnownHostsVerifier::new(KnownHostsStore::new(), |_| async {
        tokio::time::sleep(Duration::from_millis(900)).await;
        anywhere_ssh::HostKeyDecision::AcceptOnce
    });
    let pool = JumpHostPool::new(ConnectPolicy {
        connect_timeout: Duration::from_millis(300),
        ..ConnectPolicy::default()
    });
    let conn = pool
        .connect(
            &SshProfile {
                id: "slow-reader".into(),
                host: "127.0.0.1".into(),
                port,
                username: "alice".into(),
                credential: SshCredential::Password {
                    password: SecretText::new("hunter2"),
                },
                jump_host: None,
                bootstrap: BootstrapOptions::unix(),
            },
            Arc::new(verifier),
            Arc::new(NoopAuthCallbacks),
            None,
        )
        .await
        .expect("waiting on the user is not a network timeout");
    conn.disconnect().await;
    srv.abort();
}

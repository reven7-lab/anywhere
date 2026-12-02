use anywhere_core::{AnywhereCore, LocalStore, MachineConnectionState, SshProfileRecord};
use anywhere_ffi::ssh_driver::{PromptBroker, SshDialDriver};
use anywhere_ffi::types::{
    FfiAuthPromptKind, FfiAuthResponse, FfiConnectCredentials, FfiCredentialInput,
    FfiCredentialKind, FfiHostKeyDecision, FfiHostKeyFailureReason,
};
use anywhere_ssh::{
    AuthCallbacks, ConnectPolicy, HopKind, HostKeyFailure, HostKeyVerifier, KeyAlgorithm,
    KeyboardInteractivePrompt, KeyboardInteractiveRequest, PasswordPrompt, RemoteOs, SshCredential,
    SshError, generate_keypair,
};
use russh::keys::PublicKeyOrCertificate;
use russh::keys::ssh_key::PublicKey;
use std::sync::Arc;

fn make_public_key() -> PublicKey {
    let kp = generate_keypair(KeyAlgorithm::Ed25519, "host-test", None).unwrap();
    PublicKey::from_openssh(&kp.public_key_openssh).unwrap()
}

#[tokio::test]
async fn host_key_verifier_emits_tofu_prompt_persists_trust_and_handles_reject_and_key_changed() {
    let store = Arc::new(LocalStore::open_in_memory().unwrap());
    let broker = Arc::new(PromptBroker::new());
    let driver = SshDialDriver::new(Arc::clone(&store), Arc::clone(&broker), ConnectPolicy::default()).unwrap();
    let verifier = driver.verifier();

    let key_a = make_public_key();
    let presented_a = PublicKeyOrCertificate::PublicKey {
        key: key_a.clone(),
        hash_alg: None,
    };

    // 1. Unknown host key -> Reject yields RejectedByUser error and does not persist.
    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_reject = Arc::clone(&broker);
    let reject_responder = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert_eq!(prompt.host, "prod.example");
        assert_eq!(prompt.port, 2222);
        assert_eq!(prompt.failure_reason, FfiHostKeyFailureReason::Unknown);
        assert!(broker_reject.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::Reject));
    });
    let err = verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap_err();
    reject_responder.await.unwrap();
    assert!(matches!(
        err,
        SshError::HostKey {
            reason: HostKeyFailure::RejectedByUser { .. },
            ..
        }
    ));
    assert!(store.list_known_host_lines().unwrap().is_empty());

    // 2. Unknown host key -> AcceptOnce succeeds without persisting to SQLite.
    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_once = Arc::clone(&broker);
    let once_responder = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert!(broker_once.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::AcceptOnce));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();
    once_responder.await.unwrap();
    assert!(store.list_known_host_lines().unwrap().is_empty());

    // 3. Unknown host key -> AcceptAndTrust persists to LocalStore and future checks pass silently.
    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_trust = Arc::clone(&broker);
    let trust_responder = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert!(broker_trust.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::AcceptAndTrust));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();
    trust_responder.await.unwrap();
    assert_eq!(store.list_known_host_lines().unwrap().len(), 1);
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();

    // 4. Changed host key emits KeyChanged warning; Reject fails with KeyChanged; AcceptAndTrust replaces key.
    let key_b = make_public_key();
    let presented_b = PublicKeyOrCertificate::PublicKey {
        key: key_b,
        hash_alg: None,
    };
    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_changed = Arc::clone(&broker);
    let changed_reject = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert_eq!(prompt.failure_reason, FfiHostKeyFailureReason::KeyChanged);
        assert!(!prompt.expected_fingerprints.is_empty());
        assert!(broker_changed.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::Reject));
    });
    let changed_err = verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap_err();
    changed_reject.await.unwrap();
    assert!(matches!(
        changed_err,
        SshError::HostKey {
            reason: HostKeyFailure::KeyChanged { .. },
            ..
        }
    ));

    // Changed host key must hard-block AcceptOnce (only Reject or explicit AcceptAndTrust allowed).
    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_changed_once = Arc::clone(&broker);
    let changed_once = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert_eq!(prompt.failure_reason, FfiHostKeyFailureReason::KeyChanged);
        assert!(broker_changed_once.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::AcceptOnce));
    });
    let changed_once_err = verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap_err();
    changed_once.await.unwrap();
    assert!(matches!(
        changed_once_err,
        SshError::HostKey {
            reason: HostKeyFailure::KeyChanged { .. },
            ..
        }
    ));

    let (_pending, mut hk_rx) = broker.subscribe_host_key_prompts();
    let broker_replace = Arc::clone(&broker);
    let replace_responder = tokio::spawn(async move {
        let prompt = hk_rx.recv().await.unwrap();
        assert!(broker_replace.resolve_host_key(&prompt.request_id, FfiHostKeyDecision::AcceptAndTrust));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap();
    replace_responder.await.unwrap();
    verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap();
}

#[tokio::test]
async fn host_key_verifier_rejects_revoked_key_without_prompting() {
    let store = Arc::new(LocalStore::open_in_memory().unwrap());
    let key = make_public_key();
    let revoked_line = format!("@revoked revoked.example {}", key.to_openssh().unwrap());
    store.add_known_host_line(&revoked_line, 1_000).unwrap();

    let broker = Arc::new(PromptBroker::new());
    let driver = SshDialDriver::new(Arc::clone(&store), Arc::clone(&broker), ConnectPolicy::default()).unwrap();
    let verifier = driver.verifier();
    let presented = PublicKeyOrCertificate::PublicKey {
        key,
        hash_alg: None,
    };

    let err = verifier
        .verify_server_key("revoked.example", 22, &presented)
        .await
        .unwrap_err();
    assert!(matches!(
        err,
        SshError::HostKey {
            reason: HostKeyFailure::Revoked { .. },
            ..
        }
    ));
}

#[tokio::test]
async fn auth_callbacks_and_passphrase_prompt_round_trip_and_pause_machine_on_rejection() {
    let store = Arc::new(LocalStore::open_in_memory().unwrap());
    let broker = Arc::new(PromptBroker::new());
    let driver = SshDialDriver::new(Arc::clone(&store), Arc::clone(&broker), ConnectPolicy::default()).unwrap();
    let auth = driver.auth_callbacks();

    // 1. Keyboard-interactive (MFA/OTP) prompt & answer.
    let (_pending, mut auth_rx) = broker.subscribe_auth_prompts();
    let broker_otp = Arc::clone(&broker);
    let otp_task = tokio::spawn(async move {
        let prompt = auth_rx.recv().await.unwrap();
        assert_eq!(prompt.kind, FfiAuthPromptKind::KeyboardInteractive);
        assert_eq!(prompt.fields.len(), 1);
        assert!(broker_otp.resolve_auth(
            &prompt.request_id,
            FfiAuthResponse {
                cancelled: false,
                answers: vec!["654321".into()],
            },
        ));
    });
    let answers = auth
        .keyboard_interactive(KeyboardInteractiveRequest {
            hop: HopKind::Target,
            host: "mfa.example".into(),
            name: "MFA".into(),
            instructions: "Enter 6-digit OTP".into(),
            prompts: vec![KeyboardInteractivePrompt {
                prompt: "Verification code: ".into(),
                echo: false,
            }],
        })
        .await
        .unwrap()
        .unwrap();
    otp_task.await.unwrap();
    assert_eq!(answers[0].expose(), "654321");

    // 2. Password prompt cancellation returns None cleanly.
    let (_pending, mut auth_rx) = broker.subscribe_auth_prompts();
    let broker_pw = Arc::clone(&broker);
    let pw_task = tokio::spawn(async move {
        let prompt = auth_rx.recv().await.unwrap();
        assert_eq!(prompt.kind, FfiAuthPromptKind::Password);
        assert!(broker_pw.resolve_auth(
            &prompt.request_id,
            FfiAuthResponse {
                cancelled: true,
                answers: Vec::new(),
            },
        ));
    });
    let pw = auth
        .password(PasswordPrompt {
            hop: HopKind::Target,
            host: "pw.example".into(),
            username: "dev".into(),
        })
        .await
        .unwrap();
    pw_task.await.unwrap();
    assert!(pw.is_none());

    // 3. Encrypted private key without passphrase triggers Passphrase prompt; unlocking succeeds.
    let kp = generate_keypair(KeyAlgorithm::Ed25519, "enc-key", Some("top-secret-pass")).unwrap();
    let (_pending, mut auth_rx) = broker.subscribe_auth_prompts();
    let broker_pass = Arc::clone(&broker);
    let pass_task = tokio::spawn(async move {
        let prompt = auth_rx.recv().await.unwrap();
        assert_eq!(prompt.kind, FfiAuthPromptKind::Passphrase);
        assert!(broker_pass.resolve_auth(
            &prompt.request_id,
            FfiAuthResponse {
                cancelled: false,
                answers: vec!["top-secret-pass".into()],
            },
        ));
    });
    let unlocked = driver
        .ensure_key_unlocked(
            "m-enc",
            HopKind::Target,
            "enc.example",
            "dev",
            SshCredential::PrivateKey {
                private_key_pem: kp.private_key_pem.clone(),
                passphrase: None,
            },
        )
        .await
        .unwrap();
    pass_task.await.unwrap();
    assert!(matches!(
        unlocked,
        SshCredential::PrivateKey {
            passphrase: Some(_),
            ..
        }
    ));

    // 4. Cancelled passphrase during connect_machine transitions machine to AuthPaused.
    let core = Arc::new(AnywhereCore::in_memory().unwrap());
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-auth".into(),
        name: "Auth Box".into(),
        host: "127.0.0.1".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    })
    .unwrap();
    let driver_mem =
        SshDialDriver::new(core.store_arc(), Arc::clone(&broker), ConnectPolicy::default())
            .unwrap();
    let (_pending, mut auth_rx) = broker.subscribe_auth_prompts();
    let broker_cancel = Arc::clone(&broker);
    let cancel_task = tokio::spawn(async move {
        let prompt = auth_rx.recv().await.unwrap();
        assert_eq!(prompt.machine_id, "m-auth");
        assert_eq!(prompt.kind, FfiAuthPromptKind::Passphrase);
        assert!(broker_cancel.resolve_auth(
            &prompt.request_id,
            FfiAuthResponse {
                cancelled: true,
                answers: Vec::new(),
            },
        ));
    });
    let res = driver_mem
        .connect_machine(
            &core,
            "m-auth",
            Some(FfiConnectCredentials {
                target: FfiCredentialInput {
                    kind: FfiCredentialKind::PrivateKey,
                    private_key_pem: Some(kp.private_key_pem.expose().to_owned()),
                    passphrase: None,
                    certificate_openssh: None,
                },
                jump_host: None,
            }),
        )
        .await;
    cancel_task.await.unwrap();
    assert!(res.is_err());
    let snap = core.snapshot();
    let status = snap
        .machines
        .iter()
        .find(|m| m.machine_id == "m-auth")
        .unwrap();
    assert_eq!(status.state, MachineConnectionState::AuthPaused);
}

#[tokio::test]
async fn session_credentials_survive_transient_disconnect_and_suspend_but_clear_on_auth_pause_and_profile_delete() {
    use anywhere_ffi::engine::AnywhereEngine;
    use anywhere_ffi::types::FfiLifecycleInput;
    use russh::keys::ssh_key::{self, Algorithm, PrivateKey};
    use russh::server::{self, Auth, ChannelOpenHandle, Msg, Server as _, Session, VerifiedPublicKey};
    use russh::{Channel, ChannelId, MethodKind, MethodSet};
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
    use std::time::Duration;

    #[derive(Clone)]
    struct PubkeyProbeServer {
        expected_key: PublicKey,
        accept: Arc<AtomicBool>,
        pubkey_attempts: Arc<AtomicUsize>,
        pubkey_accepts: Arc<AtomicUsize>,
    }

    struct PubkeyProbeHandler {
        expected_key: PublicKey,
        accept: Arc<AtomicBool>,
        pubkey_attempts: Arc<AtomicUsize>,
        pubkey_accepts: Arc<AtomicUsize>,
    }

    impl server::Server for PubkeyProbeServer {
        type Handler = PubkeyProbeHandler;
        fn new_client(&mut self, _peer_addr: Option<std::net::SocketAddr>) -> Self::Handler {
            PubkeyProbeHandler {
                expected_key: self.expected_key.clone(),
                accept: Arc::clone(&self.accept),
                pubkey_attempts: Arc::clone(&self.pubkey_attempts),
                pubkey_accepts: Arc::clone(&self.pubkey_accepts),
            }
        }
    }

    impl server::Handler for PubkeyProbeHandler {
        type Error = russh::Error;

        async fn auth_publickey(
            &mut self,
            _user: &str,
            public_key: VerifiedPublicKey<'_>,
        ) -> Result<Auth, Self::Error> {
            self.pubkey_attempts.fetch_add(1, Ordering::SeqCst);
            if self.accept.load(Ordering::SeqCst)
                && public_key.public_key.key_data() == self.expected_key.key_data()
            {
                self.pubkey_accepts.fetch_add(1, Ordering::SeqCst);
                return Ok(Auth::Accept);
            }
            let mut methods = MethodSet::empty();
            methods.push(MethodKind::PublicKey);
            Ok(Auth::Reject {
                proceed_with_methods: Some(methods),
                partial_success: false,
            })
        }

        async fn auth_keyboard_interactive<'a>(
            &'a mut self,
            _user: &str,
            _submethods: &str,
            _response: Option<russh::server::Response<'a>>,
        ) -> Result<Auth, Self::Error> {
            let mut methods = MethodSet::empty();
            methods.push(MethodKind::PublicKey);
            Ok(Auth::Reject {
                proceed_with_methods: Some(methods),
                partial_success: false,
            })
        }

        async fn auth_password(
            &mut self,
            _user: &str,
            _password: &str,
        ) -> Result<Auth, Self::Error> {
            let mut methods = MethodSet::empty();
            methods.push(MethodKind::PublicKey);
            Ok(Auth::Reject {
                proceed_with_methods: Some(methods),
                partial_success: false,
            })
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
            _data: &[u8],
            session: &mut Session,
        ) -> Result<(), Self::Error> {
            session.channel_success(channel)?;
            session.exit_status_request(channel, 1)?;
            session.eof(channel)?;
            session.close(channel)?;
            Ok(())
        }
    }

    let user_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let user_pem = user_key.to_openssh(ssh_key::LineEnding::LF).unwrap();
    let host_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let host_pub = host_key.public_key().clone();

    let accept = Arc::new(AtomicBool::new(true));
    let pubkey_attempts = Arc::new(AtomicUsize::new(0));
    let pubkey_accepts = Arc::new(AtomicUsize::new(0));

    let mut allowed_methods = MethodSet::empty();
    allowed_methods.push(MethodKind::PublicKey);
    let cfg = server::Config {
        auth_rejection_time: Duration::from_millis(5),
        auth_rejection_time_initial: Some(Duration::from_millis(0)),
        methods: allowed_methods,
        keys: vec![host_key],
        ..server::Config::default()
    };
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let port = listener.local_addr().unwrap().port();
    let srv_accept = Arc::clone(&accept);
    let srv_attempts = Arc::clone(&pubkey_attempts);
    let srv_accepts = Arc::clone(&pubkey_accepts);
    let srv_expected = user_key.public_key().clone();
    let srv = tokio::spawn(async move {
        let mut s = PubkeyProbeServer {
            expected_key: srv_expected,
            accept: srv_accept,
            pubkey_attempts: srv_attempts,
            pubkey_accepts: srv_accepts,
        };
        let _ = s.run_on_socket(Arc::new(cfg), &listener).await;
    });

    let engine = AnywhereEngine::open(":memory:").unwrap();
    let kh_line = format!("[127.0.0.1]:{port} {}", host_pub.to_openssh().unwrap());
    engine.core.add_known_host_line(&kh_line).unwrap();
    engine.ssh.sync_known_hosts().unwrap();
    engine
        .core
        .upsert_ssh_profile(&SshProfileRecord {
            id: "m-cred".into(),
            name: "Cred Box".into(),
            host: "127.0.0.1".into(),
            port,
            username: "dev".into(),
            jump_host_id: None,
            credential_slot_id: None,
            hc_session: None,
            herdr_core_bin: None,
            remote_os: RemoteOs::Unix,
            enabled: true,
            last_core_id: None,
            created_ms: 1,
            updated_ms: 1,
        })
        .unwrap();

    let creds = FfiConnectCredentials {
        target: FfiCredentialInput {
            kind: FfiCredentialKind::PrivateKey,
            private_key_pem: Some(user_pem.as_str().to_owned()),
            passphrase: None,
            certificate_openssh: None,
        },
        jump_host: None,
    };

    // 1. Initial connect authenticates with private key (exec fails non-127 so connection stays transient).
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", Some(creds.clone()))
        .await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 1);

    // 2. Transient disconnect_machine keeps cached credentials for reconnect with `credentials: None`.
    engine.ssh.disconnect_machine("m-cred").await;
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    assert_eq!(
        pubkey_accepts.load(Ordering::SeqCst),
        2,
        "reconnect after transient disconnect must reuse cached private key"
    );

    // 3. Background suspend (disconnect_all) keeps cached credentials for foreground reconnect.
    engine
        .handle_lifecycle_change(FfiLifecycleInput::Suspended)
        .await;
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    assert_eq!(
        pubkey_accepts.load(Ordering::SeqCst),
        3,
        "reconnect after suspend must reuse cached private key"
    );

    // 4. Auth rejection transitions to AuthPaused and wipes cached credentials.
    accept.store(false, Ordering::SeqCst);
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    let snap = engine.core.snapshot();
    let m = snap
        .machines
        .iter()
        .find(|m| m.machine_id == "m-cred")
        .unwrap();
    assert_eq!(m.state, MachineConnectionState::AuthPaused);

    accept.store(true, Ordering::SeqCst);
    let attempts_before = pubkey_attempts.load(Ordering::SeqCst);
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    assert_eq!(
        pubkey_attempts.load(Ordering::SeqCst),
        attempts_before,
        "credentials must be cleared after AuthPaused so None does not reuse rejected key"
    );

    // 5. Re-seed credentials, then explicit per-machine clear (profile delete) removes them.
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", Some(creds.clone()))
        .await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 4);
    engine.ssh.clear_session_credentials("m-cred");
    let attempts_after_clear = pubkey_attempts.load(Ordering::SeqCst);
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    assert_eq!(
        pubkey_attempts.load(Ordering::SeqCst),
        attempts_after_clear,
        "clearing credentials on profile delete must remove cached key"
    );

    // 6. Re-seed credentials, then shutdown clears all cached credentials.
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", Some(creds))
        .await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 5);
    engine.shutdown().await;
    let attempts_after_shutdown = pubkey_attempts.load(Ordering::SeqCst);
    let _ = engine
        .ssh
        .connect_machine(&engine.core, "m-cred", None)
        .await;
    assert_eq!(
        pubkey_attempts.load(Ordering::SeqCst),
        attempts_after_shutdown,
        "shutdown must wipe cached credentials"
    );

    srv.abort();
}

use anywhere_core::prompts::{
    AuthPrompt, AuthPromptField, AuthPromptKind, AuthResponse, HostKeyDecision,
    HostKeyFailureReason, HostKeyPrompt, PromptBroker,
};
use anywhere_ssh::HopKind;
use std::sync::Arc;
use std::time::Duration;

fn sample_hk_prompt(id: &str, machine_id: &str) -> HostKeyPrompt {
    HostKeyPrompt {
        request_id: id.into(),
        machine_id: machine_id.into(),
        hop: HopKind::Target,
        host: "prod.example".into(),
        port: 22,
        key_type: "ssh-ed25519".into(),
        fingerprint_sha256: "SHA256:test".into(),
        public_key_openssh: "ssh-ed25519 AAAA".into(),
        failure_reason: HostKeyFailureReason::Unknown,
        expected_fingerprints: Vec::new(),
        cert_details: None,
    }
}

fn sample_auth_prompt(id: &str, machine_id: &str) -> AuthPrompt {
    AuthPrompt {
        request_id: id.into(),
        machine_id: machine_id.into(),
        hop: HopKind::Target,
        host: "prod.example".into(),
        username: "dev".into(),
        kind: AuthPromptKind::Password,
        title: "Password".into(),
        instructions: String::new(),
        fields: vec![AuthPromptField {
            prompt: "Password".into(),
            echo: false,
        }],
    }
}

#[tokio::test]
async fn prompt_broker_cleans_up_on_drop_timeout_and_per_machine_cancel() {
    // 1. Timeout returns Reject / cancelled and removes pending entries.
    let short_broker = Arc::new(PromptBroker::with_timeout(Duration::from_millis(30)));
    let hk_res = short_broker
        .request_host_key(sample_hk_prompt("hk-timeout", "m1"))
        .await;
    assert_eq!(hk_res, HostKeyDecision::Reject);
    let (pending_hk, _) = short_broker.subscribe_host_key_prompts();
    assert!(pending_hk.is_empty());

    let auth_res = short_broker
        .request_auth(sample_auth_prompt("auth-timeout", "m1"))
        .await;
    assert!(auth_res.cancelled);
    let (pending_auth, _) = short_broker.subscribe_auth_prompts();
    assert!(pending_auth.is_empty());

    // 2. Aborting/dropping a pending prompt future removes it from pending maps immediately.
    let broker = Arc::new(PromptBroker::new());
    let b_drop = Arc::clone(&broker);
    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let task = tokio::spawn(async move {
        b_drop
            .request_host_key(sample_hk_prompt("hk-drop", "m-drop"))
            .await
    });
    let received = hk_rx.recv().await.unwrap();
    assert_eq!(received.request_id, "hk-drop");
    task.abort();
    let _ = task.await;
    let (pending_after_drop, _) = broker.subscribe_host_key_prompts();
    assert!(pending_after_drop.is_empty());

    // 3. Per-machine cancel only unblocks prompts for that machine.
    let b1 = Arc::clone(&broker);
    let b2 = Arc::clone(&broker);
    let (_, mut auth_rx) = broker.subscribe_auth_prompts();
    let t1 = tokio::spawn(async move {
        b1.request_auth(sample_auth_prompt("auth-m1", "m1")).await
    });
    let t2 = tokio::spawn(async move {
        b2.request_auth(sample_auth_prompt("auth-m2", "m2")).await
    });
    let _ = auth_rx.recv().await.unwrap();
    let _ = auth_rx.recv().await.unwrap();

    broker.cancel_pending_for_machine("m1");
    let r1 = t1.await.unwrap();
    assert!(r1.cancelled);

    let (still_pending, _) = broker.subscribe_auth_prompts();
    assert_eq!(still_pending.len(), 1);
    assert_eq!(still_pending[0].machine_id, "m2");

    assert!(broker.resolve_auth(
        "auth-m2",
        AuthResponse {
            cancelled: false,
            answers: vec!["secret".into()],
        },
    ));
    let r2 = t2.await.unwrap();
    assert!(!r2.cancelled);
    assert_eq!(r2.answers, vec!["secret"]);
}

#[tokio::test]
async fn dial_host_key_verifier_handles_tofu_trust_reject_key_changed_and_revoked() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::dialer::DialHostKeyVerifier;
    use anywhere_core::store::LocalStore;
    use anywhere_ssh::{
        HostKeyFailure, HostKeyVerifier, KeyAlgorithm, KnownHostsStore, SshError, generate_keypair,
    };
    use russh::keys::PublicKeyOrCertificate;
    use russh::keys::ssh_key::PublicKey;
    use std::sync::RwLock;

    let make_pub = || {
        let kp = generate_keypair(KeyAlgorithm::Ed25519, "host-test", None).unwrap();
        PublicKey::from_openssh(&kp.public_key_openssh).unwrap()
    };

    let store = Arc::new(LocalStore::open_in_memory().unwrap());
    let known_hosts = Arc::new(RwLock::new(KnownHostsStore::new()));
    let broker = Arc::new(PromptBroker::new());
    let verifier = DialHostKeyVerifier::new(
        "m-prod",
        HopKind::Target,
        Arc::clone(&known_hosts),
        Arc::clone(&store),
        Arc::clone(&broker),
        Arc::new(FakeClock::new(1_700_000_000_000)),
    );

    let key_a = make_pub();
    let presented_a = PublicKeyOrCertificate::PublicKey {
        key: key_a.clone(),
        hash_alg: None,
    };

    // 1. Unknown -> Reject does not persist.
    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        assert_eq!(p.machine_id, "m-prod");
        assert_eq!(p.hop, HopKind::JumpHost);
        assert_eq!(p.failure_reason, HostKeyFailureReason::Unknown);
        assert!(b.resolve_host_key(&p.request_id, HostKeyDecision::Reject));
    });
    let err = verifier
        .verify_hop_server_key(HopKind::JumpHost, "prod.example", 2222, &presented_a)
        .await
        .unwrap_err();
    t.await.unwrap();
    assert!(matches!(
        err,
        SshError::HostKey {
            reason: HostKeyFailure::RejectedByUser { .. },
            ..
        }
    ));
    assert!(store.list_known_host_lines().unwrap().is_empty());

    // 2. Unknown -> AcceptOnce succeeds without persisting.
    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        assert!(b.resolve_host_key(&p.request_id, HostKeyDecision::AcceptOnce));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();
    t.await.unwrap();
    assert!(store.list_known_host_lines().unwrap().is_empty());

    // 3. Unknown -> AcceptAndTrust persists and subsequent check passes without prompt.
    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        assert!(b.resolve_host_key(&p.request_id, HostKeyDecision::AcceptAndTrust));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();
    t.await.unwrap();
    assert_eq!(store.list_known_host_lines().unwrap().len(), 1);
    verifier
        .verify_server_key("prod.example", 2222, &presented_a)
        .await
        .unwrap();

    // 4. KeyChanged hard-blocks AcceptOnce and replaces on AcceptAndTrust.
    let key_b = make_pub();
    let presented_b = PublicKeyOrCertificate::PublicKey {
        key: key_b.clone(),
        hash_alg: None,
    };
    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        assert_eq!(p.failure_reason, HostKeyFailureReason::KeyChanged);
        assert!(!p.expected_fingerprints.is_empty());
        assert!(b.resolve_host_key(&p.request_id, HostKeyDecision::AcceptOnce));
    });
    let err = verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap_err();
    t.await.unwrap();
    assert!(matches!(
        err,
        SshError::HostKey {
            reason: HostKeyFailure::KeyChanged { .. },
            ..
        }
    ));

    let (_, mut hk_rx) = broker.subscribe_host_key_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        assert!(b.resolve_host_key(&p.request_id, HostKeyDecision::AcceptAndTrust));
    });
    verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap();
    t.await.unwrap();
    verifier
        .verify_server_key("prod.example", 2222, &presented_b)
        .await
        .unwrap();

    // 5. Revoked key fails without prompting.
    let rev_key = make_pub();
    let rev_line = format!("@revoked revoked.example {}", rev_key.to_openssh().unwrap());
    store.add_known_host_line(&rev_line, 1_000).unwrap();
    *known_hosts.write().unwrap() = store.load_known_hosts_store().unwrap();
    let err = verifier
        .verify_server_key(
            "revoked.example",
            22,
            &PublicKeyOrCertificate::PublicKey {
                key: rev_key,
                hash_alg: None,
            },
        )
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
async fn dial_auth_callbacks_and_passphrase_unlock_route_exact_machine_id() {
    use anywhere_core::dialer::{DialAuthCallbacks, ensure_key_unlocked};
    use anywhere_ssh::{
        AuthCallbacks, KeyAlgorithm, KeyboardInteractivePrompt, KeyboardInteractiveRequest,
        PasswordPrompt, SshCredential, generate_keypair,
    };

    let broker = Arc::new(PromptBroker::new());
    let auth = DialAuthCallbacks::new("m-exact", Arc::clone(&broker));

    // Keyboard-interactive OTP
    let (_, mut rx) = broker.subscribe_auth_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = rx.recv().await.unwrap();
        assert_eq!(p.machine_id, "m-exact");
        assert_eq!(p.kind, AuthPromptKind::KeyboardInteractive);
        assert_eq!(p.username, "dev");
        assert!(b.resolve_auth(
            &p.request_id,
            AuthResponse {
                cancelled: false,
                answers: vec!["654321".into()],
            },
        ));
    });
    let ans = auth
        .keyboard_interactive(KeyboardInteractiveRequest {
            hop: HopKind::Target,
            host: "shared.example".into(),
            username: "dev".into(),
            name: "MFA".into(),
            instructions: "Enter OTP".into(),
            prompts: vec![KeyboardInteractivePrompt {
                prompt: "Code: ".into(),
                echo: false,
            }],
        })
        .await
        .unwrap()
        .unwrap();
    t.await.unwrap();
    assert_eq!(ans[0].expose(), "654321");

    // Password cancellation -> Ok(None)
    let (_, mut rx) = broker.subscribe_auth_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = rx.recv().await.unwrap();
        assert_eq!(p.machine_id, "m-exact");
        assert_eq!(p.kind, AuthPromptKind::Password);
        assert!(b.resolve_auth(&p.request_id, AuthResponse::cancelled()));
    });
    let pw = auth
        .password(PasswordPrompt {
            hop: HopKind::Target,
            host: "shared.example".into(),
            username: "dev".into(),
        })
        .await
        .unwrap();
    t.await.unwrap();
    assert!(pw.is_none());

    // Encrypted key passphrase unlock
    let kp = generate_keypair(KeyAlgorithm::Ed25519, "enc", Some("pass-123")).unwrap();
    let (_, mut rx) = broker.subscribe_auth_prompts();
    let b = Arc::clone(&broker);
    let t = tokio::spawn(async move {
        let p = rx.recv().await.unwrap();
        assert_eq!(p.machine_id, "m-enc");
        assert_eq!(p.kind, AuthPromptKind::Passphrase);
        assert!(b.resolve_auth(
            &p.request_id,
            AuthResponse {
                cancelled: false,
                answers: vec!["pass-123".into()],
            },
        ));
    });
    let unlocked = ensure_key_unlocked(
        &broker,
        "m-enc",
        HopKind::Target,
        "enc.example",
        "dev",
        SshCredential::PrivateKey {
            private_key_pem: kp.private_key_pem,
            passphrase: None,
        },
    )
    .await
    .unwrap();
    t.await.unwrap();
    assert!(matches!(
        unlocked,
        SshCredential::PrivateKey {
            passphrase: Some(_),
            ..
        }
    ));

    // Cancelled passphrase during connect_machine_with_secrets transitions machine to AuthPaused.
    let core = Arc::new(anywhere_core::AnywhereCore::in_memory().unwrap());
    core.upsert_ssh_profile(&anywhere_core::SshProfileRecord {
        id: "m-auth".into(),
        name: "Auth Box".into(),
        host: "127.0.0.1".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: anywhere_ssh::RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    })
    .unwrap();
    let (_, mut auth_rx) = core.subscribe_auth_prompts();
    let core_cancel = Arc::clone(&core);
    let cancel_task = tokio::spawn(async move {
        let p = auth_rx.recv().await.unwrap();
        assert_eq!(p.machine_id, "m-auth");
        assert_eq!(p.kind, AuthPromptKind::Passphrase);
        assert!(core_cancel.resolve_auth_prompt(&p.request_id, AuthResponse::cancelled()));
    });
    let kp2 = generate_keypair(KeyAlgorithm::Ed25519, "enc-cancel", Some("secret")).unwrap();
    let res = core
        .connect_machine_with_secrets(
            "m-auth",
            Some(anywhere_core::ConnectCredentials {
                target: SshCredential::PrivateKey {
                    private_key_pem: kp2.private_key_pem,
                    passphrase: None,
                },
                jump_host: None,
                easytier_network_secret: None,
            }),
        )
        .await;
    cancel_task.await.unwrap();
    assert!(res.is_err());
    let status = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "m-auth")
        .unwrap();
    assert_eq!(status.state, anywhere_core::MachineConnectionState::AuthPaused);
    assert!(!core.has_session_credentials("m-auth"));
}

#[tokio::test]
async fn alert_channel_never_drops_alerts_during_1000_terminal_frame_burst() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::model::AlertKind;
    use anywhere_core::store::LocalStore;
    use anywhere_core::terminal::TerminalKey;
    use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};
    use anywhere_protocol::{
        CoreEvent, Document, EventKind, EventNotification, HERDR_APP_DOC, LayoutNode, SharedSpace,
        SharedTab, Status, StatusEventData, StatusState, TerminalStreamEvent,
    };
    use serde_json::Map;

    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = Arc::new(AnywhereCore::with_clock(store, clock.clone()).unwrap());

    let fake = Arc::new(FakeCoreTransport::new("core-burst", "burst-box"));
    let mut t1 = make_test_terminal("t1", "/work/repo", vec!["pi"]);
    t1.status = Some(Status {
        state: StatusState::Working,
        kind: None,
        progress: None,
        app: "pi".into(),
        title: "Agent".into(),
        msg: String::new(),
    });
    t1.reported = true;
    fake.insert_terminal(t1);
    let doc = Document {
        spaces: vec![SharedSpace {
            id: "s1".into(),
            name: "repo".into(),
            folder: "/work/repo".into(),
            tabs: vec![SharedTab {
                id: "tb1".into(),
                name: "main".into(),
                root: LayoutNode::row("tb1", vec![LayoutNode::terminal("p1", "t1")]),
                rest: Map::new(),
            }],
            rest: Map::new(),
        }],
        rest: Map::new(),
    };
    fake.set_doc(HERDR_APP_DOC, serde_json::to_value(&doc).unwrap(), 1);

    core.attach_transport("m-burst", fake.clone(), true)
        .await
        .unwrap();

    // Put app in background so every status transition to blocked/done fires an Alert.
    core.handle_lifecycle_change(anywhere_core::LifecycleInput::BackgroundGrace)
        .await;

    // Subscribe BEFORE bursting; do NOT drain alerts_rx until after 1,000+ frames have been sent!
    let mut alerts_rx = core.subscribe_alerts();
    let mut frames_rx = core.subscribe_terminal_frames();
    let mut snap_rx = core.subscribe_snapshots();
    let _ = snap_rx.borrow_and_update();

    let key = TerminalKey::new("m-burst", "t1");
    core.terminal_show(&key, 80, 24).await.unwrap();

    // Interleave 5 Alert-producing events with 1,000 TerminalFrame emissions.
    for round in 0..5u64 {
        let turn = round + 1;
        clock.advance_ms(100);
        fake.push_event(EventNotification::Event(CoreEvent {
            seq: round * 3 + 1,
            terminal: Some("t1".into()),
            machine: None,
            kind: EventKind::Turn { turn, state: None },
        }));
        fake.push_event(EventNotification::Event(CoreEvent {
            seq: round * 3 + 2,
            terminal: Some("t1".into()),
            machine: None,
            kind: EventKind::Status(StatusEventData {
                status: Some(Status {
                    state: StatusState::Working,
                    kind: None,
                    progress: None,
                    app: "pi".into(),
                    title: "Working".into(),
                    msg: String::new(),
                }),
                records: Default::default(),
                reported: true,
                status_ms: Some(10_000 + round * 100),
            }),
        }));
        clock.advance_ms(100);
        fake.push_event(EventNotification::Event(CoreEvent {
            seq: round * 3 + 3,
            terminal: Some("t1".into()),
            machine: None,
            kind: EventKind::Status(StatusEventData {
                status: Some(Status {
                    state: StatusState::Blocked,
                    kind: Some(anywhere_protocol::BlockedKind::Permission),
                    progress: None,
                    app: "pi".into(),
                    title: format!("Need approval #{round}"),
                    msg: "Approve?".into(),
                }),
                records: Default::default(),
                reported: true,
                status_ms: Some(10_050 + round * 100),
            }),
        }));

        for burst_i in 0..200 {
            fake.push_terminal_event(
                "t1",
                TerminalStreamEvent::Data(format!("line {round}-{burst_i}\r\n").into_bytes()),
            );
            let frames = core.terminal_poll_all().await.unwrap();
            assert!(!frames.is_empty());
        }
    }

    // Give the background event pump a moment to process the final status event.
    tokio::time::sleep(Duration::from_millis(50)).await;

    // Terminal frame subscriber lagged (proving >256 frames actually flooded its channel).
    assert!(matches!(
        frames_rx.try_recv(),
        Err(tokio::sync::broadcast::error::TryRecvError::Lagged(_))
    ));

    // Alert subscriber MUST receive every single one of the 5 Alerts with zero drops/lag!
    let mut received_alerts = Vec::new();
    while let Ok(alert) = alerts_rx.try_recv() {
        received_alerts.push(alert);
    }
    assert_eq!(received_alerts.len(), 5, "expected all 5 alerts without lag drops");
    for (idx, alert) in received_alerts.iter().enumerate() {
        assert_eq!(alert.kind, AlertKind::Blocked);
        assert_eq!(alert.turn, (idx as u64) + 1);
    }

    // Coalesced snapshot watch channel never lags and notifies cleanly.
    assert!(snap_rx.has_changed().unwrap());
}

#[tokio::test]
async fn concurrent_dials_on_shared_host_and_jump_host_route_prompts_to_exact_machine_id() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialedMachine, FakeMachineDialer};
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::store::{JumpHostRecord, LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{
        KeyAlgorithm, PasswordPrompt, RemoteOs, generate_keypair,
    };
    use russh::keys::PublicKeyOrCertificate;
    use russh::keys::ssh_key::PublicKey;
    use std::collections::HashSet;
    use tokio::sync::{Barrier, watch};

    let jump_kp = generate_keypair(KeyAlgorithm::Ed25519, "jump-host", None).unwrap();
    let jump_pub = PublicKey::from_openssh(&jump_kp.public_key_openssh).unwrap();
    let target_kp = generate_keypair(KeyAlgorithm::Ed25519, "target-host", None).unwrap();
    let target_pub = PublicKey::from_openssh(&target_kp.public_key_openssh).unwrap();

    let barrier = Arc::new(Barrier::new(2));
    let barrier_dial = Arc::clone(&barrier);
    let dialer = Arc::new(FakeMachineDialer::new(move |req| {
        let barrier = Arc::clone(&barrier_dial);
        let jump_pub = jump_pub.clone();
        let target_pub = target_pub.clone();
        async move {
            // Force both dials to overlap concurrently on identical host + Jump Host!
            barrier.wait().await;

            // 1. Verify Jump Host key (AcceptOnce so both dials prompt concurrently).
            let jump = req.profile.jump_host.as_ref().unwrap();
            req.verifier
                .verify_hop_server_key(
                    HopKind::JumpHost,
                    &jump.host,
                    jump.port,
                    &PublicKeyOrCertificate::PublicKey {
                        key: jump_pub,
                        hash_alg: None,
                    },
                )
                .await?;

            // 2. Verify Target host key (AcceptOnce so both dials prompt concurrently).
            req.verifier
                .verify_hop_server_key(
                    HopKind::Target,
                    &req.profile.host,
                    req.profile.port,
                    &PublicKeyOrCertificate::PublicKey {
                        key: target_pub,
                        hash_alg: None,
                    },
                )
                .await?;

            // 3. Request interactive password auth on Target and assert machine-specific answer!
            let pw = req
                .auth_callbacks
                .password(PasswordPrompt {
                    hop: HopKind::Target,
                    host: req.profile.host.clone(),
                    username: req.profile.username.clone(),
                })
                .await?
                .expect("password answer");
            assert_eq!(pw.expose(), format!("pw-for-{}", req.machine_id));

            let transport = Arc::new(FakeCoreTransport::new(
                &format!("core-{}", req.machine_id),
                &req.machine_id,
            ));
            let (_tx, disconnect_rx) = watch::channel(None);
            Ok(DialedMachine {
                transport,
                disconnect_rx,
            })
        }
    }));

    let clock = Arc::new(FakeClock::new(1_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = Arc::new(AnywhereCore::with_clock_and_dialer(store, clock, dialer).unwrap());

    core.upsert_jump_host(&JumpHostRecord {
        id: "jh-shared".into(),
        name: "Shared Jump".into(),
        host: "jump.shared.internal".into(),
        port: 22,
        username: "ops".into(),
        credential_slot_id: None,
        created_ms: 1,
        updated_ms: 1,
    })
    .await
    .unwrap();

    for mid in ["m-alpha", "m-beta"] {
        core.upsert_ssh_profile(&SshProfileRecord {
            id: mid.into(),
            name: mid.into(),
            host: "10.0.0.50".into(),
            port: 22,
            username: "dev".into(),
            jump_host_id: Some("jh-shared".into()),
            easytier_network_id: None,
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
    }

    let (_, mut hk_rx) = core.subscribe_host_key_prompts();
    let (_, mut auth_rx) = core.subscribe_auth_prompts();

    let core_hk = Arc::clone(&core);
    let hk_task = tokio::spawn(async move {
        let mut seen = HashSet::new();
        for _ in 0..4 {
            let p = hk_rx.recv().await.unwrap();
            seen.insert((p.machine_id.clone(), p.hop));
            assert!(core_hk.resolve_host_key_prompt(&p.request_id, HostKeyDecision::AcceptOnce));
        }
        seen
    });

    let core_auth = Arc::clone(&core);
    let auth_task = tokio::spawn(async move {
        let mut seen = HashSet::new();
        for _ in 0..2 {
            let p = auth_rx.recv().await.unwrap();
            seen.insert(p.machine_id.clone());
            let pw = format!("pw-for-{}", p.machine_id);
            assert!(core_auth.resolve_auth_prompt(
                &p.request_id,
                AuthResponse {
                    cancelled: false,
                    answers: vec![pw],
                },
            ));
        }
        seen
    });

    let (r_alpha, r_beta) = tokio::join!(
        core.connect_machine_with_secrets("m-alpha", None),
        core.connect_machine_with_secrets("m-beta", None),
    );
    r_alpha.unwrap();
    r_beta.unwrap();

    let hk_seen = hk_task.await.unwrap();
    let auth_seen = auth_task.await.unwrap();

    assert_eq!(
        hk_seen,
        HashSet::from([
            ("m-alpha".to_owned(), HopKind::JumpHost),
            ("m-alpha".to_owned(), HopKind::Target),
            ("m-beta".to_owned(), HopKind::JumpHost),
            ("m-beta".to_owned(), HopKind::Target),
        ])
    );
    assert_eq!(
        auth_seen,
        HashSet::from(["m-alpha".to_owned(), "m-beta".to_owned()])
    );

    let snap = core.snapshot();
    for mid in ["m-alpha", "m-beta"] {
        let st = snap.machines.iter().find(|m| m.machine_id == mid).unwrap();
        assert_eq!(st.state, MachineConnectionState::Connected);
    }
}

#[tokio::test]
async fn atomic_invariants_delete_profile_known_hosts_sync_and_cancel_remote_op() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{ConnectCredentials, DialedMachine, FakeMachineDialer};
    use anywhere_core::error::CoreError;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{
        KeyAlgorithm, RemoteOs, SecretText, SshCredential, generate_keypair,
    };
    use russh::keys::PublicKeyOrCertificate;
    use russh::keys::ssh_key::PublicKey;
    use tokio::sync::{Notify, watch};

    let host_kp = generate_keypair(KeyAlgorithm::Ed25519, "sync-host", None).unwrap();
    let host_pub = PublicKey::from_openssh(&host_kp.public_key_openssh).unwrap();
    let host_line = format!("sync.example {}", host_kp.public_key_openssh);

    let gate = Arc::new(Notify::new());
    let dial_started = Arc::new(Notify::new());
    let block_next_dial = Arc::new(std::sync::atomic::AtomicBool::new(false));

    let gate_c = Arc::clone(&gate);
    let started_c = Arc::clone(&dial_started);
    let block_c = Arc::clone(&block_next_dial);
    let pub_c = host_pub.clone();

    let dialer = Arc::new(FakeMachineDialer::new(move |req| {
        let gate = Arc::clone(&gate_c);
        let started = Arc::clone(&started_c);
        let block = Arc::clone(&block_c);
        let host_pub = pub_c.clone();
        async move {
            if block.load(std::sync::atomic::Ordering::SeqCst) {
                started.notify_one();
                gate.notified().await;
            }
            req.verifier
                .verify_hop_server_key(
                    HopKind::Target,
                    &req.profile.host,
                    req.profile.port,
                    &PublicKeyOrCertificate::PublicKey {
                        key: host_pub,
                        hash_alg: None,
                    },
                )
                .await?;
            let transport = Arc::new(FakeCoreTransport::new("core-sync", &req.machine_id));
            let (_tx, disconnect_rx) = watch::channel(None);
            Ok(DialedMachine {
                transport,
                disconnect_rx,
            })
        }
    }));

    let clock = Arc::new(FakeClock::new(1_000));
    let store = LocalStore::open_in_memory().unwrap();
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock, Arc::clone(&dialer) as _).unwrap(),
    );

    let profile = SshProfileRecord {
        id: "m-sync".into(),
        name: "Sync Box".into(),
        host: "sync.example".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_ssh_profile(&profile).unwrap();

    // 1. add_known_host_line automatically syncs the live verifier (no prompt needed!).
    core.add_known_host_line(&host_line).unwrap();
    let user_kp = generate_keypair(KeyAlgorithm::Ed25519, "user", None).unwrap();
    core.connect_machine_with_secrets(
        "m-sync",
        Some(ConnectCredentials {
            target: SshCredential::PrivateKey {
                private_key_pem: SecretText::new(user_kp.private_key_pem.expose()),
                passphrase: None,
            },
            jump_host: None,
            easytier_network_secret: None,
        }),
    )
    .await
    .unwrap();
    assert!(core.has_session_credentials("m-sync"));

    // Export config containing the known_host line, then delete the known_host line.
    let exported = core.export_config_json().unwrap();
    assert!(core.delete_known_host_line(&host_line).unwrap());

    // After delete_known_host_line, live verifier must reject when prompt is rejected.
    let (_, mut hk_rx) = core.subscribe_host_key_prompts();
    let core_rej = Arc::clone(&core);
    let rej_task = tokio::spawn(async move {
        let p = hk_rx.recv().await.unwrap();
        core_rej.resolve_host_key_prompt(&p.request_id, HostKeyDecision::Reject);
    });
    assert!(core.connect_machine_with_secrets("m-sync", None).await.is_err());
    rej_task.await.unwrap();

    // 2. import_config_json automatically re-syncs the live verifier without manual sync.
    core.import_config_json(&exported).await.unwrap();
    core.connect_machine_with_secrets(
        "m-sync",
        Some(ConnectCredentials {
            target: SshCredential::PrivateKey {
                private_key_pem: SecretText::new(user_kp.private_key_pem.expose()),
                passphrase: None,
            },
            jump_host: None,
            easytier_network_secret: None,
        }),
    )
    .await
    .unwrap();
    assert!(core.has_session_credentials("m-sync"));

    // 3. delete_ssh_profile atomically aborts an in-flight dial, disconnects, clears session creds, and removes profile.
    block_next_dial.store(true, std::sync::atomic::Ordering::SeqCst);
    let core_dial = Arc::clone(&core);
    let inflight = tokio::spawn(async move {
        core_dial.connect_machine_with_secrets("m-sync", None).await
    });
    dial_started.notified().await;

    assert!(core.delete_ssh_profile("m-sync").await.unwrap());
    let dial_outcome = inflight.await.unwrap();
    assert!(matches!(dial_outcome, Err(CoreError::Cancelled)));
    assert!(!core.has_session_credentials("m-sync"));
    assert!(core.list_ssh_profiles().unwrap().is_empty());
    assert!(dialer.disconnected_machines().contains(&"m-sync".to_owned()));

    // 4. cancel_remote_op aborts an in-flight run_cancellable operation cleanly with CoreError::Cancelled.
    let op_started = Arc::new(Notify::new());
    let op_started_c = Arc::clone(&op_started);
    let core_op = Arc::clone(&core);
    let op_task = tokio::spawn(async move {
        core_op
            .run_cancellable(Some("op-42".into()), async move {
                op_started_c.notify_one();
                std::future::pending::<Result<(), CoreError>>().await
            })
            .await
    });
    op_started.notified().await;
    assert!(core.cancel_remote_op("op-42"));
    assert!(!core.cancel_remote_op("op-42"));
    assert!(matches!(op_task.await.unwrap(), Err(CoreError::Cancelled)));
}

#[tokio::test]
async fn russh_dialer_session_credentials_lifecycle_survives_transient_disconnect_and_suspend() {
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::ConnectCredentials;
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::runtime::LifecycleInput;
    use anywhere_core::store::SshProfileRecord;
    use anywhere_ssh::{RemoteOs, SecretText, SshCredential};
    use russh::keys::ssh_key::{self, Algorithm, PrivateKey, PublicKey};
    use russh::server::{self, Auth, ChannelOpenHandle, Msg, Server as _, Session, VerifiedPublicKey};
    use russh::{Channel, ChannelId, MethodKind, MethodSet};
    use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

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

    let core = Arc::new(AnywhereCore::in_memory().unwrap());
    core.start_runtime();

    let kh_line = format!("[127.0.0.1]:{port} {}", host_pub.to_openssh().unwrap());
    core.add_known_host_line(&kh_line).unwrap();
    let profile = SshProfileRecord {
        id: "m-cred".into(),
        name: "Cred Box".into(),
        host: "127.0.0.1".into(),
        port,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_ssh_profile(&profile).unwrap();

    let creds = ConnectCredentials {
        target: SshCredential::PrivateKey {
            private_key_pem: SecretText::new(user_pem.as_str()),
            passphrase: None,
        },
        jump_host: None,
        easytier_network_secret: None,
    };

    // 1. Initial connect authenticates with private key.
    let _ = core
        .connect_machine_with_secrets("m-cred", Some(creds.clone()))
        .await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 1);

    // 2. Transient disconnect_machine keeps cached credentials for reconnect with `None`.
    core.disconnect_machine("m-cred", false).await;
    let _ = core.connect_machine_with_secrets("m-cred", None).await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 2);

    // 3. Background suspend keeps cached credentials for foreground reconnect.
    core.handle_lifecycle_change(LifecycleInput::Suspended).await;
    let _ = core.connect_machine_with_secrets("m-cred", None).await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 3);

    // 4. Auth rejection transitions to AuthPaused and wipes cached credentials.
    accept.store(false, Ordering::SeqCst);
    let _ = core.connect_machine_with_secrets("m-cred", None).await;
    let m = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "m-cred")
        .unwrap();
    assert_eq!(m.state, MachineConnectionState::AuthPaused);

    accept.store(true, Ordering::SeqCst);
    let attempts_before = pubkey_attempts.load(Ordering::SeqCst);
    let _ = core.connect_machine_with_secrets("m-cred", None).await;
    assert_eq!(pubkey_attempts.load(Ordering::SeqCst), attempts_before);

    // 5. Re-seed credentials, then delete_ssh_profile clears cached credentials atomically.
    let _ = core
        .connect_machine_with_secrets("m-cred", Some(creds.clone()))
        .await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 4);
    assert!(core.delete_ssh_profile("m-cred").await.unwrap());
    assert!(!core.has_session_credentials("m-cred"));

    // 6. Re-add profile, re-seed credentials, then shutdown clears all cached credentials.
    core.upsert_ssh_profile(&profile).unwrap();
    let _ = core.connect_machine_with_secrets("m-cred", Some(creds)).await;
    assert_eq!(pubkey_accepts.load(Ordering::SeqCst), 5);
    core.shutdown().await;
    let attempts_after_shutdown = pubkey_attempts.load(Ordering::SeqCst);
    let _ = core.connect_machine_with_secrets("m-cred", None).await;
    assert_eq!(pubkey_attempts.load(Ordering::SeqCst), attempts_after_shutdown);

    srv.abort();
}

#[tokio::test]
async fn a_profile_that_reaches_an_already_shown_core_closes_its_extra_session() {
    use anywhere_core::{
        AnywhereCore, DialedMachine, FakeMachineDialer, SshProfileRecord,
        clock::FakeClock, store::LocalStore, transport::FakeCoreTransport,
    };
    use tokio::sync::watch;

    // Both profiles land on the same herdr-core.
    let dialer = Arc::new(FakeMachineDialer::new(|_req| async {
        let (_tx, disconnect_rx) = watch::channel(None);
        Ok(DialedMachine {
            transport: Arc::new(FakeCoreTransport::new("core-shared", "box")),
            disconnect_rx,
        })
    }));
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(
            LocalStore::open_in_memory().unwrap(),
            Arc::new(FakeClock::new(1_000)),
            Arc::clone(&dialer) as Arc<dyn anywhere_core::MachineDialer>,
        )
        .unwrap(),
    );
    for (id, port) in [("docker-pw", 2222), ("docker-pam", 2223)] {
        core.upsert_ssh_profile(&SshProfileRecord {
            id: id.into(),
            name: id.into(),
            host: "10.0.2.2".into(),
            port,
            username: "dev".into(),
            jump_host_id: None,
            easytier_network_id: None,
            credential_slot_id: None,
            hc_session: None,
            herdr_core_bin: None,
            remote_os: anywhere_ssh::RemoteOs::Unix,
            enabled: true,
            last_core_id: None,
            created_ms: 1,
            updated_ms: 1,
        })
        .unwrap();
    }

    core.connect_machine_with_secrets("docker-pw", None).await.unwrap();
    core.connect_machine_with_secrets("docker-pam", None).await.unwrap();

    assert_eq!(dialer.disconnected_machines(), vec!["docker-pam".to_owned()]);
    let pam = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "docker-pam")
        .unwrap();
    assert_eq!(pam.deduplicated_by.as_deref(), Some("docker-pw"));
}

#[tokio::test]
async fn easytier_network_secret_is_forwarded_to_dialer_and_cached_for_reconnect() {
    use anywhere_core::{
        AnywhereCore, ConnectCredentials, DialedMachine, EasyTierNetworkRecord, FakeMachineDialer,
        SshProfileRecord, clock::FakeClock, store::LocalStore, transport::FakeCoreTransport,
    };
    use anywhere_ssh::{SecretText, SshCredential};
    use std::sync::Mutex;
    use tokio::sync::watch;

    type SeenEasyTierDials = Arc<Mutex<Vec<Option<(String, String)>>>>;
    let seen: SeenEasyTierDials = Arc::new(Mutex::new(Vec::new()));
    let seen_cb = Arc::clone(&seen);
    let dialer = Arc::new(FakeMachineDialer::new(move |req| {
        let seen_inner = Arc::clone(&seen_cb);
        async move {
            seen_inner.lock().unwrap().push(
                req.easytier_network.map(|(rec, sec)| {
                    (
                        rec.network_name,
                        sec.map(|s| s.expose().to_owned()).unwrap_or_default(),
                    )
                }),
            );
            let (_tx, disconnect_rx) = watch::channel(None);
            Ok(DialedMachine {
                transport: Arc::new(FakeCoreTransport::new("core-et", "mesh-box")),
                disconnect_rx,
            })
        }
    }));

    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(
            LocalStore::open_in_memory().unwrap(),
            Arc::new(FakeClock::new(1_000)),
            Arc::clone(&dialer) as Arc<dyn anywhere_core::MachineDialer>,
        )
        .unwrap(),
    );

    let net = EasyTierNetworkRecord {
        id: "et-1".into(),
        name: "Lab Mesh".into(),
        network_name: "lab-net".into(),
        secret_slot_id: Some("slot-et".into()),
        peers: vec!["tcp://198.51.100.1:11010".into()],
        ipv4: None,
        encryption_algorithm: "aes-gcm".into(),
        disable_p2p: false,
        stun_servers: Vec::new(),
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_easytier_network(&net).await.unwrap();
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-et".into(),
        name: "Mesh Host".into(),
        host: "10.144.144.1".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: Some("et-1".into()),
        credential_slot_id: None,
        hc_session: None,
        herdr_core_bin: None,
        remote_os: anywhere_ssh::RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    })
    .unwrap();

    core.connect_machine_with_secrets(
        "m-et",
        Some(ConnectCredentials {
            target: SshCredential::Password {
                password: SecretText::new("pw"),
            },
            jump_host: None,
            easytier_network_secret: Some(SecretText::new("strong-mesh-secret")),
        }),
    )
    .await
    .unwrap();

    // Disconnect and reconnect with `None` credentials: cached EasyTier secret is reused.
    core.disconnect_machine("m-et", false).await;
    core.connect_machine_with_secrets("m-et", None).await.unwrap();

    assert_eq!(
        *seen.lock().unwrap(),
        vec![
            Some(("lab-net".to_owned(), "strong-mesh-secret".to_owned())),
            Some(("lab-net".to_owned(), "strong-mesh-secret".to_owned())),
        ]
    );

    // Updating the EasyTier network clears cached session credentials so a reconnect
    // without explicit Vault secret fails closed (AuthPaused) instead of using empty secret.
    core.upsert_easytier_network(&net).await.unwrap();
    assert!(!core.has_session_credentials("m-et"));
    assert!(core.connect_machine_with_secrets("m-et", None).await.is_err());

    // import_config_json rejects invalid known_hosts or EasyTier records before writing SQLite.
    let bad_kh_json = r#"{"format_version":1,"jump_hosts":[],"easytier_networks":[],"ssh_profiles":[],"credential_meta":[],"known_hosts":["not-a-valid-host-line"],"preferences":{}}"#;
    assert!(core.import_config_json(bad_kh_json).await.is_err());
}

#[tokio::test]
async fn dial_host_key_verifier_enforces_host_certificate_validity_window_using_injected_clock() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::dialer::DialHostKeyVerifier;
    use anywhere_core::store::LocalStore;
    use anywhere_ssh::{HostKeyFailure, HostKeyVerifier, KnownHostsStore, SshError};
    use russh::keys::PublicKeyOrCertificate;
    use russh::keys::ssh_key::{Algorithm, PrivateKey, certificate};
    use std::sync::RwLock;

    let ca = PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();
    let host_key =
        PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap();

    let mut builder = certificate::Builder::new_with_random_nonce(
        &mut russh::keys::key::safe_rng(),
        host_key.public_key(),
        1_000,
        2_000,
    )
    .unwrap();
    builder.serial(42).unwrap();
    builder.key_id("host-cert-window").unwrap();
    builder.cert_type(certificate::CertType::Host).unwrap();
    builder.valid_principal("prod.example").unwrap();
    let cert = builder.sign(&ca).unwrap();
    let presented = PublicKeyOrCertificate::Certificate(cert);

    let ca_line = format!(
        "@cert-authority *.example {}\n",
        ca.public_key().to_openssh().unwrap()
    );
    let known_hosts = Arc::new(RwLock::new(KnownHostsStore::parse(&ca_line).unwrap()));
    let store = Arc::new(LocalStore::open_in_memory().unwrap());
    let broker = Arc::new(PromptBroker::new());
    let clock = Arc::new(FakeClock::new(500_000)); // 500s < valid_after (1_000s)

    let verifier = DialHostKeyVerifier::new(
        "m-cert",
        HopKind::Target,
        Arc::clone(&known_hosts),
        Arc::clone(&store),
        Arc::clone(&broker),
        Arc::clone(&clock) as Arc<dyn anywhere_core::Clock>,
    );

    // Before valid_after -> rejected.
    let early_err = verifier
        .verify_server_key("prod.example", 22, &presented)
        .await
        .unwrap_err();
    assert!(matches!(
        early_err,
        SshError::HostKey {
            reason: HostKeyFailure::CertificateInvalid { .. },
            ..
        }
    ));

    // Inside [valid_after, valid_before) -> trusted without prompting.
    clock.set_ms(1_500_000);
    verifier
        .verify_server_key("prod.example", 22, &presented)
        .await
        .expect("certificate must be accepted inside validity window");

    // At/after valid_before -> rejected as expired.
    clock.set_ms(2_000_000);
    let expired_err = verifier
        .verify_server_key("prod.example", 22, &presented)
        .await
        .unwrap_err();
    assert!(matches!(
        expired_err,
        SshError::HostKey {
            reason: HostKeyFailure::CertificateInvalid { .. },
            ..
        }
    ));
}

#[tokio::test]
async fn ssh_exec_exit_127_classifies_as_hc_missing_and_pauses_retries() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{ConnectCredentials, RusshDialer};
    use anywhere_core::error::CoreError;
    use anywhere_core::lifecycle::{DisconnectHint, MachineConnectionState};
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_ssh::{
        ConnectPolicy, KnownHostsStore, RemoteOs, SecretText, SshCredential, SshError,
    };
    use russh::keys::ssh_key::{Algorithm, PrivateKey};
    use russh::server::{self, Auth, ChannelOpenHandle, Msg, Server as _, Session};
    use russh::{Channel, ChannelId};

    #[derive(Clone)]
    struct MissingHcServer;

    struct MissingHcHandler;

    impl server::Server for MissingHcServer {
        type Handler = MissingHcHandler;

        fn new_client(&mut self, _peer_addr: Option<std::net::SocketAddr>) -> Self::Handler {
            MissingHcHandler
        }
    }

    impl server::Handler for MissingHcHandler {
        type Error = russh::Error;

        async fn auth_password(&mut self, _user: &str, password: &str) -> Result<Auth, Self::Error> {
            if password == "pw" {
                Ok(Auth::Accept)
            } else {
                Ok(Auth::reject())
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
            _data: &[u8],
            session: &mut Session,
        ) -> Result<(), Self::Error> {
            session.channel_success(channel)?;
            session.extended_data(channel, 1, b"herdr-core: command not found\n".to_vec())?;
            session.eof(channel)?;
            session.exit_status_request(channel, 127)?;
            session.close(channel)?;
            Ok(())
        }
    }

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
    let srv = tokio::spawn(async move {
        let mut s = MissingHcServer;
        let _ = s.run_on_socket(Arc::new(cfg), &listener).await;
    });

    let mut kh = KnownHostsStore::new();
    kh.add_host_key("127.0.0.1", port, &host_pub).unwrap();
    let store = LocalStore::open_in_memory().unwrap();
    store.save_known_hosts_store(&kh, 1).unwrap();

    let clock = Arc::new(FakeClock::new(10_000));
    let dialer = Arc::new(RusshDialer::new(ConnectPolicy::default()));
    let core = Arc::new(AnywhereCore::with_clock_and_dialer(store, clock, dialer).unwrap());
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-no-hc".into(),
        name: "No HC".into(),
        host: "127.0.0.1".into(),
        port,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    let err = core
        .connect_machine_with_secrets(
            "m-no-hc",
            Some(ConnectCredentials {
                target: SshCredential::Password {
                    password: SecretText::new("pw"),
                },
                jump_host: None,
                easytier_network_secret: None,
            }),
        )
        .await
        .expect_err("missing herdr-core should fail connect");

    assert!(
        matches!(err, CoreError::Ssh(SshError::HcMissing { .. })),
        "expected HcMissing error, got {err:?}"
    );

    let status = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "m-no-hc")
        .unwrap();
    assert_eq!(status.state, MachineConnectionState::AuthPaused);
    assert!(matches!(status.hint, DisconnectHint::HcMissing { .. }));
    assert_eq!(status.next_retry_at_ms, None);

    srv.abort();
}

#[tokio::test]
async fn suspended_lifecycle_transitions_connected_machines_immediately_and_executes_once() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialedMachine, FakeMachineDialer};
    use anywhere_core::lifecycle::{AppLifecycleState, MachineConnectionState};
    use anywhere_core::runtime::LifecycleInput;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::RemoteOs;
    use tokio::sync::watch;

    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let dialer = Arc::new(FakeMachineDialer::new(|_req| async move {
        let (_tx, rx) = watch::channel(None);
        Ok(DialedMachine {
            transport: Arc::new(FakeCoreTransport::new("c-susp", "susp-box")),
            disconnect_rx: rx,
        })
    }));
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock.clone(), dialer.clone()).unwrap(),
    );
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-susp".into(),
        name: "Susp Box".into(),
        host: "10.0.0.5".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    core.connect_machine_with_secrets("m-susp", None)
        .await
        .unwrap();
    assert_eq!(
        core.snapshot().machines[0].state,
        MachineConnectionState::Connected
    );

    // Direct Suspended input must transition Connected -> Suspended immediately (no heartbeat wait)
    // and execute CloseAllConnections exactly once.
    core.handle_lifecycle_change(LifecycleInput::Suspended)
        .await;
    let snap = core.snapshot();
    assert_eq!(snap.lifecycle, AppLifecycleState::Suspended);
    assert_eq!(snap.machines[0].state, MachineConnectionState::Suspended);
    assert_eq!(dialer.disconnect_all_count(), 1);

    // Foreground -> BackgroundGrace -> 15s expiry must also call disconnect_all exactly once (not twice).
    core.handle_lifecycle_change(LifecycleInput::ForegroundActive)
        .await;
    core.handle_lifecycle_change(LifecycleInput::BackgroundGrace)
        .await;
    clock.advance_ms(15_000);
    let _ = core.tick_and_execute_lifecycle().await;
    assert_eq!(core.snapshot().lifecycle, AppLifecycleState::Suspended);
    assert_eq!(
        dialer.disconnect_all_count(),
        2,
        "tick_and_execute_lifecycle must execute CloseAllConnections once, not twice"
    );
}

#[tokio::test]
async fn import_config_stops_removed_easytier_networks_and_jump_host_mutations_disconnect_pool() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{ConnectCredentials, DialedMachine, FakeMachineDialer};
    use anywhere_core::store::{
        EasyTierNetworkRecord, JumpHostRecord, LocalStore, SshProfileRecord,
    };
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{RemoteOs, SecretText, SshCredential};
    use tokio::sync::watch;

    let clock = Arc::new(FakeClock::new(20_000));
    let store = LocalStore::open_in_memory().unwrap();
    let dialer = Arc::new(FakeMachineDialer::new(|_req| async move {
        let (_tx, rx) = watch::channel(None);
        Ok(DialedMachine {
            transport: Arc::new(FakeCoreTransport::new("c-cfg", "cfg-box")),
            disconnect_rx: rx,
        })
    }));
    let core =
        Arc::new(AnywhereCore::with_clock_and_dialer(store, clock, dialer.clone()).unwrap());

    let jump = JumpHostRecord {
        id: "jh-1".into(),
        name: "Bastion".into(),
        host: "bastion.example".into(),
        port: 22,
        username: "ops".into(),
        credential_slot_id: None,
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_jump_host(&jump).await.unwrap();
    let old_et = EasyTierNetworkRecord {
        id: "et-old".into(),
        name: "Old Mesh".into(),
        network_name: "old-net".into(),
        secret_slot_id: None,
        peers: vec!["tcp://198.51.100.1:11010".into()],
        ipv4: None,
        encryption_algorithm: "aes-gcm".into(),
        disable_p2p: true,
        stun_servers: Vec::new(),
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_easytier_network(&old_et).await.unwrap();
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-jh".into(),
        name: "Behind Jump".into(),
        host: "10.0.1.2".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: Some("jh-1".into()),
        easytier_network_id: Some("et-old".into()),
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

    core.connect_machine_with_secrets(
        "m-jh",
        Some(ConnectCredentials {
            target: SshCredential::Password {
                password: SecretText::new("pw"),
            },
            jump_host: Some(SshCredential::Password {
                password: SecretText::new("jpw"),
            }),
            easytier_network_secret: None,
        }),
    )
    .await
    .unwrap();
    assert!(core.has_session_credentials("m-jh"));

    // Updating the Jump Host must disconnect the pooled Jump Host and clear dependent session creds.
    let mut updated_jump = jump.clone();
    updated_jump.port = 2222;
    core.upsert_jump_host(&updated_jump).await.unwrap();
    assert!(dialer.disconnected_jump_hosts().iter().any(|id| id == "jh-1"));
    assert!(!core.has_session_credentials("m-jh"));

    // Deleting the Jump Host also disconnects the pooled Jump Host and clears dependent session creds.
    core.connect_machine_with_secrets(
        "m-jh",
        Some(ConnectCredentials {
            target: SshCredential::Password {
                password: SecretText::new("pw"),
            },
            jump_host: Some(SshCredential::Password {
                password: SecretText::new("jpw"),
            }),
            easytier_network_secret: None,
        }),
    )
    .await
    .unwrap();
    assert!(core.has_session_credentials("m-jh"));
    let before_del = dialer.disconnected_jump_hosts().len();
    assert!(core.delete_jump_host("jh-1").await.unwrap());
    assert_eq!(dialer.disconnected_jump_hosts().len(), before_del + 1);
    assert!(!core.has_session_credentials("m-jh"));

    // Importing a config that does NOT contain `et-old` must still stop `et-old` atomically.
    let new_cfg = serde_json::json!({
        "format_version": 1,
        "jump_hosts": [],
        "easytier_networks": [{
            "id": "et-new",
            "name": "New Mesh",
            "network_name": "new-net",
            "secret_slot_id": null,
            "peers": ["tcp://198.51.100.2:11010"],
            "ipv4": null,
            "encryption_algorithm": "aes-gcm",
            "disable_p2p": true,
            "stun_servers": [],
            "created_ms": 2,
            "updated_ms": 2
        }],
        "ssh_profiles": [],
        "credential_meta": [],
        "known_hosts": [],
        "preferences": {}
    })
    .to_string();
    let stopped_before = dialer.stopped_easytier_networks().len();
    core.import_config_json(&new_cfg).await.unwrap();
    let stopped_after = &dialer.stopped_easytier_networks()[stopped_before..];
    assert!(
        stopped_after.iter().any(|id| id == "et-old"),
        "import_config_json must stop previously configured EasyTier network et-old; got {stopped_after:?}"
    );
    assert!(
        stopped_after.iter().any(|id| id == "et-new"),
        "import_config_json must stop newly imported EasyTier network et-new; got {stopped_after:?}"
    );
}

#[tokio::test]
async fn foreground_resume_probes_dead_transport_and_triggers_reconnect() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialedMachine, FakeMachineDialer};
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::runtime::LifecycleInput;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::RemoteOs;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use tokio::sync::watch;

    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let first_transport = Arc::new(FakeCoreTransport::new("c-probe", "probe-box"));
    let first_for_dial = Arc::clone(&first_transport);
    let dial_count = Arc::new(AtomicUsize::new(0));
    let dial_count_c = Arc::clone(&dial_count);

    let dialer = Arc::new(FakeMachineDialer::new(move |_req| {
        let n = dial_count_c.fetch_add(1, Ordering::SeqCst);
        let first = Arc::clone(&first_for_dial);
        async move {
            let (_tx, rx) = watch::channel(None);
            let transport = if n == 0 {
                first
            } else {
                Arc::new(FakeCoreTransport::new("c-probe", "probe-box"))
            };
            Ok(DialedMachine {
                transport,
                disconnect_rx: rx,
            })
        }
    }));

    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock.clone(), dialer.clone()).unwrap(),
    );
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-probe".into(),
        name: "Probe Box".into(),
        host: "10.0.0.10".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    core.connect_machine_with_secrets("m-probe", None)
        .await
        .unwrap();
    assert_eq!(dial_count.load(Ordering::SeqCst), 1);

    // Return before the 15s grace window expires, but with the underlying socket already dead.
    core.handle_lifecycle_change(LifecycleInput::BackgroundGrace)
        .await;
    first_transport.set_closed(true);
    clock.advance_ms(4_000);
    core.handle_lifecycle_change(LifecycleInput::ForegroundActive)
        .await;

    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let state = core
            .snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-probe")
            .unwrap()
            .state;
        if dial_count.load(Ordering::SeqCst) >= 2 && state == MachineConnectionState::Connected {
            break;
        }
        assert!(
            tokio::time::Instant::now() < deadline,
            "expected dead warm transport to reconnect; dial_count={}, state={state:?}",
            dial_count.load(Ordering::SeqCst)
        );
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }
}

#[tokio::test]
async fn foreground_auto_reconnect_skips_uncached_vault_machines_without_auth_pause() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{ConnectCredentials, DialedMachine, FakeMachineDialer};
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::runtime::LifecycleInput;
    use anywhere_core::store::{
        EasyTierNetworkRecord, JumpHostRecord, LocalStore, SshProfileRecord,
    };
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{RemoteOs, SecretText, SshCredential};
    use tokio::sync::watch;

    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let dialer = Arc::new(FakeMachineDialer::new(|req| async move {
        let (_tx, rx) = watch::channel(None);
        Ok(DialedMachine {
            transport: Arc::new(FakeCoreTransport::new(
                &format!("core-{}", req.machine_id),
                &req.machine_id,
            )),
            disconnect_rx: rx,
        })
    }));
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock, dialer.clone()).unwrap(),
    );

    core.upsert_easytier_network(&EasyTierNetworkRecord {
        id: "et-vault".into(),
        name: "Vault Mesh".into(),
        network_name: "vault-net".into(),
        secret_slot_id: Some("slot-et".into()),
        peers: vec!["tcp://198.51.100.1:11010".into()],
        ipv4: None,
        encryption_algorithm: "aes-gcm".into(),
        disable_p2p: true,
        stun_servers: vec![],
        created_ms: 1,
        updated_ms: 1,
    })
    .await
    .unwrap();
    core.upsert_jump_host(&JumpHostRecord {
        id: "jh-vault".into(),
        name: "Bastion".into(),
        host: "bastion.example".into(),
        port: 22,
        username: "ops".into(),
        credential_slot_id: Some("slot-jh".into()),
        created_ms: 1,
        updated_ms: 1,
    })
    .await
    .unwrap();

    for (id, cred, jh, et) in [
        ("m-key", Some("slot-key"), None, None),
        ("m-jh", None, Some("jh-vault"), None),
        ("m-et", None, None, Some("et-vault")),
    ] {
        core.upsert_ssh_profile(&SshProfileRecord {
            id: id.into(),
            name: id.into(),
            host: format!("{id}.example"),
            port: 22,
            username: "dev".into(),
            jump_host_id: jh.map(str::to_owned),
            easytier_network_id: et.map(str::to_owned),
            credential_slot_id: cred.map(str::to_owned),
            hc_session: None,
            herdr_core_bin: None,
            remote_os: RemoteOs::Unix,
            enabled: true,
            last_core_id: None,
            created_ms: 1,
            updated_ms: 1,
        })
        .unwrap();
    }

    // Without cached session credentials, foreground auto-reconnect skips vault-backed machines
    // so Dart can hydrate them from CredentialVault instead of poisoning them into AuthPaused.
    core.handle_lifecycle_change(LifecycleInput::BackgroundGrace)
        .await;
    core.handle_lifecycle_change(LifecycleInput::ForegroundActive)
        .await;
    tokio::time::sleep(std::time::Duration::from_millis(30)).await;

    assert!(
        dialer.dialed_profiles().is_empty(),
        "uncached vault machines must not auto-dial with Interactive/empty secrets"
    );
    for m in core.snapshot().machines {
        assert_eq!(
            m.state,
            MachineConnectionState::Disconnected,
            "machine {} should stay Disconnected for vault hydration, not AuthPaused",
            m.machine_id
        );
    }

    // Direct connect without secrets still fails closed for EasyTier secret enforcement.
    assert!(core.connect_machine_with_secrets("m-et", None).await.is_err());

    // Once session credentials are cached, Suspended -> ForegroundActive reconnects m-key directly
    // and marks it connecting synchronously before returning.
    core.connect_machine_with_secrets(
        "m-key",
        Some(ConnectCredentials {
            target: SshCredential::Password {
                password: SecretText::new("pw"),
            },
            jump_host: None,
            easytier_network_secret: None,
        }),
    )
    .await
    .unwrap();
    core.handle_lifecycle_change(LifecycleInput::Suspended)
        .await;
    core.handle_lifecycle_change(LifecycleInput::ForegroundActive)
        .await;
    let immediate_state = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "m-key")
        .unwrap()
        .state;
    assert!(
        matches!(
            immediate_state,
            MachineConnectionState::ConnectingTarget
                | MachineConnectionState::Handshaking
                | MachineConnectionState::Connected
        ),
        "expected cached machine to leave Suspended synchronously, got {immediate_state:?}"
    );
    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let state = core
            .snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-key")
            .unwrap()
            .state;
        if state == MachineConnectionState::Connected {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline);
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }
}

#[tokio::test]
async fn unexpected_ssh_disconnect_watcher_schedules_retry_while_manual_disconnect_stays_idle() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialedMachine, FakeMachineDialer};
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{DisconnectEvent, HopKind, RemoteOs};
    use tokio::sync::watch;

    let clock = Arc::new(FakeClock::new(30_000));
    let store = LocalStore::open_in_memory().unwrap();
    let tx_slot: Arc<std::sync::Mutex<Option<watch::Sender<Option<DisconnectEvent>>>>> =
        Arc::new(std::sync::Mutex::new(None));
    let tx_slot_c = Arc::clone(&tx_slot);

    let dialer = Arc::new(FakeMachineDialer::new(move |_req| {
        let slot = Arc::clone(&tx_slot_c);
        async move {
            let (tx, rx) = watch::channel(None);
            *slot.lock().unwrap() = Some(tx);
            Ok(DialedMachine {
                transport: Arc::new(FakeCoreTransport::new("c-drop", "drop-box")),
                disconnect_rx: rx,
            })
        }
    }));
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock.clone(), dialer.clone()).unwrap(),
    );
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-drop".into(),
        name: "Drop Box".into(),
        host: "10.0.0.12".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    core.connect_machine_with_secrets("m-drop", None)
        .await
        .unwrap();
    tx_slot
        .lock()
        .unwrap()
        .as_ref()
        .unwrap()
        .send(Some(DisconnectEvent {
            hop: HopKind::Target,
            reason: "peer reset".into(),
        }))
        .unwrap();

    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let status = core
            .snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-drop")
            .unwrap();
        if status.state == MachineConnectionState::Disconnected {
            assert!(
                status.next_retry_at_ms.is_some(),
                "unexpected foreground SSH drop must schedule backoff retry"
            );
            break;
        }
        assert!(tokio::time::Instant::now() < deadline);
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }

    // Advancing past backoff triggers automatic reconnect via lifecycle tick.
    clock.advance_ms(2_000);
    let _ = core.tick_and_execute_lifecycle().await;
    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let state = core
            .snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-drop")
            .unwrap()
            .state;
        if state == MachineConnectionState::Connected {
            break;
        }
        assert!(tokio::time::Instant::now() < deadline);
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }

    // Explicit manual disconnect stays idle with no retry scheduled.
    core.disconnect_machine("m-drop", false).await;
    let manual = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == "m-drop")
        .unwrap();
    assert_eq!(manual.state, MachineConnectionState::Disconnected);
    assert_eq!(manual.next_retry_at_ms, None);
}

#[tokio::test]
async fn concurrent_expired_grace_tick_cannot_cancel_foreground_reconnect() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialRequest, DialedMachine, MachineDialer};
    use anywhere_core::transport::BoxFuture;
    use anywhere_core::error::CoreError;
    use anywhere_core::lifecycle::{BACKGROUND_GRACE_MS, MachineConnectionState};
    use anywhere_core::runtime::LifecycleInput;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::RemoteOs;
    use tokio::sync::{Notify, watch};

    struct SlowDisconnectDialer {
        events: std::sync::Mutex<Vec<&'static str>>,
        disconnect_started: Notify,
        release_disconnect: Notify,
    }

    impl MachineDialer for SlowDisconnectDialer {
        fn dial<'a>(
            &'a self,
            _req: DialRequest,
            on_handshaking: Box<dyn FnOnce() + Send + 'a>,
        ) -> BoxFuture<'a, Result<DialedMachine, CoreError>> {
            Box::pin(async move {
                self.events.lock().unwrap().push("dial");
                on_handshaking();
                let (_tx, rx) = watch::channel(None);
                Ok(DialedMachine {
                    transport: Arc::new(FakeCoreTransport::new("c-race", "race-box")),
                    disconnect_rx: rx,
                })
            })
        }

        fn disconnect_machine<'a>(&'a self, _machine_id: &'a str) -> BoxFuture<'a, ()> {
            Box::pin(async {})
        }

        fn disconnect_all<'a>(&'a self) -> BoxFuture<'a, ()> {
            Box::pin(async move {
                self.events.lock().unwrap().push("disconnect_all_start");
                self.disconnect_started.notify_one();
                self.release_disconnect.notified().await;
                self.events.lock().unwrap().push("disconnect_all_end");
            })
        }
    }

    let clock = Arc::new(FakeClock::new(10_000));
    let store = LocalStore::open_in_memory().unwrap();
    let dialer = Arc::new(SlowDisconnectDialer {
        events: std::sync::Mutex::new(Vec::new()),
        disconnect_started: Notify::new(),
        release_disconnect: Notify::new(),
    });
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(store, clock.clone(), dialer.clone()).unwrap(),
    );
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-race".into(),
        name: "Race Box".into(),
        host: "10.0.0.13".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    core.connect_machine_with_secrets("m-race", None)
        .await
        .unwrap();
    core.handle_lifecycle_change(LifecycleInput::BackgroundGrace)
        .await;
    clock.advance_ms(BACKGROUND_GRACE_MS);

    let core_tick = Arc::clone(&core);
    let tick_task = tokio::spawn(async move { core_tick.tick_and_execute_lifecycle().await });
    dialer.disconnect_started.notified().await;

    let core_fg = Arc::clone(&core);
    let fg_task = tokio::spawn(async move {
        core_fg
            .handle_lifecycle_change(LifecycleInput::ForegroundActive)
            .await;
    });
    tokio::time::sleep(std::time::Duration::from_millis(25)).await;
    dialer.release_disconnect.notify_one();

    let _ = tick_task.await.unwrap();
    fg_task.await.unwrap();

    let deadline = tokio::time::Instant::now() + std::time::Duration::from_secs(2);
    loop {
        let state = core
            .snapshot()
            .machines
            .into_iter()
            .find(|m| m.machine_id == "m-race")
            .unwrap()
            .state;
        if state == MachineConnectionState::Connected
            && dialer.events.lock().unwrap().len() == 4
        {
            break;
        }
        assert!(
            tokio::time::Instant::now() < deadline,
            "events={:?}, state={state:?}",
            *dialer.events.lock().unwrap()
        );
        tokio::time::sleep(std::time::Duration::from_millis(10)).await;
    }

    assert_eq!(
        *dialer.events.lock().unwrap(),
        vec!["dial", "disconnect_all_start", "disconnect_all_end", "dial"]
    );
}

#[tokio::test]
async fn demo_mode_stays_connected_without_heartbeat_or_reconnect_after_60s() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::demo::DEMO_MACHINE_ID;
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::store::LocalStore;

    let clock = Arc::new(FakeClock::new(10_000));
    let core = Arc::new(AnywhereCore::with_clock(LocalStore::open_in_memory().unwrap(), clock.clone()).unwrap());
    core.enable_demo_mode().await.unwrap();

    for _ in 0..4 {
        clock.advance_ms(15_000);
        let actions = core.tick_and_execute_lifecycle().await;
        assert!(
            actions.is_empty(),
            "local demo machine must not emit heartbeat or reconnect actions: {actions:?}"
        );
    }

    let demo_state = core
        .snapshot()
        .machines
        .into_iter()
        .find(|m| m.machine_id == DEMO_MACHINE_ID)
        .unwrap()
        .state;
    assert_eq!(demo_state, MachineConnectionState::Connected);
}

#[tokio::test]
async fn disable_demo_mode_preserves_other_machines_live_terminal_stream_and_evicts_demo_vt() {
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::demo::DEMO_MACHINE_ID;
    use anywhere_core::terminal::TerminalKey;
    use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};

    let core = AnywhereCore::in_memory().unwrap();
    core.enable_demo_mode().await.unwrap();

    let fake = Arc::new(FakeCoreTransport::new("c-real", "real-box"));
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    core.attach_transport("m-real", fake.clone(), true)
        .await
        .unwrap();

    let demo_key = TerminalKey::new(DEMO_MACHINE_ID, "t1");
    let real_key = TerminalKey::new("m-real", "t1");
    core.terminal_show(&demo_key, 80, 24).await.unwrap();
    core.terminal_show(&real_key, 80, 24).await.unwrap();

    core.disable_demo_mode().await.unwrap();

    assert_eq!(
        core.terminal_mode(&demo_key),
        None,
        "demo VT cache entries must be evicted on disable"
    );
    core.terminal_send_bytes(&real_key, b"ls\n")
        .await
        .expect("real machine terminal stream must stay attached after disabling demo mode");
    assert!(
        fake.recorded_inputs()
            .iter()
            .any(|i| i.terminal == "t1" && i.bytes == b"ls\n")
    );
}

#[tokio::test]
async fn stale_disconnect_watcher_and_slow_teardown_do_not_clobber_newer_transport() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{DialRequest, DialedMachine, MachineDialer};
    use anywhere_core::lifecycle::MachineConnectionState;
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::{BoxFuture, FakeCoreTransport, make_test_terminal};
    use anywhere_ssh::{DisconnectEvent, HopKind, RemoteOs};
    use tokio::sync::{Notify, watch};

    struct SlowMachineDisconnectDialer {
        tx: std::sync::Mutex<Option<watch::Sender<Option<DisconnectEvent>>>>,
        disconnect_started: Notify,
        release_disconnect: Notify,
    }

    impl MachineDialer for SlowMachineDisconnectDialer {
        fn dial<'a>(
            &'a self,
            _req: DialRequest,
            on_handshaking: Box<dyn FnOnce() + Send + 'a>,
        ) -> BoxFuture<'a, Result<DialedMachine, anywhere_core::CoreError>> {
            Box::pin(async move {
                on_handshaking();
                let (tx, rx) = watch::channel(None);
                *self.tx.lock().unwrap() = Some(tx);
                Ok(DialedMachine {
                    transport: Arc::new(FakeCoreTransport::new("c-old", "old-box")),
                    disconnect_rx: rx,
                })
            })
        }
        fn disconnect_machine<'a>(&'a self, _machine_id: &'a str) -> BoxFuture<'a, ()> {
            Box::pin(async move {
                self.disconnect_started.notify_one();
                self.release_disconnect.notified().await;
            })
        }
        fn disconnect_jump_host<'a>(&'a self, _jump_host_id: &'a str) -> BoxFuture<'a, ()> {
            Box::pin(async {})
        }
        fn stop_easytier_network<'a>(&'a self, _network_id: &'a str) -> BoxFuture<'a, ()> {
            Box::pin(async {})
        }
        fn disconnect_all(&self) -> BoxFuture<'_, ()> {
            Box::pin(async {})
        }
    }

    let clock = Arc::new(FakeClock::new(10_000));
    let dialer = Arc::new(SlowMachineDisconnectDialer {
        tx: std::sync::Mutex::new(None),
        disconnect_started: Notify::new(),
        release_disconnect: Notify::new(),
    });
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(
            LocalStore::open_in_memory().unwrap(),
            clock,
            dialer.clone(),
        )
        .unwrap(),
    );
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-toctou".into(),
        name: "Box".into(),
        host: "10.0.0.14".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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

    // 1. Stale disconnect after a newer transport replaced the old one is ignored.
    core.connect_machine_with_secrets("m-toctou", None)
        .await
        .unwrap();
    let old_tx = dialer.tx.lock().unwrap().take().unwrap();
    let replacement = Arc::new(FakeCoreTransport::new("c-new-1", "new-box"));
    core.attach_transport("m-toctou", replacement, true)
        .await
        .unwrap();
    old_tx
        .send(Some(DisconnectEvent {
            hop: HopKind::Target,
            reason: "stale drop".into(),
        }))
        .unwrap();
    tokio::time::sleep(std::time::Duration::from_millis(25)).await;
    assert_eq!(
        core.snapshot()
            .machines
            .iter()
            .find(|m| m.machine_id == "m-toctou")
            .unwrap()
            .state,
        MachineConnectionState::Connected
    );

    // 2. A newer transport attached while an unexpected disconnect awaits dialer.disconnect_machine survives.
    core.connect_machine_with_secrets("m-toctou", None)
        .await
        .unwrap();
    let active_tx = dialer.tx.lock().unwrap().take().unwrap();
    active_tx
        .send(Some(DisconnectEvent {
            hop: HopKind::Target,
            reason: "real drop".into(),
        }))
        .unwrap();
    dialer.disconnect_started.notified().await;

    let newer = Arc::new(FakeCoreTransport::new("c-new-2", "newer-box"));
    newer.insert_terminal(make_test_terminal("t9", "/work", vec!["sh"]));
    core.attach_transport("m-toctou", newer, true)
        .await
        .unwrap();
    dialer.release_disconnect.notify_one();
    tokio::time::sleep(std::time::Duration::from_millis(25)).await;

    assert_eq!(
        core.snapshot()
            .machines
            .iter()
            .find(|m| m.machine_id == "m-toctou")
            .unwrap()
            .state,
        MachineConnectionState::Connected,
        "slow teardown of old transport must not clobber newly attached transport"
    );
    core.send_heartbeat_probe("m-toctou")
        .await
        .expect("newly attached transport must remain installed");
}

#[tokio::test]
async fn delete_ssh_profile_evicts_cached_vt_sessions() {
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::store::SshProfileRecord;
    use anywhere_core::terminal::TerminalKey;
    use anywhere_core::transport::{FakeCoreTransport, make_test_terminal};
    use anywhere_ssh::RemoteOs;

    let core = AnywhereCore::in_memory().unwrap();
    core.upsert_ssh_profile(&SshProfileRecord {
        id: "m-del-vt".into(),
        name: "Del".into(),
        host: "10.0.0.15".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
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
    let fake = Arc::new(FakeCoreTransport::new("c-del-vt", "del-box"));
    fake.insert_terminal(make_test_terminal("t1", "/work", vec!["sh"]));
    core.attach_transport("m-del-vt", fake, true).await.unwrap();

    let key = TerminalKey::new("m-del-vt", "t1");
    core.terminal_show(&key, 80, 24).await.unwrap();
    assert!(core.terminal_mode(&key).is_some());

    assert!(core.delete_ssh_profile("m-del-vt").await.unwrap());
    assert_eq!(
        core.terminal_mode(&key),
        None,
        "deleting a profile must evict its cached VT session"
    );
}

#[tokio::test]
async fn upsert_ssh_profile_invalidates_session_creds_on_endpoint_or_slot_change_only() {
    use anywhere_core::clock::FakeClock;
    use anywhere_core::core::AnywhereCore;
    use anywhere_core::dialer::{ConnectCredentials, DialedMachine, FakeMachineDialer};
    use anywhere_core::store::{LocalStore, SshProfileRecord};
    use anywhere_core::transport::FakeCoreTransport;
    use anywhere_ssh::{RemoteOs, SecretText, SshCredential};
    use tokio::sync::watch;

    let dialer = Arc::new(FakeMachineDialer::new(|_req| async {
        let (_tx, rx) = watch::channel(None);
        Ok(DialedMachine {
            transport: Arc::new(FakeCoreTransport::new("c-inv", "inv-box")),
            disconnect_rx: rx,
        })
    }));
    let core = Arc::new(
        AnywhereCore::with_clock_and_dialer(
            LocalStore::open_in_memory().unwrap(),
            Arc::new(FakeClock::new(1_000)),
            dialer,
        )
        .unwrap(),
    );
    let mut profile = SshProfileRecord {
        id: "m-inv".into(),
        name: "Initial".into(),
        host: "10.0.0.20".into(),
        port: 22,
        username: "dev".into(),
        jump_host_id: None,
        easytier_network_id: None,
        credential_slot_id: Some("slot-a".into()),
        hc_session: None,
        herdr_core_bin: None,
        remote_os: RemoteOs::Unix,
        enabled: true,
        last_core_id: None,
        created_ms: 1,
        updated_ms: 1,
    };
    core.upsert_ssh_profile(&profile).unwrap();

    let creds = || ConnectCredentials {
        target: SshCredential::Password {
            password: SecretText::new("pw"),
        },
        jump_host: None,
        easytier_network_secret: None,
    };
    core.connect_machine_with_secrets("m-inv", Some(creds()))
        .await
        .unwrap();
    assert!(core.has_session_credentials("m-inv"));

    // Rename and enabled toggle keep cached session credentials.
    profile.name = "Renamed".into();
    profile.enabled = false;
    core.upsert_ssh_profile(&profile).unwrap();
    assert!(
        core.has_session_credentials("m-inv"),
        "rename and enabled toggle must keep cached credentials"
    );

    // Changing host invalidates cached session credentials.
    profile.host = "10.0.0.21".into();
    core.upsert_ssh_profile(&profile).unwrap();
    assert!(
        !core.has_session_credentials("m-inv"),
        "changing host must clear cached credentials"
    );

    // Re-seed and change credential_slot_id -> must invalidate.
    core.connect_machine_with_secrets("m-inv", Some(creds()))
        .await
        .unwrap();
    assert!(core.has_session_credentials("m-inv"));
    profile.credential_slot_id = Some("slot-b".into());
    core.upsert_ssh_profile(&profile).unwrap();
    assert!(
        !core.has_session_credentials("m-inv"),
        "changing credential_slot_id must clear cached credentials"
    );
}

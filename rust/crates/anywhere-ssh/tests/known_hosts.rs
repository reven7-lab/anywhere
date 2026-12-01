use std::sync::Arc;
use std::sync::atomic::{AtomicUsize, Ordering};

use anywhere_ssh::{
    DiagnosticStage, HostKeyDecision, HostKeyFailure, HostKeyPrompt, HostKeyVerifier,
    HostVerificationResult, KnownHostsStore, KnownHostsVerifier, SshError,
};
use russh::keys::PublicKeyOrCertificate;
use russh::keys::ssh_key::{self, Algorithm, HashAlg, PrivateKey, certificate};

fn random_ed25519() -> PrivateKey {
    PrivateKey::random(&mut russh::keys::key::safe_rng(), Algorithm::Ed25519).unwrap()
}

fn sign_host_cert(
    host_key: &PrivateKey,
    ca_key: &PrivateKey,
    principals: &[&str],
    valid_after: u64,
    valid_before: u64,
    cert_type: certificate::CertType,
    critical_opt: Option<(&str, &str)>,
) -> ssh_key::Certificate {
    let mut builder = certificate::Builder::new_with_random_nonce(
        &mut russh::keys::key::safe_rng(),
        host_key.public_key(),
        valid_after,
        valid_before,
    )
    .unwrap();
    builder.serial(1).unwrap();
    builder.key_id("host-cert").unwrap();
    builder.cert_type(cert_type).unwrap();
    if principals.is_empty() {
        builder.all_principals_valid().unwrap();
    } else {
        for p in principals {
            builder.valid_principal(*p).unwrap();
        }
    }
    if let Some((k, v)) = critical_opt {
        builder.critical_option(k, v).unwrap();
    }
    builder.sign(ca_key).unwrap()
}

#[test]
fn plain_port_wildcard_negation_and_hashed_host_matching() {
    let k1 = random_ed25519();
    let k2 = random_ed25519();
    let k3 = random_ed25519();

    // Known valid OpenSSH HMAC-SHA1 hashed line for "example.com"
    let hashed_pub = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILIG2T/B0l0gaqj3puu510tu9N1OkQ4znY3LYuEm5zCF";
    let text = format!(
        "# comment\n\
         box.internal {}\n\
         [custom.internal]:2222 {}\n\
         *.corp.internal,!blocked.corp.internal {}\n\
         |1|O33ESRMWPVkMYIwJ1Uw+n877jTo=|nuuC5vEqXlEZ/8BXQR7m619W6Ak= {}\n",
        k1.public_key().to_openssh().unwrap(),
        k2.public_key().to_openssh().unwrap(),
        k3.public_key().to_openssh().unwrap(),
        hashed_pub,
    );

    let store = KnownHostsStore::parse(&text).expect("parse known_hosts");
    let now = 1_700_000_000;

    assert_eq!(
        store.verify("box.internal", 22, &PublicKeyOrCertificate::from(k1.public_key().clone()), now),
        HostVerificationResult::Trusted
    );
    assert!(matches!(
        store.verify("box.internal", 2222, &PublicKeyOrCertificate::from(k1.public_key().clone()), now),
        HostVerificationResult::Unknown { .. }
    ));
    assert_eq!(
        store.verify("custom.internal", 2222, &PublicKeyOrCertificate::from(k2.public_key().clone()), now),
        HostVerificationResult::Trusted
    );
    assert_eq!(
        store.verify("dev.corp.internal", 22, &PublicKeyOrCertificate::from(k3.public_key().clone()), now),
        HostVerificationResult::Trusted
    );
    // Negated host must NOT match wildcard rule
    assert!(matches!(
        store.verify("blocked.corp.internal", 22, &PublicKeyOrCertificate::from(k3.public_key().clone()), now),
        HostVerificationResult::Unknown { .. }
    ));

    let hashed_key: ssh_key::PublicKey = hashed_pub.parse().unwrap();
    assert_eq!(
        store.verify("example.com", 22, &PublicKeyOrCertificate::from(hashed_key), now),
        HostVerificationResult::Trusted
    );
}

#[test]
fn revoked_key_overrides_trusted_entry_and_blocks_cert() {
    let host_key = random_ed25519();
    let ca_key = random_ed25519();
    let now = 1_700_000_000;

    // Even with a plain trusted line after @revoked, @revoked MUST hard-reject.
    let text = format!(
        "@revoked srv.local {}\n\
         srv.local {}\n",
        host_key.public_key().to_openssh().unwrap(),
        host_key.public_key().to_openssh().unwrap(),
    );
    let store = KnownHostsStore::parse(&text).unwrap();
    assert!(matches!(
        store.verify("srv.local", 22, &PublicKeyOrCertificate::from(host_key.public_key().clone()), now),
        HostVerificationResult::Revoked { .. }
    ));

    // Revoking the CA key also blocks a host certificate signed by that CA.
    let host_cert = sign_host_cert(
        &host_key,
        &ca_key,
        &["srv.local"],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        None,
    );
    let ca_revoked_text = format!(
        "@cert-authority *.local {}\n\
         @revoked * {}\n",
        ca_key.public_key().to_openssh().unwrap(),
        ca_key.public_key().to_openssh().unwrap(),
    );
    let store_ca_revoked = KnownHostsStore::parse(&ca_revoked_text).unwrap();
    assert!(matches!(
        store_ca_revoked.verify("srv.local", 22, &PublicKeyOrCertificate::Certificate(host_cert), now),
        HostVerificationResult::Revoked { .. }
    ));
}

#[test]
fn key_change_blocks_until_explicitly_replaced() {
    let old_key = random_ed25519();
    let new_key = random_ed25519();
    let now = 1_700_000_000;

    let mut store = KnownHostsStore::new();
    store
        .add_host_key("prod.internal", 2222, old_key.public_key())
        .unwrap();

    let res = store.verify(
        "prod.internal",
        2222,
        &PublicKeyOrCertificate::from(new_key.public_key().clone()),
        now,
    );
    match res {
        HostVerificationResult::KeyChanged {
            expected_fingerprints,
            actual_fingerprint,
            ..
        } => {
            assert_eq!(
                expected_fingerprints,
                vec![old_key.fingerprint(HashAlg::Sha256).to_string()]
            );
            assert_eq!(
                actual_fingerprint,
                new_key.fingerprint(HashAlg::Sha256).to_string()
            );
        }
        other => panic!("expected KeyChanged, got {other:?}"),
    }

    // Explicit replacement updates the entry and round-trips through text serialization.
    store
        .replace_host_key("prod.internal", 2222, new_key.public_key())
        .unwrap();
    let exported = store.to_openssh_text();
    let reloaded = KnownHostsStore::parse(&exported).unwrap();
    assert_eq!(
        reloaded.verify(
            "prod.internal",
            2222,
            &PublicKeyOrCertificate::from(new_key.public_key().clone()),
            now
        ),
        HostVerificationResult::Trusted
    );
}

#[test]
fn cert_authority_validates_host_cert_and_rejects_bad_certs() {
    let ca_key = random_ed25519();
    let rogue_ca = random_ed25519();
    let host_key = random_ed25519();
    let now = 1_700_000_000;

    let text = format!(
        "@cert-authority *.dev.internal,127.0.0.1,[127.0.0.1]:* {}\n",
        ca_key.public_key().to_openssh().unwrap()
    );
    let store = KnownHostsStore::parse(&text).unwrap();

    // Valid host cert
    let valid_cert = sign_host_cert(
        &host_key,
        &ca_key,
        &["api.dev.internal"],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        None,
    );
    assert_eq!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(valid_cert), now),
        HostVerificationResult::Trusted
    );

    // Wildcard empty principals valid for matching CA
    let any_host_cert = sign_host_cert(
        &host_key,
        &ca_key,
        &[],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        None,
    );
    assert_eq!(
        store.verify("127.0.0.1", 2222, &PublicKeyOrCertificate::Certificate(any_host_cert), now),
        HostVerificationResult::Trusted
    );

    // Wrong principal
    let wrong_principal = sign_host_cert(
        &host_key,
        &ca_key,
        &["other.dev.internal"],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        None,
    );
    assert!(matches!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(wrong_principal), now),
        HostVerificationResult::CertificateInvalid { .. }
    ));

    // Expired cert
    let expired = sign_host_cert(
        &host_key,
        &ca_key,
        &["api.dev.internal"],
        now - 7200,
        now - 10,
        certificate::CertType::Host,
        None,
    );
    assert!(matches!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(expired), now),
        HostVerificationResult::CertificateInvalid { .. }
    ));

    // Signed by untrusted CA
    let rogue_cert = sign_host_cert(
        &host_key,
        &rogue_ca,
        &["api.dev.internal"],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        None,
    );
    assert!(matches!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(rogue_cert), now),
        HostVerificationResult::CertificateInvalid { .. }
    ));

    // User cert presented as host cert
    let user_cert = sign_host_cert(
        &host_key,
        &ca_key,
        &["api.dev.internal"],
        now - 60,
        now + 3600,
        certificate::CertType::User,
        None,
    );
    assert!(matches!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(user_cert), now),
        HostVerificationResult::CertificateInvalid { .. }
    ));

    // Unrecognized critical option
    let critical_cert = sign_host_cert(
        &host_key,
        &ca_key,
        &["api.dev.internal"],
        now - 60,
        now + 3600,
        certificate::CertType::Host,
        Some(("unknown-critical@example.com", "1")),
    );
    assert!(matches!(
        store.verify("api.dev.internal", 22, &PublicKeyOrCertificate::Certificate(critical_cert), now),
        HostVerificationResult::CertificateInvalid { .. }
    ));
}

#[tokio::test]
async fn verifier_invokes_tofu_only_for_unknown_and_remembers_when_accepted() {
    let k1 = random_ed25519();
    let k2 = random_ed25519();
    let prompt_count = Arc::new(AtomicUsize::new(0));
    let counter = Arc::clone(&prompt_count);

    let verifier = KnownHostsVerifier::new(KnownHostsStore::new(), move |_prompt: HostKeyPrompt| {
        let counter = Arc::clone(&counter);
        async move {
            counter.fetch_add(1, Ordering::SeqCst);
            HostKeyDecision::AcceptAndRemember
        }
    });

    // First connection triggers TOFU prompt and persists key.
    verifier
        .verify_server_key("app.internal", 22, &PublicKeyOrCertificate::from(k1.public_key().clone()))
        .await
        .expect("TOFU accept");
    assert_eq!(prompt_count.load(Ordering::SeqCst), 1);

    // Second connection is already trusted without prompting again.
    verifier
        .verify_server_key("app.internal", 22, &PublicKeyOrCertificate::from(k1.public_key().clone()))
        .await
        .expect("remembered key trusted");
    assert_eq!(prompt_count.load(Ordering::SeqCst), 1);

    // Changed key hard-blocks WITHOUT invoking TOFU prompt.
    let err = verifier
        .verify_server_key("app.internal", 22, &PublicKeyOrCertificate::from(k2.public_key().clone()))
        .await
        .expect_err("changed key must be blocked");
    assert_eq!(err.stage(), DiagnosticStage::HostKey);
    assert!(matches!(
        err,
        SshError::HostKey {
            reason: HostKeyFailure::KeyChanged { .. },
            ..
        }
    ));
    assert_eq!(prompt_count.load(Ordering::SeqCst), 1);
}

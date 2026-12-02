use anywhere_ssh::{
    CertValidityStatus, CertificateKind, DiagnosticStage, HopKind, HostKeyFailure, KeyAlgorithm,
    SecretText, SshError, decode_private_key, generate_keypair, inspect_certificate,
    verify_certificate_matches_key,
};
use russh::keys::ssh_key::{self, HashAlg, certificate};

fn sign_test_user_cert(
    user_pub: &ssh_key::PublicKey,
    ca_key: &ssh_key::PrivateKey,
    valid_after: u64,
    valid_before: u64,
    principals: &[&str],
    key_id: &str,
    serial: u64,
) -> String {
    let mut builder = certificate::Builder::new_with_random_nonce(
        &mut russh::keys::key::safe_rng(),
        user_pub,
        valid_after,
        valid_before,
    )
    .expect("certificate builder init");
    builder.serial(serial).expect("set serial");
    builder.key_id(key_id).expect("set key_id");
    builder
        .cert_type(certificate::CertType::User)
        .expect("set cert type");
    for p in principals {
        builder.valid_principal(*p).expect("set principal");
    }
    let cert = builder.sign(ca_key).expect("sign certificate");
    cert.to_openssh().expect("encode openssh cert")
}

#[test]
fn staged_errors_report_exact_stage_and_retry_policy() {
    let cases = [
        (
            SshError::Dns {
                host: "dev.internal".into(),
                message: "no such host".into(),
            },
            DiagnosticStage::Dns,
            false,
        ),
        (
            SshError::Tcp {
                host: "10.0.0.5".into(),
                port: 22,
                message: "connection refused".into(),
            },
            DiagnosticStage::Tcp,
            false,
        ),
        (
            SshError::JumpHandshake {
                jump_host: "jump-a".into(),
                message: "kex timeout".into(),
            },
            DiagnosticStage::JumpHandshake,
            false,
        ),
        (
            SshError::TargetHandshake {
                host: "box".into(),
                port: 22,
                message: "eof".into(),
            },
            DiagnosticStage::TargetHandshake,
            false,
        ),
        (
            SshError::HostKey {
                host: "box".into(),
                port: 22,
                reason: HostKeyFailure::Revoked {
                    fingerprint: "SHA256:abc".into(),
                },
            },
            DiagnosticStage::HostKey,
            true,
        ),
        (
            SshError::Auth {
                hop: HopKind::Target,
                message: "permission denied".into(),
            },
            DiagnosticStage::Auth,
            true,
        ),
        (
            SshError::HcMissing {
                stderr: "herdr-core is not installed here".into(),
            },
            DiagnosticStage::HcMissing,
            true,
        ),
    ];

    for (err, expected_stage, expected_pause) in cases {
        assert_eq!(err.stage(), expected_stage);
        assert_eq!(err.should_pause_retry(), expected_pause);
    }
}

#[test]
fn secret_text_redacts_debug_output() {
    let secret = SecretText::new("super-secret-passphrase");
    assert_eq!(secret.expose(), "super-secret-passphrase");
    assert!(!format!("{secret:?}").contains("super-secret-passphrase"));
}

#[test]
fn generate_ed25519_and_ecdsa_keypairs_with_optional_passphrase() {
    let ed = generate_keypair(KeyAlgorithm::Ed25519, "phone@anywhere", None)
        .expect("generate ed25519 keypair");
    assert!(!ed.encrypted);
    assert!(ed.public_key_openssh.starts_with("ssh-ed25519 "));
    assert!(ed.fingerprint_sha256.starts_with("SHA256:"));
    let decoded_ed =
        decode_private_key(ed.private_key_pem.expose(), None).expect("decode unencrypted ed25519");
    assert_eq!(
        decoded_ed.fingerprint(HashAlg::Sha256).to_string(),
        ed.fingerprint_sha256
    );

    let copy_cmd = ed.ssh_copy_id_command("alice@prod.example.com");
    assert!(copy_cmd.contains("alice@prod.example.com"));
    assert!(copy_cmd.contains("authorized_keys"));

    let ecdsa = generate_keypair(KeyAlgorithm::EcdsaP256, "phone@anywhere", Some("p@ssw0rd!"))
        .expect("generate encrypted ecdsa keypair");
    assert!(ecdsa.encrypted);
    assert!(ecdsa.public_key_openssh.starts_with("ecdsa-sha2-nistp256 "));
    let missing_pass = decode_private_key(ecdsa.private_key_pem.expose(), None);
    assert!(missing_pass.is_err());
    let wrong_pass = decode_private_key(ecdsa.private_key_pem.expose(), Some("wrong"));
    assert!(wrong_pass.is_err());
    let decoded_ecdsa = decode_private_key(ecdsa.private_key_pem.expose(), Some("p@ssw0rd!"))
        .expect("decode encrypted ecdsa");
    assert_eq!(
        decoded_ecdsa.fingerprint(HashAlg::Sha256).to_string(),
        ecdsa.fingerprint_sha256
    );
}

#[test]
fn inspect_openssh_user_certificate_metadata_and_expiry_buckets() {
    let ca_key =
        ssh_key::PrivateKey::random(&mut russh::keys::key::safe_rng(), ssh_key::Algorithm::Ed25519)
            .expect("ca key");
    let user_pair =
        generate_keypair(KeyAlgorithm::Ed25519, "dev@work", None).expect("user keypair");
    let user_priv = decode_private_key(user_pair.private_key_pem.expose(), None).unwrap();

    // 10-hour short-lived certificate: [1_000_000, 1_036_000]
    let valid_after = 1_000_000;
    let valid_before = valid_after + 10 * 3600;
    let cert_str = sign_test_user_cert(
        user_priv.public_key(),
        &ca_key,
        valid_after,
        valid_before,
        &["loki", "deploy"],
        "loki-laptop-01",
        42,
    );

    // Valid (5h remaining > 2h and 50% > 20%)
    let info_valid = inspect_certificate(&cert_str, valid_after + 5 * 3600).expect("inspect valid");
    assert_eq!(info_valid.key_id, "loki-laptop-01");
    assert_eq!(info_valid.serial, 42);
    assert_eq!(info_valid.cert_type, CertificateKind::User);
    assert_eq!(info_valid.valid_principals, vec!["loki", "deploy"]);
    assert_eq!(info_valid.valid_after, valid_after);
    assert_eq!(info_valid.valid_before, valid_before);
    assert_eq!(
        info_valid.ca_fingerprint_sha256,
        ca_key.fingerprint(HashAlg::Sha256).to_string()
    );
    assert_eq!(
        info_valid.public_key_fingerprint_sha256,
        user_pair.fingerprint_sha256
    );
    assert_eq!(info_valid.validity_status, CertValidityStatus::Valid);
    assert_eq!(info_valid.remaining_seconds, Some(5 * 3600));

    // ExpiringSoon (90 minutes remaining < 2h)
    let info_soon =
        inspect_certificate(&cert_str, valid_before - 90 * 60).expect("inspect expiring soon");
    assert_eq!(info_soon.validity_status, CertValidityStatus::ExpiringSoon);

    // Expired
    let info_expired = inspect_certificate(&cert_str, valid_before).expect("inspect expired");
    assert_eq!(info_expired.validity_status, CertValidityStatus::Expired);
    assert_eq!(info_expired.remaining_seconds, Some(0));

    // NotYetValid
    let info_early = inspect_certificate(&cert_str, valid_after - 10).expect("inspect early");
    assert_eq!(info_early.validity_status, CertValidityStatus::NotYetValid);

    // 30-day long-lived certificate: ExpiringSoon when <24h remaining, Valid when >24h remaining
    let long_before = valid_after + 30 * 86_400;
    let long_cert = sign_test_user_cert(
        user_priv.public_key(),
        &ca_key,
        valid_after,
        long_before,
        &["loki"],
        "long-lived",
        7,
    );
    assert_eq!(
        inspect_certificate(&long_cert, long_before - 25 * 3600)
            .unwrap()
            .validity_status,
        CertValidityStatus::Valid
    );
    assert_eq!(
        inspect_certificate(&long_cert, long_before - 12 * 3600)
            .unwrap()
            .validity_status,
        CertValidityStatus::ExpiringSoon
    );
}

#[test]
fn verify_certificate_matches_key_accepts_pair_and_rejects_mismatch() {
    let ca_key =
        ssh_key::PrivateKey::random(&mut russh::keys::key::safe_rng(), ssh_key::Algorithm::Ed25519)
            .expect("ca key");
    let matching = generate_keypair(KeyAlgorithm::Ed25519, "a", None).unwrap();
    let other = generate_keypair(KeyAlgorithm::Ed25519, "b", None).unwrap();
    let matching_priv = decode_private_key(matching.private_key_pem.expose(), None).unwrap();

    let cert_str = sign_test_user_cert(
        matching_priv.public_key(),
        &ca_key,
        1_000,
        200_000,
        &["alice"],
        "pair-check",
        1,
    );

    let ok_info =
        verify_certificate_matches_key(&cert_str, matching.private_key_pem.expose(), None, 5_000)
            .expect("matching key should verify");
    assert_eq!(ok_info.key_id, "pair-check");

    let mismatch =
        verify_certificate_matches_key(&cert_str, other.private_key_pem.expose(), None, 5_000)
            .expect_err("mismatched key must fail");
    assert_eq!(mismatch.stage(), DiagnosticStage::Auth);
    assert!(matches!(mismatch, SshError::CertificateKeyMismatch { .. }));
}

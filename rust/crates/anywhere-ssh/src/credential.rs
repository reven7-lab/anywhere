use std::fmt;
use std::time::{SystemTime, UNIX_EPOCH};

use russh::keys::ssh_key::{self, Algorithm, Certificate, EcdsaCurve, HashAlg, LineEnding, PrivateKey};
use serde::{Deserialize, Serialize};
use zeroize::Zeroizing;

use crate::error::SshError;

const TWO_HOURS_SECS: u64 = 2 * 3600;
const TWENTY_FOUR_HOURS_SECS: u64 = 24 * 3600;

/// Heap-allocated secret string that zeroes its memory on drop and redacts Debug output.
#[derive(Clone, PartialEq, Eq)]
pub struct SecretText(Zeroizing<String>);

impl SecretText {
    pub fn new(value: impl Into<String>) -> Self {
        Self(Zeroizing::new(value.into()))
    }

    pub fn expose(&self) -> &str {
        self.0.as_str()
    }

    pub fn is_empty(&self) -> bool {
        self.0.is_empty()
    }
}

impl From<String> for SecretText {
    fn from(value: String) -> Self {
        Self::new(value)
    }
}

impl From<&str> for SecretText {
    fn from(value: &str) -> Self {
        Self::new(value)
    }
}

impl fmt::Debug for SecretText {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("[REDACTED]")
    }
}

/// Supported algorithms for on-device SSH keypair generation.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum KeyAlgorithm {
    Ed25519,
    EcdsaP256,
}

/// Newly generated SSH keypair ready for encrypted storage and public key sharing.
#[derive(Debug, Clone)]
pub struct GeneratedKeyPair {
    pub algorithm: KeyAlgorithm,
    pub private_key_pem: SecretText,
    pub public_key_openssh: String,
    pub fingerprint_sha256: String,
    pub encrypted: bool,
}

impl GeneratedKeyPair {
    /// Builds a one-line shell command to append this public key to a remote `authorized_keys`.
    pub fn ssh_copy_id_command(&self, target: &str) -> String {
        let remote_script = format!(
            "mkdir -p ~/.ssh && chmod 700 ~/.ssh && printf '%s\\n' {} >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys",
            shell_single_quote(&self.public_key_openssh)
        );
        format!(
            "ssh {} {}",
            shell_single_quote(target),
            shell_single_quote(&remote_script)
        )
    }
}

/// Authentication material bound to a Jump Host or target Machine.
#[derive(Debug, Clone)]
pub enum SshCredential {
    PrivateKey {
        private_key_pem: SecretText,
        passphrase: Option<SecretText>,
    },
    Certificate {
        private_key_pem: SecretText,
        passphrase: Option<SecretText>,
        certificate_openssh: String,
    },
    /// A saved login password, offered before asking the user.
    Password {
        password: SecretText,
    },
    Interactive,
}

/// OpenSSH certificate subject kind.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CertificateKind {
    User,
    Host,
}

/// Lifecycle bucket used to render certificate expiry badges and block expired logins locally.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum CertValidityStatus {
    Valid,
    ExpiringSoon,
    Expired,
    NotYetValid,
}

/// Non-sensitive metadata extracted from an OpenSSH CA certificate (`*-cert.pub`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CertificateInfo {
    pub key_id: String,
    pub serial: u64,
    pub cert_type: CertificateKind,
    pub valid_principals: Vec<String>,
    pub valid_after: u64,
    pub valid_before: u64,
    pub ca_fingerprint_sha256: String,
    pub public_key_fingerprint_sha256: String,
    pub algorithm: String,
    pub validity_status: CertValidityStatus,
    pub remaining_seconds: Option<u64>,
}

/// Generates a new Ed25519 or ECDSA-P256 SSH keypair with optional passphrase encryption.
pub fn generate_keypair(
    algorithm: KeyAlgorithm,
    comment: &str,
    passphrase: Option<&str>,
) -> Result<GeneratedKeyPair, SshError> {
    let ssh_alg = match algorithm {
        KeyAlgorithm::Ed25519 => Algorithm::Ed25519,
        KeyAlgorithm::EcdsaP256 => Algorithm::Ecdsa {
            curve: EcdsaCurve::NistP256,
        },
    };
    let mut rng = russh::keys::key::safe_rng();
    let raw = PrivateKey::random(&mut rng, ssh_alg)
        .map_err(|e| SshError::InvalidCredential(format!("failed to generate keypair: {e}")))?;
    let mut key = PrivateKey::new(raw.key_data().clone(), comment)
        .map_err(|e| SshError::InvalidCredential(format!("failed to set key comment: {e}")))?;

    let public_key_openssh = key
        .public_key()
        .to_openssh()
        .map_err(|e| SshError::InvalidCredential(format!("failed to encode public key: {e}")))?;
    let fingerprint_sha256 = key.fingerprint(HashAlg::Sha256).to_string();

    let encrypted = match passphrase {
        Some(pass) if !pass.is_empty() => {
            key = key
                .encrypt(&mut rng, pass)
                .map_err(|e| SshError::InvalidCredential(format!("failed to encrypt key: {e}")))?;
            true
        }
        _ => false,
    };

    let pem = key
        .to_openssh(LineEnding::LF)
        .map_err(|e| SshError::InvalidCredential(format!("failed to encode private key: {e}")))?;

    Ok(GeneratedKeyPair {
        algorithm,
        private_key_pem: SecretText(pem),
        public_key_openssh,
        fingerprint_sha256,
        encrypted,
    })
}

/// Decodes an Ed25519, RSA, or ECDSA private key from OpenSSH/PEM text.
pub fn decode_private_key(pem: &str, passphrase: Option<&str>) -> Result<PrivateKey, SshError> {
    let pass = passphrase.filter(|p| !p.is_empty());
    russh::keys::decode_secret_key(pem, pass).map_err(|e| {
        SshError::InvalidCredential(format!("failed to decode private key: {e}"))
    })
}

/// Parses an OpenSSH certificate (`*-cert.pub`) and computes its validity status at `now_unix`.
pub fn inspect_certificate(
    cert_openssh: &str,
    now_unix: u64,
) -> Result<CertificateInfo, SshError> {
    let cert = parse_certificate(cert_openssh)?;
    Ok(certificate_info(&cert, now_unix))
}

/// Verifies that an OpenSSH certificate pairs with the supplied private key by comparing
/// SHA-256 public key fingerprints, returning the parsed certificate metadata.
pub fn verify_certificate_matches_key(
    cert_openssh: &str,
    private_key_pem: &str,
    passphrase: Option<&str>,
    now_unix: u64,
) -> Result<CertificateInfo, SshError> {
    let cert = parse_certificate(cert_openssh)?;
    let private_key = decode_private_key(private_key_pem, passphrase)?;
    let cert_fp = cert.public_key().fingerprint(HashAlg::Sha256).to_string();
    let key_fp = private_key.fingerprint(HashAlg::Sha256).to_string();
    if cert_fp != key_fp {
        return Err(SshError::CertificateKeyMismatch {
            cert_fingerprint: cert_fp,
            key_fingerprint: key_fp,
        });
    }
    Ok(certificate_info(&cert, now_unix))
}

pub(crate) fn parse_certificate(cert_openssh: &str) -> Result<Certificate, SshError> {
    Certificate::from_openssh(cert_openssh.trim()).map_err(|e| {
        SshError::InvalidCredential(format!("failed to parse OpenSSH certificate: {e}"))
    })
}

pub(crate) fn certificate_info(cert: &Certificate, now_unix: u64) -> CertificateInfo {
    let valid_after = cert.valid_after();
    let valid_before = cert.valid_before();
    let (validity_status, remaining_seconds) =
        classify_validity(valid_after, valid_before, now_unix);

    let cert_type = match cert.cert_type() {
        ssh_key::certificate::CertType::User => CertificateKind::User,
        ssh_key::certificate::CertType::Host => CertificateKind::Host,
    };

    CertificateInfo {
        key_id: cert.key_id().to_owned(),
        serial: cert.serial(),
        cert_type,
        valid_principals: cert.valid_principals().to_vec(),
        valid_after,
        valid_before,
        ca_fingerprint_sha256: cert.signature_key().fingerprint(HashAlg::Sha256).to_string(),
        public_key_fingerprint_sha256: cert.public_key().fingerprint(HashAlg::Sha256).to_string(),
        algorithm: cert.algorithm().to_certificate_type().to_owned(),
        validity_status,
        remaining_seconds,
    }
}

pub(crate) fn current_unix_secs() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0)
}

fn classify_validity(
    valid_after: u64,
    valid_before: u64,
    now_unix: u64,
) -> (CertValidityStatus, Option<u64>) {
    if now_unix < valid_after {
        return (CertValidityStatus::NotYetValid, None);
    }
    if now_unix >= valid_before {
        return (CertValidityStatus::Expired, Some(0));
    }
    if valid_before == u64::MAX {
        return (CertValidityStatus::Valid, None);
    }
    let remaining = valid_before - now_unix;
    let lifetime = valid_before.saturating_sub(valid_after);
    let expiring_soon = if lifetime > TWENTY_FOUR_HOURS_SECS {
        remaining < TWENTY_FOUR_HOURS_SECS
    } else {
        remaining < TWO_HOURS_SECS || remaining.saturating_mul(5) <= lifetime
    };
    let status = if expiring_soon {
        CertValidityStatus::ExpiringSoon
    } else {
        CertValidityStatus::Valid
    };
    (status, Some(remaining))
}

pub(crate) fn shell_single_quote(s: &str) -> String {
    if !s.is_empty()
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"_@%+=:,./-".contains(&b))
    {
        return s.to_owned();
    }
    format!("'{}'", s.replace('\'', "'\\''"))
}

//! App-scoped embedded EasyTier runtime (`no-tun`, zero listening ports).
//!
//! Each EasyTier network runs strictly inside this process via `easytier-core`'s
//! in-memory `DataPlaneTcpStream` (`OverlayOnly`), without creating an OS TUN
//! interface, requesting Android `VpnService`, or opening loopback SOCKS5/RPC ports.

use std::collections::HashMap;
use std::future::Future;
use std::net::{IpAddr, SocketAddr};
use std::pin::Pin;
use std::sync::Arc;
use std::time::{Duration, Instant};

use anywhere_ssh::{BoxAsyncStream, HopKind, SecretText, SshError, StreamDialer};
use easytier::instance::factory::{NativeCoreInstance, create_native_instance};
use easytier_core::config::toml::{ConfigLoader as _, NetworkIdentity, PeerConfig, TomlConfig};
use easytier_core::gateway::DataPlaneErrorKind;
use easytier_core::instance::CoreInstanceState;
use sha2::{Digest, Sha256};
use tokio::sync::Mutex as AsyncMutex;
use url::Url;

use crate::error::CoreError;
use crate::store::{EasyTierNetworkRecord, LocalStore};

pub const ALLOWED_ENCRYPTION_ALGORITHMS: &[&str] = &["aes-gcm", "aes-256-gcm", "chacha20"];
pub const ALLOWED_PEER_SCHEMES: &[&str] = &["tcp", "udp", "ws", "wss"];
pub const ANONYMOUS_HOSTNAME: &str = "anywhere-mobile";
const DEFAULT_CONNECT_CONVERGENCE_TIMEOUT: Duration = Duration::from_secs(20);
const RETRY_INTERVAL: Duration = Duration::from_millis(150);

/// Validates an [`EasyTierNetworkRecord`] against security and syntax invariants.
pub fn validate_easytier_network(record: &EasyTierNetworkRecord) -> Result<(), CoreError> {
    if record.id.trim().is_empty() {
        return Err(CoreError::InvalidConfig(
            "EasyTier network id cannot be empty".to_owned(),
        ));
    }
    if record.name.trim().is_empty() {
        return Err(CoreError::InvalidConfig(
            "EasyTier display name cannot be empty".to_owned(),
        ));
    }
    if record.network_name.trim().is_empty() {
        return Err(CoreError::InvalidConfig(
            "EasyTier network name cannot be empty".to_owned(),
        ));
    }
    let algo = record.encryption_algorithm.trim().to_ascii_lowercase();
    if !ALLOWED_ENCRYPTION_ALGORITHMS.contains(&algo.as_str()) {
        return Err(CoreError::InvalidConfig(format!(
            "unsupported EasyTier encryption algorithm '{}'; allowed: {}",
            record.encryption_algorithm,
            ALLOWED_ENCRYPTION_ALGORITHMS.join(", ")
        )));
    }
    if record.peers.is_empty() {
        return Err(CoreError::InvalidConfig(
            "EasyTier network requires at least one peer URL".to_owned(),
        ));
    }
    for raw in &record.peers {
        parse_peer_url(raw)?;
    }
    if let Some(raw_ip) = record.ipv4.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        parse_ipv4_inet(raw_ip)?;
    }
    for raw_stun in &record.stun_servers {
        validate_stun_server(raw_stun)?;
    }
    Ok(())
}

pub(crate) type EasyTierDialTarget = (EasyTierNetworkRecord, Option<SecretText>);

/// Loads, validates, and checks secret availability for an EasyTier network referenced by a profile.
/// Returns both the domain [`CoreError`] and the matching [`SshError`] classification on failure.
pub(crate) fn prepare_easytier_for_dial(
    store: &LocalStore,
    network_id: Option<&str>,
    raw_secret: Option<&SecretText>,
) -> Result<Option<EasyTierDialTarget>, Box<(CoreError, SshError)>> {
    let Some(net_id) = network_id else {
        return Ok(None);
    };
    let record = match store.get_easytier_network(net_id) {
        Ok(Some(rec)) => rec,
        Ok(None) => {
            let err = CoreError::InvalidConfig(format!("easytier network `{net_id}` not found"));
            let ssh = SshError::Channel {
                message: err.to_string(),
            };
            return Err(Box::new((err, ssh)));
        }
        Err(err) => {
            let ssh = SshError::Channel {
                message: err.to_string(),
            };
            return Err(Box::new((err, ssh)));
        }
    };
    if let Err(err) = validate_easytier_network(&record) {
        let ssh = SshError::Channel {
            message: err.to_string(),
        };
        return Err(Box::new((err, ssh)));
    }
    let has_expected_secret = record
        .secret_slot_id
        .as_deref()
        .is_some_and(|s| !s.trim().is_empty());
    let has_supplied_secret = raw_secret.is_some_and(|s| !s.expose().is_empty());
    if has_expected_secret && !has_supplied_secret {
        let msg = format!(
            "EasyTier network '{}' requires its saved Vault secret before dialing",
            record.name
        );
        let ssh = SshError::Auth {
            hop: HopKind::Target,
            message: msg.clone(),
        };
        return Err(Box::new((CoreError::InvalidConfig(msg), ssh)));
    }
    Ok(Some((record, raw_secret.cloned())))
}

fn validate_stun_server(raw: &str) -> Result<String, CoreError> {
    let trimmed = raw.trim();
    if trimmed.is_empty() {
        return Err(CoreError::InvalidConfig(
            "EasyTier STUN server entry cannot be empty".to_owned(),
        ));
    }
    if trimmed.chars().any(|c| c.is_whitespace() || c.is_control()) {
        return Err(CoreError::InvalidConfig(format!(
            "invalid EasyTier STUN server '{trimmed}': whitespace/control characters not allowed"
        )));
    }
    if trimmed.contains("://")
        || trimmed.contains('/')
        || trimmed.to_ascii_lowercase().starts_with("txt:")
    {
        return Err(CoreError::InvalidConfig(format!(
            "unsupported EasyTier STUN server '{trimmed}': use host or host:port (txt:, paths, and URL schemes are disallowed)"
        )));
    }
    if let Ok(sock) = trimmed.parse::<SocketAddr>() {
        if sock.port() == 0 {
            return Err(CoreError::InvalidConfig(format!(
                "invalid EasyTier STUN server '{trimmed}': port must be 1..=65535"
            )));
        }
        return Ok(trimmed.to_owned());
    }
    if trimmed.parse::<IpAddr>().is_ok() {
        return Ok(trimmed.to_owned());
    }
    if trimmed.starts_with('[') {
        let inner = trimmed
            .strip_prefix('[')
            .and_then(|s| s.strip_suffix(']'))
            .unwrap_or_default();
        if inner.parse::<std::net::Ipv6Addr>().is_ok() {
            return Ok(trimmed.to_owned());
        }
        return Err(CoreError::InvalidConfig(format!(
            "invalid EasyTier STUN server '{trimmed}': invalid IPv6 literal"
        )));
    }
    if let Some((host, port_str)) = trimmed.rsplit_once(':') {
        if host.is_empty() || host.contains(':') {
            return Err(CoreError::InvalidConfig(format!(
                "invalid EasyTier STUN server '{trimmed}': invalid host"
            )));
        }
        let port: u16 = port_str.parse().map_err(|_| {
            CoreError::InvalidConfig(format!(
                "invalid EasyTier STUN server '{trimmed}': invalid port"
            ))
        })?;
        if port == 0 {
            return Err(CoreError::InvalidConfig(format!(
                "invalid EasyTier STUN server '{trimmed}': port must be 1..=65535"
            )));
        }
    }
    Ok(trimmed.to_owned())
}

fn parse_peer_url(raw: &str) -> Result<Url, CoreError> {
    let trimmed = raw.trim();
    let parsed = Url::parse(trimmed).map_err(|e| {
        CoreError::InvalidConfig(format!("invalid EasyTier peer URL '{trimmed}': {e}"))
    })?;
    let scheme = parsed.scheme().to_ascii_lowercase();
    if !ALLOWED_PEER_SCHEMES.contains(&scheme.as_str()) {
        return Err(CoreError::InvalidConfig(format!(
            "unsupported EasyTier peer scheme '{scheme}' in '{trimmed}'; allowed: {}",
            ALLOWED_PEER_SCHEMES.join(", ")
        )));
    }
    if parsed.host_str().is_none_or(|h| h.trim().is_empty()) {
        return Err(CoreError::InvalidConfig(format!(
            "EasyTier peer URL '{trimmed}' must include a host"
        )));
    }
    if !parsed.username().is_empty() || parsed.password().is_some() {
        return Err(CoreError::InvalidConfig(format!(
            "EasyTier peer URL '{trimmed}' must not contain userinfo"
        )));
    }
    if parsed.fragment().is_some() {
        return Err(CoreError::InvalidConfig(format!(
            "EasyTier peer URL '{trimmed}' must not contain a #fragment"
        )));
    }
    match parsed.port_or_known_default() {
        Some(0) | None => {
            return Err(CoreError::InvalidConfig(format!(
                "EasyTier peer URL '{trimmed}' must include a valid port (1..=65535)"
            )));
        }
        Some(_) => {}
    }
    Ok(parsed)
}

fn parse_ipv4_inet(raw: &str) -> Result<cidr::Ipv4Inet, CoreError> {
    if raw.contains('/') {
        raw.parse::<cidr::Ipv4Inet>().map_err(|e| {
            CoreError::InvalidConfig(format!("invalid EasyTier IPv4 CIDR '{raw}': {e}"))
        })
    } else {
        let ip: std::net::Ipv4Addr = raw.parse().map_err(|e| {
            CoreError::InvalidConfig(format!("invalid EasyTier IPv4 address '{raw}': {e}"))
        })?;
        cidr::Ipv4Inet::new(ip, 24).map_err(|e| {
            CoreError::InvalidConfig(format!("invalid EasyTier IPv4 address '{raw}': {e}"))
        })
    }
}

/// Builds a strictly isolated, no-TUN, zero-listener EasyTier [`TomlConfig`].
pub fn build_hardened_toml_config(
    record: &EasyTierNetworkRecord,
    network_secret: Option<&str>,
) -> Result<TomlConfig, CoreError> {
    validate_easytier_network(record)?;

    let cfg = TomlConfig::default();
    cfg.set_inst_name(format!("anywhere-{}", record.id));
    // Never leak the device's real OS hostname to EasyTier relays or peers.
    cfg.set_hostname(Some(ANONYMOUS_HOSTNAME.to_owned()));

    let secret = network_secret.unwrap_or_default().to_owned();
    let has_secret = !secret.is_empty();
    cfg.set_network_identity(NetworkIdentity::new(
        record.network_name.trim().to_owned(),
        secret,
    ));

    let peers: Vec<PeerConfig> = record
        .peers
        .iter()
        .map(|raw| {
            let uri = parse_peer_url(raw)?;
            Ok(PeerConfig {
                uri,
                peer_public_key: None,
            })
        })
        .collect::<Result<Vec<_>, CoreError>>()?;
    cfg.set_peers(peers);

    // Strictly zero OS listeners, zero SOCKS5 proxy ports, zero port forwards.
    cfg.set_listeners(Vec::new());
    cfg.set_socks5_portal(None);
    cfg.set_port_forwards(Vec::new());

    // Never fall back to EasyTier's built-in STUN defaults (e.g. stun.easytier.cn).
    // Relay-only mode forces all STUN lists empty; P2P mode only uses explicit user STUN servers.
    let udp_stuns = if record.disable_p2p {
        Vec::new()
    } else {
        record
            .stun_servers
            .iter()
            .map(|s| validate_stun_server(s))
            .collect::<Result<Vec<_>, _>>()?
    };
    cfg.set_stun_servers(Some(udp_stuns));
    cfg.set_tcp_stun_servers(Some(Vec::new()));
    cfg.set_stun_servers_v6(Some(Vec::new()));

    if let Some(raw_ip) = record.ipv4.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
        cfg.set_ipv4(Some(parse_ipv4_inet(raw_ip)?));
        cfg.set_dhcp(false);
    } else {
        cfg.set_ipv4(None);
        cfg.set_dhcp(true);
    }

    let mut flags = cfg.get_flags();
    flags.no_tun = true;
    flags.enable_encryption = true;
    flags.encryption_algorithm = record.encryption_algorithm.trim().to_ascii_lowercase();
    flags.private_mode = has_secret;
    flags.relay_network_whitelist = String::new();
    flags.disable_relay_data = true;
    flags.enable_exit_node = false;
    flags.accept_dns = false;
    flags.disable_upnp = true;
    flags.disable_p2p = record.disable_p2p;
    flags.disable_udp_hole_punching = record.disable_p2p;
    flags.disable_tcp_hole_punching = record.disable_p2p;
    flags.disable_sym_hole_punching = record.disable_p2p;
    flags.enable_kcp_proxy = false;
    flags.enable_quic_proxy = false;
    flags.bind_device = false;
    flags.multi_thread = false;
    cfg.set_flags(flags);

    Ok(cfg)
}

fn config_fingerprint(record: &EasyTierNetworkRecord, network_secret: Option<&str>) -> String {
    let mut hasher = Sha256::new();
    hasher.update(record.id.as_bytes());
    hasher.update(b"\0");
    hasher.update(record.network_name.trim().as_bytes());
    hasher.update(b"\0");
    hasher.update(network_secret.unwrap_or_default().as_bytes());
    hasher.update(b"\0");
    for peer in &record.peers {
        hasher.update(peer.trim().as_bytes());
        hasher.update(b"\x1f");
    }
    hasher.update(b"\0");
    hasher.update(record.ipv4.as_deref().unwrap_or_default().trim().as_bytes());
    hasher.update(b"\0");
    hasher.update(
        record
            .encryption_algorithm
            .trim()
            .to_ascii_lowercase()
            .as_bytes(),
    );
    hasher.update(b"\0");
    hasher.update([u8::from(record.disable_p2p)]);
    hasher.update(b"\0");
    for stun in &record.stun_servers {
        hasher.update(stun.trim().as_bytes());
        hasher.update(b"\x1f");
    }
    let digest = hasher.finalize();
    let mut out = String::with_capacity(digest.len() * 2);
    for b in digest {
        use std::fmt::Write as _;
        let _ = write!(&mut out, "{b:02x}");
    }
    out
}

struct PooledEasyTier {
    fingerprint: String,
    instance: Arc<NativeCoreInstance>,
}

/// Manages lazily started, process-isolated EasyTier instances keyed by network id.
#[derive(Default)]
pub struct EasyTierPool {
    instances: AsyncMutex<HashMap<String, PooledEasyTier>>,
}

impl EasyTierPool {
    pub fn new() -> Self {
        Self::default()
    }

    /// Acquires or starts the EasyTier instance matching `record` and `network_secret`.
    pub async fn acquire(
        &self,
        record: &EasyTierNetworkRecord,
        network_secret: Option<&str>,
    ) -> Result<Arc<NativeCoreInstance>, CoreError> {
        let fp = config_fingerprint(record, network_secret);
        let mut guard = self.instances.lock().await;
        if let Some(existing) = guard.get(&record.id)
            && existing.fingerprint == fp
            && existing.instance.state() == CoreInstanceState::Running
        {
            return Ok(Arc::clone(&existing.instance));
        }

        if let Some(old) = guard.remove(&record.id) {
            old.instance.stop().await;
        }

        let cfg = build_hardened_toml_config(record, network_secret)?;
        let instance = create_native_instance(cfg).map_err(|e| {
            CoreError::InvalidConfig(format!("failed to create EasyTier instance: {e}"))
        })?;
        instance.start().await.map_err(|e| {
            CoreError::InvalidConfig(format!("failed to start EasyTier instance: {e}"))
        })?;

        guard.insert(
            record.id.clone(),
            PooledEasyTier {
                fingerprint: fp,
                instance: Arc::clone(&instance),
            },
        );
        Ok(instance)
    }

    /// Opens an in-process overlay TCP stream through EasyTier's smoltcp data plane.
    pub async fn dial_tcp(
        &self,
        record: &EasyTierNetworkRecord,
        network_secret: Option<&str>,
        host: &str,
        port: u16,
        timeout: Duration,
    ) -> Result<BoxAsyncStream, SshError> {
        let ip: IpAddr = host.trim().parse().map_err(|_| SshError::Dns {
            host: host.to_owned(),
            message: "EasyTier target host must be a virtual IPv4 address (e.g. 10.144.144.1)"
                .to_owned(),
        })?;
        if !ip.is_ipv4() {
            return Err(SshError::Dns {
                host: host.to_owned(),
                message: "EasyTier in-app data plane requires an IPv4 address".to_owned(),
            });
        }
        let dst = SocketAddr::new(ip, port);

        let instance = self
            .acquire(record, network_secret)
            .await
            .map_err(|e| SshError::Tcp {
                host: host.to_owned(),
                port,
                message: format!("EasyTier startup failed: {e}"),
            })?;

        // Give initial peer/DHCP/OSPF convergence at least DEFAULT_CONNECT_CONVERGENCE_TIMEOUT.
        let budget = timeout.max(DEFAULT_CONNECT_CONVERGENCE_TIMEOUT);
        let deadline = Instant::now() + budget;
        let mut last_err = String::from("EasyTier overlay route not ready");

        loop {
            let Some(remaining) = deadline.checked_duration_since(Instant::now()) else {
                return Err(SshError::Tcp {
                    host: host.to_owned(),
                    port,
                    message: format!("EasyTier connect timed out: {last_err}"),
                });
            };
            if remaining.is_zero() {
                return Err(SshError::Tcp {
                    host: host.to_owned(),
                    port,
                    message: format!("EasyTier connect timed out: {last_err}"),
                });
            }

            let attempt_timeout = remaining.min(Duration::from_secs(5));
            match instance.data_plane_tcp_connect(dst, attempt_timeout).await {
                Ok(stream) => return Ok(Box::new(stream)),
                Err(err) => {
                    last_err = err.to_string();
                    let retryable = matches!(
                        err.kind(),
                        DataPlaneErrorKind::NoOverlayRoute
                            | DataPlaneErrorKind::PathNotReady
                            | DataPlaneErrorKind::NetworkChanged
                            | DataPlaneErrorKind::DeadlineExceeded
                    );
                    if !retryable {
                        return Err(SshError::Tcp {
                            host: host.to_owned(),
                            port,
                            message: format!("EasyTier connect failed: {last_err}"),
                        });
                    }
                    let sleep_for = RETRY_INTERVAL.min(
                        deadline
                            .checked_duration_since(Instant::now())
                            .unwrap_or(Duration::ZERO),
                    );
                    if sleep_for.is_zero() {
                        return Err(SshError::Tcp {
                            host: host.to_owned(),
                            port,
                            message: format!("EasyTier connect timed out: {last_err}"),
                        });
                    }
                    tokio::time::sleep(sleep_for).await;
                }
            }
        }
    }

    /// Stops and removes a single pooled EasyTier instance if running.
    pub async fn stop_network(&self, network_id: &str) {
        let removed = self.instances.lock().await.remove(network_id);
        if let Some(entry) = removed {
            entry.instance.stop().await;
        }
    }

    /// Stops and drops every pooled EasyTier instance (e.g. on background suspend).
    pub async fn stop_all(&self) {
        let entries: Vec<PooledEasyTier> = {
            let mut guard = self.instances.lock().await;
            guard.drain().map(|(_, v)| v).collect()
        };
        for entry in entries {
            entry.instance.stop().await;
        }
    }

    pub async fn active_count(&self) -> usize {
        self.instances.lock().await.len()
    }
}

/// [`StreamDialer`] implementation routing SSH hops through a pooled EasyTier network.
pub struct EasyTierStreamDialer {
    pool: Arc<EasyTierPool>,
    record: EasyTierNetworkRecord,
    secret: Option<SecretText>,
    cache_key: String,
}

impl EasyTierStreamDialer {
    pub fn new(
        pool: Arc<EasyTierPool>,
        record: EasyTierNetworkRecord,
        secret: Option<SecretText>,
    ) -> Self {
        let fp = config_fingerprint(&record, secret.as_ref().map(SecretText::expose));
        let cache_key = format!("easytier:{}:{fp}", record.id);
        Self {
            pool,
            record,
            secret,
            cache_key,
        }
    }
}

impl StreamDialer for EasyTierStreamDialer {
    fn cache_key(&self) -> String {
        self.cache_key.clone()
    }

    fn dial<'a>(
        &'a self,
        host: &'a str,
        port: u16,
        timeout: Duration,
    ) -> Pin<Box<dyn Future<Output = Result<BoxAsyncStream, SshError>> + Send + 'a>> {
        Box::pin(async move {
            self.pool
                .dial_tcp(
                    &self.record,
                    self.secret.as_ref().map(SecretText::expose),
                    host,
                    port,
                    timeout,
                )
                .await
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use tokio::io::{AsyncReadExt, AsyncWriteExt};

    fn sample_record() -> EasyTierNetworkRecord {
        EasyTierNetworkRecord {
            id: "et-home".to_owned(),
            name: "Home Lab".to_owned(),
            network_name: "my-private-mesh".to_owned(),
            secret_slot_id: Some("et:et-home".to_owned()),
            peers: vec!["tcp://127.0.0.1:11010".to_owned()],
            ipv4: None,
            encryption_algorithm: "aes-gcm".to_owned(),
            disable_p2p: false,
            stun_servers: Vec::new(),
            created_ms: 1,
            updated_ms: 1,
        }
    }

    #[test]
    fn validates_and_hardens_easytier_config() {
        let mut rec = sample_record();

        // Reject weak XOR cipher.
        rec.encryption_algorithm = "xor".to_owned();
        assert!(validate_easytier_network(&rec).is_err());

        // Reject disallowed peer URL scheme, fragment, userinfo, and port 0.
        rec.encryption_algorithm = "chacha20".to_owned();
        rec.peers = vec!["http://example.com:80".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());
        rec.peers = vec!["wss://relay.example.com:443/#crash".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());
        rec.peers = vec!["tcp://user:pass@relay.example.com:11010".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());
        rec.peers = vec!["tcp://relay.example.com:0".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());

        // Reject invalid CIDR.
        rec.peers = vec!["wss://relay.example.com:443".to_owned()];
        rec.ipv4 = Some("not-an-ip".to_owned());
        assert!(validate_easytier_network(&rec).is_err());

        // Reject dynamic txt: STUN indirection and URL schemes in STUN entries.
        rec.ipv4 = Some("10.144.144.10/24".to_owned());
        rec.stun_servers = vec!["txt:stun.easytier.cn".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());
        rec.stun_servers = vec!["stun://stun.example.com:3478".to_owned()];
        assert!(validate_easytier_network(&rec).is_err());

        // Valid config enforces anonymous hostname, zero-TUN, zero-listeners, empty STUN by default.
        rec.stun_servers = Vec::new();
        rec.disable_p2p = false;
        let cfg_default = build_hardened_toml_config(&rec, Some("strong-passphrase-123")).unwrap();
        assert_eq!(cfg_default.get_hostname(), ANONYMOUS_HOSTNAME);
        assert_eq!(cfg_default.get_stun_servers(), Some(Vec::new()));
        assert_eq!(cfg_default.get_tcp_stun_servers(), Some(Vec::new()));
        assert_eq!(cfg_default.get_stun_servers_v6(), Some(Vec::new()));

        // Custom STUN applies in P2P mode, and is forced empty in relay-only (disable_p2p) mode.
        rec.stun_servers = vec!["stun.example.com:3478".to_owned()];
        let cfg_custom = build_hardened_toml_config(&rec, Some("strong-passphrase-123")).unwrap();
        assert_eq!(
            cfg_custom.get_stun_servers(),
            Some(vec!["stun.example.com:3478".to_owned()])
        );
        assert_eq!(cfg_custom.get_tcp_stun_servers(), Some(Vec::new()));
        assert_eq!(cfg_custom.get_stun_servers_v6(), Some(Vec::new()));

        rec.disable_p2p = true;
        let cfg = build_hardened_toml_config(&rec, Some("strong-passphrase-123")).unwrap();
        assert_eq!(cfg.get_hostname(), ANONYMOUS_HOSTNAME);
        assert_eq!(cfg.get_stun_servers(), Some(Vec::new()));
        assert_eq!(cfg.get_tcp_stun_servers(), Some(Vec::new()));
        assert_eq!(cfg.get_stun_servers_v6(), Some(Vec::new()));
        assert!(cfg.get_listeners().unwrap_or_default().is_empty());
        assert!(cfg.get_socks5_portal().is_none());
        assert!(cfg.get_port_forwards().is_empty());
        assert!(!cfg.get_dhcp());
        assert_eq!(cfg.get_ipv4().unwrap().to_string(), "10.144.144.10/24");

        let flags = cfg.get_flags();
        assert!(flags.no_tun);
        assert!(flags.enable_encryption);
        assert_eq!(flags.encryption_algorithm, "chacha20");
        assert!(flags.private_mode);
        assert_eq!(flags.relay_network_whitelist, "");
        assert!(flags.disable_relay_data);
        assert!(!flags.enable_exit_node);
        assert!(!flags.accept_dns);
        assert!(flags.disable_upnp);
        assert!(flags.disable_p2p);
        assert!(flags.disable_udp_hole_punching);
    }

    #[tokio::test]
    async fn dials_encrypted_in_process_stream_across_two_easytier_nodes_without_tun_or_socks() {
        // Reserve a free loopback port for the server peer listener.
        let probe = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let peer_port = probe.local_addr().unwrap().port();
        drop(probe);

        // Node A: overlay server with static virtual IP 10.144.144.1/24 listening on loopback TCP.
        let server_cfg = TomlConfig::default();
        server_cfg.set_inst_name("test-et-server".to_owned());
        server_cfg.set_network_identity(NetworkIdentity::new(
            "anywhere-it-mesh".to_owned(),
            "super-secret-mesh-key-42".to_owned(),
        ));
        server_cfg.set_ipv4(Some("10.144.144.1/24".parse().unwrap()));
        server_cfg.set_dhcp(false);
        server_cfg.set_listeners(vec![
            Url::parse(&format!("tcp://127.0.0.1:{peer_port}")).unwrap(),
        ]);
        let mut server_flags = server_cfg.get_flags();
        server_flags.no_tun = true;
        server_flags.enable_encryption = true;
        server_flags.encryption_algorithm = "aes-gcm".to_owned();
        server_flags.private_mode = true;
        server_flags.disable_p2p = true;
        server_flags.disable_udp_hole_punching = true;
        server_flags.disable_tcp_hole_punching = true;
        server_flags.disable_upnp = true;
        server_flags.bind_device = false;
        server_flags.multi_thread = false;
        server_cfg.set_flags(server_flags);

        let server = create_native_instance(server_cfg).unwrap();
        server.start().await.unwrap();

        let mut overlay_listener = server
            .data_plane_tcp_bind(2222, Duration::from_secs(10))
            .await
            .unwrap();
        let echo_task = tokio::spawn(async move {
            let (mut sock, _) = overlay_listener.accept().await.unwrap();
            let mut buf = [0u8; 5];
            sock.read_exact(&mut buf).await.unwrap();
            assert_eq!(&buf, b"hello");
            sock.write_all(b"world").await.unwrap();
            sock.flush().await.unwrap();
        });

        // Node B: EasyTierPool hardened client (zero listeners, zero TUN, static 10.144.144.2/24).
        let pool = EasyTierPool::new();
        let client_rec = EasyTierNetworkRecord {
            id: "et-it".to_owned(),
            name: "Integration".to_owned(),
            network_name: "anywhere-it-mesh".to_owned(),
            secret_slot_id: None,
            peers: vec![format!("tcp://127.0.0.1:{peer_port}")],
            ipv4: Some("10.144.144.2/24".to_owned()),
            encryption_algorithm: "aes-gcm".to_owned(),
            disable_p2p: true,
            stun_servers: Vec::new(),
            created_ms: 1,
            updated_ms: 1,
        };

        let mut stream = pool
            .dial_tcp(
                &client_rec,
                Some("super-secret-mesh-key-42"),
                "10.144.144.1",
                2222,
                Duration::from_secs(15),
            )
            .await
            .expect("EasyTier data-plane TCP connect succeeds");

        stream.write_all(b"hello").await.unwrap();
        stream.flush().await.unwrap();
        let mut reply = [0u8; 5];
        stream.read_exact(&mut reply).await.unwrap();
        assert_eq!(&reply, b"world");
        echo_task.await.unwrap();
        drop(stream);

        assert_eq!(pool.active_count().await, 1);
        pool.stop_all().await;
        assert_eq!(pool.active_count().await, 0);
        server.stop().await;
    }
}

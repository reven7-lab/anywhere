//! Minimal config schema stub for VPN portal (runtime disabled in trimmed build).

use cidr::Ipv4Inet;
use serde::{Deserialize, Serialize};

pub const MAX_VPN_PORTAL_CLIENTS: usize = 64;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PortalClientConfig {
    pub name: String,
    pub virtual_ip: Ipv4Inet,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub groups: Vec<String>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct PortalRuntimeConfig {
    pub clients: Vec<PortalClientConfig>,
}

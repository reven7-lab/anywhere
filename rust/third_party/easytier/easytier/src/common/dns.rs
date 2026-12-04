use std::net::{IpAddr, SocketAddr, ToSocketAddrs as _};

use anyhow::Context;
use async_trait::async_trait;
use easytier_core::host::dns::{DnsQuery, DnsRecordResolver, DnsResolver, DnsSrvRecord};
use easytier_core::socket::SocketContext;
use tokio::net::lookup_host;

use super::error::Error;
use super::netns::NetNS;

#[derive(Clone, Debug, PartialEq, Eq, Hash)]
struct RuntimeDnsIoContext {
    netns: Option<String>,
    socket_mark: Option<u32>,
}

impl RuntimeDnsIoContext {
    fn from_socket_context(context: &SocketContext) -> Self {
        Self {
            netns: context
                .netns
                .as_ref()
                .map(|namespace| namespace.token().to_owned()),
            socket_mark: context.socket_mark,
        }
    }

    fn netns(&self) -> NetNS {
        NetNS::new(self.netns.clone())
    }
}

#[derive(Debug, Default)]
pub(crate) struct RuntimeDnsResolver;

impl RuntimeDnsResolver {
    pub(crate) fn new() -> Self {
        Self
    }
}

#[async_trait]
impl DnsResolver for RuntimeDnsResolver {
    async fn resolve(&self, query: DnsQuery) -> anyhow::Result<Vec<IpAddr>> {
        let context = RuntimeDnsIoContext::from_socket_context(&query.context);
        if context.socket_mark.is_some()
            || crate::socket_protector::native_socket_protection_available()
        {
            anyhow::bail!("socket-marked or VPN-protected DNS requires DNS resolver support");
        }
        if context.netns.is_none() {
            return Ok(resolve_ips(&query.host).await?);
        }
        let host = query.host;
        let netns = context.netns();
        tokio::task::spawn_blocking(move || {
            netns.run(|| {
                (host.as_str(), 0)
                    .to_socket_addrs()
                    .map(|addrs| addrs.map(|addr| addr.ip()).collect())
            })
        })
        .await
        .context("contextual system DNS task failed")?
        .map_err(Into::into)
    }
}

#[async_trait]
impl DnsRecordResolver for RuntimeDnsResolver {
    async fn resolve_txt(&self, _query: DnsQuery) -> anyhow::Result<String> {
        anyhow::bail!("this build does not include TXT DNS resolution")
    }

    async fn resolve_srv(&self, _query: DnsQuery) -> anyhow::Result<Vec<DnsSrvRecord>> {
        anyhow::bail!("this build does not include SRV DNS resolution")
    }
}

pub async fn socket_addrs(
    url: &url::Url,
    default_port_number: impl Fn() -> Option<u16>,
) -> Result<Vec<SocketAddr>, Error> {
    let host = url.host().ok_or(Error::InvalidUrl(url.to_string()))?;
    let port = url
        .port()
        .or_else(default_port_number)
        .ok_or(Error::InvalidUrl(url.to_string()))?;

    match host {
        url::Host::Ipv4(ip) => return Ok(vec![SocketAddr::new(IpAddr::V4(ip), port)]),
        url::Host::Ipv6(ip) => return Ok(vec![SocketAddr::new(IpAddr::V6(ip), port)]),
        _ => {}
    }

    let socket_addr = format!("{host}:{port}");
    let addrs: Vec<SocketAddr> = lookup_host(socket_addr).await?.collect();
    tracing::debug!(?addrs, "system dns lookup done");
    Ok(addrs)
}

async fn resolve_ips(host: &str) -> Result<Vec<IpAddr>, Error> {
    Ok(lookup_host((host, 0))
        .await?
        .map(|addr| addr.ip())
        .collect())
}

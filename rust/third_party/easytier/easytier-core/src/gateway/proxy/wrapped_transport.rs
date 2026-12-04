//! Minimal stub for wrapped transports (KCP/QUIC proxy disabled in trimmed client build).

use std::net::SocketAddr;

use super::traits::TcpProxyStream;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WrappedTransportKind {
    Kcp,
    Quic,
}

pub struct WrappedTransportProxyModule;

impl WrappedTransportProxyModule {
    pub(crate) async fn source_connect_ready(&self, _kind: WrappedTransportKind) -> bool {
        false
    }

    pub(crate) async fn connect_source(
        &self,
        _kind: WrappedTransportKind,
        _source_addr: SocketAddr,
        _dst_addr: SocketAddr,
    ) -> anyhow::Result<Box<dyn TcpProxyStream>> {
        anyhow::bail!("wrapped transport proxy is disabled in this trimmed build")
    }
}

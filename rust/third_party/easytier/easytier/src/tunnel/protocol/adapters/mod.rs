use std::sync::Arc;

use easytier_core::connectivity::protocol::{ClientProtocolUpgrader, ServerProtocolUpgrader};

use crate::{common::global_ctx::ArcGlobalCtx, socket::tcp::RuntimeTcpSocket};

#[cfg(feature = "websocket")]
mod websocket;

pub(super) type ClientAdapter = Arc<dyn ClientProtocolUpgrader<RuntimeTcpSocket>>;
pub(super) type ServerAdapter = Arc<dyn ServerProtocolUpgrader<RuntimeTcpSocket>>;

pub(super) fn client_adapters(global_ctx: &ArcGlobalCtx) -> Vec<ClientAdapter> {
    let _ = global_ctx;
    [
        #[cfg(feature = "websocket")]
        websocket::client_adapter(global_ctx),
    ]
    .into_iter()
    .collect()
}

pub(super) fn server_adapters(global_ctx: &ArcGlobalCtx) -> Vec<ServerAdapter> {
    let _ = global_ctx;
    [
        #[cfg(feature = "websocket")]
        websocket::server_adapter(global_ctx),
    ]
    .into_iter()
    .collect()
}

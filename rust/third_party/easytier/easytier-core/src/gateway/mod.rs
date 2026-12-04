//! Packet-plane features: the gateway dataplane and instance-level network services.

#[cfg(feature = "proxy-smoltcp-stack")]
mod dataplane;
pub mod dhcp;
pub mod proxy;
#[cfg(feature = "proxy-smoltcp-stack")]
mod smoltcp;
#[cfg(feature = "proxy-packet")]
pub mod udp_broadcast;
pub mod vpn_portal;

#[cfg(feature = "proxy-smoltcp-stack")]
pub(crate) use dataplane::DataPlaneRuntime;
#[cfg(feature = "proxy-smoltcp-stack")]
pub use dataplane::{
    DataPlaneCompletionDescriptor, DataPlaneCompletionStatus, DataPlaneError, DataPlaneErrorKind,
    DataPlaneOperationId, DataPlaneOperationKind, DataPlaneOperationOutcome,
    DataPlaneOperationResult, DataPlaneResourceId, DataPlaneSession, DataPlaneSessionLimits,
    DataPlaneTcpListener, DataPlaneTcpStream, DataPlaneUdpSocket,
};

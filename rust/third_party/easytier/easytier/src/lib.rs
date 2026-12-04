#![allow(unexpected_cfgs)]

mod host_runtime;
pub mod instance;

pub mod common;
pub mod proto;
pub(crate) mod socket;
pub mod socket_protector;
pub mod tunnel;
pub mod utils;

pub const VERSION: &str = common::constants::EASYTIER_VERSION;

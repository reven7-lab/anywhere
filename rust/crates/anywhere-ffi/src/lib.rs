//! Thin FFI boundary exposing core commands, SSH dial driver, and streams to Flutter.

pub mod api;
pub mod engine;
#[allow(clippy::all, unused_imports, dead_code)]
mod frb_generated;
pub mod ssh_driver;
pub mod types;

pub fn vt_library_version() -> &'static str {
    anywhere_core::vt_library_version()
}

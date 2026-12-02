//! Thin FFI boundary translating `flutter_rust_bridge v2` DTOs to `AnywhereCore`.

pub mod api;
#[allow(clippy::all, unused_imports, dead_code)]
mod frb_generated;
pub mod types;

pub fn vt_library_version() -> &'static str {
    anywhere_core::vt_library_version()
}

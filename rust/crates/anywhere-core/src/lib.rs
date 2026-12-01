//! Shared client state model, reconciliation, and machine lifecycle orchestration.

pub fn vt_library_version() -> &'static str {
    anywhere_vt::library_version()
}

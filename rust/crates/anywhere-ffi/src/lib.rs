//! Thin FFI boundary exposing core commands and streams to Flutter.

pub fn vt_library_version() -> &'static str {
    anywhere_core::vt_library_version()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn exposes_vt_library_version_through_core() {
        assert_eq!(vt_library_version(), "1.0.2");
    }
}

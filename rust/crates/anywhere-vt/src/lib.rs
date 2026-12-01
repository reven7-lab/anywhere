//! Safe Rust wrapper around the libghostty-vt C ABI.

use std::ffi::{CStr, c_char, c_int, c_void};
use std::fmt;
use std::ptr;

const GHOSTTY_SUCCESS: c_int = 0;

const GHOSTTY_BUILD_INFO_SIMD: c_int = 1;
const GHOSTTY_BUILD_INFO_KITTY_GRAPHICS: c_int = 2;
const GHOSTTY_BUILD_INFO_VERSION_MAJOR: c_int = 6;
const GHOSTTY_BUILD_INFO_VERSION_MINOR: c_int = 7;
const GHOSTTY_BUILD_INFO_VERSION_PATCH: c_int = 8;

type GhosttyTerminal = *mut c_void;
type GhosttyFormatter = *mut c_void;

unsafe extern "C" {
    fn ghostty_version() -> *const c_char;
    fn ghostty_build_info(data: c_int, out: *mut c_void) -> c_int;
    fn ghostty_terminal_new(
        allocator: *const c_void,
        terminal: *mut GhosttyTerminal,
        cols: u16,
        rows: u16,
    ) -> c_int;
    fn ghostty_terminal_vt_write(terminal: GhosttyTerminal, data: *const u8, len: usize);
    fn ghostty_terminal_free(terminal: GhosttyTerminal);
    fn ghostty_formatter_terminal_new(
        allocator: *const c_void,
        formatter: *mut GhosttyFormatter,
        terminal: GhosttyTerminal,
    ) -> c_int;
    fn ghostty_formatter_format_alloc(
        formatter: GhosttyFormatter,
        allocator: *const c_void,
        out_ptr: *mut *mut u8,
        out_len: *mut usize,
    ) -> c_int;
    fn ghostty_formatter_free(formatter: GhosttyFormatter);
    fn ghostty_free(allocator: *const c_void, ptr: *mut u8, len: usize);
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VtError {
    pub code: i32,
}

impl fmt::Display for VtError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "libghostty-vt operation failed with code {}", self.code)
    }
}

impl std::error::Error for VtError {}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BuildInfo {
    pub major: usize,
    pub minor: usize,
    pub patch: usize,
    pub simd: bool,
    pub kitty_graphics: bool,
}

pub fn library_version() -> &'static str {
    // SAFETY: ghostty_version returns a static, non-null, NUL-terminated UTF-8 version string.
    let ptr = unsafe { ghostty_version() };
    assert!(!ptr.is_null(), "ghostty_version returned null");
    unsafe { CStr::from_ptr(ptr) }
        .to_str()
        .expect("ghostty_version returned non-UTF-8 text")
}

pub fn build_info() -> Result<BuildInfo, VtError> {
    let mut major: usize = 0;
    let mut minor: usize = 0;
    let mut patch: usize = 0;
    let mut simd = false;
    let mut kitty_graphics = false;

    check(unsafe {
        ghostty_build_info(GHOSTTY_BUILD_INFO_VERSION_MAJOR, (&raw mut major).cast())
    })?;
    check(unsafe {
        ghostty_build_info(GHOSTTY_BUILD_INFO_VERSION_MINOR, (&raw mut minor).cast())
    })?;
    check(unsafe {
        ghostty_build_info(GHOSTTY_BUILD_INFO_VERSION_PATCH, (&raw mut patch).cast())
    })?;
    check(unsafe { ghostty_build_info(GHOSTTY_BUILD_INFO_SIMD, (&raw mut simd).cast()) })?;
    check(unsafe {
        ghostty_build_info(
            GHOSTTY_BUILD_INFO_KITTY_GRAPHICS,
            (&raw mut kitty_graphics).cast(),
        )
    })?;

    Ok(BuildInfo {
        major,
        minor,
        patch,
        simd,
        kitty_graphics,
    })
}

pub struct VtTerminal {
    raw: GhosttyTerminal,
}

// SAFETY: Access to the underlying terminal handle requires &mut self for mutation
// and &self only for read-only formatting; instances are never aliased across threads.
unsafe impl Send for VtTerminal {}

impl VtTerminal {
    pub fn new(cols: u16, rows: u16) -> Result<Self, VtError> {
        let mut raw: GhosttyTerminal = ptr::null_mut();
        check(unsafe { ghostty_terminal_new(ptr::null(), &raw mut raw, cols, rows) })?;
        Ok(Self { raw })
    }

    pub fn write(&mut self, bytes: &[u8]) {
        if bytes.is_empty() {
            return;
        }
        unsafe { ghostty_terminal_vt_write(self.raw, bytes.as_ptr(), bytes.len()) };
    }

    pub fn format_plain(&self) -> Result<String, VtError> {
        let mut formatter: GhosttyFormatter = ptr::null_mut();
        check(unsafe { ghostty_formatter_terminal_new(ptr::null(), &raw mut formatter, self.raw) })?;

        let mut buf: *mut u8 = ptr::null_mut();
        let mut len: usize = 0;
        let result = unsafe {
            ghostty_formatter_format_alloc(formatter, ptr::null(), &raw mut buf, &raw mut len)
        };
        unsafe { ghostty_formatter_free(formatter) };
        check(result)?;

        let text = if buf.is_null() || len == 0 {
            String::new()
        } else {
            let slice = unsafe { std::slice::from_raw_parts(buf, len) };
            let s = String::from_utf8_lossy(slice).into_owned();
            unsafe { ghostty_free(ptr::null(), buf, len) };
            s
        };
        Ok(text)
    }
}

impl Drop for VtTerminal {
    fn drop(&mut self) {
        unsafe { ghostty_terminal_free(self.raw) };
    }
}

fn check(code: c_int) -> Result<(), VtError> {
    if code == GHOSTTY_SUCCESS {
        Ok(())
    } else {
        Err(VtError { code })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reports_linked_library_version_and_capabilities() {
        assert_eq!(library_version(), "1.0.2");

        let info = build_info().expect("build_info query should succeed");
        assert_eq!((info.major, info.minor, info.patch), (1, 0, 2));
        assert!(info.kitty_graphics, "Kitty graphics must be enabled");
    }

    #[test]
    fn renders_written_vt_bytes_to_plain_text() {
        let mut term = VtTerminal::new(80, 24).expect("terminal creation should succeed");
        term.write(b"Hello, \x1b[1;32manywhere\x1b[0m!");

        let rendered = term.format_plain().expect("plain formatting should succeed");
        assert_eq!(rendered.trim_end(), "Hello, anywhere!");
    }
}

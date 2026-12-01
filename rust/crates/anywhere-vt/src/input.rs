//! Key encoding, paste validation/encoding, focus reporting, and standalone OSC parsing.

use std::ffi::{c_char, c_int, c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr;

use crate::check;
use crate::ffi;
use crate::types::{
    FocusEvent, KeyAction, KeyInput, OscCommand, OscTerminator, PasteSource, VtError,
};

/// Encodes a key event into VT bytes using the terminal's current input modes.
pub(crate) fn encode_key_for_terminal(
    term: ffi::GhosttyTerminal,
    input: &KeyInput,
) -> Result<Vec<u8>, VtError> {
    let mut encoder: ffi::GhosttyKeyEncoder = ptr::null_mut();
    check(unsafe { ffi::ghostty_key_encoder_new(ptr::null(), &raw mut encoder) })?;

    let mut event: ffi::GhosttyKeyEvent = ptr::null_mut();
    if let Err(err) = check(unsafe { ffi::ghostty_key_event_new(ptr::null(), &raw mut event) }) {
        unsafe { ffi::ghostty_key_encoder_free(encoder) };
        return Err(err);
    }

    let result = encode_key_inner(term, encoder, event, input);
    unsafe {
        ffi::ghostty_key_event_free(event);
        ffi::ghostty_key_encoder_free(encoder);
    }
    result
}

fn encode_key_inner(
    term: ffi::GhosttyTerminal,
    encoder: ffi::GhosttyKeyEncoder,
    event: ffi::GhosttyKeyEvent,
    input: &KeyInput,
) -> Result<Vec<u8>, VtError> {
    check(unsafe { ffi::ghostty_key_encoder_set_from_terminal(encoder, term) })?;

    let raw_action = match input.action {
        KeyAction::Release => ffi::GHOSTTY_KEY_ACTION_RELEASE,
        KeyAction::Press => ffi::GHOSTTY_KEY_ACTION_PRESS,
        KeyAction::Repeat => ffi::GHOSTTY_KEY_ACTION_REPEAT,
    };

    unsafe {
        check(ffi::ghostty_key_event_set_action(event, raw_action))?;
        check(ffi::ghostty_key_event_set_key(event, input.key.to_raw()))?;
        check(ffi::ghostty_key_event_set_mods(event, input.mods.bits()))?;
        check(ffi::ghostty_key_event_set_consumed_mods(
            event,
            input.consumed_mods.bits(),
        ))?;
        check(ffi::ghostty_key_event_set_composing(event, input.composing))?;
        check(ffi::ghostty_key_event_set_unshifted_codepoint(
            event,
            input.unshifted_codepoint,
        ))?;
        if let Some(text) = &input.text {
            let s = ffi::GhosttyString {
                ptr: text.as_ptr(),
                len: text.len(),
            };
            check(ffi::ghostty_key_event_set_utf8(event, s))?;
        }
    }

    let mut stack = [0u8; 64];
    let mut written: usize = 0;
    let res = unsafe {
        ffi::ghostty_key_encoder_encode(
            encoder,
            event,
            stack.as_mut_ptr(),
            stack.len(),
            &raw mut written,
        )
    };
    if res == ffi::GHOSTTY_SUCCESS {
        return Ok(stack[..written].to_vec());
    }
    if res != ffi::GHOSTTY_OUT_OF_SPACE {
        check(res)?;
    }

    let mut out = vec![0u8; written];
    let mut written2: usize = 0;
    check(unsafe {
        ffi::ghostty_key_encoder_encode(
            encoder,
            event,
            out.as_mut_ptr(),
            out.len(),
            &raw mut written2,
        )
    })?;
    out.truncate(written2);
    Ok(out)
}

/// Checks whether paste text is free of newlines, carriage returns, and bracketed paste end markers.
pub fn paste_is_safe(text: &str) -> bool {
    unsafe { ffi::ghostty_paste_is_safe(text.as_ptr().cast::<c_char>(), text.len()) }
}

/// Encodes paste text into VT input bytes, optionally wrapped in bracketed paste markers.
pub fn encode_paste_bytes(text: &str, bracketed: bool) -> Result<Vec<u8>, VtError> {
    let mut data: Vec<u8> = text.as_bytes().to_vec();
    let mut needed: usize = 0;
    let data_ptr = if data.is_empty() {
        ptr::null_mut()
    } else {
        data.as_mut_ptr().cast::<c_char>()
    };

    let res = unsafe {
        ffi::ghostty_paste_encode(
            data_ptr,
            data.len(),
            bracketed,
            ptr::null_mut(),
            0,
            &raw mut needed,
        )
    };
    if res == ffi::GHOSTTY_SUCCESS && needed == 0 {
        return Ok(Vec::new());
    }
    if res != ffi::GHOSTTY_OUT_OF_SPACE {
        check(res)?;
    }

    let mut out = vec![0u8; needed];
    let mut written: usize = 0;
    check(unsafe {
        ffi::ghostty_paste_encode(
            data_ptr,
            data.len(),
            bracketed,
            out.as_mut_ptr(),
            out.len(),
            &raw mut written,
        )
    })?;
    out.truncate(written);
    Ok(out)
}

/// Pastes text into a terminal using its active bracketed-paste / Kitty-paste modes.
/// Encoded bytes are written through the terminal's `write_pty` callback (see `drain_replies`).
pub(crate) fn paste_into_terminal(
    term: ffi::GhosttyTerminal,
    text: &str,
    source: PasteSource,
    allow_unsafe: bool,
) -> Result<bool, VtError> {
    let mime_bytes = b"text/plain";
    let mime = ffi::GhosttyString {
        ptr: mime_bytes.as_ptr(),
        len: mime_bytes.len(),
    };
    let mut payload = text.as_bytes();
    let paste = ffi::GhosttyPaste {
        size: std::mem::size_of::<ffi::GhosttyPaste>(),
        location: ffi::GHOSTTY_CLIPBOARD_LOCATION_STANDARD,
        source: match source {
            PasteSource::Clipboard => ffi::GHOSTTY_PASTE_SOURCE_CLIPBOARD,
            PasteSource::Text => ffi::GHOSTTY_PASTE_SOURCE_TEXT,
        },
        mimes: &raw const mime,
        mimes_len: 1,
        reader: ffi::GhosttyMimeReader {
            read: read_paste_slice,
            userdata: (&raw mut payload).cast(),
        },
        allow_unsafe,
    };

    let mut pasted = false;
    check(unsafe { ffi::ghostty_terminal_paste(term, &raw const paste, &raw mut pasted) })?;
    Ok(pasted)
}

unsafe extern "C" fn read_paste_slice(
    userdata: *mut c_void,
    _mime: ffi::GhosttyString,
    writer: ffi::GhosttyWriter,
) -> bool {
    if userdata.is_null() {
        return false;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let bytes = unsafe { *userdata.cast::<&[u8]>() };
        if bytes.is_empty() {
            return true;
        }
        unsafe { (writer.write)(writer.userdata, bytes.as_ptr(), bytes.len()) }
    }))
    .unwrap_or(false)
}

/// Encodes a focus gained (`CSI I`) or focus lost (`CSI O`) event for DEC mode 1004.
pub fn encode_focus(event: FocusEvent) -> Result<Vec<u8>, VtError> {
    let raw = match event {
        FocusEvent::Gained => ffi::GHOSTTY_FOCUS_GAINED,
        FocusEvent::Lost => ffi::GHOSTTY_FOCUS_LOST,
    };
    let mut buf = [0u8; 8];
    let mut written: usize = 0;
    check(unsafe {
        ffi::ghostty_focus_encode(raw, buf.as_mut_ptr(), buf.len(), &raw mut written)
    })?;
    Ok(buf[..written].to_vec())
}

/// Safe standalone OSC sequence parser wrapping `GhosttyOscParser`.
pub struct OscParser {
    raw: ffi::GhosttyOscParser,
}

// SAFETY: Every operation requires `&mut self` and the parser handle is uniquely owned.
unsafe impl Send for OscParser {}

impl OscParser {
    pub fn new() -> Result<Self, VtError> {
        let mut raw: ffi::GhosttyOscParser = ptr::null_mut();
        check(unsafe { ffi::ghostty_osc_new(ptr::null(), &raw mut raw) })?;
        Ok(Self { raw })
    }

    /// Sets the maximum retained byte length for unrecognized OSC sequences (`0` disables them).
    pub fn set_unknown_max_bytes(&mut self, max_bytes: usize) -> Result<(), VtError> {
        check(unsafe {
            ffi::ghostty_osc_set(
                self.raw,
                ffi::GHOSTTY_OSC_OPT_UNKNOWN_MAX_BYTES,
                (&raw const max_bytes).cast(),
            )
        })
    }

    /// Parses one OSC body (bytes between `ESC ]` and its terminator) into a typed command.
    pub fn parse(&mut self, body: &[u8], terminator: OscTerminator) -> Result<OscCommand, VtError> {
        unsafe { ffi::ghostty_osc_reset(self.raw) };
        for &b in body {
            unsafe { ffi::ghostty_osc_next(self.raw, b) };
        }
        let term_byte: u8 = match terminator {
            OscTerminator::Bel => 0x07,
            OscTerminator::St => 0x5C,
        };
        let cmd = unsafe { ffi::ghostty_osc_end(self.raw, term_byte) };
        let cmd_type = unsafe { ffi::ghostty_osc_command_type(cmd) };

        let parsed = match cmd_type {
            ffi::GHOSTTY_OSC_COMMAND_INVALID => OscCommand::Invalid,
            ffi::GHOSTTY_OSC_COMMAND_CHANGE_WINDOW_TITLE => {
                let mut raw_title = ffi::GhosttyString {
                    ptr: ptr::null(),
                    len: 0,
                };
                check(unsafe {
                    ffi::ghostty_osc_command_data(
                        cmd,
                        ffi::GHOSTTY_OSC_DATA_CHANGE_WINDOW_TITLE_STR,
                        (&raw mut raw_title).cast(),
                    )
                })?;
                OscCommand::ChangeWindowTitle(unsafe { ffi::ghostty_string_to_owned(raw_title) })
            }
            ffi::GHOSTTY_OSC_COMMAND_CLIPBOARD_CONTENTS => OscCommand::ClipboardContents,
            ffi::GHOSTTY_OSC_COMMAND_REPORT_PWD => OscCommand::ReportPwd,
            ffi::GHOSTTY_OSC_COMMAND_HYPERLINK_START => OscCommand::HyperlinkStart,
            ffi::GHOSTTY_OSC_COMMAND_HYPERLINK_END => OscCommand::HyperlinkEnd,
            ffi::GHOSTTY_OSC_COMMAND_PROGRAM_STATUS => OscCommand::ProgramStatus,
            ffi::GHOSTTY_OSC_COMMAND_UNKNOWN => {
                let mut raw_content = ffi::GhosttyString {
                    ptr: ptr::null(),
                    len: 0,
                };
                let mut truncated = false;
                let mut raw_term: c_int = ffi::GHOSTTY_OSC_TERMINATOR_ST;
                unsafe {
                    check(ffi::ghostty_osc_command_data(
                        cmd,
                        ffi::GHOSTTY_OSC_DATA_UNKNOWN_CONTENT,
                        (&raw mut raw_content).cast(),
                    ))?;
                    check(ffi::ghostty_osc_command_data(
                        cmd,
                        ffi::GHOSTTY_OSC_DATA_UNKNOWN_TRUNCATED,
                        (&raw mut truncated).cast(),
                    ))?;
                    check(ffi::ghostty_osc_command_data(
                        cmd,
                        ffi::GHOSTTY_OSC_DATA_UNKNOWN_TERMINATOR,
                        (&raw mut raw_term).cast(),
                    ))?;
                }
                OscCommand::Unknown {
                    content: unsafe { ffi::ghostty_string_to_bytes(raw_content) },
                    truncated,
                    terminator: if raw_term == ffi::GHOSTTY_OSC_TERMINATOR_BEL {
                        OscTerminator::Bel
                    } else {
                        OscTerminator::St
                    },
                }
            }
            other => OscCommand::Other(other),
        };
        Ok(parsed)
    }
}

impl Drop for OscParser {
    fn drop(&mut self) {
        unsafe { ffi::ghostty_osc_free(self.raw) };
    }
}

//! Raw C ABI declarations for libghostty-vt v1.0.2.

use std::ffi::{c_char, c_int, c_void};

// Result codes (types.h)
pub const GHOSTTY_SUCCESS: c_int = 0;
pub const GHOSTTY_OUT_OF_MEMORY: c_int = -1;
pub const GHOSTTY_INVALID_VALUE: c_int = -2;
pub const GHOSTTY_OUT_OF_SPACE: c_int = -3;
pub const GHOSTTY_NO_VALUE: c_int = -4;
pub const GHOSTTY_IO_ERROR: c_int = -5;
pub const GHOSTTY_LIMIT_EXCEEDED: c_int = -6;
pub const GHOSTTY_REJECTED: c_int = -7;
pub const GHOSTTY_UNSUPPORTED: c_int = -8;

// Build info keys (build_info.h)
pub const GHOSTTY_BUILD_INFO_SIMD: c_int = 1;
pub const GHOSTTY_BUILD_INFO_KITTY_GRAPHICS: c_int = 2;
pub const GHOSTTY_BUILD_INFO_VERSION_MAJOR: c_int = 6;
pub const GHOSTTY_BUILD_INFO_VERSION_MINOR: c_int = 7;
pub const GHOSTTY_BUILD_INFO_VERSION_PATCH: c_int = 8;

// Color scheme (device.h)
pub const GHOSTTY_COLOR_SCHEME_LIGHT: c_int = 0;
pub const GHOSTTY_COLOR_SCHEME_DARK: c_int = 1;

// Terminal screen (terminal.h)
pub const GHOSTTY_TERMINAL_SCREEN_PRIMARY: c_int = 0;
pub const GHOSTTY_TERMINAL_SCREEN_ALTERNATE: c_int = 1;

// Scroll viewport tags (terminal.h)
pub const GHOSTTY_TERMINAL_SCROLL_VIEWPORT_TOP: c_int = 0;
pub const GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM: c_int = 1;
pub const GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA: c_int = 2;
pub const GHOSTTY_TERMINAL_SCROLL_VIEWPORT_ROW: c_int = 3;
pub const GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA_PROMPT: c_int = 4;

// Clipboard locations & write results (terminal.h)
pub const GHOSTTY_CLIPBOARD_LOCATION_STANDARD: c_int = 0;
pub const GHOSTTY_CLIPBOARD_LOCATION_SELECTION: c_int = 1;
pub const GHOSTTY_CLIPBOARD_LOCATION_PRIMARY: c_int = 2;
pub const GHOSTTY_CLIPBOARD_WRITE_RESULT_SUCCESS: c_int = 0;

// Program status states & kinds (terminal.h)
pub const GHOSTTY_PROGRAM_STATUS_STATE_IDLE: c_int = 0;
pub const GHOSTTY_PROGRAM_STATUS_STATE_WORKING: c_int = 1;
pub const GHOSTTY_PROGRAM_STATUS_STATE_DONE: c_int = 2;
pub const GHOSTTY_PROGRAM_STATUS_STATE_BLOCKED: c_int = 3;
pub const GHOSTTY_PROGRAM_STATUS_STATE_ERROR: c_int = 4;
pub const GHOSTTY_PROGRAM_STATUS_STATE_CLEAR: c_int = 5;

pub const GHOSTTY_PROGRAM_STATUS_KIND_NONE: c_int = 0;
pub const GHOSTTY_PROGRAM_STATUS_KIND_PERMISSION: c_int = 1;
pub const GHOSTTY_PROGRAM_STATUS_KIND_QUESTION: c_int = 2;
pub const GHOSTTY_PROGRAM_STATUS_KIND_AUTH: c_int = 3;

// System options (sys.h)
pub const GHOSTTY_SYS_OPT_DECODE_PNG: c_int = 2;

// Kitty graphics (kitty_graphics.h)
pub const GHOSTTY_KITTY_GRAPHICS_DATA_GENERATION: c_int = 2;

pub const GHOSTTY_KITTY_IMAGE_FORMAT_RGB: c_int = 0;
pub const GHOSTTY_KITTY_IMAGE_FORMAT_RGBA: c_int = 1;
pub const GHOSTTY_KITTY_IMAGE_FORMAT_GRAY_ALPHA: c_int = 3;
pub const GHOSTTY_KITTY_IMAGE_FORMAT_GRAY: c_int = 4;

pub const GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_WIDTH: c_int = 3;
pub const GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_HEIGHT: c_int = 4;
pub const GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_FORMAT: c_int = 5;
pub const GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_PIXELS: c_int = 7;
pub const GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_GENERATION: c_int = 9;

// Image layers, protocols, and render-state image data (types.h / render.h)
pub const GHOSTTY_IMAGE_LAYER_BELOW_BACKGROUND: c_int = 0;
pub const GHOSTTY_IMAGE_LAYER_BELOW_TEXT: c_int = 1;
pub const GHOSTTY_IMAGE_LAYER_ABOVE_TEXT: c_int = 2;

pub const GHOSTTY_IMAGE_PROTOCOL_KITTY: c_int = 0;

pub const GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_VIRTUAL: c_int = 0;
pub const GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_RELATIVE: c_int = 1;
pub const GHOSTTY_RENDER_STATE_KITTY_PLACEMENT_KIND_FIXED: c_int = 2;

pub const GHOSTTY_RENDER_STATE_DATA_IMAGE_ITERATOR: c_int = 22;
pub const GHOSTTY_RENDER_STATE_DATA_IMAGE_PLACEMENTS_GENERATION: c_int = 23;

pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_PROTOCOL: c_int = 1;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_ID: c_int = 2;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_GENERATION: c_int = 3;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_LAYER: c_int = 4;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_Z: c_int = 5;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_COL: c_int = 6;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_ROW: c_int = 7;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_GRID_COLS: c_int = 8;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_GRID_ROWS: c_int = 9;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_X: c_int = 10;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_Y: c_int = 11;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_WIDTH: c_int = 12;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_HEIGHT: c_int = 13;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_X: c_int = 14;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_Y: c_int = 15;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_WIDTH: c_int = 16;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_HEIGHT: c_int = 17;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_KITTY_PLACEMENT_ID: c_int = 18;
pub const GHOSTTY_RENDER_STATE_IMAGE_DATA_KITTY_KIND: c_int = 19;

// Terminal options (terminal.h)
pub const GHOSTTY_TERMINAL_OPT_USERDATA: c_int = 1;
pub const GHOSTTY_TERMINAL_OPT_WRITE_PTY: c_int = 2;
pub const GHOSTTY_TERMINAL_OPT_BELL: c_int = 3;
pub const GHOSTTY_TERMINAL_OPT_TITLE_CHANGED: c_int = 6;
pub const GHOSTTY_TERMINAL_OPT_SIZE: c_int = 7;
pub const GHOSTTY_TERMINAL_OPT_COLOR_SCHEME: c_int = 8;
pub const GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND: c_int = 12;
pub const GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND: c_int = 13;
pub const GHOSTTY_TERMINAL_OPT_COLOR_CURSOR: c_int = 14;
pub const GHOSTTY_TERMINAL_OPT_COLOR_PALETTE: c_int = 15;
pub const GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_STORAGE_LIMIT: c_int = 16;
pub const GHOSTTY_TERMINAL_OPT_SELECTION: c_int = 22;
pub const GHOSTTY_TERMINAL_OPT_PWD_CHANGED: c_int = 26;
pub const GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE: c_int = 27;
pub const GHOSTTY_TERMINAL_OPT_DESKTOP_NOTIFICATION: c_int = 30;
pub const GHOSTTY_TERMINAL_OPT_MODE: c_int = 35;
pub const GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE_MAX_BYTES: c_int = 40;
pub const GHOSTTY_TERMINAL_OPT_RENDER_HOLD: c_int = 42;
pub const GHOSTTY_TERMINAL_OPT_RESET: c_int = 44;
pub const GHOSTTY_TERMINAL_OPT_PROGRAM_STATUS: c_int = 47;

// Terminal data keys (terminal.h)
pub const GHOSTTY_TERMINAL_DATA_COLS: c_int = 1;
pub const GHOSTTY_TERMINAL_DATA_ROWS: c_int = 2;
pub const GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN: c_int = 6;
pub const GHOSTTY_TERMINAL_DATA_SCROLLBAR: c_int = 9;
pub const GHOSTTY_TERMINAL_DATA_TITLE: c_int = 12;
pub const GHOSTTY_TERMINAL_DATA_PWD: c_int = 13;
pub const GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS: c_int = 30;
pub const GHOSTTY_TERMINAL_DATA_SELECTION: c_int = 31;
pub const GHOSTTY_TERMINAL_DATA_MODE: c_int = 37;

// Cursor styles (types.h)
pub const GHOSTTY_CURSOR_STYLE_BAR: c_int = 0;
pub const GHOSTTY_CURSOR_STYLE_BLOCK: c_int = 1;
pub const GHOSTTY_CURSOR_STYLE_UNDERLINE: c_int = 2;
pub const GHOSTTY_CURSOR_STYLE_BLOCK_HOLLOW: c_int = 3;

// Point tags (point.h)
pub const GHOSTTY_POINT_TAG_VIEWPORT: c_int = 1;
pub const GHOSTTY_POINT_TAG_SCREEN: c_int = 2;

// Selection ordering and adjustments (selection.h)
pub const GHOSTTY_SELECTION_ORDER_FORWARD: c_int = 0;

pub const GHOSTTY_SELECTION_ADJUST_LEFT: c_int = 0;
pub const GHOSTTY_SELECTION_ADJUST_RIGHT: c_int = 1;
pub const GHOSTTY_SELECTION_ADJUST_UP: c_int = 2;
pub const GHOSTTY_SELECTION_ADJUST_DOWN: c_int = 3;
pub const GHOSTTY_SELECTION_ADJUST_HOME: c_int = 4;
pub const GHOSTTY_SELECTION_ADJUST_END: c_int = 5;
pub const GHOSTTY_SELECTION_ADJUST_PAGE_UP: c_int = 6;
pub const GHOSTTY_SELECTION_ADJUST_PAGE_DOWN: c_int = 7;
pub const GHOSTTY_SELECTION_ADJUST_BEGINNING_OF_LINE: c_int = 8;
pub const GHOSTTY_SELECTION_ADJUST_END_OF_LINE: c_int = 9;

// Formatter enums (types.h / formatter.h)
pub const GHOSTTY_FORMATTER_FORMAT_PLAIN: c_int = 0;
pub const GHOSTTY_FORMATTER_OPT_EMIT: c_int = 1;
pub const GHOSTTY_FORMATTER_OPT_UNWRAP: c_int = 2;
pub const GHOSTTY_FORMATTER_OPT_TRIM: c_int = 3;
pub const GHOSTTY_FORMATTER_OPT_SELECTION: c_int = 4;

// Key encoding enums (key/event.h)
pub const GHOSTTY_KEY_ACTION_RELEASE: c_int = 0;
pub const GHOSTTY_KEY_ACTION_PRESS: c_int = 1;
pub const GHOSTTY_KEY_ACTION_REPEAT: c_int = 2;

// Paste enums (paste.h)
pub const GHOSTTY_PASTE_SOURCE_CLIPBOARD: c_int = 0;
pub const GHOSTTY_PASTE_SOURCE_TEXT: c_int = 1;

// Focus enums (focus.h)
pub const GHOSTTY_FOCUS_GAINED: c_int = 0;
pub const GHOSTTY_FOCUS_LOST: c_int = 1;

// OSC parser enums (osc.h)
pub const GHOSTTY_OSC_COMMAND_INVALID: c_int = 0;
pub const GHOSTTY_OSC_COMMAND_CHANGE_WINDOW_TITLE: c_int = 1;
pub const GHOSTTY_OSC_COMMAND_CLIPBOARD_CONTENTS: c_int = 4;
pub const GHOSTTY_OSC_COMMAND_REPORT_PWD: c_int = 5;
pub const GHOSTTY_OSC_COMMAND_HYPERLINK_START: c_int = 10;
pub const GHOSTTY_OSC_COMMAND_HYPERLINK_END: c_int = 11;
pub const GHOSTTY_OSC_COMMAND_UNKNOWN: c_int = 27;
pub const GHOSTTY_OSC_COMMAND_PROGRAM_STATUS: c_int = 28;

pub const GHOSTTY_OSC_TERMINATOR_ST: c_int = 0;
pub const GHOSTTY_OSC_TERMINATOR_BEL: c_int = 1;

pub const GHOSTTY_OSC_OPT_UNKNOWN_MAX_BYTES: c_int = 1;

pub const GHOSTTY_OSC_DATA_CHANGE_WINDOW_TITLE_STR: c_int = 1;
pub const GHOSTTY_OSC_DATA_UNKNOWN_CONTENT: c_int = 2;
pub const GHOSTTY_OSC_DATA_UNKNOWN_TRUNCATED: c_int = 3;
pub const GHOSTTY_OSC_DATA_UNKNOWN_TERMINATOR: c_int = 4;

// Search enums (search.h)
pub const GHOSTTY_SEARCH_STATUS_RUNNING: c_int = 0;
pub const GHOSTTY_SEARCH_STATUS_FEED_REQUIRED: c_int = 1;
pub const GHOSTTY_SEARCH_STATUS_COMPLETE: c_int = 2;

pub const GHOSTTY_SEARCH_SCROLL_IF_NEEDED: c_int = 0;
pub const GHOSTTY_SEARCH_SCROLL_NONE: c_int = 1;

pub const GHOSTTY_SEARCH_DATA_STATUS: c_int = 1;
pub const GHOSTTY_SEARCH_DATA_NEEDLE: c_int = 2;
pub const GHOSTTY_SEARCH_DATA_TOTAL_MATCHES: c_int = 3;
pub const GHOSTTY_SEARCH_DATA_SELECTED_INDEX: c_int = 4;
pub const GHOSTTY_SEARCH_DATA_SELECTED_MATCH: c_int = 5;
pub const GHOSTTY_SEARCH_DATA_VIEWPORT_MATCHES: c_int = 7;

pub const GHOSTTY_SEARCH_OPT_NEEDLE: c_int = 1;
pub const GHOSTTY_SEARCH_OPT_SELECT_SCROLL: c_int = 4;

// Style color tags & flags (style.h / sgr.h)
pub const GHOSTTY_STYLE_COLOR_NONE: u8 = 0;
pub const GHOSTTY_STYLE_COLOR_PALETTE: u8 = 1;
pub const GHOSTTY_STYLE_COLOR_RGB: u8 = 2;

pub const GHOSTTY_STYLE_FLAG_BOLD: u16 = 1 << 0;
pub const GHOSTTY_STYLE_FLAG_ITALIC: u16 = 1 << 1;
pub const GHOSTTY_STYLE_FLAG_FAINT: u16 = 1 << 2;
pub const GHOSTTY_STYLE_FLAG_BLINK: u16 = 1 << 3;
pub const GHOSTTY_STYLE_FLAG_INVERSE: u16 = 1 << 4;
pub const GHOSTTY_STYLE_FLAG_INVISIBLE: u16 = 1 << 5;
pub const GHOSTTY_STYLE_FLAG_STRIKETHROUGH: u16 = 1 << 6;
pub const GHOSTTY_STYLE_FLAG_OVERLINE: u16 = 1 << 7;
pub const GHOSTTY_STYLE_UNDERLINE_SHIFT: u16 = 8;
pub const GHOSTTY_STYLE_UNDERLINE_MASK: u16 = 0x7 << GHOSTTY_STYLE_UNDERLINE_SHIFT;

pub const GHOSTTY_SGR_UNDERLINE_NONE: u16 = 0;
pub const GHOSTTY_SGR_UNDERLINE_SINGLE: u16 = 1;
pub const GHOSTTY_SGR_UNDERLINE_DOUBLE: u16 = 2;
pub const GHOSTTY_SGR_UNDERLINE_CURLY: u16 = 3;
pub const GHOSTTY_SGR_UNDERLINE_DOTTED: u16 = 4;
pub const GHOSTTY_SGR_UNDERLINE_DASHED: u16 = 5;

// Screen cell / row enums (screen.h)
pub const GHOSTTY_CELL_CONTENT_CODEPOINT_GRAPHEME: c_int = 1;
pub const GHOSTTY_CELL_CONTENT_BG_COLOR_PALETTE: c_int = 2;
pub const GHOSTTY_CELL_CONTENT_BG_COLOR_RGB: c_int = 3;

pub const GHOSTTY_CELL_WIDE_NARROW: c_int = 0;
pub const GHOSTTY_CELL_WIDE_WIDE: c_int = 1;
pub const GHOSTTY_CELL_WIDE_SPACER_TAIL: c_int = 2;
pub const GHOSTTY_CELL_WIDE_SPACER_HEAD: c_int = 3;

pub const GHOSTTY_CELL_DATA_CONTENT_TAG: c_int = 2;
pub const GHOSTTY_CELL_DATA_WIDE: c_int = 3;
pub const GHOSTTY_CELL_DATA_HAS_TEXT: c_int = 4;
pub const GHOSTTY_CELL_DATA_HAS_STYLING: c_int = 5;
pub const GHOSTTY_CELL_DATA_HAS_HYPERLINK: c_int = 7;

pub const GHOSTTY_ROW_DATA_WRAP: c_int = 1;
pub const GHOSTTY_ROW_DATA_WRAP_CONTINUATION: c_int = 2;

// Render state enums (render.h)
pub const GHOSTTY_RENDER_STATE_DIRTY_FALSE: c_int = 0;
pub const GHOSTTY_RENDER_STATE_DIRTY_PARTIAL: c_int = 1;
pub const GHOSTTY_RENDER_STATE_DIRTY_FULL: c_int = 2;

pub const GHOSTTY_RENDER_STATE_DATA_COLS: c_int = 1;
pub const GHOSTTY_RENDER_STATE_DATA_ROWS: c_int = 2;
pub const GHOSTTY_RENDER_STATE_DATA_DIRTY: c_int = 3;
pub const GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR: c_int = 4;
pub const GHOSTTY_RENDER_STATE_DATA_CURSOR: c_int = 18;
pub const GHOSTTY_RENDER_STATE_DATA_COLORS: c_int = 19;

pub const GHOSTTY_RENDER_STATE_ROW_DATA_RAW: c_int = 2;
pub const GHOSTTY_RENDER_STATE_ROW_DATA_CELLS: c_int = 3;
pub const GHOSTTY_RENDER_STATE_ROW_DATA_SELECTION: c_int = 4;

pub const GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW: c_int = 1;
pub const GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE: c_int = 2;
pub const GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR: c_int = 5;
pub const GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR: c_int = 6;
pub const GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_UTF8: c_int = 9;

// Packed mode helpers (modes.h)
pub const fn ghostty_mode_new(value: u16, ansi: bool) -> u16 {
    (value & 0x7FFF) | ((ansi as u16) << 15)
}

pub type GhosttyTerminal = *mut c_void;
pub type GhosttyFormatter = *mut c_void;
pub type GhosttyRenderState = *mut c_void;
pub type GhosttyRenderStateRowIterator = *mut c_void;
pub type GhosttyRenderStateRowCells = *mut c_void;
pub type GhosttyRenderStateImageIterator = *mut c_void;
pub type GhosttyKittyGraphics = *mut c_void;
pub type GhosttyKittyGraphicsImage = *const c_void;
pub type GhosttySearch = *mut c_void;
pub type GhosttyKeyEvent = *mut c_void;
pub type GhosttyKeyEncoder = *mut c_void;
pub type GhosttyOscParser = *mut c_void;
pub type GhosttyOscCommand = *mut c_void;
pub type GhosttyCell = u64;
pub type GhosttyRow = u64;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttySysImage {
    pub width: u32,
    pub height: u32,
    pub data: *mut u8,
    pub data_len: usize,
}

pub type GhosttySysDecodePngFn = unsafe extern "C" fn(
    userdata: *mut c_void,
    allocator: *const c_void,
    data: *const u8,
    data_len: usize,
    out: *mut GhosttySysImage,
) -> bool;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyString {
    pub ptr: *const u8,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyBuffer {
    pub ptr: *mut u8,
    pub cap: usize,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttyColorRgb {
    pub r: u8,
    pub g: u8,
    pub b: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub union GhosttyStyleColorValue {
    pub palette: u8,
    pub rgb: GhosttyColorRgb,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyStyleColor {
    pub tag: u8,
    pub value: GhosttyStyleColorValue,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyStyle {
    pub fg_color: GhosttyStyleColor,
    pub bg_color: GhosttyStyleColor,
    pub underline_color: GhosttyStyleColor,
    pub flags: u16,
    pub reserved: u16,
}

impl Default for GhosttyStyle {
    fn default() -> Self {
        let zero = GhosttyStyleColor {
            tag: GHOSTTY_STYLE_COLOR_NONE,
            value: GhosttyStyleColorValue {
                rgb: GhosttyColorRgb::default(),
            },
        };
        Self {
            fg_color: zero,
            bg_color: zero,
            underline_color: zero,
            flags: 0,
            reserved: 0,
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttyPointCoordinate {
    pub x: u16,
    pub y: u32,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub union GhosttyPointValue {
    pub coordinate: GhosttyPointCoordinate,
    pub _padding: [u64; 2],
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyPoint {
    pub tag: c_int,
    pub value: GhosttyPointValue,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyGridRef {
    pub node: *mut c_void,
    pub x: u16,
    pub y: u16,
}

impl Default for GhosttyGridRef {
    fn default() -> Self {
        Self {
            node: std::ptr::null_mut(),
            x: 0,
            y: 0,
        }
    }
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttySelection {
    pub start: GhosttyGridRef,
    pub end: GhosttyGridRef,
    pub rectangle: bool,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttySelectionBuffer {
    pub ptr: *mut GhosttySelection,
    pub cap: usize,
    pub len: usize,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyTerminalSelectWordOptions {
    pub size: usize,
    pub ref_: GhosttyGridRef,
    pub boundary_codepoints: *const u32,
    pub boundary_codepoints_len: usize,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyTerminalSelectLineOptions {
    pub size: usize,
    pub ref_: GhosttyGridRef,
    pub whitespace: *const u32,
    pub whitespace_len: usize,
    pub semantic_prompt_boundary: bool,
}

pub type GhosttyWriterFn =
    unsafe extern "C" fn(userdata: *mut c_void, data: *const u8, len: usize) -> bool;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyWriter {
    pub write: GhosttyWriterFn,
    pub userdata: *mut c_void,
}

pub type GhosttyMimeReaderFn =
    unsafe extern "C" fn(userdata: *mut c_void, mime: GhosttyString, writer: GhosttyWriter) -> bool;

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyMimeReader {
    pub read: GhosttyMimeReaderFn,
    pub userdata: *mut c_void,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyPaste {
    pub size: usize,
    pub location: c_int,
    pub source: c_int,
    pub mimes: *const GhosttyString,
    pub mimes_len: usize,
    pub reader: GhosttyMimeReader,
    pub allow_unsafe: bool,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyRenderStateRowSelection {
    pub size: usize,
    pub start_x: u16,
    pub end_x: u16,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyRenderStateCursor {
    pub size: usize,
    pub viewport_has_value: bool,
    pub viewport_x: u16,
    pub viewport_y: u16,
    pub wide_tail: bool,
    pub visible: bool,
    pub blinking: bool,
    pub password_input: bool,
    pub visual_style: c_int,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyRenderStateColors {
    pub size: usize,
    pub background: GhosttyColorRgb,
    pub foreground: GhosttyColorRgb,
    pub cursor: GhosttyColorRgb,
    pub cursor_has_value: bool,
    pub palette: [GhosttyColorRgb; 256],
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttyTerminalScrollbar {
    pub total: u64,
    pub offset: u64,
    pub len: u64,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub union GhosttyTerminalScrollViewportValue {
    pub delta: isize,
    pub row: usize,
    pub delta_prompt: isize,
    pub _padding: [u64; 2],
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyTerminalScrollViewport {
    pub tag: c_int,
    pub value: GhosttyTerminalScrollViewportValue,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttySizeReportSize {
    pub rows: u16,
    pub columns: u16,
    pub cell_width: u32,
    pub cell_height: u32,
}

#[repr(C)]
#[derive(Clone, Copy, Default)]
pub struct GhosttyTerminalModeConfig {
    pub mode: u16,
    pub value: bool,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyClipboardContent {
    pub mime: GhosttyString,
    pub data: GhosttyString,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyClipboardWriteReply {
    pub size: usize,
    pub result: c_int,
    pub remember: bool,
}

pub type GhosttyClipboardWriteReplyFn = unsafe extern "C" fn(
    write: *const GhosttyClipboardWrite,
    reply: *const GhosttyClipboardWriteReply,
);

#[repr(C)]
pub struct GhosttyClipboardWrite {
    pub location: c_int,
    pub contents: *const GhosttyClipboardContent,
    pub contents_len: usize,
    pub name: GhosttyString,
    pub granted: bool,
    pub can_remember: bool,
    pub ctx: *const c_void,
    pub reply: Option<GhosttyClipboardWriteReplyFn>,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyTerminalDesktopNotification {
    pub title: GhosttyString,
    pub body: GhosttyString,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct GhosttyTerminalProgramStatus {
    pub state: c_int,
    pub kind: c_int,
    pub progress: i8,
    pub id: GhosttyString,
    pub app: GhosttyString,
    pub title: GhosttyString,
    pub message: GhosttyString,
}

pub type GhosttyTerminalWritePtyFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    data: *const u8,
    len: usize,
);
pub type GhosttyTerminalBellFn =
    unsafe extern "C" fn(terminal: GhosttyTerminal, userdata: *mut c_void);
pub type GhosttyTerminalTitleChangedFn =
    unsafe extern "C" fn(terminal: GhosttyTerminal, userdata: *mut c_void);
pub type GhosttyTerminalPwdChangedFn =
    unsafe extern "C" fn(terminal: GhosttyTerminal, userdata: *mut c_void);
pub type GhosttyTerminalResetFn =
    unsafe extern "C" fn(terminal: GhosttyTerminal, userdata: *mut c_void);
pub type GhosttyTerminalRenderHoldFn =
    unsafe extern "C" fn(terminal: GhosttyTerminal, userdata: *mut c_void, held: bool);
pub type GhosttyTerminalSizeFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    out_size: *mut GhosttySizeReportSize,
) -> bool;
pub type GhosttyTerminalColorSchemeFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    out_scheme: *mut c_int,
) -> bool;
pub type GhosttyTerminalClipboardWriteFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    write: *const GhosttyClipboardWrite,
);
pub type GhosttyTerminalDesktopNotificationFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    notification: *const GhosttyTerminalDesktopNotification,
);
pub type GhosttyTerminalProgramStatusFn = unsafe extern "C" fn(
    terminal: GhosttyTerminal,
    userdata: *mut c_void,
    report: *const GhosttyTerminalProgramStatus,
);

unsafe extern "C" {
    pub fn ghostty_version() -> *const c_char;
    pub fn ghostty_build_info(data: c_int, out: *mut c_void) -> c_int;
    #[cfg(test)]
    pub fn ghostty_type_json() -> *const c_char;
    pub fn ghostty_alloc(allocator: *const c_void, len: usize) -> *mut u8;
    pub fn ghostty_free(allocator: *const c_void, ptr: *mut u8, len: usize);
    pub fn ghostty_sys_set(option: c_int, value: *const c_void) -> c_int;

    pub fn ghostty_terminal_new(
        allocator: *const c_void,
        terminal: *mut GhosttyTerminal,
        cols: u16,
        rows: u16,
    ) -> c_int;
    pub fn ghostty_terminal_free(terminal: GhosttyTerminal);
    pub fn ghostty_terminal_reset(terminal: GhosttyTerminal);
    pub fn ghostty_terminal_resize(
        terminal: GhosttyTerminal,
        cols: u16,
        rows: u16,
        cell_width_px: u32,
        cell_height_px: u32,
    ) -> c_int;
    pub fn ghostty_terminal_set(
        terminal: GhosttyTerminal,
        option: c_int,
        value: *const c_void,
    ) -> c_int;
    pub fn ghostty_terminal_get(terminal: GhosttyTerminal, data: c_int, out: *mut c_void) -> c_int;
    pub fn ghostty_terminal_vt_write(terminal: GhosttyTerminal, data: *const u8, len: usize);
    pub fn ghostty_terminal_scroll_viewport(
        terminal: GhosttyTerminal,
        behavior: GhosttyTerminalScrollViewport,
    ) -> c_int;
    pub fn ghostty_terminal_grid_ref(
        terminal: GhosttyTerminal,
        point: GhosttyPoint,
        out_ref: *mut GhosttyGridRef,
    ) -> c_int;
    pub fn ghostty_terminal_point_from_grid_ref(
        terminal: GhosttyTerminal,
        grid_ref: *const GhosttyGridRef,
        tag: c_int,
        out: *mut GhosttyPointCoordinate,
    ) -> c_int;

    pub fn ghostty_terminal_select_word(
        terminal: GhosttyTerminal,
        options: *const GhosttyTerminalSelectWordOptions,
        out_selection: *mut GhosttySelection,
    ) -> c_int;
    pub fn ghostty_terminal_select_line(
        terminal: GhosttyTerminal,
        options: *const GhosttyTerminalSelectLineOptions,
        out_selection: *mut GhosttySelection,
    ) -> c_int;
    pub fn ghostty_terminal_select_all(
        terminal: GhosttyTerminal,
        out_selection: *mut GhosttySelection,
    ) -> c_int;
    pub fn ghostty_terminal_select_output(
        terminal: GhosttyTerminal,
        grid_ref: *const GhosttyGridRef,
        out_selection: *mut GhosttySelection,
    ) -> c_int;
    pub fn ghostty_terminal_selection_adjust(
        terminal: GhosttyTerminal,
        selection: *mut GhosttySelection,
        adjustment: c_int,
    ) -> c_int;
    pub fn ghostty_terminal_selection_ordered(
        terminal: GhosttyTerminal,
        selection: *const GhosttySelection,
        desired: c_int,
        out_selection: *mut GhosttySelection,
    ) -> c_int;
    pub fn ghostty_terminal_selection_equal(
        terminal: GhosttyTerminal,
        a: *const GhosttySelection,
        b: *const GhosttySelection,
        out_equal: *mut bool,
    ) -> c_int;

    pub fn ghostty_search_new(
        allocator: *const c_void,
        out_search: *mut GhosttySearch,
        terminal: GhosttyTerminal,
    ) -> c_int;
    pub fn ghostty_search_free(search: GhosttySearch);
    pub fn ghostty_search_tick(search: GhosttySearch, out_status: *mut c_int) -> c_int;
    pub fn ghostty_search_feed(search: GhosttySearch) -> c_int;
    pub fn ghostty_search_run(search: GhosttySearch) -> c_int;
    pub fn ghostty_search_select_next(search: GhosttySearch) -> c_int;
    pub fn ghostty_search_select_prev(search: GhosttySearch) -> c_int;
    pub fn ghostty_search_set(search: GhosttySearch, option: c_int, value: *const c_void) -> c_int;
    pub fn ghostty_search_get(search: GhosttySearch, data: c_int, value: *mut c_void) -> c_int;

    pub fn ghostty_cell_get(cell: GhosttyCell, data: c_int, out: *mut c_void) -> c_int;
    pub fn ghostty_row_get(row: GhosttyRow, data: c_int, out: *mut c_void) -> c_int;
    pub fn ghostty_grid_ref_cell(
        grid_ref: *const GhosttyGridRef,
        out_cell: *mut GhosttyCell,
    ) -> c_int;
    pub fn ghostty_grid_ref_row(grid_ref: *const GhosttyGridRef, out_row: *mut GhosttyRow)
    -> c_int;
    pub fn ghostty_grid_ref_graphemes(
        grid_ref: *const GhosttyGridRef,
        buf: *mut u32,
        buf_len: usize,
        out_written: *mut usize,
    ) -> c_int;
    pub fn ghostty_grid_ref_hyperlink_uri(
        grid_ref: *const GhosttyGridRef,
        buf: *mut u8,
        buf_len: usize,
        out_written: *mut usize,
    ) -> c_int;

    pub fn ghostty_render_state_new(
        allocator: *const c_void,
        state: *mut GhosttyRenderState,
    ) -> c_int;
    pub fn ghostty_render_state_free(state: GhosttyRenderState);
    pub fn ghostty_render_state_update(
        state: GhosttyRenderState,
        terminal: GhosttyTerminal,
    ) -> c_int;
    pub fn ghostty_render_state_clean(state: GhosttyRenderState) -> c_int;
    pub fn ghostty_render_state_get(
        state: GhosttyRenderState,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;
    pub fn ghostty_render_state_row_iterator_new(
        allocator: *const c_void,
        out_iterator: *mut GhosttyRenderStateRowIterator,
    ) -> c_int;
    pub fn ghostty_render_state_row_iterator_free(iterator: GhosttyRenderStateRowIterator);
    pub fn ghostty_render_state_row_iterator_next(iterator: GhosttyRenderStateRowIterator) -> bool;
    pub fn ghostty_render_state_row_iterator_next_dirty(
        iterator: GhosttyRenderStateRowIterator,
        out_y: *mut u16,
    ) -> bool;
    pub fn ghostty_render_state_row_get(
        iterator: GhosttyRenderStateRowIterator,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;
    pub fn ghostty_render_state_row_cells_new(
        allocator: *const c_void,
        out_cells: *mut GhosttyRenderStateRowCells,
    ) -> c_int;
    pub fn ghostty_render_state_row_cells_free(cells: GhosttyRenderStateRowCells);
    pub fn ghostty_render_state_row_cells_next(cells: GhosttyRenderStateRowCells) -> bool;
    pub fn ghostty_render_state_row_cells_get(
        cells: GhosttyRenderStateRowCells,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;
    pub fn ghostty_render_state_image_iterator_new(
        allocator: *const c_void,
        out_iterator: *mut GhosttyRenderStateImageIterator,
    ) -> c_int;
    pub fn ghostty_render_state_image_iterator_free(iterator: GhosttyRenderStateImageIterator);
    pub fn ghostty_render_state_image_iterator_next(
        iterator: GhosttyRenderStateImageIterator,
    ) -> bool;
    pub fn ghostty_render_state_image_get(
        iterator: GhosttyRenderStateImageIterator,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;

    pub fn ghostty_kitty_graphics_get(
        graphics: GhosttyKittyGraphics,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;
    pub fn ghostty_kitty_graphics_animation_tick(
        graphics: GhosttyKittyGraphics,
        now_ms: u64,
        next_ms: *mut u64,
    ) -> c_int;
    pub fn ghostty_kitty_graphics_image(
        graphics: GhosttyKittyGraphics,
        image_id: u32,
    ) -> GhosttyKittyGraphicsImage;
    pub fn ghostty_kitty_graphics_image_get(
        image: GhosttyKittyGraphicsImage,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;

    pub fn ghostty_formatter_terminal_new(
        allocator: *const c_void,
        formatter: *mut GhosttyFormatter,
        terminal: GhosttyTerminal,
    ) -> c_int;
    pub fn ghostty_formatter_set(
        formatter: GhosttyFormatter,
        option: c_int,
        value: *const c_void,
    ) -> c_int;
    pub fn ghostty_formatter_format_alloc(
        formatter: GhosttyFormatter,
        allocator: *const c_void,
        out_ptr: *mut *mut u8,
        out_len: *mut usize,
    ) -> c_int;
    pub fn ghostty_formatter_free(formatter: GhosttyFormatter);

    pub fn ghostty_key_event_new(allocator: *const c_void, event: *mut GhosttyKeyEvent) -> c_int;
    pub fn ghostty_key_event_free(event: GhosttyKeyEvent);
    pub fn ghostty_key_event_set_action(event: GhosttyKeyEvent, action: c_int) -> c_int;
    pub fn ghostty_key_event_set_key(event: GhosttyKeyEvent, key: c_int) -> c_int;
    pub fn ghostty_key_event_set_mods(event: GhosttyKeyEvent, mods: u16) -> c_int;
    pub fn ghostty_key_event_set_consumed_mods(event: GhosttyKeyEvent, mods: u16) -> c_int;
    pub fn ghostty_key_event_set_composing(event: GhosttyKeyEvent, composing: bool) -> c_int;
    pub fn ghostty_key_event_set_utf8(event: GhosttyKeyEvent, utf8: GhosttyString) -> c_int;
    pub fn ghostty_key_event_set_unshifted_codepoint(
        event: GhosttyKeyEvent,
        codepoint: u32,
    ) -> c_int;

    pub fn ghostty_key_encoder_new(
        allocator: *const c_void,
        encoder: *mut GhosttyKeyEncoder,
    ) -> c_int;
    pub fn ghostty_key_encoder_free(encoder: GhosttyKeyEncoder);
    pub fn ghostty_key_encoder_set_from_terminal(
        encoder: GhosttyKeyEncoder,
        terminal: GhosttyTerminal,
    ) -> c_int;
    pub fn ghostty_key_encoder_encode(
        encoder: GhosttyKeyEncoder,
        event: GhosttyKeyEvent,
        buf: *mut u8,
        buf_len: usize,
        out_written: *mut usize,
    ) -> c_int;

    pub fn ghostty_terminal_paste(
        terminal: GhosttyTerminal,
        paste: *const GhosttyPaste,
        out_pasted: *mut bool,
    ) -> c_int;
    pub fn ghostty_paste_is_safe(data: *const c_char, len: usize) -> bool;
    pub fn ghostty_paste_encode(
        data: *mut c_char,
        data_len: usize,
        bracketed: bool,
        buf: *mut u8,
        buf_len: usize,
        out_written: *mut usize,
    ) -> c_int;

    pub fn ghostty_focus_encode(
        event: c_int,
        buf: *mut u8,
        buf_len: usize,
        out_written: *mut usize,
    ) -> c_int;

    pub fn ghostty_osc_new(allocator: *const c_void, parser: *mut GhosttyOscParser) -> c_int;
    pub fn ghostty_osc_free(parser: GhosttyOscParser);
    pub fn ghostty_osc_reset(parser: GhosttyOscParser);
    pub fn ghostty_osc_set(parser: GhosttyOscParser, option: c_int, value: *const c_void) -> c_int;
    pub fn ghostty_osc_next(parser: GhosttyOscParser, byte: u8);
    pub fn ghostty_osc_end(parser: GhosttyOscParser, terminator: u8) -> GhosttyOscCommand;
    pub fn ghostty_osc_command_type(command: GhosttyOscCommand) -> c_int;
    pub fn ghostty_osc_command_data(
        command: GhosttyOscCommand,
        data: c_int,
        out: *mut c_void,
    ) -> c_int;
}

/// Copy a borrowed `GhosttyString` into an owned `String` (lossy UTF-8).
pub unsafe fn ghostty_string_to_owned(s: GhosttyString) -> String {
    if s.ptr.is_null() || s.len == 0 {
        return String::new();
    }
    let slice = unsafe { std::slice::from_raw_parts(s.ptr, s.len) };
    String::from_utf8_lossy(slice).into_owned()
}

/// Copy a borrowed `GhosttyString` into an owned `Vec<u8>`.
pub unsafe fn ghostty_string_to_bytes(s: GhosttyString) -> Vec<u8> {
    if s.ptr.is_null() || s.len == 0 {
        return Vec::new();
    }
    unsafe { std::slice::from_raw_parts(s.ptr, s.len) }.to_vec()
}

#[cfg(test)]
pub(crate) fn assert_type_layout(type_name: &str, expected_size: usize, expected_align: usize) {
    use std::ffi::CStr;

    let raw = unsafe { ghostty_type_json() };
    assert!(!raw.is_null(), "ghostty_type_json returned null");
    let json = unsafe { CStr::from_ptr(raw) }
        .to_str()
        .expect("ghostty_type_json returned valid UTF-8");

    let needle = format!("\"{type_name}\":{{");
    let start = json
        .find(&needle)
        .unwrap_or_else(|| panic!("type {type_name} missing from ABI manifest"));
    let slice = &json[start + needle.len()..];
    let size = extract_usize_field(slice, "\"size\":")
        .unwrap_or_else(|| panic!("size missing for {type_name}"));
    let align = extract_usize_field(slice, "\"align\":")
        .unwrap_or_else(|| panic!("align missing for {type_name}"));
    assert_eq!(
        (size, align),
        (expected_size, expected_align),
        "ABI layout mismatch for {type_name}: manifest=({size}, {align}) rust=({expected_size}, {expected_align})"
    );
}

#[cfg(test)]
fn extract_usize_field(haystack: &str, key: &str) -> Option<usize> {
    let idx = haystack.find(key)?;
    let rest = &haystack[idx + key.len()..];
    let digits: String = rest.chars().take_while(|c| c.is_ascii_digit()).collect();
    digits.parse().ok()
}

#[cfg(test)]
mod abi_tests {
    use super::*;
    use std::mem::{align_of, size_of};

    #[test]
    fn core_c_structs_match_linked_library_abi_manifest() {
        assert_type_layout(
            "GhosttyString",
            size_of::<GhosttyString>(),
            align_of::<GhosttyString>(),
        );
        assert_type_layout(
            "GhosttyColorRgb",
            size_of::<GhosttyColorRgb>(),
            align_of::<GhosttyColorRgb>(),
        );
        assert_type_layout(
            "GhosttyTerminalScrollbar",
            size_of::<GhosttyTerminalScrollbar>(),
            align_of::<GhosttyTerminalScrollbar>(),
        );
        assert_type_layout(
            "GhosttyTerminalScrollViewport",
            size_of::<GhosttyTerminalScrollViewport>(),
            align_of::<GhosttyTerminalScrollViewport>(),
        );
        assert_type_layout(
            "GhosttySizeReportSize",
            size_of::<GhosttySizeReportSize>(),
            align_of::<GhosttySizeReportSize>(),
        );
        assert_type_layout(
            "GhosttyTerminalModeConfig",
            size_of::<GhosttyTerminalModeConfig>(),
            align_of::<GhosttyTerminalModeConfig>(),
        );
        assert_type_layout(
            "GhosttyClipboardContent",
            size_of::<GhosttyClipboardContent>(),
            align_of::<GhosttyClipboardContent>(),
        );
        assert_type_layout(
            "GhosttyClipboardWriteReply",
            size_of::<GhosttyClipboardWriteReply>(),
            align_of::<GhosttyClipboardWriteReply>(),
        );
        assert_type_layout(
            "GhosttyClipboardWrite",
            size_of::<GhosttyClipboardWrite>(),
            align_of::<GhosttyClipboardWrite>(),
        );
        assert_type_layout(
            "GhosttyTerminalDesktopNotification",
            size_of::<GhosttyTerminalDesktopNotification>(),
            align_of::<GhosttyTerminalDesktopNotification>(),
        );
        assert_type_layout(
            "GhosttyTerminalProgramStatus",
            size_of::<GhosttyTerminalProgramStatus>(),
            align_of::<GhosttyTerminalProgramStatus>(),
        );
        assert_type_layout(
            "GhosttyBuffer",
            size_of::<GhosttyBuffer>(),
            align_of::<GhosttyBuffer>(),
        );
        assert_type_layout(
            "GhosttyStyleColor",
            size_of::<GhosttyStyleColor>(),
            align_of::<GhosttyStyleColor>(),
        );
        assert_type_layout(
            "GhosttyStyle",
            size_of::<GhosttyStyle>(),
            align_of::<GhosttyStyle>(),
        );
        assert_type_layout(
            "GhosttyPointCoordinate",
            size_of::<GhosttyPointCoordinate>(),
            align_of::<GhosttyPointCoordinate>(),
        );
        assert_type_layout(
            "GhosttyPoint",
            size_of::<GhosttyPoint>(),
            align_of::<GhosttyPoint>(),
        );
        assert_type_layout(
            "GhosttyGridRef",
            size_of::<GhosttyGridRef>(),
            align_of::<GhosttyGridRef>(),
        );
        assert_type_layout(
            "GhosttyRenderStateRowSelection",
            size_of::<GhosttyRenderStateRowSelection>(),
            align_of::<GhosttyRenderStateRowSelection>(),
        );
        assert_type_layout(
            "GhosttyRenderStateCursor",
            size_of::<GhosttyRenderStateCursor>(),
            align_of::<GhosttyRenderStateCursor>(),
        );
        assert_type_layout(
            "GhosttyRenderStateColors",
            size_of::<GhosttyRenderStateColors>(),
            align_of::<GhosttyRenderStateColors>(),
        );
        assert_type_layout(
            "GhosttySysImage",
            size_of::<GhosttySysImage>(),
            align_of::<GhosttySysImage>(),
        );
        assert_type_layout(
            "GhosttySelection",
            size_of::<GhosttySelection>(),
            align_of::<GhosttySelection>(),
        );
        assert_type_layout(
            "GhosttySelectionBuffer",
            size_of::<GhosttySelectionBuffer>(),
            align_of::<GhosttySelectionBuffer>(),
        );
        assert_type_layout(
            "GhosttyTerminalSelectWordOptions",
            size_of::<GhosttyTerminalSelectWordOptions>(),
            align_of::<GhosttyTerminalSelectWordOptions>(),
        );
        assert_type_layout(
            "GhosttyTerminalSelectLineOptions",
            size_of::<GhosttyTerminalSelectLineOptions>(),
            align_of::<GhosttyTerminalSelectLineOptions>(),
        );
        assert_type_layout(
            "GhosttyWriter",
            size_of::<GhosttyWriter>(),
            align_of::<GhosttyWriter>(),
        );
        assert_type_layout(
            "GhosttyMimeReader",
            size_of::<GhosttyMimeReader>(),
            align_of::<GhosttyMimeReader>(),
        );
        assert_type_layout(
            "GhosttyPaste",
            size_of::<GhosttyPaste>(),
            align_of::<GhosttyPaste>(),
        );
    }
}

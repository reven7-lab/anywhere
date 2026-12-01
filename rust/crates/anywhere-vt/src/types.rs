//! Public data types for terminal emulation, rendering, search, input, and links.

use std::fmt;

use crate::ffi;

/// Error returned by libghostty-vt operations.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VtError {
    pub code: i32,
}

impl VtError {
    pub fn is_no_value(self) -> bool {
        self.code == ffi::GHOSTTY_NO_VALUE
    }

    pub fn is_rejected(self) -> bool {
        self.code == ffi::GHOSTTY_REJECTED
    }

    pub fn is_unsupported(self) -> bool {
        self.code == ffi::GHOSTTY_UNSUPPORTED
    }
}

impl fmt::Display for VtError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let reason = match self.code {
            ffi::GHOSTTY_OUT_OF_MEMORY => "out of memory",
            ffi::GHOSTTY_INVALID_VALUE => "invalid value",
            ffi::GHOSTTY_OUT_OF_SPACE => "buffer too small",
            ffi::GHOSTTY_NO_VALUE => "no value",
            ffi::GHOSTTY_IO_ERROR => "I/O error",
            ffi::GHOSTTY_LIMIT_EXCEEDED => "limit exceeded",
            ffi::GHOSTTY_REJECTED => "rejected by safety check",
            ffi::GHOSTTY_UNSUPPORTED => "unsupported operation",
            _ => "unknown error",
        };
        write!(
            f,
            "libghostty-vt operation failed ({reason}, code {})",
            self.code
        )
    }
}

impl std::error::Error for VtError {}

/// Compile-time capability and version info of the linked libghostty-vt library.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct BuildInfo {
    pub major: usize,
    pub minor: usize,
    pub patch: usize,
    pub simd: bool,
    pub kitty_graphics: bool,
}

/// 24-bit RGB color.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
pub struct Rgb {
    pub r: u8,
    pub g: u8,
    pub b: u8,
}

impl Rgb {
    pub const fn new(r: u8, g: u8, b: u8) -> Self {
        Self { r, g, b }
    }
}

impl From<ffi::GhosttyColorRgb> for Rgb {
    fn from(c: ffi::GhosttyColorRgb) -> Self {
        Self {
            r: c.r,
            g: c.g,
            b: c.b,
        }
    }
}

impl From<Rgb> for ffi::GhosttyColorRgb {
    fn from(c: Rgb) -> Self {
        Self {
            r: c.r,
            g: c.g,
            b: c.b,
        }
    }
}

/// Active screen buffer.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TerminalScreen {
    Primary,
    Alternate,
}

/// Terminal color scheme reported in response to CSI ? 996 n.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ColorScheme {
    Light,
    Dark,
}

/// Scrollbar dimensions in rows.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct ScrollbarState {
    pub total: u64,
    pub offset: u64,
    pub len: u64,
}

/// Viewport scrolling command.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ScrollViewport {
    Top,
    Bottom,
    /// Negative scrolls up into scrollback, positive scrolls down toward active area.
    Delta(isize),
    /// Absolute row offset from the top of scrollback.
    Row(usize),
    /// Signed number of semantic prompts to jump.
    DeltaPrompt(isize),
}

/// Default terminal colors and optional 256-color palette override.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalTheme {
    pub foreground: Rgb,
    pub background: Rgb,
    pub cursor: Option<Rgb>,
    pub palette: Option<Box<[Rgb; 256]>>,
}

/// Program status state reported via OSC 7501.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProgramStatusState {
    Idle,
    Working,
    Done,
    Blocked,
    Error,
    Clear,
}

/// Reason a program is blocked in an OSC 7501 status report.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ProgramStatusKind {
    None,
    Permission,
    Question,
    Auth,
}

/// Structured OSC 7501 program status report.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProgramStatusEvent {
    pub state: ProgramStatusState,
    pub kind: ProgramStatusKind,
    /// Percentage from 0 to 100, or `None` when omitted / indeterminate.
    pub progress: Option<u8>,
    pub id: String,
    pub app: String,
    pub title: String,
    pub message: String,
}

/// Target clipboard slot for clipboard write requests.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ClipboardLocation {
    Standard,
    Selection,
    Primary,
}

/// One MIME representation in an OSC 52 / OSC 5522 clipboard write.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ClipboardItem {
    pub mime: String,
    pub data: Vec<u8>,
}

/// Clipboard write event emitted by the running program (e.g. OSC 52).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ClipboardWriteEvent {
    pub location: ClipboardLocation,
    pub items: Vec<ClipboardItem>,
    pub clear: bool,
    pub program_name: String,
}

impl ClipboardWriteEvent {
    /// Returns the first UTF-8 `text/plain` item if present.
    pub fn text(&self) -> Option<&str> {
        let item = self
            .items
            .iter()
            .find(|item| item.mime == "text/plain" || item.mime.starts_with("text/plain;"))
            .or_else(|| self.items.first())?;
        std::str::from_utf8(&item.data).ok()
    }
}

/// Desktop notification emitted via OSC 9 or OSC 777.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopNotification {
    pub title: String,
    pub body: String,
}

/// Dirty classification of an incremental render state update.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DirtyKind {
    Clean,
    Partial,
    Full,
}

/// Visual shape of the terminal cursor.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CursorStyle {
    Bar,
    Block,
    Underline,
    BlockHollow,
}

/// Cursor rendering metadata for a frame.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CursorState {
    pub visible: bool,
    pub blinking: bool,
    pub password_input: bool,
    pub style: CursorStyle,
    /// `(col, row)` within the visible viewport, or `None` if scrolled out of view.
    pub viewport_pos: Option<(u16, u16)>,
    pub wide_tail: bool,
}

/// Underline decoration style of a styled run.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
pub enum UnderlineStyle {
    #[default]
    None,
    Single,
    Double,
    Curly,
    Dotted,
    Dashed,
}

/// Resolved visual style of a terminal cell or merged run.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Default)]
pub struct CellStyle {
    pub fg: Option<Rgb>,
    pub bg: Option<Rgb>,
    pub underline_color: Option<Rgb>,
    pub underline: UnderlineStyle,
    pub bold: bool,
    pub italic: bool,
    pub faint: bool,
    pub blink: bool,
    pub inverse: bool,
    pub invisible: bool,
    pub strikethrough: bool,
    pub overline: bool,
}

/// Inclusive column range selected on a single viewport row.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SelectionRange {
    pub row: u16,
    pub start_col: u16,
    pub end_col: u16,
}

/// Compact contiguous run of cells sharing identical visual style and hyperlink.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StyledRun {
    pub start_col: u16,
    pub col_width: u16,
    pub text: String,
    pub style: CellStyle,
    /// Index into `TerminalFrameDelta::hyperlinks` when this run is part of an OSC 8 link.
    pub hyperlink_id: Option<u32>,
    /// True when each grapheme in this run occupies 2 terminal cells (CJK / Emoji).
    pub wide: bool,
    /// True when this run holds a single multi-codepoint grapheme cluster (e.g. ZWJ / combining).
    pub grapheme: bool,
}

/// One dirty row in a `TerminalFrameDelta`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DirtyRow {
    pub y: u16,
    pub wrapped: bool,
    pub selection: Option<SelectionRange>,
    pub runs: Vec<StyledRun>,
}

/// Drawing layer of an image placement relative to terminal backgrounds and text.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub enum ImageLayer {
    BelowBackground,
    BelowText,
    AboveText,
}

/// Kind of Kitty graphics placement reported by render state.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KittyPlacementKind {
    Virtual,
    Relative,
    Fixed,
}

/// Positioned image placement within the viewport, ordered for bottom-up rendering.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ImagePlacement {
    pub image_id: u32,
    pub image_generation: u64,
    pub placement_id: u32,
    pub kind: KittyPlacementKind,
    pub layer: ImageLayer,
    pub z: i32,
    pub viewport_col: i32,
    pub viewport_row: i32,
    pub grid_cols: u32,
    pub grid_rows: u32,
    pub cell_offset_x: u32,
    pub cell_offset_y: u32,
    pub pixel_width: u32,
    pub pixel_height: u32,
    pub source_x: u32,
    pub source_y: u32,
    pub source_width: u32,
    pub source_height: u32,
}

/// Decoded RGBA8888 image frame ready for texture upload.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KittyImageFrame {
    pub image_id: u32,
    pub generation: u64,
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
}

/// Incremental search execution status.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SearchStatus {
    Running,
    FeedRequired,
    Complete,
}

/// Viewport scrolling policy when selecting search matches.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SearchScrollPolicy {
    IfNeeded,
    None,
}

/// Highlight span for a search match clipped to a single viewport row.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct SearchHighlight {
    pub row: u16,
    pub start_col: u16,
    pub end_col: u16,
    pub is_selected: bool,
}

/// Zero-based cell position within the visible viewport.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ViewportPos {
    pub col: u16,
    pub row: u16,
}

impl ViewportPos {
    pub const fn new(col: u16, row: u16) -> Self {
        Self { col, row }
    }
}

/// Direction/motion used to adjust an active selection's logical end endpoint.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SelectionAdjust {
    Left,
    Right,
    Up,
    Down,
    Home,
    End,
    PageUp,
    PageDown,
    BeginningOfLine,
    EndOfLine,
}

/// Snapshot of the terminal's incremental search state.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SearchState {
    pub query: Option<String>,
    pub status: SearchStatus,
    pub total_matches: usize,
    pub selected_index: Option<usize>,
    pub viewport_highlights: Vec<SearchHighlight>,
}

/// Incremental render frame extracted from `GhosttyRenderState`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalFrameDelta {
    pub dirty: DirtyKind,
    pub cols: u16,
    pub rows: u16,
    pub default_fg: Rgb,
    pub default_bg: Rgb,
    pub cursor_color: Option<Rgb>,
    pub cursor: CursorState,
    pub dirty_rows: Vec<DirtyRow>,
    pub hyperlinks: Vec<String>,
    pub selection_ranges: Vec<SelectionRange>,
    pub search_matches: Vec<SearchHighlight>,
    pub scroll_offset: u64,
    pub total_lines: u64,
    pub is_alt_screen: bool,
    pub image_placements_generation: u64,
    pub image_placements: Vec<ImagePlacement>,
    pub kitty_frames: Vec<KittyImageFrame>,
    pub removed_image_ids: Vec<u32>,
}

/// Key event action.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KeyAction {
    Release,
    Press,
    Repeat,
}

/// Keyboard modifier bitmask matching libghostty-vt `GhosttyMods`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct Modifiers(u16);

impl Modifiers {
    pub const NONE: Self = Self(0);
    pub const SHIFT: Self = Self(1 << 0);
    pub const CTRL: Self = Self(1 << 1);
    pub const ALT: Self = Self(1 << 2);
    pub const SUPER: Self = Self(1 << 3);
    pub const CAPS_LOCK: Self = Self(1 << 4);
    pub const NUM_LOCK: Self = Self(1 << 5);

    pub const fn from_bits(bits: u16) -> Self {
        Self(bits)
    }

    pub const fn bits(self) -> u16 {
        self.0
    }

    pub const fn union(self, other: Self) -> Self {
        Self(self.0 | other.0)
    }

    pub const fn contains(self, other: Self) -> bool {
        (self.0 & other.0) == other.0
    }
}

impl std::ops::BitOr for Modifiers {
    type Output = Self;

    fn bitor(self, rhs: Self) -> Self::Output {
        self.union(rhs)
    }
}

/// Physical key codes matching libghostty-vt `GhosttyKey`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum KeyCode {
    Unidentified,
    Backquote,
    Backslash,
    BracketLeft,
    BracketRight,
    Comma,
    Digit0,
    Digit1,
    Digit2,
    Digit3,
    Digit4,
    Digit5,
    Digit6,
    Digit7,
    Digit8,
    Digit9,
    Equal,
    A,
    B,
    C,
    D,
    E,
    F,
    G,
    H,
    I,
    J,
    K,
    L,
    M,
    N,
    O,
    P,
    Q,
    R,
    S,
    T,
    U,
    V,
    W,
    X,
    Y,
    Z,
    Minus,
    Period,
    Quote,
    Semicolon,
    Slash,
    Backspace,
    Enter,
    Space,
    Tab,
    Delete,
    End,
    Home,
    Insert,
    PageDown,
    PageUp,
    ArrowDown,
    ArrowLeft,
    ArrowRight,
    ArrowUp,
    Escape,
    F1,
    F2,
    F3,
    F4,
    F5,
    F6,
    F7,
    F8,
    F9,
    F10,
    F11,
    F12,
    Raw(i32),
}

impl KeyCode {
    pub(crate) fn to_raw(self) -> std::ffi::c_int {
        match self {
            Self::Unidentified => 0,
            Self::Backquote => 1,
            Self::Backslash => 2,
            Self::BracketLeft => 3,
            Self::BracketRight => 4,
            Self::Comma => 5,
            Self::Digit0 => 6,
            Self::Digit1 => 7,
            Self::Digit2 => 8,
            Self::Digit3 => 9,
            Self::Digit4 => 10,
            Self::Digit5 => 11,
            Self::Digit6 => 12,
            Self::Digit7 => 13,
            Self::Digit8 => 14,
            Self::Digit9 => 15,
            Self::Equal => 16,
            Self::A => 20,
            Self::B => 21,
            Self::C => 22,
            Self::D => 23,
            Self::E => 24,
            Self::F => 25,
            Self::G => 26,
            Self::H => 27,
            Self::I => 28,
            Self::J => 29,
            Self::K => 30,
            Self::L => 31,
            Self::M => 32,
            Self::N => 33,
            Self::O => 34,
            Self::P => 35,
            Self::Q => 36,
            Self::R => 37,
            Self::S => 38,
            Self::T => 39,
            Self::U => 40,
            Self::V => 41,
            Self::W => 42,
            Self::X => 43,
            Self::Y => 44,
            Self::Z => 45,
            Self::Minus => 46,
            Self::Period => 47,
            Self::Quote => 48,
            Self::Semicolon => 49,
            Self::Slash => 50,
            Self::Backspace => 53,
            Self::Enter => 58,
            Self::Space => 63,
            Self::Tab => 64,
            Self::Delete => 68,
            Self::End => 69,
            Self::Home => 71,
            Self::Insert => 72,
            Self::PageDown => 73,
            Self::PageUp => 74,
            Self::ArrowDown => 75,
            Self::ArrowLeft => 76,
            Self::ArrowRight => 77,
            Self::ArrowUp => 78,
            Self::Escape => 120,
            Self::F1 => 121,
            Self::F2 => 122,
            Self::F3 => 123,
            Self::F4 => 124,
            Self::F5 => 125,
            Self::F6 => 126,
            Self::F7 => 127,
            Self::F8 => 128,
            Self::F9 => 129,
            Self::F10 => 130,
            Self::F11 => 131,
            Self::F12 => 132,
            Self::Raw(v) => v,
        }
    }
}

/// Key event payload to encode against a terminal's active input modes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct KeyInput {
    pub action: KeyAction,
    pub key: KeyCode,
    pub mods: Modifiers,
    pub consumed_mods: Modifiers,
    pub composing: bool,
    pub text: Option<String>,
    pub unshifted_codepoint: u32,
}

impl KeyInput {
    pub fn press(key: KeyCode) -> Self {
        Self {
            action: KeyAction::Press,
            key,
            mods: Modifiers::NONE,
            consumed_mods: Modifiers::NONE,
            composing: false,
            text: None,
            unshifted_codepoint: 0,
        }
    }

    pub fn with_action(mut self, action: KeyAction) -> Self {
        self.action = action;
        self
    }

    pub fn with_mods(mut self, mods: Modifiers) -> Self {
        self.mods = mods;
        self
    }

    pub fn with_consumed_mods(mut self, mods: Modifiers) -> Self {
        self.consumed_mods = mods;
        self
    }

    pub fn with_composing(mut self, composing: bool) -> Self {
        self.composing = composing;
        self
    }

    pub fn with_text(mut self, text: impl Into<String>) -> Self {
        self.text = Some(text.into());
        self
    }

    pub fn with_unshifted(mut self, ch: char) -> Self {
        self.unshifted_codepoint = ch as u32;
        self
    }
}

/// Source of a paste operation.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PasteSource {
    Clipboard,
    Text,
}

/// Focus reporting event for DEC mode 1004.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FocusEvent {
    Gained,
    Lost,
}

/// Terminator byte used to end an OSC sequence.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OscTerminator {
    St,
    Bel,
}

/// Parsed standalone OSC command.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum OscCommand {
    Invalid,
    ChangeWindowTitle(String),
    ClipboardContents,
    ReportPwd,
    HyperlinkStart,
    HyperlinkEnd,
    ProgramStatus,
    Unknown {
        content: Vec<u8>,
        truncated: bool,
        terminator: OscTerminator,
    },
    Other(i32),
}

/// Optional context used to qualify and validate clickable terminal addresses.
#[derive(Debug, Clone, Copy, Default)]
pub struct LinkContext<'a> {
    /// Current machine name used to qualify bare terminal addresses like `t7`.
    pub current_machine: Option<&'a str>,
    /// Optional set of live qualified terminal addresses; when `Some`, only known addresses match.
    pub known_terminals: Option<&'a [&'a str]>,
}

/// Parsed remote or local file path target with optional line/range and column coordinates.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FilePathTarget {
    pub path: String,
    pub line: Option<u32>,
    pub end_line: Option<u32>,
    pub column: Option<u32>,
}

/// Parsed terminal address target (e.g. `t7` or `machine/t7`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalAddressTarget {
    pub machine: Option<String>,
    pub terminal_id: String,
    pub qualified: String,
}

/// Clickable target recognized in terminal output.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LinkTarget {
    Osc8Hyperlink(String),
    Url(String),
    FilePath(FilePathTarget),
    TerminalAddress(TerminalAddressTarget),
}

/// Viewport hit-test result including the matched text and highlight spans across wrapped rows.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LinkHit {
    pub target: LinkTarget,
    pub raw_text: String,
    pub spans: Vec<SelectionRange>,
}

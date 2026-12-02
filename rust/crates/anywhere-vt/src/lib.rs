//! Safe Rust wrapper around the libghostty-vt C ABI.

mod ffi;
mod input;
mod kitty;
mod links;
mod render;
mod search;
mod selection;
mod types;

pub use input::{OscParser, encode_focus, encode_paste_bytes, paste_is_safe};
pub use links::detect_clickable_target;
pub use types::*;

use std::ffi::{CStr, c_int, c_void};
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr;

const MAX_CLIPBOARD_WRITE_BYTES: usize = 1 << 20;

/// Returns the version string reported by the linked libghostty-vt archive.
pub fn library_version() -> &'static str {
    // SAFETY: ghostty_version returns a static, non-null, NUL-terminated UTF-8 version string.
    let ptr = unsafe { ffi::ghostty_version() };
    assert!(!ptr.is_null(), "ghostty_version returned null");
    unsafe { CStr::from_ptr(ptr) }
        .to_str()
        .expect("ghostty_version returned non-UTF-8 text")
}

/// Queries compile-time build metadata from the linked libghostty-vt archive.
pub fn build_info() -> Result<BuildInfo, VtError> {
    let mut major: usize = 0;
    let mut minor: usize = 0;
    let mut patch: usize = 0;
    let mut simd = false;
    let mut kitty_graphics = false;

    check(unsafe {
        ffi::ghostty_build_info(
            ffi::GHOSTTY_BUILD_INFO_VERSION_MAJOR,
            (&raw mut major).cast(),
        )
    })?;
    check(unsafe {
        ffi::ghostty_build_info(
            ffi::GHOSTTY_BUILD_INFO_VERSION_MINOR,
            (&raw mut minor).cast(),
        )
    })?;
    check(unsafe {
        ffi::ghostty_build_info(
            ffi::GHOSTTY_BUILD_INFO_VERSION_PATCH,
            (&raw mut patch).cast(),
        )
    })?;
    check(unsafe {
        ffi::ghostty_build_info(ffi::GHOSTTY_BUILD_INFO_SIMD, (&raw mut simd).cast())
    })?;
    check(unsafe {
        ffi::ghostty_build_info(
            ffi::GHOSTTY_BUILD_INFO_KITTY_GRAPHICS,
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

struct CallbackState {
    cols: u16,
    rows: u16,
    cell_width_px: u32,
    cell_height_px: u32,
    color_scheme: ColorScheme,
    render_held: bool,
    bell_count: u64,
    replies: Vec<u8>,
    program_status: Vec<ProgramStatusEvent>,
    clipboard_writes: Vec<ClipboardWriteEvent>,
    notifications: Vec<DesktopNotification>,
}

/// Safe, owned virtual terminal emulator backed by libghostty-vt.
pub struct VtTerminal {
    raw: ffi::GhosttyTerminal,
    render: Option<render::RenderState>,
    search: Option<search::SearchHandle>,
    // Heap-pinned userdata passed to C callbacks; freed in Drop after ghostty_terminal_free.
    callbacks: *mut CallbackState,
}

// SAFETY: Every mutation requires `&mut self` and the underlying handle is uniquely owned.
unsafe impl Send for VtTerminal {}

impl VtTerminal {
    pub fn new(cols: u16, rows: u16) -> Result<Self, VtError> {
        kitty::ensure_png_decoder_installed();
        let mut raw: ffi::GhosttyTerminal = ptr::null_mut();
        check(unsafe { ffi::ghostty_terminal_new(ptr::null(), &raw mut raw, cols, rows) })?;

        let callbacks = Box::into_raw(Box::new(CallbackState {
            cols,
            rows,
            cell_width_px: 8,
            cell_height_px: 16,
            color_scheme: ColorScheme::Dark,
            render_held: false,
            bell_count: 0,
            replies: Vec::new(),
            program_status: Vec::new(),
            clipboard_writes: Vec::new(),
            notifications: Vec::new(),
        }));

        let mut term = Self {
            raw,
            render: None,
            search: None,
            callbacks,
        };
        if let Err(err) = term.install_callbacks() {
            // Drop frees terminal first and then callbacks cleanly.
            drop(term);
            return Err(err);
        }
        Ok(term)
    }

    pub(crate) fn raw_handle(&self) -> ffi::GhosttyTerminal {
        self.raw
    }

    fn install_callbacks(&mut self) -> Result<(), VtError> {
        unsafe {
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_USERDATA,
                self.callbacks.cast(),
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_WRITE_PTY,
                on_write_pty as ffi::GhosttyTerminalWritePtyFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_BELL,
                on_bell as ffi::GhosttyTerminalBellFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_TITLE_CHANGED,
                on_title_changed as ffi::GhosttyTerminalTitleChangedFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_PWD_CHANGED,
                on_pwd_changed as ffi::GhosttyTerminalPwdChangedFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_SIZE,
                on_size as ffi::GhosttyTerminalSizeFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_COLOR_SCHEME,
                on_color_scheme as ffi::GhosttyTerminalColorSchemeFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE,
                on_clipboard_write as ffi::GhosttyTerminalClipboardWriteFn as *const c_void,
            ))?;
            let max_clipboard = MAX_CLIPBOARD_WRITE_BYTES;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE_MAX_BYTES,
                (&raw const max_clipboard).cast(),
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_DESKTOP_NOTIFICATION,
                on_desktop_notification as ffi::GhosttyTerminalDesktopNotificationFn
                    as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_RENDER_HOLD,
                on_render_hold as ffi::GhosttyTerminalRenderHoldFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_RESET,
                on_reset as ffi::GhosttyTerminalResetFn as *const c_void,
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_PROGRAM_STATUS,
                on_program_status as ffi::GhosttyTerminalProgramStatusFn as *const c_void,
            ))?;
        }
        Ok(())
    }

    fn state(&self) -> &CallbackState {
        // SAFETY: `self.callbacks` is exclusively owned by `self` and lives until `Drop`.
        unsafe { &*self.callbacks }
    }

    fn state_mut(&mut self) -> &mut CallbackState {
        // SAFETY: `&mut self` guarantees exclusive access.
        unsafe { &mut *self.callbacks }
    }

    /// Feeds raw VT output bytes into the emulator.
    pub fn write(&mut self, bytes: &[u8]) {
        if bytes.is_empty() {
            return;
        }
        unsafe { ffi::ghostty_terminal_vt_write(self.raw, bytes.as_ptr(), bytes.len()) };
    }

    /// Resizes the terminal grid and pixel cell geometry.
    pub fn resize(
        &mut self,
        cols: u16,
        rows: u16,
        cell_width_px: u32,
        cell_height_px: u32,
    ) -> Result<(), VtError> {
        check(unsafe {
            ffi::ghostty_terminal_resize(self.raw, cols, rows, cell_width_px, cell_height_px)
        })?;
        let state = self.state_mut();
        state.cols = cols;
        state.rows = rows;
        state.cell_width_px = cell_width_px;
        state.cell_height_px = cell_height_px;
        Ok(())
    }

    /// Performs a full terminal reset (RIS).
    pub fn reset(&mut self) {
        unsafe { ffi::ghostty_terminal_reset(self.raw) };
    }

    /// Current terminal width in cells.
    pub fn cols(&self) -> u16 {
        let mut cols: u16 = 0;
        let _ = unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_COLS,
                (&raw mut cols).cast(),
            )
        };
        cols
    }

    /// Current terminal height in cells.
    pub fn rows(&self) -> u16 {
        let mut rows: u16 = 0;
        let _ = unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_ROWS,
                (&raw mut rows).cast(),
            )
        };
        rows
    }

    /// Returns whether the primary or alternate screen buffer is currently active.
    pub fn active_screen(&self) -> TerminalScreen {
        let mut screen: c_int = ffi::GHOSTTY_TERMINAL_SCREEN_PRIMARY;
        let _ = unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN,
                (&raw mut screen).cast(),
            )
        };
        if screen == ffi::GHOSTTY_TERMINAL_SCREEN_ALTERNATE {
            TerminalScreen::Alternate
        } else {
            TerminalScreen::Primary
        }
    }

    /// Reads the current scrollbar dimensions (total rows, viewport offset, visible rows).
    pub fn scrollbar(&self) -> Result<ScrollbarState, VtError> {
        let mut raw = ffi::GhosttyTerminalScrollbar::default();
        check(unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_SCROLLBAR,
                (&raw mut raw).cast(),
            )
        })?;
        Ok(ScrollbarState {
            total: raw.total,
            offset: raw.offset,
            len: raw.len,
        })
    }

    /// Scrolls the terminal viewport.
    pub fn scroll_viewport(&mut self, command: ScrollViewport) -> Result<(), VtError> {
        let behavior = match command {
            ScrollViewport::Top => ffi::GhosttyTerminalScrollViewport {
                tag: ffi::GHOSTTY_TERMINAL_SCROLL_VIEWPORT_TOP,
                value: ffi::GhosttyTerminalScrollViewportValue { _padding: [0; 2] },
            },
            ScrollViewport::Bottom => ffi::GhosttyTerminalScrollViewport {
                tag: ffi::GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM,
                value: ffi::GhosttyTerminalScrollViewportValue { _padding: [0; 2] },
            },
            ScrollViewport::Delta(delta) => ffi::GhosttyTerminalScrollViewport {
                tag: ffi::GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA,
                value: ffi::GhosttyTerminalScrollViewportValue { delta },
            },
            ScrollViewport::Row(row) => ffi::GhosttyTerminalScrollViewport {
                tag: ffi::GHOSTTY_TERMINAL_SCROLL_VIEWPORT_ROW,
                value: ffi::GhosttyTerminalScrollViewportValue { row },
            },
            ScrollViewport::DeltaPrompt(delta_prompt) => ffi::GhosttyTerminalScrollViewport {
                tag: ffi::GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA_PROMPT,
                value: ffi::GhosttyTerminalScrollViewportValue { delta_prompt },
            },
        };
        check(unsafe { ffi::ghostty_terminal_scroll_viewport(self.raw, behavior) })
    }

    /// Returns the terminal window title set via OSC 0/2.
    pub fn title(&self) -> String {
        let mut s = ffi::GhosttyString {
            ptr: ptr::null(),
            len: 0,
        };
        let res = unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_TITLE,
                (&raw mut s).cast(),
            )
        };
        if res == ffi::GHOSTTY_SUCCESS {
            unsafe { ffi::ghostty_string_to_owned(s) }
        } else {
            String::new()
        }
    }

    /// Returns the terminal working directory reported via OSC 7 / OSC 9 / OSC 1337.
    pub fn pwd(&self) -> String {
        let mut s = ffi::GhosttyString {
            ptr: ptr::null(),
            len: 0,
        };
        let res = unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_PWD,
                (&raw mut s).cast(),
            )
        };
        if res == ffi::GHOSTTY_SUCCESS {
            unsafe { ffi::ghostty_string_to_owned(s) }
        } else {
            String::new()
        }
    }

    /// Queries a DEC private (`ansi = false`) or ANSI (`ansi = true`) terminal mode.
    pub fn mode(&self, number: u16, ansi: bool) -> Result<bool, VtError> {
        let mut cfg = ffi::GhosttyTerminalModeConfig {
            mode: ffi::ghostty_mode_new(number, ansi),
            value: false,
        };
        check(unsafe {
            ffi::ghostty_terminal_get(
                self.raw,
                ffi::GHOSTTY_TERMINAL_DATA_MODE,
                (&raw mut cfg).cast(),
            )
        })?;
        Ok(cfg.value)
    }

    /// Sets a DEC private (`ansi = false`) or ANSI (`ansi = true`) terminal mode.
    pub fn set_mode(&mut self, number: u16, ansi: bool, enabled: bool) -> Result<(), VtError> {
        let cfg = ffi::GhosttyTerminalModeConfig {
            mode: ffi::ghostty_mode_new(number, ansi),
            value: enabled,
        };
        check(unsafe {
            ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_MODE,
                (&raw const cfg).cast(),
            )
        })
    }

    /// Sets the light/dark color scheme reported to `CSI ? 996 n` queries.
    pub fn set_color_scheme(&mut self, scheme: ColorScheme) {
        self.state_mut().color_scheme = scheme;
    }

    /// Applies default foreground, background, optional cursor color, and optional 256-color palette.
    pub fn set_theme(&mut self, theme: &TerminalTheme) -> Result<(), VtError> {
        let fg: ffi::GhosttyColorRgb = theme.foreground.into();
        let bg: ffi::GhosttyColorRgb = theme.background.into();
        unsafe {
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND,
                (&raw const fg).cast(),
            ))?;
            check(ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND,
                (&raw const bg).cast(),
            ))?;
            if let Some(cursor) = theme.cursor {
                let c: ffi::GhosttyColorRgb = cursor.into();
                check(ffi::ghostty_terminal_set(
                    self.raw,
                    ffi::GHOSTTY_TERMINAL_OPT_COLOR_CURSOR,
                    (&raw const c).cast(),
                ))?;
            } else {
                check(ffi::ghostty_terminal_set(
                    self.raw,
                    ffi::GHOSTTY_TERMINAL_OPT_COLOR_CURSOR,
                    ptr::null(),
                ))?;
            }
            if let Some(palette) = &theme.palette {
                let raw_palette: [ffi::GhosttyColorRgb; 256] =
                    std::array::from_fn(|i| palette[i].into());
                check(ffi::ghostty_terminal_set(
                    self.raw,
                    ffi::GHOSTTY_TERMINAL_OPT_COLOR_PALETTE,
                    raw_palette.as_ptr().cast(),
                ))?;
            }
        }
        Ok(())
    }

    /// True while synchronized output (DEC mode 2026) requests pausing redraws.
    pub fn render_held(&self) -> bool {
        self.state().render_held
    }

    /// Drains automatic emulator reply bytes generated during VT processing (e.g. DSR/DA/OSC 7501).
    pub fn drain_replies(&mut self) -> Vec<u8> {
        std::mem::take(&mut self.state_mut().replies)
    }

    /// Drains OSC 7501 program status reports received since the last drain.
    pub fn drain_program_status(&mut self) -> Vec<ProgramStatusEvent> {
        std::mem::take(&mut self.state_mut().program_status)
    }

    /// Drains OSC 52 / OSC 5522 clipboard write events received since the last drain.
    pub fn drain_clipboard_writes(&mut self) -> Vec<ClipboardWriteEvent> {
        std::mem::take(&mut self.state_mut().clipboard_writes)
    }

    /// Drains desktop notifications (OSC 9 / OSC 777) received since the last drain.
    pub fn drain_notifications(&mut self) -> Vec<DesktopNotification> {
        std::mem::take(&mut self.state_mut().notifications)
    }

    /// Returns and clears the count of BEL characters received since the last call.
    pub fn take_bell_count(&mut self) -> u64 {
        std::mem::take(&mut self.state_mut().bell_count)
    }

    /// Extracts incremental dirty-row render state since the previous extraction.
    pub fn extract_frame_delta(&mut self) -> Result<TerminalFrameDelta, VtError> {
        if self.render.is_none() {
            self.render = Some(render::RenderState::new()?);
        }
        let mut render = self.render.take().expect("render state initialized");
        let result = render.extract_delta(self);
        self.render = Some(render);
        result
    }

    /// Configures the Kitty graphics storage budget in bytes (`0` disables Kitty graphics).
    pub fn set_kitty_storage_limit(&mut self, max_bytes: u64) -> Result<(), VtError> {
        check(unsafe {
            ffi::ghostty_terminal_set(
                self.raw,
                ffi::GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_STORAGE_LIMIT,
                (&raw const max_bytes).cast(),
            )
        })
    }

    /// Returns the active screen's Kitty graphics storage generation counter.
    pub fn kitty_graphics_generation(&self) -> Result<u64, VtError> {
        let Some(graphics) = kitty::get_graphics(self.raw)? else {
            return Ok(0);
        };
        kitty::storage_generation(graphics)
    }

    /// Reads and decodes a specific Kitty image ID to RGBA8888 on demand.
    pub fn kitty_image_frame(&self, image_id: u32) -> Result<Option<KittyImageFrame>, VtError> {
        let Some(graphics) = kitty::get_graphics(self.raw)? else {
            return Ok(None);
        };
        kitty::read_image_frame(graphics, image_id)
    }

    /// Advances playing Kitty animations at monotonic clock `now_ms`, returning the next due timestamp.
    pub fn tick_animations(&mut self, now_ms: u64) -> Result<Option<u64>, VtError> {
        kitty::tick_animations(self.raw, now_ms)
    }

    fn ensure_search(&mut self) -> Result<&mut search::SearchHandle, VtError> {
        if self.search.is_none() {
            self.search = Some(search::SearchHandle::new(self.raw)?);
        }
        Ok(self.search.as_mut().expect("search handle initialized"))
    }

    /// Sets or clears the incremental search query.
    pub fn search_set_query(&mut self, query: Option<&str>) -> Result<(), VtError> {
        let search = self.ensure_search()?;
        search.set_query(query)
    }

    /// Configures viewport scrolling behavior when stepping through search matches.
    pub fn search_set_scroll_policy(&mut self, policy: SearchScrollPolicy) -> Result<(), VtError> {
        let search = self.ensure_search()?;
        search.set_scroll_policy(policy)
    }

    /// Feeds the latest terminal state into the incremental search engine.
    pub fn search_feed(&mut self) -> Result<(), VtError> {
        let search = self.ensure_search()?;
        search.feed()
    }

    /// Advances bounded incremental search work without scanning the terminal.
    pub fn search_tick(&mut self) -> Result<SearchStatus, VtError> {
        let search = self.ensure_search()?;
        search.tick()
    }

    /// Runs search feed/tick synchronously until caught up with the terminal.
    pub fn search_run(&mut self) -> Result<SearchStatus, VtError> {
        let search = self.ensure_search()?;
        search.run()
    }

    /// Selects the next match toward older content (scrolling if configured).
    pub fn search_select_next(&mut self) -> Result<bool, VtError> {
        let search = self.ensure_search()?;
        search.select_next()
    }

    /// Selects the previous match toward newer content (scrolling if configured).
    pub fn search_select_prev(&mut self) -> Result<bool, VtError> {
        let search = self.ensure_search()?;
        search.select_prev()
    }

    /// Returns the current search status, match count, selection index, and viewport highlights.
    pub fn search_state(&self) -> Result<SearchState, VtError> {
        match &self.search {
            Some(search) => search.snapshot(self),
            None => Ok(SearchState {
                query: None,
                status: SearchStatus::Complete,
                total_matches: 0,
                selected_index: None,
                viewport_highlights: Vec::new(),
            }),
        }
    }

    pub(crate) fn search_viewport_highlights(&self) -> Result<Vec<SearchHighlight>, VtError> {
        match &self.search {
            Some(search) => search.viewport_highlights(self),
            None => Ok(Vec::new()),
        }
    }

    /// Selects a linear or rectangular cell range between two viewport coordinates.
    pub fn select_cells(
        &mut self,
        start: ViewportPos,
        end: ViewportPos,
        rectangle: bool,
    ) -> Result<(), VtError> {
        selection::select_cells(self.raw, start, end, rectangle)
    }

    /// Selects the word under `pos`, returning `false` if no word exists there.
    pub fn select_word(&mut self, pos: ViewportPos) -> Result<bool, VtError> {
        selection::select_word(self.raw, pos)
    }

    /// Selects the logical line containing `pos`.
    pub fn select_line(&mut self, pos: ViewportPos) -> Result<bool, VtError> {
        selection::select_line(self.raw, pos)
    }

    /// Selects all selectable content on the active screen.
    pub fn select_all(&mut self) -> Result<bool, VtError> {
        selection::select_all(self.raw)
    }

    /// Selects semantic command output (OSC 133) under `pos`.
    pub fn select_output(&mut self, pos: ViewportPos) -> Result<bool, VtError> {
        selection::select_output(self.raw, pos)
    }

    /// Adjusts the active selection's logical end endpoint (Copy Mode motion).
    pub fn adjust_selection(&mut self, adjustment: SelectionAdjust) -> Result<bool, VtError> {
        selection::adjust_selection(self.raw, adjustment)
    }

    /// Clears the active selection, if any.
    pub fn clear_selection(&mut self) -> Result<(), VtError> {
        selection::clear_selection(self.raw)
    }

    /// Returns whether the active screen currently has a selection.
    pub fn has_selection(&self) -> bool {
        selection::has_selection(self.raw)
    }

    /// Formats the currently selected text as unwrapped, trimmed plain UTF-8 text.
    pub fn selected_text(&self) -> Result<Option<String>, VtError> {
        selection::selected_text(self.raw)
    }

    /// Encodes a key event into terminal escape sequences using the terminal's active modes.
    pub fn encode_key(&self, input: &KeyInput) -> Result<Vec<u8>, VtError> {
        input::encode_key_for_terminal(self.raw, input)
    }

    /// Encodes paste text using the terminal's current bracketed paste mode (DEC mode 2004).
    pub fn encode_paste(&self, text: &str) -> Result<Vec<u8>, VtError> {
        let bracketed = self.mode(2004, false).unwrap_or(false);
        input::encode_paste_bytes(text, bracketed)
    }

    /// Pastes text into the terminal according to its current modes; encoded output is queued in `drain_replies()`.
    pub fn paste_text(
        &mut self,
        text: &str,
        source: PasteSource,
        allow_unsafe: bool,
    ) -> Result<bool, VtError> {
        input::paste_into_terminal(self.raw, text, source, allow_unsafe)
    }

    /// Detects a clickable OSC 8 hyperlink, URL, remote file path, or terminal address at `pos`.
    pub fn hit_test_link(
        &self,
        pos: ViewportPos,
        ctx: &LinkContext<'_>,
    ) -> Result<Option<LinkHit>, VtError> {
        links::hit_test_viewport(self, pos, ctx)
    }

    /// Formats the active screen buffer as plain text.
    pub fn format_plain(&self) -> Result<String, VtError> {
        let mut formatter: ffi::GhosttyFormatter = ptr::null_mut();
        check(unsafe {
            ffi::ghostty_formatter_terminal_new(ptr::null(), &raw mut formatter, self.raw)
        })?;

        let mut buf: *mut u8 = ptr::null_mut();
        let mut len: usize = 0;
        let result = unsafe {
            ffi::ghostty_formatter_format_alloc(formatter, ptr::null(), &raw mut buf, &raw mut len)
        };
        unsafe { ffi::ghostty_formatter_free(formatter) };
        check(result)?;

        let text = if buf.is_null() || len == 0 {
            String::new()
        } else {
            let slice = unsafe { std::slice::from_raw_parts(buf, len) };
            let s = String::from_utf8_lossy(slice).into_owned();
            unsafe { ffi::ghostty_free(ptr::null(), buf, len) };
            s
        };
        Ok(text)
    }
}

impl Drop for VtTerminal {
    fn drop(&mut self) {
        // Free dependent render/search handles before the terminal, then free pinned callback state.
        self.search = None;
        self.render = None;
        unsafe {
            ffi::ghostty_terminal_free(self.raw);
            drop(Box::from_raw(self.callbacks));
        }
    }
}

pub(crate) fn check(code: c_int) -> Result<(), VtError> {
    if code == ffi::GHOSTTY_SUCCESS {
        Ok(())
    } else {
        Err(VtError { code })
    }
}

// ---- C callbacks (never unwind across FFI) ----

unsafe extern "C" fn on_write_pty(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    data: *const u8,
    len: usize,
) {
    if userdata.is_null() || data.is_null() || len == 0 {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        let bytes = unsafe { std::slice::from_raw_parts(data, len) };
        state.replies.extend_from_slice(bytes);
    }));
}

unsafe extern "C" fn on_bell(_terminal: ffi::GhosttyTerminal, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        state.bell_count = state.bell_count.saturating_add(1);
    }));
}

unsafe extern "C" fn on_title_changed(_terminal: ffi::GhosttyTerminal, _userdata: *mut c_void) {}

unsafe extern "C" fn on_pwd_changed(_terminal: ffi::GhosttyTerminal, _userdata: *mut c_void) {}

unsafe extern "C" fn on_reset(_terminal: ffi::GhosttyTerminal, userdata: *mut c_void) {
    if userdata.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        state.render_held = false;
    }));
}

unsafe extern "C" fn on_render_hold(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    held: bool,
) {
    if userdata.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        state.render_held = held;
    }));
}

unsafe extern "C" fn on_size(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    out_size: *mut ffi::GhosttySizeReportSize,
) -> bool {
    if userdata.is_null() || out_size.is_null() {
        return false;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &*userdata.cast::<CallbackState>() };
        unsafe {
            *out_size = ffi::GhosttySizeReportSize {
                rows: state.rows,
                columns: state.cols,
                cell_width: state.cell_width_px,
                cell_height: state.cell_height_px,
            };
        }
        true
    }))
    .unwrap_or(false)
}

unsafe extern "C" fn on_color_scheme(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    out_scheme: *mut c_int,
) -> bool {
    if userdata.is_null() || out_scheme.is_null() {
        return false;
    }
    catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &*userdata.cast::<CallbackState>() };
        unsafe {
            *out_scheme = match state.color_scheme {
                ColorScheme::Light => ffi::GHOSTTY_COLOR_SCHEME_LIGHT,
                ColorScheme::Dark => ffi::GHOSTTY_COLOR_SCHEME_DARK,
            };
        }
        true
    }))
    .unwrap_or(false)
}

unsafe extern "C" fn on_clipboard_write(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    write: *const ffi::GhosttyClipboardWrite,
) {
    if userdata.is_null() || write.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        let req = unsafe { &*write };
        let location = match req.location {
            ffi::GHOSTTY_CLIPBOARD_LOCATION_STANDARD => ClipboardLocation::Standard,
            ffi::GHOSTTY_CLIPBOARD_LOCATION_SELECTION => ClipboardLocation::Selection,
            ffi::GHOSTTY_CLIPBOARD_LOCATION_PRIMARY => ClipboardLocation::Primary,
            _ => ClipboardLocation::Standard,
        };
        let program_name = unsafe { ffi::ghostty_string_to_owned(req.name) };
        let mut items = Vec::new();
        let clear = req.contents_len == 0;
        if !clear && !req.contents.is_null() {
            let raw_items = unsafe { std::slice::from_raw_parts(req.contents, req.contents_len) };
            let mut total_bytes = 0usize;
            for item in raw_items {
                total_bytes = total_bytes.saturating_add(item.data.len);
                if total_bytes > MAX_CLIPBOARD_WRITE_BYTES {
                    return;
                }
                items.push(ClipboardItem {
                    mime: unsafe { ffi::ghostty_string_to_owned(item.mime) },
                    data: unsafe { ffi::ghostty_string_to_bytes(item.data) },
                });
            }
        }
        state.clipboard_writes.push(ClipboardWriteEvent {
            location,
            items,
            clear,
            program_name,
        });
        if let Some(reply_fn) = req.reply {
            let reply = ffi::GhosttyClipboardWriteReply {
                size: std::mem::size_of::<ffi::GhosttyClipboardWriteReply>(),
                result: ffi::GHOSTTY_CLIPBOARD_WRITE_RESULT_SUCCESS,
                remember: false,
            };
            unsafe { reply_fn(write, &raw const reply) };
        }
    }));
}

unsafe extern "C" fn on_desktop_notification(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    notification: *const ffi::GhosttyTerminalDesktopNotification,
) {
    if userdata.is_null() || notification.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        let note = unsafe { &*notification };
        state.notifications.push(DesktopNotification {
            title: unsafe { ffi::ghostty_string_to_owned(note.title) },
            body: unsafe { ffi::ghostty_string_to_owned(note.body) },
        });
    }));
}

unsafe extern "C" fn on_program_status(
    _terminal: ffi::GhosttyTerminal,
    userdata: *mut c_void,
    report: *const ffi::GhosttyTerminalProgramStatus,
) {
    if userdata.is_null() || report.is_null() {
        return;
    }
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let state = unsafe { &mut *userdata.cast::<CallbackState>() };
        let r = unsafe { &*report };
        let status_state = match r.state {
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_IDLE => ProgramStatusState::Idle,
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_WORKING => ProgramStatusState::Working,
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_DONE => ProgramStatusState::Done,
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_BLOCKED => ProgramStatusState::Blocked,
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_ERROR => ProgramStatusState::Error,
            ffi::GHOSTTY_PROGRAM_STATUS_STATE_CLEAR => ProgramStatusState::Clear,
            _ => return,
        };
        let kind = match r.kind {
            ffi::GHOSTTY_PROGRAM_STATUS_KIND_NONE => ProgramStatusKind::None,
            ffi::GHOSTTY_PROGRAM_STATUS_KIND_PERMISSION => ProgramStatusKind::Permission,
            ffi::GHOSTTY_PROGRAM_STATUS_KIND_QUESTION => ProgramStatusKind::Question,
            ffi::GHOSTTY_PROGRAM_STATUS_KIND_AUTH => ProgramStatusKind::Auth,
            _ => ProgramStatusKind::None,
        };
        let progress = if (0..=100).contains(&r.progress) {
            Some(r.progress as u8)
        } else {
            None
        };
        state.program_status.push(ProgramStatusEvent {
            state: status_state,
            kind,
            progress,
            id: unsafe { ffi::ghostty_string_to_owned(r.id) },
            app: unsafe { ffi::ghostty_string_to_owned(r.app) },
            title: unsafe { ffi::ghostty_string_to_owned(r.title) },
            message: unsafe { ffi::ghostty_string_to_owned(r.message) },
        });
    }));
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

        let rendered = term
            .format_plain()
            .expect("plain formatting should succeed");
        assert_eq!(rendered.trim_end(), "Hello, anywhere!");
    }
}

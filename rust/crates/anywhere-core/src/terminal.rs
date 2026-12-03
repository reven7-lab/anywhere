//! Terminal attachment, PTY resize arbitration (Observer vs Fit Phone), bounded LRU VT cache,
//! automatic reply gating, chunked image upload, OSC 52 clipboard events, and link hit-testing.

use crate::error::CoreError;
use crate::transport::{AttachedStreamHandle, CoreTransport, fresh_random_id};
use anywhere_protocol::{
    InterruptResult, KeysResult, PutResult, SendResult, TerminalAttachParams,
    TerminalPutBeginParams, TerminalPutChunkParams, TerminalPutParams, TerminalSendParams,
    TerminalStreamEvent,
};
use anywhere_vt::{
    ClipboardWriteEvent, DesktopNotification, KeyInput, KittyImageFrame, LinkContext, LinkHit,
    KeyCode, ScrollViewport, SearchScrollPolicy, SearchState, SearchStatus, SelectionAdjust,
    TerminalFrameDelta, TerminalScreen, TerminalTheme, ViewportPos, VtTerminal,
};
use base64::Engine;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};

/// Default maximum number of concurrently cached interactive `VtTerminal` instances.
pub const DEFAULT_MAX_ACTIVE_TERMINALS: usize = 3;
/// Maximum number of concurrent lightweight thumbnail preview attaches.
pub const DEFAULT_MAX_THUMBNAIL_PREVIEWS: usize = 8;
/// Payload size threshold above which `terminal.paste_image` uses chunked transfer (32 KiB).
pub const PUT_CHUNK_THRESHOLD_BYTES: usize = 32 * 1024;
/// Scrollback lines replayed when a Terminal is first opened.
// shortcut: a fixed 2000 lines (the Core keeps about 7400), raise it if people miss older output.
pub const INITIAL_HISTORY_LINES: usize = 2000;
/// Chunk size for `terminal.put_chunk` uploads (32 KiB).
pub const PUT_CHUNK_SIZE_BYTES: usize = 32 * 1024;

/// Composite key identifying a terminal across multiple connected Machines.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct TerminalKey {
    pub machine_id: String,
    pub terminal_addr: String,
}

impl TerminalKey {
    pub fn new(machine_id: impl Into<String>, terminal_addr: impl Into<String>) -> Self {
        Self {
            machine_id: machine_id.into(),
            terminal_addr: terminal_addr.into(),
        }
    }

    pub fn qualified(&self) -> String {
        format!("{}/{}", self.machine_id, self.terminal_addr)
    }
}

/// Active PTY sizing arbitration mode for a cached terminal session.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "mode", rename_all = "snake_case")]
pub enum AttachMode {
    /// Non-invasive observation: receives desktop PTY dimensions without resizing remote PTY.
    Observer,
    /// Active mobile sizing: claims PTY dimensions for the phone viewport.
    FitPhone { cols: u16, rows: u16 },
}

/// Extracted frame delta plus side-band VT events emitted during polling.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct TerminalFrameOutput {
    pub key: TerminalKey,
    pub is_thumbnail: bool,
    pub delta: TerminalFrameDelta,
    pub clipboard_writes: Vec<ClipboardWriteEvent>,
    pub notifications: Vec<DesktopNotification>,
    pub bell_count: u64,
    pub stream_closed: bool,
}

struct TerminalSession {
    key: TerminalKey,
    is_thumbnail: bool,
    vt: VtTerminal,
    stream: Option<AttachedStreamHandle>,
    mode: AttachMode,
    last_viewport: (u16, u16),
    cell_px: (u32, u32),
    automatic_input_enabled: bool,
}

impl TerminalSession {
    fn detach_stream(&mut self) {
        if let Some(stream) = self.stream.take() {
            let _ = stream.detach();
        }
    }

    fn drain_stream(&mut self) -> Result<Option<TerminalFrameOutput>, CoreError> {
        let mut received_any = false;
        let mut stream_closed = false;

        if let Some(stream) = self.stream.as_mut() {
            loop {
                match stream.try_recv() {
                    Ok(TerminalStreamEvent::Data(bytes)) => {
                        received_any = true;
                        self.vt.write(&bytes);
                        let replies = self.vt.drain_replies();
                        // Strictly gate AUTOMATIC_INPUT forwarding on BOTH hello.features and AttachResult.automatic_input.
                        if !replies.is_empty() && self.automatic_input_enabled {
                            let _ = stream.send_automatic_input(&replies);
                        }
                    }
                    Ok(TerminalStreamEvent::Resize { cols, rows }) => {
                        received_any = true;
                        let (cw, ch) = self.cell_px;
                        let _ = self.vt.resize(cols.max(1), rows.max(1), cw, ch);
                    }
                    Ok(TerminalStreamEvent::Closed(_)) | Ok(TerminalStreamEvent::Lost) => {
                        received_any = true;
                        stream_closed = true;
                        break;
                    }
                    Err(tokio::sync::mpsc::error::TryRecvError::Empty) => break,
                    Err(tokio::sync::mpsc::error::TryRecvError::Disconnected) => {
                        stream_closed = true;
                        break;
                    }
                }
            }
        }

        if stream_closed {
            self.stream = None;
        }

        if !received_any && !stream_closed {
            return Ok(None);
        }

        let delta = self.vt.extract_frame_delta()?;
        let clipboard_writes = self.vt.drain_clipboard_writes();
        let notifications = self.vt.drain_notifications();
        let bell_count = self.vt.take_bell_count();
        Ok(Some(TerminalFrameOutput {
            key: self.key.clone(),
            is_thumbnail: self.is_thumbnail,
            delta,
            clipboard_writes,
            notifications,
            bell_count,
            stream_closed,
        }))
    }
}

/// Manages attached `VtTerminal` sessions with bounded LRU eviction and Observer/Fit-Phone arbitration.
pub struct TerminalManager {
    max_active: usize,
    max_thumbnails: usize,
    active: HashMap<TerminalKey, TerminalSession>,
    active_lru: VecDeque<TerminalKey>,
    thumbnails: HashMap<TerminalKey, TerminalSession>,
    thumbnail_lru: VecDeque<TerminalKey>,
    theme: Option<TerminalTheme>,
}

impl Default for TerminalManager {
    fn default() -> Self {
        Self::new(DEFAULT_MAX_ACTIVE_TERMINALS)
    }
}

impl TerminalManager {
    pub fn new(max_active: usize) -> Self {
        Self {
            max_active: max_active.clamp(1, 8),
            max_thumbnails: DEFAULT_MAX_THUMBNAIL_PREVIEWS,
            active: HashMap::new(),
            active_lru: VecDeque::new(),
            thumbnails: HashMap::new(),
            thumbnail_lru: VecDeque::new(),
            theme: None,
        }
    }

    pub fn active_count(&self) -> usize {
        self.active.len()
    }

    pub fn has_active(&self, key: &TerminalKey) -> bool {
        self.active.contains_key(key)
    }

    pub fn has_thumbnail(&self, key: &TerminalKey) -> bool {
        self.thumbnails.contains_key(key)
    }

    pub fn session_mode(&self, key: &TerminalKey) -> Option<AttachMode> {
        self.active.get(key).map(|s| s.mode)
    }

    pub fn active_keys(&self) -> Vec<TerminalKey> {
        self.active_lru.iter().cloned().collect()
    }

    pub fn set_theme(&mut self, theme: TerminalTheme) {
        for session in self.active.values_mut().chain(self.thumbnails.values_mut()) {
            let _ = session.vt.set_theme(&theme);
        }
        self.theme = Some(theme);
    }

    /// Activates `key` in the bounded LRU cache, attaching in Observer mode by default.
    pub async fn show_terminal<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        viewport_cols: u16,
        viewport_rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        if self.active.contains_key(key) {
            self.touch_active(key);
            let needs_reconnect = {
                let session = self.active.get_mut(key).unwrap();
                session.last_viewport = (viewport_cols.max(1), viewport_rows.max(1));
                session.stream.is_none()
            };
            if needs_reconnect {
                self.reconnect_session(transport, key).await?;
            }
            let session = self.active.get_mut(key).unwrap();
            if let Some(out) = session.drain_stream()? {
                return Ok(out);
            }
            return Ok(TerminalFrameOutput {
                key: key.clone(),
                is_thumbnail: false,
                delta: session.vt.extract_frame_delta()?,
                clipboard_writes: session.vt.drain_clipboard_writes(),
                notifications: session.vt.drain_notifications(),
                bell_count: session.vt.take_bell_count(),
                stream_closed: session.stream.is_none(),
            });
        }

        // Evict LRU if at capacity.
        while self.active.len() >= self.max_active {
            if let Some(oldest) = self.active_lru.pop_front()
                && let Some(mut evicted) = self.active.remove(&oldest)
            {
                evicted.detach_stream();
            } else {
                break;
            }
        }

        self.open_terminal(transport, key, AttachMode::Observer, viewport_cols, viewport_rows)
            .await
    }

    /// Opens a new cached session with one attach in `mode`, replaying the Terminal's scrollback.
    /// Later re-attaches of the same session pass `history: 0` so it is never replayed twice.
    async fn open_terminal<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        mode: AttachMode,
        viewport_cols: u16,
        viewport_rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        let (cols, rows) = match mode {
            AttachMode::Observer => (viewport_cols.max(1), viewport_rows.max(1)),
            AttachMode::FitPhone { cols, rows } => (cols.max(1), rows.max(1)),
        };
        let mut params = match mode {
            AttachMode::Observer => TerminalAttachParams::observer(&key.terminal_addr, cols, rows),
            AttachMode::FitPhone { .. } => {
                TerminalAttachParams::interactive(&key.terminal_addr, cols, rows)
            }
        };
        params.history = INITIAL_HISTORY_LINES;
        let stream = transport.attach_terminal(&params).await?;
        let auto_ok =
            transport.capabilities().supports_automatic_input() && stream.automatic_input;
        let (vt_cols, vt_rows, mode) = match mode {
            AttachMode::Observer => (
                stream.terminal.cols.max(1),
                stream.terminal.rows.max(1),
                AttachMode::Observer,
            ),
            AttachMode::FitPhone { .. } => {
                stream.resize(cols, rows)?;
                (cols, rows, AttachMode::FitPhone { cols, rows })
            }
        };
        let mut vt = VtTerminal::new(vt_cols, vt_rows)?;
        if let Some(theme) = &self.theme {
            let _ = vt.set_theme(theme);
        }

        let mut session = TerminalSession {
            key: key.clone(),
            is_thumbnail: false,
            vt,
            stream: Some(stream),
            mode,
            last_viewport: (viewport_cols.max(1), viewport_rows.max(1)),
            cell_px: (8, 16),
            automatic_input_enabled: auto_ok,
        };
        let initial = match session.drain_stream()? {
            Some(out) => out,
            None => TerminalFrameOutput {
                key: key.clone(),
                is_thumbnail: false,
                delta: session.vt.extract_frame_delta()?,
                clipboard_writes: session.vt.drain_clipboard_writes(),
                notifications: session.vt.drain_notifications(),
                bell_count: session.vt.take_bell_count(),
                stream_closed: false,
            },
        };

        self.active.insert(key.clone(), session);
        self.active_lru.push_back(key.clone());
        Ok(initial)
    }

    /// Attaches a terminal explicitly in either `Observer` or `FitPhone` mode.
    pub async fn attach_terminal<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        mode: AttachMode,
        viewport_cols: u16,
        viewport_rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        if !self.active.contains_key(key) {
            return self
                .open_terminal(transport, key, mode, viewport_cols, viewport_rows)
                .await;
        }
        let mut out = self
            .show_terminal(transport, key, viewport_cols, viewport_rows)
            .await?;
        match mode {
            AttachMode::Observer => {
                if !matches!(self.session_mode(key), Some(AttachMode::Observer)) {
                    out.delta = self
                        .set_fit_phone(transport, key, false, viewport_cols, viewport_rows)
                        .await?;
                }
            }
            AttachMode::FitPhone { cols, rows } => {
                let target_cols = cols.max(1);
                let target_rows = rows.max(1);
                if self.session_mode(key) != Some(AttachMode::FitPhone { cols: target_cols, rows: target_rows }) {
                    out.delta = self
                        .set_fit_phone(transport, key, true, target_cols, target_rows)
                        .await?;
                }
            }
        }
        Ok(out)
    }

    /// Detaches and removes a single cached active or thumbnail terminal session.
    pub fn detach_terminal(&mut self, key: &TerminalKey) -> bool {
        let mut removed = false;
        if let Some(mut session) = self.active.remove(key) {
            session.detach_stream();
            self.active_lru.retain(|k| k != key);
            removed = true;
        }
        if let Some(mut thumb) = self.thumbnails.remove(key) {
            thumb.detach_stream();
            self.thumbnail_lru.retain(|k| k != key);
            removed = true;
        }
        removed
    }

    /// Resizes an active terminal session. Only `FitPhone` mode forwards resize to the remote PTY.
    pub fn resize_terminal(
        &mut self,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
        cell_width_px: u32,
        cell_height_px: u32,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let cols = cols.max(1);
        let rows = rows.max(1);
        let cw = cell_width_px.max(1);
        let ch = cell_height_px.max(1);
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        session.last_viewport = (cols, rows);
        session.cell_px = (cw, ch);
        if matches!(session.mode, AttachMode::FitPhone { .. }) {
            session.mode = AttachMode::FitPhone { cols, rows };
            if let Some(stream) = &session.stream {
                stream.resize(cols, rows)?;
            }
            session.vt.resize(cols, rows, cw, ch)?;
        }
        Ok(session.vt.extract_frame_delta()?)
    }

    /// Toggles between non-invasive Observer mode and active Fit Phone PTY sizing.
    pub async fn set_fit_phone<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        fit_phone: bool,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let cols = cols.max(1);
        let rows = rows.max(1);
        let Some(session) = self.active.get_mut(key) else {
            return Err(CoreError::TerminalNotFound(key.qualified()));
        };

        session.detach_stream();
        session.last_viewport = (cols, rows);

        let params = if fit_phone {
            TerminalAttachParams::interactive(&key.terminal_addr, cols, rows)
        } else {
            TerminalAttachParams::observer(&key.terminal_addr, cols, rows)
        };
        let stream = transport.attach_terminal(&params).await?;
        let auto_ok =
            transport.capabilities().supports_automatic_input() && stream.automatic_input;

        if fit_phone {
            stream.resize(cols, rows)?;
            let (cw, ch) = session.cell_px;
            session.vt.resize(cols, rows, cw, ch)?;
            session.mode = AttachMode::FitPhone { cols, rows };
        } else {
            let remote_cols = stream.terminal.cols.max(1);
            let remote_rows = stream.terminal.rows.max(1);
            let (cw, ch) = session.cell_px;
            session.vt.resize(remote_cols, remote_rows, cw, ch)?;
            session.mode = AttachMode::Observer;
        }
        session.automatic_input_enabled = auto_ok;
        session.stream = Some(stream);
        self.touch_active(key);
        Ok(self
            .active
            .get_mut(key)
            .unwrap()
            .vt
            .extract_frame_delta()?)
    }

    /// Reconnects an active cached session using `resumed: true, history: 0`.
    pub async fn reconnect_session<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
    ) -> Result<(), CoreError> {
        let Some(session) = self.active.get_mut(key) else {
            return Err(CoreError::TerminalNotFound(key.qualified()));
        };
        session.detach_stream();
        let (cols, rows) = match session.mode {
            AttachMode::Observer => session.last_viewport,
            AttachMode::FitPhone { cols, rows } => (cols, rows),
        };
        let mut params = match session.mode {
            AttachMode::Observer => TerminalAttachParams::observer(&key.terminal_addr, cols, rows),
            AttachMode::FitPhone { .. } => {
                TerminalAttachParams::interactive(&key.terminal_addr, cols, rows)
            }
        };
        params.resumed = true;
        params.history = 0;

        let stream = transport.attach_terminal(&params).await?;
        session.automatic_input_enabled =
            transport.capabilities().supports_automatic_input() && stream.automatic_input;
        session.stream = Some(stream);
        Ok(())
    }

    /// Attaches a lightweight `observe: true` preview session for Multi-Pane Thumbnail Overview.
    pub async fn attach_thumbnail_preview<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        if self.thumbnails.contains_key(key) {
            self.touch_thumbnail(key);
            let session = self.thumbnails.get_mut(key).unwrap();
            if let Some(out) = session.drain_stream()? {
                return Ok(out.delta);
            }
            return Ok(session.vt.extract_frame_delta()?);
        }

        while self.thumbnails.len() >= self.max_thumbnails {
            if let Some(oldest) = self.thumbnail_lru.pop_front()
                && let Some(mut evicted) = self.thumbnails.remove(&oldest)
            {
                evicted.detach_stream();
            } else {
                break;
            }
        }

        let params =
            TerminalAttachParams::observer(&key.terminal_addr, cols.max(1), rows.max(1));
        let stream = transport.attach_terminal(&params).await?;
        let vt_cols = stream.terminal.cols.max(1);
        let vt_rows = stream.terminal.rows.max(1);
        let mut vt = VtTerminal::new(vt_cols, vt_rows)?;
        if let Some(theme) = &self.theme {
            let _ = vt.set_theme(theme);
        }
        let mut session = TerminalSession {
            key: key.clone(),
            is_thumbnail: true,
            vt,
            stream: Some(stream),
            mode: AttachMode::Observer,
            last_viewport: (cols.max(1), rows.max(1)),
            cell_px: (8, 16),
            // Thumbnails are strictly read-only observers and never send automatic replies.
            automatic_input_enabled: false,
        };
        let delta = match session.drain_stream()? {
            Some(out) => out.delta,
            None => session.vt.extract_frame_delta()?,
        };
        self.thumbnails.insert(key.clone(), session);
        self.thumbnail_lru.push_back(key.clone());
        Ok(delta)
    }

    /// Detaches all thumbnail preview streams (e.g. when closing Multi-Pane Overview).
    pub fn clear_thumbnails(&mut self) {
        for (_, mut session) in self.thumbnails.drain() {
            session.detach_stream();
        }
        self.thumbnail_lru.clear();
    }

    /// Immediately detaches all live PTY streams (active + thumbnails) while keeping warm VT buffers
    /// so foreground resume can reattach with `resumed: true, history: 0`.
    pub fn detach_all_streams(&mut self) {
        for session in self.active.values_mut() {
            session.detach_stream();
        }
        self.clear_thumbnails();
    }

    /// Polls one active session's PTY stream, returning updated delta and side-band VT events if any arrived.
    pub fn poll_session(
        &mut self,
        key: &TerminalKey,
    ) -> Result<Option<TerminalFrameOutput>, CoreError> {
        let Some(session) = self.active.get_mut(key) else {
            return Err(CoreError::TerminalNotFound(key.qualified()));
        };
        session.drain_stream()
    }

    /// Polls all active and thumbnail sessions.
    pub fn poll_all(&mut self) -> Result<Vec<TerminalFrameOutput>, CoreError> {
        let mut outputs = Vec::new();
        for session in self.active.values_mut().chain(self.thumbnails.values_mut()) {
            if let Some(out) = session.drain_stream()? {
                outputs.push(out);
            }
        }
        Ok(outputs)
    }

    /// Scrolls the cached terminal's viewport and extracts the refreshed render delta.
    pub fn scroll_terminal(
        &mut self,
        key: &TerminalKey,
        command: ScrollViewport,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        if let ScrollViewport::Delta(lines) = command
            && matches!(session.mode, AttachMode::FitPhone { .. })
            && let Some(bytes) = program_scroll_input(&session.vt, lines)?
        {
            if !bytes.is_empty()
                && let Some(stream) = &session.stream
            {
                stream.send_input(&bytes)?;
            }
            return Ok(session.vt.extract_frame_delta()?);
        }
        session.vt.scroll_viewport(command)?;
        Ok(session.vt.extract_frame_delta()?)
    }

    /// Encodes a physical/soft key event against the terminal's active modes and writes to the PTY stream.
    pub fn send_direct_key(
        &self,
        key: &TerminalKey,
        input: &KeyInput,
    ) -> Result<Vec<u8>, CoreError> {
        let session = self
            .active
            .get(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let encoded = session.vt.encode_key(input)?;
        if !encoded.is_empty()
            && let Some(stream) = &session.stream
        {
            stream.send_input(&encoded)?;
        }
        Ok(encoded)
    }

    /// Writes raw UTF-8/escape bytes directly to an attached PTY stream.
    pub fn send_direct_bytes(&self, key: &TerminalKey, bytes: &[u8]) -> Result<(), CoreError> {
        let session = self
            .active
            .get(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let stream = session
            .stream
            .as_ref()
            .ok_or_else(|| CoreError::Offline(key.qualified()))?;
        stream.send_input(bytes)
    }

    /// Sends Compose text via `terminal.send` RPC without touching desktop PTY dimensions.
    pub async fn compose_send<T: CoreTransport + ?Sized>(
        &self,
        transport: &T,
        terminal_addr: &str,
        text: &str,
    ) -> Result<SendResult, CoreError> {
        transport
            .terminal_send(&TerminalSendParams {
                terminal: terminal_addr.to_owned(),
                text: text.to_owned(),
                force: false,
                only_if: None,
                wait: false,
                timeout: None,
                caller: None,
            })
            .await
    }

    /// Sends Key bar key tokens via `terminal.keys` RPC without touching desktop PTY dimensions.
    pub async fn send_keys<T: CoreTransport + ?Sized>(
        &self,
        transport: &T,
        terminal_addr: &str,
        keys: Vec<String>,
    ) -> Result<KeysResult, CoreError> {
        transport.terminal_keys(terminal_addr, keys).await
    }

    /// Sends interrupt (`terminal.interrupt`) without touching desktop PTY dimensions.
    pub async fn interrupt<T: CoreTransport + ?Sized>(
        &self,
        transport: &T,
        terminal_addr: &str,
        timeout: Option<f64>,
    ) -> Result<InterruptResult, CoreError> {
        transport.terminal_interrupt(terminal_addr, timeout).await
    }

    /// Uploads an image/file to the remote terminal using single-shot `terminal.put` (<= 32 KiB)
    /// or chunked `put_begin`/`put_chunk`/`put_finish` (> 32 KiB when supported).
    pub async fn upload_image<T: CoreTransport + ?Sized>(
        transport: &T,
        terminal_addr: &str,
        filename: &str,
        bytes: &[u8],
    ) -> Result<PutResult, CoreError> {
        let use_chunks =
            bytes.len() > PUT_CHUNK_THRESHOLD_BYTES && transport.capabilities().supports_put_chunks();
        if !use_chunks {
            return transport
                .terminal_put(&TerminalPutParams {
                    terminal: terminal_addr.to_owned(),
                    name: filename.to_owned(),
                    data: base64::engine::general_purpose::STANDARD.encode(bytes),
                })
                .await;
        }
        let transfer_id = format!("{:0<32}", fresh_random_id(""))
            .chars()
            .take(32)
            .collect::<String>();
        let began = transport
            .terminal_put_begin(&TerminalPutBeginParams {
                terminal: terminal_addr.to_owned(),
                name: filename.to_owned(),
                bytes: bytes.len(),
                transfer: transfer_id,
            })
            .await?;
        let transfer = began.transfer;
        let mut offset = 0usize;
        for chunk in bytes.chunks(PUT_CHUNK_SIZE_BYTES) {
            let encoded = base64::engine::general_purpose::STANDARD.encode(chunk);
            if let Err(err) = transport
                .terminal_put_chunk(&TerminalPutChunkParams {
                    transfer: transfer.clone(),
                    offset,
                    data: encoded,
                })
                .await
            {
                let _ = transport.terminal_put_abort(&transfer).await;
                return Err(err);
            }
            offset += chunk.len();
        }
        match transport.terminal_put_finish(&transfer).await {
            Ok(done) => Ok(done),
            Err(err) => {
                let _ = transport.terminal_put_abort(&transfer).await;
                Err(err)
            }
        }
    }

    /// Uploads an image/file and optionally pastes the uploaded remote path into the terminal.
    pub async fn paste_image<T: CoreTransport + ?Sized>(
        &mut self,
        transport: &T,
        key: &TerminalKey,
        filename: &str,
        bytes: &[u8],
        paste_path: bool,
    ) -> Result<PutResult, CoreError> {
        let put_res = Self::upload_image(transport, &key.terminal_addr, filename, bytes).await?;

        if paste_path {
            if let Some(session) = self.active.get(key)
                && let Some(stream) = &session.stream
            {
                let payload = session.vt.encode_paste(&put_res.path)?;
                stream.send_input(&payload)?;
            } else {
                transport
                    .terminal_send(&TerminalSendParams {
                        terminal: key.terminal_addr.clone(),
                        text: put_res.path.clone(),
                        force: false,
                        only_if: None,
                        wait: false,
                        timeout: None,
                        caller: None,
                    })
                    .await?;
            }
        }

        Ok(put_res)
    }

    /// Reads a decoded RGBA8888 Kitty image frame from a cached terminal.
    pub fn kitty_image_frame(
        &self,
        key: &TerminalKey,
        image_id: u32,
    ) -> Result<Option<KittyImageFrame>, CoreError> {
        let session = self
            .active
            .get(key)
            .or_else(|| self.thumbnails.get(key))
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        Ok(session.vt.kitty_image_frame(image_id)?)
    }

    /// Hit-tests clickable OSC 8 hyperlinks, URLs, file paths, or terminal addresses at `pos`.
    pub fn hit_test_link(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
        known_terminals: Option<&[&str]>,
    ) -> Result<Option<LinkHit>, CoreError> {
        let session = self
            .active
            .get(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let ctx = LinkContext {
            current_machine: Some(&key.machine_id),
            known_terminals,
        };
        Ok(session.vt.hit_test_link(pos, &ctx)?)
    }

    // ---- Scrollback Search & Selection Helpers ----

    pub fn search_set_query(
        &mut self,
        key: &TerminalKey,
        query: Option<&str>,
    ) -> Result<SearchState, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        session
            .vt
            .search_set_scroll_policy(SearchScrollPolicy::IfNeeded)?;
        session.vt.search_set_query(query)?;
        let _ = session.vt.search_run()?;
        Ok(session.vt.search_state()?)
    }

    pub fn search_step(
        &mut self,
        key: &TerminalKey,
        next: bool,
    ) -> Result<(SearchState, TerminalFrameDelta), CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let _status: SearchStatus = session.vt.search_run()?;
        if next {
            let _ = session.vt.search_select_next()?;
        } else {
            let _ = session.vt.search_select_prev()?;
        }
        let state = session.vt.search_state()?;
        let delta = session.vt.extract_frame_delta()?;
        Ok((state, delta))
    }

    pub fn select_cells(
        &mut self,
        key: &TerminalKey,
        start: ViewportPos,
        end: ViewportPos,
        rectangle: bool,
    ) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        session.vt.select_cells(start, end, rectangle)?;
        Ok(session.vt.selected_text()?)
    }

    pub fn select_word(
        &mut self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let _ = session.vt.select_word(pos)?;
        Ok(session.vt.selected_text()?)
    }

    pub fn adjust_selection(
        &mut self,
        key: &TerminalKey,
        adjustment: SelectionAdjust,
    ) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let _ = session.vt.adjust_selection(adjustment)?;
        Ok(session.vt.selected_text()?)
    }

    /// Encodes paste text using the terminal's current bracketed paste mode and sends it to the PTY.
    pub fn paste_text(&self, key: &TerminalKey, text: &str) -> Result<Vec<u8>, CoreError> {
        let session = self
            .active
            .get(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let payload = session.vt.encode_paste(text)?;
        if !payload.is_empty()
            && let Some(stream) = &session.stream
        {
            stream.send_input(&payload)?;
        }
        Ok(payload)
    }

    /// Advances playing Kitty animations across cached terminals and returns the earliest next due timestamp
    /// along with any frames updated by animation ticks.
    pub fn tick_kitty_animations(
        &mut self,
        now_ms: u64,
    ) -> Result<(Option<u64>, Vec<TerminalFrameOutput>), CoreError> {
        let mut earliest: Option<u64> = None;
        let mut outputs = Vec::new();
        for session in self.active.values_mut().chain(self.thumbnails.values_mut()) {
            if let Some(next_due) = session.vt.tick_animations(now_ms)? {
                earliest = Some(match earliest {
                    Some(cur) => cur.min(next_due),
                    None => next_due,
                });
                let delta = session.vt.extract_frame_delta()?;
                if delta.dirty != anywhere_vt::DirtyKind::Clean
                    || !delta.kitty_frames.is_empty()
                    || !delta.removed_image_ids.is_empty()
                {
                    outputs.push(TerminalFrameOutput {
                        key: session.key.clone(),
                        is_thumbnail: session.is_thumbnail,
                        delta,
                        clipboard_writes: session.vt.drain_clipboard_writes(),
                        notifications: session.vt.drain_notifications(),
                        bell_count: session.vt.take_bell_count(),
                        stream_closed: session.stream.is_none(),
                    });
                }
            }
        }
        Ok((earliest, outputs))
    }

    pub fn select_line(
        &mut self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let _ = session.vt.select_line(pos)?;
        Ok(session.vt.selected_text()?)
    }

    pub fn select_all(&mut self, key: &TerminalKey) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        let _ = session.vt.select_all()?;
        Ok(session.vt.selected_text()?)
    }

    pub fn selected_text(&self, key: &TerminalKey) -> Result<Option<String>, CoreError> {
        let session = self
            .active
            .get(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        Ok(session.vt.selected_text()?)
    }

    pub fn clear_selection(&mut self, key: &TerminalKey) -> Result<(), CoreError> {
        let session = self
            .active
            .get_mut(key)
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        session.vt.clear_selection()?;
        Ok(())
    }

    pub fn format_plain(&self, key: &TerminalKey) -> Result<String, CoreError> {
        let session = self
            .active
            .get(key)
            .or_else(|| self.thumbnails.get(key))
            .ok_or_else(|| CoreError::TerminalNotFound(key.qualified()))?;
        Ok(session.vt.format_plain()?)
    }

    fn touch_active(&mut self, key: &TerminalKey) {
        self.active_lru.retain(|k| k != key);
        self.active_lru.push_back(key.clone());
    }

    fn touch_thumbnail(&mut self, key: &TerminalKey) {
        self.thumbnail_lru.retain(|k| k != key);
        self.thumbnail_lru.push_back(key.clone());
    }
}

/// What a swipe of `lines` sends to a full-screen program, as a desktop terminal does with its
/// wheel: wheel events when the program tracks the mouse, otherwise arrow keys unless it turned
/// alternate scroll (1007) off. `None` on the main screen, where the swipe scrolls local history.
fn program_scroll_input(vt: &VtTerminal, lines: isize) -> Result<Option<Vec<u8>>, CoreError> {
    if lines == 0 || vt.active_screen() != TerminalScreen::Alternate {
        return Ok(None);
    }
    let count = lines.unsigned_abs();
    let up = lines < 0;
    if vt.mode(1000, false)? || vt.mode(1002, false)? || vt.mode(1003, false)? {
        let button: u16 = if up { 64 } else { 65 };
        let (col, row) = (vt.cols() / 2 + 1, vt.rows() / 2 + 1);
        let event = if vt.mode(1006, false)? {
            format!("\x1b[<{button};{col};{row}M").into_bytes()
        } else {
            let at = |v: u16| (32 + v.min(223)) as u8;
            vec![0x1b, b'[', b'M', (32 + button) as u8, at(col), at(row)]
        };
        return Ok(Some(event.repeat(count)));
    }
    if !vt.mode(1007, false)? {
        return Ok(Some(Vec::new()));
    }
    let key = if up { KeyCode::ArrowUp } else { KeyCode::ArrowDown };
    Ok(Some(vt.encode_key(&KeyInput::press(key))?.repeat(count)))
}

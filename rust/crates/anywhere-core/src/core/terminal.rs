//! Terminal attachment, PTY input/resize/scroll, search, selection, Kitty graphics, and link hit-testing.

use super::AnywhereCore;
use crate::error::CoreError;
use crate::terminal::{AttachMode, TerminalFrameOutput, TerminalKey, TerminalManager};
use anywhere_protocol::{InterruptResult, KeysResult, PutResult, SendResult};
use anywhere_vt::{
    KeyInput, KittyImageFrame, LinkHit, ScrollViewport, SearchState, SelectionAdjust,
    TerminalFrameDelta, TerminalTheme, ViewportPos,
};

impl AnywhereCore {
    pub fn terminal_mode(&self, key: &TerminalKey) -> Option<AttachMode> {
        self.terminals
            .try_lock()
            .ok()
            .and_then(|mgr| mgr.session_mode(key))
    }

    pub async fn terminal_show(
        &self,
        key: &TerminalKey,
        viewport_cols: u16,
        viewport_rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let out = {
            let mut mgr = self.terminals.lock().await;
            mgr.show_terminal(transport.as_ref(), key, viewport_cols, viewport_rows)
                .await?
        };
        // Debounce auto-seen on focus switch so rapid pane flipping preserves unread badges.
        self.schedule_focus_seen_dwell(&key.qualified()).await;
        let _ = self.terminal_frames_tx.send(out.clone());
        Ok(out)
    }

    pub async fn terminal_attach(
        &self,
        key: &TerminalKey,
        mode: AttachMode,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameOutput, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let out = {
            let mut mgr = self.terminals.lock().await;
            mgr.attach_terminal(transport.as_ref(), key, mode, cols, rows)
                .await?
        };
        self.schedule_focus_seen_dwell(&key.qualified()).await;
        let _ = self.terminal_frames_tx.send(out.clone());
        Ok(out)
    }

    pub async fn terminal_detach(&self, key: &TerminalKey) -> bool {
        let qaddr = key.qualified();
        {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qaddr)
            {
                guard.pending_seen_dwell = None;
            }
        }
        self.terminals.lock().await.detach_terminal(key)
    }

    pub async fn terminal_resize(
        &self,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
        cell_width_px: u32,
        cell_height_px: u32,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let delta = self
            .terminals
            .lock()
            .await
            .resize_terminal(key, cols, rows, cell_width_px, cell_height_px)?;
        self.publish_local_frame(key, &delta);
        Ok(delta)
    }

    /// Sends a frame produced by a local view change (scroll, resize, fit-phone, search) to the
    /// frame stream, which is what the screen draws from; taking the delta clears its dirty rows.
    fn publish_local_frame(&self, key: &TerminalKey, delta: &TerminalFrameDelta) {
        let _ = self.terminal_frames_tx.send(TerminalFrameOutput {
            key: key.clone(),
            is_thumbnail: false,
            delta: delta.clone(),
            clipboard_writes: Vec::new(),
            notifications: Vec::new(),
            bell_count: 0,
            stream_closed: false,
        });
    }

    pub async fn terminal_paste_text(
        &self,
        key: &TerminalKey,
        text: &str,
    ) -> Result<Vec<u8>, CoreError> {
        self.terminals.lock().await.paste_text(key, text)
    }

    pub async fn terminal_poll_all(&self) -> Result<Vec<TerminalFrameOutput>, CoreError> {
        let _ = self.flush_pending_seen_dwell().await;
        let frames = self.terminals.lock().await.poll_all()?;
        for frame in &frames {
            let _ = self.terminal_frames_tx.send(frame.clone());
        }
        Ok(frames)
    }

    pub async fn terminal_tick_kitty_animations(
        &self,
        now_ms: u64,
    ) -> Result<(Option<u64>, Vec<TerminalFrameOutput>), CoreError> {
        let (next_due, frames) = self
            .terminals
            .lock()
            .await
            .tick_kitty_animations(now_ms)?;
        for frame in &frames {
            let _ = self.terminal_frames_tx.send(frame.clone());
        }
        Ok((next_due, frames))
    }

    pub async fn terminal_set_fit_phone(
        &self,
        key: &TerminalKey,
        fit_phone: bool,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let delta = {
            let mut mgr = self.terminals.lock().await;
            mgr.set_fit_phone(transport.as_ref(), key, fit_phone, cols, rows)
                .await?
        };
        self.publish_local_frame(key, &delta);
        Ok(delta)
    }

    pub async fn terminal_attach_thumbnail(
        &self,
        key: &TerminalKey,
        cols: u16,
        rows: u16,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let mut mgr = self.terminals.lock().await;
        mgr.attach_thumbnail_preview(transport.as_ref(), key, cols, rows)
            .await
    }

    pub async fn terminal_clear_thumbnails(&self) {
        self.terminals.lock().await.clear_thumbnails();
    }

    pub async fn terminal_poll(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<TerminalFrameOutput>, CoreError> {
        let out = self.terminals.lock().await.poll_session(key)?;
        if let Some(ref frame) = out {
            let _ = self.terminal_frames_tx.send(frame.clone());
        }
        Ok(out)
    }

    pub async fn terminal_scroll(
        &self,
        key: &TerminalKey,
        command: ScrollViewport,
    ) -> Result<TerminalFrameDelta, CoreError> {
        let delta = self.terminal_scroll_local(key, command).await?;
        self.publish_local_frame(key, &delta);
        Ok(delta)
    }

    /// Scrolls the cached terminal viewport and returns the delta directly without
    /// duplicating it onto the broadcast frame stream (for callers that apply the
    /// return value synchronously in lockstep with local gesture offsets).
    pub async fn terminal_scroll_local(
        &self,
        key: &TerminalKey,
        command: ScrollViewport,
    ) -> Result<TerminalFrameDelta, CoreError> {
        self.terminals.lock().await.scroll_terminal(key, command)
    }

    pub async fn terminal_send_key(
        &self,
        key: &TerminalKey,
        input: &KeyInput,
    ) -> Result<Vec<u8>, CoreError> {
        self.terminals.lock().await.send_direct_key(key, input)
    }

    pub async fn terminal_send_bytes(
        &self,
        key: &TerminalKey,
        bytes: &[u8],
    ) -> Result<(), CoreError> {
        self.terminals.lock().await.send_direct_bytes(key, bytes)
    }

    pub async fn terminal_compose_send(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        text: &str,
        force: bool,
    ) -> Result<SendResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let res = transport
            .terminal_send(&anywhere_protocol::TerminalSendParams {
                terminal: terminal_addr.to_owned(),
                text: text.to_owned(),
                force,
                only_if: None,
                wait: false,
                timeout: None,
                caller: None,
            })
            .await?;
        let _ = self.store.delete_compose_draft(machine_id, terminal_addr);
        Ok(res)
    }

    pub async fn terminal_send_keys(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        keys: Vec<String>,
    ) -> Result<KeysResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.terminal_keys(terminal_addr, keys).await
    }

    pub async fn terminal_interrupt(
        &self,
        machine_id: &str,
        terminal_addr: &str,
        timeout: Option<f64>,
    ) -> Result<InterruptResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        transport.terminal_interrupt(terminal_addr, timeout).await
    }

    pub async fn terminal_paste_image(
        &self,
        key: &TerminalKey,
        filename: &str,
        bytes: &[u8],
        paste_path: bool,
    ) -> Result<PutResult, CoreError> {
        let transport = self.transport_for(&key.machine_id)?;
        let put_res =
            TerminalManager::upload_image(transport.as_ref(), &key.terminal_addr, filename, bytes)
                .await?;
        if paste_path {
            let pasted_via_stream = {
                let mgr = self.terminals.lock().await;
                mgr.paste_text(key, &put_res.path).is_ok()
            };
            if !pasted_via_stream {
                transport
                    .terminal_send(&anywhere_protocol::TerminalSendParams {
                        terminal: key.terminal_addr.clone(),
                        text: put_res.path.clone(),
                        force: true,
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

    pub async fn terminal_kitty_image(
        &self,
        key: &TerminalKey,
        image_id: u32,
    ) -> Result<Option<KittyImageFrame>, CoreError> {
        self.terminals
            .lock()
            .await
            .kitty_image_frame(key, image_id)
    }

    pub async fn terminal_hit_test_link(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<LinkHit>, CoreError> {
        let known: Vec<String> = {
            let guard = self.state.lock().unwrap();
            guard.model.live_terminals().keys().cloned().collect()
        };
        let refs: Vec<&str> = known.iter().map(String::as_str).collect();
        self.terminals
            .lock()
            .await
            .hit_test_link(key, pos, Some(&refs))
    }

    pub async fn terminal_set_theme(&self, theme: TerminalTheme) {
        self.terminals.lock().await.set_theme(theme);
    }

    pub async fn terminal_search_query(
        &self,
        key: &TerminalKey,
        query: Option<&str>,
    ) -> Result<SearchState, CoreError> {
        self.terminals.lock().await.search_set_query(key, query)
    }

    pub async fn terminal_search_step(
        &self,
        key: &TerminalKey,
        next: bool,
    ) -> Result<(SearchState, TerminalFrameDelta), CoreError> {
        let (state, delta) = self.terminals.lock().await.search_step(key, next)?;
        self.publish_local_frame(key, &delta);
        Ok((state, delta))
    }

    pub async fn terminal_select_cells(
        &self,
        key: &TerminalKey,
        start: ViewportPos,
        end: ViewportPos,
        rectangle: bool,
    ) -> Result<Option<String>, CoreError> {
        self.terminals
            .lock()
            .await
            .select_cells(key, start, end, rectangle)
    }

    pub async fn terminal_select_word(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_word(key, pos)
    }

    pub async fn terminal_adjust_selection(
        &self,
        key: &TerminalKey,
        adjustment: SelectionAdjust,
    ) -> Result<Option<String>, CoreError> {
        self.terminals
            .lock()
            .await
            .adjust_selection(key, adjustment)
    }

    pub async fn terminal_select_line(
        &self,
        key: &TerminalKey,
        pos: ViewportPos,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_line(key, pos)
    }

    pub async fn terminal_select_all(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.select_all(key)
    }

    pub async fn terminal_selected_text(
        &self,
        key: &TerminalKey,
    ) -> Result<Option<String>, CoreError> {
        self.terminals.lock().await.selected_text(key)
    }

    pub async fn terminal_clear_selection(&self, key: &TerminalKey) -> Result<(), CoreError> {
        self.terminals.lock().await.clear_selection(key)
    }
}

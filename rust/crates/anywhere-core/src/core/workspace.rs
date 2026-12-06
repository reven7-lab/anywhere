//! Space, Tab, Pane, Sub-agent, Attention/Inbox, and quick-launch commands with unified
//! `doc("herdr-app")` CAS flushing and client-view persistence.

use super::{AnywhereCore, FOCUS_SEEN_DEBOUNCE_MS, PendingSeenDwell};
use crate::error::CoreError;
use crate::model::{
    AppModel, KeepPlacement, LayoutAxis, PaneEdge, ReopenedTab, SpaceColor, TerminalPlacement,
};
use crate::store::InboxSortMode;
use crate::transport::fresh_random_id;
use anywhere_protocol::{TerminalRunParams, initial_agent_labels, local, placement_labels, qualify};
use std::collections::BTreeMap;

impl AnywhereCore {
    /// Applies a workspace mutation under the state lock, flushes the affected Machine's
    /// `doc("herdr-app")`, optionally persists client view state, and notifies snapshot subscribers.
    async fn mutate_workspace_and_flush<T, F>(
        &self,
        persist_view: bool,
        mutate: F,
    ) -> Result<T, CoreError>
    where
        F: FnOnce(&mut AppModel) -> Result<(String, T), CoreError>,
    {
        let (machine_id, value) = self.mutate_machine_doc(mutate)?;
        self.flush_machine_doc(&machine_id).await?;
        if persist_view {
            let _ = self.persist_client_view();
        }
        self.notify_snapshot();
        Ok(value)
    }

    #[allow(clippy::too_many_arguments)]
    pub async fn create_space(
        &self,
        machine_id: &str,
        name: &str,
        folder: &str,
        argv: Vec<String>,
        color: SpaceColor,
        emoji: Option<String>,
        worktree_parent_id: Option<&str>,
    ) -> Result<String, CoreError> {
        self.create_space_inner(
            machine_id,
            name,
            folder,
            argv,
            color,
            emoji,
            worktree_parent_id,
            "",
        )
        .await
        .map(|(space_id, _)| space_id)
    }

    #[allow(clippy::too_many_arguments)]
    async fn create_space_inner(
        &self,
        machine_id: &str,
        name: &str,
        folder: &str,
        argv: Vec<String>,
        color: SpaceColor,
        emoji: Option<String>,
        worktree_parent_id: Option<&str>,
        initial_tab_name: &str,
    ) -> Result<(String, String), CoreError> {
        let transport = self.transport_for(machine_id)?;
        let folder = self.resolve_remote_folder(machine_id, folder).await?;
        let local_space_id = fresh_random_id("s");
        let local_tab_id = fresh_random_id("tb");
        let local_pane_id = fresh_random_id("p");
        let space_id = qualify(&local_space_id, Some(machine_id));
        let tab_id = qualify(&local_tab_id, Some(machine_id));
        let pane_id = qualify(&local_pane_id, Some(machine_id));

        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder.clone()),
                labels: initial_agent_labels(Some(&local_space_id), Some(&local_tab_id)),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(machine_id));

        self.mutate_workspace_and_flush(true, |model| {
            let placed = model.place_terminal(
                &qaddr,
                TerminalPlacement::NewSpace {
                    machine_id: machine_id.to_owned(),
                    space_id,
                    space_name: name.to_owned(),
                    folder,
                    tab_id,
                    tab_name: initial_tab_name.to_owned(),
                    pane_id,
                },
            )?;
            let _ = model.set_space_appearance(&placed.space_id, color, emoji);
            let _ = model.set_space_worktree_parent(&placed.space_id, worktree_parent_id);
            Ok((machine_id.to_owned(), (placed.space_id, qaddr)))
        })
        .await
    }

    pub async fn rename_space(&self, space_id: &str, new_name: &str) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            model.rename_space(space_id, new_name)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn set_space_appearance(
        &self,
        space_id: &str,
        color: SpaceColor,
        emoji: Option<String>,
    ) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            model.set_space_appearance(space_id, color, emoji)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn reorder_space(
        &self,
        space_id: &str,
        index_1_based: usize,
    ) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            model.reorder_space(space_id, index_1_based);
            Ok((mid, ()))
        })
        .await
    }

    pub async fn delete_space(&self, space_id: &str) -> Result<(), CoreError> {
        let (machine_id, addrs) = self.mutate_machine_doc(|model| {
            let mid = model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?
                .machine_id
                .clone();
            let addrs = model.delete_space(space_id)?;
            Ok((mid, addrs))
        })?;
        if let Ok(transport) = self.transport_for(&machine_id) {
            for qaddr in addrs {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        self.notify_snapshot();
        Ok(())
    }

    pub async fn create_tab(
        &self,
        space_id: &str,
        name: &str,
        argv: Vec<String>,
    ) -> Result<String, CoreError> {
        let (machine_id, folder) = {
            let guard = self.state.lock().unwrap();
            let sp = guard
                .model
                .space(space_id)
                .ok_or_else(|| CoreError::SpaceNotFound(space_id.to_owned()))?;
            (sp.machine_id.clone(), sp.folder.clone())
        };
        let transport = self.transport_for(&machine_id)?;
        let local_space = local(space_id, Some(&machine_id));
        let local_tab = fresh_random_id("tb");
        let tab_id = qualify(&local_tab, Some(&machine_id));
        let pane_id = qualify(&fresh_random_id("p"), Some(&machine_id));

        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder),
                labels: initial_agent_labels(Some(local_space), Some(&local_tab)),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&machine_id));

        self.mutate_workspace_and_flush(true, |model| {
            let placed = model.place_terminal(
                &qaddr,
                TerminalPlacement::TabInSpace {
                    space_id: space_id.to_owned(),
                    tab_id,
                    tab_name: name.to_owned(),
                    pane_id,
                },
            )?;
            Ok((machine_id, placed.tab_id))
        })
        .await
    }

    pub async fn rename_tab(&self, tab_id: &str, new_name: &str) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            model.rename_tab(tab_id, new_name)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn move_tab(&self, tab_id: &str, index_1_based: usize) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            model.move_tab(tab_id, index_1_based);
            Ok((mid, ()))
        })
        .await
    }

    pub async fn close_tab(&self, tab_id: &str) -> Result<(), CoreError> {
        let (machine_id, addrs) = self.mutate_machine_doc(|model| {
            let mid = model
                .space_of(tab_id)
                .ok_or_else(|| CoreError::TabNotFound(tab_id.to_owned()))?
                .machine_id
                .clone();
            let (addrs, _) = model.close_tab(tab_id)?;
            Ok((mid, addrs))
        })?;
        if let Ok(transport) = self.transport_for(&machine_id) {
            for qaddr in addrs {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        self.notify_snapshot();
        Ok(())
    }

    pub async fn reopen_recent(&self) -> Result<ReopenedTab, CoreError> {
        let peek_entry = {
            let guard = self.state.lock().unwrap();
            guard
                .model
                .recent()
                .first()
                .cloned()
                .ok_or_else(|| CoreError::InvalidOperation("no recently closed tabs".into()))?
        };
        let transport = self.transport_for(&peek_entry.machine_id)?;
        let run = transport
            .terminal_run(&TerminalRunParams {
                cwd: Some(peek_entry.folder.clone()),
                labels: initial_agent_labels(
                    Some(local(&peek_entry.space_id, Some(&peek_entry.machine_id))),
                    None,
                ),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&peek_entry.machine_id));

        self.mutate_workspace_and_flush(true, |model| {
            let reopened = model.reopen_recent(&qaddr)?;
            Ok((reopened.machine_id.clone(), reopened))
        })
        .await
    }

    pub fn select_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.select_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        ok
    }

    pub fn settle_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.settle_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        ok
    }

    pub fn unsettle_tab(&self, tab_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.unsettle_tab(tab_id);
        if ok {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        ok
    }

    pub async fn split_pane(
        &self,
        target_pane_id: &str,
        axis: LayoutAxis,
        argv: Vec<String>,
    ) -> Result<String, CoreError> {
        let (machine_id, space_id, tab_id, folder) = {
            let guard = self.state.lock().unwrap();
            let sp = guard
                .model
                .space_of(target_pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?;
            let tb = guard
                .model
                .tab_of(target_pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(target_pane_id.to_owned()))?;
            (
                sp.machine_id.clone(),
                sp.id.clone(),
                tb.id.clone(),
                sp.folder.clone(),
            )
        };
        let transport = self.transport_for(&machine_id)?;
        let run = transport
            .terminal_run(&TerminalRunParams {
                argv,
                cwd: Some(folder),
                labels: initial_agent_labels(
                    Some(local(&space_id, Some(&machine_id))),
                    Some(local(&tab_id, Some(&machine_id))),
                ),
                keep: true,
                ..Default::default()
            })
            .await?;
        let qaddr = qualify(&run.terminal.address, Some(&machine_id));

        self.mutate_workspace_and_flush(true, |model| {
            let placed = model.place_terminal(
                &qaddr,
                TerminalPlacement::SplitPane {
                    target_pane_id: target_pane_id.to_owned(),
                    pane_id: None,
                    axis,
                },
            )?;
            Ok((machine_id, placed.pane_id))
        })
        .await
    }

    pub async fn swap_panes(&self, pane_a: &str, pane_b: &str) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space_of(pane_a)
                .ok_or_else(|| CoreError::PaneNotFound(pane_a.to_owned()))?
                .machine_id
                .clone();
            model.swap_panes(pane_a, pane_b)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn move_pane(
        &self,
        source: &str,
        target: &str,
        edge: Option<PaneEdge>,
    ) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space_of(source)
                .ok_or_else(|| CoreError::PaneNotFound(source.to_owned()))?
                .machine_id
                .clone();
            model.move_pane(source, target, edge)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn rename_pane(&self, pane_id: &str, name: &str) -> Result<(), CoreError> {
        self.mutate_workspace_and_flush(false, |model| {
            let mid = model
                .space_of(pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?
                .machine_id
                .clone();
            model.rename_pane(pane_id, name)?;
            Ok((mid, ()))
        })
        .await
    }

    pub async fn close_pane(&self, pane_id: &str) -> Result<(), CoreError> {
        let (machine_id, addr) = self.mutate_machine_doc(|model| {
            let mid = model
                .space_of(pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.to_owned()))?
                .machine_id
                .clone();
            let (addr, _, _) = model.close_pane(pane_id)?;
            Ok((mid, addr))
        })?;
        if let Ok(transport) = self.transport_for(&machine_id) {
            if let Some(qaddr) = addr {
                let raw = local(&qaddr, Some(&machine_id));
                let _ = transport.terminal_kill(raw).await;
            }
            let _ = self.flush_machine_doc(&machine_id).await;
        }
        let _ = self.persist_client_view();
        self.notify_snapshot();
        Ok(())
    }

    pub fn focus_pane(&self, pane_id: &str) -> bool {
        let ok = self.state.lock().unwrap().model.focus_pane(pane_id);
        if ok {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        ok
    }

    pub fn peek_sub_agent(&self, qualified_addr: &str) -> Result<(), CoreError> {
        self.state
            .lock()
            .unwrap()
            .model
            .peek_sub_agent(qualified_addr)?;
        self.notify_snapshot();
        Ok(())
    }

    pub fn clear_peek(&self) {
        self.state.lock().unwrap().model.clear_peek();
        self.notify_snapshot();
    }

    /// Promotes a Sub-agent into a full Tab or split Pane, updating `terminal.label`, `terminal.keep`, and `doc("herdr-app")`.
    pub async fn keep_sub_agent(
        &self,
        qualified_addr: &str,
        placement: KeepPlacement,
    ) -> Result<String, CoreError> {
        let (machine_id, (pane_id, space_id, tab_id)) = self.mutate_machine_doc(|model| {
            let pane_id = model.keep_sub_agent(qualified_addr, placement)?;
            let sp = model
                .space_of(&pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.clone()))?;
            let tb = model
                .tab_of(&pane_id)
                .ok_or_else(|| CoreError::PaneNotFound(pane_id.clone()))?;
            Ok((
                sp.machine_id.clone(),
                (pane_id, sp.id.clone(), tb.id.clone()),
            ))
        })?;
        let transport = self.transport_for(&machine_id)?;
        let raw_addr = local(qualified_addr, Some(&machine_id));
        let labels = placement_labels(
            Some(local(&space_id, Some(&machine_id))),
            Some(local(&tab_id, Some(&machine_id))),
        );
        transport.terminal_label(raw_addr, labels).await?;
        transport.terminal_keep(raw_addr, true).await?;
        self.flush_machine_doc(&machine_id).await?;
        self.notify_snapshot();
        Ok(pane_id)
    }

    /// Parks a Sub-agent (clears placement labels & keep=false, detaches pane without killing terminal).
    pub async fn park_sub_agent(&self, qualified_addr: &str) -> Result<bool, CoreError> {
        let machine_id = qualified_addr
            .split_once('/')
            .map(|(m, _)| m.to_owned())
            .ok_or_else(|| CoreError::InvalidOperation("missing machine prefix".into()))?;
        let transport = self.transport_for(&machine_id)?;
        let raw_addr = local(qualified_addr, Some(&machine_id));
        let clear = BTreeMap::from([
            ("herdr.space".to_owned(), String::new()),
            ("herdr.tab".to_owned(), String::new()),
        ]);
        transport.terminal_label(raw_addr, clear).await?;
        transport.terminal_keep(raw_addr, false).await?;
        let (_, parked) = self.mutate_machine_doc(|model| {
            let parked = model.park_sub_agent(qualified_addr)?;
            Ok((machine_id.clone(), parked))
        })?;
        if parked {
            self.flush_machine_doc(&machine_id).await?;
        }
        self.notify_snapshot();
        Ok(parked)
    }

    pub async fn mark_terminal_seen(&self, qualified_addr: &str) -> Result<(), CoreError> {
        let patch = {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qualified_addr)
            {
                guard.pending_seen_dwell = None;
            }
            guard.model.mark_terminal_seen(qualified_addr)
        };
        if let Some(labels) = patch
            && let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, labels).await?;
        }
        self.notify_snapshot();
        Ok(())
    }

    pub async fn mark_terminal_unread(&self, qualified_addr: &str) -> Result<(), CoreError> {
        let patch = {
            let mut guard = self.state.lock().unwrap();
            if guard
                .pending_seen_dwell
                .as_ref()
                .is_some_and(|p| p.qualified_addr == qualified_addr)
            {
                guard.pending_seen_dwell = None;
            }
            guard.model.mark_terminal_unread(qualified_addr)
        };
        if let Some(labels) = patch
            && let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, labels).await?;
        }
        self.notify_snapshot();
        Ok(())
    }

    pub(super) async fn schedule_focus_seen_dwell(&self, qualified_addr: &str) {
        let now_ms = self.clock.now_ms();
        let ready = {
            let mut guard = self.state.lock().unwrap();
            match guard.pending_seen_dwell.as_ref() {
                Some(p) if p.qualified_addr == qualified_addr => {
                    if now_ms.saturating_sub(p.focused_at_ms) >= FOCUS_SEEN_DEBOUNCE_MS {
                        guard.pending_seen_dwell = None;
                        true
                    } else {
                        false
                    }
                }
                _ => {
                    guard.pending_seen_dwell = Some(PendingSeenDwell {
                        qualified_addr: qualified_addr.to_owned(),
                        focused_at_ms: now_ms,
                    });
                    false
                }
            }
        };
        if ready {
            let _ = self.mark_terminal_seen(qualified_addr).await;
        }
    }

    /// Flushes any pending focus dwell whose elapsed time reached `FOCUS_SEEN_DEBOUNCE_MS`.
    pub async fn flush_pending_seen_dwell(&self) -> Result<bool, CoreError> {
        let now_ms = self.clock.now_ms();
        let due_addr = {
            let mut guard = self.state.lock().unwrap();
            if let Some(ref pending) = guard.pending_seen_dwell
                && now_ms.saturating_sub(pending.focused_at_ms) >= FOCUS_SEEN_DEBOUNCE_MS
            {
                guard.pending_seen_dwell.take().map(|p| p.qualified_addr)
            } else {
                None
            }
        };
        if let Some(addr) = due_addr {
            self.mark_terminal_seen(&addr).await?;
            return Ok(true);
        }
        Ok(false)
    }

    pub async fn toggle_pinned(
        &self,
        qualified_addr: &str,
        pinned: bool,
    ) -> Result<(), CoreError> {
        let patch = self
            .state
            .lock()
            .unwrap()
            .model
            .toggle_pinned(qualified_addr, pinned);
        if let Some((machine_id, raw)) = qualified_addr.split_once('/')
            && let Ok(transport) = self.transport_for(machine_id)
        {
            transport.terminal_label(raw, patch).await?;
        }
        self.notify_snapshot();
        Ok(())
    }

    pub fn set_inbox_sort_mode(&self, mode: InboxSortMode) -> Result<(), CoreError> {
        self.state.lock().unwrap().inbox_sort_mode = mode;
        self.persist_client_view()?;
        self.notify_snapshot();
        Ok(())
    }

    pub fn set_idle_collapsed(&self, collapsed: bool) -> Result<(), CoreError> {
        self.state.lock().unwrap().idle_collapsed = collapsed;
        self.persist_client_view()?;
        self.notify_snapshot();
        Ok(())
    }

    pub fn toggle_settled(&self, tab_id: &str) -> bool {
        let is_settled = self
            .state
            .lock()
            .unwrap()
            .model
            .tab(tab_id)
            .is_some_and(|t| t.settled.is_some());
        if is_settled {
            self.unsettle_tab(tab_id)
        } else {
            self.settle_tab(tab_id)
        }
    }

    pub fn agent_next(&self) -> Option<String> {
        let target = {
            let mut guard = self.state.lock().unwrap();
            let mode = guard.inbox_sort_mode;
            guard.model.agent_next(mode)
        };
        if target.is_some() {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        target
    }

    pub fn agent_prev(&self) -> Option<String> {
        let target = {
            let mut guard = self.state.lock().unwrap();
            let mode = guard.inbox_sort_mode;
            guard.model.agent_prev(mode)
        };
        if target.is_some() {
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }
        target
    }

    /// Starts a new terminal or agent process, optionally placing it into an existing Space or creating a new Space.
    ///
    /// `name` only labels the local Tab: it is never sent as the program's terminal name, because that name must be a
    /// unique 1-32 lowercase slug and reusing it for a second launch of the same Agent fails.
    #[allow(clippy::too_many_arguments)]
    pub async fn run_new_terminal_or_agent(
        &self,
        machine_id: &str,
        cwd: &str,
        argv: Vec<String>,
        name: Option<String>,
        space_id: Option<String>,
        tab_id: Option<String>,
    ) -> Result<String, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let cwd = self.resolve_remote_folder(machine_id, cwd).await?;
        let target_space_id = match space_id {
            Some(sid) => Some(sid),
            None => self
                .state
                .lock()
                .unwrap()
                .model
                .spaces()
                .iter()
                .find(|s| {
                    s.machine_id == machine_id
                        && s.folder.trim_end_matches('/') == cwd.trim_end_matches('/')
                })
                .map(|s| s.id.clone()),
        };

        if let Some(sid) = target_space_id {
            let local_space = local(&sid, Some(machine_id)).to_owned();
            let local_tab = tab_id
                .as_deref()
                .map(|t| local(t, Some(machine_id)).to_owned())
                .unwrap_or_else(|| fresh_random_id("tb"));
            let full_tab_id = qualify(&local_tab, Some(machine_id));
            let pane_id = qualify(&fresh_random_id("p"), Some(machine_id));

            let run = transport
                .terminal_run(&TerminalRunParams {
                    argv,
                    cwd: Some(cwd),
                    labels: initial_agent_labels(Some(&local_space), Some(&local_tab)),
                    keep: true,
                    ..Default::default()
                })
                .await?;
            let qaddr = qualify(&run.terminal.address, Some(machine_id));

            let tab_name = name.unwrap_or_default();
            let spec = if tab_id.is_some() {
                TerminalPlacement::SplitInTab {
                    space_id: sid,
                    tab_id: full_tab_id,
                    pane_id,
                    axis: LayoutAxis::Row,
                    fallback_tab_name: tab_name,
                }
            } else {
                TerminalPlacement::TabInSpace {
                    space_id: sid,
                    tab_id: full_tab_id,
                    tab_name,
                    pane_id,
                }
            };
            return self
                .mutate_workspace_and_flush(true, |model| {
                    model.place_terminal(&qaddr, spec)?;
                    Ok((machine_id.to_owned(), qaddr))
                })
                .await;
        }

        let initial_tab_name = name.as_deref().map(str::trim).unwrap_or("");
        let (_, qaddr) = self
            .create_space_inner(
                machine_id,
                "",
                &cwd,
                argv,
                SpaceColor::Slate,
                None,
                None,
                initial_tab_name,
            )
            .await?;
        Ok(qaddr)
    }
}

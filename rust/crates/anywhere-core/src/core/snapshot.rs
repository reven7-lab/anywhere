//! Read-only FFI-ready snapshot projections of `AnywhereCore` state.

use super::AnywhereCore;
use crate::lifecycle::{AppLifecycleState, MachineConnectionStatus};
use crate::model::{
    AppModel, InboxProjection, RecentEntry, SpaceColor, list_panes, terminal_of_node,
};
use crate::store::{InboxSortMode, UserPreferences};
use anywhere_protocol::{LayoutNode, local};
use serde::{Deserialize, Serialize};

/// Pane projection inside a `TabSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PaneSnapshot {
    pub id: String,
    pub terminal_addr: Option<String>,
    pub qualified_terminal: Option<String>,
    pub name: Option<String>,
    pub status: Option<String>,
    pub focused: bool,
}

/// Tab projection inside a `SpaceSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct TabSnapshot {
    pub id: String,
    pub name: String,
    pub named: bool,
    pub active: bool,
    pub settled: bool,
    pub zoomed_pane: Option<String>,
    pub focused_pane: Option<String>,
    pub status: Option<String>,
    pub panes: Vec<PaneSnapshot>,
    pub root: LayoutNode,
}

/// Space projection inside `AppSnapshot`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct SpaceSnapshot {
    pub id: String,
    pub machine_id: String,
    pub name: String,
    pub named: bool,
    pub folder: String,
    pub color: SpaceColor,
    pub emoji: Option<String>,
    pub worktree_parent_id: Option<String>,
    pub git_branch: Option<String>,
    pub git_ahead: usize,
    pub git_behind: usize,
    pub git_dirty_count: usize,
    pub active: bool,
    pub active_tab: Option<String>,
    pub tabs: Vec<TabSnapshot>,
}

/// Typed, FFI-ready snapshot of the entire client state.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AppSnapshot {
    pub lifecycle: AppLifecycleState,
    pub demo_mode: bool,
    pub idle_collapsed: bool,
    pub machines: Vec<MachineConnectionStatus>,
    pub spaces: Vec<SpaceSnapshot>,
    pub inbox: InboxProjection,
    pub inbox_priority: InboxProjection,
    pub inbox_by_space: InboxProjection,
    pub active_space_id: Option<String>,
    pub active_tab_id: Option<String>,
    pub focused_pane_id: Option<String>,
    pub focused_terminal: Option<String>,
    pub peeking_terminal: Option<String>,
    pub recent: Vec<RecentEntry>,
    pub preferences: UserPreferences,
}

impl AnywhereCore {
    /// Builds a complete typed `AppSnapshot` ready for Flutter / FRB v2 rendering.
    pub fn snapshot(&self) -> AppSnapshot {
        let guard = self.state.lock().unwrap();
        let m = &guard.model;
        let active_space_id = m.active_space().map(|s| s.id.clone());
        let active_tab_id = m.active_tab().map(|t| t.id.clone());
        let focused_pane_id = m.focused_pane();
        let focused_terminal = m.focused_terminal();
        let peeking_terminal = m.peeking_terminal().map(str::to_owned);

        let spaces = m
            .spaces()
            .iter()
            .map(|s| {
                let active_tid = s.active_tab().map(|t| t.id.clone());
                let tabs = s
                    .tabs
                    .iter()
                    .map(|t| {
                        let fpane = t.focused_pane();
                        let panes = list_panes(&t.root)
                            .into_iter()
                            .map(|node| {
                                let qaddr = terminal_of_node(node).map(str::to_owned);
                                let local_addr = qaddr
                                    .as_deref()
                                    .map(|q| local(q, Some(&s.machine_id)).to_owned());
                                let status = qaddr
                                    .as_deref()
                                    .and_then(|q| m.agent_effective_status(q))
                                    .map(str::to_owned);
                                let name = node
                                    .rest
                                    .get("name")
                                    .and_then(|v| v.as_str())
                                    .map(str::to_owned);
                                PaneSnapshot {
                                    id: node.id.clone(),
                                    terminal_addr: local_addr,
                                    qualified_terminal: qaddr,
                                    name,
                                    status,
                                    focused: fpane.as_deref() == Some(node.id.as_str()),
                                }
                            })
                            .collect();
                        TabSnapshot {
                            id: t.id.clone(),
                            name: AppModel::tab_display_name(s, t),
                            named: !t.name.is_empty(),
                            active: active_tid.as_deref() == Some(t.id.as_str()),
                            settled: t.settled.is_some(),
                            zoomed_pane: t.zoomed.clone(),
                            focused_pane: fpane,
                            status: m.tab_rollup_status(t).map(str::to_owned),
                            panes,
                            root: t.root.clone(),
                        }
                    })
                    .collect();

                let git = guard
                    .repo_git_cache
                    .get(&(s.machine_id.clone(), s.folder.trim_end_matches('/').to_owned()));
                SpaceSnapshot {
                    id: s.id.clone(),
                    machine_id: s.machine_id.clone(),
                    name: m.space_display_name(s),
                    named: !s.name.is_empty(),
                    folder: s.folder.clone(),
                    color: s.color(),
                    emoji: s.emoji(),
                    worktree_parent_id: s.worktree_parent_id(),
                    git_branch: git.and_then(|g| g.branch.clone()),
                    git_ahead: git.map(|g| g.ahead).unwrap_or(0),
                    git_behind: git.map(|g| g.behind).unwrap_or(0),
                    git_dirty_count: git.map(|g| g.dirty_count).unwrap_or(0),
                    active: active_space_id.as_deref() == Some(s.id.as_str()),
                    active_tab: active_tid,
                    tabs,
                }
            })
            .collect();

        let inbox_priority = m.project_inbox(InboxSortMode::Priority);
        let inbox_by_space = m.project_inbox(InboxSortMode::GroupedBySpace);
        let inbox = match guard.inbox_sort_mode {
            InboxSortMode::Priority => inbox_priority.clone(),
            InboxSortMode::GroupedBySpace => inbox_by_space.clone(),
        };

        AppSnapshot {
            lifecycle: guard.lifecycle.lifecycle_state(),
            demo_mode: guard.preferences.demo_mode,
            idle_collapsed: guard.idle_collapsed,
            machines: guard.lifecycle.statuses(),
            spaces,
            inbox,
            inbox_priority,
            inbox_by_space,
            active_space_id,
            active_tab_id,
            focused_pane_id,
            focused_terminal,
            peeking_terminal,
            recent: m.recent().to_vec(),
            preferences: guard.preferences.clone(),
        }
    }

    /// Resolves the `(space_id, tab_id)` containing `qualified_terminal`, if any.
    pub fn resolve_terminal_location(
        &self,
        qualified_terminal: &str,
    ) -> (Option<String>, Option<String>) {
        let guard = self.state.lock().unwrap();
        let Some(pane_id) = guard.model.pane_of(qualified_terminal) else {
            return (None, None);
        };
        let space_id = guard.model.space_of(&pane_id).map(|s| s.id.clone());
        let tab_id = guard.model.tab_of(&pane_id).map(|t| t.id.clone());
        (space_id, tab_id)
    }
}

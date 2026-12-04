//! Remote operations facade (Files, Changes/Diff/Commit, Worktrees, Known Agents, Discovery, Readiness).

use super::{AnywhereCore, CachedRepoGit};
use crate::error::CoreError;
use crate::model::SpaceColor;
use crate::remote_ops::{
    CommitResult, DirectoryListing, DiscoveredMachine, FileDiff, FilePreview, HostReadinessIssue,
    KnownAgentsBundle, RepoStatus, WorktreeInfo, WorktreeOpenTarget, WorktreeRemovalCheck,
    check_host_readiness, discover_machines, execute_worktree_remove, file_diff, git_commit,
    list_directory, preview_file, probe_known_agents, read_cached_known_agents_swr, repo_status,
    validate_worktree_removal, worktree_inspect_removal, worktree_list, worktree_new,
    worktree_open_target,
};
use crate::terminal::TerminalKey;
use anywhere_protocol::local;

impl AnywhereCore {
    pub async fn list_directory(
        &self,
        machine_id: &str,
        root: &str,
        rel_path: &str,
        total_so_far: usize,
    ) -> Result<DirectoryListing, CoreError> {
        let root = self.resolve_remote_folder(machine_id, root).await?;
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        list_directory(&sched, transport.as_ref(), &root, rel_path, total_so_far).await
    }

    pub async fn preview_file(
        &self,
        machine_id: &str,
        path: &str,
    ) -> Result<FilePreview, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        preview_file(&sched, transport.as_ref(), path).await
    }

    pub async fn repo_status(
        &self,
        machine_id: &str,
        cwd: &str,
    ) -> Result<RepoStatus, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let status = repo_status(&sched, transport.as_ref(), cwd).await?;
        let cached = CachedRepoGit {
            branch: status.branch.clone(),
            ahead: status.ahead,
            behind: status.behind,
            dirty_count: status.dirty_count,
        };
        {
            let mut guard = self.state.lock().unwrap();
            guard.repo_git_cache.insert(
                (machine_id.to_owned(), cwd.trim_end_matches('/').to_owned()),
                cached.clone(),
            );
            guard.repo_git_cache.insert(
                (
                    machine_id.to_owned(),
                    status.root.trim_end_matches('/').to_owned(),
                ),
                cached,
            );
        }
        self.notify_snapshot();
        Ok(status)
    }

    pub async fn file_diff(
        &self,
        machine_id: &str,
        root: &str,
        path: &str,
        is_untracked: bool,
        has_head: bool,
    ) -> Result<FileDiff, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        file_diff(&sched, transport.as_ref(), root, path, is_untracked, has_head).await
    }

    pub async fn git_commit(
        &self,
        machine_id: &str,
        root: &str,
        message: &str,
    ) -> Result<CommitResult, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        git_commit(&sched, transport.as_ref(), root, message).await
    }

    pub async fn worktree_list(
        &self,
        machine_id: &str,
        folder: &str,
    ) -> Result<Vec<WorktreeInfo>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        worktree_list(&sched, transport.as_ref(), folder).await
    }

    pub async fn worktree_new(
        &self,
        machine_id: &str,
        repo_folder: &str,
        branch: &str,
        base_ref: Option<&str>,
        worktree_root_override: Option<&str>,
    ) -> Result<WorktreeInfo, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let root_dir = worktree_root_override
            .map(str::to_owned)
            .unwrap_or_else(|| {
                self.state
                    .lock()
                    .unwrap()
                    .preferences
                    .default_worktree_dir
                    .clone()
            });
        worktree_new(&sched, transport.as_ref(), repo_folder, branch, base_ref, &root_dir).await
    }

    pub async fn worktree_open(
        &self,
        machine_id: &str,
        worktree_path: &str,
        main_repo_path: Option<&str>,
    ) -> Result<String, CoreError> {
        let target = {
            let guard = self.state.lock().unwrap();
            worktree_open_target(&guard.model, machine_id, worktree_path, main_repo_path)
        };
        match target {
            WorktreeOpenTarget::ExistingSpace(space_id) => {
                self.state.lock().unwrap().model.select_space(&space_id);
                let _ = self.persist_client_view();
                self.notify_snapshot();
                Ok(space_id)
            }
            WorktreeOpenTarget::NewNestedSpace {
                folder,
                parent_space_id,
            } => {
                self.create_space(
                    machine_id,
                    "",
                    &folder,
                    Vec::new(),
                    SpaceColor::Teal,
                    None,
                    parent_space_id.as_deref(),
                )
                .await
            }
        }
    }

    pub async fn worktree_inspect_removal(
        &self,
        machine_id: &str,
        worktree_path: &str,
    ) -> Result<WorktreeRemovalCheck, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        worktree_inspect_removal(&sched, transport.as_ref(), worktree_path).await
    }

    pub async fn worktree_remove(
        &self,
        machine_id: &str,
        worktree_path: &str,
        force: bool,
    ) -> Result<(), CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        let check = worktree_inspect_removal(&sched, transport.as_ref(), worktree_path).await?;
        validate_worktree_removal(&check, force)?;

        // Close any open Space referencing this worktree and drain/prune its terminals before removing the directory.
        let req_norm = worktree_path.trim_end_matches('/');
        let top_norm = check.worktree_top.trim_end_matches('/');
        let (closed_any, doomed_addrs): (bool, Vec<String>) = {
            let mut guard = self.state.lock().unwrap();
            let space_ids: Vec<String> = guard
                .model
                .spaces()
                .iter()
                .filter(|s| {
                    let folder = s.folder.trim_end_matches('/');
                    s.machine_id == machine_id && (folder == req_norm || folder == top_norm)
                })
                .map(|s| s.id.clone())
                .collect();
            let mut addrs = Vec::new();
            let closed = !space_ids.is_empty();
            for space_id in space_ids {
                if let Ok(space_addrs) = guard.model.delete_space(&space_id) {
                    addrs.extend(space_addrs);
                }
            }
            (closed, addrs)
        };

        if closed_any {
            for qaddr in doomed_addrs {
                let raw = local(&qaddr, Some(machine_id));
                let key = TerminalKey::new(machine_id, raw);
                self.terminals.lock().await.detach_terminal(&key);
                let _ = transport.terminal_kill(raw).await;
                let _ = tokio::time::timeout(
                    std::time::Duration::from_secs(2),
                    transport.terminal_wait(&anywhere_protocol::TerminalWaitParams {
                        terminal: Some(raw.to_owned()),
                        timeout: Some(2.0),
                        ..Default::default()
                    }),
                )
                .await;
                let _ = transport.terminal_remove(raw).await;
            }
            let _ = self.flush_machine_doc(machine_id).await;
            let _ = self.persist_client_view();
            self.notify_snapshot();
        }

        execute_worktree_remove(&sched, transport.as_ref(), &check, force).await
    }

    pub fn read_cached_known_agents(
        &self,
        machine_id: &str,
    ) -> Result<Option<KnownAgentsBundle>, CoreError> {
        read_cached_known_agents_swr(&self.store, self.clock.as_ref(), machine_id)
    }

    pub async fn probe_known_agents(
        &self,
        machine_id: &str,
        force_refresh: bool,
    ) -> Result<KnownAgentsBundle, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        probe_known_agents(
            &sched,
            transport.as_ref(),
            &self.store,
            self.clock.as_ref(),
            machine_id,
            force_refresh,
        )
        .await
    }

    pub async fn discover_machines(
        &self,
        machine_id: &str,
    ) -> Result<Vec<DiscoveredMachine>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        discover_machines(&sched, transport.as_ref()).await
    }

    pub async fn check_host_readiness(
        &self,
        machine_id: &str,
    ) -> Result<Vec<HostReadinessIssue>, CoreError> {
        let transport = self.transport_for(machine_id)?;
        let sched = self.scheduler_for(machine_id);
        check_host_readiness(&sched, transport.as_ref()).await
    }
}

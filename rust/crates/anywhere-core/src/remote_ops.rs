//! Per-machine remote operations over `herdr-core` (`machine.exec` / `file.read`):
//! concurrency-capped scheduler with `$/cancelRequest`, Files, Changes/Diff/Commit,
//! Git Worktree with safety guards, `known_agents` cache, 3-source Machine discovery,
//! and platform host readiness checks.

use crate::clock::Clock;
use crate::error::CoreError;
use crate::model::AppModel;
use crate::programs::{
    KnownAgent, build_powershell_agent_probe_argv, build_unix_agent_probe_argv,
    parse_installed_probe_output, powershell_quote, startable_agents,
};
use crate::store::LocalStore;
use crate::transport::CoreTransport;
use anywhere_protocol::{
    FileReadParams, FileReadResult, MachineExecParams, TemplateInfo,
};
use anywhere_ssh::{MAX_INCLUDE_DEPTH, parse_ssh_config_text};
use base64::Engine;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::collections::{BTreeMap, HashMap, HashSet};
use std::sync::Arc;
use std::time::Duration;
use tokio::sync::Semaphore;

/// Maximum concurrent remote operations (`machine.exec` / `file.read`) per Machine.
pub const MAX_REMOTE_OP_CONCURRENCY: usize = 4;
/// Maximum entries listed per directory in Files.
pub const FILES_PER_DIR_CAP: usize = 500;
/// Maximum total file tree entries across expanded directories.
pub const FILES_TOTAL_CAP: usize = 5_000;
/// Maximum bytes shown in read-only file previews (400 KiB).
pub const FILE_PREVIEW_MAX_BYTES: usize = 400_000;
/// Maximum changed files shown in Changes panel.
pub const CHANGES_MAX_FILES: usize = 1_000;
/// Maximum lines returned in a unified diff preview.
pub const DIFF_MAX_LINES: usize = 1_500;
/// Maximum characters per diff line before truncation.
pub const DIFF_MAX_LINE_CHARS: usize = 4_000;

const GIT_READ_FLAGS: &[&str] = &[
    "--no-optional-locks",
    "-c",
    "core.fsmonitor=false",
    "-c",
    "diff.autoRefreshIndex=false",
];

/// Decoded UTF-8 output of a `machine.exec` invocation.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DecodedExec {
    pub code: i32,
    pub signal: Option<i32>,
    pub stdout: String,
    pub stderr: String,
    pub truncated: bool,
    pub timed_out: bool,
    pub ms: u64,
}

/// Per-Machine remote operation scheduler enforcing concurrency cap = 4 and cancellation.
#[derive(Clone)]
pub struct RemoteOpScheduler {
    semaphore: Arc<Semaphore>,
    default_timeout: Duration,
}

impl Default for RemoteOpScheduler {
    fn default() -> Self {
        Self::new(MAX_REMOTE_OP_CONCURRENCY)
    }
}

impl RemoteOpScheduler {
    pub fn new(max_concurrency: usize) -> Self {
        Self {
            semaphore: Arc::new(Semaphore::new(max_concurrency.max(1))),
            default_timeout: Duration::from_secs(30),
        }
    }

    pub fn with_timeout(mut self, timeout: Duration) -> Self {
        self.default_timeout = timeout;
        self
    }

    /// Runs `machine.exec` under the concurrency semaphore, cancelling via `$/cancelRequest` on drop/timeout.
    pub async fn exec_decoded<T: CoreTransport + ?Sized>(
        &self,
        transport: &T,
        params: &MachineExecParams,
    ) -> Result<DecodedExec, CoreError> {
        let _permit = self
            .semaphore
            .acquire()
            .await
            .map_err(|_| CoreError::Cancelled)?;
        let timeout = params
            .timeout
            .map(|secs| Duration::from_secs_f64(secs.max(0.1)))
            .unwrap_or(self.default_timeout);
        let call = transport.machine_exec_cancellable(params)?;
        let raw = call.wait(timeout).await?;
        let stdout = decode_base64_lossy(&raw.stdout);
        let stderr = decode_base64_lossy(&raw.stderr);
        Ok(DecodedExec {
            code: raw.code.unwrap_or(-1),
            signal: raw.signal,
            stdout,
            stderr,
            truncated: raw.truncated,
            timed_out: raw.timed_out,
            ms: raw.ms,
        })
    }

    /// Runs `file.read` under the concurrency semaphore with cancellation support.
    pub async fn read_file<T: CoreTransport + ?Sized>(
        &self,
        transport: &T,
        params: &FileReadParams,
    ) -> Result<FileReadResult, CoreError> {
        let _permit = self
            .semaphore
            .acquire()
            .await
            .map_err(|_| CoreError::Cancelled)?;
        let call = transport.file_read_cancellable(params)?;
        call.wait(self.default_timeout).await
    }
}

fn decode_base64_lossy(raw: &str) -> String {
    if raw.is_empty() {
        return String::new();
    }
    match base64::engine::general_purpose::STANDARD.decode(raw) {
        Ok(bytes) => String::from_utf8_lossy(&bytes).into_owned(),
        Err(_) => raw.to_owned(),
    }
}

// ---- Files ----

/// Single directory entry returned by `list_directory`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileEntry {
    pub name: String,
    pub rel_path: String,
    pub is_dir: bool,
}

/// Result of listing one remote directory.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DirectoryListing {
    pub root: String,
    pub rel_path: String,
    pub entries: Vec<FileEntry>,
    pub limited: bool,
}

/// Result of a bounded read-only file preview.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FilePreview {
    pub path: String,
    pub language: String,
    pub is_binary: bool,
    pub truncated: bool,
    pub total_lines: usize,
    pub content: Option<String>,
}

/// Guards against Windows UNC paths (`\\server\share`, `//server/share`, `\\?\UNC\...`) and NUL bytes.
pub fn validate_safe_remote_path(path: &str) -> Result<(), CoreError> {
    if path.is_empty() || path.contains('\0') {
        return Err(CoreError::InvalidOperation("invalid empty or NUL path".into()));
    }
    let trimmed = path.trim();
    if trimmed.starts_with(r"\\") || trimmed.starts_with("//") {
        // Reject UNC network paths to avoid unintended remote SMB connections / credential leaks.
        return Err(CoreError::InvalidOperation(format!(
            "UNC network paths are disallowed: {trimmed}"
        )));
    }
    Ok(())
}

/// Lists one directory lazily using symlink-safe Unix `sh` with PowerShell fallback,
/// capped at 500 entries/dir and 5,000 total entries.
pub async fn list_directory<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    root: &str,
    rel_path: &str,
    total_so_far: usize,
) -> Result<DirectoryListing, CoreError> {
    validate_safe_remote_path(root)?;
    let full = if rel_path.is_empty() {
        root.to_owned()
    } else {
        let joined = join_remote_path(root, rel_path);
        validate_safe_remote_path(&joined)?;
        joined
    };

    let script = r#"n=0; for p in "$1"/* "$1"/.[!.]* "$1"/..?*; do [ -e "$p" ] || [ -L "$p" ] || continue; name=${p##*/}; [ "$name" = .git ] && continue; if [ -d "$p" ]; then kind=d; else kind=f; fi; printf "%s\0%s\0" "$kind" "$name"; n=$((n+1)); [ "$n" -gt 500 ] && break; done; test -d "$1""#;
    let unix_params = MachineExecParams {
        argv: vec!["sh".into(), "-c".into(), script.into(), "files".into(), full.clone()],
        ..Default::default()
    };

    let mut raw_entries: Vec<(String, bool)> = Vec::new();
    match scheduler.exec_decoded(transport, &unix_params).await {
        Ok(res) if res.code == 0 => {
            let mut parts = res.stdout.split('\0');
            while let (Some(kind), Some(name)) = (parts.next(), parts.next()) {
                if !name.is_empty() {
                    raw_entries.push((name.to_owned(), kind == "d"));
                }
            }
        }
        Ok(res) if !res.stderr.contains("cannot start sh") => {
            return Err(CoreError::RemoteCommand(if res.stderr.trim().is_empty() {
                "cannot list directory".into()
            } else {
                res.stderr.trim().to_owned()
            }));
        }
        Ok(_) | Err(_) => {
            // Windows PowerShell fallback when `sh` is unavailable.
            let ps_script = format!(
                "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); & {{ param($p) @(Get-ChildItem -LiteralPath $p -Force -ErrorAction Stop | Where-Object Name -ne '.git' | Select-Object -First 501 | ForEach-Object {{ @{{ name=$_.Name; dir=($_.PSIsContainer -and (-not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -or -not $_.LinkType -or ($_.Target -and [IO.Directory]::Exists(([IO.Path]::Combine([IO.Path]::GetDirectoryName($_.FullName), $_.Target[0])))))) }} }}) | ConvertTo-Json -Compress }} {}",
                powershell_quote(&full)
            );
            let ps_res = scheduler
                .exec_decoded(
                    transport,
                    &MachineExecParams {
                        argv: vec!["powershell".into(), "-NoProfile".into(), "-Command".into(), ps_script],
                        ..Default::default()
                    },
                )
                .await?;
            if ps_res.code != 0 {
                return Err(CoreError::RemoteCommand(ps_res.stderr.trim().to_owned()));
            }
            let val: Value = serde_json::from_str(if ps_res.stdout.trim().is_empty() {
                "[]"
            } else {
                ps_res.stdout.trim()
            })?;
            let arr = match val {
                Value::Array(items) => items,
                Value::Object(_) => vec![val],
                _ => Vec::new(),
            };
            for item in arr {
                if let Some(name) = item.get("name").and_then(Value::as_str) {
                    let is_dir = item.get("dir").and_then(Value::as_bool).unwrap_or(false);
                    raw_entries.push((name.to_owned(), is_dir));
                }
            }
        }
    }

    raw_entries.sort_by(|a, b| {
        b.1.cmp(&a.1)
            .then_with(|| a.0.to_lowercase().cmp(&b.0.to_lowercase()))
            .then_with(|| a.0.cmp(&b.0))
    });

    let remaining = FILES_TOTAL_CAP.saturating_sub(total_so_far);
    let max_take = FILES_PER_DIR_CAP.min(remaining);
    let limited = raw_entries.len() > FILES_PER_DIR_CAP || total_so_far + raw_entries.len() > FILES_TOTAL_CAP;

    let entries = raw_entries
        .into_iter()
        .take(max_take)
        .map(|(name, is_dir)| {
            let entry_rel = if rel_path.is_empty() {
                name.clone()
            } else {
                format!("{rel_path}/{name}")
            };
            FileEntry {
                name,
                rel_path: entry_rel,
                is_dir,
            }
        })
        .collect();

    Ok(DirectoryListing {
        root: root.to_owned(),
        rel_path: rel_path.to_owned(),
        entries,
        limited,
    })
}

/// Reads a remote file read-only with binary detection and 400 KiB truncation cap.
pub async fn preview_file<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    path: &str,
) -> Result<FilePreview, CoreError> {
    validate_safe_remote_path(path)?;
    let read = scheduler
        .read_file(
            transport,
            &FileReadParams {
                path: path.to_owned(),
                on: None,
                cwd: None,
                offset: None,
                limit: None,
            },
        )
        .await?;

    let language = language_from_path(path);
    if read.text.contains('\0') {
        return Ok(FilePreview {
            path: path.to_owned(),
            language,
            is_binary: true,
            truncated: false,
            total_lines: read.lines,
            content: None,
        });
    }

    let (content, truncated) = if read.text.len() > FILE_PREVIEW_MAX_BYTES {
        let mut end = FILE_PREVIEW_MAX_BYTES;
        while end > 0 && !read.text.is_char_boundary(end) {
            end -= 1;
        }
        (read.text[..end].to_owned(), true)
    } else {
        (read.text, false)
    };

    Ok(FilePreview {
        path: path.to_owned(),
        language,
        is_binary: false,
        truncated,
        total_lines: read.lines,
        content: Some(content),
    })
}

fn language_from_path(path: &str) -> String {
    let ext = path
        .rsplit('/')
        .next()
        .unwrap_or(path)
        .rsplit_once('.')
        .map(|(_, e)| e.to_ascii_lowercase())
        .unwrap_or_else(|| "txt".into());
    match ext.as_str() {
        "ts" | "tsx" | "mts" | "cts" | "jsx" | "mjs" => "js".into(),
        "toml" => "yaml".into(),
        "jsonc" => "json".into(),
        "svelte" | "vue" => "html".into(),
        other => other.to_owned(),
    }
}

fn join_remote_path(root: &str, rel: &str) -> String {
    let r = root.trim_end_matches('/');
    let p = rel.trim_start_matches('/');
    format!("{r}/{p}")
}

// ---- Changes, Diff & Commit ----

/// Change status of a single file in a Git repository.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ChangedFile {
    pub path: String,
    /// One of `"M"`, `"A"`, `"D"`, `"U"`.
    pub status: String,
    pub staged: bool,
    pub unstaged: bool,
    pub untracked: bool,
    pub additions: usize,
    pub deletions: usize,
    pub binary: bool,
}

/// Shared repository status snapshot used by both Files and Changes views.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct RepoStatus {
    pub root: String,
    pub branch: Option<String>,
    pub ahead: usize,
    pub behind: usize,
    pub dirty_count: usize,
    pub staged_count: usize,
    pub unstaged_count: usize,
    pub untracked_count: usize,
    pub has_head: bool,
    pub files: Vec<ChangedFile>,
    pub limited: bool,
}

/// Single parsed line in a unified diff preview.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiffLine {
    /// `"@"` (hunk header), `"+"`, `"-"`, `" "`, or `""` (info).
    pub kind: String,
    pub line_number: Option<usize>,
    pub text: String,
}

/// Bounded unified diff preview for one file (capped at 1,500 lines).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct FileDiff {
    pub path: String,
    pub lines: Vec<DiffLine>,
    pub truncated: bool,
    pub is_binary: bool,
}

/// Summary returned after `git add -A && git commit -m ...`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct CommitResult {
    pub hash: String,
    pub summary: String,
}

async fn run_git<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    cwd: &str,
    args: Vec<String>,
    timeout_secs: Option<f64>,
) -> Result<DecodedExec, CoreError> {
    let mut argv = vec!["git".to_owned()];
    argv.extend(args);
    scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv,
                cwd: Some(cwd.to_owned()),
                timeout: timeout_secs,
                ..Default::default()
            },
        )
        .await
}

fn git_read_args(extra: &[&str]) -> Vec<String> {
    GIT_READ_FLAGS
        .iter()
        .chain(extra.iter())
        .map(|s| (*s).to_owned())
        .collect()
}

/// Collects repository status: branch, ahead/behind, staged/unstaged/untracked counts, and numstats.
pub async fn repo_status<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    cwd: &str,
) -> Result<RepoStatus, CoreError> {
    validate_safe_remote_path(cwd)?;
    let top = run_git(
        scheduler,
        transport,
        cwd,
        vec!["rev-parse".into(), "--show-toplevel".into()],
        None,
    )
    .await?;
    if top.code != 0 {
        return Err(CoreError::RemoteCommand("Not a git repository".into()));
    }
    let root = top.stdout.trim().to_owned();

    let status_res = run_git(
        scheduler,
        transport,
        &root,
        git_read_args(&[
            "status",
            "--porcelain=v1",
            "-z",
            "--no-renames",
            "--untracked-files=all",
        ]),
        None,
    )
    .await?;
    if status_res.code != 0 {
        return Err(CoreError::RemoteCommand(status_res.stderr.trim().to_owned()));
    }

    let branch_res = run_git(
        scheduler,
        transport,
        &root,
        git_read_args(&["rev-parse", "--abbrev-ref", "HEAD"]),
        None,
    )
    .await
    .ok();
    let branch = branch_res
        .filter(|r| r.code == 0)
        .map(|r| r.stdout.trim().to_owned())
        .filter(|b| !b.is_empty());

    let (behind, ahead) = match run_git(
        scheduler,
        transport,
        &root,
        git_read_args(&["rev-list", "--left-right", "--count", "@{u}...HEAD"]),
        None,
    )
    .await
    {
        Ok(r) if r.code == 0 => {
            let mut parts = r.stdout.split_whitespace();
            let b = parts.next().and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
            let a = parts.next().and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
            (b, a)
        }
        _ => (0, 0),
    };

    let raw_entries: Vec<&str> = status_res
        .stdout
        .split('\0')
        .filter(|e| e.len() >= 4)
        .collect();
    let limited = raw_entries.len() > CHANGES_MAX_FILES;
    let shown = &raw_entries[..raw_entries.len().min(CHANGES_MAX_FILES)];

    let tracked = shown.iter().any(|e| !e.starts_with("??"));
    let has_head = tracked
        && run_git(
            scheduler,
            transport,
            &root,
            git_read_args(&["rev-parse", "--verify", "HEAD"]),
            None,
        )
        .await
        .is_ok_and(|r| r.code == 0);

    let mut stats: HashMap<String, (usize, usize, bool)> = HashMap::new();
    if tracked {
        let stat_cmds: Vec<Vec<String>> = if has_head {
            vec![git_read_args(&["diff", "HEAD", "--numstat", "-z", "--no-renames"])]
        } else {
            vec![
                git_read_args(&["diff", "--cached", "--numstat", "-z", "--no-renames"]),
                git_read_args(&["diff", "--numstat", "-z", "--no-renames"]),
            ]
        };
        for cmd in stat_cmds {
            let res = run_git(scheduler, transport, &root, cmd, None).await?;
            if res.code == 0 {
                for entry in res.stdout.split('\0').filter(|s| !s.is_empty()) {
                    let mut parts = entry.splitn(3, '\t');
                    if let (Some(a), Some(d), Some(path)) =
                        (parts.next(), parts.next(), parts.next())
                    {
                        let bin = a == "-";
                        let add = a.parse::<usize>().unwrap_or(0);
                        let del = d.parse::<usize>().unwrap_or(0);
                        let slot = stats.entry(path.to_owned()).or_insert((0, 0, false));
                        slot.0 += add;
                        slot.1 += del;
                        slot.2 |= bin;
                    }
                }
            }
        }
    }

    let mut files = Vec::with_capacity(shown.len());
    let mut staged_count = 0usize;
    let mut unstaged_count = 0usize;
    let mut untracked_count = 0usize;

    for entry in shown {
        let xy = &entry[..2];
        let path = entry[3..].to_owned();
        let x = xy.as_bytes()[0] as char;
        let y = xy.as_bytes()[1] as char;
        let untracked = xy == "??";
        let staged = !untracked && x != ' ';
        let unstaged = !untracked && y != ' ';
        if untracked {
            untracked_count += 1;
        }
        if staged {
            staged_count += 1;
        }
        if unstaged {
            unstaged_count += 1;
        }
        let conflict = xy.contains('U') || xy == "AA" || xy == "DD";
        let status = if conflict {
            "U"
        } else if xy.contains('D') {
            "D"
        } else if untracked || xy.contains('A') {
            "A"
        } else {
            "M"
        };
        let (additions, deletions, binary) = stats.get(&path).copied().unwrap_or((0, 0, false));
        files.push(ChangedFile {
            path,
            status: status.to_owned(),
            staged,
            unstaged,
            untracked,
            additions,
            deletions,
            binary,
        });
    }

    let dirty_count = files.len();
    Ok(RepoStatus {
        root,
        branch,
        ahead,
        behind,
        dirty_count,
        staged_count,
        unstaged_count,
        untracked_count,
        has_head,
        files,
        limited,
    })
}

/// Computes a bounded unified diff preview (capped at 1,500 lines and 4,000 chars/line).
pub async fn file_diff<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    root: &str,
    path: &str,
    is_untracked: bool,
    has_head: bool,
) -> Result<FileDiff, CoreError> {
    validate_safe_remote_path(root)?;
    let raw_lines: Vec<String>;
    let mut is_binary = false;

    if is_untracked || !has_head {
        let preview = preview_file(scheduler, transport, &join_remote_path(root, path)).await?;
        if preview.is_binary {
            return Ok(FileDiff {
                path: path.to_owned(),
                lines: vec![DiffLine {
                    kind: String::new(),
                    line_number: None,
                    text: "Binary file · no text diff".into(),
                }],
                truncated: false,
                is_binary: true,
            });
        }
        let body = preview.content.unwrap_or_default();
        let body_lines: Vec<&str> = body.trim_end_matches('\n').split('\n').collect();
        let mut lines = Vec::with_capacity(body_lines.len() + 1);
        lines.push(format!("@@ -0,0 +1,{} @@", body_lines.len()));
        for l in body_lines {
            lines.push(format!("+{l}"));
        }
        raw_lines = lines;
    } else {
        let mut args = git_read_args(&["diff"]);
        if has_head {
            args.push("HEAD".into());
        }
        args.extend([
            "--no-ext-diff".into(),
            "--no-textconv".into(),
            "--no-color".into(),
            "--".into(),
            path.to_owned(),
        ]);
        let res = run_git(scheduler, transport, root, args, None).await?;
        if res.code != 0 {
            return Err(CoreError::RemoteCommand(res.stderr.trim().to_owned()));
        }
        let all: Vec<&str> = res.stdout.trim_end_matches('\n').split('\n').collect();
        if let Some(first_hunk) = all.iter().position(|l| l.starts_with("@@")) {
            raw_lines = all[first_hunk..].iter().map(|s| (*s).to_owned()).collect();
        } else {
            is_binary = res.stdout.contains("Binary files");
            raw_lines = vec![if is_binary {
                "Binary file changed".into()
            } else {
                "No text diff available".into()
            }];
        }
    }

    let truncated = raw_lines.len() > DIFF_MAX_LINES;
    let bounded = raw_lines
        .into_iter()
        .take(DIFF_MAX_LINES)
        .map(|line| {
            if line.chars().count() > DIFF_MAX_LINE_CHARS {
                let mut s: String = line.chars().take(DIFF_MAX_LINE_CHARS).collect();
                s.push_str("… (line truncated)");
                s
            } else {
                line
            }
        });

    let mut old_no = 0usize;
    let mut new_no = 0usize;
    let mut parsed = Vec::new();
    for line in bounded {
        if let Some((o, n)) = parse_hunk_header(&line) {
            old_no = o;
            new_no = n;
            parsed.push(DiffLine {
                kind: "@".into(),
                line_number: None,
                text: line,
            });
        } else if let Some(rest) = line.strip_prefix('-') {
            let num = old_no;
            old_no += 1;
            parsed.push(DiffLine {
                kind: "-".into(),
                line_number: Some(num),
                text: rest.to_owned(),
            });
        } else if let Some(rest) = line.strip_prefix('+') {
            let num = new_no;
            new_no += 1;
            parsed.push(DiffLine {
                kind: "+".into(),
                line_number: Some(num),
                text: rest.to_owned(),
            });
        } else if let Some(rest) = line.strip_prefix(' ') {
            old_no += 1;
            let num = new_no;
            new_no += 1;
            parsed.push(DiffLine {
                kind: " ".into(),
                line_number: Some(num),
                text: rest.to_owned(),
            });
        } else {
            parsed.push(DiffLine {
                kind: String::new(),
                line_number: None,
                text: line,
            });
        }
    }

    Ok(FileDiff {
        path: path.to_owned(),
        lines: parsed,
        truncated,
        is_binary,
    })
}

fn parse_hunk_header(line: &str) -> Option<(usize, usize)> {
    let rest = line.strip_prefix("@@ -")?;
    let (old_part, after_old) = rest.split_once(" +")?;
    let old_start = old_part.split(',').next()?.parse::<usize>().ok()?;
    let new_start = after_old
        .split([' ', ','])
        .next()?
        .parse::<usize>()
        .ok()?;
    Some((old_start, new_start))
}

/// Stages all changes (`git add -A`) and creates a commit using direct argv passing.
pub async fn git_commit<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    root: &str,
    message: &str,
) -> Result<CommitResult, CoreError> {
    validate_safe_remote_path(root)?;
    let msg = message.trim();
    if msg.is_empty() {
        return Err(CoreError::InvalidOperation(
            "commit message cannot be empty".into(),
        ));
    }

    let add = run_git(
        scheduler,
        transport,
        root,
        vec!["add".into(), "-A".into()],
        None,
    )
    .await?;
    if add.code != 0 {
        return Err(CoreError::RemoteCommand(
            if add.stderr.trim().is_empty() {
                add.stdout.trim().to_owned()
            } else {
                add.stderr.trim().to_owned()
            },
        ));
    }

    let commit = run_git(
        scheduler,
        transport,
        root,
        vec!["commit".into(), "-m".into(), msg.to_owned()],
        None,
    )
    .await?;
    if commit.code != 0 {
        return Err(CoreError::RemoteCommand(
            if commit.stderr.trim().is_empty() {
                commit.stdout.trim().to_owned()
            } else {
                commit.stderr.trim().to_owned()
            },
        ));
    }

    let hash_res = run_git(
        scheduler,
        transport,
        root,
        vec!["rev-parse".into(), "--short".into(), "HEAD".into()],
        None,
    )
    .await?;
    let hash = if hash_res.code == 0 {
        hash_res.stdout.trim().to_owned()
    } else {
        String::new()
    };
    let summary = commit
        .stdout
        .lines()
        .next()
        .unwrap_or("Committed")
        .trim()
        .to_owned();
    Ok(CommitResult { hash, summary })
}

// ---- Git Worktree ----

/// One Git worktree checkout entry.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WorktreeInfo {
    pub path: String,
    pub branch: Option<String>,
    pub is_main: bool,
    pub locked: Option<String>,
    pub committed_at_unix: u64,
}

/// Pre-removal safety audit of a linked Git worktree.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WorktreeRemovalCheck {
    pub repo_main: String,
    pub worktree_top: String,
    pub is_linked: bool,
    pub dirty: bool,
    pub has_submodules: bool,
    pub unpushed_submodules: Vec<String>,
    pub locked: Option<String>,
}

/// Outcome of `worktree_open_target`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum WorktreeOpenTarget {
    ExistingSpace(String),
    NewNestedSpace {
        folder: String,
        parent_space_id: Option<String>,
    },
}

struct RepoCoords {
    top: String,
    main: String,
    name: String,
    linked: bool,
}

async fn repo_coords<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    folder: &str,
) -> Result<RepoCoords, CoreError> {
    let top = run_git(
        scheduler,
        transport,
        folder,
        vec!["rev-parse".into(), "--show-toplevel".into()],
        None,
    )
    .await?;
    let common = run_git(
        scheduler,
        transport,
        folder,
        vec![
            "rev-parse".into(),
            "--path-format=absolute".into(),
            "--git-common-dir".into(),
        ],
        None,
    )
    .await?;
    if top.code != 0 || common.code != 0 {
        return Err(CoreError::RemoteCommand(format!(
            "{folder} is not in a git repository"
        )));
    }
    let top_path = top.stdout.trim().to_owned();
    let common_path = common.stdout.trim().to_owned();
    let main = common_path
        .strip_suffix("/.git")
        .unwrap_or(&common_path)
        .to_owned();
    let parts: Vec<&str> = main.split('/').filter(|s| !s.is_empty()).collect();
    let name = match parts.last().copied() {
        Some(".bare") => parts
            .get(parts.len().saturating_sub(2))
            .copied()
            .unwrap_or("repo")
            .to_owned(),
        Some(last) => last.to_owned(),
        None => "repo".to_owned(),
    };
    let linked = main != top_path;
    Ok(RepoCoords {
        top: top_path,
        main,
        name,
        linked,
    })
}

/// Lists all non-bare, non-prunable worktrees of the Git repository containing `folder`.
pub async fn worktree_list<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    folder: &str,
) -> Result<Vec<WorktreeInfo>, CoreError> {
    validate_safe_remote_path(folder)?;
    let repo = repo_coords(scheduler, transport, folder).await?;
    let list = run_git(
        scheduler,
        transport,
        &repo.main,
        vec![
            "-c".into(),
            "core.quotePath=false".into(),
            "worktree".into(),
            "list".into(),
            "--porcelain".into(),
        ],
        None,
    )
    .await?;
    if list.code != 0 {
        return Err(CoreError::RemoteCommand(list.stderr.trim().to_owned()));
    }

    let refs = run_git(
        scheduler,
        transport,
        &repo.main,
        vec![
            "for-each-ref".into(),
            "--format=%(refname:short)\t%(committerdate:unix)".into(),
            "refs/heads".into(),
        ],
        None,
    )
    .await
    .ok();
    let mut when: HashMap<String, u64> = HashMap::new();
    if let Some(r) = refs.filter(|r| r.code == 0) {
        for line in r.stdout.lines() {
            if let Some((b, ts)) = line.split_once('\t') {
                when.insert(b.to_owned(), ts.parse::<u64>().unwrap_or(0));
            }
        }
    }

    let mut out = Vec::new();
    for block in list.stdout.split("\n\n") {
        let lines: Vec<&str> = block.lines().collect();
        let Some(path) = lines
            .iter()
            .find_map(|l| l.strip_prefix("worktree "))
            .map(str::trim)
        else {
            continue;
        };
        if lines
            .iter()
            .any(|l| *l == "bare" || l.starts_with("prunable"))
        {
            continue;
        }
        let branch = lines
            .iter()
            .find_map(|l| l.strip_prefix("branch "))
            .map(|b| b.strip_prefix("refs/heads/").unwrap_or(b).to_owned());
        let locked = lines.iter().find_map(|l| {
            if *l == "locked" {
                Some(String::new())
            } else {
                l.strip_prefix("locked ").map(str::to_owned)
            }
        });
        let is_main = out.is_empty();
        let committed_at_unix = branch
            .as_deref()
            .and_then(|b| when.get(b).copied())
            .unwrap_or(0);
        out.push(WorktreeInfo {
            path: path.to_owned(),
            branch,
            is_main,
            locked,
            committed_at_unix,
        });
    }
    out.sort_by(|a, b| {
        b.is_main
            .cmp(&a.is_main)
            .then_with(|| b.committed_at_unix.cmp(&a.committed_at_unix))
    });
    Ok(out)
}

/// Creates a new Git worktree for `branch` (checking out existing branch or creating `-b` from `base_ref`).
pub async fn worktree_new<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    repo_folder: &str,
    branch: &str,
    base_ref: Option<&str>,
    worktree_root: &str,
) -> Result<WorktreeInfo, CoreError> {
    validate_safe_remote_path(repo_folder)?;
    let branch = branch.trim();
    if branch.is_empty() {
        return Err(CoreError::InvalidOperation("branch name cannot be empty".into()));
    }
    let repo = repo_coords(scheduler, transport, repo_folder).await?;
    let resolved_root = expand_remote_tilde(scheduler, transport, worktree_root).await?;
    validate_safe_remote_path(&resolved_root)?;

    let slug = slugify_branch(branch);
    let trimmed_root = resolved_root.trim_end_matches('/');
    let full_suffix = format!("/{}/{slug}", repo.name);
    let repo_suffix = format!("/{}", repo.name);
    let target_path = if trimmed_root.ends_with(&full_suffix) {
        trimmed_root.to_owned()
    } else if trimmed_root.ends_with(&repo_suffix) {
        format!("{trimmed_root}/{slug}")
    } else {
        format!("{trimmed_root}/{}/{slug}", repo.name)
    };

    let exists = run_git(
        scheduler,
        transport,
        &repo.main,
        vec![
            "show-ref".into(),
            "--verify".into(),
            "--quiet".into(),
            format!("refs/heads/{branch}"),
        ],
        None,
    )
    .await?
    .code
        == 0;

    let add_args = if exists {
        vec![
            "worktree".into(),
            "add".into(),
            target_path.clone(),
            branch.to_owned(),
        ]
    } else {
        vec![
            "worktree".into(),
            "add".into(),
            "-b".into(),
            branch.to_owned(),
            target_path.clone(),
            base_ref.unwrap_or("HEAD").to_owned(),
        ]
    };

    let res = run_git(scheduler, transport, &repo.top, add_args, Some(120.0)).await?;
    if res.code != 0 {
        return Err(CoreError::RemoteCommand(if res.stderr.trim().is_empty() {
            "git worktree add failed".into()
        } else {
            res.stderr.trim().to_owned()
        }));
    }

    Ok(WorktreeInfo {
        path: target_path,
        branch: Some(branch.to_owned()),
        is_main: false,
        locked: None,
        committed_at_unix: 0,
    })
}

/// Resolves whether opening `worktree_path` selects an existing Space or needs a new nested Space.
pub fn worktree_open_target(
    model: &AppModel,
    machine_id: &str,
    worktree_path: &str,
    main_repo_path: Option<&str>,
) -> WorktreeOpenTarget {
    let norm = worktree_path.trim_end_matches('/');
    if let Some(existing) = model.spaces().iter().find(|s| {
        s.machine_id == machine_id && s.folder.trim_end_matches('/') == norm
    }) {
        return WorktreeOpenTarget::ExistingSpace(existing.id.clone());
    }
    let parent_space_id = main_repo_path.and_then(|main_p| {
        let m_norm = main_p.trim_end_matches('/');
        model
            .spaces()
            .iter()
            .find(|s| s.machine_id == machine_id && s.folder.trim_end_matches('/') == m_norm)
            .map(|s| s.id.clone())
    });
    WorktreeOpenTarget::NewNestedSpace {
        folder: worktree_path.to_owned(),
        parent_space_id,
    }
}

/// Inspects a worktree for dirty working tree, recursive unpushed nested submodules, and lock state.
pub async fn worktree_inspect_removal<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    worktree_path: &str,
) -> Result<WorktreeRemovalCheck, CoreError> {
    validate_safe_remote_path(worktree_path)?;
    let repo = repo_coords(scheduler, transport, worktree_path).await?;
    if !repo.linked {
        return Ok(WorktreeRemovalCheck {
            repo_main: repo.main,
            worktree_top: repo.top,
            is_linked: false,
            dirty: false,
            has_submodules: false,
            unpushed_submodules: Vec::new(),
            locked: None,
        });
    }

    let status = run_git(
        scheduler,
        transport,
        &repo.top,
        vec![
            "--no-optional-locks".into(),
            "-c".into(),
            "core.fsmonitor=false".into(),
            "status".into(),
            "--porcelain".into(),
        ],
        None,
    )
    .await?;
    if status.code != 0 {
        return Err(CoreError::RemoteCommand(status.stderr.trim().to_owned()));
    }
    let dirty = !status.stdout.trim().is_empty();

    let (has_submodules, unpushed_submodules) =
        inspect_unpushed_submodules(scheduler, transport, &repo.top).await?;

    let list = run_git(
        scheduler,
        transport,
        &repo.main,
        vec![
            "-c".into(),
            "core.quotePath=false".into(),
            "worktree".into(),
            "list".into(),
            "--porcelain".into(),
        ],
        None,
    )
    .await?;
    let mut locked = None;
    if list.code == 0 {
        let wanted = format!("worktree {}", repo.top);
        for block in list.stdout.split("\n\n") {
            let lines: Vec<&str> = block.lines().collect();
            if lines.first().copied() == Some(wanted.as_str()) {
                locked = lines.iter().find_map(|l| {
                    if *l == "locked" {
                        Some("locked".to_owned())
                    } else {
                        l.strip_prefix("locked ").map(str::to_owned)
                    }
                });
                break;
            }
        }
    }

    Ok(WorktreeRemovalCheck {
        repo_main: repo.main,
        worktree_top: repo.top,
        is_linked: true,
        dirty,
        has_submodules,
        unpushed_submodules,
        locked,
    })
}

/// Validates safety guards before closing Spaces or running `git worktree remove`.
/// Locked worktrees are strictly refused even when `force` is true.
pub(crate) fn validate_worktree_removal(
    check: &WorktreeRemovalCheck,
    force: bool,
) -> Result<(), CoreError> {
    if !check.is_linked {
        return Err(CoreError::InvalidOperation(
            "cannot remove the repository's main checkout as a worktree".into(),
        ));
    }
    if check.locked.is_some()
        || (!force && (check.dirty || !check.unpushed_submodules.is_empty()))
    {
        let mut reasons = Vec::new();
        if let Some(ref reason) = check.locked {
            if reason == "locked" || reason.is_empty() {
                reasons.push(
                    "worktree is locked; unlock it with `git worktree unlock` first".to_owned(),
                );
            } else {
                reasons.push(format!(
                    "worktree is locked ({reason}); unlock it with `git worktree unlock` first"
                ));
            }
        }
        if check.dirty {
            reasons.push("worktree has uncommitted changes".to_owned());
        }
        if !check.unpushed_submodules.is_empty() {
            reasons.push(format!(
                "submodules have unpushed commits: {}",
                check.unpushed_submodules.join(", ")
            ));
        }
        return Err(CoreError::UnsafeWorktreeRemoval {
            reason: reasons.join("; "),
            dirty: check.dirty,
            unpushed_submodules: check.unpushed_submodules.clone(),
            locked: check.locked.clone(),
        });
    }
    Ok(())
}

/// Runs `git worktree remove` after validation and any Space/terminal teardown have completed.
pub(crate) async fn execute_worktree_remove<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    check: &WorktreeRemovalCheck,
    force: bool,
) -> Result<(), CoreError> {
    let mut args = vec!["worktree".into(), "remove".into()];
    if force || check.dirty || check.has_submodules {
        args.push("--force".into());
    }
    args.push(check.worktree_top.clone());
    let res = run_git(scheduler, transport, &check.repo_main, args, Some(120.0)).await?;
    if res.code != 0 {
        return Err(CoreError::RemoteCommand(if res.stderr.trim().is_empty() {
            "git worktree remove failed".into()
        } else {
            res.stderr.trim().to_owned()
        }));
    }
    Ok(())
}

/// Safely removes a linked Git worktree, refusing locked worktrees and refusing dirty trees or
/// unpushed nested submodules unless `force` is explicitly confirmed.
pub async fn worktree_remove<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    worktree_path: &str,
    force: bool,
) -> Result<(), CoreError> {
    let check = worktree_inspect_removal(scheduler, transport, worktree_path).await?;
    validate_worktree_removal(&check, force)?;
    execute_worktree_remove(scheduler, transport, &check, force).await
}

struct SubmoduleRecord {
    name: String,
    dir: String,
    pinned: String,
}

async fn inspect_unpushed_submodules<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    worktree_top: &str,
) -> Result<(bool, Vec<String>), CoreError> {
    let git_dir = run_git(
        scheduler,
        transport,
        worktree_top,
        vec!["rev-parse".into(), "--absolute-git-dir".into()],
        None,
    )
    .await?;
    if git_dir.code != 0 {
        return Err(CoreError::RemoteCommand(git_dir.stderr.trim().to_owned()));
    }
    let root_git_dir = git_dir.stdout.trim().to_owned();
    let mut mods = Vec::new();
    let mut queue = vec![(
        root_git_dir.clone(),
        vec!["--file".to_owned(), format!("{worktree_top}/.gitmodules")],
        String::new(),
    )];

    while let Some((cur_git_dir, cfg_args, parent_prefix)) = queue.pop() {
        let mut args = vec!["--git-dir".into(), cur_git_dir.clone(), "config".into()];
        args.extend(cfg_args);
        args.extend([
            "-z".into(),
            "--get-regexp".into(),
            "^submodule\\..*\\.path$".into(),
        ]);
        let keys = run_git(scheduler, transport, &cur_git_dir, args, None).await?;
        if keys.code != 0 {
            continue;
        }
        for record in keys.stdout.split('\0').filter(|s| !s.is_empty()) {
            let Some((key_part, rel_sub_path)) = record.split_once('\n') else {
                continue;
            };
            let Some(name) = key_part
                .strip_prefix("submodule.")
                .and_then(|s| s.strip_suffix(".path"))
            else {
                continue;
            };
            let sub_dir = format!("{cur_git_dir}/modules/{name}");
            let has_dir = run_git(
                scheduler,
                transport,
                &cur_git_dir,
                vec![
                    "--git-dir".into(),
                    sub_dir.clone(),
                    "rev-parse".into(),
                    "--git-dir".into(),
                ],
                None,
            )
            .await?
            .code
                == 0;
            if !has_dir {
                continue;
            }
            let pinned_res = run_git(
                scheduler,
                transport,
                &cur_git_dir,
                vec![
                    "--git-dir".into(),
                    cur_git_dir.clone(),
                    "rev-parse".into(),
                    format!("HEAD:{rel_sub_path}"),
                ],
                None,
            )
            .await?;
            let pinned = if pinned_res.code == 0 {
                pinned_res.stdout.trim().to_owned()
            } else {
                String::new()
            };
            let full_name = format!("{parent_prefix}{name}");
            mods.push(SubmoduleRecord {
                name: full_name.clone(),
                dir: sub_dir.clone(),
                pinned,
            });
            let nested = run_git(
                scheduler,
                transport,
                &cur_git_dir,
                vec![
                    "--git-dir".into(),
                    sub_dir.clone(),
                    "cat-file".into(),
                    "-e".into(),
                    "HEAD:.gitmodules".into(),
                ],
                None,
            )
            .await?
            .code
                == 0;
            if nested {
                queue.push((
                    sub_dir,
                    vec!["--blob".into(), "HEAD:.gitmodules".into()],
                    format!("{full_name}/"),
                ));
            }
        }
    }

    let mut unpushed = Vec::new();
    for m in &mods {
        let mut args = vec![
            "--git-dir".into(),
            m.dir.clone(),
            "rev-list".into(),
            "-n1".into(),
            "--all".into(),
            "--not".into(),
            "--remotes".into(),
        ];
        if !m.pinned.is_empty() {
            args.push(m.pinned.clone());
        }
        let res = run_git(scheduler, transport, &root_git_dir, args, None).await?;
        if res.code != 0 {
            return Err(CoreError::RemoteCommand(format!(
                "could not check submodule {}: {}",
                m.name,
                res.stderr.trim()
            )));
        }
        if !res.stdout.trim().is_empty() {
            unpushed.push(m.name.clone());
        }
    }

    Ok((!mods.is_empty(), unpushed))
}

pub(crate) async fn expand_remote_tilde<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    raw: &str,
) -> Result<String, CoreError> {
    let trimmed = raw.trim().replace('\\', "/");
    if trimmed != "~" && !trimmed.starts_with("~/") {
        return Ok(trimmed);
    }
    let home = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec!["sh".into(), "-c".into(), "printf %s \"$HOME\"".into()],
                ..Default::default()
            },
        )
        .await?;
    let home_dir = home.stdout.trim().trim_end_matches('/').to_owned();
    if home_dir.is_empty() {
        return Err(CoreError::RemoteCommand(
            "could not resolve remote HOME directory".into(),
        ));
    }
    Ok(format!("{home_dir}{}", &trimmed[1..]))
}

pub fn slugify_branch(branch: &str) -> String {
    let mut out = String::new();
    let mut prev_dash = false;
    for ch in branch.chars() {
        if ch.is_alphanumeric() || matches!(ch, '.' | '_' | '-') {
            out.push(ch);
            prev_dash = false;
        } else if !prev_dash {
            out.push('-');
            prev_dash = true;
        }
    }
    let trimmed = out.trim_matches('-').to_owned();
    if !trimmed.is_empty() {
        return trimmed;
    }
    let h = branch
        .bytes()
        .fold(2166136261u32, |acc, b| (acc ^ u32::from(b)).wrapping_mul(16777619));
    format!("branch-{h:08x}")
}

// ---- known_agents & templates.list ----

/// Combined startable agents (with installation status) + role templates for a Machine.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KnownAgentsBundle {
    pub agents: Vec<KnownAgent>,
    pub templates: Vec<TemplateInfo>,
    pub from_cache: bool,
    pub stale: bool,
}

#[derive(Serialize, Deserialize)]
struct CachedAgentsPayload {
    agents: Vec<KnownAgent>,
    templates: Vec<TemplateInfo>,
}

/// Stale-while-revalidate cache read for `known_agents` (returns cached data immediately if present).
pub fn read_cached_known_agents_swr(
    store: &LocalStore,
    clock: &dyn Clock,
    machine_id: &str,
) -> Result<Option<KnownAgentsBundle>, CoreError> {
    let Some(cached) = store.load_cached_known_agents(machine_id, clock.now_ms())? else {
        return Ok(None);
    };
    let payload: CachedAgentsPayload = serde_json::from_str(&cached.agents_json)?;
    Ok(Some(KnownAgentsBundle {
        agents: payload.agents,
        templates: payload.templates,
        from_cache: true,
        stale: cached.is_stale,
    }))
}

/// Probes installed CLI agents via a single batched `machine.exec`, merges with `templates.list`,
/// and caches results in SQLite for 60 seconds.
pub async fn probe_known_agents<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    store: &LocalStore,
    clock: &dyn Clock,
    machine_id: &str,
    force_refresh: bool,
) -> Result<KnownAgentsBundle, CoreError> {
    let now_ms = clock.now_ms();
    if !force_refresh
        && let Some(cached) = store.load_cached_known_agents(machine_id, now_ms)?
        && !cached.is_stale
        && let Ok(payload) = serde_json::from_str::<CachedAgentsPayload>(&cached.agents_json)
    {
        return Ok(KnownAgentsBundle {
            agents: payload.agents,
            templates: payload.templates,
            from_cache: true,
            stale: false,
        });
    }

    let catalog = startable_agents();
    let commands: Vec<String> = catalog
        .iter()
        .filter_map(|a| a.run.first().cloned())
        .collect();

    let unix_argv = build_unix_agent_probe_argv(&commands);
    let exec_res = match scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: unix_argv,
                ..Default::default()
            },
        )
        .await
    {
        Ok(res) if res.code == 0 && res.stdout.contains("herdr-check-complete") => res,
        _ => {
            let ps_argv = build_powershell_agent_probe_argv(&commands);
            let mut argv = vec!["powershell.exe".to_owned()];
            argv.extend(ps_argv);
            scheduler
                .exec_decoded(
                    transport,
                    &MachineExecParams {
                        argv,
                        ..Default::default()
                    },
                )
                .await?
        }
    };

    let installed: HashSet<String> = parse_installed_probe_output(
        &commands,
        exec_res.code,
        &exec_res.stdout,
        &exec_res.stderr,
    )?
    .into_iter()
    .collect();

    let agents: Vec<KnownAgent> = catalog
        .into_iter()
        .map(|a| {
            let ok = a.run.first().is_some_and(|cmd| installed.contains(cmd));
            KnownAgent {
                key: a.key,
                name: a.name,
                icon: a.icon,
                tint: a.tint,
                tile: a.tile,
                color: a.color,
                run: a.run,
                installed: ok,
            }
        })
        .collect();

    let templates = transport
        .templates_list()
        .await
        .map(|t| t.templates)
        .unwrap_or_default();

    let payload = CachedAgentsPayload {
        agents: agents.clone(),
        templates: templates.clone(),
    };
    let encoded = serde_json::to_string(&payload)?;
    store.save_cached_known_agents(machine_id, &encoded, now_ms)?;

    Ok(KnownAgentsBundle {
        agents,
        templates,
        from_cache: false,
        stale: false,
    })
}

// ---- 3-Source Cascade Machine Discovery ----

/// Origin source contributing to a discovered candidate Machine.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DiscoverySource {
    HcMachine,
    SshConfig,
    Tailscale,
}

/// Deduplicated Machine candidate merged from `hc machine`, `~/.ssh/config`, and `tailscale status --json`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DiscoveredMachine {
    pub name: String,
    pub host: String,
    pub port: u16,
    pub username: Option<String>,
    pub core_id: Option<String>,
    pub jump_host_hint: Option<String>,
    pub online: Option<bool>,
    pub sources: Vec<DiscoverySource>,
}

/// Runs the 3-source cascade Machine discovery and deduplicates by `core_id`, canonical host/IP, and alias.
pub async fn discover_machines<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
) -> Result<Vec<DiscoveredMachine>, CoreError> {
    let mut results: Vec<DiscoveredMachine> = Vec::new();

    // Source 1: `hc machine` (`machine.list`)
    if let Ok(list) = transport.machine_list().await {
        for m in list.machines.into_iter().filter(|m| !m.temporary) {
            let (user, host) = split_user_host(&m.target, &m.host);
            merge_discovered(
                &mut results,
                DiscoveredMachine {
                    name: m.name,
                    host,
                    port: 22,
                    username: user,
                    core_id: (!m.id.is_empty()).then_some(m.id),
                    jump_host_hint: None,
                    online: Some(m.state == "connected"),
                    sources: vec![DiscoverySource::HcMachine],
                },
            );
        }
    }

    // Source 2: Remote `~/.ssh/config` (with recursive `Include` expansion up to depth 16)
    if let Some(ssh_cfg_text) = read_expanded_remote_ssh_config(scheduler, transport).await
        && let Ok(parsed) = parse_ssh_config_text(&ssh_cfg_text)
    {
        for profile in parsed.profiles {
            merge_discovered(
                &mut results,
                DiscoveredMachine {
                    name: profile.alias,
                    host: profile.host,
                    port: profile.port,
                    username: profile.user,
                    core_id: None,
                    jump_host_hint: profile.jump_host_id,
                    online: None,
                    sources: vec![DiscoverySource::SshConfig],
                },
            );
        }
    }

    // Source 3: Optional `tailscale status --json` (gracefully ignored if absent)
    if let Ok(exec) = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec![
                    "sh".into(),
                    "-c".into(),
                    "command -v tailscale >/dev/null 2>&1 && tailscale status --json || true".into(),
                ],
                ..Default::default()
            },
        )
        .await
        && exec.code == 0
        && !exec.stdout.trim().is_empty()
        && let Ok(json) = serde_json::from_str::<Value>(&exec.stdout)
        && let Some(peers) = json.get("Peer").and_then(Value::as_object)
    {
        let mut sorted_peers: BTreeMap<&String, &Value> = BTreeMap::new();
        for (k, v) in peers {
            sorted_peers.insert(k, v);
        }
        for peer in sorted_peers.values() {
            let hostname = peer
                .get("HostName")
                .and_then(Value::as_str)
                .unwrap_or_default();
            let dns = peer
                .get("DNSName")
                .and_then(Value::as_str)
                .map(|s| s.trim_end_matches('.'))
                .unwrap_or_default();
            let ip = peer
                .get("TailscaleIPs")
                .and_then(Value::as_array)
                .and_then(|arr| arr.first())
                .and_then(Value::as_str)
                .unwrap_or_default();
            let host = if !ip.is_empty() {
                ip.to_owned()
            } else if !dns.is_empty() {
                dns.to_owned()
            } else {
                hostname.to_owned()
            };
            if host.is_empty() {
                continue;
            }
            let name = if !hostname.is_empty() {
                hostname.to_owned()
            } else {
                host.clone()
            };
            let online = peer.get("Online").and_then(Value::as_bool);
            merge_discovered(
                &mut results,
                DiscoveredMachine {
                    name,
                    host,
                    port: 22,
                    username: None,
                    core_id: None,
                    jump_host_hint: None,
                    online,
                    sources: vec![DiscoverySource::Tailscale],
                },
            );
        }
    }

    Ok(results)
}

fn extract_include_patterns(raw_line: &str) -> Option<Vec<String>> {
    let without_comment = raw_line.split('#').next().unwrap_or(raw_line).trim();
    if without_comment.is_empty() {
        return None;
    }
    let split_idx = without_comment
        .find(|c: char| c.is_whitespace() || c == '=')
        .unwrap_or(without_comment.len());
    let key = &without_comment[..split_idx];
    if !key.eq_ignore_ascii_case("include") {
        return None;
    }
    let rest = without_comment[split_idx..]
        .trim_start_matches(|c: char| c.is_whitespace() || c == '=');
    let patterns: Vec<String> = rest
        .split_whitespace()
        .map(|s| s.trim_matches('"').to_owned())
        .filter(|s| !s.is_empty() && !s.contains('\0') && !s.contains('\n') && !s.contains('\r'))
        .collect();
    (!patterns.is_empty()).then_some(patterns)
}

async fn read_remote_text_file<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    path: &str,
) -> Option<String> {
    if validate_safe_remote_path(path).is_err() {
        return None;
    }
    if let Ok(res) = scheduler
        .read_file(
            transport,
            &FileReadParams {
                path: path.to_owned(),
                on: None,
                cwd: None,
                offset: None,
                limit: None,
            },
        )
        .await
    {
        return Some(res.text);
    }
    if let Ok(exec) = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec!["cat".into(), "--".into(), path.to_owned()],
                ..Default::default()
            },
        )
        .await
        && exec.code == 0
    {
        return Some(exec.stdout);
    }
    None
}

async fn resolve_remote_include_pattern<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
    home: &str,
    pattern: &str,
) -> Vec<String> {
    let abs_pattern = if pattern == "~" {
        home.to_owned()
    } else if let Some(rest) = pattern.strip_prefix("~/") {
        format!("{home}/{rest}")
    } else if pattern.starts_with('/') {
        pattern.to_owned()
    } else {
        format!("{home}/.ssh/{pattern}")
    };

    if !abs_pattern.contains(['*', '?', '[']) {
        return vec![abs_pattern];
    }

    let Ok(exec) = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec![
                    "sh".into(),
                    "-c".into(),
                    "for p in $1; do [ -f \"$p\" ] && printf '%s\\n' \"$p\"; done".into(),
                    "_".into(),
                    abs_pattern,
                ],
                ..Default::default()
            },
        )
        .await
    else {
        return Vec::new();
    };
    if exec.code != 0 {
        return Vec::new();
    }
    let mut matched: Vec<String> = exec
        .stdout
        .lines()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    matched.sort();
    matched.dedup();
    matched
}

fn expand_ssh_config_recursive<'a, T: CoreTransport + ?Sized>(
    scheduler: &'a RemoteOpScheduler,
    transport: &'a T,
    home: &'a str,
    text: &'a str,
    depth: usize,
    visited: &'a mut HashSet<String>,
) -> std::pin::Pin<Box<dyn std::future::Future<Output = String> + Send + 'a>> {
    Box::pin(async move {
        let mut out = String::with_capacity(text.len());
        for line in text.lines() {
            if let Some(patterns) = extract_include_patterns(line) {
                if depth < MAX_INCLUDE_DEPTH {
                    for pat in patterns {
                        let paths =
                            resolve_remote_include_pattern(scheduler, transport, home, &pat).await;
                        for path in paths {
                            if !visited.insert(path.clone()) {
                                continue;
                            }
                            if let Some(child_text) =
                                read_remote_text_file(scheduler, transport, &path).await
                            {
                                let expanded = expand_ssh_config_recursive(
                                    scheduler,
                                    transport,
                                    home,
                                    &child_text,
                                    depth + 1,
                                    visited,
                                )
                                .await;
                                out.push_str(&expanded);
                                if !expanded.ends_with('\n') {
                                    out.push('\n');
                                }
                            }
                        }
                    }
                }
            } else {
                out.push_str(line);
                out.push('\n');
            }
        }
        out
    })
}

async fn read_expanded_remote_ssh_config<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
) -> Option<String> {
    let exec = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec![
                    "sh".into(),
                    "-c".into(),
                    "cat \"$HOME/.ssh/config\" 2>/dev/null || true".into(),
                ],
                ..Default::default()
            },
        )
        .await
        .ok()?;
    if exec.code != 0 || exec.stdout.trim().is_empty() {
        return None;
    }
    let has_include = exec
        .stdout
        .lines()
        .any(|line| extract_include_patterns(line).is_some());
    if !has_include {
        return Some(exec.stdout);
    }
    let home = expand_remote_tilde(scheduler, transport, "~")
        .await
        .ok()?
        .trim_end_matches('/')
        .to_owned();
    let mut visited = HashSet::new();
    visited.insert(format!("{home}/.ssh/config"));
    Some(expand_ssh_config_recursive(scheduler, transport, &home, &exec.stdout, 0, &mut visited).await)
}

fn split_user_host(target: &str, fallback_host: &str) -> (Option<String>, String) {
    if let Some((u, h)) = target.split_once('@') {
        (Some(u.to_owned()), h.to_owned())
    } else if !fallback_host.is_empty() {
        (None, fallback_host.to_owned())
    } else {
        (None, target.to_owned())
    }
}

fn merge_discovered(list: &mut Vec<DiscoveredMachine>, candidate: DiscoveredMachine) {
    let existing = list.iter_mut().find(|item| {
        (candidate.core_id.is_some() && item.core_id == candidate.core_id)
            || (!candidate.host.is_empty() && item.host.eq_ignore_ascii_case(&candidate.host))
            || item.name.eq_ignore_ascii_case(&candidate.name)
    });
    if let Some(item) = existing {
        for src in candidate.sources {
            if !item.sources.contains(&src) {
                item.sources.push(src);
            }
        }
        if item.username.is_none() {
            item.username = candidate.username;
        }
        if item.core_id.is_none() {
            item.core_id = candidate.core_id;
        }
        if item.jump_host_hint.is_none() {
            item.jump_host_hint = candidate.jump_host_hint;
        }
        if item.online.is_none() {
            item.online = candidate.online;
        }
    } else {
        list.push(candidate);
    }
}

// ---- Platform Host Readiness Checks ----

/// Actionable host readiness warning surfaced to the user (macOS FDA or Linux linger).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum HostReadinessIssue {
    LinuxLingerDisabled {
        user: String,
        command: String,
    },
    MacOsFullDiskAccess {
        binary_path: String,
        settings_url: String,
    },
}

/// Checks platform host readiness on a connected Machine: Linux `loginctl` linger & macOS Full Disk Access.
pub async fn check_host_readiness<T: CoreTransport + ?Sized>(
    scheduler: &RemoteOpScheduler,
    transport: &T,
) -> Result<Vec<HostReadinessIssue>, CoreError> {
    let mut issues = Vec::new();
    let hello = transport.hello();

    if hello.keeps_running_after_logout == Some(false) {
        let user = hello
            .logout_linger_user
            .clone()
            .unwrap_or_else(|| "<user>".into());
        issues.push(HostReadinessIssue::LinuxLingerDisabled {
            command: format!("sudo loginctl enable-linger -- {user}"),
            user,
        });
    }

    if let Ok(exec) = scheduler
        .exec_decoded(
            transport,
            &MachineExecParams {
                argv: vec![
                    "sh".into(),
                    "-c".into(),
                    "os=\"$(uname)\"; echo \"$os\"; command -v herdr-core || echo \"$HOME/.local/bin/herdr-core\"; if [ \"$os\" = \"Darwin\" ]; then test -r \"$HOME/Library/Application Support/com.apple.TCC/TCC.db\" && echo FDA_OK || echo FDA_MISSING; fi".into(),
                ],
                ..Default::default()
            },
        )
        .await
        && exec.code == 0
    {
        let mut lines = exec.stdout.lines();
        let os = lines.next().unwrap_or_default().trim();
        let bin = lines
            .next()
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .unwrap_or("~/.local/bin/herdr-core");
        let fda_status = lines.next().unwrap_or_default().trim();
        if os == "Darwin" && fda_status == "FDA_MISSING" {
            issues.push(HostReadinessIssue::MacOsFullDiskAccess {
                binary_path: bin.to_owned(),
                settings_url:
                    "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
                        .into(),
            });
        }
    }

    Ok(issues)
}

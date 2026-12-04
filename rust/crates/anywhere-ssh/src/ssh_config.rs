use std::collections::{HashMap, HashSet};
use std::fs;
use std::future::Future;
use std::path::{Path, PathBuf};
use std::pin::Pin;

use serde::{Deserialize, Serialize};

use crate::error::{DiagnosticStage, SshError};

/// Maximum `Include` nesting depth matching OpenSSH behavior.
pub const MAX_INCLUDE_DEPTH: usize = 16;

/// Pending credential path hints imported from `~/.ssh/config` without reading secret files.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct CredentialSlotHint {
    pub identity_files: Vec<String>,
    pub certificate_files: Vec<String>,
}

/// Reusable single-hop Jump Host discovered from `~/.ssh/config`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImportedJumpHost {
    pub id: String,
    pub host: String,
    pub user: Option<String>,
    pub port: u16,
    pub credentials: CredentialSlotHint,
}

/// Target Machine SSH Profile imported from `~/.ssh/config`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ImportedSshProfile {
    pub alias: String,
    pub aliases: Vec<String>,
    pub host: String,
    pub user: Option<String>,
    pub port: u16,
    pub jump_host_id: Option<String>,
    pub credentials: CredentialSlotHint,
}

/// Entry skipped during config import with a user-facing diagnostic reason.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SkippedHostEntry {
    pub alias: String,
    pub stage: DiagnosticStage,
    pub reason: String,
}

/// Result of importing an `~/.ssh/config` tree.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct SshConfigImportResult {
    pub jump_hosts: Vec<ImportedJumpHost>,
    pub profiles: Vec<ImportedSshProfile>,
    pub skipped: Vec<SkippedHostEntry>,
}

/// Parsed single-hop endpoint from a `ProxyJump` directive (`[user@]host[:port]`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProxyJumpEndpoint {
    pub user: Option<String>,
    pub host: String,
    pub port: Option<u16>,
}

/// Parses a `ProxyJump` value, accepting `none` or a single hop and explicitly rejecting >1 hops.
pub fn parse_single_proxy_jump(raw: &str) -> Result<Option<ProxyJumpEndpoint>, SshError> {
    let trimmed = raw.trim();
    if trimmed.is_empty() || trimmed.eq_ignore_ascii_case("none") {
        return Ok(None);
    }

    let hops: Vec<&str> = trimmed
        .split(',')
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .collect();
    if hops.is_empty() {
        return Ok(None);
    }
    if hops.len() > 1 {
        return Err(SshError::MultiHopUnsupported {
            spec: trimmed.to_owned(),
        });
    }

    parse_jump_spec(hops[0]).map(Some)
}

/// Parses `~/.ssh/config` content from an in-memory string (ignores `Include` directives).
pub fn parse_ssh_config_text(text: &str) -> Result<SshConfigImportResult, SshError> {
    let mut blocks = Vec::new();
    parse_lines(text, None, 0, &mut blocks);
    Ok(finalize_blocks(&blocks))
}

/// Recursively parses an `~/.ssh/config` file and its `Include` directives up to depth 16.
pub fn parse_ssh_config_file(
    config_path: &Path,
    home_dir: &Path,
) -> Result<SshConfigImportResult, SshError> {
    let text = fs::read_to_string(config_path)?;
    let mut blocks = Vec::new();
    parse_lines(&text, Some(home_dir), 0, &mut blocks);
    Ok(finalize_blocks(&blocks))
}

/// Recursively parses `~/.ssh/config` content using a caller-supplied async `Include` loader,
/// enforcing the same OpenSSH `Host`/`Match` scoping and depth-16 rules as [`parse_ssh_config_file`].
///
/// Each `Include` resets any active `Host`/`Match` block before loading matching files, so an outer
/// `Host` never leaks into an included file and an included `Host` never leaks back into the caller.
pub async fn parse_ssh_config_with_loader<F, Fut>(
    text: &str,
    mut load_includes: F,
) -> Result<SshConfigImportResult, SshError>
where
    F: FnMut(Vec<String>) -> Fut + Send,
    Fut: Future<Output = Vec<String>> + Send,
{
    let mut blocks = Vec::new();
    parse_lines_async(text, 0, &mut blocks, &mut load_includes).await;
    Ok(finalize_blocks(&blocks))
}

#[derive(Debug, Clone)]
struct RawBlock {
    patterns: Vec<String>,
    is_wildcard_only: bool,
    hostname: Option<String>,
    user: Option<String>,
    port: Option<u16>,
    proxy_jump: Option<String>,
    identity_files: Vec<String>,
    certificate_files: Vec<String>,
}

impl RawBlock {
    fn new(patterns: Vec<String>) -> Self {
        let is_wildcard_only = patterns.iter().all(|p| is_wildcard_pattern(p));
        Self {
            patterns,
            is_wildcard_only,
            hostname: None,
            user: None,
            port: None,
            proxy_jump: None,
            identity_files: Vec::new(),
            certificate_files: Vec::new(),
        }
    }
}

struct BlockParser {
    current: Option<RawBlock>,
    in_ignored_match: bool,
}

impl BlockParser {
    fn new() -> Self {
        Self {
            current: None,
            in_ignored_match: false,
        }
    }

    /// Feeds one line into the block state machine. When an `Include` directive is seen, closes any
    /// active `Host`/`Match` scope and returns the tokenized include path/glob arguments.
    fn feed_line(&mut self, raw_line: &str, blocks: &mut Vec<RawBlock>) -> Option<Vec<String>> {
        let line = strip_comment(raw_line).trim();
        if line.is_empty() {
            return None;
        }
        let (key_raw, val_raw) = split_directive(line)?;
        let key = key_raw.to_ascii_lowercase();
        let value = val_raw.trim();

        match key.as_str() {
            "host" => {
                if let Some(block) = self.current.take() {
                    blocks.push(block);
                }
                self.in_ignored_match = false;
                let patterns: Vec<String> = value
                    .split_whitespace()
                    .map(|s| s.trim_matches('"').to_owned())
                    .filter(|s| !s.is_empty())
                    .collect();
                if !patterns.is_empty() {
                    self.current = Some(RawBlock::new(patterns));
                }
                None
            }
            "match" => {
                if let Some(block) = self.current.take() {
                    blocks.push(block);
                }
                self.in_ignored_match = true;
                None
            }
            "include" => {
                if let Some(block) = self.current.take() {
                    blocks.push(block);
                }
                self.in_ignored_match = false;
                let args = tokenize_include_args(value);
                (!args.is_empty()).then_some(args)
            }
            _ if self.in_ignored_match => None,
            _ => {
                let block = self.current.as_mut()?;
                let unquoted = value.trim_matches('"');
                match key.as_str() {
                    "hostname" if block.hostname.is_none() && !unquoted.is_empty() => {
                        block.hostname = Some(unquoted.to_owned());
                    }
                    "user" if block.user.is_none() && !unquoted.is_empty() => {
                        block.user = Some(unquoted.to_owned());
                    }
                    "port" if block.port.is_none() => {
                        if let Ok(p) = unquoted.parse::<u16>() {
                            block.port = Some(p);
                        }
                    }
                    "proxyjump" if block.proxy_jump.is_none() && !unquoted.is_empty() => {
                        block.proxy_jump = Some(unquoted.to_owned());
                    }
                    "identityfile" if !unquoted.is_empty() => {
                        block.identity_files.push(unquoted.to_owned());
                    }
                    "certificatefile" if !unquoted.is_empty() => {
                        block.certificate_files.push(unquoted.to_owned());
                    }
                    _ => {}
                }
                None
            }
        }
    }

    fn finish(mut self, blocks: &mut Vec<RawBlock>) {
        if let Some(block) = self.current.take() {
            blocks.push(block);
        }
    }
}

fn parse_lines(text: &str, home_dir: Option<&Path>, depth: usize, blocks: &mut Vec<RawBlock>) {
    let mut parser = BlockParser::new();
    for raw_line in text.lines() {
        if let Some(patterns) = parser.feed_line(raw_line, blocks)
            && let Some(home) = home_dir
            && depth < MAX_INCLUDE_DEPTH
        {
            for path in resolve_include_paths(&patterns, home) {
                if let Ok(included) = fs::read_to_string(&path) {
                    parse_lines(&included, Some(home), depth + 1, blocks);
                }
            }
        }
    }
    parser.finish(blocks);
}

fn parse_lines_async<'a, F, Fut>(
    text: &'a str,
    depth: usize,
    blocks: &'a mut Vec<RawBlock>,
    load_includes: &'a mut F,
) -> Pin<Box<dyn Future<Output = ()> + Send + 'a>>
where
    F: FnMut(Vec<String>) -> Fut + Send,
    Fut: Future<Output = Vec<String>> + Send,
{
    Box::pin(async move {
        let mut parser = BlockParser::new();
        for raw_line in text.lines() {
            if let Some(patterns) = parser.feed_line(raw_line, blocks)
                && depth < MAX_INCLUDE_DEPTH
            {
                let children = load_includes(patterns).await;
                for included in children {
                    parse_lines_async(&included, depth + 1, blocks, load_includes).await;
                }
            }
        }
        parser.finish(blocks);
    })
}

fn finalize_blocks(blocks: &[RawBlock]) -> SshConfigImportResult {
    // 1. Collect unique named hosts in order of first appearance.
    let mut seen_aliases = HashSet::new();
    let mut named_groups: Vec<(String, Vec<String>)> = Vec::new();
    for block in blocks {
        let mut names = Vec::new();
        for pat in &block.patterns {
            if !is_wildcard_pattern(pat) && seen_aliases.insert(pat.clone()) {
                names.push(pat.clone());
            }
        }
        if !names.is_empty() {
            let primary = names.remove(0);
            named_groups.push((primary, names));
        }
    }

    // 2. Compute effective settings for each named host (specific blocks first, then wildcard defaults).
    let mut resolved: HashMap<String, ResolvedHost> = HashMap::new();
    for (alias, aliases) in &named_groups {
        let mut eff = ResolvedHost {
            alias: alias.clone(),
            aliases: aliases.clone(),
            hostname: None,
            user: None,
            port: None,
            proxy_jump: None,
            credentials: CredentialSlotHint::default(),
        };

        for wildcard_pass in [false, true] {
            for block in blocks {
                if block.is_wildcard_only != wildcard_pass {
                    continue;
                }
                if !block_matches_alias(&block.patterns, alias) {
                    continue;
                }
                if eff.hostname.is_none() {
                    eff.hostname = block.hostname.clone();
                }
                if eff.user.is_none() {
                    eff.user = block.user.clone();
                }
                if eff.port.is_none() {
                    eff.port = block.port;
                }
                if eff.proxy_jump.is_none() {
                    eff.proxy_jump = block.proxy_jump.clone();
                }
                for id in &block.identity_files {
                    if !eff.credentials.identity_files.contains(id) {
                        eff.credentials.identity_files.push(id.clone());
                    }
                }
                for cert in &block.certificate_files {
                    if !eff.credentials.certificate_files.contains(cert) {
                        eff.credentials.certificate_files.push(cert.clone());
                    }
                }
            }
        }
        resolved.insert(alias.clone(), eff);
    }

    // 3. Map single-hop ProxyJump to reusable JumpHost entries; skip multi-hop cleanly.
    let mut result = SshConfigImportResult::default();
    let mut jump_index: HashMap<String, usize> = HashMap::new();

    for (alias, _) in &named_groups {
        let host = &resolved[alias];
        let jump_host_id = match host.proxy_jump.as_deref() {
            None => None,
            Some(raw_pj) => match parse_single_proxy_jump(raw_pj) {
                Err(err) => {
                    result.skipped.push(SkippedHostEntry {
                        alias: host.alias.clone(),
                        stage: err.stage(),
                        reason: err.to_string(),
                    });
                    continue;
                }
                Ok(None) => None,
                Ok(Some(endpoint)) => {
                    // Reject implicit multi-hop when the referenced Jump Host itself has a ProxyJump.
                    if let Some(ref_host) = resolved.get(&endpoint.host)
                        && let Some(ref inner_pj) = ref_host.proxy_jump
                        && !inner_pj.trim().is_empty()
                        && !inner_pj.trim().eq_ignore_ascii_case("none")
                    {
                        let err = SshError::MultiHopUnsupported {
                            spec: format!("{raw_pj} (via {})", ref_host.alias),
                        };
                        result.skipped.push(SkippedHostEntry {
                            alias: host.alias.clone(),
                            stage: err.stage(),
                            reason: err.to_string(),
                        });
                        continue;
                    }

                    let jump = build_jump_host(&endpoint, resolved.get(&endpoint.host));
                    let jump_id = jump.id.clone();
                    if let std::collections::hash_map::Entry::Vacant(slot) =
                        jump_index.entry(jump_id.clone())
                    {
                        slot.insert(result.jump_hosts.len());
                        result.jump_hosts.push(jump);
                    }
                    Some(jump_id)
                }
            },
        };

        result.profiles.push(ImportedSshProfile {
            alias: host.alias.clone(),
            aliases: host.aliases.clone(),
            host: host.hostname.clone().unwrap_or_else(|| host.alias.clone()),
            user: host.user.clone(),
            port: host.port.unwrap_or(22),
            jump_host_id,
            credentials: host.credentials.clone(),
        });
    }

    result
}

struct ResolvedHost {
    alias: String,
    aliases: Vec<String>,
    hostname: Option<String>,
    user: Option<String>,
    port: Option<u16>,
    proxy_jump: Option<String>,
    credentials: CredentialSlotHint,
}

fn build_jump_host(
    endpoint: &ProxyJumpEndpoint,
    referenced: Option<&ResolvedHost>,
) -> ImportedJumpHost {
    if let Some(r) = referenced {
        let user = endpoint.user.clone().or_else(|| r.user.clone());
        let port = endpoint.port.or(r.port).unwrap_or(22);
        let id = if endpoint.user.is_none() && endpoint.port.is_none() {
            r.alias.clone()
        } else {
            format_jump_id(user.as_deref(), &r.alias, port)
        };
        ImportedJumpHost {
            id,
            host: r.hostname.clone().unwrap_or_else(|| r.alias.clone()),
            user,
            port,
            credentials: r.credentials.clone(),
        }
    } else {
        let port = endpoint.port.unwrap_or(22);
        ImportedJumpHost {
            id: format_jump_id(endpoint.user.as_deref(), &endpoint.host, port),
            host: endpoint.host.clone(),
            user: endpoint.user.clone(),
            port,
            credentials: CredentialSlotHint::default(),
        }
    }
}

fn format_jump_id(user: Option<&str>, host: &str, port: u16) -> String {
    let mut id = String::new();
    if let Some(u) = user {
        id.push_str(u);
        id.push('@');
    }
    id.push_str(host);
    if port != 22 {
        id.push(':');
        id.push_str(&port.to_string());
    }
    id
}

fn parse_jump_spec(spec: &str) -> Result<ProxyJumpEndpoint, SshError> {
    let (user, host_port) = match spec.rsplit_once('@') {
        Some((u, rest)) if !u.is_empty() => (Some(u.to_owned()), rest),
        _ => (None, spec),
    };

    let (host, port) = if let Some(rest) = host_port.strip_prefix('[') {
        let (h, after) = rest
            .split_once(']')
            .ok_or_else(|| SshError::Config(format!("invalid ProxyJump host '{spec}'")))?;
        let port = if let Some(p_str) = after.strip_prefix(':') {
            Some(
                p_str
                    .parse::<u16>()
                    .map_err(|_| SshError::Config(format!("invalid ProxyJump port '{spec}'")))?,
            )
        } else if after.is_empty() {
            None
        } else {
            return Err(SshError::Config(format!(
                "invalid ProxyJump suffix '{spec}'"
            )));
        };
        (h.to_owned(), port)
    } else if let Some((h, p_str)) = host_port.rsplit_once(':') {
        if let Ok(p) = p_str.parse::<u16>() {
            (h.to_owned(), Some(p))
        } else {
            (host_port.to_owned(), None)
        }
    } else {
        (host_port.to_owned(), None)
    };

    if host.is_empty() {
        return Err(SshError::Config(format!("empty ProxyJump host in '{spec}'")));
    }

    Ok(ProxyJumpEndpoint { user, host, port })
}

fn resolve_include_paths(tokens: &[String], home_dir: &Path) -> Vec<PathBuf> {
    let mut out = Vec::new();
    for token in tokens {
        let expanded = if let Some(rest) = token.strip_prefix("~/") {
            home_dir.join(rest)
        } else if token.starts_with('/') || is_windows_abs(token) {
            PathBuf::from(token)
        } else {
            home_dir.join(".ssh").join(token)
        };

        let expanded_str = expanded.to_string_lossy();
        if expanded_str.contains('*') || expanded_str.contains('?') || expanded_str.contains('[') {
            if let Ok(entries) = glob::glob(&expanded_str) {
                let mut matched: Vec<PathBuf> = entries
                    .filter_map(Result::ok)
                    .filter(|p| p.is_file())
                    .collect();
                matched.sort();
                out.extend(matched);
            }
        } else if expanded.is_file() {
            out.push(expanded);
        }
    }
    out
}

fn tokenize_include_args(value: &str) -> Vec<String> {
    let mut args = Vec::new();
    let mut cur = String::new();
    let mut in_quotes = false;
    for ch in value.chars() {
        match ch {
            '"' => in_quotes = !in_quotes,
            c if c.is_whitespace() && !in_quotes => {
                if !cur.is_empty() {
                    args.push(std::mem::take(&mut cur));
                }
            }
            c => cur.push(c),
        }
    }
    if !cur.is_empty() {
        args.push(cur);
    }
    args
}

fn is_windows_abs(path: &str) -> bool {
    let b = path.as_bytes();
    b.len() >= 3 && b[0].is_ascii_alphabetic() && b[1] == b':' && (b[2] == b'\\' || b[2] == b'/')
}

fn strip_comment(line: &str) -> &str {
    let mut in_quotes = false;
    for (idx, ch) in line.char_indices() {
        match ch {
            '"' => in_quotes = !in_quotes,
            '#' if !in_quotes => return &line[..idx],
            _ => {}
        }
    }
    line
}

fn split_directive(line: &str) -> Option<(&str, &str)> {
    let mut split_at = None;
    for (idx, ch) in line.char_indices() {
        if ch.is_whitespace() || ch == '=' {
            split_at = Some(idx);
            break;
        }
    }
    let idx = split_at?;
    let key = &line[..idx];
    let rest = line[idx..].trim_start();
    let value = rest.strip_prefix('=').unwrap_or(rest).trim();
    if key.is_empty() || value.is_empty() {
        return None;
    }
    Some((key, value))
}

fn is_wildcard_pattern(pat: &str) -> bool {
    pat.contains('*') || pat.contains('?') || pat.contains('!')
}

fn block_matches_alias(patterns: &[String], alias: &str) -> bool {
    let mut matched = false;
    for pat in patterns {
        if let Some(neg) = pat.strip_prefix('!') {
            if ssh_glob_match(neg, alias) {
                return false;
            }
        } else if ssh_glob_match(pat, alias) {
            matched = true;
        }
    }
    matched
}

fn ssh_glob_match(pattern: &str, text: &str) -> bool {
    let p: Vec<char> = pattern.chars().collect();
    let t: Vec<char> = text.chars().collect();
    let (mut pi, mut ti) = (0usize, 0usize);
    let mut star_idx: Option<usize> = None;
    let mut match_ti = 0usize;

    while ti < t.len() {
        if pi < p.len() && (p[pi] == '?' || p[pi] == t[ti]) {
            pi += 1;
            ti += 1;
        } else if pi < p.len() && p[pi] == '*' {
            star_idx = Some(pi);
            match_ti = ti;
            pi += 1;
        } else if let Some(si) = star_idx {
            pi = si + 1;
            match_ti += 1;
            ti = match_ti;
        } else {
            return false;
        }
    }

    while pi < p.len() && p[pi] == '*' {
        pi += 1;
    }
    pi == p.len()
}

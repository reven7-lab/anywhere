//! Bundled program metadata, agent resolution, and remote CLI availability probes.

use crate::error::CoreError;
use serde::{Deserialize, Serialize};
use std::collections::{BTreeMap, HashSet};
use std::sync::OnceLock;

const BUILT_IN_PROGRAMS: &str = include_str!("../defaults/programs.json");

/// Priority ordering of commonly launched agents in menus.
const AGENTS_FIRST: &[&str] = &[
    "claude", "codex", "pi", "opencode", "cursor", "copilot", "amp", "gemini", "grok",
];

/// PowerShell single quotes including curly variants.
const PS_QUOTES: [char; 5] = ['\'', '\u{2018}', '\u{2019}', '\u{201A}', '\u{201B}'];

#[derive(Deserialize, Default)]
struct ProgramTable {
    #[serde(default)]
    shells: Vec<String>,
    #[serde(default)]
    interpreters: Vec<String>,
    #[serde(default)]
    programs: BTreeMap<String, ProgramEntry>,
}

#[derive(Deserialize, Default, Clone)]
struct ProgramEntry {
    #[serde(default)]
    name: Option<String>,
    #[serde(default)]
    icon: Option<String>,
    #[serde(default)]
    tint: Option<bool>,
    #[serde(default)]
    tile: Option<String>,
    #[serde(default)]
    color: Option<String>,
    #[serde(default, rename = "match")]
    also: Vec<String>,
    #[serde(default)]
    run: Vec<String>,
}

/// Resolved presentation metadata for a terminal's running program or agent.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ProgramInfo {
    pub key: String,
    pub name: String,
    pub icon: Option<String>,
    pub tint: bool,
    pub tile: Option<String>,
    pub color: Option<String>,
    pub shell: bool,
    pub agent: bool,
}

/// Startable agent definition from the bundled catalog.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct StartableAgent {
    pub key: String,
    pub name: String,
    pub icon: Option<String>,
    pub tint: bool,
    pub tile: Option<String>,
    pub color: Option<String>,
    pub run: Vec<String>,
}

/// Known agent combined with per-machine installation probe status.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KnownAgent {
    pub key: String,
    pub name: String,
    pub icon: Option<String>,
    pub tint: bool,
    pub tile: Option<String>,
    pub color: Option<String>,
    pub run: Vec<String>,
    pub installed: bool,
}

fn table() -> &'static ProgramTable {
    static TABLE: OnceLock<ProgramTable> = OnceLock::new();
    TABLE.get_or_init(|| {
        serde_json::from_str(BUILT_IN_PROGRAMS).expect("bundled programs.json must be valid")
    })
}

/// Lists every startable agent from the bundled table in canonical display order.
pub fn startable_agents() -> Vec<StartableAgent> {
    let t = table();
    let mut keys: Vec<&String> = t
        .programs
        .iter()
        .filter(|(_, e)| !e.run.is_empty())
        .map(|(k, _)| k)
        .collect();
    keys.sort_by_key(|k| {
        (
            AGENTS_FIRST
                .iter()
                .position(|first| first == k)
                .unwrap_or(AGENTS_FIRST.len()),
            k.to_string(),
        )
    });
    keys.into_iter()
        .map(|k| {
            let e = &t.programs[k];
            StartableAgent {
                key: k.clone(),
                name: e.name.clone().unwrap_or_else(|| k.clone()),
                icon: e.icon.clone(),
                tint: e.tint.unwrap_or(true),
                tile: e.tile.clone(),
                color: e.color.clone(),
                run: e.run.clone(),
            }
        })
        .collect()
}

/// Resolves a terminal's program display metadata from OSC 7501 `app` or command `argv`.
pub fn resolve_program(app: Option<&str>, argv: &[String]) -> ProgramInfo {
    resolve_in_table(table(), app, argv)
}

/// Maps an agent's reported `app` identifier to its human-readable display name.
pub fn agent_display_name(app: &str) -> String {
    find_entry(table(), app)
        .map(|(key, e)| e.name.clone().unwrap_or_else(|| key.to_owned()))
        .unwrap_or_else(|| app.to_owned())
}

/// Builds a remote Unix shell command probing which CLI binaries are executable in login/interactive PATH.
pub fn build_unix_agent_probe_argv(commands: &[String]) -> Vec<String> {
    let posix = "for c; do unalias -- \"$c\" 2>/dev/null; command -v \"$c\" >/dev/null 2>&1 && printf 'herdr-has:%s\\n' \"$c\"; done; printf '\\nherdr-check-complete\\n'";
    let fish = "for c in $argv[2..]; command -v $c >/dev/null 2>&1; and printf 'herdr-has:%s\\n' $c; end; printf '\\nherdr-check-complete\\n'";
    in_remote_shell(posix, fish, posix, commands.to_vec())
}

/// Builds a remote Unix shell command launching an agent in the target user's login/interactive shell.
pub fn build_unix_agent_launch_argv(command: Vec<String>) -> Vec<String> {
    in_remote_shell(
        "\"$@\"; exec \"$0\" -li",
        "command $argv[2..]; exec $argv[1] -li",
        "\"$@\"; exec \"${SHELL:-sh}\" -i",
        command,
    )
}

/// Builds PowerShell arguments probing which CLI commands exist on a Windows machine.
pub fn build_powershell_agent_probe_argv(commands: &[String]) -> Vec<String> {
    let list = commands
        .iter()
        .map(|c| powershell_quote(c))
        .collect::<Vec<_>>()
        .join(",");
    let script = format!(
        "[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false); foreach($c in @({list})){{ if(Get-Command $c -ErrorAction SilentlyContinue){{ \"herdr-has:$c\" }} }}; \"herdr-check-complete\""
    );
    vec!["-NoLogo".into(), "-Command".into(), script]
}

/// Parses output from `build_unix_agent_probe_argv` or `build_powershell_agent_probe_argv`.
pub fn parse_installed_probe_output(
    commands: &[String],
    exit_code: i32,
    stdout: &str,
    stderr: &str,
) -> Result<Vec<String>, CoreError> {
    if exit_code != 0 || !stdout.lines().any(|line| line.trim() == "herdr-check-complete") {
        return Err(CoreError::RemoteCommand(format!(
            "could not check installed agents (exit {exit_code}): {}",
            stderr.trim()
        )));
    }
    let found: HashSet<&str> = stdout
        .split("herdr-has:")
        .skip(1)
        .filter_map(|s| s.split_whitespace().next())
        .collect();
    Ok(commands
        .iter()
        .filter(|c| found.contains(c.as_str()))
        .cloned()
        .collect())
}

fn in_remote_shell(posix: &str, fish: &str, fallback: &str, args: Vec<String>) -> Vec<String> {
    let quote = |s: &str| s.replace('\'', "'\\''");
    let script = format!(
        r#"shell=${{SHELL:-/bin/sh}}
case "${{shell##*/}}" in
  fish) exec "$shell" -lic '{}' "$shell" "$@" ;;
  sh|bash|zsh|dash|ksh) exec "$shell" -lic '{}' "$shell" "$@" ;;
  *) exec sh -c '{}' sh "$@" ;;
esac"#,
        quote(fish),
        quote(posix),
        quote(fallback),
    );
    let mut argv = vec!["sh".into(), "-c".into(), script, "sh".into()];
    argv.extend(args);
    argv
}

pub(crate) fn powershell_quote(word: &str) -> String {
    let mut s = String::from("'");
    for ch in word.chars() {
        if PS_QUOTES.contains(&ch) {
            s.push(ch);
        }
        s.push(ch);
    }
    s.push('\'');
    s
}

fn powershell_words(line: &str) -> Option<Vec<String>> {
    let mut chars = line.strip_prefix("& ")?.chars().peekable();
    let mut words = Vec::new();
    while let Some(c) = chars.next() {
        if c == ' ' {
            continue;
        }
        if !PS_QUOTES.contains(&c) {
            return None;
        }
        let mut word = String::new();
        while let Some(ch) = chars.next() {
            if PS_QUOTES.contains(&ch) {
                if chars.peek().is_some_and(|n| PS_QUOTES.contains(n)) {
                    word.push(chars.next().unwrap_or(ch));
                    continue;
                }
                break;
            }
            word.push(ch);
        }
        words.push(word);
    }
    Some(words)
}

fn base_name(s: &str) -> &str {
    let s = s.rsplit(['/', '\\']).next().unwrap_or(s);
    let s = s.trim_start_matches('-');
    match s.len().checked_sub(4) {
        Some(i) if s.is_char_boundary(i) && s[i..].eq_ignore_ascii_case(".exe") => &s[..i],
        _ => s,
    }
}

fn find_entry<'a>(t: &'a ProgramTable, name: &str) -> Option<(&'a str, &'a ProgramEntry)> {
    let lower = name.to_lowercase();
    let by_key = t
        .programs
        .iter()
        .find(|(k, _)| k.as_str() == name || k.to_lowercase() == lower);
    let by_match = t
        .programs
        .iter()
        .find(|(_, e)| e.also.iter().any(|a| a == name || a.to_lowercase() == lower));
    match (by_key, by_match) {
        (Some((k, _)), Some((mk, me))) if k.as_str() == "agent" => Some((mk.as_str(), me)),
        (Some((k, e)), _) => Some((k.as_str(), e)),
        (None, Some((k, e))) => Some((k.as_str(), e)),
        (None, None) => None,
    }
}

fn resolve_in_table(t: &ProgramTable, app: Option<&str>, argv: &[String]) -> ProgramInfo {
    if let Some(app) = app.filter(|a| !a.is_empty()) {
        return match find_entry(t, app) {
            Some((key, e)) => make_info(key, e, None, false, true),
            None => make_info(
                "agent",
                t.programs.get("agent").unwrap_or(&ProgramEntry::default()),
                Some(app),
                false,
                true,
            ),
        };
    }

    if argv.len() > 4
        && t.shells.iter().any(|s| s == base_name(&argv[0]))
        && argv[1].starts_with('-')
        && argv[1].ends_with('c')
        && (argv[2].contains("\"$@\"")
            || matches!(
                argv[2].as_str(),
                "command $argv[2..]; exec $argv[1] -i" | "command $argv[2..]; exec $argv[1] -li"
            ))
    {
        return resolve_in_table(t, None, &argv[4..]);
    }

    if argv.len() == 4
        && t.shells.iter().any(|s| s == base_name(&argv[0]))
        && argv[1] == "-NoExit"
        && argv[2] == "-Command"
        && let Some(words) = powershell_words(&argv[3])
    {
        return resolve_in_table(t, None, &words);
    }

    let Some(first) = argv.first().map(|a| base_name(a)) else {
        return make_info(
            "shell",
            t.programs.get("shell").unwrap_or(&ProgramEntry::default()),
            None,
            true,
            false,
        );
    };

    if t.interpreters.iter().any(|i| i == first) {
        for arg in argv[1..].iter().filter(|a| !a.starts_with('-')) {
            let name = base_name(arg);
            let stem = [".js", ".mjs", ".cjs", ".ts", ".py", ".rb"]
                .iter()
                .find_map(|ext| name.strip_suffix(ext))
                .unwrap_or(name);
            if let Some((key, e)) =
                find_entry(t, stem).filter(|(k, _)| !t.interpreters.iter().any(|i| i == k))
            {
                return make_info(key, e, None, false, false);
            }
        }
    }

    if let Some((key, e)) = find_entry(t, first) {
        return make_info(key, e, None, false, false);
    }

    if t.shells.iter().any(|s| s == first) {
        return make_info(
            "shell",
            t.programs.get("shell").unwrap_or(&ProgramEntry::default()),
            Some(first),
            true,
            false,
        );
    }

    let mut fallback = t.programs.get("program").cloned().unwrap_or_default();
    fallback.tile = Some(hash_color(first).to_owned());
    fallback.color = Some("#ffffff".to_owned());
    make_info("program", &fallback, Some(first), false, false)
}

fn make_info(
    key: &str,
    entry: &ProgramEntry,
    name_override: Option<&str>,
    shell: bool,
    agent: bool,
) -> ProgramInfo {
    ProgramInfo {
        key: key.to_owned(),
        name: name_override
            .map(str::to_owned)
            .or_else(|| entry.name.clone())
            .unwrap_or_else(|| key.to_owned()),
        icon: entry.icon.clone(),
        tint: entry.tint.unwrap_or(true),
        tile: entry.tile.clone(),
        color: entry.color.clone(),
        shell,
        agent,
    }
}

fn hash_color(s: &str) -> &'static str {
    const PALETTE: [&str; 8] = [
        "#6d5bd0", "#2f80ed", "#0f9d8a", "#d9822b", "#c2417d", "#3a7d44", "#8a5a44", "#4e5d94",
    ];
    let h = s
        .bytes()
        .fold(2166136261u32, |h, b| (h ^ u32::from(b)).wrapping_mul(16777619));
    PALETTE[(h % PALETTE.len() as u32) as usize]
}

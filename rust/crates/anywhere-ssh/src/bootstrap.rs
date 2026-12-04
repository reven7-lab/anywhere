use serde::{Deserialize, Serialize};

use crate::credential::shell_single_quote;
use crate::error::SshError;

/// Target operating system for constructing the no-PTY `herdr-core connect` exec command.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum RemoteOs {
    #[default]
    Unix,
    Windows,
}

/// Parameters controlling how `herdr-core connect` is invoked on a remote Machine.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct BootstrapOptions {
    pub os: RemoteOs,
    pub session: Option<String>,
    pub binary_path: Option<String>,
    pub extra_env: Vec<(String, String)>,
}

impl BootstrapOptions {
    pub fn unix() -> Self {
        Self {
            os: RemoteOs::Unix,
            ..Self::default()
        }
    }

    pub fn windows() -> Self {
        Self {
            os: RemoteOs::Windows,
            ..Self::default()
        }
    }

    pub fn with_session(mut self, session: impl Into<String>) -> Self {
        self.session = Some(session.into());
        self
    }

    pub fn with_binary_path(mut self, path: impl Into<String>) -> Self {
        self.binary_path = Some(path.into());
        self
    }

    pub fn with_env(mut self, key: impl Into<String>, value: impl Into<String>) -> Self {
        self.extra_env.push((key.into(), value.into()));
        self
    }
}

/// Builds the remote no-PTY `exec` command that bridges stdin/stdout to `herdr-core connect`.
pub fn build_connect_command(opts: &BootstrapOptions) -> Result<String, SshError> {
    if let Some(session) = opts.session.as_deref() {
        validate_session_name(session)?;
    }
    for (k, _) in &opts.extra_env {
        validate_env_key(k)?;
    }

    match opts.os {
        RemoteOs::Unix => build_unix_command(opts),
        RemoteOs::Windows => build_windows_command(opts),
    }
}

/// Classifies an exited `herdr-core connect` exec channel into `HcMissing` or a generic exec error.
pub fn classify_exec_failure(exit_code: Option<u32>, stderr: &str) -> SshError {
    let trimmed = stderr.trim();
    let lower = trimmed.to_ascii_lowercase();
    if exit_code == Some(127)
        || lower.contains("herdr-core is not installed here")
        || lower.contains("herdr-core: not found")
        || lower.contains("herdr-core: command not found")
    {
        return SshError::HcMissing {
            stderr: if trimmed.is_empty() {
                "herdr-core is not installed here".to_owned()
            } else {
                trimmed.to_owned()
            },
        };
    }

    SshError::Channel {
        message: match (exit_code, trimmed.is_empty()) {
            (Some(code), false) => format!("remote process exited with code {code}: {trimmed}"),
            (Some(code), true) => format!("remote process exited with code {code}"),
            (None, false) => trimmed.to_owned(),
            (None, true) => "remote exec channel closed unexpectedly".to_owned(),
        },
    }
}

fn build_unix_command(opts: &BootstrapOptions) -> Result<String, SshError> {
    let probe = match opts.binary_path.as_deref().map(str::trim) {
        Some(path) if !path.is_empty() => format!("p={}", shell_single_quote(path)),
        _ => "p=$(command -v herdr-core) || p=$HOME/.local/bin/herdr-core".to_owned(),
    };

    let mut env_prefix = String::new();
    for (k, v) in &opts.extra_env {
        env_prefix.push_str(k);
        env_prefix.push('=');
        env_prefix.push_str(&shell_single_quote(v));
        env_prefix.push(' ');
    }
    if let Some(session) = opts.session.as_deref()
        && !session.is_empty()
    {
        env_prefix.push_str("HC_SESSION=");
        env_prefix.push_str(session);
        env_prefix.push(' ');
    }

    let script = format!(
        "{probe}; [ -x \"$p\" ] || {{ echo \"herdr-core is not installed here\" >&2; exit 127; }}; {env_prefix}exec \"$p\" connect"
    );
    Ok(format!("sh -c {}", shell_single_quote(&script)))
}

fn build_windows_command(opts: &BootstrapOptions) -> Result<String, SshError> {
    let bin = match opts.binary_path.as_deref().map(str::trim) {
        Some(path) if !path.is_empty() => {
            if path.contains(['"', '&', '|', '<', '>', '\r', '\n', '%', '(', ')', '^', '!', ';', '`'])
            {
                return Err(SshError::Config(format!(
                    "unsafe characters in Windows binary path '{path}'"
                )));
            }
            path
        }
        _ => r".\AppData\Local\Programs\herdr-core\herdr-core.exe",
    };

    let session_arg = match opts.session.as_deref() {
        Some(s) if !s.is_empty() => format!(" --session {s}"),
        _ => String::new(),
    };

    Ok(format!(
        "cmd /d /c \"if exist \"{bin}\" (\"{bin}\" connect{session_arg}) else (echo herdr-core is not installed here 1>&2 & exit /b 127)\""
    ))
}

fn validate_session_name(session: &str) -> Result<(), SshError> {
    if session.is_empty() || session.len() > 32 {
        return Err(SshError::Config(format!(
            "session name '{session}' must be 1..=32 characters"
        )));
    }
    let valid = session
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_' | b'.'));
    if !valid {
        return Err(SshError::Config(format!(
            "session name '{session}' contains disallowed characters"
        )));
    }
    Ok(())
}

fn validate_env_key(key: &str) -> Result<(), SshError> {
    let mut bytes = key.bytes();
    let Some(first) = bytes.next() else {
        return Err(SshError::Config(
            "environment variable name cannot be empty".to_owned(),
        ));
    };
    if !(first.is_ascii_alphabetic() || first == b'_')
        || !bytes.all(|b| b.is_ascii_alphanumeric() || b == b'_')
    {
        return Err(SshError::Config(format!(
            "invalid environment variable name '{key}'"
        )));
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn windows_command_quotes_paths_with_spaces_and_rejects_cmd_metacharacters() {
        let ok_cmd = build_windows_command(&BootstrapOptions {
            os: RemoteOs::Windows,
            binary_path: Some(r"C:\Program Files\herdr-core\herdr-core.exe".to_owned()),
            session: Some("work".to_owned()),
            extra_env: Vec::new(),
        })
        .unwrap();
        assert!(ok_cmd.contains(
            "if exist \"C:\\Program Files\\herdr-core\\herdr-core.exe\" (\"C:\\Program Files\\herdr-core\\herdr-core.exe\" connect --session work)"
        ));

        for bad in [
            r"C:\a) & calc.exe",
            r"C:\a(b)\herdr.exe",
            r"C:\a^b\herdr.exe",
            r"C:\a!VAR!\herdr.exe",
            r"C:\a;b\herdr.exe",
        ] {
            assert!(
                build_windows_command(&BootstrapOptions {
                    os: RemoteOs::Windows,
                    binary_path: Some(bad.to_owned()),
                    session: None,
                    extra_env: Vec::new(),
                })
                .is_err(),
                "expected rejection for {bad}"
            );
        }
    }
}

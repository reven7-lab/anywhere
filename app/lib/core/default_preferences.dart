import '../bridge/types.dart';

/// Minimum supported terminal font size in logical pixels.
const double kMinTerminalFontSize = 9.0;

/// Maximum supported terminal font size in logical pixels.
const double kMaxTerminalFontSize = 20.0;

/// Default terminal font size matching Rust Core user preferences.
const double kDefaultTerminalFontSize = 13.0;

/// Launch arguments each Agent gets until the user edits them: every known CLI
/// gets the flag that stops it asking for permission on every tool call.
const List<FfiAgentLaunchArg> _kDefaultAgentLaunchArgs = <FfiAgentLaunchArg>[
  FfiAgentLaunchArg(key: 'claude', args: '--dangerously-skip-permissions'),
  FfiAgentLaunchArg(
    key: 'codex',
    args: '--dangerously-bypass-approvals-and-sandbox',
  ),
  FfiAgentLaunchArg(key: 'antigravity', args: '--dangerously-skip-permissions'),
];

const FfiUserPreferences _kDefaultUserPreferences = FfiUserPreferences(
  themePreset: FfiThemePreset.system,
  ghosttyScheme: 'Default',
  fontFamily: 'JetBrains Mono',
  fontSize: kDefaultTerminalFontSize,
  ligatures: true,
  highContrast: false,
  scrollSpeed: 1.0,
  agentLaunchArgs: _kDefaultAgentLaunchArgs,
  alertSoundEnabled: true,
  alertMuted: false,
  voiceEngine: FfiVoiceEngine.system,
  voiceOfflineWifiOnly: true,
  defaultWorktreeDir: '~/.herdr/worktrees',
  demoMode: false,
  locale: '',
);

/// Default launch arguments mirroring Rust Core `UserPreferences::default`.
List<FfiAgentLaunchArg> defaultAgentLaunchArgs() => _kDefaultAgentLaunchArgs;

/// Canonical fallback preferences mirroring Rust Core `UserPreferences::default`.
FfiUserPreferences defaultUserPreferences() => _kDefaultUserPreferences;

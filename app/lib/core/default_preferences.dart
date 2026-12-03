import '../bridge/types.dart';

/// Minimum supported terminal font size in logical pixels.
const double kMinTerminalFontSize = 9.0;

/// Maximum supported terminal font size in logical pixels.
const double kMaxTerminalFontSize = 20.0;

/// Default terminal font size matching Rust Core user preferences.
const double kDefaultTerminalFontSize = 13.0;

const List<FfiKeyBarMacro> _kDefaultKeyBarMacros = <FfiKeyBarMacro>[
  FfiKeyBarMacro(label: 'esc', keys: <String>['escape']),
  FfiKeyBarMacro(label: 'tab', keys: <String>['tab']),
  FfiKeyBarMacro(label: '^C', keys: <String>['ctrl+c']),
];

/// Fallback quick-reply macros displayed on Key Bar page 2 when the user has
/// not configured any non-control custom macros yet.
const List<FfiKeyBarMacro> kDefaultQuickReplyMacros = <FfiKeyBarMacro>[
  FfiKeyBarMacro(label: '1', sendText: '1', keys: <String>[]),
  FfiKeyBarMacro(label: 'yes', sendText: 'yes', keys: <String>[]),
  FfiKeyBarMacro(label: '/clear', sendText: '/clear', keys: <String>[]),
];

const FfiUserPreferences _kDefaultUserPreferences = FfiUserPreferences(
  themePreset: FfiThemePreset.system,
  ghosttyScheme: 'Default',
  fontFamily: 'JetBrains Mono',
  fontSize: kDefaultTerminalFontSize,
  ligatures: true,
  highContrast: false,
  scrollSpeed: 1.0,
  keyBarMacros: _kDefaultKeyBarMacros,
  alertSoundEnabled: true,
  alertMuted: false,
  voiceEngine: FfiVoiceEngine.system,
  voiceOfflineWifiOnly: true,
  defaultWorktreeDir: '~/.herdr/worktrees',
  demoMode: false,
  locale: '',
);

/// Canonical default Key bar macros mirroring Rust Core `UserPreferences::default`.
List<FfiKeyBarMacro> defaultKeyBarMacros() => _kDefaultKeyBarMacros;

/// Canonical fallback preferences mirroring Rust Core `UserPreferences::default`.
FfiUserPreferences defaultUserPreferences() => _kDefaultUserPreferences;

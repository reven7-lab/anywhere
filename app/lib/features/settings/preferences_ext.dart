import '../../core/anywhere_client.dart';

/// Convenience copy & zoom helpers for immutable `FfiUserPreferences`.
extension FfiUserPreferencesX on FfiUserPreferences {
  static const double minFontSize = 9.0;
  static const double maxFontSize = 20.0;
  static const double defaultFontSize = 12.0;

  static const List<FfiKeyBarMacro> defaultKeyBarMacros = <FfiKeyBarMacro>[
    FfiKeyBarMacro(label: 'esc', keys: <String>['escape']),
    FfiKeyBarMacro(label: 'tab', keys: <String>['tab']),
    FfiKeyBarMacro(label: '^C', keys: <String>['ctrl+c']),
    FfiKeyBarMacro(label: '1', sendText: '1', keys: <String>['enter']),
    FfiKeyBarMacro(label: 'yes', sendText: 'yes', keys: <String>['enter']),
    FfiKeyBarMacro(label: '/new', sendText: '/new', keys: <String>['enter']),
  ];

  FfiUserPreferences copyWith({
    FfiThemePreset? themePreset,
    String? ghosttyScheme,
    String? fontFamily,
    double? fontSize,
    bool? ligatures,
    bool? highContrast,
    double? scrollSpeed,
    List<FfiKeyBarMacro>? keyBarMacros,
    bool? alertSoundEnabled,
    bool? alertMuted,
    FfiVoiceEngine? voiceEngine,
    bool? voiceOfflineWifiOnly,
    String? defaultWorktreeDir,
    bool? demoMode,
  }) {
    return FfiUserPreferences(
      themePreset: themePreset ?? this.themePreset,
      ghosttyScheme: ghosttyScheme ?? this.ghosttyScheme,
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      ligatures: ligatures ?? this.ligatures,
      highContrast: highContrast ?? this.highContrast,
      scrollSpeed: scrollSpeed ?? this.scrollSpeed,
      keyBarMacros: keyBarMacros ?? this.keyBarMacros,
      alertSoundEnabled: alertSoundEnabled ?? this.alertSoundEnabled,
      alertMuted: alertMuted ?? this.alertMuted,
      voiceEngine: voiceEngine ?? this.voiceEngine,
      voiceOfflineWifiOnly: voiceOfflineWifiOnly ?? this.voiceOfflineWifiOnly,
      defaultWorktreeDir: defaultWorktreeDir ?? this.defaultWorktreeDir,
      demoMode: demoMode ?? this.demoMode,
    );
  }

  FfiUserPreferences withClampedFontSize(double nextSize) {
    final clamped = nextSize.clamp(minFontSize, maxFontSize).toDouble();
    return copyWith(fontSize: clamped);
  }
}

/// Default fallback preferences when a snapshot has not loaded yet.
const FfiUserPreferences kDefaultUserPreferences = FfiUserPreferences(
  themePreset: FfiThemePreset.graphite,
  ghosttyScheme: 'default',
  fontFamily: 'JetBrains Mono',
  fontSize: 12.0,
  ligatures: true,
  highContrast: false,
  scrollSpeed: 1.0,
  keyBarMacros: FfiUserPreferencesX.defaultKeyBarMacros,
  alertSoundEnabled: true,
  alertMuted: false,
  voiceEngine: FfiVoiceEngine.system,
  voiceOfflineWifiOnly: true,
  defaultWorktreeDir: '~/.herdr/worktrees',
  demoMode: false,
);

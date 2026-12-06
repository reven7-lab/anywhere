import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'agent_launch_args_sheet.dart';
import 'alerts_backup_sheet.dart';
import 'appearance_sheets.dart';
import 'dictation_settings_sheet.dart';

/// Grouped native Settings hub organizing Look (Appearance, Language,
/// Ghostty terminal theme, Font & rendering), Input (Agent launch args,
/// Dictation), and More (Demo mode, Alerts & backup, About).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  final AnywhereController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  OfflineModelStatus _offlineModelStatus = OfflineModelStatus.notInstalled;
  String _appVersion = kFallbackAppVersion;
  String? _feedback;
  String? _error;

  FfiUserPreferences get _prefs =>
      widget.controller.snapshot?.preferences ?? defaultUserPreferences();

  @override
  void initState() {
    super.initState();
    _loadOfflineModelStatus();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final version =
          await widget.controller.platform.appEnvironment.getAppVersion();
      if (mounted && version.isNotEmpty) {
        setState(() => _appVersion = version);
      }
    } catch (_) {}
  }

  Future<void> _loadOfflineModelStatus() async {
    try {
      final status = await widget.controller.platform.speechDictation
          .getOfflineModelStatus();
      if (mounted) setState(() => _offlineModelStatus = status);
    } catch (_) {}
  }

  Future<void> _savePrefs(FfiUserPreferences next) async {
    if (mounted) setState(() => _error = null);
    await widget.controller.client.updatePreferences(prefs: next);
  }

  void _setFeedback(String message) {
    if (mounted) setState(() => _feedback = message);
  }

  void _setError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Future<void> _toggleDemoMode(bool next) async {
    if (mounted) setState(() => _error = null);
    try {
      if (next) {
        await widget.controller.enableDemoMode();
      } else {
        await widget.controller.disableDemoMode();
      }
    } catch (err) {
      _setError('$err');
    }
  }

  String _dictationLabel(FfiVoiceEngine engine) {
    final l10n = context.l10n;
    return switch (engine) {
      FfiVoiceEngine.offlineWhisper => l10n.dictationOnDevice,
      FfiVoiceEngine.system => l10n.dictationSystem,
      FfiVoiceEngine.disabled => l10n.dictationOff,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ValueListenableBuilder<FfiAppSnapshot?>(
      valueListenable: widget.controller.snapshotListenable,
      builder: (BuildContext context, FfiAppSnapshot? snapshot, _) {
        final prefs = _prefs;
        final activePreset = AnywhereThemePresetMapping.of(context);
        final activePalette = GhosttyTerminalPalette.resolve(
          schemeIdOrConfig: prefs.ghosttyScheme,
          tokens: tokens,
          preset: activePreset,
        );
        final demoEnabled = snapshot?.demoMode ?? false;
        final l10n = context.l10n;

        return Scaffold(
          backgroundColor: tokens.bgCanvas,
          appBar: AppBar(
            backgroundColor: tokens.bgCanvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: InstrumentIconButton(
              icon: LucideIcons300.arrowLeft,
              tooltip: l10n.commonBack,
              iconColor: tokens.fgPrimary,
              iconSize: 20,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            titleSpacing: 4,
            title: Text(
              l10n.commonSettings,
              style: AnywhereTypography.title(tokens),
            ),
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 36),
              children: <Widget>[
                if (_error != null) ...<Widget>[
                  InstrumentCallout(
                    icon: LucideIcons300.triangleAlert,
                    title: l10n.settingsError,
                    body: _error,
                    accentColor: tokens.signalDanger,
                    onDismiss: () => setState(() => _error = null),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_feedback != null) ...<Widget>[
                  InstrumentCallout(
                    icon: LucideIcons300.check,
                    title: _feedback!,
                    accentColor: tokens.signalPositive,
                    onDismiss: () => setState(() => _feedback = null),
                  ),
                  const SizedBox(height: 10),
                ],

                // ---- Look ----
                InstrumentSectionHeader(
                  l10n.settingsSectionLook,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                ),
                HerdrGroupCard.list(
                  dividerIndent: 52,
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-appearance'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.contrast,
                      ),
                      label: l10n.settingsAppearance,
                      value: themePreferenceLabel(l10n, prefs.themePreset),
                      onTap: () => showAppearancePickerSheet(
                        context: context,
                        controller: widget.controller,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-language'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.languages,
                      ),
                      label: l10n.settingsLanguage,
                      value: languageLabel(context, prefs.locale),
                      onTap: () => showLanguagePickerSheet(
                        context: context,
                        controller: widget.controller,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>(
                        'settings-row-terminal-theme',
                      ),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.palette,
                      ),
                      label: l10n.settingsTerminalTheme,
                      value: activePalette.name,
                      onTap: () => showTerminalThemeSheet(
                        context: context,
                        controller: widget.controller,
                        onFeedback: _setFeedback,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-font'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.type,
                      ),
                      label: l10n.settingsFont,
                      value:
                          '${prefs.fontFamily} ${prefs.fontSize.toStringAsFixed(0)}',
                      onTap: () => showFontSettingsSheet(
                        context: context,
                        controller: widget.controller,
                        onSavePrefs: _savePrefs,
                      ),
                    ),
                  ],
                ),

                // ---- Input ----
                InstrumentSectionHeader(l10n.settingsSectionInput),
                HerdrGroupCard.list(
                  dividerIndent: 52,
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>(
                        'settings-row-agent-launch-args',
                      ),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.terminal,
                      ),
                      label: l10n.settingsAgentLaunchArgs,
                      value: l10n.settingsAgentLaunchArgsCount(
                        prefs.agentLaunchArgs.length,
                      ),
                      onTap: () => showAgentLaunchArgsSheet(
                        context: context,
                        controller: widget.controller,
                        onSavePrefs: _savePrefs,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-dictation'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.mic,
                      ),
                      label: l10n.settingsDictation,
                      value: _dictationLabel(prefs.voiceEngine),
                      onTap: () => showDictationSettingsSheet(
                        context: context,
                        controller: widget.controller,
                        initialStatus: _offlineModelStatus,
                        onStatusChanged: (status) {
                          if (mounted) {
                            setState(() => _offlineModelStatus = status);
                          }
                        },
                        onSavePrefs: _savePrefs,
                      ),
                    ),
                  ],
                ),

                // ---- More ----
                InstrumentSectionHeader(l10n.settingsSectionMore),
                HerdrGroupCard.list(
                  dividerIndent: 52,
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-demo-mode'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.sparkles,
                      ),
                      label: l10n.settingsDemoMode,
                      trailing: Switch(
                        key: const ValueKey<String>(
                          'settings-demo-mode-switch',
                        ),
                        value: demoEnabled,
                        onChanged: _toggleDemoMode,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>(
                        'settings-row-alerts-backup',
                      ),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.bell,
                      ),
                      label: l10n.settingsAlertsBackup,
                      onTap: () => showAlertsAndBackupSheet(
                        context: context,
                        controller: widget.controller,
                        onSavePrefs: _savePrefs,
                        onFeedback: _setFeedback,
                        onError: _setError,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-about'),
                      leading: SettingsBadgeIcon(
                        color: tokens.fgSecondary,
                        icon: LucideIcons300.info,
                      ),
                      label: l10n.settingsAbout,
                      value: 'v$_appVersion',
                      onTap: () => showAboutAnywhereDialog(
                        context,
                        controller: widget.controller,
                        appVersion: _appVersion,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

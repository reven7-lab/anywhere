import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../machines/machines_manager_screen.dart';
import 'agent_launch_args_sheet.dart';
import 'alerts_backup_sheet.dart';
import 'appearance_sheets.dart';
import 'dictation_settings_sheet.dart';

/// Grouped native Settings hub organizing Machines, Look (Appearance,
/// Ghostty terminal theme, Font & rendering), Input (Agent launch args,
/// Dictation), and More (Demo mode, Alerts & backup, About).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    this.onOpenMachines,
  });

  final AnywhereController controller;
  final VoidCallback? onOpenMachines;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  List<FfiSshProfileRecord> _profiles = const <FfiSshProfileRecord>[];
  OfflineModelStatus _offlineModelStatus = OfflineModelStatus.notInstalled;
  String _appVersion = kFallbackAppVersion;
  String? _feedback;
  String? _error;

  FfiUserPreferences get _prefs =>
      widget.controller.snapshot?.preferences ?? defaultUserPreferences();

  @override
  void initState() {
    super.initState();
    _loadProfiles();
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

  Future<void> _loadProfiles() async {
    try {
      final list = await widget.controller.client.listSshProfiles();
      if (mounted) setState(() => _profiles = list);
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
      await _loadProfiles();
    } catch (err) {
      _setError('$err');
    }
  }

  Future<void> _openMachines() async {
    if (widget.onOpenMachines != null) {
      widget.onOpenMachines!();
      return;
    }
    final router = AnywhereRouter.maybeOf(context);
    if (router != null) {
      await router.openMachines(context);
    } else {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => MachinesManagerScreen(controller: widget.controller),
        ),
      );
    }
    if (mounted) {
      await _loadProfiles();
    }
  }

  List<_SettingsMachineEntry> _buildMachineEntries(
    FfiAppSnapshot? snapshot,
    AppLocalizations l10n,
  ) {
    final joined = joinMachinesAndProfiles(
      profiles: _profiles,
      statuses: snapshot?.machines ?? const <FfiMachineStatus>[],
      profilesFirst: false,
    );

    return joined.map((entry) {
      final status = entry.status;
      final profile = entry.profile;
      final state = entry.state;
      final isJump = profile?.jumpHostId != null ||
          (status != null && !status.isDirect);
      final trailingLabel = switch (state) {
        FfiMachineConnectionState.connected =>
          isJump ? l10n.settingsMachineJump : l10n.settingsMachineDirect,
        FfiMachineConnectionState.connectingJump ||
        FfiMachineConnectionState.connectingTarget ||
        FfiMachineConnectionState.authenticating ||
        FfiMachineConnectionState.handshaking =>
          l10n.settingsMachineConnecting,
        FfiMachineConnectionState.degraded => l10n.settingsMachineDegraded,
        FfiMachineConnectionState.authPaused => l10n.settingsMachineAuth,
        FfiMachineConnectionState.verifyingHostKey => l10n.settingsMachineVerify,
        FfiMachineConnectionState.disconnected ||
        FfiMachineConnectionState.suspended =>
          profile != null
              ? (isJump ? l10n.settingsMachineJump : l10n.settingsMachineDirect)
              : l10n.settingsMachineOffline,
      };
      return _SettingsMachineEntry(
        id: entry.id,
        name: profile?.name ?? entry.id,
        state: state,
        trailingLabel: trailingLabel,
      );
    }).toList(growable: false);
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
        final machines = _buildMachineEntries(snapshot, l10n);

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
                  ),
                  const SizedBox(height: 10),
                ],
                if (_feedback != null) ...<Widget>[
                  InstrumentCallout(
                    icon: LucideIcons300.check,
                    title: _feedback!,
                    accentColor: tokens.signalPositive,
                  ),
                  const SizedBox(height: 10),
                ],

                // ---- Machines ----
                InstrumentSectionHeader(
                  l10n.settingsSectionMachines,
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                ),
                HerdrGroupCard.list(
                  dividerIndent: 44,
                  children: <Widget>[
                    for (final m in machines)
                      HerdrSettingsRow(
                        key: ValueKey<String>('settings-machine-${m.id}'),
                        leading: SizedBox(
                          width: 16,
                          child: Center(
                            child: InstrumentStatusDot(
                              color: tokens.colorForMachineState(m.state),
                              size: 8,
                            ),
                          ),
                        ),
                        label: m.name,
                        value: m.trailingLabel,
                        onTap: _openMachines,
                      ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-add-machine'),
                      leading: SizedBox(
                        width: 16,
                        child: Center(
                          child: ExcludeSemantics(
                            child: Icon(
                              LucideIcons300.plus,
                              size: 18,
                              color: tokens.fgSecondary,
                            ),
                          ),
                        ),
                      ),
                      label: l10n.settingsAddMachine,
                      showChevron: false,
                      onTap: _openMachines,
                    ),
                  ],
                ),

                // ---- Look ----
                InstrumentSectionHeader(l10n.settingsSectionLook),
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

class _SettingsMachineEntry {
  const _SettingsMachineEntry({
    required this.id,
    required this.name,
    required this.state,
    required this.trailingLabel,
  });

  final String id;
  final String name;
  final FfiMachineConnectionState state;
  final String trailingLabel;
}

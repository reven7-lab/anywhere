import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../machines/machines_manager_screen.dart';
import 'alerts_backup_sheet.dart';
import 'appearance_sheets.dart';
import 'key_bar_settings_sheet.dart';

/// Grouped native Settings hub organizing Machines, Look (Appearance,
/// Ghostty terminal theme, Font & rendering), Input (Key bar, Dictation),
/// and More (Demo mode, Machines & SSH, Alerts & backup, About).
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
  String? _feedback;
  String? _error;

  FfiUserPreferences get _prefs =>
      widget.controller.snapshot?.preferences ?? defaultUserPreferences();

  @override
  void initState() {
    super.initState();
    _loadProfiles();
    _loadOfflineModelStatus();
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

  List<_SettingsMachineEntry> _buildMachineEntries(FfiAppSnapshot? snapshot) {
    final runtimeById = <String, FfiMachineStatus>{
      for (final m in snapshot?.machines ?? const <FfiMachineStatus>[])
        m.machineId: m,
    };
    final profileById = <String, FfiSshProfileRecord>{
      for (final p in _profiles) p.id: p,
    };
    final orderedIds = <String>{
      ...runtimeById.keys,
      ...profileById.keys,
    };

    return orderedIds.map((id) {
      final status = runtimeById[id];
      final profile = profileById[id];
      final state = status?.state ?? FfiMachineConnectionState.disconnected;
      final isJump = profile?.jumpHostId != null ||
          (status != null && !status.isDirect);
      final trailingLabel = switch (state) {
        FfiMachineConnectionState.connected => isJump ? 'jump' : 'direct',
        FfiMachineConnectionState.connectingJump ||
        FfiMachineConnectionState.connectingTarget ||
        FfiMachineConnectionState.authenticating ||
        FfiMachineConnectionState.handshaking =>
          'connecting',
        FfiMachineConnectionState.degraded => 'degraded',
        FfiMachineConnectionState.authPaused => 'auth',
        FfiMachineConnectionState.verifyingHostKey => 'verify',
        FfiMachineConnectionState.disconnected ||
        FfiMachineConnectionState.suspended =>
          profile != null ? (isJump ? 'jump' : 'direct') : 'offline',
      };
      return _SettingsMachineEntry(
        id: id,
        name: profile?.name ?? id,
        state: state,
        trailingLabel: trailingLabel,
      );
    }).toList(growable: false);
  }

  String _dictationLabel(FfiVoiceEngine engine) {
    return switch (engine) {
      FfiVoiceEngine.offlineWhisper => 'On-device',
      FfiVoiceEngine.system => 'System',
      FfiVoiceEngine.disabled => 'Off',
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
        final activePreset =
            AnywhereThemePresetMapping.fromFfi(prefs.themePreset);
        final activePalette = GhosttyTerminalPalette.resolve(
          schemeIdOrConfig: prefs.ghosttyScheme,
          tokens: tokens,
          preset: activePreset,
        );
        final demoEnabled = snapshot?.demoMode ?? false;
        final machines = _buildMachineEntries(snapshot);

        return Scaffold(
          backgroundColor: tokens.bgCanvas,
          appBar: AppBar(
            backgroundColor: tokens.bgCanvas,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: InstrumentIconButton(
              icon: LucideIcons300.arrowLeft,
              tooltip: 'Back',
              iconColor: tokens.fgPrimary,
              iconSize: 20,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            titleSpacing: 4,
            title: Text(
              'Settings',
              style: AnywhereTypography.cardPrimary(tokens).copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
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
                    title: 'Settings error',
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
                const InstrumentSectionHeader(
                  'Machines',
                  padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
                ),
                HerdrGroupCard.list(
                  dividerIndent: 36,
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
                              size: 16,
                              color: tokens.signalDone,
                            ),
                          ),
                        ),
                      ),
                      label: 'Add machine',
                      labelColor: tokens.signalDone,
                      showChevron: false,
                      onTap: _openMachines,
                    ),
                  ],
                ),

                // ---- Look ----
                const InstrumentSectionHeader('Look'),
                HerdrGroupCard.list(
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-appearance'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF4F6BF0),
                        icon: LucideIcons300.contrast,
                      ),
                      label: 'Appearance',
                      value: activePreset.displayName,
                      onTap: () => showAppearancePickerSheet(
                        context: context,
                        controller: widget.controller,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>(
                        'settings-row-terminal-theme',
                      ),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF6366F1),
                        icon: LucideIcons300.palette,
                      ),
                      label: 'Terminal theme',
                      value: activePalette.name,
                      onTap: () => showTerminalThemeSheet(
                        context: context,
                        controller: widget.controller,
                        onFeedback: _setFeedback,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-font'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF56657A),
                        icon: LucideIcons300.type,
                      ),
                      label: 'Font',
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
                const InstrumentSectionHeader('Input'),
                HerdrGroupCard.list(
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-keybar'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFFD97706),
                        icon: LucideIcons300.keyboard,
                      ),
                      label: 'Key bar',
                      value: '${prefs.keyBarMacros.length} keys',
                      onTap: () => showKeyBarSettingsSheet(
                        context: context,
                        controller: widget.controller,
                        onSavePrefs: _savePrefs,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-dictation'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFFE11D48),
                        icon: LucideIcons300.mic,
                      ),
                      label: 'Dictation',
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
                const InstrumentSectionHeader('More'),
                HerdrGroupCard.list(
                  children: <Widget>[
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-demo-mode'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF16A34A),
                        icon: LucideIcons300.sparkles,
                      ),
                      label: 'Demo mode',
                      trailing: Switch(
                        key: const ValueKey<String>(
                          'settings-demo-mode-switch',
                        ),
                        value: demoEnabled,
                        onChanged: _toggleDemoMode,
                      ),
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>('settings-row-machines'),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF2563EB),
                        icon: LucideIcons300.server,
                      ),
                      label: 'Machines & SSH',
                      onTap: _openMachines,
                    ),
                    HerdrSettingsRow(
                      key: const ValueKey<String>(
                        'settings-row-alerts-backup',
                      ),
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF0D9488),
                        icon: LucideIcons300.bell,
                      ),
                      label: 'Alerts & backup',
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
                      leading: const SettingsBadgeIcon(
                        color: Color(0xFF64748B),
                        icon: LucideIcons300.info,
                      ),
                      label: 'About & licenses',
                      value: 'v1.0',
                      onTap: () => showAboutAnywhereDialog(context),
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

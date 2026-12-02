import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../machines/machines_manager_screen.dart';
import 'instrument_chrome.dart';
import 'preferences_ext.dart';

/// Grouped native Settings screen organizing Machines, Look (Appearance,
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
  static const List<String> _fontFamilies = <String>[
    'JetBrains Mono',
    'Fira Code',
    'IBM Plex Mono',
    'Roboto Mono',
  ];

  List<FfiSshProfileRecord> _profiles = const <FfiSshProfileRecord>[];
  OfflineModelStatus _offlineModelStatus = OfflineModelStatus.notInstalled;
  String? _feedback;
  String? _error;

  FfiUserPreferences get _prefs =>
      widget.controller.snapshot?.preferences ?? kDefaultUserPreferences;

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
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _openMachines() async {
    if (widget.onOpenMachines != null) {
      widget.onOpenMachines!();
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MachinesManagerScreen(controller: widget.controller),
      ),
    );
    if (mounted) {
      await _loadProfiles();
    }
  }

  Future<void> _applyGhosttyScheme(
    String schemeIdOrConfig,
    AnywhereTokens tokens,
    AnywhereThemePreset preset,
  ) async {
    await _savePrefs(_prefs.copyWith(ghosttyScheme: schemeIdOrConfig));
    final palette = GhosttyTerminalPalette.resolve(
      schemeIdOrConfig: schemeIdOrConfig,
      tokens: tokens,
      preset: preset,
    );
    await widget.controller.client.setTerminalTheme(
      theme: FfiTerminalTheme(
        foreground: _colorToRgb(palette.foreground),
        background: _colorToRgb(palette.background),
        cursor: _colorToRgb(palette.cursor),
        palette: palette.ansi16.map(_colorToRgb).toList(growable: false),
      ),
    );
  }

  Future<void> _openPasteGhosttyDialog(
    AnywhereTokens tokens,
    AnywhereThemePreset preset,
  ) async {
    final applied = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) => _GhosttyConfigDialog(
        controller: widget.controller,
        preset: preset,
        initialConfig:
            _prefs.ghosttyScheme.contains('=') ? _prefs.ghosttyScheme : '',
      ),
    );
    if (applied != null && mounted) {
      await _applyGhosttyScheme(applied, tokens, preset);
      if (mounted) {
        setState(() => _feedback = 'Applied custom Ghostty terminal theme.');
      }
    }
  }

  Future<void> _openMacroEditor({int? editIndex}) async {
    final existing = editIndex != null ? _prefs.keyBarMacros[editIndex] : null;
    final saved = await showDialog<FfiKeyBarMacro>(
      context: context,
      builder: (BuildContext ctx) => _KeyBarMacroDialog(existing: existing),
    );
    if (saved != null && mounted) {
      final list = List<FfiKeyBarMacro>.from(_prefs.keyBarMacros);
      if (editIndex != null) {
        list[editIndex] = saved;
      } else {
        list.add(saved);
      }
      await _savePrefs(_prefs.copyWith(keyBarMacros: list));
    }
  }

  Future<void> _moveMacro(int index, int delta) async {
    final target = index + delta;
    if (target < 0 || target >= _prefs.keyBarMacros.length) return;
    final list = List<FfiKeyBarMacro>.from(_prefs.keyBarMacros);
    final item = list.removeAt(index);
    list.insert(target, item);
    await _savePrefs(_prefs.copyWith(keyBarMacros: list));
  }

  Future<void> _deleteMacro(int index) async {
    final list = List<FfiKeyBarMacro>.from(_prefs.keyBarMacros)
      ..removeAt(index);
    await _savePrefs(_prefs.copyWith(keyBarMacros: list));
  }

  Future<void> _exportConfigJson() async {
    try {
      final jsonText = await widget.controller.client.exportConfigJson();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (BuildContext ctx) {
          final dTokens = AnywhereTokens.of(ctx);
          return AlertDialog(
            backgroundColor: dTokens.bgSurface,
            surfaceTintColor: Colors.transparent,
            shape: instrumentDialogShape(dTokens),
            title: Text(
              'Export Config JSON',
              style: AnywhereTypography.cardPrimary(dTokens),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  InstrumentCallout(
                    icon: LucideIcons300.shieldCheck,
                    title: 'Non-secret backup only',
                    body:
                        'Private keys, passphrases, and CA certificates are excluded from JSON export.',
                    accentColor: dTokens.signalPositive,
                  ),
                  const SizedBox(height: 10),
                  InstrumentCard(
                    radius: 12,
                    color: dTokens.bgSurfaceRaised,
                    padding: const EdgeInsets.all(10),
                    child: SelectableText(
                      jsonText,
                      style: AnywhereTypography.terminalMono(
                        color: dTokens.fgPrimary,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                child: const Text('Close'),
              ),
              FilledButton.icon(
                key: const ValueKey<String>('config-export-copy'),
                style: instrumentPrimaryButtonStyle(ctx),
                onPressed: () async {
                  await widget.controller.platform.mediaAndClipboard
                      .writeClipboardText(jsonText);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                icon: const Icon(LucideIcons300.copy, size: 15),
                label: const Text('Copy JSON'),
              ),
            ],
          );
        },
      );
    } catch (err) {
      if (mounted) setState(() => _error = '$err');
    }
  }

  Future<void> _importConfigJson() async {
    final imported = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) =>
          _ImportConfigJsonDialog(controller: widget.controller),
    );
    if (imported == true && mounted) {
      setState(() => _feedback = 'Imported configuration JSON.');
    }
  }

  Future<void> _showAppearancePickerSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext ctx, _) {
            final tokens = AnywhereTokens.of(ctx);
            final gutter = instrumentGutter(ctx);
            final prefs = _prefs;
            final activePreset =
                AnywhereThemePresetMapping.fromFfi(prefs.themePreset);

            return InstrumentSheetFrame(
              title: 'Appearance',
              maxHeightFactor: 0.65,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
                child: HerdrGroupedListCard(
                  dividerIndent: 58,
                  children: AnywhereThemePreset.values.map((preset) {
                    final swatchTokens = AnywhereTokens.forPreset(preset);
                    final selected = preset == activePreset;
                    return HerdrSettingsRow(
                      key: ValueKey<String>('theme-option-${preset.name}'),
                      leading: _ThemeSwatchSquare(tokens: swatchTokens),
                      label: preset.displayName,
                      subtitle: preset.subtitle,
                      trailing: selected
                          ? Icon(
                              LucideIcons300.check,
                              size: 18,
                              color: tokens.signalDone,
                            )
                          : const SizedBox(width: 18),
                      onTap: () async {
                        await _savePrefs(
                          prefs.copyWith(themePreset: preset.toFfi()),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                    );
                  }).toList(growable: false),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showTerminalThemeSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext ctx, _) {
            final tokens = AnywhereTokens.of(ctx);
            final gutter = instrumentGutter(ctx);
            final prefs = _prefs;
            final activePreset =
                AnywhereThemePresetMapping.fromFfi(prefs.themePreset);
            final schemes = <GhosttyTerminalPalette>[
              GhosttyTerminalPalette.forThemeTokens(tokens, activePreset),
              ...GhosttyTerminalPalette.builtInSchemes,
            ];
            final current = prefs.ghosttyScheme.trim().toLowerCase();

            return InstrumentSheetFrame(
              title: 'Terminal theme',
              maxHeightFactor: 0.8,
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
                children: <Widget>[
                  HerdrGroupedListCard(
                    dividerIndent: 58,
                    children: schemes.map((scheme) {
                      final selected = current == scheme.id.toLowerCase() ||
                          current == scheme.name.toLowerCase() ||
                          (scheme.id == 'default' &&
                              (current.isEmpty || current == 'default'));
                      return HerdrSettingsRow(
                        key: ValueKey<String>('ghostty-scheme-${scheme.id}'),
                        leading: _GhosttySchemeSwatch(scheme: scheme),
                        label: scheme.name,
                        trailing: selected
                            ? Icon(
                                LucideIcons300.check,
                                size: 18,
                                color: tokens.signalDone,
                              )
                            : const SizedBox(width: 18),
                        onTap: () async {
                          await _applyGhosttyScheme(
                            scheme.id,
                            tokens,
                            activePreset,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                        },
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    key: const ValueKey<String>('ghostty-paste-config-btn'),
                    style: instrumentSecondaryButtonStyle(
                      ctx,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () =>
                        _openPasteGhosttyDialog(tokens, activePreset),
                    icon: const Icon(LucideIcons300.palette, size: 16),
                    label: const Text('Paste / Import Ghostty Theme Config'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showFontSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext ctx, _) {
            final tokens = AnywhereTokens.of(ctx);
            final gutter = instrumentGutter(ctx);
            final prefs = _prefs;
            final fontChoices = <String>{
              ..._fontFamilies,
              if (prefs.fontFamily.trim().isNotEmpty) prefs.fontFamily.trim(),
            }.toList(growable: false);

            final sliderTheme = SliderTheme.of(ctx).copyWith(
              activeTrackColor: tokens.signalDone,
              inactiveTrackColor: tokens.bgSurfaceRaised,
              thumbColor: tokens.signalDone,
              overlayColor: tokens.signalDone.withValues(alpha: 0.16),
              trackHeight: 3.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            );

            return InstrumentSheetFrame(
              title: 'Font',
              maxHeightFactor: 0.85,
              child: SliderTheme(
                data: sliderTheme,
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
                  children: <Widget>[
                    InstrumentCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          DropdownButtonFormField<String>(
                            key: const ValueKey<String>('settings-font-family'),
                            initialValue: fontChoices.contains(prefs.fontFamily)
                                ? prefs.fontFamily
                                : fontChoices.first,
                            dropdownColor: tokens.bgSurfaceRaised,
                            decoration: instrumentInputDecoration(
                              tokens,
                              labelText: 'Terminal font family',
                            ),
                            items: fontChoices
                                .map(
                                  (f) => DropdownMenuItem<String>(
                                    value: f,
                                    child: Text(
                                      f,
                                      style: AnywhereTypography.terminalMono(
                                        color: tokens.fgPrimary,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                )
                                .toList(growable: false),
                            onChanged: (String? v) {
                              if (v != null) {
                                _savePrefs(prefs.copyWith(fontFamily: v));
                              }
                            },
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: <Widget>[
                              Text(
                                'Font size',
                                style: AnywhereTypography.cardPrimary(tokens)
                                    .copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Spacer(),
                              InstrumentBadge(
                                label: '${prefs.fontSize.toStringAsFixed(0)} sp',
                                foreground: tokens.signalDone,
                                background:
                                    tokens.signalDone.withValues(alpha: 0.14),
                              ),
                            ],
                          ),
                          Slider(
                            key: const ValueKey<String>(
                              'settings-font-size-slider',
                            ),
                            value: prefs.fontSize
                                .clamp(
                                  FfiUserPreferencesX.minFontSize,
                                  FfiUserPreferencesX.maxFontSize,
                                )
                                .toDouble(),
                            min: FfiUserPreferencesX.minFontSize,
                            max: FfiUserPreferencesX.maxFontSize,
                            divisions: 11,
                            onChanged: (double v) => _savePrefs(
                              prefs.withClampedFontSize(v.roundToDouble()),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _FontSizeStepperBar(
                            onZoomOut: () => _savePrefs(
                              prefs.withClampedFontSize(prefs.fontSize - 1),
                            ),
                            onReset: () => _savePrefs(
                              prefs.withClampedFontSize(
                                FfiUserPreferencesX.defaultFontSize,
                              ),
                            ),
                            onZoomIn: () => _savePrefs(
                              prefs.withClampedFontSize(prefs.fontSize + 1),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    HerdrGroupedListCard(
                      dividerIndent: 14,
                      children: <Widget>[
                        HerdrSettingsRow(
                          label: 'Programming ligatures',
                          trailing: Switch(
                            key: const ValueKey<String>(
                              'settings-ligatures-toggle',
                            ),
                            value: prefs.ligatures,
                            onChanged: (bool v) =>
                                _savePrefs(prefs.copyWith(ligatures: v)),
                          ),
                        ),
                        HerdrSettingsRow(
                          label: 'Contrast boost',
                          subtitle: 'Increase minimum text contrast in terminal',
                          trailing: Switch(
                            key: const ValueKey<String>(
                              'settings-contrast-toggle',
                            ),
                            value: prefs.highContrast,
                            onChanged: (bool v) =>
                                _savePrefs(prefs.copyWith(highContrast: v)),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Text(
                                    'Scroll speed',
                                    style: AnywhereTypography.cardPrimary(
                                      tokens,
                                    ).copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${prefs.scrollSpeed.toStringAsFixed(1)}×',
                                    style: AnywhereTypography.terminalMono(
                                      color: tokens.fgSecondary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              Slider(
                                key: const ValueKey<String>(
                                  'settings-scroll-speed-slider',
                                ),
                                value: prefs.scrollSpeed.clamp(0.5, 3.0),
                                min: 0.5,
                                max: 3.0,
                                divisions: 10,
                                onChanged: (double v) => _savePrefs(
                                  prefs.copyWith(
                                    scrollSpeed:
                                        double.parse(v.toStringAsFixed(1)),
                                  ),
                                ),
                              ),
                            ],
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
      },
    );
  }

  Future<void> _showKeyBarSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext ctx, _) {
            final tokens = AnywhereTokens.of(ctx);
            final gutter = instrumentGutter(ctx);
            final prefs = _prefs;

            return InstrumentSheetFrame(
              title: 'Key bar',
              subtitle: '${prefs.keyBarMacros.length} keys configured',
              maxHeightFactor: 0.85,
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
                children: <Widget>[
                  if (prefs.keyBarMacros.isNotEmpty)
                    HerdrGroupedListCard(
                      dividerIndent: 14,
                      children: <Widget>[
                        for (var i = 0; i < prefs.keyBarMacros.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.bgSurfaceRaised,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: tokens.borderHairline,
                                    ),
                                  ),
                                  child: Text(
                                    prefs.keyBarMacros[i].label,
                                    style: AnywhereTypography.terminalMono(
                                      color: tokens.fgPrimary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    <String>[
                                      if (prefs.keyBarMacros[i].sendText !=
                                          null)
                                        '"${prefs.keyBarMacros[i].sendText}"',
                                      if (prefs.keyBarMacros[i].keys.isNotEmpty)
                                        prefs.keyBarMacros[i].keys.join(' + '),
                                    ].join(' · '),
                                    style: AnywhereTypography.microMeta(tokens),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.arrowUp,
                                  tooltip: 'Move macro up',
                                  onPressed:
                                      i == 0 ? null : () => _moveMacro(i, -1),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.arrowDown,
                                  tooltip: 'Move macro down',
                                  onPressed: i == prefs.keyBarMacros.length - 1
                                      ? null
                                      : () => _moveMacro(i, 1),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.pencil,
                                  tooltip: 'Edit macro',
                                  onPressed: () =>
                                      _openMacroEditor(editIndex: i),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.trash2,
                                  tooltip: 'Delete macro',
                                  color: tokens.signalDanger,
                                  onPressed: () => _deleteMacro(i),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton.icon(
                        key: const ValueKey<String>('keybar-add-macro'),
                        style: instrumentPrimaryButtonStyle(ctx),
                        onPressed: () => _openMacroEditor(),
                        icon: const Icon(LucideIcons300.plus, size: 15),
                        label: const Text('Add Macro'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey<String>('keybar-reset-defaults'),
                        style: instrumentSecondaryButtonStyle(ctx),
                        onPressed: () => _savePrefs(
                          prefs.copyWith(
                            keyBarMacros:
                                FfiUserPreferencesX.defaultKeyBarMacros,
                          ),
                        ),
                        icon: const Icon(LucideIcons300.rotateCcw, size: 15),
                        label: const Text('Reset Defaults'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showDictationSheet() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext ctx, StateSetter setSheetState) {
            return ListenableBuilder(
              listenable: widget.controller,
              builder: (BuildContext bCtx, _) {
                final tokens = AnywhereTokens.of(bCtx);
                final gutter = instrumentGutter(bCtx);
                final prefs = _prefs;

                Future<void> prepareOffline() async {
                  setSheetState(
                    () => _offlineModelStatus = OfflineModelStatus.downloading,
                  );
                  if (mounted) {
                    setState(
                      () =>
                          _offlineModelStatus = OfflineModelStatus.downloading,
                    );
                  }
                  final status = await widget
                      .controller.platform.speechDictation
                      .prepareOfflineModel(
                    wifiOnly: _prefs.voiceOfflineWifiOnly,
                    networkMonitor: widget.controller.platform.networkMonitor,
                  );
                  if (mounted) setState(() => _offlineModelStatus = status);
                  if (bCtx.mounted) {
                    setSheetState(() => _offlineModelStatus = status);
                  }
                }

                const options = <(FfiVoiceEngine, String, String)>[
                  (
                    FfiVoiceEngine.system,
                    'System',
                    'Platform voice recognition',
                  ),
                  (
                    FfiVoiceEngine.offlineWhisper,
                    'On-device',
                    'Local offline speech model',
                  ),
                  (FfiVoiceEngine.disabled, 'Off', 'Disable voice dictation'),
                ];

                return InstrumentSheetFrame(
                  title: 'Dictation',
                  maxHeightFactor: 0.8,
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
                    children: <Widget>[
                      HerdrGroupedListCard(
                        dividerIndent: 14,
                        children: options.map((opt) {
                          final (engine, title, subtitle) = opt;
                          final selected = prefs.voiceEngine == engine;
                          return HerdrSettingsRow(
                            key: ValueKey<String>(
                              'dictation-option-${engine.name}',
                            ),
                            label: title,
                            subtitle: subtitle,
                            trailing: selected
                                ? Icon(
                                    LucideIcons300.check,
                                    size: 18,
                                    color: tokens.signalDone,
                                  )
                                : const SizedBox(width: 18),
                            onTap: () =>
                                _savePrefs(prefs.copyWith(voiceEngine: engine)),
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                      HerdrGroupedListCard(
                        dividerIndent: 14,
                        children: <Widget>[
                          HerdrSettingsRow(
                            label: 'Wi-Fi only model download',
                            trailing: Switch(
                              key: const ValueKey<String>(
                                'voice-wifi-only-toggle',
                              ),
                              value: prefs.voiceOfflineWifiOnly,
                              onChanged: (bool v) => _savePrefs(
                                prefs.copyWith(voiceOfflineWifiOnly: v),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        key: const ValueKey<String>(
                                          'voice-prepare-offline-btn',
                                        ),
                                        style:
                                            instrumentSecondaryButtonStyle(bCtx),
                                        onPressed: prepareOffline,
                                        icon: const Icon(
                                          LucideIcons300.download,
                                          size: 15,
                                        ),
                                        label: const Text(
                                          'Prepare Offline Model',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _offlineStatusBadge(tokens),
                                  ],
                                ),
                                if (_offlineModelStatus ==
                                    OfflineModelStatus
                                        .blockedNeedsWifi) ...<Widget>[
                                  const SizedBox(height: 10),
                                  InstrumentCallout(
                                    icon: LucideIcons300.wifiOff,
                                    title:
                                        'Wi-Fi required for offline speech model',
                                    body:
                                        'Connect to Wi-Fi or turn off the Wi-Fi-only download guard to download the on-device speech pack.',
                                    accentColor: tokens.signalNeedsYou,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _showAlertsAndBackupSheet() {
    final worktreeCtrl = TextEditingController(text: _prefs.defaultWorktreeDir);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (BuildContext sheetContext) {
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (BuildContext ctx, _) {
            final tokens = AnywhereTokens.of(ctx);
            final gutter = instrumentGutter(ctx);
            final prefs = _prefs;

            return InstrumentSheetFrame(
              title: 'Alerts & backup',
              maxHeightFactor: 0.85,
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
                children: <Widget>[
                  const InstrumentSectionHeader(
                    'Alerts',
                    padding: EdgeInsets.fromLTRB(4, 8, 4, 8),
                  ),
                  HerdrGroupedListCard(
                    dividerIndent: 14,
                    children: <Widget>[
                      HerdrSettingsRow(
                        label: 'Alert sounds',
                        trailing: Switch(
                          key: const ValueKey<String>('alert-sound-enabled'),
                          value: prefs.alertSoundEnabled,
                          onChanged: (bool v) =>
                              _savePrefs(prefs.copyWith(alertSoundEnabled: v)),
                        ),
                      ),
                      HerdrSettingsRow(
                        label: 'Mute all alerts',
                        trailing: Switch(
                          key: const ValueKey<String>('alert-muted-toggle'),
                          value: prefs.alertMuted,
                          onChanged: (bool v) =>
                              _savePrefs(prefs.copyWith(alertMuted: v)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            OutlinedButton.icon(
                              key: const ValueKey<String>(
                                'alert-preview-blocked',
                              ),
                              style: instrumentSecondaryButtonStyle(
                                ctx,
                                foreground: tokens.signalNeedsYou,
                                borderColor: tokens.signalNeedsYou
                                    .withValues(alpha: 0.42),
                              ),
                              onPressed: () => widget
                                  .controller.platform.soundAlertPlayer
                                  .playAlert(
                                AlertToneKind.blocked,
                                muted: prefs.alertMuted,
                                preview: true,
                              ),
                              icon: const Icon(LucideIcons300.play, size: 15),
                              label: const Text('Preview Blocked'),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey<String>('alert-preview-done'),
                              style: instrumentSecondaryButtonStyle(
                                ctx,
                                foreground: tokens.signalDone,
                                borderColor:
                                    tokens.signalDone.withValues(alpha: 0.42),
                              ),
                              onPressed: () => widget
                                  .controller.platform.soundAlertPlayer
                                  .playAlert(
                                AlertToneKind.done,
                                muted: prefs.alertMuted,
                                preview: true,
                              ),
                              icon: const Icon(LucideIcons300.play, size: 15),
                              label: const Text('Preview Done'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const InstrumentSectionHeader('Worktree & config backup'),
                  InstrumentCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: TextField(
                                key: const ValueKey<String>(
                                  'settings-worktree-dir-field',
                                ),
                                controller: worktreeCtrl,
                                style: AnywhereTypography.terminalMono(
                                  color: tokens.fgPrimary,
                                  fontSize: 12.5,
                                ),
                                decoration: instrumentInputDecoration(
                                  tokens,
                                  labelText: 'Default worktree directory',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              key: const ValueKey<String>(
                                'settings-worktree-dir-save',
                              ),
                              style: instrumentPrimaryButtonStyle(ctx),
                              onPressed: () async {
                                final dir = worktreeCtrl.text.trim();
                                if (dir.isEmpty) return;
                                await _savePrefs(
                                  prefs.copyWith(defaultWorktreeDir: dir),
                                );
                                if (mounted) {
                                  setState(
                                    () => _feedback =
                                        'Saved default worktree directory.',
                                  );
                                }
                              },
                              child: const Text('Save'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            OutlinedButton.icon(
                              key: const ValueKey<String>('config-export-btn'),
                              style: instrumentSecondaryButtonStyle(ctx),
                              onPressed: _exportConfigJson,
                              icon: const Icon(LucideIcons300.share, size: 15),
                              label: const Text('Export Config JSON'),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey<String>('config-import-btn'),
                              style: instrumentSecondaryButtonStyle(ctx),
                              onPressed: _importConfigJson,
                              icon: const Icon(LucideIcons300.upload, size: 15),
                              label: const Text('Import Config JSON'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(worktreeCtrl.dispose);
  }

  Future<void> _showAboutDialog() {
    return showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        final tokens = AnywhereTokens.of(dialogContext);
        return AlertDialog(
          backgroundColor: tokens.bgSurface,
          surfaceTintColor: Colors.transparent,
          shape: instrumentDialogShape(tokens),
          title: Row(
            children: <Widget>[
              const SettingsBadgeIcon(
                color: Color(0xFF6E707A),
                icon: LucideIcons300.info,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Anywhere',
                  style: AnywhereTypography.cardPrimary(tokens),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Mobile terminal & coding-agent client for herdr-core.',
                style: AnywhereTypography.cardSecondary(tokens),
              ),
              const SizedBox(height: 12),
              Text(
                'Version 1.0.0\nTerminal engine: libghostty-vt',
                style: AnywhereTypography.terminalMono(
                  color: tokens.fgSecondary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                showLicensePage(
                  context: context,
                  applicationName: 'Anywhere',
                  applicationVersion: '1.0.0',
                );
              },
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              child: const Text('Licenses'),
            ),
            FilledButton(
              style: instrumentPrimaryButtonStyle(dialogContext),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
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

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final snapshot = widget.controller.snapshot;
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
              color: tokens.fgPrimary,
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
          body: InstrumentMicaBackdrop(
            child: SafeArea(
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
                  HerdrGroupedListCard(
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
                  HerdrGroupedListCard(
                    children: <Widget>[
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-appearance'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFF5856D6),
                          icon: LucideIcons300.contrast,
                        ),
                        label: 'Appearance',
                        value: activePreset.displayName,
                        onTap: _showAppearancePickerSheet,
                      ),
                      HerdrSettingsRow(
                        key: const ValueKey<String>(
                          'settings-row-terminal-theme',
                        ),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFF5E606B),
                          icon: LucideIcons300.palette,
                        ),
                        label: 'Terminal theme',
                        value: activePalette.name,
                        onTap: _showTerminalThemeSheet,
                      ),
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-font'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFF5E606B),
                          icon: LucideIcons300.type,
                        ),
                        label: 'Font',
                        value:
                            '${prefs.fontFamily} ${prefs.fontSize.toStringAsFixed(0)}',
                        onTap: _showFontSheet,
                      ),
                    ],
                  ),

                  // ---- Input ----
                  const InstrumentSectionHeader('Input'),
                  HerdrGroupedListCard(
                    children: <Widget>[
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-keybar'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFFF5A623),
                          icon: LucideIcons300.keyboard,
                        ),
                        label: 'Key bar',
                        value: '${prefs.keyBarMacros.length} keys',
                        onTap: _showKeyBarSheet,
                      ),
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-dictation'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFFE5484D),
                          icon: LucideIcons300.mic,
                        ),
                        label: 'Dictation',
                        value: _dictationLabel(prefs.voiceEngine),
                        onTap: _showDictationSheet,
                      ),
                    ],
                  ),

                  // ---- More ----
                  const InstrumentSectionHeader('More'),
                  HerdrGroupedListCard(
                    children: <Widget>[
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-demo-mode'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFF22A96B),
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
                          color: Color(0xFF3B82F6),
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
                          color: Color(0xFF22A99A),
                          icon: LucideIcons300.bell,
                        ),
                        label: 'Alerts & backup',
                        onTap: _showAlertsAndBackupSheet,
                      ),
                      HerdrSettingsRow(
                        key: const ValueKey<String>('settings-row-about'),
                        leading: const SettingsBadgeIcon(
                          color: Color(0xFF6E707A),
                          icon: LucideIcons300.info,
                        ),
                        label: 'About & licenses',
                        value: 'v1.0',
                        onTap: _showAboutDialog,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _offlineStatusBadge(AnywhereTokens tokens) {
    return switch (_offlineModelStatus) {
      OfflineModelStatus.ready => InstrumentBadge(
          label: 'Ready',
          foreground: tokens.signalPositive,
          background: tokens.signalPositive.withValues(alpha: 0.14),
        ),
      OfflineModelStatus.downloading => InstrumentBadge(
          label: 'Downloading',
          foreground: tokens.signalDone,
          background: tokens.signalDone.withValues(alpha: 0.14),
        ),
      OfflineModelStatus.blockedNeedsWifi => InstrumentBadge(
          label: 'Needs Wi-Fi',
          foreground: tokens.signalNeedsYou,
          background: tokens.signalNeedsYouBg,
        ),
      OfflineModelStatus.notInstalled => InstrumentBadge(
          label: 'Not Installed',
          foreground: tokens.fgMuted,
          background: tokens.bgSurfaceRaised,
        ),
    };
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

class _ThemeSwatchSquare extends StatelessWidget {
  const _ThemeSwatchSquare({required this.tokens});

  final AnywhereTokens tokens;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: tokens.bgCanvas,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: tokens.borderHairline, width: 1),
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            color: tokens.bgSurface,
            borderRadius: BorderRadius.circular(4),
          ),
          alignment: Alignment.bottomRight,
          padding: const EdgeInsets.all(3),
          child: Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: tokens.signalDone,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _GhosttySchemeSwatch extends StatelessWidget {
  const _GhosttySchemeSwatch({required this.scheme});

  final GhosttyTerminalPalette scheme;

  @override
  Widget build(BuildContext context) {
    final hostTokens = AnywhereTokens.of(context);
    final c1 = scheme.ansi16.length > 1 ? scheme.ansi16[1] : scheme.cursor;
    final c2 = scheme.ansi16.length > 2 ? scheme.ansi16[2] : scheme.foreground;
    final c3 = scheme.ansi16.length > 4 ? scheme.ansi16[4] : scheme.cursor;

    return ExcludeSemantics(
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: scheme.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hostTokens.borderHairline, width: 1),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _dot(c1),
              const SizedBox(width: 2.5),
              _dot(c2),
              const SizedBox(width: 2.5),
              _dot(c3),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color color) {
    return Container(
      width: 5,
      height: 5,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

FfiRgb _colorToRgb(Color color) {
  final argb = color.toARGB32();
  return FfiRgb(
    r: (argb >> 16) & 0xFF,
    g: (argb >> 8) & 0xFF,
    b: argb & 0xFF,
  );
}

class _GhosttyConfigDialog extends StatefulWidget {
  const _GhosttyConfigDialog({
    required this.controller,
    required this.preset,
    required this.initialConfig,
  });

  final AnywhereController controller;
  final AnywhereThemePreset preset;
  final String initialConfig;

  @override
  State<_GhosttyConfigDialog> createState() => _GhosttyConfigDialogState();
}

class _GhosttyConfigDialogState extends State<_GhosttyConfigDialog> {
  late final TextEditingController _configCtrl;

  @override
  void initState() {
    super.initState();
    _configCtrl = TextEditingController(text: widget.initialConfig);
  }

  @override
  void dispose() {
    _configCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dTokens = AnywhereTokens.of(context);
    final fallback = GhosttyTerminalPalette.forThemeTokens(
      dTokens,
      widget.preset,
    );
    final preview = GhosttyTerminalPalette.parseGhosttyConfig(
      _configCtrl.text,
      fallback: fallback,
    );
    return AlertDialog(
      backgroundColor: dTokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        'Paste Ghostty Theme Config',
        style: AnywhereTypography.cardPrimary(dTokens),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: preview.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: dTokens.borderHairline),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Preview · fg/bg/cursor',
                    style: AnywhereTypography.terminalMono(
                      color: preview.foreground,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      for (var i = 0; i < 8; i++)
                        Expanded(
                          child: Container(
                            height: 10,
                            color: preview.ansi16[i],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: instrumentSecondaryButtonStyle(context),
              onPressed: () async {
                final picked = await widget
                    .controller.platform.mediaAndClipboard
                    .pickDocument();
                if (picked != null && mounted) {
                  _configCtrl.text =
                      utf8.decode(picked.bytes, allowMalformed: true);
                  setState(() {});
                }
              },
              icon: const Icon(LucideIcons300.folderOpen, size: 15),
              label: const Text('Import Theme File'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey<String>('ghostty-config-input'),
              controller: _configCtrl,
              maxLines: 6,
              onChanged: (_) => setState(() {}),
              style: AnywhereTypography.terminalMono(
                color: dTokens.fgPrimary,
                fontSize: 11.5,
              ),
              decoration: instrumentInputDecoration(
                dTokens,
                labelText: 'Ghostty Theme Lines',
                hintText:
                    'background = #1a1b26\nforeground = #c0caf5\npalette = 1=#f7768e',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('ghostty-config-apply'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            final raw = _configCtrl.text.trim();
            if (raw.isEmpty) return;
            Navigator.of(context).pop(raw);
          },
          child: const Text('Apply Theme'),
        ),
      ],
    );
  }
}

class _KeyBarMacroDialog extends StatefulWidget {
  const _KeyBarMacroDialog({this.existing});

  final FfiKeyBarMacro? existing;

  @override
  State<_KeyBarMacroDialog> createState() => _KeyBarMacroDialogState();
}

class _KeyBarMacroDialogState extends State<_KeyBarMacroDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _keysCtrl;
  late final TextEditingController _textCtrl;

  @override
  void initState() {
    super.initState();
    _labelCtrl = TextEditingController(text: widget.existing?.label ?? '');
    _keysCtrl = TextEditingController(
      text: widget.existing != null ? widget.existing!.keys.join(', ') : '',
    );
    _textCtrl = TextEditingController(text: widget.existing?.sendText ?? '');
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _keysCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dTokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: dTokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        widget.existing == null ? 'Add Key Bar Macro' : 'Edit Key Bar Macro',
        style: AnywhereTypography.cardPrimary(dTokens),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                key: const ValueKey<String>('macro-label-field'),
                controller: _labelCtrl,
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: 'Keycap Label',
                  hintText: 'e.g. yes, ^C, /new',
                ),
                validator: (String? v) =>
                    (v == null || v.trim().isEmpty) ? 'Label required' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('macro-text-field'),
                controller: _textCtrl,
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: 'Text to Send (optional)',
                  hintText: 'e.g. yes',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey<String>('macro-keys-field'),
                controller: _keysCtrl,
                style: AnywhereTypography.terminalMono(
                  color: dTokens.fgPrimary,
                  fontSize: 12,
                ),
                decoration: instrumentInputDecoration(
                  dTokens,
                  labelText: 'Key Tokens (comma-separated)',
                  hintText: 'e.g. ctrl+c or enter',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('macro-save-btn'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            final keys = _keysCtrl.text
                .split(',')
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList(growable: false);
            final sendText = _textCtrl.text.trim();
            Navigator.of(context).pop(
              FfiKeyBarMacro(
                label: _labelCtrl.text.trim(),
                sendText: sendText.isEmpty ? null : sendText,
                keys: keys,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _ImportConfigJsonDialog extends StatefulWidget {
  const _ImportConfigJsonDialog({required this.controller});

  final AnywhereController controller;

  @override
  State<_ImportConfigJsonDialog> createState() =>
      _ImportConfigJsonDialogState();
}

class _ImportConfigJsonDialogState extends State<_ImportConfigJsonDialog> {
  final TextEditingController _jsonCtrl = TextEditingController();
  String? _dialogError;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dTokens = AnywhereTokens.of(context);
    return AlertDialog(
      backgroundColor: dTokens.bgSurface,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        'Import Config JSON',
        style: AnywhereTypography.cardPrimary(dTokens),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (_dialogError != null) ...<Widget>[
              InstrumentCallout(
                icon: LucideIcons300.triangleAlert,
                title: 'Invalid JSON',
                body: _dialogError,
                accentColor: dTokens.signalDanger,
              ),
              const SizedBox(height: 10),
            ],
            OutlinedButton.icon(
              style: instrumentSecondaryButtonStyle(context),
              onPressed: () async {
                final picked = await widget
                    .controller.platform.mediaAndClipboard
                    .pickDocument(
                  allowedMimeTypes: const <String>['application/json'],
                );
                if (picked != null && mounted) {
                  _jsonCtrl.text =
                      utf8.decode(picked.bytes, allowMalformed: true);
                  setState(() => _dialogError = null);
                }
              },
              icon: const Icon(LucideIcons300.folderOpen, size: 15),
              label: const Text('Pick JSON File'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey<String>('config-import-input'),
              controller: _jsonCtrl,
              maxLines: 6,
              style: AnywhereTypography.terminalMono(
                color: dTokens.fgPrimary,
                fontSize: 11.5,
              ),
              decoration: instrumentInputDecoration(
                dTokens,
                labelText: 'Paste Config JSON',
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey<String>('config-import-submit'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () async {
            final raw = _jsonCtrl.text.trim();
            try {
              final decoded = jsonDecode(raw);
              if (decoded is! Map<String, dynamic>) {
                throw const FormatException('Expected a JSON object');
              }
              await widget.controller.client.importConfigJson(jsonText: raw);
              if (context.mounted) Navigator.of(context).pop(true);
            } catch (err) {
              if (mounted) setState(() => _dialogError = '$err');
            }
          },
          child: const Text('Import'),
        ),
      ],
    );
  }
}

class _FontSizeStepperBar extends StatelessWidget {
  const _FontSizeStepperBar({
    required this.onZoomOut,
    required this.onReset,
    required this.onZoomIn,
  });

  final VoidCallback onZoomOut;
  final VoidCallback onReset;
  final VoidCallback onZoomIn;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: tokens.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tokens.borderHairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: _stepperSegment(
              key: const ValueKey<String>('settings-zoom-out'),
              icon: LucideIcons300.zoomOut,
              label: 'Zoom Out',
              tokens: tokens,
              onTap: onZoomOut,
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: tokens.borderHairline),
          Expanded(
            child: _stepperSegment(
              key: const ValueKey<String>('settings-zoom-reset'),
              icon: LucideIcons300.rotateCcw,
              label: 'Reset',
              tokens: tokens,
              onTap: onReset,
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: tokens.borderHairline),
          Expanded(
            child: _stepperSegment(
              key: const ValueKey<String>('settings-zoom-in'),
              icon: LucideIcons300.zoomIn,
              label: 'Zoom In',
              tokens: tokens,
              onTap: onZoomIn,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepperSegment({
    required Key key,
    required IconData icon,
    required String label,
    required AnywhereTokens tokens,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Material(
        key: key,
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(icon, size: 14, color: tokens.fgSecondary),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import 'instrument_chrome.dart';
import 'preferences_ext.dart';

/// Full Settings screen covering Look (4 theme presets, Ghostty terminal schemes,
/// typography/contrast/scroll), Alerts, Key Bar macros, Voice dictation & offline
/// Wi-Fi guard, default Worktree directory, and non-secret JSON Config export/import.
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
  static const List<String> _fontFamilies = <String>[
    'JetBrains Mono',
    'Fira Code',
    'IBM Plex Mono',
    'Roboto Mono',
  ];

  late final TextEditingController _worktreeDirCtrl;
  OfflineModelStatus _offlineModelStatus = OfflineModelStatus.notInstalled;
  double? _contrastValueOverride;
  String? _feedback;
  String? _error;

  FfiUserPreferences get _prefs =>
      widget.controller.snapshot?.preferences ?? kDefaultUserPreferences;

  @override
  void initState() {
    super.initState();
    _worktreeDirCtrl = TextEditingController(text: _prefs.defaultWorktreeDir);
    _loadOfflineModelStatus();
  }

  @override
  void dispose() {
    _worktreeDirCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadOfflineModelStatus() async {
    try {
      final status = await widget.controller.platform.speechDictation
          .getOfflineModelStatus();
      if (mounted) setState(() => _offlineModelStatus = status);
    } catch (_) {}
  }

  Future<void> _savePrefs(FfiUserPreferences next) async {
    setState(() => _error = null);
    await widget.controller.client.updatePreferences(prefs: next);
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

  Future<void> _prepareOfflineVoiceModel() async {
    setState(() => _offlineModelStatus = OfflineModelStatus.downloading);
    final status =
        await widget.controller.platform.speechDictation.prepareOfflineModel(
      wifiOnly: _prefs.voiceOfflineWifiOnly,
      networkMonitor: widget.controller.platform.networkMonitor,
    );
    if (!mounted) return;
    setState(() => _offlineModelStatus = status);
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
                    elevated: false,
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

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final gutter = instrumentGutter(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, _) {
        final prefs = _prefs;
        final activePreset =
            AnywhereThemePresetMapping.fromFfi(prefs.themePreset);
        final contrastValue =
            _contrastValueOverride ?? (prefs.highContrast ? 4.5 : 1.0);
        final fontChoices = <String>{
          ..._fontFamilies,
          if (prefs.fontFamily.trim().isNotEmpty) prefs.fontFamily.trim(),
        }.toList(growable: false);

        final isExpanded = MediaQuery.sizeOf(context).width >= 720;
        final sliderTheme = SliderTheme.of(context).copyWith(
          activeTrackColor: tokens.signalDone,
          inactiveTrackColor: tokens.bgSurfaceRaised,
          thumbColor: tokens.signalDone,
          overlayColor: tokens.signalDone.withValues(alpha: 0.16),
          trackHeight: 3.5,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        );

        return Scaffold(
          backgroundColor: tokens.bgCanvas,
          appBar: AppBar(
            backgroundColor: tokens.bgSurface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(
              'Settings',
              style: AnywhereTypography.cardPrimary(
                tokens,
              ).copyWith(fontSize: 17, letterSpacing: -0.2),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: tokens.borderHairline),
            ),
          ),
          body: InstrumentMicaBackdrop(
            child: SafeArea(
              top: false,
              child: SliderTheme(
                data: sliderTheme,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 48),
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

                    // ---- LOOK ----
                    const InstrumentSectionKicker(
                      'Look · Theme Preset',
                      padding: EdgeInsets.fromLTRB(0, 2, 0, 8),
                    ),
                    GridView.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: isExpanded ? 4 : 2,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                        mainAxisExtent: 126,
                      ),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: AnywhereThemePreset.values.length,
                      itemBuilder: (BuildContext context, int index) {
                        final preset = AnywhereThemePreset.values[index];
                        final previewTokens = AnywhereTokens.forPreset(preset);
                        final selected = preset == activePreset;
                        final isPreviewLight =
                            preset == AnywhereThemePreset.paper;
                        return _ThemePresetMiniCard(
                          preset: preset,
                          previewTokens: previewTokens,
                          hostTokens: tokens,
                          selected: selected,
                          isPreviewLight: isPreviewLight,
                          onTap: () => _savePrefs(
                            prefs.copyWith(themePreset: preset.toFfi()),
                          ),
                        );
                      },
                    ),

                    const InstrumentSectionKicker('Ghostty Terminal Theme'),
                    InstrumentCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <GhosttyTerminalPalette>[
                              GhosttyTerminalPalette.forThemeTokens(
                                tokens,
                                activePreset,
                              ),
                              ...GhosttyTerminalPalette.builtInSchemes,
                            ].map((scheme) {
                              final selected =
                                  prefs.ghosttyScheme.toLowerCase() ==
                                      scheme.id.toLowerCase() ||
                                  prefs.ghosttyScheme.toLowerCase() ==
                                      scheme.name.toLowerCase();
                              return Semantics(
                                button: true,
                                selected: selected,
                                label: 'Terminal theme ${scheme.name}',
                                child: Material(
                                  key: ValueKey<String>(
                                    'ghostty-scheme-${scheme.id}',
                                  ),
                                  color: scheme.background,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(11),
                                    side: BorderSide(
                                      color: selected
                                          ? tokens.signalDone
                                          : tokens.borderHairline,
                                      width: selected ? 1.5 : 1,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _applyGhosttyScheme(
                                      scheme.id,
                                      tokens,
                                      activePreset,
                                    ),
                                    child: ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minHeight: 48,
                                        minWidth: 48,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 9,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            _GhosttySyntaxDots(scheme: scheme),
                                            const SizedBox(width: 8),
                                            Text(
                                              scheme.name,
                                              maxLines: 1,
                                              softWrap: false,
                                              overflow: TextOverflow.ellipsis,
                                              style: AnywhereTypography
                                                  .terminalMono(
                                                color: scheme.foreground,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (selected) ...<Widget>[
                                              const SizedBox(width: 6),
                                              ExcludeSemantics(
                                                child: Icon(
                                                  LucideIcons300.check,
                                                  size: 13,
                                                  color: tokens.signalDone,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(growable: false),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            key: const ValueKey<String>(
                              'ghostty-paste-config-btn',
                            ),
                            style: instrumentSecondaryButtonStyle(
                              context,
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: () =>
                                _openPasteGhosttyDialog(tokens, activePreset),
                            icon: const Icon(LucideIcons300.palette, size: 15),
                            label: const Text(
                              'Paste / Import Ghostty Theme Config',
                            ),
                          ),
                        ],
                      ),
                    ),

                    const InstrumentSectionKicker('Typography & Rendering'),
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
                              labelText: 'Terminal Font Family',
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
                          const SizedBox(height: 14),
                          Row(
                            children: <Widget>[
                              Text(
                                'Font Size',
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 13.5),
                              ),
                              const Spacer(),
                              InstrumentBadge(
                                label: '${prefs.fontSize.toStringAsFixed(0)} sp',
                                foreground: tokens.signalDone,
                                background: tokens.signalDone.withValues(
                                  alpha: 0.12,
                                ),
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
                          const SizedBox(height: 4),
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
                          const SizedBox(height: 10),
                          SwitchListTile(
                            key: const ValueKey<String>(
                              'settings-ligatures-toggle',
                            ),
                            value: prefs.ligatures,
                            onChanged: (bool v) =>
                                _savePrefs(prefs.copyWith(ligatures: v)),
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Programming Ligatures',
                              style: AnywhereTypography.cardPrimary(
                                tokens,
                              ).copyWith(fontSize: 13.5),
                            ),
                          ),
                          Row(
                            children: <Widget>[
                              Text(
                                'Minimum Contrast',
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 13.5),
                              ),
                              const Spacer(),
                              Text(
                                '${contrastValue.toStringAsFixed(1)}:1',
                                style: AnywhereTypography.terminalMono(
                                  color: contrastValue >= 4.5
                                      ? tokens.signalPositive
                                      : tokens.fgMuted,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            key: const ValueKey<String>(
                              'settings-contrast-slider',
                            ),
                            value: contrastValue.clamp(1.0, 7.0),
                            min: 1.0,
                            max: 7.0,
                            divisions: 12,
                            onChanged: (double v) {
                              setState(() => _contrastValueOverride = v);
                              _savePrefs(
                                prefs.copyWith(highContrast: v >= 4.5),
                              );
                            },
                          ),
                          Row(
                            children: <Widget>[
                              Text(
                                'Scroll Speed',
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 13.5),
                              ),
                              const Spacer(),
                              Text(
                                '${prefs.scrollSpeed.toStringAsFixed(1)}×',
                                style: AnywhereTypography.terminalMono(
                                  color: tokens.fgPrimary,
                                  fontSize: 12.5,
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

                    // ---- ALERTS ----
                    const InstrumentSectionKicker('Alerts'),
                    InstrumentCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          SwitchListTile(
                            key: const ValueKey<String>('alert-sound-enabled'),
                            value: prefs.alertSoundEnabled,
                            onChanged: (bool v) => _savePrefs(
                              prefs.copyWith(alertSoundEnabled: v),
                            ),
                            contentPadding: EdgeInsets.zero,
                            secondary: ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.volume2,
                                size: 18,
                                color: tokens.fgSecondary,
                              ),
                            ),
                            title: Text(
                              'Enable Alert Sounds',
                              style: AnywhereTypography.cardPrimary(
                                tokens,
                              ).copyWith(fontSize: 13.5),
                            ),
                          ),
                          SwitchListTile(
                            key: const ValueKey<String>('alert-muted-toggle'),
                            value: prefs.alertMuted,
                            onChanged: (bool v) =>
                                _savePrefs(prefs.copyWith(alertMuted: v)),
                            contentPadding: EdgeInsets.zero,
                            secondary: ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.volumeX,
                                size: 18,
                                color: tokens.fgSecondary,
                              ),
                            ),
                            title: Text(
                              'Mute All Alerts',
                              style: AnywhereTypography.cardPrimary(
                                tokens,
                              ).copyWith(fontSize: 13.5),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              OutlinedButton.icon(
                                key: const ValueKey<String>(
                                  'alert-preview-blocked',
                                ),
                                style: instrumentSecondaryButtonStyle(
                                  context,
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
                                key: const ValueKey<String>(
                                  'alert-preview-done',
                                ),
                                style: instrumentSecondaryButtonStyle(
                                  context,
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
                        ],
                      ),
                    ),

                    // ---- KEY BAR ----
                    InstrumentSectionKicker(
                      'Key Bar Macros',
                      trailing: Text(
                        '${prefs.keyBarMacros.length}',
                        style: AnywhereTypography.microMeta(tokens),
                      ),
                    ),
                    InstrumentCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          for (var i = 0; i < prefs.keyBarMacros.length; i++) ...<Widget>[
                            if (i > 0)
                              Divider(height: 1, color: tokens.borderHairline),
                            Row(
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
                                      if (prefs.keyBarMacros[i].sendText != null)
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
                          ],
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: <Widget>[
                              FilledButton.icon(
                                key: const ValueKey<String>('keybar-add-macro'),
                                style: instrumentPrimaryButtonStyle(context),
                                onPressed: () => _openMacroEditor(),
                                icon: const Icon(LucideIcons300.plus, size: 15),
                                label: const Text('Add Macro'),
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey<String>(
                                  'keybar-reset-defaults',
                                ),
                                style: instrumentSecondaryButtonStyle(context),
                                onPressed: () => _savePrefs(
                                  prefs.copyWith(
                                    keyBarMacros:
                                        FfiUserPreferencesX.defaultKeyBarMacros,
                                  ),
                                ),
                                icon: const Icon(
                                  LucideIcons300.rotateCcw,
                                  size: 15,
                                ),
                                label: const Text('Reset Defaults'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // ---- VOICE ----
                    const InstrumentSectionKicker('Voice Dictation'),
                    InstrumentCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          InstrumentSegmentedControl<FfiVoiceEngine>(
                            selected: prefs.voiceEngine,
                            onChanged: (FfiVoiceEngine next) =>
                                _savePrefs(prefs.copyWith(voiceEngine: next)),
                            segments: const <InstrumentSegment<FfiVoiceEngine>>[
                              InstrumentSegment<FfiVoiceEngine>(
                                value: FfiVoiceEngine.system,
                                icon: LucideIcons300.mic,
                                label: 'System',
                              ),
                              InstrumentSegment<FfiVoiceEngine>(
                                value: FfiVoiceEngine.offlineWhisper,
                                icon: LucideIcons300.cpu,
                                label: 'Offline',
                              ),
                              InstrumentSegment<FfiVoiceEngine>(
                                value: FfiVoiceEngine.disabled,
                                icon: LucideIcons300.ban,
                                label: 'Off',
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SwitchListTile(
                            key: const ValueKey<String>(
                              'voice-wifi-only-toggle',
                            ),
                            value: prefs.voiceOfflineWifiOnly,
                            onChanged: (bool v) => _savePrefs(
                              prefs.copyWith(voiceOfflineWifiOnly: v),
                            ),
                            contentPadding: EdgeInsets.zero,
                            secondary: ExcludeSemantics(
                              child: Icon(
                                prefs.voiceOfflineWifiOnly
                                    ? LucideIcons300.wifi
                                    : LucideIcons300.wifiOff,
                                size: 18,
                                color: tokens.fgSecondary,
                              ),
                            ),
                            title: Text(
                              'Wi-Fi Only Offline Model Download',
                              style: AnywhereTypography.cardPrimary(
                                tokens,
                              ).copyWith(fontSize: 13.5),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: OutlinedButton.icon(
                                  key: const ValueKey<String>(
                                    'voice-prepare-offline-btn',
                                  ),
                                  style: instrumentSecondaryButtonStyle(context),
                                  onPressed: _prepareOfflineVoiceModel,
                                  icon: const Icon(
                                    LucideIcons300.download,
                                    size: 15,
                                  ),
                                  label: const Text('Prepare Offline Model'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              _offlineStatusBadge(tokens),
                            ],
                          ),
                          if (_offlineModelStatus ==
                              OfflineModelStatus.blockedNeedsWifi) ...<Widget>[
                            const SizedBox(height: 10),
                            InstrumentCallout(
                              icon: LucideIcons300.wifiOff,
                              title: 'Wi-Fi required for offline speech model',
                              body:
                                  'Connect to Wi-Fi or turn off the Wi-Fi-only download guard to download the on-device speech pack.',
                              accentColor: tokens.signalNeedsYou,
                            ),
                          ],
                        ],
                      ),
                    ),

                    // ---- WORKTREE & CONFIG BACKUP ----
                    const InstrumentSectionKicker('Worktree & Config Backup'),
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
                                  controller: _worktreeDirCtrl,
                                  style: AnywhereTypography.terminalMono(
                                    color: tokens.fgPrimary,
                                    fontSize: 12.5,
                                  ),
                                  decoration: instrumentInputDecoration(
                                    tokens,
                                    labelText: 'Default Worktree Directory',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                key: const ValueKey<String>(
                                  'settings-worktree-dir-save',
                                ),
                                style: instrumentPrimaryButtonStyle(context),
                                onPressed: () async {
                                  final dir = _worktreeDirCtrl.text.trim();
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
                                key: const ValueKey<String>(
                                  'config-export-btn',
                                ),
                                style: instrumentSecondaryButtonStyle(context),
                                onPressed: _exportConfigJson,
                                icon:
                                    const Icon(LucideIcons300.share, size: 15),
                                label: const Text('Export Config JSON'),
                              ),
                              OutlinedButton.icon(
                                key: const ValueKey<String>(
                                  'config-import-btn',
                                ),
                                style: instrumentSecondaryButtonStyle(context),
                                onPressed: _importConfigJson,
                                icon:
                                    const Icon(LucideIcons300.upload, size: 15),
                                label: const Text('Import Config JSON'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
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
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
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

class _ThemePresetMiniCard extends StatelessWidget {
  const _ThemePresetMiniCard({
    required this.preset,
    required this.previewTokens,
    required this.hostTokens,
    required this.selected,
    required this.isPreviewLight,
    required this.onTap,
  });

  final AnywhereThemePreset preset;
  final AnywhereTokens previewTokens;
  final AnywhereTokens hostTokens;
  final bool selected;
  final bool isPreviewLight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final checkFg = isPreviewLight
        ? previewTokens.bgSurface
        : previewTokens.bgCanvas;
    final shadowTint = isPreviewLight
        ? previewTokens.fgPrimary
        : previewTokens.bgCanvas;

    return Semantics(
      button: true,
      selected: selected,
      label: 'Theme preset ${preset.displayName}',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          boxShadow: <BoxShadow>[
            if (selected)
              BoxShadow(
                color: hostTokens.signalDone.withValues(alpha: 0.20),
                blurRadius: 12,
                offset: const Offset(0, 2),
              )
            else
              BoxShadow(
                color: shadowTint.withValues(alpha: isPreviewLight ? 0.06 : 0.25),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: Material(
          key: ValueKey<String>('theme-swatch-${preset.name}'),
          color: previewTokens.bgSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: selected
                  ? hostTokens.signalDone
                  : previewTokens.borderHairline,
              width: selected ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // Miniature Fluent Obsidian interface preview
                  Container(
                    key: ValueKey<String>('theme-preview-${preset.name}'),
                    height: 58,
                    decoration: BoxDecoration(
                      color: previewTokens.bgCanvas,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: previewTokens.borderHairline),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: <Widget>[
                        // Mini terminal topbar with 3 dots + status bar
                        Container(
                          height: 14,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: previewTokens.bgSurface,
                            border: Border(
                              bottom: BorderSide(
                                color: previewTokens.borderHairline,
                                width: 0.75,
                              ),
                            ),
                          ),
                          child: Row(
                            children: <Widget>[
                              _miniDot(previewTokens.fgMuted),
                              const SizedBox(width: 3),
                              _miniDot(previewTokens.signalNeedsYou),
                              const SizedBox(width: 3),
                              _miniDot(previewTokens.signalPositive),
                              const Spacer(),
                              Container(
                                width: 16,
                                height: 3.5,
                                decoration: BoxDecoration(
                                  color: previewTokens.signalDone.withValues(
                                    alpha: 0.75,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Mini code & status rows
                        Expanded(
                          child: Container(
                            color: previewTokens.bgTerminal,
                            padding: const EdgeInsets.fromLTRB(6, 5, 6, 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Container(
                                          width: 8,
                                          height: 3.5,
                                          decoration: BoxDecoration(
                                            color: previewTokens.signalDone,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          flex: 3,
                                          child: Container(
                                            height: 3.5,
                                            decoration: BoxDecoration(
                                              color: previewTokens.fgPrimary
                                                  .withValues(alpha: 0.78),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        ),
                                        const Spacer(flex: 2),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: <Widget>[
                                        Container(
                                          width: 4.5,
                                          height: 4.5,
                                          decoration: BoxDecoration(
                                            color: previewTokens.signalNeedsYou,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          flex: 4,
                                          child: Container(
                                            height: 3,
                                            decoration: BoxDecoration(
                                              color: previewTokens.fgSecondary
                                                  .withValues(alpha: 0.65),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        ),
                                        const Spacer(),
                                      ],
                                    ),
                                  ],
                                ),
                                // Mini floating Twin-Pill bar
                                Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    width: 58,
                                    height: 9,
                                    padding: const EdgeInsets.all(1.5),
                                    decoration: BoxDecoration(
                                      color: previewTokens.bgGlass,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: previewTokens.borderTopHighlight,
                                        width: 0.75,
                                      ),
                                    ),
                                    child: Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: previewTokens.signalDone
                                                  .withValues(alpha: 0.85),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 2),
                                        Expanded(
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: previewTokens.fgMuted
                                                  .withValues(alpha: 0.35),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Row(
                    children: <Widget>[
                      if (selected) ...<Widget>[
                        InstrumentAccentPill(
                          color: previewTokens.signalDone,
                          width: 3,
                          height: 14,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          preset.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AnywhereTypography.cardPrimary(
                            previewTokens,
                          ).copyWith(fontSize: 13.5),
                        ),
                      ),
                      if (selected)
                        Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            color: previewTokens.signalDone,
                            shape: BoxShape.circle,
                          ),
                          child: ExcludeSemantics(
                            child: Icon(
                              LucideIcons300.check,
                              size: 11,
                              color: checkFg,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 1),
                  Text(
                    preset.subtitle,
                    style: AnywhereTypography.microMeta(
                      previewTokens,
                    ).copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniDot(Color color) {
    return Container(
      width: 3.5,
      height: 3.5,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _GhosttySyntaxDots extends StatelessWidget {
  const _GhosttySyntaxDots({required this.scheme});

  final GhosttyTerminalPalette scheme;

  @override
  Widget build(BuildContext context) {
    final c1 = scheme.ansi16.length > 1 ? scheme.ansi16[1] : scheme.cursor;
    final c2 = scheme.ansi16.length > 2 ? scheme.ansi16[2] : scheme.foreground;
    final c3 = scheme.ansi16.length > 4 ? scheme.ansi16[4] : scheme.cursor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _bar(c1),
        const SizedBox(width: 2),
        _bar(c2),
        const SizedBox(width: 2),
        _bar(c3),
      ],
    );
  }

  Widget _bar(Color color) {
    return Container(
      width: 3.5,
      height: 13,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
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
        color: tokens.bgSurfaceRaised.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(12),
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

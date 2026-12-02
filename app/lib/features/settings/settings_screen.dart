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
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: dTokens.signalDone,
                  foregroundColor: dTokens.bgCanvas,
                ),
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
              ).copyWith(fontSize: 17),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: tokens.borderHairline),
            ),
          ),
          body: SafeArea(
            top: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 48),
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
                  padding: EdgeInsets.fromLTRB(0, 4, 0, 8),
                ),
                GridView.count(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 720 ? 4 : 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.05,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: AnywhereThemePreset.values.map((preset) {
                    final previewTokens = AnywhereTokens.forPreset(preset);
                    final selected = preset == activePreset;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: 'Theme preset ${preset.displayName}',
                      child: Material(
                        key: ValueKey<String>('theme-swatch-${preset.name}'),
                        color: previewTokens.bgSurface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: selected
                                ? tokens.signalDone
                                : previewTokens.borderHairline,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _savePrefs(
                            prefs.copyWith(themePreset: preset.toFfi()),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: previewTokens.bgCanvas,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: previewTokens.borderHairline,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: previewTokens.signalDone,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 14,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: previewTokens.signalNeedsYou,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (selected)
                                      Icon(
                                        LucideIcons300.check,
                                        size: 14,
                                        color: previewTokens.signalDone,
                                      ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      preset.displayName,
                                      style: AnywhereTypography.cardPrimary(
                                        previewTokens,
                                      ).copyWith(fontSize: 13.5),
                                    ),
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
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),

                const InstrumentSectionKicker('Ghostty Terminal Theme'),
                InstrumentCard(
                  padding: const EdgeInsets.all(12),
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
                          return Material(
                            key: ValueKey<String>(
                              'ghostty-scheme-${scheme.id}',
                            ),
                            color: scheme.background,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: BorderSide(
                                color: selected
                                    ? tokens.signalDone
                                    : tokens.borderHairline,
                                width: selected ? 2 : 1,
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
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          color: scheme.cursor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        scheme.name,
                                        style: AnywhereTypography.terminalMono(
                                          color: scheme.foreground,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const ValueKey<String>('ghostty-paste-config-btn'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: tokens.fgPrimary,
                          side: BorderSide(color: tokens.borderHairline),
                        ),
                        onPressed: () =>
                            _openPasteGhosttyDialog(tokens, activePreset),
                        icon: const Icon(LucideIcons300.palette, size: 15),
                        label: const Text('Paste / Import Ghostty Theme Config'),
                      ),
                    ],
                  ),
                ),

                const InstrumentSectionKicker('Typography & Rendering'),
                InstrumentCard(
                  padding: const EdgeInsets.all(12),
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
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Text(
                            'Font Size',
                            style: AnywhereTypography.cardPrimary(
                              tokens,
                            ).copyWith(fontSize: 13.5),
                          ),
                          const Spacer(),
                          Text(
                            '${prefs.fontSize.toStringAsFixed(0)} sp',
                            style: AnywhereTypography.terminalMono(
                              color: tokens.signalDone,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        key: const ValueKey<String>('settings-font-size-slider'),
                        value: prefs.fontSize
                            .clamp(
                              FfiUserPreferencesX.minFontSize,
                              FfiUserPreferencesX.maxFontSize,
                            )
                            .toDouble(),
                        min: FfiUserPreferencesX.minFontSize,
                        max: FfiUserPreferencesX.maxFontSize,
                        divisions: 11,
                        onChanged: (double v) =>
                            _savePrefs(prefs.withClampedFontSize(v.roundToDouble())),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          OutlinedButton.icon(
                            key: const ValueKey<String>('settings-zoom-out'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () => _savePrefs(
                              prefs.withClampedFontSize(prefs.fontSize - 1),
                            ),
                            icon: const Icon(LucideIcons300.zoomOut, size: 15),
                            label: const Text('Zoom Out'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('settings-zoom-reset'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () => _savePrefs(
                              prefs.withClampedFontSize(
                                FfiUserPreferencesX.defaultFontSize,
                              ),
                            ),
                            icon: const Icon(LucideIcons300.rotateCcw, size: 15),
                            label: const Text('Reset'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('settings-zoom-in'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () => _savePrefs(
                              prefs.withClampedFontSize(prefs.fontSize + 1),
                            ),
                            icon: const Icon(LucideIcons300.zoomIn, size: 15),
                            label: const Text('Zoom In'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        key: const ValueKey<String>('settings-ligatures-toggle'),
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
                        key: const ValueKey<String>('settings-contrast-slider'),
                        value: contrastValue.clamp(1.0, 7.0),
                        min: 1.0,
                        max: 7.0,
                        divisions: 12,
                        onChanged: (double v) {
                          setState(() => _contrastValueOverride = v);
                          _savePrefs(prefs.copyWith(highContrast: v >= 4.5));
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
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SwitchListTile(
                        key: const ValueKey<String>('alert-sound-enabled'),
                        value: prefs.alertSoundEnabled,
                        onChanged: (bool v) =>
                            _savePrefs(prefs.copyWith(alertSoundEnabled: v)),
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
                            key: const ValueKey<String>('alert-preview-blocked'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: tokens.signalNeedsYou,
                              side: BorderSide(
                                color: tokens.signalNeedsYou
                                    .withValues(alpha: 0.45),
                              ),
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
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              foregroundColor: tokens.signalDone,
                              side: BorderSide(
                                color:
                                    tokens.signalDone.withValues(alpha: 0.45),
                              ),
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
                  padding: const EdgeInsets.all(12),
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
                              onPressed: () => _openMacroEditor(editIndex: i),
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
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: tokens.signalDone,
                              foregroundColor: tokens.bgCanvas,
                            ),
                            onPressed: () => _openMacroEditor(),
                            icon: const Icon(LucideIcons300.plus, size: 15),
                            label: const Text('Add Macro'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('keybar-reset-defaults'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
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
                ),

                // ---- VOICE ----
                const InstrumentSectionKicker('Voice Dictation'),
                InstrumentCard(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SegmentedButton<FfiVoiceEngine>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<FfiVoiceEngine>>[
                          ButtonSegment<FfiVoiceEngine>(
                            value: FfiVoiceEngine.system,
                            icon: Icon(LucideIcons300.mic, size: 14),
                            label: Text('System'),
                          ),
                          ButtonSegment<FfiVoiceEngine>(
                            value: FfiVoiceEngine.offlineWhisper,
                            icon: Icon(LucideIcons300.cpu, size: 14),
                            label: Text('Offline'),
                          ),
                          ButtonSegment<FfiVoiceEngine>(
                            value: FfiVoiceEngine.disabled,
                            icon: Icon(LucideIcons300.ban, size: 14),
                            label: Text('Off'),
                          ),
                        ],
                        selected: <FfiVoiceEngine>{prefs.voiceEngine},
                        onSelectionChanged: (Set<FfiVoiceEngine> next) =>
                            _savePrefs(prefs.copyWith(voiceEngine: next.first)),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        key: const ValueKey<String>('voice-wifi-only-toggle'),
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
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(48, 48),
                              ),
                              onPressed: _prepareOfflineVoiceModel,
                              icon: const Icon(LucideIcons300.download, size: 15),
                              label: const Text('Prepare Offline Model'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _offlineStatusBadge(tokens),
                        ],
                      ),
                      if (_offlineModelStatus ==
                          OfflineModelStatus.blockedNeedsWifi) ...<Widget>[
                        const SizedBox(height: 8),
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
                  padding: const EdgeInsets.all(12),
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
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(48, 48),
                              backgroundColor: tokens.signalDone,
                              foregroundColor: tokens.bgCanvas,
                            ),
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
                            key: const ValueKey<String>('config-export-btn'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: _exportConfigJson,
                            icon: const Icon(LucideIcons300.share, size: 15),
                            label: const Text('Export Config JSON'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey<String>('config-import-btn'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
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
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: dTokens.signalDone,
            foregroundColor: dTokens.bgCanvas,
          ),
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
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: dTokens.signalDone,
            foregroundColor: dTokens.bgCanvas,
          ),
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
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            backgroundColor: dTokens.signalDone,
            foregroundColor: dTokens.bgCanvas,
          ),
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

import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../l10n/l10n.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

const List<String> _kFontFamilies = <String>[
  'JetBrains Mono',
  'Fira Code',
  'IBM Plex Mono',
  'Roboto Mono',
];

FfiUserPreferences _prefsOf(AnywhereController controller) =>
    controller.snapshot?.preferences ?? defaultUserPreferences();

/// Opens the Appearance theme-preset picker bottom sheet.
Future<void> showAppearancePickerSheet({
  required BuildContext context,
  required AnywhereController controller,
}) {
  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final prefs = _prefsOf(controller);
          final activePreference = prefs.themePreset;

          return HerdrSheetFrame(
            title: ctx.l10n.settingsAppearance,
            maxHeightFactor: 0.65,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
              child: HerdrGroupCard.list(
                dividerIndent: 58,
                children: FfiThemePreset.values.map((preset) {
                  final swatchTokens = AnywhereTokens.forPreset(
                    preset == FfiThemePreset.paper
                        ? AnywhereThemePreset.paper
                        : AnywhereThemePreset.graphite,
                  );
                  final selected = preset == activePreference;
                  return HerdrSettingsRow(
                    key: ValueKey<String>('theme-option-${preset.name}'),
                    leading: _ThemeSwatchSquare(
                      tokens: swatchTokens,
                      splitTokens: preset == FfiThemePreset.system
                          ? AnywhereTokens.paper
                          : null,
                    ),
                    label: themePreferenceLabel(ctx.l10n, preset),
                    trailing: selected
                        ? Icon(
                            LucideIcons300.check,
                            size: 18,
                            color: tokens.fgPrimary,
                          )
                        : const SizedBox(width: 18),
                    onTap: () async {
                      await controller.updateAppearance(preset: preset);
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

/// Language choices: stored code and the name shown in its own language.
const List<String> kLanguageCodes = <String>['', 'en', 'zh'];

String languageLabel(BuildContext context, String code) => switch (code) {
  'en' => context.l10n.languageEnglish,
  'zh' => context.l10n.languageChinese,
  _ => context.l10n.languageSystem,
};

/// Opens the UI language picker (System / English / 简体中文).
Future<void> showLanguagePickerSheet({
  required BuildContext context,
  required AnywhereController controller,
}) {
  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final current = _prefsOf(controller).locale;
          return HerdrSheetFrame(
            title: ctx.l10n.settingsLanguage,
            maxHeightFactor: 0.6,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
              child: HerdrGroupCard.list(
                children: <Widget>[
                  for (final code in kLanguageCodes)
                    HerdrSettingsRow(
                      key: ValueKey<String>(
                        'language-option-${code.isEmpty ? 'system' : code}',
                      ),
                      label: languageLabel(ctx, code),
                      trailing: code == current
                          ? Icon(
                              LucideIcons300.check,
                              size: 18,
                              color: tokens.fgPrimary,
                            )
                          : const SizedBox(width: 18),
                      onTap: () async {
                        await controller.updateLocale(code);
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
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

/// Opens the Ghostty terminal palette picker and custom config import sheet.
Future<void> showTerminalThemeSheet({
  required BuildContext context,
  required AnywhereController controller,
  required ValueChanged<String> onFeedback,
}) {
  Future<void> openPasteGhosttyDialog(
    BuildContext hostCtx,
    AnywhereThemePreset preset,
  ) async {
    final prefs = _prefsOf(controller);
    final appliedMessage = hostCtx.l10n.appearanceGhosttyApplied;
    final applied = await showDialog<String>(
      context: hostCtx,
      builder: (BuildContext dialogContext) => _GhosttyConfigDialog(
        controller: controller,
        preset: preset,
        initialConfig:
            prefs.ghosttyScheme.contains('=') ? prefs.ghosttyScheme : '',
      ),
    );
    if (applied != null) {
      await controller.updateAppearance(ghosttyScheme: applied);
      onFeedback(appliedMessage);
    }
  }

  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final prefs = _prefsOf(controller);
          final activePreset = AnywhereThemePresetMapping.of(ctx);
          final schemes = <GhosttyTerminalPalette>[
            GhosttyTerminalPalette.forThemeTokens(tokens, activePreset),
            ...GhosttyTerminalPalette.builtInSchemes,
          ];
          final current = prefs.ghosttyScheme.trim().toLowerCase();

          return HerdrSheetFrame(
            title: ctx.l10n.settingsTerminalTheme,
            maxHeightFactor: 0.8,
            child: ListView(
              shrinkWrap: true,
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 20),
              children: <Widget>[
                HerdrGroupCard.list(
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
                              color: tokens.fgPrimary,
                            )
                          : const SizedBox(width: 18),
                      onTap: () async {
                        await controller.updateAppearance(
                          ghosttyScheme: scheme.id,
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
                  onPressed: () => openPasteGhosttyDialog(ctx, activePreset),
                  icon: const Icon(LucideIcons300.palette, size: 16),
                  label: Text(ctx.l10n.appearancePasteGhosttyButton),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

/// Opens the Terminal font, ligatures, contrast boost, and scroll speed sheet.
Future<void> showFontSettingsSheet({
  required BuildContext context,
  required AnywhereController controller,
  required Future<void> Function(FfiUserPreferences next) onSavePrefs,
}) {
  return showHerdrSheet<void>(
    context: context,
    builder: (BuildContext sheetContext) {
      return ValueListenableBuilder<FfiAppSnapshot?>(
        valueListenable: controller.snapshotListenable,
        builder: (BuildContext ctx, _, _) {
          final tokens = AnywhereTokens.of(ctx);
          final gutter = instrumentGutter(ctx);
          final prefs = _prefsOf(controller);
          final fontChoices = <String>{
            ..._kFontFamilies,
            if (prefs.fontFamily.trim().isNotEmpty) prefs.fontFamily.trim(),
          }.toList(growable: false);

          final sliderTheme = SliderTheme.of(ctx).copyWith(
            activeTrackColor: tokens.fgPrimary,
            inactiveTrackColor: tokens.bgSurfaceRaised,
            thumbColor: tokens.fgPrimary,
            overlayColor: tokens.fgPrimary.withValues(alpha: 0.16),
            trackHeight: 3.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          );

          return HerdrSheetFrame(
            title: ctx.l10n.settingsFont,
            maxHeightFactor: 0.85,
            child: SliderTheme(
              data: sliderTheme,
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 24),
                children: <Widget>[
                  HerdrGroupCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          icon: Icon(
                            LucideIcons300.chevronDown,
                            size: 18,
                            color: tokens.fgMuted,
                          ),
                          key: const ValueKey<String>('settings-font-family'),
                          initialValue: fontChoices.contains(prefs.fontFamily)
                              ? prefs.fontFamily
                              : fontChoices.first,
                          dropdownColor: tokens.bgSurfaceRaised,
                          decoration: instrumentInputDecoration(
                            tokens,
                            labelText: ctx.l10n.appearanceFontFamily,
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
                              onSavePrefs(prefs.copyWith(fontFamily: v));
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: <Widget>[
                            Text(
                              ctx.l10n.appearanceFontSize,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            InstrumentBadge(
                              label: '${prefs.fontSize.toStringAsFixed(0)} sp',
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurfaceHover,
                            ),
                          ],
                        ),
                        Slider(
                          key: const ValueKey<String>(
                            'settings-font-size-slider',
                          ),
                          value: prefs.fontSize
                              .clamp(
                                kMinTerminalFontSize,
                                kMaxTerminalFontSize,
                              )
                              .toDouble(),
                          min: kMinTerminalFontSize,
                          max: kMaxTerminalFontSize,
                          divisions: 11,
                          onChanged: (double v) => onSavePrefs(
                            prefs.withClampedFontSize(v.roundToDouble()),
                          ),
                        ),
                        const SizedBox(height: 6),
                        _FontSizeStepperBar(
                          onZoomOut: () => onSavePrefs(
                            prefs.withClampedFontSize(prefs.fontSize - 1),
                          ),
                          onReset: () => onSavePrefs(
                            prefs.withClampedFontSize(kDefaultTerminalFontSize),
                          ),
                          onZoomIn: () => onSavePrefs(
                            prefs.withClampedFontSize(prefs.fontSize + 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  HerdrGroupCard.list(
                    dividerIndent: 14,
                    children: <Widget>[
                      HerdrSettingsRow(
                        label: ctx.l10n.appearanceLigatures,
                        trailing: Switch(
                          key: const ValueKey<String>(
                            'settings-ligatures-toggle',
                          ),
                          value: prefs.ligatures,
                          onChanged: (bool v) =>
                              onSavePrefs(prefs.copyWith(ligatures: v)),
                        ),
                      ),
                      HerdrSettingsRow(
                        label: ctx.l10n.appearanceContrastBoost,
                        subtitle: ctx.l10n.appearanceContrastBoostHint,
                        trailing: Switch(
                          key: const ValueKey<String>(
                            'settings-contrast-toggle',
                          ),
                          value: prefs.highContrast,
                          onChanged: (bool v) =>
                              onSavePrefs(prefs.copyWith(highContrast: v)),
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
                                  ctx.l10n.appearanceScrollSpeed,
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
                              onChanged: (double v) => onSavePrefs(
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

class _ThemeSwatchSquare extends StatelessWidget {
  const _ThemeSwatchSquare({required this.tokens, this.splitTokens});

  final AnywhereTokens tokens;

  /// When set, the right half shows this palette (the System option).
  final AnywhereTokens? splitTokens;

  @override
  Widget build(BuildContext context) {
    final hostTokens = AnywhereTokens.of(context);
    final split = splitTokens;
    return ExcludeSemantics(
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: split == null ? tokens.bgCanvas : null,
          gradient: split == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  stops: const <double>[0.5, 0.5],
                  colors: <Color>[tokens.bgCanvas, split.bgCanvas],
                ),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: hostTokens.borderTopHighlight,
            width: 1,
          ),
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: (split ?? tokens).borderTopHighlight,
              width: 0.75,
            ),
          ),
          alignment: Alignment.bottomRight,
          padding: const EdgeInsets.all(3),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: (split ?? tokens).fgPrimary,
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
      backgroundColor: dTokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: instrumentDialogShape(dTokens),
      title: Text(
        context.l10n.appearanceGhosttyDialogTitle,
        style: AnywhereTypography.title(dTokens),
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
                    context.l10n.appearanceGhosttyPreview,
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
              label: Text(context.l10n.appearanceImportThemeFile),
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
                labelText: context.l10n.appearanceGhosttyLines,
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
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey<String>('ghostty-config-apply'),
          style: instrumentPrimaryButtonStyle(context),
          onPressed: () {
            final raw = _configCtrl.text.trim();
            if (raw.isEmpty) return;
            Navigator.of(context).pop(raw);
          },
          child: Text(context.l10n.appearanceApplyTheme),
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
              label: context.l10n.appearanceZoomOut,
              tokens: tokens,
              onTap: onZoomOut,
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: tokens.borderHairline),
          Expanded(
            child: _stepperSegment(
              key: const ValueKey<String>('settings-zoom-reset'),
              icon: LucideIcons300.rotateCcw,
              label: context.l10n.appearanceZoomReset,
              tokens: tokens,
              onTap: onReset,
            ),
          ),
          VerticalDivider(width: 1, thickness: 1, color: tokens.borderHairline),
          Expanded(
            child: _stepperSegment(
              key: const ValueKey<String>('settings-zoom-in'),
              icon: LucideIcons300.zoomIn,
              label: context.l10n.appearanceZoomIn,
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

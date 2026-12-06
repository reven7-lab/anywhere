import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../bridge/types.dart';
import '../l10n/app_localizations.dart';
import '../ui/motion.dart';

/// The two UI palettes. The stored preference may also be
/// [FfiThemePreset.system], which picks one from the device brightness.
enum AnywhereThemePreset { graphite, paper }

extension AnywhereThemePresetMapping on AnywhereThemePreset {
  static AnywhereThemePreset fromFfi(
    FfiThemePreset preset, {
    Brightness? platformBrightness,
  }) {
    return switch (preset) {
      FfiThemePreset.graphite => AnywhereThemePreset.graphite,
      FfiThemePreset.paper => AnywhereThemePreset.paper,
      FfiThemePreset.system =>
        (platformBrightness ??
                    WidgetsBinding.instance.platformDispatcher
                        .platformBrightness) ==
                Brightness.light
            ? AnywhereThemePreset.paper
            : AnywhereThemePreset.graphite,
    };
  }

  /// The palette the surrounding theme was built from.
  static AnywhereThemePreset of(BuildContext context) =>
      AnywhereTokens.of(context).isLight
          ? AnywhereThemePreset.paper
          : AnywhereThemePreset.graphite;

  FfiThemePreset toFfi() {
    return switch (this) {
      AnywhereThemePreset.graphite => FfiThemePreset.graphite,
      AnywhereThemePreset.paper => FfiThemePreset.paper,
    };
  }

  String get displayName {
    return switch (this) {
      AnywhereThemePreset.graphite => 'Dark',
      AnywhereThemePreset.paper => 'Light',
    };
  }
}

/// User-facing name of a stored theme preference.
String themePreferenceLabel(AppLocalizations l10n, FfiThemePreset preset) =>
    switch (preset) {
      FfiThemePreset.system => l10n.themeSystem,
      FfiThemePreset.graphite => l10n.themeDark,
      FfiThemePreset.paper => l10n.themeLight,
    };

/// Maps the stored theme preference onto [ThemeMode].
ThemeMode themeModeFor(FfiThemePreset preset) => switch (preset) {
  FfiThemePreset.system => ThemeMode.system,
  FfiThemePreset.graphite => ThemeMode.dark,
  FfiThemePreset.paper => ThemeMode.light,
};

@immutable
class AnywhereTokens extends ThemeExtension<AnywhereTokens> {
  const AnywhereTokens({
    required this.bgCanvas,
    required this.bgSidebar,
    required this.bgSurface,
    required this.bgSurfaceRaised,
    required this.bgSurfaceHover,
    required this.bgTerminal,
    required this.navIndicator,
    required this.borderHairline,
    required this.borderTopHighlight,
    required this.fgPrimary,
    required this.fgSecondary,
    required this.fgMuted,
    required this.signalNeedsYou,
    required this.signalNeedsYouBg,
    required this.signalDone,
    required this.accentButton,
    required this.signalWorking,
    required this.signalPositive,
    required this.signalDanger,
    required this.badgeFill,
    required this.badgeForeground,
    required this.onAccent,
  });

  final Color bgCanvas;
  final Color bgSidebar;
  final Color bgSurface;
  final Color bgSurfaceRaised;
  final Color bgSurfaceHover;
  final Color bgTerminal;
  final Color navIndicator;
  final Color borderHairline;
  final Color borderTopHighlight;
  final Color fgPrimary;
  final Color fgSecondary;
  final Color fgMuted;
  final Color signalNeedsYou;
  final Color signalNeedsYouBg;
  final Color signalDone;
  final Color accentButton;
  final Color signalWorking;
  final Color signalPositive;
  final Color signalDanger;
  final Color badgeFill;
  final Color badgeForeground;

  /// Text and icons drawn on [accentButton].
  final Color onAccent;

  bool get isLight => bgCanvas.computeLuminance() > 0.5;

  /// Flat fill kept as a gradient for callers that paint with `gradient:`.
  LinearGradient surfaceGradient({Color? base}) {
    final fill = base ?? bgSurface;
    return LinearGradient(colors: <Color>[fill, fill]);
  }

  LinearGradient urgentSurfaceGradient() =>
      LinearGradient(colors: <Color>[bgSurface, bgSurface]);

  LinearGradient primaryButtonGradient({Color? accent}) {
    final base = accent ?? accentButton;
    return LinearGradient(colors: <Color>[base, base]);
  }

  /// Calibrated anodized enamel Space monogram hues.
  static const List<Color> spaceMonogramPalette = <Color>[
    Color(0xFF2BB5A0), // teal
    Color(0xFFE0894A), // amber
    Color(0xFF6E8BF5), // indigo
    Color(0xFF9A93A8), // slate
    Color(0xFF6FAF5F), // moss
    Color(0xFFE06C8C), // rose
  ];

  static Color resolveSpaceColor(FfiSpaceColor color) {
    return switch (color.preset) {
      FfiSpaceColorPreset.teal => spaceMonogramPalette[0],
      FfiSpaceColorPreset.amber => spaceMonogramPalette[1],
      FfiSpaceColorPreset.indigo => spaceMonogramPalette[2],
      FfiSpaceColorPreset.slate => spaceMonogramPalette[3],
      FfiSpaceColorPreset.moss => spaceMonogramPalette[4],
      FfiSpaceColorPreset.rose => spaceMonogramPalette[5],
      FfiSpaceColorPreset.custom =>
        parseHexColor(color.customHex) ?? spaceMonogramPalette[2],
    };
  }

  static Color? parseHexColor(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.trim().replaceFirst('#', '');
    if (cleaned.length == 6) {
      final value = int.tryParse('FF$cleaned', radix: 16);
      return value == null ? null : Color(value);
    }
    if (cleaned.length == 8) {
      final value = int.tryParse(cleaned, radix: 16);
      return value == null ? null : Color(value);
    }
    return null;
  }

  /// Dark: warm ink, colour reserved for agent status.
  static const AnywhereTokens graphite = AnywhereTokens(
    bgCanvas: Color(0xFF0B0B0A),
    bgSidebar: Color(0xFF1C1C19),
    bgSurface: Color(0xFF151513),
    bgSurfaceRaised: Color(0xFF1C1C19),
    bgSurfaceHover: Color(0xFF262622),
    bgTerminal: Color(0xFF0B0B0A),
    navIndicator: Color(0xFF262622),
    borderHairline: Color(0xFF262620),
    borderTopHighlight: Color(0xFF34342D),
    fgPrimary: Color(0xFFEDEDE8),
    fgSecondary: Color(0xFFA3A39A),
    fgMuted: Color(0xFF8A8A81),
    signalNeedsYou: Color(0xFFF5A524),
    signalNeedsYouBg: Color(0xFF2A1F0C),
    signalDone: Color(0xFF3DD68C),
    accentButton: Color(0xFFEDEDE8),
    signalWorking: Color(0xFF6CB6FF),
    signalPositive: Color(0xFF3DD68C),
    signalDanger: Color(0xFFFF6B5E),
    badgeFill: Color(0xFFF5A524),
    badgeForeground: Color(0xFF1A1206),
    onAccent: Color(0xFF0B0B0A),
  );

  /// Light: warm paper with the same single-ink hierarchy.
  static const AnywhereTokens paper = AnywhereTokens(
    bgCanvas: Color(0xFFF7F6F2),
    bgSidebar: Color(0xFFFFFFFF),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceRaised: Color(0xFFFFFFFF),
    bgSurfaceHover: Color(0xFFECEAE4),
    bgTerminal: Color(0xFFFBFAF7),
    navIndicator: Color(0xFFECEAE4),
    borderHairline: Color(0xFFE3E1DA),
    borderTopHighlight: Color(0xFFD2D0C7),
    fgPrimary: Color(0xFF1A1A18),
    fgSecondary: Color(0xFF55544E),
    fgMuted: Color(0xFF6C6B64),
    signalNeedsYou: Color(0xFF9A5800),
    signalNeedsYouBg: Color(0xFFFCEFD9),
    signalDone: Color(0xFF1B8752),
    accentButton: Color(0xFF1A1A18),
    signalWorking: Color(0xFF2563C9),
    signalPositive: Color(0xFF1B8752),
    signalDanger: Color(0xFFC93A2E),
    badgeFill: Color(0xFF9A5800),
    badgeForeground: Color(0xFFFFFFFF),
    onAccent: Color(0xFFF7F6F2),
  );

  static AnywhereTokens forPreset(AnywhereThemePreset preset) {
    return switch (preset) {
      AnywhereThemePreset.graphite => graphite,
      AnywhereThemePreset.paper => paper,
    };
  }

  static AnywhereTokens of(BuildContext context) {
    return Theme.of(context).extension<AnywhereTokens>() ?? graphite;
  }

  Color colorForMachineState(FfiMachineConnectionState state) {
    return switch (state) {
      FfiMachineConnectionState.connected => signalPositive,
      FfiMachineConnectionState.degraded ||
      FfiMachineConnectionState.authPaused ||
      FfiMachineConnectionState.verifyingHostKey =>
        signalNeedsYou,
      FfiMachineConnectionState.connectingJump ||
      FfiMachineConnectionState.connectingTarget ||
      FfiMachineConnectionState.authenticating ||
      FfiMachineConnectionState.handshaking =>
        signalWorking,
      FfiMachineConnectionState.disconnected ||
      FfiMachineConnectionState.suspended =>
        fgMuted,
    };
  }

  @override
  AnywhereTokens copyWith({
    Color? bgCanvas,
    Color? bgSidebar,
    Color? bgSurface,
    Color? bgSurfaceRaised,
    Color? bgSurfaceHover,
    Color? bgTerminal,
    Color? navIndicator,
    Color? borderHairline,
    Color? borderTopHighlight,
    Color? fgPrimary,
    Color? fgSecondary,
    Color? fgMuted,
    Color? signalNeedsYou,
    Color? signalNeedsYouBg,
    Color? signalDone,
    Color? accentButton,
    Color? signalWorking,
    Color? signalPositive,
    Color? signalDanger,
    Color? badgeFill,
    Color? badgeForeground,
    Color? onAccent,
  }) {
    return AnywhereTokens(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgSidebar: bgSidebar ?? this.bgSidebar,
      bgSurface: bgSurface ?? this.bgSurface,
      bgSurfaceRaised: bgSurfaceRaised ?? this.bgSurfaceRaised,
      bgSurfaceHover: bgSurfaceHover ?? this.bgSurfaceHover,
      bgTerminal: bgTerminal ?? this.bgTerminal,
      navIndicator: navIndicator ?? this.navIndicator,
      borderHairline: borderHairline ?? this.borderHairline,
      borderTopHighlight: borderTopHighlight ?? this.borderTopHighlight,
      fgPrimary: fgPrimary ?? this.fgPrimary,
      fgSecondary: fgSecondary ?? this.fgSecondary,
      fgMuted: fgMuted ?? this.fgMuted,
      signalNeedsYou: signalNeedsYou ?? this.signalNeedsYou,
      signalNeedsYouBg: signalNeedsYouBg ?? this.signalNeedsYouBg,
      signalDone: signalDone ?? this.signalDone,
      accentButton: accentButton ?? this.accentButton,
      signalWorking: signalWorking ?? this.signalWorking,
      signalPositive: signalPositive ?? this.signalPositive,
      signalDanger: signalDanger ?? this.signalDanger,
      badgeFill: badgeFill ?? this.badgeFill,
      badgeForeground: badgeForeground ?? this.badgeForeground,
      onAccent: onAccent ?? this.onAccent,
    );
  }

  @override
  AnywhereTokens lerp(ThemeExtension<AnywhereTokens>? other, double t) {
    if (other is! AnywhereTokens) return this;
    return AnywhereTokens(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      bgSidebar: Color.lerp(bgSidebar, other.bgSidebar, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      bgSurfaceRaised: Color.lerp(bgSurfaceRaised, other.bgSurfaceRaised, t)!,
      bgSurfaceHover: Color.lerp(bgSurfaceHover, other.bgSurfaceHover, t)!,
      bgTerminal: Color.lerp(bgTerminal, other.bgTerminal, t)!,
      navIndicator: Color.lerp(navIndicator, other.navIndicator, t)!,
      borderHairline: Color.lerp(borderHairline, other.borderHairline, t)!,
      borderTopHighlight: Color.lerp(
        borderTopHighlight,
        other.borderTopHighlight,
        t,
      )!,
      fgPrimary: Color.lerp(fgPrimary, other.fgPrimary, t)!,
      fgSecondary: Color.lerp(fgSecondary, other.fgSecondary, t)!,
      fgMuted: Color.lerp(fgMuted, other.fgMuted, t)!,
      signalNeedsYou: Color.lerp(signalNeedsYou, other.signalNeedsYou, t)!,
      signalNeedsYouBg: Color.lerp(
        signalNeedsYouBg,
        other.signalNeedsYouBg,
        t,
      )!,
      signalDone: Color.lerp(signalDone, other.signalDone, t)!,
      accentButton: Color.lerp(accentButton, other.accentButton, t)!,
      signalWorking: Color.lerp(signalWorking, other.signalWorking, t)!,
      signalPositive: Color.lerp(signalPositive, other.signalPositive, t)!,
      signalDanger: Color.lerp(signalDanger, other.signalDanger, t)!,
      badgeFill: Color.lerp(badgeFill, other.badgeFill, t)!,
      badgeForeground: Color.lerp(badgeForeground, other.badgeForeground, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

/// Curated Ghostty-compatible terminal color scheme (plus Ghostty config text parser).
@immutable
class GhosttyTerminalPalette {
  const GhosttyTerminalPalette({
    required this.id,
    required this.name,
    required this.background,
    required this.foreground,
    required this.cursor,
    required this.selectionBackground,
    required this.ansi16,
  });

  final String id;
  final String name;
  final Color background;
  final Color foreground;
  final Color cursor;
  final Color selectionBackground;
  final List<Color> ansi16;

  /// High-contrast Obsidian Ghostty ANSI16 tuned for dark terminal legibility.
  static const List<Color> _defaultDarkAnsi16 = <Color>[
    Color(0xFF1A202E),
    Color(0xFFF37587),
    Color(0xFF56DC9C),
    Color(0xFFF4C56A),
    Color(0xFF7AA7FF),
    Color(0xFFC494FA),
    Color(0xFF5CD1E6),
    Color(0xFFB7C2D6),
    Color(0xFF5B667D),
    Color(0xFFFF8898),
    Color(0xFF72E8B0),
    Color(0xFFFFD37E),
    Color(0xFF94B9FF),
    Color(0xFFD4ACFF),
    Color(0xFF7CE0F2),
    Color(0xFFF5F7FC),
  ];

  static const List<Color> _defaultLightAnsi16 = <Color>[
    Color(0xFF242B38),
    Color(0xFFC83232),
    Color(0xFF1D8047),
    Color(0xFF9A4D00),
    Color(0xFF2D5FD9),
    Color(0xFF7C3AED),
    Color(0xFF0E7490),
    Color(0xFF5C6578),
    Color(0xFF4B5366),
    Color(0xFFD92638),
    Color(0xFF229454),
    Color(0xFFB45309),
    Color(0xFF2563EB),
    Color(0xFF8B5CF6),
    Color(0xFF0891B2),
    Color(0xFF12151D),
  ];

  static GhosttyTerminalPalette forThemeTokens(
    AnywhereTokens tokens,
    AnywhereThemePreset preset,
  ) {
    final isLight = preset == AnywhereThemePreset.paper;
    return GhosttyTerminalPalette(
      id: 'default',
      name: 'Ghostty Default',
      background: tokens.bgTerminal,
      foreground: isLight ? const Color(0xFF1F1F1C) : const Color(0xFFE6E6E0),
      cursor: tokens.fgPrimary,
      selectionBackground: tokens.signalWorking.withValues(alpha: 0.28),
      ansi16: isLight ? _defaultLightAnsi16 : _defaultDarkAnsi16,
    );
  }

  static final List<GhosttyTerminalPalette> builtInSchemes =
      <GhosttyTerminalPalette>[
        const GhosttyTerminalPalette(
          id: 'tokyo-night',
          name: 'Tokyo Night',
          background: Color(0xFF1A1B26),
          foreground: Color(0xFFC0CAF5),
          cursor: Color(0xFFC0CAF5),
          selectionBackground: Color(0xFF33467C),
          ansi16: <Color>[
            Color(0xFF15161E),
            Color(0xFFF7768E),
            Color(0xFF9ECE6A),
            Color(0xFFE0AF68),
            Color(0xFF7AA2F7),
            Color(0xFFBB9AF7),
            Color(0xFF7DCFFF),
            Color(0xFFA9B1D6),
            Color(0xFF414868),
            Color(0xFFF7768E),
            Color(0xFF9ECE6A),
            Color(0xFFE0AF68),
            Color(0xFF7AA2F7),
            Color(0xFFBB9AF7),
            Color(0xFF7DCFFF),
            Color(0xFFC0CAF5),
          ],
        ),
        const GhosttyTerminalPalette(
          id: 'catppuccin-mocha',
          name: 'Catppuccin Mocha',
          background: Color(0xFF1E1E2E),
          foreground: Color(0xFFCDD6F4),
          cursor: Color(0xFFF5E0DC),
          selectionBackground: Color(0xFF45475A),
          ansi16: <Color>[
            Color(0xFF45475A),
            Color(0xFFF38BA8),
            Color(0xFFA6E3A1),
            Color(0xFFF9E2AF),
            Color(0xFF89B4FA),
            Color(0xFFF5C2E7),
            Color(0xFF94E2D5),
            Color(0xFFBAC2DE),
            Color(0xFF585B70),
            Color(0xFFF38BA8),
            Color(0xFFA6E3A1),
            Color(0xFFF9E2AF),
            Color(0xFF89B4FA),
            Color(0xFFF5C2E7),
            Color(0xFF94E2D5),
            Color(0xFFA6ADC8),
          ],
        ),
        const GhosttyTerminalPalette(
          id: 'gruvbox-dark',
          name: 'Gruvbox Dark',
          background: Color(0xFF1D2021),
          foreground: Color(0xFFEBDBB2),
          cursor: Color(0xFFFE8019),
          selectionBackground: Color(0xFF504945),
          ansi16: <Color>[
            Color(0xFF282828),
            Color(0xFFCC241D),
            Color(0xFF98971A),
            Color(0xFFD79921),
            Color(0xFF458588),
            Color(0xFFB16286),
            Color(0xFF689D6A),
            Color(0xFFA89984),
            Color(0xFF928374),
            Color(0xFFFB4934),
            Color(0xFFB8BB26),
            Color(0xFFFABD2F),
            Color(0xFF83A598),
            Color(0xFFD3869B),
            Color(0xFF8EC07C),
            Color(0xFFEBDBB2),
          ],
        ),
        const GhosttyTerminalPalette(
          id: 'solarized-light',
          name: 'Solarized Light',
          background: Color(0xFFFDF6E3),
          foreground: Color(0xFF586E75),
          cursor: Color(0xFF268BD2),
          selectionBackground: Color(0xFFEEE8D5),
          ansi16: _defaultLightAnsi16,
        ),
      ];

  static GhosttyTerminalPalette resolve({
    required String? schemeIdOrConfig,
    required AnywhereTokens tokens,
    required AnywhereThemePreset preset,
  }) {
    if (schemeIdOrConfig == null ||
        schemeIdOrConfig.trim().isEmpty ||
        schemeIdOrConfig.trim().toLowerCase() == 'default') {
      return forThemeTokens(tokens, preset);
    }
    final trimmed = schemeIdOrConfig.trim();
    for (final scheme in builtInSchemes) {
      if (scheme.id == trimmed || scheme.name == trimmed) {
        return scheme;
      }
    }
    if (trimmed.contains('=')) {
      return parseGhosttyConfig(
        trimmed,
        fallback: forThemeTokens(tokens, preset),
      );
    }
    return forThemeTokens(tokens, preset);
  }

  /// Parses Ghostty theme file lines (`background = #...`, `foreground = #...`,
  /// `cursor-color = #...`, `selection-background = #...`, `palette = N=#...`).
  static GhosttyTerminalPalette parseGhosttyConfig(
    String config, {
    required GhosttyTerminalPalette fallback,
  }) {
    var bg = fallback.background;
    var fg = fallback.foreground;
    var cur = fallback.cursor;
    var sel = fallback.selectionBackground;
    final ansi = List<Color>.from(fallback.ansi16);
    for (final rawLine in config.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      final key = line.substring(0, eq).trim();
      final val = line.substring(eq + 1).trim();
      if (key == 'background') {
        bg = AnywhereTokens.parseHexColor(val) ?? bg;
      } else if (key == 'foreground') {
        fg = AnywhereTokens.parseHexColor(val) ?? fg;
      } else if (key == 'cursor-color') {
        cur = AnywhereTokens.parseHexColor(val) ?? cur;
      } else if (key == 'selection-background') {
        sel = AnywhereTokens.parseHexColor(val) ?? sel;
      } else if (key == 'palette') {
        final pEq = val.indexOf('=');
        if (pEq > 0) {
          final idx = int.tryParse(val.substring(0, pEq).trim());
          final color = AnywhereTokens.parseHexColor(
            val.substring(pEq + 1).trim(),
          );
          if (idx != null && idx >= 0 && idx < 16 && color != null) {
            ansi[idx] = color;
          }
        }
      }
    }
    return GhosttyTerminalPalette(
      id: 'custom-ghostty',
      name: 'Custom Ghostty',
      background: bg,
      foreground: fg,
      cursor: cur,
      selectionBackground: sel,
      ansi16: ansi,
    );
  }

  static FfiRgb _colorToRgb(Color color) {
    final argb = color.toARGB32();
    return FfiRgb(
      r: (argb >> 16) & 0xFF,
      g: (argb >> 8) & 0xFF,
      b: argb & 0xFF,
    );
  }

  static const List<int> _xtermCubeLevels = <int>[0, 95, 135, 175, 215, 255];

  /// Converts this palette into a complete 256-color [FfiTerminalTheme]
  /// (ANSI 0–15 from this scheme, 16–231 standard 6×6×6 cube, 232–255 grayscale).
  FfiTerminalTheme toFfiTerminalTheme() {
    final palette256 = List<FfiRgb>.generate(256, (int index) {
      if (index < 16) {
        return _colorToRgb(
          index < ansi16.length ? ansi16[index] : foreground,
        );
      }
      if (index < 232) {
        final offset = index - 16;
        final r = _xtermCubeLevels[offset ~/ 36];
        final g = _xtermCubeLevels[(offset ~/ 6) % 6];
        final b = _xtermCubeLevels[offset % 6];
        return FfiRgb(r: r, g: g, b: b);
      }
      final gray = 8 + (index - 232) * 10;
      return FfiRgb(r: gray, g: gray, b: gray);
    }, growable: false);
    return FfiTerminalTheme(
      foreground: _colorToRgb(foreground),
      background: _colorToRgb(background),
      cursor: _colorToRgb(cursor),
      palette: palette256,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GhosttyTerminalPalette &&
          id == other.id &&
          name == other.name &&
          background == other.background &&
          foreground == other.foreground &&
          cursor == other.cursor &&
          selectionBackground == other.selectionBackground &&
          listEquals(ansi16, other.ansi16);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    background,
    foreground,
    cursor,
    selectionBackground,
    Object.hashAll(ansi16),
  );
}

class AnywhereTypography {
  const AnywhereTypography._();

  static const String uiFontFamily = 'Inter';
  static const List<String> uiFontFallback = <String>[
    'Noto Sans CJK SC',
    'PingFang SC',
    'Roboto',
    'sans-serif',
  ];

  static const String defaultMonoFontFamily = 'JetBrains Mono';
  static const List<String> monoFontFallback = <String>[
    'JetBrains Mono',
    'Noto Sans Mono CJK SC',
    'Roboto Mono',
    'monospace',
  ];

  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];

  /// Screen titles and the Inbox / Spaces switcher (`30/36 w600`).
  static TextStyle screenTitle(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 30,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
    height: 1.2,
    color: tokens.fgPrimary,
  );

  /// Bar and sheet titles (`17 w600`).
  static TextStyle title(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 17,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    height: 1.3,
    color: tokens.fgPrimary,
  );

  /// Group labels: uppercase mono (`11 w600 +0.8`). Callers pass upper-cased text.
  static TextStyle sectionKicker(AnywhereTokens tokens) => TextStyle(
    fontFamily: defaultMonoFontFamily,
    fontFamilyFallback: monoFontFallback,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.8,
    height: 1.3,
    color: tokens.fgMuted,
    fontFeatures: tabular,
  );

  /// Primary line of a row (`15 w500`).
  static TextStyle cardPrimary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
    height: 1.35,
    color: tokens.fgPrimary,
  );

  /// Supporting prose (`13`).
  static TextStyle cardSecondary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.45,
    color: tokens.fgSecondary,
  );

  /// Data: machine and space names, ages, counts (`mono 12 w500`).
  static TextStyle microMeta(AnywhereTokens tokens) => TextStyle(
    fontFamily: defaultMonoFontFamily,
    fontFamilyFallback: monoFontFallback,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.4,
    color: tokens.fgMuted,
    fontFeatures: tabular,
  );

  /// Helper and hint text in forms (`12.5`).
  static TextStyle caption(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: tokens.fgMuted,
  );

  static TextStyle terminalMono({
    required Color color,
    String fontFamily = defaultMonoFontFamily,
    double fontSize = 12.5,
    bool ligatures = true,
    FontWeight fontWeight = FontWeight.w400,
    FontStyle fontStyle = FontStyle.normal,
    double height = 1.45,
  }) => TextStyle(
    fontFamily: fontFamily,
    fontFamilyFallback: monoFontFallback,
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    height: height,
    color: color,
    fontFeatures: <FontFeature>[
      const FontFeature.tabularFigures(),
      FontFeature.enable(ligatures ? 'liga' : 'zero'),
      if (!ligatures) const FontFeature.disable('liga'),
      if (!ligatures) const FontFeature.disable('calt'),
    ],
  );
}

ThemeData buildAnywhereTheme(AnywhereThemePreset preset) {
  final tokens = AnywhereTokens.forPreset(preset);
  final brightness = tokens.isLight ? Brightness.light : Brightness.dark;
  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: tokens.accentButton,
    onPrimary: tokens.onAccent,
    secondary: tokens.signalNeedsYou,
    onSecondary: tokens.badgeForeground,
    error: tokens.signalDanger,
    onError: tokens.onAccent,
    surface: tokens.bgSurface,
    onSurface: tokens.fgPrimary,
    surfaceContainerHighest: tokens.bgSurfaceRaised,
    outline: tokens.borderTopHighlight,
    outlineVariant: tokens.borderHairline,
  );
  final sheetShape = const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
  );
  final raisedShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: BorderSide(color: tokens.borderHairline),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: AnywhereTypography.uiFontFamily,
    fontFamilyFallback: AnywhereTypography.uiFontFallback,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.bgCanvas,
    canvasColor: tokens.bgCanvas,
    dividerColor: tokens.borderHairline,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.iOS: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.linux: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.macOS: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.windows: SharedAxisPageTransitionsBuilder(),
        TargetPlatform.fuchsia: SharedAxisPageTransitionsBuilder(),
      },
    ),
    dividerTheme: DividerThemeData(
      color: tokens.borderHairline,
      thickness: 1,
      space: 1,
    ),
    cardColor: tokens.bgSurface,
    // Pressed fills replace ripples, which barely show on ink surfaces.
    splashColor: Colors.transparent,
    highlightColor: tokens.bgSurfaceHover,
    hoverColor: tokens.bgSurfaceHover,
    focusColor: tokens.bgSurfaceHover,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: tokens.fgPrimary,
      selectionColor: tokens.signalWorking.withValues(alpha: 0.3),
      selectionHandleColor: tokens.fgPrimary,
    ),
    iconTheme: IconThemeData(color: tokens.fgSecondary, size: 20),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? tokens.onAccent
            : tokens.fgMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? tokens.accentButton
            : tokens.bgSurfaceHover,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? tokens.accentButton
            : Colors.transparent,
      ),
      checkColor: WidgetStateProperty.all(tokens.onAccent),
      side: BorderSide(color: tokens.fgMuted, width: 1.5),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith<Color>(
        (Set<WidgetState> states) => states.contains(WidgetState.selected)
            ? tokens.fgPrimary
            : tokens.fgMuted,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tokens.fgPrimary,
      linearTrackColor: tokens.bgSurfaceHover,
      circularTrackColor: Colors.transparent,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: tokens.fgPrimary,
        minimumSize: const Size(48, 48),
        textStyle: AnywhereTypography.cardPrimary(
          tokens,
        ).copyWith(fontWeight: FontWeight.w600, fontSize: 14.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: raisedShape,
      titleTextStyle: AnywhereTypography.title(tokens),
      contentTextStyle: AnywhereTypography.cardSecondary(tokens),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.bgSidebar,
      surfaceTintColor: Colors.transparent,
      shape: sheetShape,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: tokens.bgSurfaceRaised,
      surfaceTintColor: Colors.transparent,
      shape: raisedShape,
      textStyle: AnywhereTypography.cardPrimary(tokens),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStateProperty.all(tokens.bgSurfaceRaised),
        surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
        shape: WidgetStateProperty.all(raisedShape),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tokens.fgPrimary,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: AnywhereTypography.caption(
        tokens,
      ).copyWith(color: tokens.bgCanvas, fontWeight: FontWeight.w500),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: tokens.fgPrimary,
      contentTextStyle: AnywhereTypography.cardSecondary(
        tokens,
      ).copyWith(color: tokens.bgCanvas, fontWeight: FontWeight.w500),
      actionTextColor: tokens.bgCanvas,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    extensions: <ThemeExtension<dynamic>>[tokens],
  );
}

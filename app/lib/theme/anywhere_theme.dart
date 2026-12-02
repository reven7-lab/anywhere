import 'package:material_ui/material_ui.dart';

import '../bridge/types.dart';

enum AnywhereThemePreset { graphite, ink, moss, paper }

extension AnywhereThemePresetMapping on AnywhereThemePreset {
  static AnywhereThemePreset fromFfi(FfiThemePreset preset) {
    return switch (preset) {
      FfiThemePreset.graphite => AnywhereThemePreset.graphite,
      FfiThemePreset.ink => AnywhereThemePreset.ink,
      FfiThemePreset.moss => AnywhereThemePreset.moss,
      FfiThemePreset.paper => AnywhereThemePreset.paper,
    };
  }

  FfiThemePreset toFfi() {
    return switch (this) {
      AnywhereThemePreset.graphite => FfiThemePreset.graphite,
      AnywhereThemePreset.ink => FfiThemePreset.ink,
      AnywhereThemePreset.moss => FfiThemePreset.moss,
      AnywhereThemePreset.paper => FfiThemePreset.paper,
    };
  }

  String get displayName {
    return switch (this) {
      AnywhereThemePreset.graphite => 'Graphite',
      AnywhereThemePreset.ink => 'Ink',
      AnywhereThemePreset.moss => 'Moss',
      AnywhereThemePreset.paper => 'Paper',
    };
  }

  String get subtitle {
    return switch (this) {
      AnywhereThemePreset.graphite => 'Default matte charcoal',
      AnywhereThemePreset.ink => 'Deep OLED dark',
      AnywhereThemePreset.moss => 'Calm slate-green dark',
      AnywhereThemePreset.paper => 'Clean daylight light',
    };
  }
}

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
    required this.signalWorking,
    required this.signalPositive,
    required this.signalDanger,
    required this.badgeFill,
    required this.badgeForeground,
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
  final Color signalWorking;
  final Color signalPositive;
  final Color signalDanger;
  final Color badgeFill;
  final Color badgeForeground;

  /// Official flat solid Space monogram hues.
  static const List<Color> spaceMonogramPalette = <Color>[
    Color(0xFF22A99A), // teal
    Color(0xFFE07A47), // terracotta / amber
    Color(0xFF5B8DEF), // periwinkle / indigo
    Color(0xFF8B74E8), // violet / slate
    Color(0xFF34B37E), // emerald / moss
    Color(0xFFD95F87), // rose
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

  static const AnywhereTokens graphite = AnywhereTokens(
    bgCanvas: Color(0xFF111214),
    bgSidebar: Color(0xFF16171A),
    bgSurface: Color(0xFF1D1E22),
    bgSurfaceRaised: Color(0xFF26282E),
    bgSurfaceHover: Color(0xFF2E3038),
    bgTerminal: Color(0xFF282C34),
    navIndicator: Color(0xFF262D3C),
    borderHairline: Color(0xFF2A2B30),
    borderTopHighlight: Color(0xFF353740),
    fgPrimary: Color(0xFFF4F4F6),
    fgSecondary: Color(0xFFA0A2AC),
    fgMuted: Color(0xFF868994),
    signalNeedsYou: Color(0xFFFFB23F),
    signalNeedsYouBg: Color(0xFF3D3226),
    signalDone: Color(0xFF7EA6FF),
    signalWorking: Color(0xFF7EA6FF),
    signalPositive: Color(0xFF3DD68C),
    signalDanger: Color(0xFFF26D6D),
    badgeFill: Color(0xFFF2B8B5),
    badgeForeground: Color(0xFF601410),
  );

  static const AnywhereTokens ink = AnywhereTokens(
    bgCanvas: Color(0xFF08090C),
    bgSidebar: Color(0xFF0E1015),
    bgSurface: Color(0xFF14171F),
    bgSurfaceRaised: Color(0xFF1D212D),
    bgSurfaceHover: Color(0xFF252A38),
    bgTerminal: Color(0xFF0E1117),
    navIndicator: Color(0xFF1E293E),
    borderHairline: Color(0xFF232734),
    borderTopHighlight: Color(0xFF2E3446),
    fgPrimary: Color(0xFFF6F8FC),
    fgSecondary: Color(0xFF9CA5B8),
    fgMuted: Color(0xFF808BA0),
    signalNeedsYou: Color(0xFFFFC15E),
    signalNeedsYouBg: Color(0xFF3D311E),
    signalDone: Color(0xFF7AA8FF),
    signalWorking: Color(0xFF7AA8FF),
    signalPositive: Color(0xFF3DD68C),
    signalDanger: Color(0xFFF26D6D),
    badgeFill: Color(0xFFF2B8B5),
    badgeForeground: Color(0xFF601410),
  );

  static const AnywhereTokens moss = AnywhereTokens(
    bgCanvas: Color(0xFF0F1412),
    bgSidebar: Color(0xFF141B18),
    bgSurface: Color(0xFF1B2320),
    bgSurfaceRaised: Color(0xFF232E29),
    bgSurfaceHover: Color(0xFF2C3A34),
    bgTerminal: Color(0xFF161D1A),
    navIndicator: Color(0xFF213630),
    borderHairline: Color(0xFF293530),
    borderTopHighlight: Color(0xFF34443D),
    fgPrimary: Color(0xFFEFF5F1),
    fgSecondary: Color(0xFF9BB0A5),
    fgMuted: Color(0xFF82988D),
    signalNeedsYou: Color(0xFFFFB23F),
    signalNeedsYouBg: Color(0xFF3A3122),
    signalDone: Color(0xFF6CC4E8),
    signalWorking: Color(0xFF6CC4E8),
    signalPositive: Color(0xFF3DD68C),
    signalDanger: Color(0xFFF26D6D),
    badgeFill: Color(0xFFF2B8B5),
    badgeForeground: Color(0xFF601410),
  );

  static const AnywhereTokens paper = AnywhereTokens(
    bgCanvas: Color(0xFFEFF1F5),
    bgSidebar: Color(0xFFFFFFFF),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceRaised: Color(0xFFE6E9EF),
    bgSurfaceHover: Color(0xFFDCE0E8),
    bgTerminal: Color(0xFFEFF1F5),
    navIndicator: Color(0xFFDDE7FF),
    borderHairline: Color(0xFFDCE0E8),
    borderTopHighlight: Color(0xFFCCD0DA),
    fgPrimary: Color(0xFF18191D),
    fgSecondary: Color(0xFF525663),
    fgMuted: Color(0xFF5E6270),
    signalNeedsYou: Color(0xFFB4690E),
    signalNeedsYouBg: Color(0xFFFBEAD2),
    signalDone: Color(0xFF3B6EE8),
    signalWorking: Color(0xFF3B6EE8),
    signalPositive: Color(0xFF168A52),
    signalDanger: Color(0xFFDC2626),
    badgeFill: Color(0xFFDC2626),
    badgeForeground: Color(0xFFFFFFFF),
  );

  static AnywhereTokens forPreset(AnywhereThemePreset preset) {
    return switch (preset) {
      AnywhereThemePreset.graphite => graphite,
      AnywhereThemePreset.ink => ink,
      AnywhereThemePreset.moss => moss,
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
        signalDone,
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
    Color? signalWorking,
    Color? signalPositive,
    Color? signalDanger,
    Color? badgeFill,
    Color? badgeForeground,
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
      signalWorking: signalWorking ?? this.signalWorking,
      signalPositive: signalPositive ?? this.signalPositive,
      signalDanger: signalDanger ?? this.signalDanger,
      badgeFill: badgeFill ?? this.badgeFill,
      badgeForeground: badgeForeground ?? this.badgeForeground,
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
      signalWorking: Color.lerp(signalWorking, other.signalWorking, t)!,
      signalPositive: Color.lerp(signalPositive, other.signalPositive, t)!,
      signalDanger: Color.lerp(signalDanger, other.signalDanger, t)!,
      badgeFill: Color.lerp(badgeFill, other.badgeFill, t)!,
      badgeForeground: Color.lerp(badgeForeground, other.badgeForeground, t)!,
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

  /// Atom One Dark / Ghostty Default ANSI16 matching official Herdr dark terminal.
  static const List<Color> _defaultDarkAnsi16 = <Color>[
    Color(0xFF282C34),
    Color(0xFFE06C75),
    Color(0xFF98C379),
    Color(0xFFE5C07B),
    Color(0xFF61AFEF),
    Color(0xFFC678DD),
    Color(0xFF56B6C2),
    Color(0xFFABB2BF),
    Color(0xFF5C6370),
    Color(0xFFE06C75),
    Color(0xFF98C379),
    Color(0xFFE5C07B),
    Color(0xFF61AFEF),
    Color(0xFFC678DD),
    Color(0xFF56B6C2),
    Color(0xFFFFFFFF),
  ];

  static const List<Color> _defaultLightAnsi16 = <Color>[
    Color(0xFF2E3440),
    Color(0xFFCA3C3C),
    Color(0xFF2B8A3E),
    Color(0xFFB4690E),
    Color(0xFF3B6EE8),
    Color(0xFF8839EF),
    Color(0xFF0E7490),
    Color(0xFF6C6F85),
    Color(0xFF5C5F77),
    Color(0xFFD20F39),
    Color(0xFF40A02B),
    Color(0xFFDF8E1D),
    Color(0xFF1E66F5),
    Color(0xFF8839EF),
    Color(0xFF179299),
    Color(0xFF18191D),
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
      foreground: isLight ? const Color(0xFF2E3440) : const Color(0xFFE2E5EC),
      cursor: isLight ? const Color(0xFFD97766) : const Color(0xFFF4F4F6),
      selectionBackground: tokens.signalDone.withValues(alpha: 0.28),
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
        schemeIdOrConfig == 'default') {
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

  static TextStyle screenTitle(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.2,
    color: tokens.fgPrimary,
  );

  static TextStyle sectionKicker(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    height: 1.3,
    color: tokens.fgMuted,
    fontFeatures: tabular,
  );

  static TextStyle cardPrimary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.3,
    color: tokens.fgPrimary,
  );

  static TextStyle cardSecondary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.35,
    color: tokens.fgSecondary,
  );

  static TextStyle microMeta(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    height: 1.3,
    color: tokens.fgMuted,
    fontFeatures: tabular,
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
  final brightness = preset == AnywhereThemePreset.paper
      ? Brightness.light
      : Brightness.dark;
  final colorScheme = ColorScheme(
    brightness: brightness,
    primary: tokens.signalDone,
    onPrimary: brightness == Brightness.dark
        ? tokens.bgCanvas
        : tokens.bgSurface,
    secondary: tokens.signalNeedsYou,
    onSecondary: tokens.bgCanvas,
    error: tokens.signalDanger,
    onError: tokens.bgSurface,
    surface: tokens.bgSurface,
    onSurface: tokens.fgPrimary,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: AnywhereTypography.uiFontFamily,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.bgCanvas,
    dividerColor: tokens.borderHairline,
    cardColor: tokens.bgSurface,
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: tokens.borderHairline),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.bgSidebar,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    extensions: <ThemeExtension<dynamic>>[tokens],
  );
}

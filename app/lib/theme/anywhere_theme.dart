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
      AnywhereThemePreset.graphite => 'Obsidian neutral dark',
      AnywhereThemePreset.ink => 'Deep OLED midnight',
      AnywhereThemePreset.moss => 'Calm slate-green dark',
      AnywhereThemePreset.paper => 'Warm daylight light',
    };
  }
}

@immutable
class AnywhereTokens extends ThemeExtension<AnywhereTokens> {
  const AnywhereTokens({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSurfaceRaised,
    required this.bgSurfaceHover,
    required this.bgTerminal,
    required this.bgGlass,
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
  });

  final Color bgCanvas;
  final Color bgSurface;
  final Color bgSurfaceRaised;
  final Color bgSurfaceHover;
  final Color bgTerminal;
  final Color bgGlass;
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

  static const List<Color> spaceMonogramPalette = <Color>[
    Color(0xFF0D9488),
    Color(0xFFD97706),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFF059669),
    Color(0xFFDB2777),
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
    bgCanvas: Color(0xFF0B0C0E),
    bgSurface: Color(0xFF14161A),
    bgSurfaceRaised: Color(0xFF1C1F26),
    bgSurfaceHover: Color(0xFF242832),
    bgTerminal: Color(0xFF0E1014),
    bgGlass: Color(0xD116191F),
    borderHairline: Color(0x14FFFFFF),
    borderTopHighlight: Color(0x1FFFFFFF),
    fgPrimary: Color(0xFFF2F4F7),
    fgSecondary: Color(0xFFA0A7B4),
    fgMuted: Color(0xFF7A8291),
    signalNeedsYou: Color(0xFFF59E0B),
    signalNeedsYouBg: Color(0x24F59E0B),
    signalDone: Color(0xFF3B82F6),
    signalWorking: Color(0xFF8B95A7),
    signalPositive: Color(0xFF22C55E),
    signalDanger: Color(0xFFEF4444),
  );

  static const AnywhereTokens ink = AnywhereTokens(
    bgCanvas: Color(0xFF04070E),
    bgSurface: Color(0xFF0D1321),
    bgSurfaceRaised: Color(0xFF161F33),
    bgSurfaceHover: Color(0xFF1F2B44),
    bgTerminal: Color(0xFF050811),
    bgGlass: Color(0xD60D1321),
    borderHairline: Color(0x2494A3B8),
    borderTopHighlight: Color(0x1AFFFFFF),
    fgPrimary: Color(0xFFF8FAFC),
    fgSecondary: Color(0xFF94A3B8),
    fgMuted: Color(0xFF7688A0),
    signalNeedsYou: Color(0xFFFBBF24),
    signalNeedsYouBg: Color(0x26FBBF24),
    signalDone: Color(0xFF60A5FA),
    signalWorking: Color(0xFF94A3B8),
    signalPositive: Color(0xFF34D399),
    signalDanger: Color(0xFFF87171),
  );

  static const AnywhereTokens moss = AnywhereTokens(
    bgCanvas: Color(0xFF0B100E),
    bgSurface: Color(0xFF131A17),
    bgSurfaceRaised: Color(0xFF1C2521),
    bgSurfaceHover: Color(0xFF24302B),
    bgTerminal: Color(0xFF0D1310),
    bgGlass: Color(0xD6131A17),
    borderHairline: Color(0x17D4F0E1),
    borderTopHighlight: Color(0x1AFFFFFF),
    fgPrimary: Color(0xFFECF3EE),
    fgSecondary: Color(0xFF96A89E),
    fgMuted: Color(0xFF76897F),
    signalNeedsYou: Color(0xFFF59E0B),
    signalNeedsYouBg: Color(0x24F59E0B),
    signalDone: Color(0xFF38BDF8),
    signalWorking: Color(0xFF8EA69B),
    signalPositive: Color(0xFF34D399),
    signalDanger: Color(0xFFF87171),
  );

  static const AnywhereTokens paper = AnywhereTokens(
    bgCanvas: Color(0xFFF4F3EF),
    bgSurface: Color(0xFFFFFFFF),
    bgSurfaceRaised: Color(0xFFECEAE3),
    bgSurfaceHover: Color(0xFFE3E0D7),
    bgTerminal: Color(0xFFFAF9F5),
    bgGlass: Color(0xDBFFFFFF),
    borderHairline: Color(0x1718181B),
    borderTopHighlight: Color(0xD9FFFFFF),
    fgPrimary: Color(0xFF16171A),
    fgSecondary: Color(0xFF52555E),
    fgMuted: Color(0xFF636771),
    signalNeedsYou: Color(0xFFB45309),
    signalNeedsYouBg: Color(0x1FB45309),
    signalDone: Color(0xFF2563EB),
    signalWorking: Color(0xFF52555E),
    signalPositive: Color(0xFF15803D),
    signalDanger: Color(0xFFB91C1C),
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

  /// Unified semantic color mapping for Machine connection states across shell & manager views.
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
    Color? bgSurface,
    Color? bgSurfaceRaised,
    Color? bgSurfaceHover,
    Color? bgTerminal,
    Color? bgGlass,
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
  }) {
    return AnywhereTokens(
      bgCanvas: bgCanvas ?? this.bgCanvas,
      bgSurface: bgSurface ?? this.bgSurface,
      bgSurfaceRaised: bgSurfaceRaised ?? this.bgSurfaceRaised,
      bgSurfaceHover: bgSurfaceHover ?? this.bgSurfaceHover,
      bgTerminal: bgTerminal ?? this.bgTerminal,
      bgGlass: bgGlass ?? this.bgGlass,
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
    );
  }

  @override
  AnywhereTokens lerp(ThemeExtension<AnywhereTokens>? other, double t) {
    if (other is! AnywhereTokens) return this;
    return AnywhereTokens(
      bgCanvas: Color.lerp(bgCanvas, other.bgCanvas, t)!,
      bgSurface: Color.lerp(bgSurface, other.bgSurface, t)!,
      bgSurfaceRaised: Color.lerp(bgSurfaceRaised, other.bgSurfaceRaised, t)!,
      bgSurfaceHover: Color.lerp(bgSurfaceHover, other.bgSurfaceHover, t)!,
      bgTerminal: Color.lerp(bgTerminal, other.bgTerminal, t)!,
      bgGlass: Color.lerp(bgGlass, other.bgGlass, t)!,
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

  static const List<Color> _defaultDarkAnsi16 = <Color>[
    Color(0xFF1E222A),
    Color(0xFFEF4444),
    Color(0xFF22C55E),
    Color(0xFFF59E0B),
    Color(0xFF3B82F6),
    Color(0xFFA855F7),
    Color(0xFF06B6D4),
    Color(0xFFD1D5DB),
    Color(0xFF525866),
    Color(0xFFF87171),
    Color(0xFF4ADE80),
    Color(0xFFFBBF24),
    Color(0xFF60A5FA),
    Color(0xFFC084FC),
    Color(0xFF22D3EE),
    Color(0xFFF9FAFB),
  ];

  static const List<Color> _defaultLightAnsi16 = <Color>[
    Color(0xFF1F2937),
    Color(0xFFB91C1C),
    Color(0xFF15803D),
    Color(0xFFB45309),
    Color(0xFF2563EB),
    Color(0xFF7C3AED),
    Color(0xFF0E7490),
    Color(0xFF6B7280),
    Color(0xFF4B5563),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
    Color(0xFFD97706),
    Color(0xFF3B82F6),
    Color(0xFF9333EA),
    Color(0xFF0891B2),
    Color(0xFF111827),
  ];

  static GhosttyTerminalPalette forThemeTokens(
    AnywhereTokens tokens,
    AnywhereThemePreset preset,
  ) {
    final isLight = preset == AnywhereThemePreset.paper;
    return GhosttyTerminalPalette(
      id: 'default',
      name: 'Match Theme',
      background: tokens.bgTerminal,
      foreground: tokens.fgPrimary,
      cursor: tokens.signalDone,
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
    letterSpacing: -0.65,
    height: 1.2,
    color: tokens.fgPrimary,
  );

  static TextStyle sectionKicker(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    height: 1.25,
    color: tokens.fgMuted,
    fontFeatures: tabular,
  );

  static TextStyle cardPrimary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 14.5,
    fontWeight: FontWeight.w600,
    height: 1.35,
    color: tokens.fgPrimary,
  );

  static TextStyle cardSecondary(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.4,
    color: tokens.fgSecondary,
  );

  static TextStyle microMeta(AnywhereTokens tokens) => TextStyle(
    fontFamily: uiFontFamily,
    fontFamilyFallback: uiFontFallback,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.3,
    color: tokens.fgMuted,
    fontFeatures: tabular,
  );

  static TextStyle terminalMono({
    required Color color,
    String fontFamily = defaultMonoFontFamily,
    double fontSize = 12,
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
      backgroundColor: tokens.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    extensions: <ThemeExtension<dynamic>>[tokens],
  );
}

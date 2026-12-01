import 'package:material_ui/material_ui.dart';

enum AnywhereThemePreset { graphite, ink, moss, paper }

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
    fgMuted: Color(0xFF747C8B),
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
    fgMuted: Color(0xFF6D7D94),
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
    fgMuted: Color(0xFF6F8077),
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
    fgMuted: Color(0xFF6C707A),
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
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.bgCanvas,
    dividerColor: tokens.borderHairline,
    extensions: <ThemeExtension<dynamic>>[tokens],
  );
}

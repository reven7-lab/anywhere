import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';
import '../../theme/instrument_spinner.dart';

/// Shared timing tokens for quiet, tactile motion.
abstract final class AnywhereMotion {
  static const Duration press = Duration(milliseconds: 100);
  static const Duration fluent = Duration(milliseconds: 160);
  static const Duration exit = Duration(milliseconds: 180);
  static const Duration banner = Duration(milliseconds: 220);
  static const Duration enter = Duration(milliseconds: 240);
  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;

  static Duration resolve(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
  }
}

/// Calibrated Fluent 2 depth shadow helpers derived strictly from `AnywhereTokens`.
abstract final class FluentElevation {
  static bool isLight(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light;

  static List<BoxShadow> card(AnywhereTokens tokens, {required bool isLight}) {
    final shadowBase = isLight ? tokens.fgPrimary : tokens.bgCanvas;
    return <BoxShadow>[
      BoxShadow(
        color: shadowBase.withValues(alpha: isLight ? 0.06 : 0.42),
        blurRadius: isLight ? 12 : 10,
        offset: const Offset(0, 3),
      ),
      BoxShadow(
        color: shadowBase.withValues(alpha: isLight ? 0.03 : 0.24),
        blurRadius: 2,
        offset: const Offset(0, 1),
      ),
    ];
  }

  static List<BoxShadow> acrylic(
    AnywhereTokens tokens, {
    required bool isLight,
  }) {
    final shadowBase = isLight ? tokens.fgPrimary : tokens.bgCanvas;
    return <BoxShadow>[
      BoxShadow(
        color: shadowBase.withValues(alpha: isLight ? 0.11 : 0.56),
        blurRadius: 24,
        offset: const Offset(0, 10),
      ),
      BoxShadow(
        color: shadowBase.withValues(alpha: isLight ? 0.05 : 0.34),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ];
  }
}

/// Atmospheric Fluent 2 Mica top-ambient luminous wash with optional
/// architectural micro-dot grid, isolated inside a `RepaintBoundary`.
class MicaAmbientBackdrop extends StatelessWidget {
  const MicaAmbientBackdrop({
    super.key = const Key('mica-ambient-backdrop'),
    this.showMicroGrid = false,
  });

  final bool showMicroGrid;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _MicaAtmospherePainter(
              tokens: tokens,
              isLight: isLight,
              showMicroGrid: showMicroGrid,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _MicaAtmospherePainter extends CustomPainter {
  const _MicaAtmospherePainter({
    required this.tokens,
    required this.isLight,
    required this.showMicroGrid,
  });

  final AnywhereTokens tokens;
  final bool isLight;
  final bool showMicroGrid;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;

    // Top-ambient Mica linear sheen fading into the root canvas.
    final topWash = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const <double>[0.0, 0.36, 0.72],
        colors: <Color>[
          (isLight ? tokens.bgSurface : tokens.bgSurfaceRaised).withValues(
            alpha: isLight ? 0.65 : 0.32,
          ),
          tokens.signalDone.withValues(alpha: isLight ? 0.025 : 0.03),
          Colors.transparent,
        ],
      ).createShader(rect);
    canvas.drawRect(rect, topWash);

    // Primary luminous Mica radial bloom near top-center.
    final primaryCenter = Offset(
      size.width * (showMicroGrid ? 0.5 : 0.24),
      size.height * (showMicroGrid ? 0.28 : 0.04),
    );
    final primaryRadius =
        (size.shortestSide * (showMicroGrid ? 0.85 : 0.95)).clamp(180.0, 560.0);
    final radialBloom = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          tokens.signalDone.withValues(
            alpha: showMicroGrid
                ? (isLight ? 0.095 : 0.14)
                : (isLight ? 0.06 : 0.085),
          ),
          tokens.signalDone.withValues(alpha: isLight ? 0.02 : 0.03),
          Colors.transparent,
        ],
        stops: const <double>[0.0, 0.48, 1.0],
      ).createShader(
        Rect.fromCircle(center: primaryCenter, radius: primaryRadius),
      );
    canvas.drawRect(rect, radialBloom);

    // Secondary counter-balance warm/cool whisper on opposite top corner.
    final secondaryCenter = Offset(
      size.width * (showMicroGrid ? 0.82 : 0.88),
      size.height * (showMicroGrid ? 0.68 : 0.14),
    );
    final secondaryRadius = (size.shortestSide * 0.65).clamp(140.0, 400.0);
    final secondaryGlow = Paint()
      ..shader = RadialGradient(
        colors: <Color>[
          tokens.signalPositive.withValues(
            alpha: showMicroGrid
                ? (isLight ? 0.05 : 0.065)
                : (isLight ? 0.03 : 0.04),
          ),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: secondaryCenter, radius: secondaryRadius),
      );
    canvas.drawRect(rect, secondaryGlow);

    if (showMicroGrid) {
      _paintMicroGrid(canvas, size, primaryCenter);
    }
  }

  void _paintMicroGrid(Canvas canvas, Size size, Offset focusCenter) {
    const double step = 24.0;
    final double maxDist = size.longestSide * 0.52;
    final double baseAlpha = isLight ? 0.14 : 0.11;
    final nearPath = Path();
    final midPath = Path();
    final farPath = Path();

    for (double y = step * 0.5; y < size.height; y += step) {
      for (double x = step * 0.5; x < size.width; x += step) {
        final dist = (Offset(x, y) - focusCenter).distance;
        final falloff = (1.0 - (dist / maxDist)).clamp(0.0, 1.0);
        if (falloff <= 0.12) continue;
        final dot = Rect.fromCircle(center: Offset(x, y), radius: 1.0);
        if (falloff >= 0.68) {
          nearPath.addOval(dot);
        } else if (falloff >= 0.36) {
          midPath.addOval(dot);
        } else {
          farPath.addOval(dot);
        }
      }
    }

    final dotPaint = Paint()..style = PaintingStyle.fill;
    dotPaint.color = tokens.fgMuted.withValues(alpha: baseAlpha * 0.25);
    canvas.drawPath(farPath, dotPaint);
    dotPaint.color = tokens.fgMuted.withValues(alpha: baseAlpha * 0.55);
    canvas.drawPath(midPath, dotPaint);
    dotPaint.color = tokens.fgMuted.withValues(alpha: baseAlpha);
    canvas.drawPath(nearPath, dotPaint);
  }

  @override
  bool shouldRepaint(_MicaAtmospherePainter oldDelegate) {
    return oldDelegate.tokens != tokens ||
        oldDelegate.isLight != isLight ||
        oldDelegate.showMicroGrid != showMicroGrid;
  }
}

/// Fluent 2 signature short rounded vertical accent indicator pill (`3×18dp`).
class FluentAccentPill extends StatelessWidget {
  const FluentAccentPill({
    super.key,
    required this.color,
    this.width = 3.0,
    this.height = 18.0,
  });

  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final isLight = FluentElevation.isLight(context);
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(999),
          boxShadow: isLight
              ? null
              : <BoxShadow>[
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: 6,
                    spreadRadius: 0.5,
                  ),
                ],
        ),
      ),
    );
  }
}

/// Fluent 2 elevated glass-bevel surface card with calibrated shadow and
/// subtle `1px` top specular rim.
class FluentSurfaceCard extends StatelessWidget {
  const FluentSurfaceCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
    this.extraShadows,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;
  final List<BoxShadow>? extraShadows;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final shadows = <BoxShadow>[
      ...FluentElevation.card(tokens, isLight: isLight),
      ...?extraShadows,
    ];

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor ?? tokens.bgSurface,
            borderRadius: borderRadius,
            border: Border.all(
              color: borderColor ?? tokens.borderHairline,
              width: borderWidth,
            ),
          ),
          child: Stack(
            children: <Widget>[
              child,
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 1.0,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: <Color>[
                          Colors.transparent,
                          tokens.borderTopHighlight.withValues(
                            alpha: isLight ? 0.9 : 0.75,
                          ),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Interactive icon control enforcing a minimum 48x48dp hit target while keeping
/// visual chrome compact (32–36dp).
class InstrumentIconButton extends StatelessWidget {
  const InstrumentIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconSize = 18,
    this.visualSize = 36,
    this.active = false,
    this.accentColor,
    this.filled = false,
    this.circular = true,
    this.badgeDotColor,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double iconSize;
  final double visualSize;
  final bool active;
  final Color? accentColor;
  final bool filled;
  final bool circular;
  final Color? badgeDotColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(circular ? 999 : 8);
    final resolvedAccent = accentColor ?? tokens.signalDone;
    final bgColor = active
        ? resolvedAccent.withValues(alpha: 0.16)
        : (filled ? tokens.bgSurfaceRaised : Colors.transparent);
    final borderColor = active
        ? resolvedAccent.withValues(alpha: 0.45)
        : (filled ? tokens.borderHairline : Colors.transparent);
    final fgColor = !enabled
        ? tokens.fgMuted.withValues(alpha: 0.5)
        : (active ? resolvedAccent : tokens.fgPrimary);

    return Semantics(
      button: true,
      enabled: enabled,
      selected: active,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onPressed?.call();
                  }
                : null,
            borderRadius: radius,
            hoverColor: tokens.bgSurfaceHover,
            splashColor: tokens.bgSurfaceHover,
            highlightColor: tokens.bgSurfaceHover,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              child: Center(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    AnimatedContainer(
                      duration: AnywhereMotion.resolve(
                        context,
                        AnywhereMotion.press,
                      ),
                      curve: AnywhereMotion.enterCurve,
                      width: visualSize,
                      height: visualSize,
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: radius,
                        border: Border.all(color: borderColor, width: 1),
                        gradient: (filled && !active)
                            ? LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  Color.lerp(
                                    tokens.bgSurfaceRaised,
                                    tokens.borderTopHighlight,
                                    0.12,
                                  )!,
                                  tokens.bgSurfaceRaised,
                                ],
                              )
                            : null,
                        boxShadow: (filled || active)
                            ? <BoxShadow>[
                                BoxShadow(
                                  color: tokens.borderTopHighlight.withValues(
                                    alpha: 0.25,
                                  ),
                                  offset: const Offset(0, -0.5),
                                  blurRadius: 0,
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: Icon(
                          icon,
                          size: iconSize,
                          color: fgColor,
                          semanticLabel: '',
                        ),
                      ),
                    ),
                    if (badgeDotColor != null)
                      Positioned(
                        top: 2,
                        right: 2,
                        child: ExcludeSemantics(
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: badgeDotColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: tokens.bgCanvas,
                                width: 1.5,
                              ),
                            ),
                          ),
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

/// Frosted Fluent 2 Acrylic glass container with 24px blur, dual-layer soft
/// shadow, hairline rim, and crisp top specular bevel highlight.
class GlassPillContainer extends StatelessWidget {
  const GlassPillContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.borderColor,
    this.padding,
    this.blurSigma = 16.0,
    this.elevated = true,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final Widget surface = RepaintBoundary(
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgGlass,
              borderRadius: borderRadius,
              border: Border.all(
                color: borderColor ?? tokens.borderHairline,
                width: 1,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const <double>[0.0, 0.14, 1.0],
                  colors: <Color>[
                    tokens.borderTopHighlight.withValues(
                      alpha: isLight ? 0.92 : 0.72,
                    ),
                    tokens.borderTopHighlight.withValues(
                      alpha: isLight ? 0.18 : 0.08,
                    ),
                    Colors.transparent,
                  ],
                ),
              ),
              child: padding != null
                  ? Padding(padding: padding!, child: child)
                  : child,
            ),
          ),
        ),
      ),
    );

    if (!elevated) return surface;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: FluentElevation.acrylic(tokens, isLight: isLight),
      ),
      child: surface,
    );
  }
}

/// Four-state agent signal indicator (Needs you, Done, Working, Idle).
/// Working uses a quiet rotating arc spinner inside a `RepaintBoundary` and
/// freezes cleanly when reduced motion is enabled.
class StatusGlyph extends StatelessWidget {
  const StatusGlyph({
    super.key,
    required this.bucket,
    this.size = 14,
    this.unread = false,
  });

  final FfiInboxBucket bucket;
  final double size;
  final bool unread;

  static FfiInboxBucket bucketForStatus(String? status) {
    return switch (status) {
      'blocked' || 'error' => FfiInboxBucket.needsYou,
      'done' => FfiInboxBucket.done,
      'working' => FfiInboxBucket.working,
      _ => FfiInboxBucket.idle,
    };
  }

  static String semanticLabelForBucket(FfiInboxBucket bucket) {
    return switch (bucket) {
      FfiInboxBucket.needsYou => 'Needs attention',
      FfiInboxBucket.done => 'Done',
      FfiInboxBucket.working => 'Working',
      FfiInboxBucket.idle => 'Idle',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final label = semanticLabelForBucket(bucket);
    final Widget glyph = switch (bucket) {
      FfiInboxBucket.needsYou => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: tokens.signalNeedsYouBg,
            shape: BoxShape.circle,
            border: Border.all(color: tokens.signalNeedsYou, width: 1.5),
          ),
          child: Center(
            child: Container(
              width: size * 0.45,
              height: size * 0.45,
              decoration: BoxDecoration(
                color: tokens.signalNeedsYou,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      FfiInboxBucket.done => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          child: Container(
            width: unread ? size * 0.68 : size * 0.56,
            height: unread ? size * 0.68 : size * 0.56,
            decoration: BoxDecoration(
              color: unread ? tokens.signalDone : Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(color: tokens.signalDone, width: 1.5),
            ),
          ),
        ),
      FfiInboxBucket.working => WorkingArcSpinner(
          size: size,
          color: tokens.signalWorking,
        ),
      FfiInboxBucket.idle => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          child: Container(
            width: size * 0.56,
            height: size * 0.56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: tokens.fgMuted, width: 1.5),
            ),
          ),
        ),
    };

    return Semantics(
      label: label,
      child: SizedBox(width: size, height: size, child: Center(child: glyph)),
    );
  }
}

/// Quiet rotating arc spinner isolated in a `RepaintBoundary`.
class WorkingArcSpinner extends StatelessWidget {
  const WorkingArcSpinner({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InstrumentSpinner(size: size, color: color);
  }
}

/// 36x36dp Space identity tile displaying a user-chosen Leading Emoji when
/// explicitly present or a crisp bold 1–2 character monogram otherwise.
class SpaceIdentityTile extends StatelessWidget {
  const SpaceIdentityTile({
    super.key,
    required this.name,
    required this.color,
    this.emoji,
    this.size = 36,
    this.radius = 10,
  });

  final String name;
  final FfiSpaceColor color;
  final String? emoji;
  final double size;
  final double radius;

  static String monogramFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed
        .split(RegExp(r'[\s\-_/]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    return trimmed.length >= 2
        ? trimmed.substring(0, 2).toUpperCase()
        : trimmed.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bg = AnywhereTokens.resolveSpaceColor(color);
    final isLight = FluentElevation.isLight(context);
    final topSheen = Color.lerp(bg, Colors.white, 0.18)!;
    final bottomTone = Color.lerp(bg, Colors.black, 0.18)!;
    final onTileColor = bg.computeLuminance() > 0.42
        ? AnywhereTokens.paper.fgPrimary
        : AnywhereTokens.graphite.fgPrimary;
    final customEmoji = emoji?.trim();
    final hasEmoji = customEmoji != null && customEmoji.isNotEmpty;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const <double>[0.0, 0.48, 1.0],
            colors: <Color>[topSheen, bg, bottomTone],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.16),
            width: 1,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: bg.withValues(alpha: isLight ? 0.24 : 0.34),
              blurRadius: 7,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          hasEmoji ? customEmoji : monogramFor(name),
          style: TextStyle(
            fontFamily: AnywhereTypography.uiFontFamily,
            fontFamilyFallback: AnywhereTypography.uiFontFallback,
            fontSize: hasEmoji ? size * 0.48 : size * 0.36,
            fontWeight: FontWeight.w700,
            letterSpacing: hasEmoji ? 0 : -0.3,
            color: onTileColor,
            height: 1.0,
          ),
          maxLines: 1,
          overflow: TextOverflow.clip,
        ),
      ),
    );
  }
}

/// Formats relative elapsed time using crisp compact tabular labels.
String formatRelativeAge(BigInt sinceMs, {int? nowMs}) {
  final reference = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final since = sinceMs.toInt();
  if (since <= 0) return 'now';
  final diffMs = reference - since;
  if (diffMs < 15000) return 'now';
  final seconds = diffMs ~/ 1000;
  if (seconds < 60) return '${seconds}s';
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '${minutes}m';
  final hours = minutes ~/ 60;
  if (hours < 24) return '${hours}h';
  final days = hours ~/ 24;
  if (days < 30) return '${days}d';
  return '${days ~/ 30}mo';
}

/// Resolved navigation context for a specific terminal or pane inside `FfiAppSnapshot`.
class ResolvedPaneContext {
  const ResolvedPaneContext({
    required this.space,
    required this.tab,
    required this.pane,
  });

  final FfiSpaceSnapshot space;
  final FfiTabSnapshot tab;
  final FfiPaneSnapshot pane;
}

ResolvedPaneContext? resolvePaneById(FfiAppSnapshot? snapshot, String? paneId) {
  if (snapshot == null || paneId == null) return null;
  for (final space in snapshot.spaces) {
    for (final tab in space.tabs) {
      for (final pane in tab.panes) {
        if (pane.id == paneId) {
          return ResolvedPaneContext(space: space, tab: tab, pane: pane);
        }
      }
    }
  }
  return null;
}

ResolvedPaneContext? resolvePaneByTerminal(
  FfiAppSnapshot? snapshot,
  String machineId,
  String terminalAddr,
) {
  if (snapshot == null) return null;
  final qualified = '$machineId/$terminalAddr';
  for (final space in snapshot.spaces) {
    if (space.machineId != machineId) continue;
    for (final tab in space.tabs) {
      for (final pane in tab.panes) {
        if (pane.terminalAddr == terminalAddr ||
            pane.qualifiedTerminal == qualified) {
          return ResolvedPaneContext(space: space, tab: tab, pane: pane);
        }
      }
    }
  }
  return null;
}

ResolvedPaneContext? resolveActivePane(FfiAppSnapshot? snapshot) {
  if (snapshot == null) return null;
  final direct = resolvePaneById(snapshot, snapshot.focusedPaneId);
  if (direct != null) return direct;
  if (snapshot.focusedTerminal != null) {
    final idx = snapshot.focusedTerminal!.indexOf('/');
    if (idx > 0) {
      final byTerm = resolvePaneByTerminal(
        snapshot,
        snapshot.focusedTerminal!.substring(0, idx),
        snapshot.focusedTerminal!.substring(idx + 1),
      );
      if (byTerm != null) return byTerm;
    }
  }
  for (final space in snapshot.spaces) {
    final tab = space.tabs.where((t) => t.id == space.activeTab).firstOrNull ??
        space.tabs.firstOrNull;
    if (tab == null) continue;
    final pane = tab.panes.where((p) => p.id == tab.focusedPane).firstOrNull ??
        tab.panes.firstOrNull;
    if (pane != null) {
      return ResolvedPaneContext(space: space, tab: tab, pane: pane);
    }
  }
  return null;
}

IconData machineStateIcon(FfiMachineConnectionState state) {
  return switch (state) {
    FfiMachineConnectionState.connected => LucideIcons300.server,
    FfiMachineConnectionState.degraded => LucideIcons300.triangleAlert,
    FfiMachineConnectionState.disconnected ||
    FfiMachineConnectionState.suspended =>
      LucideIcons300.wifiOff,
    FfiMachineConnectionState.authPaused ||
    FfiMachineConnectionState.verifyingHostKey ||
    FfiMachineConnectionState.authenticating =>
      LucideIcons300.shieldAlert,
    FfiMachineConnectionState.connectingJump ||
    FfiMachineConnectionState.connectingTarget ||
    FfiMachineConnectionState.handshaking =>
      LucideIcons300.plugZap,
  };
}

Color machineStateColor(FfiMachineConnectionState state, AnywhereTokens tokens) =>
    tokens.colorForMachineState(state);

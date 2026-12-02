import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../theme/anywhere_theme.dart';

/// Shared timing tokens for quiet, tactile motion.
abstract final class AnywhereMotion {
  static const Duration press = Duration(milliseconds: 100);
  static const Duration exit = Duration(milliseconds: 180);
  static const Duration banner = Duration(milliseconds: 220);
  static const Duration enter = Duration(milliseconds: 240);
  static const Curve enterCurve = Curves.easeOutCubic;
  static const Curve exitCurve = Curves.easeInCubic;

  static Duration resolve(BuildContext context, Duration normal) {
    return MediaQuery.disableAnimationsOf(context) ? Duration.zero : normal;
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
                      width: visualSize,
                      height: visualSize,
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: radius,
                        border: Border.all(color: borderColor, width: 1),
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

/// Frosted obsidian/daylight glass container with 18px blur, hairline rim, and
/// crisp top specular edge highlight.
class GlassPillContainer extends StatelessWidget {
  const GlassPillContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.borderColor,
    this.padding,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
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
                stops: const <double>[0.0, 0.08],
                colors: <Color>[
                  tokens.borderTopHighlight,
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
class WorkingArcSpinner extends StatefulWidget {
  const WorkingArcSpinner({
    super.key,
    required this.size,
    required this.color,
  });

  final double size;
  final Color color;

  @override
  State<WorkingArcSpinner> createState() => _WorkingArcSpinnerState();
}

class _WorkingArcSpinnerState extends State<WorkingArcSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _controller.stop();
      _controller.value = 0.25;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            size: Size.square(widget.size),
            painter: _WorkingArcPainter(
              progress: disableAnimations ? 0.25 : _controller.value,
              color: widget.color,
              staticIndicator: disableAnimations,
            ),
          );
        },
      ),
    );
  }
}

class _WorkingArcPainter extends CustomPainter {
  const _WorkingArcPainter({
    required this.progress,
    required this.color,
    required this.staticIndicator,
  });

  final double progress;
  final Color color;
  final bool staticIndicator;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - 2) / 2;
    final trackPaint = Paint()
      ..color = color.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(center: center, radius: radius);
    if (staticIndicator) {
      canvas.drawArc(rect, -math.pi * 0.5, math.pi * 0.85, false, arcPaint);
      canvas.drawArc(rect, math.pi * 0.65, math.pi * 0.45, false, arcPaint);
    } else {
      final start = progress * math.pi * 2 - math.pi / 2;
      canvas.drawArc(rect, start, math.pi * 1.15, false, arcPaint);
    }
  }

  @override
  bool shouldRepaint(_WorkingArcPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.staticIndicator != staticIndicator;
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
    final tokens = AnywhereTokens.of(context);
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
          color: bg,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: tokens.borderTopHighlight.withValues(alpha: 0.25),
            width: 1,
          ),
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
    FfiMachineConnectionState.connected => LucideIcons.server,
    FfiMachineConnectionState.degraded => LucideIcons.triangleAlert,
    FfiMachineConnectionState.disconnected ||
    FfiMachineConnectionState.suspended =>
      LucideIcons.wifiOff,
    FfiMachineConnectionState.authPaused ||
    FfiMachineConnectionState.verifyingHostKey ||
    FfiMachineConnectionState.authenticating =>
      LucideIcons.shieldAlert,
    FfiMachineConnectionState.connectingJump ||
    FfiMachineConnectionState.connectingTarget ||
    FfiMachineConnectionState.handshaking =>
      LucideIcons.plugZap,
  };
}

Color machineStateColor(FfiMachineConnectionState state, AnywhereTokens tokens) {
  return switch (state) {
    FfiMachineConnectionState.connected => tokens.signalPositive,
    FfiMachineConnectionState.degraded ||
    FfiMachineConnectionState.connectingJump ||
    FfiMachineConnectionState.connectingTarget ||
    FfiMachineConnectionState.handshaking =>
      tokens.signalNeedsYou,
    FfiMachineConnectionState.disconnected ||
    FfiMachineConnectionState.suspended ||
    FfiMachineConnectionState.authPaused ||
    FfiMachineConnectionState.verifyingHostKey ||
    FfiMachineConnectionState.authenticating =>
      tokens.signalDanger,
  };
}

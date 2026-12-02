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

/// Flat matte grouped container with a crisp 1px hairline border and zero drop
/// shadows or glossy highlights.
class HerdrGroupCard extends StatelessWidget {
  const HerdrGroupCard({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(14)),
    this.borderColor,
    this.borderWidth = 1.0,
    this.backgroundColor,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? tokens.borderHairline,
          width: borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: ColoredBox(
          color: backgroundColor ?? tokens.bgSurface,
          child: child,
        ),
      ),
    );
  }
}

/// Matte amber pill signaling that an agent needs human attention.
class NeedsYouPill extends StatelessWidget {
  const NeedsYouPill({
    super.key,
    this.label = 'Needs you',
    this.compact = false,
  });

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5)
          : const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: tokens.signalNeedsYouBg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        label,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w600,
          color: tokens.signalNeedsYou,
          height: 1.15,
        ),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// Compact rounded amber pill showing the count of panes needing attention.
class AttentionCountPill extends StatelessWidget {
  const AttentionCountPill({
    super.key,
    required this.count,
  });

  final int count;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      label: '$count needs attention',
      child: Container(
        constraints: const BoxConstraints(minWidth: 22),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: tokens.signalNeedsYouBg,
          borderRadius: BorderRadius.circular(7),
        ),
        alignment: Alignment.center,
        child: Text(
          count > 99 ? '99+' : '$count',
          style: AnywhereTypography.microMeta(tokens).copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: tokens.signalNeedsYou,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// Miniature wireframe icon depicting a tab's real pane split tree.
///
/// When [filledFocused] is true (terminal header), the focused pane fills with
/// solid periwinkle while sibling panes draw clean hollow outlines. When false
/// (Spaces tab maps), the focused pane draws a subtle periwinkle tint. Any pane
/// awaiting attention renders a small amber corner dot.
class PaneMapIcon extends StatelessWidget {
  const PaneMapIcon({
    super.key,
    required this.tab,
    this.width = 24,
    this.height = 22,
    this.filledFocused = true,
    this.activeTab = true,
  });

  final FfiTabSnapshot? tab;
  final double width;
  final double height;
  final bool filledFocused;
  final bool activeTab;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final t = tab;
    final paneById = <String, FfiPaneSnapshot>{
      if (t != null)
        for (final p in t.panes) p.id: p,
    };

    return RepaintBoundary(
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: height,
          child: CustomPaint(
            size: Size(width, height),
            painter: _PaneMapPainter(
              root: t?.root,
              paneById: paneById,
              focusedPaneId: t?.focusedPane,
              tokens: tokens,
              filledFocused: filledFocused,
              activeTab: activeTab,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaneMapPainter extends CustomPainter {
  const _PaneMapPainter({
    required this.root,
    required this.paneById,
    required this.focusedPaneId,
    required this.tokens,
    required this.filledFocused,
    required this.activeTab,
  });

  final FfiLayoutNode? root;
  final Map<String, FfiPaneSnapshot> paneById;
  final String? focusedPaneId;
  final AnywhereTokens tokens;
  final bool filledFocused;
  final bool activeTab;

  @override
  void paint(Canvas canvas, Size size) {
    final node = root;
    if (node == null) {
      final inset = (Offset.zero & size).deflate(1.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(inset, const Radius.circular(3.5)),
        Paint()
          ..color = tokens.fgMuted.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      return;
    }
    _paintNode(canvas, node, Offset.zero & size);
  }

  void _paintNode(Canvas canvas, FfiLayoutNode node, Rect rect) {
    if (rect.width <= 1 || rect.height <= 1) return;
    if (node.kind == FfiLayoutNodeKind.block || node.children.isEmpty) {
      final pane = paneById[node.id];
      final needs = pane != null && paneNeedsAttention(pane);
      final focused =
          activeTab && (pane?.id == focusedPaneId || (pane?.focused ?? false));
      final inset = rect.deflate(1.0);
      if (inset.width <= 1 || inset.height <= 1) return;
      final rrect = RRect.fromRectAndRadius(inset, const Radius.circular(3.0));

      if (focused) {
        if (filledFocused) {
          canvas.drawRRect(rrect, Paint()..color = tokens.signalDone);
        } else {
          canvas.drawRRect(
            rrect,
            Paint()..color = tokens.signalDone.withValues(alpha: 0.22),
          );
          canvas.drawRRect(
            rrect,
            Paint()
              ..color = tokens.signalDone
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.25,
          );
        }
      } else {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = tokens.fgMuted.withValues(alpha: activeTab ? 0.65 : 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }

      if (needs && inset.width >= 6 && inset.height >= 6) {
        final dotRadius = inset.width >= 10 ? 2.1 : 1.6;
        final center = Offset(
          inset.right - dotRadius - 1.5,
          inset.top + dotRadius + 1.5,
        );
        canvas.drawCircle(center, dotRadius, Paint()..color = tokens.signalNeedsYou);
      }
      return;
    }

    if (node.kind == FfiLayoutNodeKind.stack) {
      final active =
          node.children.where((c) => c.id == node.activeChild).firstOrNull ??
              node.children.first;
      _paintNode(canvas, active, rect);
      return;
    }

    final count = node.children.length;
    if (node.kind == FfiLayoutNodeKind.row) {
      final childW = rect.width / count;
      for (var i = 0; i < count; i++) {
        _paintNode(
          canvas,
          node.children[i],
          Rect.fromLTWH(rect.left + i * childW, rect.top, childW, rect.height),
        );
      }
    } else {
      final childH = rect.height / count;
      for (var i = 0; i < count; i++) {
        _paintNode(
          canvas,
          node.children[i],
          Rect.fromLTWH(rect.left, rect.top + i * childH, rect.width, childH),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PaneMapPainter oldDelegate) {
    return oldDelegate.root != root ||
        oldDelegate.focusedPaneId != focusedPaneId ||
        oldDelegate.tokens != tokens ||
        oldDelegate.filledFocused != filledFocused ||
        oldDelegate.activeTab != activeTab;
  }
}

/// Interactive icon control enforcing a minimum 48x48dp hit target with clean
/// flat matte styling and zero drop shadows or specular highlights.
class InstrumentIconButton extends StatelessWidget {
  const InstrumentIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconSize = 20,
    this.visualSize = 36,
    this.active = false,
    this.accentColor,
    this.iconColor,
    this.filled = false,
    this.fillColor,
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
  final Color? iconColor;
  final bool filled;
  final Color? fillColor;
  final bool circular;
  final Color? badgeDotColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(circular ? 999 : 10);
    final resolvedAccent = accentColor ?? tokens.signalDone;
    final bgColor = filled
        ? (fillColor ?? tokens.bgSurface)
        : (active ? tokens.bgSurfaceRaised : Colors.transparent);
    final borderColor = (filled && isLight)
        ? tokens.borderHairline
        : Colors.transparent;
    final fgColor = !enabled
        ? tokens.fgMuted.withValues(alpha: 0.5)
        : (active ? resolvedAccent : (iconColor ?? tokens.fgPrimary));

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
                        border: borderColor != Colors.transparent
                            ? Border.all(color: borderColor, width: 1)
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

/// Matte flat pill container with a 1px hairline border and no blur filter.
class GlassPillContainer extends StatelessWidget {
  const GlassPillContainer({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.backgroundColor,
    this.borderColor,
    this.padding,
    this.elevated = false,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? backgroundColor;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final body = padding != null ? Padding(padding: padding!, child: child) : child;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor ?? tokens.bgSurface,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? tokens.borderHairline,
          width: 1,
        ),
        boxShadow: elevated
            ? <BoxShadow>[
                BoxShadow(
                  color: (isLight ? tokens.fgPrimary : Colors.black)
                      .withValues(alpha: isLight ? 0.08 : 0.28),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: body,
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
          width: size * 0.56,
          height: size * 0.56,
          decoration: BoxDecoration(
            color: tokens.signalNeedsYou,
            shape: BoxShape.circle,
          ),
        ),
      FfiInboxBucket.done => Container(
          width: size * 0.5,
          height: size * 0.5,
          decoration: BoxDecoration(
            color: unread ? tokens.signalDone : Colors.transparent,
            shape: BoxShape.circle,
            border: unread
                ? null
                : Border.all(color: tokens.signalDone, width: 1.5),
          ),
        ),
      FfiInboxBucket.working => WorkingArcSpinner(
          size: size,
          color: tokens.signalWorking,
        ),
      FfiInboxBucket.idle => Container(
          width: size * 0.5,
          height: size * 0.5,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: tokens.fgMuted, width: 1.5),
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

/// Flat solid Space identity tile displaying a user-chosen emoji when present
/// or a bold single-letter uppercase monogram otherwise.
class SpaceIdentityTile extends StatelessWidget {
  const SpaceIdentityTile({
    super.key,
    required this.name,
    required this.color,
    this.emoji,
    this.size = 34,
    this.radius = 8,
  });

  final String name;
  final FfiSpaceColor color;
  final String? emoji;
  final double size;
  final double radius;

  static String monogramFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bg = AnywhereTokens.resolveSpaceColor(color);
    final onTileColor = bg.computeLuminance() > 0.62
        ? AnywhereTokens.paper.fgPrimary
        : Colors.white;
    final customEmoji = emoji?.trim();
    final hasEmoji = customEmoji != null && customEmoji.isNotEmpty;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(radius),
        ),
        alignment: Alignment.center,
        child: Text(
          hasEmoji ? customEmoji : monogramFor(name),
          style: TextStyle(
            fontFamily: AnywhereTypography.uiFontFamily,
            fontFamilyFallback: AnywhereTypography.uiFontFallback,
            fontSize: hasEmoji ? size * 0.50 : size * 0.46,
            fontWeight: FontWeight.w700,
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

bool paneNeedsAttention(FfiPaneSnapshot pane) =>
    pane.status == 'blocked' || pane.status == 'error';

bool isShellPaneName(String? name) {
  final lower = (name ?? '').trim().toLowerCase();
  return lower == 'zsh' ||
      lower == 'bash' ||
      lower == 'sh' ||
      lower == 'fish' ||
      lower == 'shell' ||
      lower == 'terminal';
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

FfiSpaceSnapshot? resolveSpaceById(FfiAppSnapshot? snapshot, String? spaceId) {
  if (snapshot == null || spaceId == null) return null;
  for (final space in snapshot.spaces) {
    if (space.id == spaceId) return space;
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
    FfiMachineConnectionState.connected => LucideIcons300.monitor,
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

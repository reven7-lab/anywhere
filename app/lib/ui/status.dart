import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../bridge/types.dart';
import '../core/snapshot_queries.dart';
import '../theme/anywhere_theme.dart';
import '../theme/instrument_spinner.dart';
import '../l10n/l10n.dart';
import 'motion.dart';

/// Space identity mark: the user's emoji when set, otherwise a small rounded
/// square in the Space colour, centred in a [size] box so rows stay aligned.
class SpaceIdentityTile extends StatelessWidget {
  const SpaceIdentityTile({
    super.key,
    required this.name,
    required this.color,
    this.emoji,
    this.size = 20,
    this.radius = 3,
  });

  final String name;
  final FfiSpaceColor color;
  final String? emoji;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final customEmoji = emoji?.trim();
    final hasEmoji = customEmoji != null && customEmoji.isNotEmpty;
    final swatch = (size * 0.5).clamp(8.0, 12.0);

    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size,
        child: Center(
          child: hasEmoji
              ? Text(
                  customEmoji,
                  style: TextStyle(fontSize: size * 0.7, height: 1.0),
                  maxLines: 1,
                )
              : Container(
                  width: swatch,
                  height: swatch,
                  decoration: BoxDecoration(
                    color: AnywhereTokens.resolveSpaceColor(color),
                    borderRadius: BorderRadius.circular(radius),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Four-state agent signal indicator (Needs you, Done, Working, Idle).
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

  static String semanticLabelForBucket(
    AppLocalizations l10n,
    FfiInboxBucket bucket,
  ) {
    return switch (bucket) {
      FfiInboxBucket.needsYou => l10n.uiNeedsAttention,
      FfiInboxBucket.done => l10n.statusDone,
      FfiInboxBucket.working => l10n.statusWorking,
      FfiInboxBucket.idle => l10n.statusIdle,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final motion = Motion.of(context);
    final Widget glyph = switch (bucket) {
      FfiInboxBucket.needsYou => _BreathingHalo(
        size: size,
        color: tokens.signalNeedsYou,
      ),
      FfiInboxBucket.done => Icon(
        LucideIcons300.check,
        size: size,
        color: unread ? tokens.signalDone : tokens.signalDone.withValues(alpha: 0.7),
      ),
      FfiInboxBucket.working => InstrumentSpinner(
        size: size * 0.9,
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

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: motion.short,
        reverseDuration: motion.exitOf(motion.short),
        switchInCurve: Motion.enter,
        switchOutCurve: Motion.exit,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
            child: child,
          ),
        ),
        child: Semantics(
          key: ValueKey<FfiInboxBucket>(bucket),
          label: semanticLabelForBucket(context.l10n, bucket),
          child: Center(child: glyph),
        ),
      ),
    );
  }
}

/// Amber dot whose soft halo breathes a few times when it appears, then rests,
/// so a new request is noticed without the list pulsing forever.
class _BreathingHalo extends StatefulWidget {
  const _BreathingHalo({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  State<_BreathingHalo> createState() => _BreathingHaloState();
}

class _BreathingHaloState extends State<_BreathingHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.of(context).reduced) {
      _controller.stop();
      _controller.value = 0;
    } else if (!_controller.isAnimating && _controller.value == 0) {
      // Three 1.6s breaths: out and back is one breath.
      _controller.repeat(reverse: true, count: 6);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Motion.change.transform(_controller.value);
        return Container(
          width: size * (0.86 + 0.14 * t),
          height: size * (0.86 + 0.14 * t),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.22 - 0.1 * t),
          ),
          alignment: Alignment.center,
          child: Container(
            width: size * 0.5,
            height: size * 0.5,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}

/// Burnished amber pill signaling that an agent needs human attention.
class NeedsYouPill extends StatelessWidget {
  const NeedsYouPill({
    super.key,
    this.label,
    this.compact = false,
  });

  /// Defaults to the localized "Needs you".
  final String? label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5)
          : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.signalNeedsYouBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (!compact) ...<Widget>[
            Container(
              width: 5.5,
              height: 5.5,
              decoration: BoxDecoration(
                color: tokens.signalNeedsYou,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label ?? context.l10n.statusNeedsYou,
              style: AnywhereTypography.microMeta(tokens).copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: tokens.signalNeedsYou,
                height: 1.15,
              ),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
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
      label: context.l10n.uiAttentionCount(count),
      child: Container(
        constraints: const BoxConstraints(minWidth: 20),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: tokens.badgeFill,
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: Alignment.center,
        child: Text(
          count > 99 ? '99+' : '$count',
          style: AnywhereTypography.microMeta(tokens).copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: tokens.badgeForeground,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}

/// Compact solid-tile layout glyph depicting a tab's real pane split tree
/// with per-pane semantic state fills.
class PaneMapIcon extends StatelessWidget {
  const PaneMapIcon({
    super.key,
    required this.tab,
    this.width = 22,
    this.height = 17,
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

  FfiLayoutNode _unwrapSingle(FfiLayoutNode node) {
    var current = node;
    while (current.kind != FfiLayoutNodeKind.block &&
        current.children.isNotEmpty) {
      if (current.kind == FfiLayoutNodeKind.stack) {
        current = current.children
                .where((c) => c.id == current.activeChild)
                .firstOrNull ??
            current.children.first;
      } else if (current.children.length == 1) {
        current = current.children.first;
      } else {
        break;
      }
    }
    return current;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final node = root;
    if (node == null) {
      _paintSingleTerminalGlyph(canvas, Offset.zero & size, null);
      return;
    }
    final normalized = _unwrapSingle(node);
    if (normalized.kind == FfiLayoutNodeKind.block ||
        normalized.children.isEmpty) {
      _paintSingleTerminalGlyph(
        canvas,
        Offset.zero & size,
        paneById[normalized.id],
      );
      return;
    }
    _paintNode(canvas, normalized, Offset.zero & size);
  }

  void _paintSingleTerminalGlyph(
    Canvas canvas,
    Rect rect,
    FfiPaneSnapshot? pane,
  ) {
    final inset = rect.deflate(0.75);
    if (inset.width <= 2 || inset.height <= 2) return;
    final needs = pane != null && paneNeedsAttention(pane);
    final working = pane?.status == 'working';
    final done = pane?.status == 'done';
    final focused =
        activeTab && (pane?.id == focusedPaneId || (pane?.focused ?? false));

    final Color accent = needs
        ? tokens.signalNeedsYou
        : working
            ? tokens.signalWorking
            : done
                ? tokens.signalDone
                : focused
                    ? tokens.fgPrimary
                    : tokens.fgMuted;

    final Color bgFill = needs
        ? tokens.signalNeedsYou.withValues(alpha: tokens.isLight ? 0.18 : 0.24)
        : working
            ? tokens.signalWorking.withValues(alpha: tokens.isLight ? 0.18 : 0.24)
            : done
                ? tokens.signalDone.withValues(alpha: tokens.isLight ? 0.18 : 0.24)
                : focused
                    ? tokens.fgPrimary.withValues(
                        alpha: filledFocused ? 0.18 : 0.12,
                      )
                    : tokens.bgSurfaceHover;

    final rrect = RRect.fromRectAndRadius(inset, const Radius.circular(3.0));
    canvas.drawRRect(rrect, Paint()..color = bgFill);

    // Subtle miniature terminal prompt lines inside the single-pane tile.
    final lineH = (inset.height * 0.15).clamp(1.3, 2.0);
    final padX = inset.width * 0.20;
    final y1 = inset.top + inset.height * 0.34;
    final y2 = inset.top + inset.height * 0.62;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          inset.left + padX,
          y1,
          inset.width * 0.44,
          lineH,
        ),
        Radius.circular(lineH),
      ),
      Paint()..color = accent.withValues(alpha: activeTab ? 0.95 : 0.65),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          inset.left + padX,
          y2,
          inset.width * 0.28,
          lineH,
        ),
        Radius.circular(lineH),
      ),
      Paint()..color = accent.withValues(alpha: activeTab ? 0.45 : 0.32),
    );
  }

  void _paintNode(Canvas canvas, FfiLayoutNode node, Rect rect) {
    if (rect.width <= 1 || rect.height <= 1) return;
    if (node.kind == FfiLayoutNodeKind.block || node.children.isEmpty) {
      final pane = paneById[node.id];
      final needs = pane != null && paneNeedsAttention(pane);
      final working = pane?.status == 'working';
      final done = pane?.status == 'done';
      final focused =
          activeTab && (pane?.id == focusedPaneId || (pane?.focused ?? false));

      final inset = rect.deflate(1.0);
      if (inset.width <= 1 || inset.height <= 1) return;
      final rrect = RRect.fromRectAndRadius(inset, const Radius.circular(2.2));

      final Color tileColor;
      if (needs) {
        tileColor = tokens.signalNeedsYou.withValues(
          alpha: activeTab ? 0.95 : 0.72,
        );
      } else if (working) {
        tileColor = tokens.signalWorking.withValues(
          alpha: activeTab ? 0.92 : 0.68,
        );
      } else if (focused) {
        tileColor = tokens.fgPrimary.withValues(
          alpha: filledFocused ? 0.92 : 0.8,
        );
      } else if (done) {
        tileColor = tokens.signalDone.withValues(
          alpha: tokens.isLight ? 0.55 : 0.6,
        );
      } else {
        tileColor = tokens.borderTopHighlight;
      }

      canvas.drawRRect(rrect, Paint()..color = tileColor);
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

/// Crisp solid semantic status dot without glow.
class InstrumentStatusDot extends StatelessWidget {
  const InstrumentStatusDot({
    super.key,
    required this.color,
    this.size = 8,
  });

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

/// Localized label for a Machine connection [state].
String machineStateLabel(
  AppLocalizations l10n,
  FfiMachineConnectionState state,
) {
  return switch (state) {
    FfiMachineConnectionState.connected => l10n.machinesStateConnected,
    FfiMachineConnectionState.degraded => l10n.machinesStateDegraded,
    FfiMachineConnectionState.authPaused => l10n.machinesStateAuthPaused,
    FfiMachineConnectionState.suspended => l10n.machinesStateSuspended,
    FfiMachineConnectionState.connectingJump =>
      l10n.machinesStateConnectingJump,
    FfiMachineConnectionState.connectingTarget => l10n.machinesStateConnecting,
    FfiMachineConnectionState.verifyingHostKey =>
      l10n.machinesStateVerifyingHostKey,
    FfiMachineConnectionState.authenticating =>
      l10n.machinesStateAuthenticating,
    FfiMachineConnectionState.handshaking => l10n.machinesStateHandshaking,
    FfiMachineConnectionState.disconnected => l10n.machinesStateOffline,
  };
}

/// Spinning arc while a Machine is connecting; solid semantic dot otherwise.
class MachineStateIndicator extends StatelessWidget {
  const MachineStateIndicator({
    super.key,
    required this.state,
    this.dotSize = 8,
    this.spinnerSize = 12,
  });

  final FfiMachineConnectionState state;
  final double dotSize;
  final double spinnerSize;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final color = tokens.colorForMachineState(state);
    if (isMachineConnecting(state)) {
      return InstrumentSpinner(size: spinnerSize, color: color);
    }
    return InstrumentStatusDot(color: color, size: dotSize);
  }
}

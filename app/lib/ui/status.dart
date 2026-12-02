import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../bridge/types.dart';
import '../core/snapshot_queries.dart';
import '../theme/anywhere_theme.dart';
import '../theme/instrument_spinner.dart';

/// Anodized enamel Space identity tile displaying a user-chosen emoji when
/// present or a crisp single-letter uppercase monogram with subtle micro-gradient
/// and inner specular rim.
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
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bg = AnywhereTokens.resolveSpaceColor(color);
    final topStop = Color.lerp(bg, Colors.white, 0.14)!;
    final bottomStop = Color.lerp(bg, Colors.black, 0.14)!;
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
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[topStop, bottomStop],
          ),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.24),
            width: 0.75,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: bg.withValues(alpha: 0.24),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          hasEmoji ? customEmoji : monogramFor(name),
          style: TextStyle(
            fontFamily: AnywhereTypography.uiFontFamily,
            fontFamilyFallback: AnywhereTypography.uiFontFallback,
            fontSize: hasEmoji ? size * 0.50 : size * 0.45,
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
      FfiInboxBucket.working => InstrumentSpinner(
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

/// Burnished amber pill signaling that an agent needs human attention.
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
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: tokens.signalNeedsYou.withValues(alpha: 0.34),
          width: 0.85,
        ),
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
              label,
              style: AnywhereTypography.microMeta(tokens).copyWith(
                fontSize: compact ? 11 : 11.5,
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
      label: '$count needs attention',
      child: Container(
        constraints: const BoxConstraints(minWidth: 24),
        padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
        decoration: BoxDecoration(
          color: tokens.signalNeedsYouBg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: tokens.signalNeedsYou.withValues(alpha: 0.34),
            width: 0.85,
          ),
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
            : (focused || done)
                ? tokens.signalDone
                : tokens.fgMuted;

    final Color bgFill = needs
        ? tokens.signalNeedsYou.withValues(alpha: tokens.isLight ? 0.18 : 0.24)
        : working
            ? tokens.signalWorking.withValues(alpha: tokens.isLight ? 0.18 : 0.24)
            : (focused || done)
                ? tokens.signalDone.withValues(
                    alpha: filledFocused
                        ? (tokens.isLight ? 0.22 : 0.28)
                        : (tokens.isLight ? 0.16 : 0.22),
                  )
                : (tokens.isLight
                    ? const Color(0xFFE2E6F0)
                    : const Color(0xFF283145));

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
        tileColor = tokens.signalDone.withValues(
          alpha: filledFocused ? 0.96 : 0.85,
        );
      } else if (done) {
        tileColor = tokens.signalDone.withValues(
          alpha: tokens.isLight ? 0.48 : 0.54,
        );
      } else {
        tileColor = tokens.isLight
            ? const Color(0xFFCCD2E0)
            : const Color(0xFF39445B);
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

/// Maps agent/terminal status strings into semantic design tokens.
Color statusColorFor(String? status, AnywhereTokens tokens) {
  return switch (status) {
    'blocked' || 'error' => tokens.signalNeedsYou,
    'done' => tokens.signalDone,
    'working' => tokens.signalWorking,
    _ => tokens.fgMuted,
  };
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

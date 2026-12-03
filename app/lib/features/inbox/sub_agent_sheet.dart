import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../terminal/terminal_canvas.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../../l10n/l10n.dart';

/// Opens the Sub-agent Peek / Keep / Park bottom sheet for a parent Inbox item.
Future<void> showSubAgentPeekSheet(
  BuildContext context, {
  required AnywhereController controller,
  required FfiInboxItem parentItem,
}) {
  return showHerdrSheet<void>(
    context: context,
    builder: (sheetCtx) => SubAgentPeekSheet(
      controller: controller,
      parentItem: parentItem,
    ),
  ).whenComplete(() {
    if (controller.snapshot?.peekingTerminal != null) {
      unawaited(controller.client.subAgentClearPeek());
    }
  });
}

/// Matte bottom sheet displaying child Sub-agents with live Peek output preview
/// and one-tap Keep / Park controls.
class SubAgentPeekSheet extends StatefulWidget {
  const SubAgentPeekSheet({
    super.key,
    required this.controller,
    required this.parentItem,
  });

  final AnywhereController controller;
  final FfiInboxItem parentItem;

  @override
  State<SubAgentPeekSheet> createState() => _SubAgentPeekSheetState();
}

class _SubAgentPeekSheetState extends State<SubAgentPeekSheet> {
  String? _peekingQualified;
  final Set<String> _parked = <String>{};
  final Set<String> _kept = <String>{};

  Future<void> _peek(FfiInboxSubAgent sub) async {
    HapticFeedback.selectionClick();
    if (_peekingQualified == sub.qualifiedTerminal) {
      setState(() => _peekingQualified = null);
      await widget.controller.client.subAgentClearPeek();
      return;
    }
    setState(() => _peekingQualified = sub.qualifiedTerminal);
    await widget.controller.client.subAgentPeek(
      qualifiedTerminal: sub.qualifiedTerminal,
    );
    await widget.controller.showTerminal(
      sub.machineId,
      sub.terminalAddr,
      cols: 80,
      rows: 16,
    );
  }

  Future<void> _keep(FfiInboxSubAgent sub) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.subAgentKeep(
      qualifiedTerminal: sub.qualifiedTerminal,
      placement: FfiKeepPlacement.splitRight,
    );
    if (mounted) {
      setState(() => _kept.add(sub.qualifiedTerminal));
    }
  }

  Future<void> _park(FfiInboxSubAgent sub) async {
    HapticFeedback.mediumImpact();
    await widget.controller.client.subAgentPark(
      qualifiedTerminal: sub.qualifiedTerminal,
    );
    if (mounted) {
      setState(() {
        _parked.add(sub.qualifiedTerminal);
        if (_peekingQualified == sub.qualifiedTerminal) {
          _peekingQualified = null;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final subs = widget.parentItem.subAgents;

    return HerdrSheetFrame(
      title: context.l10n.subAgentCount(subs.length),
      subtitle: widget.parentItem.title,
      closeTooltip: context.l10n.subAgentClose,
      showHeaderDivider: false,
      maxHeightFactor: 0.78,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: subs.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final sub = subs[index];
            final isPeeking = _peekingQualified == sub.qualifiedTerminal;
            final isKept = sub.kept || _kept.contains(sub.qualifiedTerminal);
            final isParked = _parked.contains(sub.qualifiedTerminal);
            final needsYou = sub.bucket == FfiInboxBucket.needsYou;

            return HerdrGroupCard(
              borderColor:
                  needsYou ? tokens.signalNeedsYou : tokens.borderHairline,
              borderWidth: needsYou ? 1.5 : 1.0,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: tokens.bgSurfaceRaised,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons300.bot,
                            size: 15,
                            color: tokens.fgSecondary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                sub.name,
                                style: AnywhereTypography.cardPrimary(
                                  tokens,
                                ).copyWith(fontSize: 14.5),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${sub.program.name} · ${sub.terminalAddr}',
                                style: AnywhereTypography.microMeta(tokens),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isKept)
                          _statusBadge(
                            tokens,
                            context.l10n.subAgentKept,
                            tokens.signalPositive,
                          )
                        else if (isParked)
                          _statusBadge(
                            tokens,
                            context.l10n.subAgentParked,
                            tokens.fgMuted,
                          )
                        else
                          _subAgentTrailingStatus(tokens, sub.bucket),
                      ],
                    ),
                    if (isPeeking) ...<Widget>[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          height: 120,
                          decoration: BoxDecoration(
                            color: tokens.bgTerminal,
                            border: Border.all(color: tokens.borderHairline),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          child: TerminalCanvasView(
                            controller: widget.controller,
                            machineId: sub.machineId,
                            terminalAddr: sub.terminalAddr,
                            overrideFontSize: 10.5,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        _SubAgentActionButton(
                          icon: isPeeking
                              ? LucideIcons300.eyeOff
                              : LucideIcons300.eye,
                          label: context.l10n.subAgentPeek,
                          active: isPeeking,
                          onTap: () => unawaited(_peek(sub)),
                        ),
                        const SizedBox(width: 8),
                        _SubAgentActionButton(
                          icon: LucideIcons300.squareSplitHorizontal,
                          label: context.l10n.subAgentKeep,
                          active: isKept,
                          onTap: () => unawaited(_keep(sub)),
                        ),
                        const SizedBox(width: 8),
                        _SubAgentActionButton(
                          icon: LucideIcons300.archive,
                          label: context.l10n.subAgentPark,
                          active: isParked,
                          onTap: () => unawaited(_park(sub)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _subAgentTrailingStatus(AnywhereTokens tokens, FfiInboxBucket bucket) {
    return switch (bucket) {
      FfiInboxBucket.needsYou => const NeedsYouPill(compact: true),
      FfiInboxBucket.done ||
      FfiInboxBucket.working =>
        StatusGlyph(bucket: bucket, size: 14),
      FfiInboxBucket.idle => const SizedBox.shrink(),
    };
  }

  Widget _statusBadge(AnywhereTokens tokens, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tokens.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SubAgentActionButton extends StatelessWidget {
  const _SubAgentActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final fg = tokens.fgPrimary;
    final bg = active ? tokens.navIndicator : tokens.bgSurfaceRaised;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Container(
                height: 36,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: active ? tokens.fgPrimary : tokens.borderHairline,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(icon, size: 14, color: fg),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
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

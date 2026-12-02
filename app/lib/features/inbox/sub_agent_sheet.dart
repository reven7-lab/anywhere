import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../terminal/terminal_canvas.dart';
import '../../theme/anywhere_theme.dart';
import '../shell/instrument_widgets.dart';

/// Opens the Sub-agent Peek / Keep / Park bottom sheet for a parent Inbox item.
Future<void> showSubAgentPeekSheet(
  BuildContext context, {
  required AnywhereController controller,
  required FfiInboxItem parentItem,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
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

/// Bottom sheet displaying child Sub-agents with live Peek output preview and
/// one-tap Keep / Park controls.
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
    final isLight = FluentElevation.isLight(context);
    final subs = widget.parentItem.subAgents;

    return GlassPillContainer(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      blurSigma: 24,
      elevated: false,
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.78,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: tokens.fgMuted.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons300.bot,
                      size: 18,
                      color: tokens.signalDone,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Sub-agents (${subs.length})',
                            style: AnywhereTypography.cardPrimary(tokens)
                                .copyWith(
                              fontFeatures: AnywhereTypography.tabular,
                            ),
                          ),
                          Text(
                            widget.parentItem.title,
                            style: AnywhereTypography.microMeta(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    InstrumentIconButton(
                      icon: LucideIcons300.x,
                      tooltip: 'Close sub-agents',
                      onPressed: () => Navigator.of(context).pop(),
                      filled: true,
                      visualSize: 34,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: subs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final sub = subs[index];
                      final isPeeking =
                          _peekingQualified == sub.qualifiedTerminal;
                      final isKept =
                          sub.kept || _kept.contains(sub.qualifiedTerminal);
                      final isParked = _parked.contains(sub.qualifiedTerminal);
                      final needsYou = sub.bucket == FfiInboxBucket.needsYou;

                      return FluentSurfaceCard(
                        borderRadius: BorderRadius.circular(14),
                        backgroundColor: tokens.bgSurfaceRaised.withValues(
                          alpha: isLight ? 0.85 : 0.92,
                        ),
                        borderColor: needsYou
                            ? tokens.signalNeedsYou.withValues(alpha: 0.45)
                            : tokens.borderHairline,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  if (needsYou) ...<Widget>[
                                    FluentAccentPill(
                                      color: tokens.signalNeedsYou,
                                      height: 18,
                                    ),
                                    const SizedBox(width: 8),
                                  ],
                                  StatusGlyph(bucket: sub.bucket, size: 14),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          sub.name,
                                          style: AnywhereTypography.cardPrimary(
                                            tokens,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '${sub.program.name} · ${sub.terminalAddr} · ${sub.status}',
                                          style: AnywhereTypography.microMeta(
                                            tokens,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isKept)
                                    _statusChip(
                                      tokens,
                                      'Kept',
                                      tokens.signalPositive,
                                    ),
                                  if (isParked)
                                    _statusChip(
                                      tokens,
                                      'Parked',
                                      tokens.fgMuted,
                                    ),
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
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      6,
                                      8,
                                      6,
                                    ),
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
                                    label: 'Peek',
                                    active: isPeeking,
                                    onTap: () => unawaited(_peek(sub)),
                                  ),
                                  const SizedBox(width: 8),
                                  _SubAgentActionButton(
                                    icon: LucideIcons300.squareSplitHorizontal,
                                    label: 'Keep',
                                    active: isKept,
                                    onTap: () => unawaited(_keep(sub)),
                                  ),
                                  const SizedBox(width: 8),
                                  _SubAgentActionButton(
                                    icon: LucideIcons300.archive,
                                    label: 'Park',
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
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusChip(AnywhereTokens tokens, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        text,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          color: color,
          fontSize: 11,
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
    final fg = active ? tokens.signalDone : tokens.fgPrimary;
    final bg = active
        ? tokens.signalDone.withValues(alpha: 0.14)
        : tokens.bgSurface;
    final border = active
        ? tokens.signalDone.withValues(alpha: 0.45)
        : tokens.borderHairline;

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
                  border: Border.all(color: border),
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

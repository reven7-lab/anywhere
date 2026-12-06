import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'sub_agent_sheet.dart';
import '../../l10n/l10n.dart';

export '../../core/snapshot_queries.dart' show OpenTerminalCallback;

/// Agent Inbox body: flat priority sections of agent rows (status glyph,
/// task title, mono provenance), swipe detents, long-press actions and
/// Sub-agent Peek. The shell owns the header and the Jump pill.
class InboxView extends StatelessWidget {
  const InboxView({
    super.key,
    required this.controller,
    required this.onOpenTerminal,
    this.onBrowseSpaces,
    this.horizontalGutter = 20.0,
    this.bottomClearance = 104.0,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onOpenTerminal;
  final VoidCallback? onBrowseSpaces;
  final double horizontalGutter;
  final double bottomClearance;

  Future<void> _openItem(FfiInboxItem item) async {
    await controller.openInboxItem(item);
    onOpenTerminal(item.machineId, item.terminalAddr, item.paneId);
  }

  Future<void> _showItemActionSheet(
    BuildContext context,
    FfiInboxItem item,
  ) async {
    final tokens = AnywhereTokens.of(context);
    final resolved = resolvePaneById(controller.snapshot, item.paneId);
    final isSettled = resolved?.tab.settled ?? false;

    await showHerdrSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return HerdrSheetFrame(
          title: item.title,
          showCloseButton: false,
          showHeaderDivider: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                HerdrActionTile(
                  icon: item.pinned
                      ? LucideIcons300.pinOff
                      : LucideIcons300.pin,
                  label: item.pinned
                      ? sheetCtx.l10n.inboxUnpin
                      : sheetCtx.l10n.inboxPin,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.client.togglePinned(
                      qualifiedTerminal: item.qualifiedTerminal,
                      pinned: !item.pinned,
                    );
                  },
                ),
                HerdrActionTile(
                  icon: item.unread
                      ? LucideIcons300.mailOpen
                      : LucideIcons300.mail,
                  label: item.unread
                      ? sheetCtx.l10n.inboxMarkRead
                      : sheetCtx.l10n.inboxMarkUnread,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    if (item.unread) {
                      await controller.client.markSeen(
                        qualifiedTerminal: item.qualifiedTerminal,
                      );
                    } else {
                      await controller.client.markUnread(
                        qualifiedTerminal: item.qualifiedTerminal,
                      );
                    }
                  },
                ),
                HerdrActionTile(
                  icon: isSettled
                      ? LucideIcons300.archiveRestore
                      : LucideIcons300.archive,
                  label: isSettled
                      ? sheetCtx.l10n.inboxWakeTab
                      : sheetCtx.l10n.inboxSettleTab,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.client.toggleSettled(tabId: item.tabId);
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.octagonX,
                  label: sheetCtx.l10n.inboxInterruptEsc,
                  accentColor: tokens.signalNeedsYou,
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    HapticFeedback.mediumImpact();
                    await controller.client.interruptTerminal(
                      machineId: item.machineId,
                      terminalAddr: item.terminalAddr,
                    );
                  },
                ),
                if (item.subAgents.isNotEmpty)
                  HerdrActionTile(
                    icon: LucideIcons300.bot,
                    label: sheetCtx.l10n.inboxPeekSubAgents(
                      item.subAgents.length,
                    ),
                    accentColor: tokens.signalDone,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(
                        showSubAgentPeekSheet(
                          context,
                          controller: controller,
                          parentItem: item,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FfiAppSnapshot?>(
      valueListenable: controller.snapshotListenable,
      builder: (context, snapshot, _) {
        final tokens = AnywhereTokens.of(context);
        final inbox = snapshot?.inbox;
        final sortMode = inbox?.sortMode ?? FfiInboxSortMode.priority;
        final idleCollapsed = snapshot?.idleCollapsed ?? false;

        return CustomScrollView(
          slivers: <Widget>[
            if (inbox == null ||
                (inbox.pinned.isEmpty && inbox.sections.isEmpty))
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalGutter,
                    32,
                    horizontalGutter,
                    bottomClearance,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: tokens.bgSurface,
                              shape: BoxShape.circle,
                              border: Border.all(color: tokens.borderHairline),
                            ),
                            alignment: Alignment.center,
                            child: ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.inbox,
                                size: 24,
                                color: tokens.fgSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            context.l10n.inboxEmptyTitle,
                            style: AnywhereTypography.cardPrimary(
                              tokens,
                            ).copyWith(fontSize: 16, fontWeight: FontWeight.w600),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.l10n.inboxEmptyBody,
                            style: AnywhereTypography.cardSecondary(
                              tokens,
                            ).copyWith(height: 1.45),
                            textAlign: TextAlign.center,
                          ),
                          if (onBrowseSpaces != null) ...<Widget>[
                            const SizedBox(height: 20),
                            OutlinedButton.icon(
                              style: instrumentSecondaryButtonStyle(
                                context,
                                borderColor: tokens.borderHairline,
                              ),
                              onPressed: onBrowseSpaces,
                              icon: const Icon(LucideIcons300.layers, size: 16),
                              label: Text(context.l10n.inboxEmptyAction),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              )
            else ...<Widget>[
              if (inbox.pinned.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildSectionBlock(
                    context,
                    snapshot: snapshot,
                    tokens: tokens,
                    title: context.l10n.statusPinned,
                    items: inbox.pinned,
                    urgent: false,
                    isFirst: true,
                    showSpaceInRow: sortMode == FfiInboxSortMode.priority,
                    collapsible: false,
                    collapsed: false,
                  ),
                ),
              for (var sIdx = 0; sIdx < inbox.sections.length; sIdx++)
                SliverToBoxAdapter(
                  child: _buildSectionBlock(
                    context,
                    snapshot: snapshot,
                    tokens: tokens,
                    title: sortMode == FfiInboxSortMode.priority
                        ? _bucketTitle(
                            context.l10n,
                            inbox.sections[sIdx].bucket,
                          )
                        : inbox.sections[sIdx].label,
                    items: inbox.sections[sIdx].items,
                    urgent:
                        sortMode == FfiInboxSortMode.priority &&
                        inbox.sections[sIdx].bucket == FfiInboxBucket.needsYou,
                    isFirst: inbox.pinned.isEmpty && sIdx == 0,
                    showSpaceInRow: sortMode == FfiInboxSortMode.priority,
                    collapsible:
                        sortMode == FfiInboxSortMode.priority &&
                        inbox.sections[sIdx].bucket == FfiInboxBucket.idle,
                    collapsed:
                        sortMode == FfiInboxSortMode.priority &&
                        inbox.sections[sIdx].bucket == FfiInboxBucket.idle &&
                        idleCollapsed,
                    onToggleCollapse: () => unawaited(
                      controller.client.setIdleCollapsed(
                        collapsed: !idleCollapsed,
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: SizedBox(height: bottomClearance)),
            ],
          ],
        );
      },
    );
  }

  static String _bucketTitle(AppLocalizations l10n, FfiInboxBucket bucket) {
    return switch (bucket) {
      FfiInboxBucket.needsYou => l10n.statusNeedsYou,
      FfiInboxBucket.done => l10n.statusDone,
      FfiInboxBucket.working => l10n.statusWorking,
      FfiInboxBucket.idle => l10n.statusIdle,
    };
  }

  Widget _buildSectionBlock(
    BuildContext context, {
    required FfiAppSnapshot? snapshot,
    required AnywhereTokens tokens,
    required String title,
    required List<FfiInboxItem> items,
    required bool urgent,
    required bool isFirst,
    required bool showSpaceInRow,
    required bool collapsible,
    required bool collapsed,
    VoidCallback? onToggleCollapse,
  }) {
    final label = Text(
      '${title.toUpperCase()}  ${items.length}',
      style: AnywhereTypography.sectionKicker(tokens)
          .copyWith(color: urgent ? tokens.signalNeedsYou : tokens.fgMuted),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (collapsible)
          InkWell(
            onTap: onToggleCollapse,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalGutter,
                  12,
                  horizontalGutter - 4,
                  0,
                ),
                child: Row(
                  children: <Widget>[
                    Semantics(header: true, child: label),
                    const Spacer(),
                    Icon(
                      collapsed
                          ? LucideIcons300.chevronRight
                          : LucideIcons300.chevronDown,
                      size: 16,
                      color: tokens.fgMuted,
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalGutter,
              isFirst ? 16 : 24,
              horizontalGutter,
              6,
            ),
            child: Semantics(header: true, child: label),
          ),
        if (!collapsed)
          for (var i = 0; i < items.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: 1,
                indent: horizontalGutter + 32,
                endIndent: horizontalGutter,
              ),
            Entrance(
              key: ValueKey<String>('enter-${items[i].qualifiedTerminal}'),
              index: i,
              child: _InboxItemRow(
                item: items[i],
                machineName: machineDisplayName(snapshot, items[i].machineId),
                gutter: horizontalGutter,
                showSpaceInRow: showSpaceInRow,
                onTap: () => unawaited(_openItem(items[i])),
                onLongPress: () =>
                    unawaited(_showItemActionSheet(context, items[i])),
                onSwipePin: () async {
                  HapticFeedback.selectionClick();
                  await controller.client.togglePinned(
                    qualifiedTerminal: items[i].qualifiedTerminal,
                    pinned: !items[i].pinned,
                  );
                },
                onSwipeInterrupt: () async {
                  HapticFeedback.mediumImpact();
                  await controller.client.interruptTerminal(
                    machineId: items[i].machineId,
                    terminalAddr: items[i].terminalAddr,
                  );
                },
                onOpenSubAgents: () => unawaited(
                  showSubAgentPeekSheet(
                    context,
                    controller: controller,
                    parentItem: items[i],
                  ),
                ),
              ),
            ),
          ],
      ],
    );
  }
}

class _InboxItemRow extends StatelessWidget {
  const _InboxItemRow({
    required this.item,
    required this.machineName,
    required this.gutter,
    required this.showSpaceInRow,
    required this.onTap,
    required this.onLongPress,
    required this.onSwipePin,
    required this.onSwipeInterrupt,
    required this.onOpenSubAgents,
  });

  final FfiInboxItem item;
  final String machineName;
  final double gutter;
  final bool showSpaceInRow;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final Future<void> Function() onSwipePin;
  final Future<void> Function() onSwipeInterrupt;
  final VoidCallback onOpenSubAgents;

  String _subAgentSummary(AppLocalizations l10n) {
    final total = item.subAgents.length;
    final subAgentLabel = l10n.subAgentCount(total);
    final needs = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.needsYou)
        .length;
    final working = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.working)
        .length;
    if (needs > 0) {
      return '$subAgentLabel · ${l10n.inboxSubAgentsNeedYou(needs)}';
    }
    if (working > 0) {
      return '$subAgentLabel · ${l10n.inboxSubAgentsWorking(working)}';
    }
    return subAgentLabel;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final bucket = item.effectiveBucket;
    final needsYou = bucket == FfiInboxBucket.needsYou;
    // Under the priority view's `Needs you` header a pill would repeat it.
    final showNeedsPill = needsYou && (!showSpaceInRow || item.pinned);
    final subAgentNeeds = item.subAgents.any(
      (s) => s.bucket == FfiInboxBucket.needsYou,
    );
    final meta = AnywhereTypography.microMeta(tokens);

    return Dismissible(
      key: ValueKey<String>('inbox-${item.qualifiedTerminal}'),
      dismissThresholds: const <DismissDirection, double>{
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.25,
      },
      background: _SwipeLabel(
        alignment: Alignment.centerLeft,
        icon: item.pinned ? LucideIcons300.pinOff : LucideIcons300.pin,
        label: item.pinned ? context.l10n.inboxUnpin : context.l10n.inboxPin,
        color: tokens.fgPrimary,
        fill: tokens.bgSurfaceHover,
      ),
      secondaryBackground: _SwipeLabel(
        alignment: Alignment.centerRight,
        icon: LucideIcons300.octagonX,
        label: context.l10n.inboxInterrupt,
        color: tokens.signalNeedsYou,
        fill: tokens.signalNeedsYouBg,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await onSwipePin();
        } else if (direction == DismissDirection.endToStart) {
          await onSwipeInterrupt();
        }
        return false;
      },
      child: PressScale(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key('inbox-row-${item.qualifiedTerminal}'),
            onTap: onTap,
            onLongPress: onLongPress,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: needsYou
                    ? tokens.signalNeedsYouBg.withValues(
                        alpha: tokens.isLight ? 0.42 : 0.30,
                      )
                    : Colors.transparent,
                border: Border(
                  left: BorderSide(
                    color: needsYou
                        ? tokens.signalNeedsYou
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(gutter - 2, 14, gutter, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: StatusGlyph(
                        bucket: bucket,
                        size: 18,
                        unread: item.unread,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: AnywhereTypography.cardPrimary(tokens)
                                      .copyWith(
                                        fontWeight: item.unread || needsYou
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (showNeedsPill) ...<Widget>[
                                const SizedBox(width: 8),
                                const NeedsYouPill(),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: <Widget>[
                              if (item.pinned) ...<Widget>[
                                Icon(
                                  LucideIcons300.pin,
                                  size: 12,
                                  color: tokens.fgSecondary,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Expanded(
                                child: Text(
                                  showSpaceInRow
                                      ? '${item.spaceName} · $machineName'
                                      : machineName,
                                  style: meta,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                formatRelativeAge(
                                  item.sinceMs,
                                  l10n: context.l10n,
                                ),
                                style: meta,
                              ),
                            ],
                          ),
                          if (item.subAgents.isNotEmpty)
                            Semantics(
                              button: true,
                              label: _subAgentSummary(context.l10n),
                              child: GestureDetector(
                                key: Key(
                                  'inbox-subagents-${item.qualifiedTerminal}',
                                ),
                                behavior: HitTestBehavior.opaque,
                                onTap: onOpenSubAgents,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 44,
                                  ),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: subAgentNeeds
                                            ? tokens.signalNeedsYouBg
                                            : tokens.bgSurface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: subAgentNeeds
                                              ? tokens.signalNeedsYou
                                                    .withValues(alpha: 0.35)
                                              : tokens.borderHairline,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          ExcludeSemantics(
                                            child: Icon(
                                              LucideIcons300.cornerDownRight,
                                              size: 13,
                                              color: subAgentNeeds
                                                  ? tokens.signalNeedsYou
                                                  : tokens.fgSecondary,
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Flexible(
                                            child: Text(
                                              _subAgentSummary(context.l10n),
                                              style: meta.copyWith(
                                                color: subAgentNeeds
                                                    ? tokens.signalNeedsYou
                                                    : tokens.fgSecondary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          ExcludeSemantics(
                                            child: Icon(
                                              LucideIcons300.chevronRight,
                                              size: 13,
                                              color: subAgentNeeds
                                                  ? tokens.signalNeedsYou
                                                  : tokens.fgMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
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

class _SwipeLabel extends StatelessWidget {
  const _SwipeLabel({
    required this.alignment,
    required this.icon,
    required this.label,
    required this.color,
    required this.fill,
  });

  final Alignment alignment;
  final IconData icon;
  final String label;
  final Color color;
  final Color fill;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final text = Text(
      label,
      style: AnywhereTypography.microMeta(tokens)
          .copyWith(color: color, fontWeight: FontWeight.w600),
    );
    final glyph = Icon(icon, size: 18, color: color);
    final leading = alignment == Alignment.centerLeft;
    return Container(
      color: fill,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: alignment,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: leading
            ? <Widget>[glyph, const SizedBox(width: 8), text]
            : <Widget>[text, const SizedBox(width: 8), glyph],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import 'sub_agent_sheet.dart';

typedef OpenTerminalCallback = void Function(
  String machineId,
  String terminalAddr,
  String? paneId,
);

/// Matte native Agent Inbox with recessed Jump bar, Title-Case priority
/// sections, flat grouped cards, inline `space  task` rows, swipe detents,
/// long-press action sheet, and Sub-agent Peek.
class InboxView extends StatelessWidget {
  const InboxView({
    super.key,
    required this.controller,
    required this.onOpenTerminal,
    this.horizontalGutter = 16.0,
    this.bottomClearance = 24.0,
    this.showHeaderActions = true,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onOpenTerminal;
  final double horizontalGutter;
  final double bottomClearance;
  final bool showHeaderActions;

  Future<void> _openItem(FfiInboxItem item) async {
    if (item.unread) {
      await controller.client.markSeen(
        qualifiedTerminal: item.qualifiedTerminal,
      );
    }
    await controller.client.setActivePane(paneId: item.paneId);
    onOpenTerminal(item.machineId, item.terminalAddr, item.paneId);
  }

  Future<void> _toggleSort(FfiInboxSortMode current) async {
    final next = current == FfiInboxSortMode.priority
        ? FfiInboxSortMode.groupedBySpace
        : FfiInboxSortMode.priority;
    await controller.client.setInboxSort(mode: next);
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
                  icon: item.pinned ? LucideIcons300.pinOff : LucideIcons300.pin,
                  label: item.pinned ? 'Unpin' : 'Pin',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.client.togglePinned(
                      qualifiedTerminal: item.qualifiedTerminal,
                      pinned: !item.pinned,
                    );
                  },
                ),
                HerdrActionTile(
                  icon:
                      item.unread ? LucideIcons300.mailOpen : LucideIcons300.mail,
                  label: item.unread ? 'Mark Read' : 'Mark Unread',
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
                  label: isSettled ? 'Wake Tab' : 'Settle Tab',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.client.toggleSettled(tabId: item.tabId);
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.octagonX,
                  label: 'Interrupt (Esc)',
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
                    label: 'Peek Sub-agents (${item.subAgents.length})',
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

  static FfiSpaceColor _fallbackColorFor(String name) {
    const presets = <FfiSpaceColorPreset>[
      FfiSpaceColorPreset.teal,
      FfiSpaceColorPreset.amber,
      FfiSpaceColorPreset.indigo,
      FfiSpaceColorPreset.slate,
      FfiSpaceColorPreset.moss,
      FfiSpaceColorPreset.rose,
    ];
    final hash = name.codeUnits.fold<int>(0, (acc, c) => acc + c);
    return FfiSpaceColor(preset: presets[hash % presets.length]);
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
        final spacesById = <String, FfiSpaceSnapshot>{
          for (final s in snapshot?.spaces ?? const <FfiSpaceSnapshot>[])
            s.id: s,
        };

        final allInboxItems = <FfiInboxItem>[
          ...?inbox?.pinned,
          if (inbox != null)
            for (final sec in inbox.sections) ...sec.items,
        ];
        final needsCount = allInboxItems
            .where((i) => i.effectiveBucket == FfiInboxBucket.needsYou)
            .length;
        final doneUnreadCount = allInboxItems
            .where((i) => i.effectiveBucket == FfiInboxBucket.done && i.unread)
            .length;
        final workingCount = allInboxItems
            .where((i) => i.effectiveBucket == FfiInboxBucket.working)
            .length;
        final hasSummary =
            needsCount > 0 || doneUnreadCount > 0 || workingCount > 0;

        return CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalGutter,
                  10,
                  horizontalGutter,
                  4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Inbox',
                            style: AnywhereTypography.screenTitle(tokens),
                          ),
                        ),
                        if (showHeaderActions)
                          InstrumentIconButton(
                            icon: LucideIcons300.settings,
                            tooltip: 'Settings',
                            iconSize: 20,
                            filled: true,
                            visualSize: 38,
                            onPressed: () => unawaited(
                              AnywhereRouter.maybeOf(context)
                                      ?.openSettings(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                      ],
                    ),
                    if (hasSummary) ...<Widget>[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 7,
                        runSpacing: 6,
                        children: <Widget>[
                          if (needsCount > 0)
                            InstrumentBadge(
                              dotColor: tokens.signalNeedsYou,
                              label: '$needsCount needs you',
                              foreground: tokens.signalNeedsYou,
                              background: tokens.signalNeedsYouBg,
                              borderColor: tokens.signalNeedsYou.withValues(
                                alpha: 0.30,
                              ),
                            ),
                          if (doneUnreadCount > 0)
                            InstrumentBadge(
                              dotColor: tokens.signalDone,
                              label: '$doneUnreadCount done',
                              foreground: tokens.signalDone,
                              background:
                                  tokens.signalDone.withValues(alpha: 0.13),
                              borderColor:
                                  tokens.signalDone.withValues(alpha: 0.25),
                            ),
                          if (workingCount > 0)
                            InstrumentBadge(
                              icon: LucideIcons300.activity,
                              label: '$workingCount working',
                              foreground: tokens.fgSecondary,
                              background: tokens.bgSurface,
                              borderColor: tokens.borderHairline,
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Jump and search',
                            child: Tooltip(
                              message: 'Jump and search',
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  key: const Key('inbox-jump-bar'),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      AnywhereRouter.maybeOf(context)
                                              ?.openJumpAndPalette(context) ??
                                          Future<void>.value(),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(14),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minHeight: 48,
                                    ),
                                    child: Center(
                                      child: Container(
                                        height: 46,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          gradient: tokens.surfaceGradient(),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: tokens.borderTopHighlight
                                                .withValues(alpha: 0.78),
                                          ),
                                        ),
                                        child: Row(
                                          children: <Widget>[
                                            Icon(
                                              LucideIcons300.search,
                                              size: 16,
                                              color: tokens.fgMuted,
                                              semanticLabel: '',
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                'Jump to a terminal...',
                                                style: AnywhereTypography
                                                    .cardSecondary(tokens)
                                                    .copyWith(
                                                  fontSize: 14.5,
                                                  color: tokens.fgMuted,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: tokens.bgSurfaceRaised,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: tokens.borderHairline,
                                                ),
                                              ),
                                              child: Text(
                                                '>',
                                                style: AnywhereTypography
                                                    .terminalMono(
                                                  color: tokens.fgMuted,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  height: 1.0,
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
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InstrumentIconButton(
                          key: const Key('inbox-sort-toggle'),
                          icon: LucideIcons300.arrowUpDown,
                          tooltip: 'Sort inbox',
                          iconSize: 17,
                          visualSize: 44,
                          circular: false,
                          filled: true,
                          iconColor: tokens.fgSecondary,
                          active: sortMode == FfiInboxSortMode.groupedBySpace,
                          onPressed: () => unawaited(_toggleSort(sortMode)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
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
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          LucideIcons300.inbox,
                          size: 30,
                          color: tokens.fgMuted,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'All agents are quiet',
                          style: AnywhereTypography.cardPrimary(tokens),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Active coding agents across connected machines appear here.',
                          style: AnywhereTypography.cardSecondary(tokens),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...<Widget>[
              if (inbox.pinned.isNotEmpty)
                SliverToBoxAdapter(
                  child: _buildSectionBlock(
                    context,
                    tokens: tokens,
                    title: 'Pinned',
                    items: inbox.pinned,
                    spacesById: spacesById,
                    urgent: false,
                    showSpaceInRow: sortMode == FfiInboxSortMode.priority,
                    collapsible: false,
                    collapsed: false,
                  ),
                ),
              for (final section in inbox.sections)
                SliverToBoxAdapter(
                  child: _buildSectionBlock(
                    context,
                    tokens: tokens,
                    title: section.label,
                    items: section.items,
                    spacesById: spacesById,
                    urgent: sortMode == FfiInboxSortMode.priority &&
                        section.bucket == FfiInboxBucket.needsYou,
                    showSpaceInRow: sortMode == FfiInboxSortMode.priority,
                    collapsible: sortMode == FfiInboxSortMode.priority &&
                        section.bucket == FfiInboxBucket.idle,
                    collapsed: sortMode == FfiInboxSortMode.priority &&
                        section.bucket == FfiInboxBucket.idle &&
                        idleCollapsed,
                    onToggleCollapse: () => unawaited(
                      controller.client.setIdleCollapsed(
                        collapsed: !idleCollapsed,
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: SizedBox(height: bottomClearance),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSectionBlock(
    BuildContext context, {
    required AnywhereTokens tokens,
    required String title,
    required List<FfiInboxItem> items,
    required Map<String, FfiSpaceSnapshot> spacesById,
    required bool urgent,
    required bool showSpaceInRow,
    required bool collapsible,
    required bool collapsed,
    VoidCallback? onToggleCollapse,
  }) {
    final headerStyle = AnywhereTypography.sectionKicker(tokens).copyWith(
      color: urgent ? tokens.signalNeedsYou : tokens.fgMuted,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalGutter, 16, horizontalGutter, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (collapsible)
            InkWell(
              onTap: onToggleCollapse,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Row(
                    children: <Widget>[
                      Text(title, style: headerStyle),
                      const SizedBox(width: 6),
                      Text(
                        '${items.length}',
                        style: AnywhereTypography.microMeta(tokens),
                      ),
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
              padding: const EdgeInsets.only(left: 2, right: 2, bottom: 8),
              child: Row(
                children: <Widget>[
                  Text(title, style: headerStyle),
                  const SizedBox(width: 6),
                  Text(
                    '${items.length}',
                    style: AnywhereTypography.microMeta(tokens).copyWith(
                      fontSize: 11.5,
                      color: urgent
                          ? tokens.signalNeedsYou.withValues(alpha: 0.78)
                          : tokens.fgMuted.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
          if (!collapsed)
            HerdrGroupCard.list(
              urgent: urgent,
              dividerIndent: 62,
              children: <Widget>[
                for (final item in items)
                  _InboxItemRow(
                    item: item,
                    space: spacesById[item.spaceId],
                    fallbackColor: _fallbackColorFor(item.spaceName),
                    showSpaceInRow: showSpaceInRow,
                    onTap: () => unawaited(_openItem(item)),
                    onLongPress: () =>
                        unawaited(_showItemActionSheet(context, item)),
                    onSwipePin: () async {
                      HapticFeedback.selectionClick();
                      await controller.client.togglePinned(
                        qualifiedTerminal: item.qualifiedTerminal,
                        pinned: !item.pinned,
                      );
                    },
                    onSwipeInterrupt: () async {
                      HapticFeedback.mediumImpact();
                      await controller.client.interruptTerminal(
                        machineId: item.machineId,
                        terminalAddr: item.terminalAddr,
                      );
                    },
                    onOpenSubAgents: () => unawaited(
                      showSubAgentPeekSheet(
                        context,
                        controller: controller,
                        parentItem: item,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _InboxItemRow extends StatelessWidget {
  const _InboxItemRow({
    required this.item,
    required this.space,
    required this.fallbackColor,
    required this.showSpaceInRow,
    required this.onTap,
    required this.onLongPress,
    required this.onSwipePin,
    required this.onSwipeInterrupt,
    required this.onOpenSubAgents,
  });

  final FfiInboxItem item;
  final FfiSpaceSnapshot? space;
  final FfiSpaceColor fallbackColor;
  final bool showSpaceInRow;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final Future<void> Function() onSwipePin;
  final Future<void> Function() onSwipeInterrupt;
  final VoidCallback onOpenSubAgents;

  String _subAgentSummary() {
    final total = item.subAgents.length;
    final subAgentLabel = total == 1 ? '1 sub-agent' : '$total sub-agents';
    final needs = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.needsYou)
        .length;
    final working = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.working)
        .length;
    if (needs > 0) return '$subAgentLabel · $needs needs you';
    if (working > 0) return '$subAgentLabel · $working working';
    return subAgentLabel;
  }

  Widget? _buildStatusTrailing(AnywhereTokens tokens) {
    return switch (item.effectiveBucket) {
      FfiInboxBucket.needsYou => const NeedsYouPill(),
      FfiInboxBucket.done => item.unread
          ? Semantics(
              label: 'Unread',
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: tokens.signalDone,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
      FfiInboxBucket.working => InstrumentSpinner(
          size: 14,
          color: tokens.signalWorking,
        ),
      FfiInboxBucket.idle => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final trailingStatus = _buildStatusTrailing(tokens);
    final hasSubAgents = item.subAgents.isNotEmpty;
    final subAgentNeeds = item.subAgents.any(
      (s) => s.bucket == FfiInboxBucket.needsYou,
    );

    return Dismissible(
      key: ValueKey<String>('inbox-${item.qualifiedTerminal}'),
      dismissThresholds: const <DismissDirection, double>{
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.25,
      },
      background: Container(
        color: tokens.signalDone.withValues(alpha: 0.16),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              item.pinned ? LucideIcons300.pinOff : LucideIcons300.pin,
              size: 18,
              color: tokens.signalDone,
            ),
            const SizedBox(width: 8),
            Text(
              item.pinned ? 'Unpin' : 'Pin',
              style: AnywhereTypography.microMeta(tokens).copyWith(
                color: tokens.signalDone,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        color: tokens.signalNeedsYouBg,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerRight,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Interrupt',
              style: AnywhereTypography.microMeta(tokens).copyWith(
                color: tokens.signalNeedsYou,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              LucideIcons300.octagonX,
              size: 18,
              color: tokens.signalNeedsYou,
            ),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await onSwipePin();
        } else if (direction == DismissDirection.endToStart) {
          await onSwipeInterrupt();
        }
        return false;
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('inbox-row-${item.qualifiedTerminal}'),
          onTap: onTap,
          onLongPress: onLongPress,
          hoverColor: tokens.bgSurfaceHover,
          splashColor: tokens.bgSurfaceHover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SpaceIdentityTile(
                    name: space?.name ?? item.spaceName,
                    color: space?.color ?? fallbackColor,
                    emoji: space?.emoji,
                    size: 36,
                    radius: 10,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // Line 1: dedicated full task title + right-aligned semantic status.
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              item.title,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(fontSize: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (trailingStatus != null) ...<Widget>[
                            const SizedBox(width: 8),
                            trailingStatus,
                          ],
                        ],
                      ),
                      const SizedBox(height: 5),
                      // Line 2: Space & machine provenance + relative age (zero double truncation).
                      Row(
                        children: <Widget>[
                          if (item.pinned) ...<Widget>[
                            Icon(
                              LucideIcons300.pin,
                              size: 11.5,
                              color: tokens.signalDone,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: <InlineSpan>[
                                  if (showSpaceInRow) ...<InlineSpan>[
                                    TextSpan(
                                      text: item.spaceName,
                                      style: AnywhereTypography.microMeta(tokens)
                                          .copyWith(
                                        color: tokens.fgSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    TextSpan(
                                      text: ' · ',
                                      style: AnywhereTypography.microMeta(
                                        tokens,
                                      ),
                                    ),
                                  ],
                                  TextSpan(
                                    text: item.machineId,
                                    style: AnywhereTypography.microMeta(tokens),
                                  ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            formatRelativeAge(item.sinceMs),
                            style: AnywhereTypography.microMeta(tokens)
                                .copyWith(fontSize: 12),
                          ),
                        ],
                      ),
                      if (hasSubAgents) ...<Widget>[
                        const SizedBox(height: 7),
                        GestureDetector(
                          key: Key('inbox-subagents-${item.qualifiedTerminal}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onOpenSubAgents,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: subAgentNeeds
                                  ? tokens.signalNeedsYouBg
                                  : tokens.bgSurfaceRaised,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: subAgentNeeds
                                    ? tokens.signalNeedsYou
                                        .withValues(alpha: 0.30)
                                    : tokens.borderHairline,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  LucideIcons300.bot,
                                  size: 12,
                                  color: subAgentNeeds
                                      ? tokens.signalNeedsYou
                                      : tokens.signalDone,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    _subAgentSummary(),
                                    style: AnywhereTypography.microMeta(tokens)
                                        .copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: subAgentNeeds
                                          ? tokens.signalNeedsYou
                                          : tokens.fgSecondary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

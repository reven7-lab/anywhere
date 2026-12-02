import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/app_routes.dart';
import '../../theme/anywhere_theme.dart';
import '../shell/instrument_widgets.dart';
import 'sub_agent_sheet.dart';

typedef OpenTerminalCallback = void Function(
  String machineId,
  String terminalAddr,
  String? paneId,
);

/// Priority / By-Space Agent Inbox with swipe detents, accessible action sheets,
/// Idle collapse persistence, agent.prev/agent.next quick jump, and Sub-agent Peek.
class InboxView extends StatelessWidget {
  const InboxView({
    super.key,
    required this.controller,
    this.delegates = const AnywhereExtendedDelegates(),
    required this.onOpenTerminal,
    this.horizontalGutter = 16.0,
    this.bottomClearance = 108.0,
    this.showHeaderActions = true,
  });

  final AnywhereController controller;
  final AnywhereExtendedDelegates delegates;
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

  Future<void> _jumpAdjacent(bool next) async {
    HapticFeedback.selectionClick();
    final qualified = next
        ? await controller.client.agentNext()
        : await controller.client.agentPrev();
    if (qualified == null) return;
    final slash = qualified.indexOf('/');
    if (slash <= 0) return;
    final machineId = qualified.substring(0, slash);
    final addr = qualified.substring(slash + 1);
    final resolved = resolvePaneByTerminal(controller.snapshot, machineId, addr);
    if (resolved != null) {
      await controller.client.setActivePane(paneId: resolved.pane.id);
    }
    onOpenTerminal(machineId, addr, resolved?.pane.id);
  }

  Future<void> _showItemActionSheet(
    BuildContext context,
    FfiInboxItem item,
  ) async {
    final tokens = AnywhereTokens.of(context);
    final resolved = resolvePaneById(controller.snapshot, item.paneId);
    final isSettled = resolved?.tab.settled ?? false;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    item.title,
                    style: AnywhereTypography.cardPrimary(tokens),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                _ActionSheetTile(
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
                _ActionSheetTile(
                  icon: item.unread ? LucideIcons300.mailOpen : LucideIcons300.mail,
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
                _ActionSheetTile(
                  icon: isSettled
                      ? LucideIcons300.archiveRestore
                      : LucideIcons300.archive,
                  label: isSettled ? 'Wake Tab' : 'Settle Tab',
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await controller.client.toggleSettled(tabId: item.tabId);
                  },
                ),
                _ActionSheetTile(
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
                  _ActionSheetTile(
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final tokens = AnywhereTokens.of(context);
        final snapshot = controller.snapshot;
        final inbox = snapshot?.inbox;
        final sortMode = inbox?.sortMode ?? FfiInboxSortMode.priority;
        final idleCollapsed = snapshot?.idleCollapsed ?? false;
        final spacesById = <String, FfiSpaceSnapshot>{
          for (final s in snapshot?.spaces ?? const <FfiSpaceSnapshot>[])
            s.id: s,
        };

        return CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalGutter,
                  12,
                  horizontalGutter,
                  8,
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
                        if (showHeaderActions) ...<Widget>[
                          InstrumentIconButton(
                            icon: LucideIcons300.search,
                            tooltip: 'Jump and search',
                            onPressed: () => unawaited(
                              delegates.openJumpAndPalette?.call(context) ??
                                  Future<void>.value(),
                            ),
                            filled: true,
                          ),
                          InstrumentIconButton(
                            icon: LucideIcons300.server,
                            tooltip: 'Machines',
                            onPressed: () => unawaited(
                              delegates.openMachines?.call(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                          InstrumentIconButton(
                            icon: LucideIcons300.settings,
                            tooltip: 'Settings',
                            onPressed: () => unawaited(
                              delegates.openSettings?.call(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: _SortSegmentedPill(
                              currentMode: sortMode,
                              onSelected: (mode) => unawaited(
                                controller.client.setInboxSort(mode: mode),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if ((inbox?.order.isNotEmpty ?? false)) ...<Widget>[
                          InstrumentIconButton(
                            icon: LucideIcons300.chevronUp,
                            tooltip: 'Previous agent',
                            onPressed: () => unawaited(_jumpAdjacent(false)),
                            filled: true,
                            visualSize: 36,
                            iconSize: 16,
                          ),
                          InstrumentIconButton(
                            icon: LucideIcons300.chevronDown,
                            tooltip: 'Next agent',
                            onPressed: () => unawaited(_jumpAdjacent(true)),
                            filled: true,
                            visualSize: 36,
                            iconSize: 16,
                          ),
                        ],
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
                          size: 32,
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
                    title: 'PINNED',
                    count: inbox.pinned.length,
                    items: inbox.pinned,
                    spacesById: spacesById,
                    bucket: null,
                    collapsible: false,
                    collapsed: false,
                  ),
                ),
              for (final section in inbox.sections)
                SliverToBoxAdapter(
                  child: _buildSectionBlock(
                    context,
                    tokens: tokens,
                    title: section.label.toUpperCase(),
                    count: section.items.length,
                    items: section.items,
                    spacesById: spacesById,
                    bucket: section.bucket,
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
    required int count,
    required List<FfiInboxItem> items,
    required Map<String, FfiSpaceSnapshot> spacesById,
    required FfiInboxBucket? bucket,
    required bool collapsible,
    required bool collapsed,
    VoidCallback? onToggleCollapse,
  }) {
    final isNeedsYouSection = bucket == FfiInboxBucket.needsYou;
    final isLight = FluentElevation.isLight(context);
    final kickerStyle = AnywhereTypography.sectionKicker(tokens).copyWith(
      color: isNeedsYouSection ? tokens.signalNeedsYou : tokens.fgMuted,
    );
    final countPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: isNeedsYouSection
            ? tokens.signalNeedsYouBg
            : tokens.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: isNeedsYouSection
              ? tokens.signalNeedsYou.withValues(alpha: 0.35)
              : tokens.borderHairline,
        ),
      ),
      child: Text(
        '$count',
        style: AnywhereTypography.microMeta(tokens).copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: isNeedsYouSection ? tokens.signalNeedsYou : tokens.fgMuted,
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalGutter, 12, horizontalGutter, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (collapsible)
            InkWell(
              onTap: onToggleCollapse,
              borderRadius: BorderRadius.circular(8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: <Widget>[
                    Text(title, style: kickerStyle),
                    const SizedBox(width: 7),
                    countPill,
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
            )
          else
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 2),
              child: Row(
                children: <Widget>[
                  if (isNeedsYouSection) ...<Widget>[
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.signalNeedsYou,
                        shape: BoxShape.circle,
                        boxShadow: isLight
                            ? null
                            : <BoxShadow>[
                                BoxShadow(
                                  color: tokens.signalNeedsYou.withValues(
                                    alpha: 0.6,
                                  ),
                                  blurRadius: 6,
                                ),
                              ],
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(title, style: kickerStyle),
                  const SizedBox(width: 7),
                  countPill,
                ],
              ),
            ),
          if (!collapsed)
            FluentSurfaceCard(
              borderRadius: BorderRadius.circular(16),
              borderColor: isNeedsYouSection
                  ? tokens.signalNeedsYou.withValues(alpha: 0.28)
                  : tokens.borderHairline,
              extraShadows: isNeedsYouSection
                  ? <BoxShadow>[
                      BoxShadow(
                        color: tokens.signalNeedsYou.withValues(
                          alpha: isLight ? 0.08 : 0.12,
                        ),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < items.length; i++) ...<Widget>[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 16,
                        color: isNeedsYouSection
                            ? tokens.signalNeedsYou.withValues(alpha: 0.16)
                            : tokens.borderHairline,
                      ),
                    _InboxItemRow(
                      item: items[i],
                      space: spacesById[items[i].spaceId],
                      onTap: () => unawaited(_openItem(items[i])),
                      onLongPress: () =>
                          unawaited(_showItemActionSheet(context, items[i])),
                      onOpenMenu: () =>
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
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SortSegmentedPill extends StatelessWidget {
  const _SortSegmentedPill({
    required this.currentMode,
    required this.onSelected,
  });

  final FfiInboxSortMode currentMode;
  final ValueChanged<FfiInboxSortMode> onSelected;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        Positioned.fill(
          top: 6,
          bottom: 6,
          child: IgnorePointer(
            child: Container(
              key: const Key('inbox-sort-track'),
              decoration: BoxDecoration(
                color: isLight
                    ? tokens.bgSurfaceRaised
                    : tokens.bgSurface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: tokens.borderHairline),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _segment(
                context,
                key: const Key('inbox-sort-priority'),
                tokens: tokens,
                isLight: isLight,
                label: 'Priority',
                selected: currentMode == FfiInboxSortMode.priority,
                onTap: () => onSelected(FfiInboxSortMode.priority),
              ),
              _segment(
                context,
                key: const Key('inbox-sort-space'),
                tokens: tokens,
                isLight: isLight,
                label: 'By Space',
                selected: currentMode == FfiInboxSortMode.groupedBySpace,
                onTap: () => onSelected(FfiInboxSortMode.groupedBySpace),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _segment(
    BuildContext context, {
    required Key key,
    required AnywhereTokens tokens,
    required bool isLight,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final thumbFill = isLight ? tokens.bgSurface : tokens.bgSurfaceRaised;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Sort by $label',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: key,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(999),
          hoverColor: Colors.transparent,
          splashColor: tokens.bgSurfaceHover.withValues(alpha: 0.35),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 74),
            child: Center(
              child: AnimatedContainer(
                duration: AnywhereMotion.resolve(context, AnywhereMotion.fluent),
                curve: AnywhereMotion.enterCurve,
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                decoration: BoxDecoration(
                  color: selected ? thumbFill : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? (isLight
                            ? tokens.borderHairline
                            : tokens.borderTopHighlight)
                        : Colors.transparent,
                  ),
                  boxShadow: selected
                      ? <BoxShadow>[
                          BoxShadow(
                            color: (isLight
                                    ? tokens.fgPrimary
                                    : tokens.bgCanvas)
                                .withValues(alpha: isLight ? 0.08 : 0.35),
                            blurRadius: 6,
                            offset: const Offset(0, 1.5),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: AnywhereTypography.microMeta(tokens).copyWith(
                    color: selected ? tokens.fgPrimary : tokens.fgMuted,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InboxItemRow extends StatelessWidget {
  const _InboxItemRow({
    required this.item,
    required this.space,
    required this.onTap,
    required this.onLongPress,
    required this.onOpenMenu,
    required this.onSwipePin,
    required this.onSwipeInterrupt,
    required this.onOpenSubAgents,
  });

  final FfiInboxItem item;
  final FfiSpaceSnapshot? space;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onOpenMenu;
  final Future<void> Function() onSwipePin;
  final Future<void> Function() onSwipeInterrupt;
  final VoidCallback onOpenSubAgents;

  String _subAgentSummary() {
    final total = item.subAgents.length;
    final needs = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.needsYou)
        .length;
    final working = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.working)
        .length;
    final base = total == 1 ? '1 sub-agent' : '$total sub-agents';
    if (needs > 0) return '$base · $needs needs you';
    if (working > 0) return '$base · $working working';
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final isNeedsYou = item.effectiveBucket == FfiInboxBucket.needsYou;
    final subtitleParts = <String>[
      item.program.name,
      if (item.blockedKind != null && item.blockedKind!.isNotEmpty)
        item.blockedKind!,
      if (item.progress != null) '${item.progress}%',
      item.machineId,
    ];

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
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: isNeedsYou
              ? LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const <double>[0.0, 0.58, 1.0],
                  colors: <Color>[
                    tokens.signalNeedsYouBg.withValues(
                      alpha: isLight ? 0.65 : 0.72,
                    ),
                    tokens.signalNeedsYouBg.withValues(
                      alpha: isLight ? 0.12 : 0.14,
                    ),
                    Colors.transparent,
                  ],
                )
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            hoverColor: tokens.bgSurfaceHover,
            splashColor: tokens.bgSurfaceHover,
            child: Padding(
              padding: EdgeInsets.fromLTRB(isNeedsYou ? 8 : 14, 11, 4, 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (isNeedsYou) ...<Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: FluentAccentPill(
                        key: const Key('needs-you-accent-pill'),
                        color: tokens.signalNeedsYou,
                        width: 3,
                        height: 22,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: StatusGlyph(
                      bucket: item.effectiveBucket,
                      unread: item.unread,
                      size: 16,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (space != null) ...<Widget>[
                    SpaceIdentityTile(
                      name: space!.name,
                      color: space!.color,
                      emoji: space!.emoji,
                      size: 34,
                      radius: 9,
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                item.title,
                                style: AnywhereTypography.cardPrimary(tokens),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (item.pinned) ...<Widget>[
                              const SizedBox(width: 4),
                              Icon(
                                LucideIcons300.pin,
                                size: 12,
                                color: tokens.fgMuted,
                              ),
                            ],
                            const SizedBox(width: 6),
                            Text(
                              formatRelativeAge(item.sinceMs),
                              style: AnywhereTypography.microMeta(tokens),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item.spaceName} · ${subtitleParts.join(' · ')}',
                          style: AnywhereTypography.cardSecondary(tokens)
                              .copyWith(fontSize: 12.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (item.subAgents.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 2),
                          InkWell(
                            onTap: onOpenSubAgents,
                            borderRadius: BorderRadius.circular(999),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Center(
                                widthFactor: 1,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.bgSurfaceRaised,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: tokens.borderHairline,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Icon(
                                        LucideIcons300.bot,
                                        size: 12,
                                        color: tokens.signalDone,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          _subAgentSummary(),
                                          style: AnywhereTypography.microMeta(
                                            tokens,
                                          ).copyWith(
                                            color: tokens.fgSecondary,
                                            fontSize: 11.5,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  InstrumentIconButton(
                    icon: LucideIcons300.ellipsisVertical,
                    tooltip: 'Actions for ${item.title}',
                    onPressed: onOpenMenu,
                    visualSize: 32,
                    iconSize: 16,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionSheetTile extends StatelessWidget {
  const _ActionSheetTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final color = accentColor ?? tokens.fgPrimary;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: AnywhereTypography.cardPrimary(tokens).copyWith(
                    color: color,
                    fontWeight: FontWeight.w500,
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

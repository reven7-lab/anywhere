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

/// Matte native Agent Inbox with recessed Jump bar, Title-Case priority
/// sections, flat grouped cards, inline `space  task` rows, swipe detents,
/// long-press action sheet, and Sub-agent Peek.
class InboxView extends StatelessWidget {
  const InboxView({
    super.key,
    required this.controller,
    this.delegates = const AnywhereExtendedDelegates(),
    required this.onOpenTerminal,
    this.horizontalGutter = 16.0,
    this.bottomClearance = 24.0,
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

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.bgSidebar,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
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
                      color: tokens.fgMuted.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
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
                            iconSize: 21,
                            onPressed: () => unawaited(
                              delegates.openSettings?.call(context) ??
                                  Future<void>.value(),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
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
                                      delegates.openJumpAndPalette
                                              ?.call(context) ??
                                          Future<void>.value(),
                                    );
                                  },
                                  borderRadius: BorderRadius.circular(12),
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
                                          color: tokens.bgSurface,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: tokens.borderHairline,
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
                        const SizedBox(width: 4),
                        InstrumentIconButton(
                          key: const Key('inbox-sort-toggle'),
                          icon: LucideIcons300.arrowUpDown,
                          tooltip: 'Sort inbox',
                          iconSize: 17,
                          iconColor: tokens.fgMuted,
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
    required bool collapsible,
    required bool collapsed,
    VoidCallback? onToggleCollapse,
  }) {
    final headerStyle = AnywhereTypography.sectionKicker(tokens);

    return Padding(
      padding: EdgeInsets.fromLTRB(horizontalGutter, 14, horizontalGutter, 2),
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
              padding: const EdgeInsets.only(left: 2, bottom: 8),
              child: Text(title, style: headerStyle),
            ),
          if (!collapsed)
            HerdrGroupCard(
              child: Column(
                children: <Widget>[
                  for (var i = 0; i < items.length; i++) ...<Widget>[
                    if (i > 0)
                      Divider(
                        height: 1,
                        thickness: 1,
                        indent: 58,
                        color: tokens.borderHairline,
                      ),
                    _InboxItemRow(
                      item: items[i],
                      space: spacesById[items[i].spaceId],
                      fallbackColor: _fallbackColorFor(items[i].spaceName),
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
                  ],
                ],
              ),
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
    required this.onTap,
    required this.onLongPress,
    required this.onSwipePin,
    required this.onSwipeInterrupt,
    required this.onOpenSubAgents,
  });

  final FfiInboxItem item;
  final FfiSpaceSnapshot? space;
  final FfiSpaceColor fallbackColor;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final Future<void> Function() onSwipePin;
  final Future<void> Function() onSwipeInterrupt;
  final VoidCallback onOpenSubAgents;

  String _metadataLine() {
    if (item.subAgents.isEmpty) return item.machineId;
    final total = item.subAgents.length;
    final helperLabel = total == 1 ? '1 helper' : '$total helpers';
    final needs = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.needsYou)
        .length;
    final working = item.subAgents
        .where((s) => s.bucket == FfiInboxBucket.working)
        .length;
    if (needs > 0) {
      return '$helperLabel · $needs needs you · ${item.machineId}';
    }
    if (working > 0) {
      return '$helperLabel · $working working · ${item.machineId}';
    }
    return '$helperLabel · ${item.machineId}';
  }

  Widget? _buildStatusTrailing(AnywhereTokens tokens) {
    return switch (item.effectiveBucket) {
      FfiInboxBucket.needsYou => const NeedsYouPill(),
      FfiInboxBucket.done => item.unread
          ? Semantics(
              label: 'Unread',
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: tokens.signalDone,
                  shape: BoxShape.circle,
                ),
              ),
            )
          : null,
      FfiInboxBucket.working => WorkingArcSpinner(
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
    final metaText = _metadataLine();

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
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                SpaceIdentityTile(
                  name: space?.name ?? item.spaceName,
                  color: space?.color ?? fallbackColor,
                  emoji: space?.emoji,
                  size: 34,
                  radius: 8,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            TextSpan(
                              text: item.spaceName,
                              style: AnywhereTypography.cardPrimary(tokens),
                            ),
                            const TextSpan(text: '  '),
                            TextSpan(
                              text: item.title,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w400,
                                color: tokens.fgSecondary,
                              ),
                            ),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      if (item.subAgents.isNotEmpty)
                        GestureDetector(
                          key: Key('inbox-helpers-${item.qualifiedTerminal}'),
                          behavior: HitTestBehavior.opaque,
                          onTap: onOpenSubAgents,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (item.pinned) ...<Widget>[
                                Icon(
                                  LucideIcons300.pin,
                                  size: 11,
                                  color: tokens.fgMuted,
                                ),
                                const SizedBox(width: 4),
                              ],
                              Flexible(
                                child: Text(
                                  metaText,
                                  style: AnywhereTypography.microMeta(tokens),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (item.pinned) ...<Widget>[
                              Icon(
                                LucideIcons300.pin,
                                size: 11,
                                color: tokens.fgMuted,
                              ),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                metaText,
                                style: AnywhereTypography.microMeta(tokens),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (trailingStatus != null) ...<Widget>[
                      trailingStatus,
                      const SizedBox(width: 8),
                    ],
                    Text(
                      formatRelativeAge(item.sinceMs),
                      style: AnywhereTypography.microMeta(tokens),
                    ),
                  ],
                ),
              ],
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

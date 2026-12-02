import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';

/// Expanded Foldable / Tablet (>=720dp) left sidebar combining brand header,
/// quick Jump trigger, expandable Spaces tree, live Inbox list, and footer actions.
class ExpandedSidebar extends StatelessWidget {
  const ExpandedSidebar({
    super.key,
    required this.controller,
    required this.expandedSpaceIds,
    required this.selectedOverviewSpaceId,
    required this.activeQualified,
    required this.onOpenJump,
    required this.onOpenNew,
    required this.onToggleExpand,
    required this.onSelectSpace,
    required this.onSelectPane,
    required this.onSelectInboxItem,
    required this.onOpenSettings,
    required this.onOpenMachines,
    this.demoBanner,
  });

  static const double width = 272.0;

  final AnywhereController controller;
  final Set<String> expandedSpaceIds;
  final String? selectedOverviewSpaceId;
  final String? activeQualified;
  final VoidCallback onOpenJump;
  final VoidCallback onOpenNew;
  final ValueChanged<String> onToggleExpand;
  final ValueChanged<FfiSpaceSnapshot> onSelectSpace;
  final Future<void> Function(FfiSpaceSnapshot space, FfiPaneSnapshot pane)
      onSelectPane;
  final Future<void> Function(FfiInboxItem item) onSelectInboxItem;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenMachines;
  final Widget? demoBanner;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return SizedBox(
      key: const Key('expanded-left-rail'),
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tokens.bgSidebar,
          border: Border(
            right: BorderSide(color: tokens.borderHairline, width: 1),
          ),
        ),
        child: SafeArea(
          right: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ?demoBanner,
              // Brand header
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        gradient: tokens.primaryButtonGradient(),
                        borderRadius: BorderRadius.circular(7.5),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                          width: 0.75,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        LucideIcons300.terminal,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'anywhere',
                        style: AnywhereTypography.cardPrimary(tokens).copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              // Recessed search trigger
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Semantics(
                  button: true,
                  label: 'Jump and search',
                  child: Tooltip(
                    message: 'Jump and search',
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onOpenJump,
                        borderRadius: BorderRadius.circular(10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            child: Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                gradient: tokens.surfaceGradient(),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: tokens.borderHairline,
                                ),
                              ),
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    LucideIcons300.search,
                                    size: 15,
                                    color: tokens.fgMuted,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Jump to a terminal...',
                                      style: AnywhereTypography.microMeta(
                                        tokens,
                                      ).copyWith(fontSize: 13),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.bgSurfaceRaised,
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: tokens.borderHairline,
                                      ),
                                    ),
                                    child: Text(
                                      '>',
                                      style: AnywhereTypography.terminalMono(
                                        color: tokens.fgMuted,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        height: 1.1,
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
              // Upper half: Expandable Spaces tree
              Expanded(
                flex: 5,
                child: _ExpandedSpacesZone(
                  controller: controller,
                  expandedSpaceIds: expandedSpaceIds,
                  selectedOverviewSpaceId: selectedOverviewSpaceId,
                  activeQualified: activeQualified,
                  onOpenNew: onOpenNew,
                  onToggleExpand: onToggleExpand,
                  onSelectSpace: onSelectSpace,
                  onSelectPane: onSelectPane,
                ),
              ),
              Divider(height: 1, color: tokens.borderHairline),
              // Lower half: Inbox list
              Expanded(
                flex: 5,
                child: _ExpandedInboxZone(
                  controller: controller,
                  activeQualified: activeQualified,
                  onSelectItem: onSelectInboxItem,
                ),
              ),
              // Flat footer rows: Settings & Add machine
              Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: tokens.borderHairline,
                      width: 1,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _SidebarFooterRow(
                      icon: LucideIcons300.settings,
                      label: 'Settings',
                      onTap: onOpenSettings,
                    ),
                    _SidebarFooterRow(
                      icon: LucideIcons300.plus,
                      label: 'Add machine',
                      onTap: onOpenMachines,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExpandedSpacesZone extends StatelessWidget {
  const _ExpandedSpacesZone({
    required this.controller,
    required this.expandedSpaceIds,
    required this.selectedOverviewSpaceId,
    required this.activeQualified,
    required this.onOpenNew,
    required this.onToggleExpand,
    required this.onSelectSpace,
    required this.onSelectPane,
  });

  final AnywhereController controller;
  final Set<String> expandedSpaceIds;
  final String? selectedOverviewSpaceId;
  final String? activeQualified;
  final VoidCallback onOpenNew;
  final ValueChanged<String> onToggleExpand;
  final ValueChanged<FfiSpaceSnapshot> onSelectSpace;
  final Future<void> Function(FfiSpaceSnapshot space, FfiPaneSnapshot pane)
      onSelectPane;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final spaces = controller.snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
    final byMachine = <String, List<FfiSpaceSnapshot>>{};
    for (final s in spaces) {
      byMachine.putIfAbsent(s.machineId, () => <FfiSpaceSnapshot>[]).add(s);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Spaces',
                  style: AnywhereTypography.sectionKicker(tokens),
                ),
              ),
              InstrumentIconButton(
                icon: LucideIcons300.plus,
                tooltip: 'New',
                iconSize: 16,
                iconColor: tokens.fgMuted,
                onPressed: onOpenNew,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            children: <Widget>[
              for (final entry in byMachine.entries) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        LucideIcons300.monitor,
                        size: 12,
                        color: tokens.fgMuted,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          entry.key,
                          style: AnywhereTypography.microMeta(tokens)
                              .copyWith(fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final space in entry.value)
                  _buildSpaceBranch(context, tokens, space),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpaceBranch(
    BuildContext context,
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
  ) {
    final expanded = expandedSpaceIds.contains(space.id);
    final selected = selectedOverviewSpaceId == space.id;
    final attention = spaceAttentionCount(space);
    final working = spaceIsWorking(space);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Material(
          color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: () => onSelectSpace(space),
            borderRadius: BorderRadius.circular(10),
            hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                child: Row(
                  children: <Widget>[
                    SpaceIdentityTile(
                      name: space.name,
                      color: space.color,
                      emoji: space.emoji,
                      size: 28,
                      radius: 7,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        space.name,
                        style: AnywhereTypography.cardPrimary(tokens)
                            .copyWith(fontSize: 14),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onToggleExpand(space.id),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          expanded
                              ? LucideIcons300.chevronUp
                              : LucideIcons300.chevronDown,
                          size: 14,
                          color: tokens.fgMuted,
                        ),
                      ),
                    ),
                    if (attention > 0) ...<Widget>[
                      const SizedBox(width: 4),
                      AttentionCountPill(count: attention),
                    ] else if (working) ...<Widget>[
                      const SizedBox(width: 4),
                      InstrumentSpinner(size: 13, color: tokens.signalWorking),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        if (expanded)
          for (final tab in space.tabs) ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 6, 8, 4),
              child: Text(
                tab.name,
                style: AnywhereTypography.microMeta(tokens)
                    .copyWith(fontSize: 11.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            for (final pane in tab.panes)
              _buildSidebarPaneRow(tokens, space, pane),
          ],
      ],
    );
  }

  Widget _buildSidebarPaneRow(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    FfiPaneSnapshot pane,
  ) {
    final qualified = pane.qualifiedTerminal ??
        (pane.terminalAddr != null
            ? '${space.machineId}/${pane.terminalAddr}'
            : null);
    final selected = qualified != null && qualified == activeQualified;
    final bucket = StatusGlyph.bucketForStatus(pane.status);
    final shell = isShellPaneName(pane.name);

    return Padding(
      padding: const EdgeInsets.only(left: 14, bottom: 2),
      child: Material(
        color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => unawaited(onSelectPane(space, pane)),
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: <Widget>[
                  Icon(
                    shell ? LucideIcons300.squareTerminal : LucideIcons300.bot,
                    size: 14,
                    color:
                        shell ? tokens.fgSecondary : const Color(0xFFE07A47),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      pane.name ?? pane.terminalAddr ?? pane.id,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (bucket == FfiInboxBucket.needsYou) ...<Widget>[
                    const SizedBox(width: 6),
                    const NeedsYouPill(compact: true),
                  ] else if (bucket == FfiInboxBucket.working) ...<Widget>[
                    const SizedBox(width: 6),
                    InstrumentSpinner(size: 13, color: tokens.signalWorking),
                  ] else if (bucket == FfiInboxBucket.done) ...<Widget>[
                    const SizedBox(width: 6),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: tokens.signalDone,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExpandedInboxZone extends StatelessWidget {
  const _ExpandedInboxZone({
    required this.controller,
    required this.activeQualified,
    required this.onSelectItem,
  });

  final AnywhereController controller;
  final String? activeQualified;
  final Future<void> Function(FfiInboxItem item) onSelectItem;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = controller.snapshot;
    final inbox = snapshot?.inboxPriority;
    final spacesById = <String, FfiSpaceSnapshot>{
      for (final s in snapshot?.spaces ?? const <FfiSpaceSnapshot>[]) s.id: s,
    };
    final items = <FfiInboxItem>[
      ...?inbox?.pinned,
      if (inbox != null)
        for (final sec in inbox.sections) ...sec.items,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Text('Inbox', style: AnywhereTypography.sectionKicker(tokens)),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final space = spacesById[item.spaceId];
              final selected = item.qualifiedTerminal == activeQualified;
              final isUrgent =
                  item.effectiveBucket == FfiInboxBucket.needsYou;
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected
                        ? tokens.bgSurfaceRaised
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: selected
                        ? Border.all(
                            color: isUrgent
                                ? tokens.signalNeedsYou.withValues(alpha: 0.45)
                                : tokens.borderTopHighlight,
                            width: 1,
                          )
                        : null,
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: () => unawaited(onSelectItem(item)),
                      borderRadius: BorderRadius.circular(10),
                      hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          child: Row(
                            children: <Widget>[
                              SpaceIdentityTile(
                                name: space?.name ?? item.spaceName,
                                color: space?.color ??
                                    const FfiSpaceColor(
                                      preset: FfiSpaceColorPreset.indigo,
                                    ),
                                emoji: space?.emoji,
                                size: 28,
                                radius: 7,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: <Widget>[
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            item.title,
                                            style:
                                                AnywhereTypography.cardPrimary(
                                              tokens,
                                            ).copyWith(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (!isUrgent) ...<Widget>[
                                          const SizedBox(width: 6),
                                          if (item.effectiveBucket ==
                                                  FfiInboxBucket.done &&
                                              item.unread)
                                            Container(
                                              width: 7,
                                              height: 7,
                                              decoration: BoxDecoration(
                                                color: tokens.signalDone,
                                                shape: BoxShape.circle,
                                              ),
                                            )
                                          else if (item.effectiveBucket ==
                                              FfiInboxBucket.working)
                                            InstrumentSpinner(
                                              size: 13,
                                              color: tokens.signalWorking,
                                            )
                                          else
                                            Text(
                                              formatRelativeAge(item.sinceMs),
                                              style:
                                                  AnywhereTypography.microMeta(
                                                tokens,
                                              ).copyWith(fontSize: 11.5),
                                            ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: <Widget>[
                                        Expanded(
                                          child: Text(
                                            item.spaceName,
                                            style: AnywhereTypography.microMeta(
                                              tokens,
                                            ).copyWith(fontSize: 11.5),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (isUrgent) ...<Widget>[
                                          const SizedBox(width: 6),
                                          const NeedsYouPill(compact: true),
                                        ],
                                      ],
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
            },
          ),
        ),
      ],
    );
  }
}

class _SidebarFooterRow extends StatelessWidget {
  const _SidebarFooterRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        hoverColor: tokens.bgSurfaceHover,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 17, color: tokens.fgSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: AnywhereTypography.cardPrimary(tokens).copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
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
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../../l10n/l10n.dart';

/// Expanded Foldable / Tablet (>=720dp) left sidebar combining brand header,
/// quick Jump trigger, layer-by-layer drill-down Spaces zone, live Inbox list,
/// and footer actions.
class ExpandedSidebar extends StatelessWidget {
  const ExpandedSidebar({
    super.key,
    required this.controller,
    required this.selectedOverviewSpaceId,
    required this.activeQualified,
    required this.onOpenJump,
    required this.onOpenNew,
    required this.onSelectSpace,
    required this.onSelectTab,
    required this.onSelectPane,
    required this.onSelectInboxItem,
    required this.onOpenSettings,
    required this.onOpenMachines,
    this.demoChip,
  });

  static const double width = 272.0;

  final AnywhereController controller;
  final String? selectedOverviewSpaceId;
  final String? activeQualified;
  final VoidCallback onOpenJump;
  final VoidCallback onOpenNew;
  final ValueChanged<FfiSpaceSnapshot> onSelectSpace;
  final void Function(FfiSpaceSnapshot space, FfiTabSnapshot tab) onSelectTab;
  final Future<void> Function(FfiSpaceSnapshot space, FfiPaneSnapshot pane)
      onSelectPane;
  final Future<void> Function(FfiInboxItem item) onSelectInboxItem;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenMachines;
  final Widget? demoChip;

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
              // Brand header
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 12, 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      key: const Key('sidebar-emblem'),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: tokens.accentButton,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        LucideIcons300.terminal,
                        size: 14,
                        color: tokens.onAccent,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'anywhere',
                        style: AnywhereTypography.terminalMono(
                          color: tokens.fgPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ?demoChip,
                  ],
                ),
              ),
              // Recessed search trigger
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Semantics(
                  button: true,
                  label: context.l10n.shellJumpAndSearch,
                  child: Tooltip(
                    message: context.l10n.shellJumpAndSearch,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: onOpenJump,
                        borderRadius: BorderRadius.circular(10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 48),
                          child: Center(
                            child: Container(
                              key: const Key('sidebar-jump-trigger'),
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.isLight
                                    ? tokens.bgCanvas
                                    : tokens.bgSurface,
                                borderRadius: BorderRadius.circular(12),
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
                                      context.l10n.shellJumpHint,
                                      style: AnywhereTypography.cardSecondary(
                                        tokens,
                                      ).copyWith(color: tokens.fgMuted),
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
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(
                                        color: tokens.borderTopHighlight,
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
              // Upper half: Layer-by-layer drill-down Spaces zone
              Expanded(
                flex: 5,
                child: _ExpandedSpacesZone(
                  controller: controller,
                  selectedOverviewSpaceId: selectedOverviewSpaceId,
                  activeQualified: activeQualified,
                  onOpenNew: onOpenNew,
                  onSelectSpace: onSelectSpace,
                  onSelectTab: onSelectTab,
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
                      label: context.l10n.commonSettings,
                      onTap: onOpenSettings,
                    ),
                    _SidebarFooterRow(
                      icon: LucideIcons300.plus,
                      label: context.l10n.sidebarAddMachine,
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

class _ExpandedSpacesZone extends StatefulWidget {
  const _ExpandedSpacesZone({
    required this.controller,
    required this.selectedOverviewSpaceId,
    required this.activeQualified,
    required this.onOpenNew,
    required this.onSelectSpace,
    required this.onSelectTab,
    required this.onSelectPane,
  });

  final AnywhereController controller;
  final String? selectedOverviewSpaceId;
  final String? activeQualified;
  final VoidCallback onOpenNew;
  final ValueChanged<FfiSpaceSnapshot> onSelectSpace;
  final void Function(FfiSpaceSnapshot space, FfiTabSnapshot tab) onSelectTab;
  final Future<void> Function(FfiSpaceSnapshot space, FfiPaneSnapshot pane)
      onSelectPane;

  @override
  State<_ExpandedSpacesZone> createState() => _ExpandedSpacesZoneState();
}

class _ExpandedSpacesZoneState extends State<_ExpandedSpacesZone> {
  String? _drillSpaceId;
  String? _drillTabId;

  @override
  void didUpdateWidget(covariant _ExpandedSpacesZone oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _drillSpaceId = null;
      _drillTabId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = widget.controller.snapshot;
    final spaces = snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
    final inboxByPane = inboxItemsByPane(snapshot);

    final activeSpace = _drillSpaceId != null
        ? spaces.where((s) => s.id == _drillSpaceId).firstOrNull
        : null;
    final activeTab = activeSpace != null && _drillTabId != null
        ? activeSpace.tabs.where((t) => t.id == _drillTabId).firstOrNull
        : null;

    if (activeSpace != null && activeTab != null) {
      return _buildPanesLevel(tokens, activeSpace, activeTab, inboxByPane);
    }
    if (activeSpace != null) {
      return _buildTabsLevel(tokens, activeSpace, inboxByPane);
    }
    return _buildSpacesLevel(tokens, spaces);
  }

  Widget _buildSpacesLevel(
    AnywhereTokens tokens,
    List<FfiSpaceSnapshot> spaces,
  ) {
    final byMachine = <String, List<FfiSpaceSnapshot>>{};
    for (final s in spaces) {
      byMachine.putIfAbsent(s.machineId, () => <FfiSpaceSnapshot>[]).add(s);
    }
    final names = <String, String>{
      for (final m in widget.controller.snapshot?.machines ??
          const <FfiMachineStatus>[])
        m.machineId: m.name,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InstrumentSectionHeader(
          context.l10n.navSpaces,
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
          trailing: InstrumentIconButton(
            icon: LucideIcons300.plus,
            tooltip: context.l10n.commonNew,
            iconSize: 16,
            visualSize: 34,
            iconColor: tokens.fgSecondary,
            onPressed: widget.onOpenNew,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            children: <Widget>[
              for (final entry in byMachine.entries) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                  child: Text(
                    names[entry.key] ?? entry.key,
                    style: AnywhereTypography.microMeta(tokens),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final space in entry.value)
                  _buildSpaceRow(tokens, space),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpaceRow(AnywhereTokens tokens, FfiSpaceSnapshot space) {
    final selected = widget.selectedOverviewSpaceId == space.id;
    final attention = spaceAttentionCount(space);
    final working = spaceIsWorking(space);

    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? tokens.navIndicator : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() {
              _drillSpaceId = space.id;
              _drillTabId = null;
            });
            widget.onSelectSpace(space);
          },
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
              child: Row(
                children: <Widget>[
                  SpaceIdentityTile(
                    name: space.name,
                    color: space.color,
                    emoji: space.emoji,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      space.name,
                      style: AnywhereTypography.cardPrimary(tokens)
                          .copyWith(fontSize: 14),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (attention > 0) ...<Widget>[
                    const SizedBox(width: 6),
                    AttentionCountPill(count: attention),
                  ] else if (working) ...<Widget>[
                    const SizedBox(width: 6),
                    InstrumentSpinner(size: 13, color: tokens.signalWorking),
                  ],
                  const SizedBox(width: 4),
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons300.chevronRight,
                      size: 14,
                      color: tokens.fgMuted.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabsLevel(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    Map<String, FfiInboxItem> inboxByPane,
  ) {
    final activeTabId = space.activeTab ?? space.tabs.firstOrNull?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
          child: Row(
            children: <Widget>[
              InstrumentIconButton(
                icon: LucideIcons300.arrowLeft,
                tooltip: context.l10n.sidebarBackToSpaces,
                iconSize: 16,
                visualSize: 34,
                iconColor: tokens.fgPrimary,
                onPressed: () => setState(() {
                  _drillSpaceId = null;
                  _drillTabId = null;
                }),
              ),
              SpaceIdentityTile(
                name: space.name,
                color: space.color,
                emoji: space.emoji,
                size: 16,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  space.name,
                  style: AnywhereTypography.cardPrimary(tokens)
                      .copyWith(fontSize: 13.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              InstrumentIconButton(
                icon: LucideIcons300.plus,
                tooltip: context.l10n.commonNew,
                iconSize: 15,
                visualSize: 34,
                iconColor: tokens.fgMuted,
                onPressed: widget.onOpenNew,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
            children: <Widget>[
              for (final tab in space.tabs)
                _buildSidebarTabRow(
                  tokens,
                  space,
                  tab,
                  isActive: tab.id == activeTabId,
                  inboxByPane: inboxByPane,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidebarTabRow(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    FfiTabSnapshot tab, {
    required bool isActive,
    required Map<String, FfiInboxItem> inboxByPane,
  }) {
    final label = spaceTabDisplayLabel(tab, inboxByPane: inboxByPane);
    final attention = tab.panes.where(paneNeedsAttention).length;
    final working =
        tab.panes.any((p) => p.status == 'working') || tab.status == 'working';

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: isActive ? tokens.navIndicator : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _drillTabId = tab.id);
            widget.onSelectTab(space, tab);
          },
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
              child: Row(
                children: <Widget>[
                  PaneMapIcon(
                    tab: tab,
                    width: 19,
                    height: 14,
                    filledFocused: true,
                    activeTab: isActive,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          label,
                          style: AnywhereTypography.cardPrimary(tokens)
                              .copyWith(fontSize: 13.5, fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          context.l10n.spacesPaneCount(tab.panes.length),
                          style: AnywhereTypography.microMeta(tokens)
                              .copyWith(fontSize: 11),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (attention > 0) ...<Widget>[
                    const SizedBox(width: 6),
                    AttentionCountPill(count: attention),
                  ] else if (working) ...<Widget>[
                    const SizedBox(width: 6),
                    InstrumentSpinner(size: 13, color: tokens.signalWorking),
                  ],
                  const SizedBox(width: 4),
                  ExcludeSemantics(
                    child: Icon(
                      LucideIcons300.chevronRight,
                      size: 14,
                      color: tokens.fgMuted.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPanesLevel(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    FfiTabSnapshot tab,
    Map<String, FfiInboxItem> inboxByPane,
  ) {
    final tabLabel = spaceTabDisplayLabel(tab, inboxByPane: inboxByPane);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 10, 2),
          child: Row(
            children: <Widget>[
              InstrumentIconButton(
                icon: LucideIcons300.arrowLeft,
                tooltip: context.l10n.sidebarBackToTabs,
                iconSize: 16,
                visualSize: 34,
                iconColor: tokens.fgPrimary,
                onPressed: () => setState(() => _drillTabId = null),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      tabLabel,
                      style: AnywhereTypography.cardPrimary(tokens)
                          .copyWith(fontSize: 13.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      space.name,
                      style: AnywhereTypography.microMeta(tokens)
                          .copyWith(fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
            children: <Widget>[
              for (final pane in tab.panes)
                _buildSidebarPaneRow(tokens, space, pane, inboxByPane),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSidebarPaneRow(
    AnywhereTokens tokens,
    FfiSpaceSnapshot space,
    FfiPaneSnapshot pane,
    Map<String, FfiInboxItem> inboxByPane,
  ) {
    final qualified = pane.qualifiedTerminal ??
        (pane.terminalAddr != null
            ? '${space.machineId}/${pane.terminalAddr}'
            : null);
    final selected = qualified != null && qualified == widget.activeQualified;
    final bucket = StatusGlyph.bucketForStatus(pane.status);
    final label = paneDisplayLabel(pane, inboxByPane[pane.id]);
    final shell = isShellPaneName(label);

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? tokens.navIndicator : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => unawaited(widget.onSelectPane(space, pane)),
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: <Widget>[
                  Icon(
                    shell ? LucideIcons300.squareTerminal : LucideIcons300.bot,
                    size: 15,
                    color: tokens.fgSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (bucket != FfiInboxBucket.idle) ...<Widget>[
                    const SizedBox(width: 6),
                    StatusGlyph(bucket: bucket, size: 13),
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
    final items = <FfiInboxItem>[
      ...?inbox?.pinned,
      if (inbox != null)
        for (final sec in inbox.sections) ...sec.items,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        InstrumentSectionHeader(
          context.l10n.navInbox,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final selected = item.qualifiedTerminal == activeQualified;
              final isUrgent =
                  item.effectiveBucket == FfiInboxBucket.needsYou;
              return Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected ? tokens.navIndicator : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      onTap: () => unawaited(onSelectItem(item)),
                      borderRadius: BorderRadius.circular(10),
                                  child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          child: Row(
                            children: <Widget>[
                              StatusGlyph(
                                bucket: item.effectiveBucket,
                                size: 14,
                                unread: item.unread,
                              ),
                              const SizedBox(width: 10),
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
                                        const SizedBox(width: 6),
                                        Text(
                                          formatRelativeAge(
                                            item.sinceMs,
                                            l10n: context.l10n,
                                          ),
                                          style: AnywhereTypography.microMeta(
                                            tokens,
                                          ).copyWith(fontSize: 11.5),
                                        ),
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
                                            ).copyWith(
                                              fontSize: 11.5,
                                              color: isUrgent
                                                  ? tokens.signalNeedsYou
                                                  : null,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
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

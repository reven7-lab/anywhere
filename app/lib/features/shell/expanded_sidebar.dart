import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../spaces/spaces_view.dart';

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
    this.demoBanner,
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

  Map<String, FfiInboxItem> _inboxByPane(FfiAppSnapshot? snapshot) {
    final map = <String, FfiInboxItem>{};
    final inbox = snapshot?.inboxPriority;
    if (inbox == null) return map;
    for (final item in inbox.pinned) {
      map[item.paneId] = item;
    }
    for (final section in inbox.sections) {
      for (final item in section.items) {
        map[item.paneId] = item;
      }
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = widget.controller.snapshot;
    final spaces = snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
    final inboxByPane = _inboxByPane(snapshot);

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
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
                visualSize: 34,
                iconColor: tokens.fgMuted,
                onPressed: widget.onOpenNew,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
            children: <Widget>[
              for (final entry in byMachine.entries) ...<Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 2, 6, 4),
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
        color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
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
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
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
                    size: 26,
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
                tooltip: 'Back to Spaces',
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
                size: 22,
                radius: 6,
              ),
              const SizedBox(width: 8),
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
                tooltip: 'New',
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
        color: isActive
            ? tokens.bgSurfaceRaised.withValues(alpha: 0.7)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _drillTabId = tab.id);
            widget.onSelectTab(space, tab);
          },
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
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
                          '${tab.panes.length} ${tab.panes.length == 1 ? 'pane' : 'panes'}',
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
                tooltip: 'Back to Tabs',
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
        color: selected ? tokens.bgSurfaceRaised : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () => unawaited(widget.onSelectPane(space, pane)),
          borderRadius: BorderRadius.circular(10),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.6),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 42),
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
                      label,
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

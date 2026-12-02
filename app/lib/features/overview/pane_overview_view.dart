import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../terminal/terminal_canvas.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../inbox/inbox_view.dart';

/// Matte Space Detail & Multi-Pane Thumbnail Overview with capsule tab pills,
/// proportional live split-pane previews, and a docked `+ Terminal` action.
class PaneOverviewView extends StatefulWidget {
  const PaneOverviewView({
    super.key,
    required this.controller,
    required this.onSelectPane,
    required this.onClose,
    this.spaceId,
    this.tabId,
    this.compactMode = true,
    this.onToggleSidebar,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onSelectPane;
  final VoidCallback onClose;
  final String? spaceId;
  final String? tabId;
  final bool compactMode;
  final VoidCallback? onToggleSidebar;

  @override
  State<PaneOverviewView> createState() => _PaneOverviewViewState();
}

class _PaneOverviewViewState extends State<PaneOverviewView> {
  String? _selectedTabId;
  String? _lastAttachedSignature;

  @override
  void initState() {
    super.initState();
    _selectedTabId = widget.tabId;
    widget.controller.snapshotListenable.addListener(_syncThumbnails);
    _syncThumbnails();
  }

  @override
  void didUpdateWidget(covariant PaneOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.snapshotListenable.removeListener(_syncThumbnails);
      widget.controller.snapshotListenable.addListener(_syncThumbnails);
      _lastAttachedSignature = null;
    }
    if (oldWidget.spaceId != widget.spaceId || oldWidget.tabId != widget.tabId) {
      _selectedTabId = widget.tabId;
      _lastAttachedSignature = null;
    }
    _syncThumbnails();
  }

  @override
  void dispose() {
    widget.controller.snapshotListenable.removeListener(_syncThumbnails);
    unawaited(widget.controller.clearOverviewThumbnails());
    super.dispose();
  }

  ({FfiSpaceSnapshot space, FfiTabSnapshot tab, FfiPaneSnapshot? focusedPane})?
      _resolveCurrent() {
    final snapshot = widget.controller.snapshot;
    if (snapshot == null) return null;
    FfiSpaceSnapshot? space = resolveSpaceById(snapshot, widget.spaceId);
    final activeCtx = resolveActivePane(snapshot);
    space ??= activeCtx?.space ?? snapshot.spaces.firstOrNull;
    if (space == null) return null;

    final preferredTabId = _selectedTabId ??
        (activeCtx?.space.id == space.id ? activeCtx?.tab.id : null) ??
        space.activeTab;
    final tab = space.tabs.where((t) => t.id == preferredTabId).firstOrNull ??
        space.tabs.firstOrNull;
    if (tab == null) return null;

    final focused = tab.panes.where((p) => p.id == tab.focusedPane).firstOrNull ??
        tab.panes.firstOrNull;
    return (space: space, tab: tab, focusedPane: focused);
  }

  void _syncThumbnails() {
    final resolved = _resolveCurrent();
    if (resolved == null) return;
    final addrs = resolved.tab.panes
        .map((p) => p.terminalAddr)
        .whereType<String>()
        .toList(growable: false);
    if (addrs.isEmpty) return;
    final signature =
        '${resolved.space.machineId}:${resolved.tab.id}:${addrs.join(',')}';
    if (signature == _lastAttachedSignature) return;
    _lastAttachedSignature = signature;
    unawaited(
      widget.controller.attachOverviewThumbnails(
        machineId: resolved.space.machineId,
        terminalAddrs: addrs,
        cols: 60,
        rows: 18,
      ),
    );
  }

  Future<void> _selectTab(FfiTabSnapshot tab) async {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedTabId = tab.id;
      _lastAttachedSignature = null;
    });
    await widget.controller.client.tabSelect(tabId: tab.id);
    _syncThumbnails();
  }

  Future<void> _createTab(FfiSpaceSnapshot space) async {
    HapticFeedback.selectionClick();
    final createdId = await widget.controller.client.tabCreate(
      spaceId: space.id,
      name: 'tab-${space.tabs.length + 1}',
      argv: const <String>[],
    );
    if (mounted) {
      setState(() {
        _selectedTabId = createdId;
        _lastAttachedSignature = null;
      });
    }
    _syncThumbnails();
  }

  Future<void> _focusPane(
    FfiSpaceSnapshot space,
    FfiPaneSnapshot pane,
  ) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.setActivePane(paneId: pane.id);
    if (pane.terminalAddr != null) {
      widget.onSelectPane(space.machineId, pane.terminalAddr!, pane.id);
    }
  }

  Future<void> _splitPane(
    FfiPaneSnapshot targetPane,
    FfiLayoutAxis axis,
  ) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.paneSplit(
      targetPaneId: targetPane.id,
      axis: axis,
      argv: const <String>[],
    );
  }

  Future<void> _swapPane(
    List<FfiPaneSnapshot> panes,
    FfiPaneSnapshot pane,
  ) async {
    if (panes.length < 2) return;
    final idx = panes.indexWhere((p) => p.id == pane.id);
    final peer = panes[(idx + 1) % panes.length];
    HapticFeedback.selectionClick();
    await widget.controller.client.paneSwap(paneA: pane.id, paneB: peer.id);
  }

  Future<void> _renamePane(BuildContext context, FfiPaneSnapshot pane) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => HerdrRenameDialog(
        title: 'Rename Pane',
        label: 'Pane name',
        initialName: pane.name ?? '',
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await widget.controller.client.paneRename(
        paneId: pane.id,
        name: updated.trim(),
      );
    }
  }

  Future<void> _renameTab(BuildContext context, FfiTabSnapshot tab) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => HerdrRenameDialog(
        title: 'Rename Tab',
        label: 'Tab name',
        initialName: tab.name,
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await widget.controller.client.tabRename(
        tabId: tab.id,
        newName: updated.trim(),
      );
    }
  }

  Future<void> _renameSpace(
    BuildContext context,
    FfiSpaceSnapshot space,
  ) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => HerdrRenameDialog(
        title: 'Rename Space',
        label: 'Space name',
        initialName: space.name,
      ),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await widget.controller.client.spaceRename(
        spaceId: space.id,
        newName: updated.trim(),
      );
    }
  }

  Future<void> _closePane(FfiPaneSnapshot pane) async {
    HapticFeedback.mediumImpact();
    await widget.controller.client.paneClose(paneId: pane.id);
  }

  Future<void> _showPaneActionsSheet(
    BuildContext context, {
    required List<FfiPaneSnapshot> panes,
    required FfiPaneSnapshot pane,
  }) async {
    final tokens = AnywhereTokens.of(context);
    final label = paneDisplayLabel(
      pane,
      inboxItemsByPane(widget.controller.snapshot)[pane.id],
    );
    await showHerdrSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return HerdrSheetFrame(
          title: label,
          showCloseButton: false,
          showHeaderDivider: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (panes.length > 1)
                  HerdrActionTile(
                    icon: LucideIcons300.arrowLeftRight,
                    label: 'Swap',
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(_swapPane(panes, pane));
                    },
                  ),
                HerdrActionTile(
                  icon: LucideIcons300.pencil,
                  label: 'Rename',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_renamePane(context, pane));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.squareSplitHorizontal,
                  label: 'Split horizontal',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_splitPane(pane, FfiLayoutAxis.row));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.squareSplitVertical,
                  label: 'Split vertical',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_splitPane(pane, FfiLayoutAxis.column));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.trash2,
                  label: 'Close pane',
                  accentColor: tokens.signalDanger,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_closePane(pane));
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
      valueListenable: widget.controller.snapshotListenable,
      builder: (context, snapshot, _) {
        final tokens = AnywhereTokens.of(context);
        final resolved = _resolveCurrent();
        final space = resolved?.space;
        final tab = resolved?.tab;
        final panes = tab?.panes ?? const <FfiPaneSnapshot>[];
        final focusedPane = resolved?.focusedPane;

        final prefs = snapshot?.preferences;
        final preset = prefs != null
            ? AnywhereThemePresetMapping.fromFfi(prefs.themePreset)
            : AnywhereThemePreset.graphite;
        final terminalBg = GhosttyTerminalPalette.resolve(
          schemeIdOrConfig: prefs?.ghosttyScheme,
          tokens: tokens,
          preset: preset,
        ).background;

        return Material(
          color: tokens.bgCanvas,
          child: SafeArea(
            bottom: widget.compactMode,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _buildHeader(context, tokens, space: space, focusedPane: focusedPane),
                if (space != null && tab != null)
                  _buildTabStrip(context, tokens, space: space, activeTab: tab),
                Expanded(
                  child: space == null || tab == null || panes.isEmpty
                      ? Center(
                          child: Text(
                            'No panes in this tab.',
                            style: AnywhereTypography.cardSecondary(tokens),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, constraints) {
                            final paneLayout = _buildProportionalLayout(
                              context,
                              tokens: tokens,
                              space: space,
                              tab: tab,
                              terminalBg: terminalBg,
                            );
                            final content = Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: paneLayout,
                            );
                            if (constraints.maxHeight < 220) {
                              return SingleChildScrollView(
                                child: SizedBox(height: 260, child: content),
                              );
                            }
                            return content;
                          },
                        ),
                ),
                if (space != null && tab != null)
                  _buildBottomActionRow(
                    context,
                    tokens,
                    space: space,
                    tab: tab,
                    focusedPane: focusedPane,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AnywhereTokens tokens, {
    required FfiSpaceSnapshot? space,
    required FfiPaneSnapshot? focusedPane,
  }) {
    final showSubtitle = !widget.compactMode && space != null;
    return Padding(
      key: const Key('overview-header'),
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
      child: Row(
        children: <Widget>[
          if (widget.compactMode)
            InstrumentIconButton(
              icon: LucideIcons300.arrowLeft,
              tooltip: 'Back',
              onPressed: widget.onClose,
              iconSize: 21,
            )
          else if (widget.onToggleSidebar != null)
            InstrumentIconButton(
              icon: LucideIcons300.panelLeft,
              tooltip: 'Toggle sidebar',
              onPressed: widget.onToggleSidebar,
              iconSize: 20,
            )
          else
            const SizedBox(width: 12),
          if (space != null) ...<Widget>[
            SpaceIdentityTile(
              name: space.name,
              color: space.color,
              emoji: space.emoji,
              size: 28,
              radius: 8,
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  space?.name ?? 'Space',
                  style: AnywhereTypography.screenTitle(tokens).copyWith(
                    fontSize: 20,
                    letterSpacing: -0.35,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (space != null) ...<Widget>[
                  const SizedBox(height: 1),
                  Text(
                    showSubtitle
                        ? '${space.machineId} · ${space.folder}'
                        : <String>[
                            if (space.gitBranch != null &&
                                space.gitBranch!.isNotEmpty)
                              space.gitBranch!,
                            space.machineId,
                          ].join(' · '),
                    style: AnywhereTypography.microMeta(tokens)
                        .copyWith(fontSize: 12),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (space != null)
            PopupMenuButton<String>(
              tooltip: 'Space actions',
              color: tokens.bgSurface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: tokens.borderHairline),
              ),
              onSelected: (value) {
                switch (value) {
                  case 'split_h':
                    if (focusedPane != null) {
                      unawaited(_splitPane(focusedPane, FfiLayoutAxis.row));
                    }
                  case 'split_v':
                    if (focusedPane != null) {
                      unawaited(_splitPane(focusedPane, FfiLayoutAxis.column));
                    }
                  case 'files':
                    unawaited(
                      AnywhereRouter.maybeOf(context)?.openFiles(
                            context,
                            machineId: space.machineId,
                            rootPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  case 'changes':
                    unawaited(
                      AnywhereRouter.maybeOf(context)?.openChanges(
                            context,
                            machineId: space.machineId,
                            repoPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  case 'worktrees':
                    unawaited(
                      AnywhereRouter.maybeOf(context)?.openWorktreeManager(
                            context,
                            machineId: space.machineId,
                            repoPath: space.folder,
                            spaceId: space.id,
                          ) ??
                          Future<void>.value(),
                    );
                  case 'rename_space':
                    unawaited(_renameSpace(context, space));
                }
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                if (focusedPane != null) ...<PopupMenuEntry<String>>[
                  const PopupMenuItem<String>(
                    value: 'split_h',
                    child: Text('Split horizontal'),
                  ),
                  const PopupMenuItem<String>(
                    value: 'split_v',
                    child: Text('Split vertical'),
                  ),
                ],
                const PopupMenuItem<String>(
                  value: 'files',
                  child: Text('Files'),
                ),
                const PopupMenuItem<String>(
                  value: 'changes',
                  child: Text('Changes'),
                ),
                const PopupMenuItem<String>(
                  value: 'worktrees',
                  child: Text('Worktrees'),
                ),
                const PopupMenuItem<String>(
                  value: 'rename_space',
                  child: Text('Rename Space'),
                ),
              ],
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: 48,
                  minHeight: 48,
                ),
                child: Center(
                  child: Icon(
                    LucideIcons300.ellipsisVertical,
                    size: 19,
                    color: tokens.fgSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabStrip(
    BuildContext context,
    AnywhereTokens tokens, {
    required FfiSpaceSnapshot space,
    required FfiTabSnapshot activeTab,
  }) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SingleChildScrollView(
        key: const Key('overview-tab-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: <Widget>[
            for (var i = 0; i < space.tabs.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 8),
              _buildTabPill(
                tokens,
                tab: space.tabs[i],
                selected: space.tabs[i].id == activeTab.id,
                isLight: isLight,
              ),
            ],
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'New tab',
              child: Tooltip(
                message: 'New tab',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    key: const Key('overview-new-tab-btn'),
                    onTap: () => unawaited(_createTab(space)),
                    borderRadius: BorderRadius.circular(999),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Center(
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: tokens.bgSurface,
                            shape: BoxShape.circle,
                            border: isLight
                                ? Border.all(color: tokens.borderHairline)
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons300.plus,
                            size: 16,
                            color: tokens.signalDone,
                            semanticLabel: '',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabPill(
    AnywhereTokens tokens, {
    required FfiTabSnapshot tab,
    required bool selected,
    required bool isLight,
  }) {
    final needs = tab.panes.any(paneNeedsAttention);
    final label = spaceTabDisplayLabel(
      tab,
      inboxByPane: inboxItemsByPane(widget.controller.snapshot),
    );
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      hint: 'Long press to rename',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('overview-tab-${tab.id}'),
          onTap: () => unawaited(_selectTab(tab)),
          onLongPress: () => unawaited(_renameTab(context, tab)),
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: selected ? tokens.navIndicator : tokens.bgSurface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? tokens.signalDone.withValues(alpha: 0.36)
                        : tokens.borderHairline,
                  ),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      label,
                      style: AnywhereTypography.cardPrimary(tokens).copyWith(
                        fontSize: 13.5,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                        color: selected ? tokens.fgPrimary : tokens.fgSecondary,
                      ),
                    ),
                    if (needs) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: tokens.signalNeedsYou,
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
      ),
    );
  }

  Widget _buildProportionalLayout(
    BuildContext context, {
    required AnywhereTokens tokens,
    required FfiSpaceSnapshot space,
    required FfiTabSnapshot tab,
    required Color terminalBg,
  }) {
    final paneById = <String, FfiPaneSnapshot>{
      for (final p in tab.panes) p.id: p,
    };
    final indexById = <String, int>{
      for (var i = 0; i < tab.panes.length; i++) tab.panes[i].id: i,
    };
    final built = _buildNodeWidget(
      context,
      tokens: tokens,
      space: space,
      tab: tab,
      node: tab.root,
      paneById: paneById,
      indexById: indexById,
      terminalBg: terminalBg,
    );
    if (built != null) return built;

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.85,
      ),
      itemCount: tab.panes.length,
      itemBuilder: (context, index) => _buildPaneCard(
        context,
        tokens: tokens,
        space: space,
        tab: tab,
        pane: tab.panes[index],
        paneIndex: index,
        terminalBg: terminalBg,
      ),
    );
  }

  Widget? _buildNodeWidget(
    BuildContext context, {
    required AnywhereTokens tokens,
    required FfiSpaceSnapshot space,
    required FfiTabSnapshot tab,
    required FfiLayoutNode node,
    required Map<String, FfiPaneSnapshot> paneById,
    required Map<String, int> indexById,
    required Color terminalBg,
  }) {
    if (node.kind == FfiLayoutNodeKind.block || node.children.isEmpty) {
      final pane = paneById[node.id];
      if (pane == null) return null;
      return _buildPaneCard(
        context,
        tokens: tokens,
        space: space,
        tab: tab,
        pane: pane,
        paneIndex: indexById[pane.id] ?? 0,
        terminalBg: terminalBg,
      );
    }

    if (node.kind == FfiLayoutNodeKind.stack) {
      final active =
          node.children.where((c) => c.id == node.activeChild).firstOrNull ??
              node.children.first;
      return _buildNodeWidget(
        context,
        tokens: tokens,
        space: space,
        tab: tab,
        node: active,
        paneById: paneById,
        indexById: indexById,
        terminalBg: terminalBg,
      );
    }

    final childWidgets = <Widget>[];
    for (final child in node.children) {
      final built = _buildNodeWidget(
        context,
        tokens: tokens,
        space: space,
        tab: tab,
        node: child,
        paneById: paneById,
        indexById: indexById,
        terminalBg: terminalBg,
      );
      if (built != null) {
        childWidgets.add(built);
      }
    }
    if (childWidgets.isEmpty) return null;
    if (childWidgets.length == 1) return childWidgets.first;

    if (node.kind == FfiLayoutNodeKind.row) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (var i = 0; i < childWidgets.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: childWidgets[i]),
          ],
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < childWidgets.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 10),
          Expanded(child: childWidgets[i]),
        ],
      ],
    );
  }

  Widget _buildPaneCard(
    BuildContext context, {
    required AnywhereTokens tokens,
    required FfiSpaceSnapshot space,
    required FfiTabSnapshot tab,
    required FfiPaneSnapshot pane,
    required int paneIndex,
    required Color terminalBg,
  }) {
    final label = paneDisplayLabel(
      pane,
      inboxItemsByPane(widget.controller.snapshot)[pane.id],
    );
    final bucket = StatusGlyph.bucketForStatus(pane.status);
    final needs = bucket == FfiInboxBucket.needsYou;
    final shell = isShellPaneName(pane.name);

    return HerdrGroupCard(
      key: Key('overview-pane-card-${pane.id}'),
      borderRadius: BorderRadius.circular(16),
      urgent: needs,
      borderColor: needs
          ? tokens.signalNeedsYou.withValues(alpha: 0.85)
          : tokens.borderTopHighlight,
      borderWidth: needs ? 1.5 : 1.0,
      backgroundColor: terminalBg,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => unawaited(_focusPane(space, pane)),
          onLongPress: () => unawaited(
            _showPaneActionsSheet(context, panes: tab.panes, pane: pane),
          ),
          hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                height: 38,
                decoration: BoxDecoration(
                  color: needs
                      ? Color.lerp(tokens.bgSurface, tokens.signalNeedsYou, 0.10)
                      : tokens.bgSurface,
                  border: Border(
                    bottom: BorderSide(
                      color: needs
                          ? tokens.signalNeedsYou.withValues(alpha: 0.22)
                          : tokens.borderHairline,
                      width: 1,
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: shell
                            ? tokens.bgSurfaceRaised
                            : const Color(0xFFE47D44).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        shell
                            ? LucideIcons300.squareTerminal
                            : LucideIcons300.bot,
                        size: 13,
                        color: shell
                            ? tokens.fgSecondary
                            : const Color(0xFFE47D44),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        label,
                        style: AnywhereTypography.cardPrimary(tokens).copyWith(
                          fontSize: 13.5,
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (needs) ...<Widget>[
                      const SizedBox(width: 6),
                      // The amber frame already says it; a pill would truncate the name.
                      Semantics(
                        label: 'Needs you',
                        child: Container(
                          key: const Key('overview-needs-dot'),
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: tokens.signalNeedsYou,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ] else if (bucket == FfiInboxBucket.working) ...<Widget>[
                      const SizedBox(width: 6),
                      InstrumentSpinner(size: 13, color: tokens.signalWorking),
                    ] else if (bucket == FfiInboxBucket.done) ...<Widget>[
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: tokens.signalDone,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: ColoredBox(
                  key: Key('pane-thumb-frame-$paneIndex'),
                  color: terminalBg,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: pane.terminalAddr != null
                        ? TerminalCanvasView(
                            controller: widget.controller,
                            machineId: space.machineId,
                            terminalAddr: pane.terminalAddr!,
                            isThumbnail: true,
                          )
                        : const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActionRow(
    BuildContext context,
    AnywhereTokens tokens, {
    required FfiSpaceSnapshot space,
    required FfiTabSnapshot tab,
    required FfiPaneSnapshot? focusedPane,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: <Widget>[
          Expanded(
            child: _BottomFlatButton(
              key: const Key('overview-add-terminal-btn'),
              icon: LucideIcons300.plus,
              label: 'Terminal',
              onTap: focusedPane != null
                  ? () => unawaited(_splitPane(focusedPane, FfiLayoutAxis.column))
                  : () => unawaited(_createTab(space)),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomFlatButton extends StatelessWidget {
  const _BottomFlatButton({
    super.key,
    this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData? icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return Semantics(
      button: true,
      label: icon != null ? '+ $label' : label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Container(
                height: 46,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: tokens.surfaceGradient(),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: tokens.borderTopHighlight,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    if (icon != null) ...<Widget>[
                      Icon(icon, size: 16, color: tokens.signalDone),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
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
        ),
      ),
    );
  }
}

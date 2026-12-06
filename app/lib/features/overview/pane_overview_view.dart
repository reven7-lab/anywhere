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
import '../../l10n/l10n.dart';

/// Space overview: a quiet header with `+` (new terminal), underlined text tabs,
/// and proportional live pane previews labelled underneath with their status.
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
  StreamSubscription<AppLifecyclePhase>? _lifecycleSub;

  @override
  void initState() {
    super.initState();
    _selectedTabId = widget.tabId;
    widget.controller.snapshotListenable.addListener(_syncThumbnails);
    _bindLifecycle();
    _syncThumbnails();
  }

  void _bindLifecycle() {
    _lifecycleSub?.cancel();
    _lifecycleSub = widget.controller.platform.lifecycleBridge.stream.listen((
      phase,
    ) {
      if (phase == AppLifecyclePhase.foregroundActive && mounted) {
        _lastAttachedSignature = null;
        _syncThumbnails();
      }
    });
  }

  @override
  void didUpdateWidget(covariant PaneOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.snapshotListenable.removeListener(_syncThumbnails);
      widget.controller.snapshotListenable.addListener(_syncThumbnails);
      _bindLifecycle();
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
    _lifecycleSub?.cancel();
    _lifecycleSub = null;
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
    final machineStatus = widget.controller.snapshot?.machines
        .where((m) => m.machineId == resolved.space.machineId)
        .firstOrNull;
    if (machineStatus != null &&
        machineStatus.state != FfiMachineConnectionState.connected) {
      _lastAttachedSignature = null;
      return;
    }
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
      widget.controller
          .attachOverviewThumbnails(
            machineId: resolved.space.machineId,
            terminalAddrs: addrs,
            cols: 60,
            rows: 18,
          )
          .catchError((_) => const <FfiTerminalFrame>[]),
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
        title: context.l10n.overviewRenamePane,
        label: context.l10n.overviewPaneName,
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
        title: context.l10n.overviewRenameTab,
        label: context.l10n.overviewTabName,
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
        title: context.l10n.overviewRenameSpace,
        label: context.l10n.overviewSpaceName,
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
                    label: context.l10n.overviewSwap,
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(_swapPane(panes, pane));
                    },
                  ),
                HerdrActionTile(
                  icon: LucideIcons300.pencil,
                  label: context.l10n.commonRename,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_renamePane(context, pane));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.squareSplitHorizontal,
                  label: context.l10n.overviewSplitHorizontal,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_splitPane(pane, FfiLayoutAxis.row));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.squareSplitVertical,
                  label: context.l10n.overviewSplitVertical,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_splitPane(pane, FfiLayoutAxis.column));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.trash2,
                  label: context.l10n.overviewClosePane,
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
        final preset = AnywhereThemePresetMapping.of(context);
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
                            context.l10n.overviewNoPanes,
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
                const SizedBox(height: 12),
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
    final showFolder = !widget.compactMode && space != null;
    return Padding(
      key: const Key('overview-header'),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: <Widget>[
          if (widget.compactMode)
            InstrumentIconButton(
              icon: LucideIcons300.arrowLeft,
              tooltip: context.l10n.commonBack,
              onPressed: widget.onClose,
              iconSize: 21,
            )
          else if (widget.onToggleSidebar != null)
            InstrumentIconButton(
              icon: LucideIcons300.panelLeft,
              tooltip: context.l10n.terminalToggleSidebar,
              onPressed: widget.onToggleSidebar,
              iconSize: 20,
            )
          else
            const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    if (space != null) ...<Widget>[
                      SpaceIdentityTile(
                        name: space.name,
                        color: space.color,
                        emoji: space.emoji,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: Text(
                        space?.name ?? context.l10n.overviewSpaceFallback,
                        style: AnywhereTypography.title(tokens),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (space != null)
                  Text(
                    <String>[
                      if (space.gitBranch != null &&
                          space.gitBranch!.isNotEmpty)
                        space.gitBranch!,
                      machineDisplayName(
                        widget.controller.snapshot,
                        space.machineId,
                      ),
                      if (showFolder) space.folder,
                    ].join(' · '),
                    style: AnywhereTypography.microMeta(tokens),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          if (space != null)
            InstrumentIconButton(
              key: const Key('overview-add-terminal-btn'),
              icon: LucideIcons300.plus,
              tooltip: context.l10n.overviewNewTerminal,
              iconSize: 21,
              onPressed: focusedPane != null
                  ? () => unawaited(
                      _splitPane(focusedPane, FfiLayoutAxis.column),
                    )
                  : () => unawaited(_createTab(space)),
            ),
          if (space != null)
            PopupMenuButton<String>(
              tooltip: context.l10n.overviewSpaceActions,
              color: tokens.bgSurfaceRaised,
              surfaceTintColor: Colors.transparent,
              elevation: 4,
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
              itemBuilder: (menuContext) => <PopupMenuEntry<String>>[
                if (focusedPane != null) ...<PopupMenuEntry<String>>[
                  _overviewMenuItem(
                    tokens,
                    'split_h',
                    LucideIcons300.squareSplitHorizontal,
                    menuContext.l10n.overviewSplitHorizontal,
                  ),
                  _overviewMenuItem(
                    tokens,
                    'split_v',
                    LucideIcons300.squareSplitVertical,
                    menuContext.l10n.overviewSplitVertical,
                  ),
                  const PopupMenuDivider(height: 8),
                ],
                _overviewMenuItem(
                  tokens,
                  'files',
                  LucideIcons300.folder,
                  menuContext.l10n.terminalFiles,
                ),
                _overviewMenuItem(
                  tokens,
                  'changes',
                  LucideIcons300.fileDiff,
                  menuContext.l10n.terminalChanges,
                ),
                _overviewMenuItem(
                  tokens,
                  'worktrees',
                  LucideIcons300.gitBranch,
                  menuContext.l10n.terminalWorktrees,
                ),
                const PopupMenuDivider(height: 8),
                _overviewMenuItem(
                  tokens,
                  'rename_space',
                  LucideIcons300.pencil,
                  menuContext.l10n.overviewRenameSpace,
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
                    size: 20,
                    color: tokens.fgSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _overviewMenuItem(
    AnywhereTokens tokens,
    String value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: <Widget>[
          ExcludeSemantics(
            child: Icon(icon, size: 16, color: tokens.fgSecondary),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              label,
              style: AnywhereTypography.cardSecondary(tokens).copyWith(
                color: tokens.fgPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: tokens.borderHairline)),
      ),
      child: SingleChildScrollView(
        key: const Key('overview-tab-strip'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: <Widget>[
            for (final tab in space.tabs)
              _buildTabLabel(
                tokens,
                tab: tab,
                selected: tab.id == activeTab.id,
              ),
            InstrumentIconButton(
              key: const Key('overview-new-tab-btn'),
              icon: LucideIcons300.plus,
              tooltip: context.l10n.overviewNewTab,
              iconSize: 18,
              iconColor: tokens.fgSecondary,
              onPressed: () => unawaited(_createTab(space)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabLabel(
    AnywhereTokens tokens, {
    required FfiTabSnapshot tab,
    required bool selected,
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
      hint: context.l10n.overviewLongPressRename,
      child: InkWell(
        key: Key('overview-tab-${tab.id}'),
        onTap: () => unawaited(_selectTab(tab)),
        onLongPress: () => unawaited(_renameTab(context, tab)),
        child: AnimatedContainer(
          duration: Motion.of(context).short,
          curve: Motion.change,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? tokens.fgPrimary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                label,
                style: AnywhereTypography.cardPrimary(tokens).copyWith(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? tokens.fgPrimary : tokens.fgMuted,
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
    final isFocused = pane.id == tab.focusedPane || pane.focused;
    final radius = BorderRadius.circular(12);

    return PressScale(
      child: Material(
        key: Key('overview-pane-card-${pane.id}'),
        color: Colors.transparent,
        child: InkWell(
          onTap: () => unawaited(_focusPane(space, pane)),
          onLongPress: () => unawaited(
            _showPaneActionsSheet(context, panes: tab.panes, pane: pane),
          ),
          borderRadius: radius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: needs
                          ? tokens.signalNeedsYou
                          : (isFocused
                                ? tokens.fgPrimary.withValues(alpha: 0.65)
                                : tokens.borderHairline),
                      width: (needs || isFocused) ? 1.5 : 1.0,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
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
                ),
              ),
              SizedBox(
                key: Key('overview-pane-label-${pane.id}'),
                height: 36,
                child: Row(
                  children: <Widget>[
                    const SizedBox(width: 2),
                    if (needs)
                      Semantics(
                        label: context.l10n.statusNeedsYou,
                        child: Container(
                          key: const Key('overview-needs-dot'),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: tokens.signalNeedsYou,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    else
                      StatusGlyph(bucket: bucket, size: 12),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        style: AnywhereTypography.cardPrimary(tokens).copyWith(
                          fontSize: 13.5,
                          fontWeight: (isFocused || needs)
                              ? FontWeight.w600
                              : FontWeight.w500,
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: context.l10n.overviewPaneActions,
                      child: Tooltip(
                        message: context.l10n.overviewPaneActions,
                        child: InkWell(
                          key: Key('overview-pane-actions-${pane.id}'),
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            unawaited(
                              _showPaneActionsSheet(
                                context,
                                panes: tab.panes,
                                pane: pane,
                              ),
                            );
                          },
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Center(
                              child: Icon(
                                LucideIcons300.ellipsis,
                                size: 15,
                                color: tokens.fgMuted,
                                semanticLabel: '',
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
    );
  }
}

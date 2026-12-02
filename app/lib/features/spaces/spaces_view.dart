import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../inbox/inbox_view.dart';

typedef OpenSpaceOverviewCallback = void Function(
  FfiSpaceSnapshot space, {
  String? tabId,
});

final RegExp _digitsOnlyRe = RegExp(r'^\d+$');
final RegExp _autoTerminalNameRe = RegExp(r'^t\d+$', caseSensitive: false);

/// Resolves a readable label for a Tab inside a Space card: preserves named
/// tabs while surfacing the underlying pane/program label for auto-numbered
/// single-pane tabs (e.g. `"1"` -> `"pi-agent"`).
String spaceTabDisplayLabel(
  FfiTabSnapshot tab, {
  Map<String, FfiInboxItem> inboxByPane = const <String, FfiInboxItem>{},
}) {
  final rawName = tab.name.trim();
  final isAutoNumeric = !tab.named && _digitsOnlyRe.hasMatch(rawName);
  if (rawName.isNotEmpty && !isAutoNumeric) {
    return rawName;
  }
  if (tab.panes.length == 1) {
    final pane = tab.panes.first;
    final resolved = paneDisplayLabel(pane, inboxByPane[pane.id]);
    if (resolved.isNotEmpty) return resolved;
  }
  return rawName.isNotEmpty ? 'Tab $rawName' : 'Terminal';
}

String paneDisplayLabel(FfiPaneSnapshot pane, FfiInboxItem? inbox) {
  final name = pane.name?.trim() ?? '';
  if (name.isNotEmpty && !_autoTerminalNameRe.hasMatch(name)) {
    return name;
  }
  final program = inbox?.program.name.trim() ?? '';
  if (program.isNotEmpty) {
    return program;
  }
  if (name.isNotEmpty) return name;
  final addr = pane.terminalAddr?.trim() ?? '';
  return addr.isNotEmpty ? addr : 'shell';
}

/// Matte machine-grouped Spaces screen using clean layer-by-layer drill-down:
/// Level 1 shows flat Space rows, tapping a Space switches to Level 2 (its Tabs
/// and linked Worktrees), and tapping a Tab enters Pane Overview.
class SpacesView extends StatefulWidget {
  const SpacesView({
    super.key,
    required this.controller,
    required this.onOpenTerminal,
    this.onOpenSpaceOverview,
    this.selectedSpaceId,
    this.onSelectedSpaceChanged,
    this.horizontalGutter = 16.0,
    this.bottomClearance = 24.0,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onOpenTerminal;
  final OpenSpaceOverviewCallback? onOpenSpaceOverview;
  final String? selectedSpaceId;
  final ValueChanged<String?>? onSelectedSpaceChanged;
  final double horizontalGutter;
  final double bottomClearance;

  @override
  State<SpacesView> createState() => _SpacesViewState();
}

class _SpacesViewState extends State<SpacesView> {
  final Map<String, List<FfiHostReadinessIssue>> _readinessByMachine =
      <String, List<FfiHostReadinessIssue>>{};
  final Set<String> _checkedReadiness = <String>{};
  String? _localSelectedSpaceId;

  String? get _effectiveSelectedSpaceId => widget.onSelectedSpaceChanged != null
      ? widget.selectedSpaceId
      : _localSelectedSpaceId;

  void _setSelectedSpaceId(String? spaceId) {
    HapticFeedback.selectionClick();
    if (widget.onSelectedSpaceChanged != null) {
      widget.onSelectedSpaceChanged!(spaceId);
    } else {
      setState(() => _localSelectedSpaceId = spaceId);
    }
  }

  @override
  void initState() {
    super.initState();
    widget.controller.snapshotListenable.addListener(_refreshReadinessIfNeeded);
    _refreshReadinessIfNeeded();
  }

  @override
  void didUpdateWidget(covariant SpacesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.snapshotListenable
          .removeListener(_refreshReadinessIfNeeded);
      widget.controller.snapshotListenable
          .addListener(_refreshReadinessIfNeeded);
      _checkedReadiness.clear();
      _refreshReadinessIfNeeded();
    }
  }

  @override
  void dispose() {
    widget.controller.snapshotListenable
        .removeListener(_refreshReadinessIfNeeded);
    super.dispose();
  }

  void _refreshReadinessIfNeeded() {
    final machines =
        widget.controller.snapshot?.machines ?? const <FfiMachineStatus>[];
    for (final m in machines) {
      if (m.state == FfiMachineConnectionState.connected &&
          !_checkedReadiness.contains(m.machineId)) {
        _checkedReadiness.add(m.machineId);
        unawaited(_loadReadiness(m.machineId));
      }
    }
  }

  Future<void> _loadReadiness(String machineId) async {
    try {
      final issues = await widget.controller.client.checkHostReadiness(
        machineId: machineId,
      );
      if (mounted) {
        setState(() => _readinessByMachine[machineId] = issues);
      }
    } catch (_) {
      // Ignore transient host check errors.
    }
  }

  Future<void> _openTab(FfiSpaceSnapshot space, FfiTabSnapshot tab) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.tabSelect(tabId: tab.id);
    final pane = tab.panes
            .where((p) => p.id == tab.focusedPane)
            .firstOrNull ??
        tab.panes.firstOrNull;
    if (pane != null) {
      await widget.controller.client.setActivePane(paneId: pane.id);
    }
    if (widget.onOpenSpaceOverview != null) {
      widget.onOpenSpaceOverview!(space, tabId: tab.id);
      return;
    }
    if (pane != null && pane.terminalAddr != null) {
      widget.onOpenTerminal(space.machineId, pane.terminalAddr!, pane.id);
    }
  }

  Future<void> _openRecentSheet(BuildContext context) async {
    final tokens = AnywhereTokens.of(context);
    final recent =
        (widget.controller.snapshot?.recent ?? const <FfiRecentEntry>[])
            .take(20)
            .toList(growable: false);

    await showHerdrSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return HerdrSheetFrame(
          title: 'Recent Closed Tabs',
          leadingIcon: LucideIcons300.history,
          closeTooltip: 'Close recent tabs',
          showHeaderDivider: false,
          maxHeightFactor: 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
            child: recent.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No recently closed tabs.',
                        style: AnywhereTypography.cardSecondary(tokens),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: recent.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      color: tokens.borderHairline,
                    ),
                    itemBuilder: (context, index) {
                      final entry = recent[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    entry.tabName,
                                    style: AnywhereTypography.cardPrimary(
                                      tokens,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${entry.spaceName} · ${entry.machineId} · ${formatRelativeAge(entry.closedMs)}',
                                    style: AnywhereTypography.microMeta(tokens),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: () async {
                                  HapticFeedback.selectionClick();
                                  final reopened = await widget
                                      .controller.client
                                      .reopenRecent();
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                  await widget.controller.client.setActivePane(
                                    paneId: reopened.paneId,
                                  );
                                },
                                child: const Text('Reopen'),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }

  Future<void> _showSpaceMenu(
    BuildContext context,
    FfiSpaceSnapshot space,
    int indexInMachine,
    int machineSpaceCount,
  ) async {
    final tokens = AnywhereTokens.of(context);
    final router = AnywhereRouter.maybeOf(context);
    await showHerdrSheet<void>(
      context: context,
      builder: (sheetCtx) {
        return HerdrSheetFrame(
          title: space.name,
          subtitle: space.folder,
          leading: SpaceIdentityTile(
            name: space.name,
            color: space.color,
            emoji: space.emoji,
            size: 32,
            radius: 8,
          ),
          showCloseButton: false,
          showHeaderDivider: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                HerdrActionTile(
                  icon: LucideIcons300.plus,
                  label: 'New Tab',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      router?.openNewMenu(
                            context,
                            machineId: space.machineId,
                            spaceId: space.id,
                            cwd: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.folder,
                  label: 'Files',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      router?.openFiles(
                            context,
                            machineId: space.machineId,
                            rootPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.fileDiff,
                  label: 'Changes',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      router?.openChanges(
                            context,
                            machineId: space.machineId,
                            repoPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.gitBranch,
                  label: 'Worktrees',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      router?.openWorktreeManager(
                            context,
                            machineId: space.machineId,
                            repoPath: space.folder,
                            spaceId: space.id,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                Divider(height: 12, color: tokens.borderHairline),
                HerdrActionTile(
                  icon: LucideIcons300.pencil,
                  label: 'Rename',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRenameDialog(context, space));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.palette,
                  label: 'Color & Leading Emoji',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRecolorDialog(context, space));
                  },
                ),
                if (indexInMachine > 0)
                  HerdrActionTile(
                    icon: LucideIcons300.arrowUp,
                    label: 'Move Up',
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(
                        widget.controller.client.spaceReorder(
                          spaceId: space.id,
                          index1Based: indexInMachine,
                        ),
                      );
                    },
                  ),
                if (indexInMachine < machineSpaceCount - 1)
                  HerdrActionTile(
                    icon: LucideIcons300.arrowDown,
                    label: 'Move Down',
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(
                        widget.controller.client.spaceReorder(
                          spaceId: space.id,
                          index1Based: indexInMachine + 2,
                        ),
                      );
                    },
                  ),
                HerdrActionTile(
                  icon: LucideIcons300.trash2,
                  label: 'Delete Space',
                  accentColor: tokens.signalDanger,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_confirmDeleteSpace(context, space));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showRenameDialog(
    BuildContext context,
    FfiSpaceSnapshot space,
  ) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => HerdrRenameDialog(
        title: 'Rename Space',
        label: 'Space name',
        initialName: space.name,
      ),
    );
    if (result != null && result.trim().isNotEmpty) {
      await widget.controller.client.spaceRename(
        spaceId: space.id,
        newName: result.trim(),
      );
    }
  }

  Future<void> _showRecolorDialog(
    BuildContext context,
    FfiSpaceSnapshot space,
  ) async {
    final result =
        await showDialog<({FfiSpaceColorPreset preset, String? emoji})>(
      context: context,
      builder: (_) => _RecolorSpaceDialog(
        initialPreset: space.color.preset,
        initialEmoji: space.emoji,
      ),
    );
    if (result != null) {
      await widget.controller.client.spaceRecolor(
        spaceId: space.id,
        color: FfiSpaceColor(preset: result.preset),
        emoji: result.emoji,
      );
    }
  }

  Future<void> _confirmDeleteSpace(
    BuildContext context,
    FfiSpaceSnapshot space,
  ) async {
    final tokens = AnywhereTokens.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Delete ${space.name}?'),
        content: const Text(
          'This removes the Space and closes its tabs on the remote Core.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: tokens.signalDanger),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.client.spaceDelete(spaceId: space.id);
    }
  }

  List<FfiSpaceSnapshot> _orderWithWorktrees(List<FfiSpaceSnapshot> list) {
    final byId = <String, FfiSpaceSnapshot>{for (final s in list) s.id: s};
    final childrenByParent = <String, List<FfiSpaceSnapshot>>{};
    final roots = <FfiSpaceSnapshot>[];
    for (final s in list) {
      final parentId = s.worktreeParentId;
      if (parentId != null && byId.containsKey(parentId)) {
        childrenByParent.putIfAbsent(parentId, () => <FfiSpaceSnapshot>[]).add(s);
      } else {
        roots.add(s);
      }
    }
    final ordered = <FfiSpaceSnapshot>[];
    for (final root in roots) {
      ordered.add(root);
      final children = childrenByParent[root.id];
      if (children != null) {
        ordered.addAll(children);
      }
    }
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FfiAppSnapshot?>(
      valueListenable: widget.controller.snapshotListenable,
      builder: (context, snapshot, _) {
        final tokens = AnywhereTokens.of(context);
        final machines = snapshot?.machines ?? const <FfiMachineStatus>[];
        final spaces = snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
        final recent = snapshot?.recent ?? const <FfiRecentEntry>[];
        final spacesByMachine = <String, List<FfiSpaceSnapshot>>{};
        for (final space in spaces) {
          spacesByMachine
              .putIfAbsent(space.machineId, () => <FfiSpaceSnapshot>[])
              .add(space);
        }
        final machineIds = <String>{
          for (final m in machines) m.machineId,
          ...spacesByMachine.keys,
        }.toList(growable: false);
        final inboxByPane = <String, FfiInboxItem>{};
        final inbox = snapshot?.inboxPriority;
        if (inbox != null) {
          for (final item in inbox.pinned) {
            inboxByPane[item.paneId] = item;
          }
          for (final section in inbox.sections) {
            for (final item in section.items) {
              inboxByPane[item.paneId] = item;
            }
          }
        }

        final selectedId = _effectiveSelectedSpaceId;
        final selectedSpace = selectedId != null
            ? spaces.where((s) => s.id == selectedId).firstOrNull
            : null;
        final spacesById = <String, FfiSpaceSnapshot>{
          for (final s in spaces) s.id: s,
        };

        final Widget activeLevel = selectedSpace != null
            ? _buildSpaceTabsLevel(
                context,
                tokens: tokens,
                space: selectedSpace,
                machineSpaces: spacesByMachine[selectedSpace.machineId] ??
                    const <FfiSpaceSnapshot>[],
                allSpaces: spaces,
                inboxByPane: inboxByPane,
              )
            : _buildSpacesRootLevel(
                context,
                tokens: tokens,
                machines: machines,
                machineIds: machineIds,
                spacesByMachine: spacesByMachine,
                spacesById: spacesById,
                recent: recent,
              );

        final duration = AnywhereMotion.resolve(context, AnywhereMotion.fluent);
        if (duration == Duration.zero) {
          return activeLevel;
        }
        return AnimatedSwitcher(
          duration: duration,
          switchInCurve: AnywhereMotion.enterCurve,
          switchOutCurve: AnywhereMotion.exitCurve,
          child: KeyedSubtree(
            key: ValueKey<String>(selectedSpace?.id ?? 'spaces-root'),
            child: activeLevel,
          ),
        );
      },
    );
  }

  Widget _buildSpacesRootLevel(
    BuildContext context, {
    required AnywhereTokens tokens,
    required List<FfiMachineStatus> machines,
    required List<String> machineIds,
    required Map<String, List<FfiSpaceSnapshot>> spacesByMachine,
    required Map<String, FfiSpaceSnapshot> spacesById,
    required List<FfiRecentEntry> recent,
  }) {
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              widget.horizontalGutter,
              10,
              widget.horizontalGutter - 6,
              4,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Spaces',
                    style: AnywhereTypography.screenTitle(tokens),
                  ),
                ),
                InstrumentIconButton(
                  icon: LucideIcons300.plus,
                  tooltip: 'New',
                  iconSize: 20,
                  filled: true,
                  visualSize: 38,
                  iconColor: tokens.signalDone,
                  onPressed: () => unawaited(
                    AnywhereRouter.maybeOf(context)?.openNewMenu(context) ??
                        Future<void>.value(),
                  ),
                ),
                InstrumentIconButton(
                  icon: LucideIcons300.settings,
                  tooltip: 'Settings',
                  iconSize: 20,
                  filled: true,
                  visualSize: 38,
                  onPressed: () => unawaited(
                    AnywhereRouter.maybeOf(context)?.openSettings(context) ??
                        Future<void>.value(),
                  ),
                ),
              ],
            ),
          ),
        ),
        for (final machineId in machineIds)
          SliverToBoxAdapter(
            child: _buildMachineGroup(
              context,
              tokens: tokens,
              machineId: machineId,
              status: machines
                  .where((m) => m.machineId == machineId)
                  .firstOrNull,
              spaces: _orderWithWorktrees(
                spacesByMachine[machineId] ?? const <FfiSpaceSnapshot>[],
              ),
              spacesById: spacesById,
            ),
          ),
        if (recent.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                widget.horizontalGutter,
                16,
                widget.horizontalGutter,
                0,
              ),
              child: HerdrGroupCard(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => unawaited(_openRecentSheet(context)),
                    hoverColor: tokens.bgSurfaceHover,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              LucideIcons300.history,
                              size: 16,
                              color: tokens.fgMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Recent closed tabs (${recent.length})',
                                style: AnywhereTypography.cardSecondary(
                                  tokens,
                                ).copyWith(color: tokens.fgPrimary),
                              ),
                            ),
                            Icon(
                              LucideIcons300.chevronRight,
                              size: 16,
                              color: tokens.fgMuted,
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
        SliverToBoxAdapter(
          child: SizedBox(height: widget.bottomClearance),
        ),
      ],
    );
  }

  Widget _buildSpaceTabsLevel(
    BuildContext context, {
    required AnywhereTokens tokens,
    required FfiSpaceSnapshot space,
    required List<FfiSpaceSnapshot> machineSpaces,
    required List<FfiSpaceSnapshot> allSpaces,
    required Map<String, FfiInboxItem> inboxByPane,
  }) {
    final activeTabId = space.activeTab ?? space.tabs.firstOrNull?.id;
    final worktrees = allSpaces
        .where((s) => s.worktreeParentId == space.id)
        .toList(growable: false);
    final idxInMachine = machineSpaces.indexWhere((s) => s.id == space.id);
    final subtitleParts = <String>[
      if (space.gitBranch != null && space.gitBranch!.isNotEmpty)
        space.gitBranch!,
      space.machineId,
    ];

    return CustomScrollView(
      key: Key('space-tabs-level-${space.id}'),
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              widget.horizontalGutter - 10,
              6,
              widget.horizontalGutter - 6,
              6,
            ),
            child: Row(
              children: <Widget>[
                InstrumentIconButton(
                  icon: LucideIcons300.arrowLeft,
                  tooltip: 'Back to Spaces',
                  iconSize: 20,
                  iconColor: tokens.fgPrimary,
                  onPressed: () => _setSelectedSpaceId(null),
                ),
                SpaceIdentityTile(
                  name: space.name,
                  color: space.color,
                  emoji: space.emoji,
                  size: 32,
                  radius: 9,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        space.name,
                        style: AnywhereTypography.cardPrimary(tokens).copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        subtitleParts.join(' · '),
                        style: AnywhereTypography.microMeta(tokens),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                InstrumentIconButton(
                  icon: LucideIcons300.plus,
                  tooltip: 'New Tab',
                  iconSize: 19,
                  filled: true,
                  visualSize: 36,
                  iconColor: tokens.signalDone,
                  onPressed: () => unawaited(
                    AnywhereRouter.maybeOf(context)?.openNewMenu(
                          context,
                          machineId: space.machineId,
                          spaceId: space.id,
                          cwd: space.folder,
                        ) ??
                        Future<void>.value(),
                  ),
                ),
                InstrumentIconButton(
                  icon: LucideIcons300.ellipsisVertical,
                  tooltip: 'Space actions',
                  iconSize: 18,
                  filled: true,
                  visualSize: 36,
                  onPressed: () => unawaited(
                    _showSpaceMenu(
                      context,
                      space,
                      idxInMachine >= 0 ? idxInMachine : 0,
                      machineSpaces.length,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              widget.horizontalGutter,
              8,
              widget.horizontalGutter,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                InstrumentSectionHeader(
                  'Tabs',
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                  trailing: Text(
                    '${space.tabs.length}',
                    style: AnywhereTypography.microMeta(tokens),
                  ),
                ),
                if (space.tabs.isEmpty)
                  HerdrGroupCard(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No tabs in this Space yet. Tap + to launch a terminal or agent.',
                      style: AnywhereTypography.cardSecondary(tokens),
                    ),
                  )
                else
                  HerdrGroupCard.list(
                    dividerIndent: 64,
                    children: <Widget>[
                      for (final tab in space.tabs)
                        _SpaceTabListRow(
                          tab: tab,
                          isActive: tab.id == activeTabId,
                          showActivePill:
                              tab.id == activeTabId && space.tabs.length > 1,
                          inboxByPane: inboxByPane,
                          onTap: () => unawaited(_openTab(space, tab)),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        if (worktrees.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                widget.horizontalGutter,
                16,
                widget.horizontalGutter,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  InstrumentSectionHeader(
                    'Worktrees',
                    padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                    trailing: Text(
                      '${worktrees.length}',
                      style: AnywhereTypography.microMeta(tokens),
                    ),
                  ),
                  HerdrGroupCard.list(
                    dividerIndent: 64,
                    children: <Widget>[
                      for (final wt in worktrees)
                        _SpaceListRow(
                          space: wt,
                          showWorktreePrefix: false,
                          onTap: () => _setSelectedSpaceId(wt.id),
                          onLongPress: () => unawaited(
                            _showSpaceMenu(
                              context,
                              wt,
                              machineSpaces.indexWhere((s) => s.id == wt.id),
                              machineSpaces.length,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: widget.bottomClearance),
        ),
      ],
    );
  }

  Widget _buildMachineGroup(
    BuildContext context, {
    required AnywhereTokens tokens,
    required String machineId,
    required FfiMachineStatus? status,
    required List<FfiSpaceSnapshot> spaces,
    required Map<String, FfiSpaceSnapshot> spacesById,
  }) {
    final isRebuilt = status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;
    final readiness =
        _readinessByMachine[machineId] ?? const <FfiHostReadinessIssue>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.horizontalGutter,
        14,
        widget.horizontalGutter,
        2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    InstrumentStatusDot(
                      color: tokens.colorForMachineState(
                        status?.state ?? FfiMachineConnectionState.disconnected,
                      ),
                      size: 7.5,
                    ),
                    const SizedBox(width: 7),
                    Icon(
                      LucideIcons300.monitor,
                      size: 13,
                      color: tokens.fgMuted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      machineId,
                      style: AnywhereTypography.sectionKicker(tokens)
                          .copyWith(color: tokens.fgSecondary),
                    ),
                    if (spaces.isNotEmpty) ...<Widget>[
                      const SizedBox(width: 6),
                      Text(
                        '· ${spaces.length}',
                        style: AnywhereTypography.microMeta(tokens),
                      ),
                    ],
                  ],
                ),
                if (isRebuilt)
                  InkWell(
                    onTap: () => unawaited(
                      widget.controller.connectMachineWithVault(machineId),
                    ),
                    borderRadius: BorderRadius.circular(7),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.signalNeedsYouBg,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        status?.hintLabel ?? 'rebuilt · Connect',
                        style: AnywhereTypography.microMeta(tokens).copyWith(
                          color: tokens.signalNeedsYou,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                for (final issue in readiness)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalNeedsYouBg,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          LucideIcons300.triangleAlert,
                          size: 11,
                          color: tokens.signalNeedsYou,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          issue.kind == FfiHostReadinessKind.linuxLingerDisabled
                              ? 'Linger disabled'
                              : 'Full Disk Access needed',
                          style: AnywhereTypography.microMeta(tokens).copyWith(
                            color: tokens.signalNeedsYou,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (spaces.isNotEmpty)
            HerdrGroupCard.list(
              dividerIndent: 64,
              children: <Widget>[
                for (var i = 0; i < spaces.length; i++)
                  _SpaceListRow(
                    space: spaces[i],
                    worktreeParentName: spaces[i].worktreeParentId != null
                        ? spacesById[spaces[i].worktreeParentId!]?.name
                        : null,
                    onTap: () => _setSelectedSpaceId(spaces[i].id),
                    onLongPress: () => unawaited(
                      _showSpaceMenu(context, spaces[i], i, spaces.length),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SpaceListRow extends StatelessWidget {
  const _SpaceListRow({
    required this.space,
    required this.onTap,
    required this.onLongPress,
    this.worktreeParentName,
    this.showWorktreePrefix = true,
  });

  final FfiSpaceSnapshot space;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final String? worktreeParentName;
  final bool showWorktreePrefix;

  bool _hasDone() {
    return space.tabs.any(
      (t) => t.panes.any((p) => p.status == 'done') || t.status == 'done',
    );
  }

  String _summarySubtitle() {
    final tabCount = space.tabs.length;
    final paneCount = space.tabs.fold<int>(
      0,
      (sum, t) => sum + t.panes.length,
    );
    final parts = <String>[
      if (showWorktreePrefix && space.worktreeParentId != null)
        worktreeParentName != null
            ? 'worktree · $worktreeParentName'
            : 'worktree',
      '$tabCount ${tabCount == 1 ? 'tab' : 'tabs'}',
      if (paneCount > 0) '$paneCount ${paneCount == 1 ? 'pane' : 'panes'}',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final attentionCount = spaceAttentionCount(space);
    final working = spaceIsWorking(space);
    final done = _hasDone();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('space-row-${space.id}'),
        onTap: onTap,
        onLongPress: onLongPress,
        hoverColor: tokens.bgSurfaceHover,
        splashColor: tokens.bgSurfaceHover,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                SpaceIdentityTile(
                  name: space.name,
                  color: space.color,
                  emoji: space.emoji,
                  size: 38,
                  radius: 10,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              space.name,
                              style: AnywhereTypography.cardPrimary(tokens),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (space.gitBranch != null &&
                              space.gitBranch!.isNotEmpty) ...<Widget>[
                            const SizedBox(width: 8),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.bgSurfaceRaised,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: tokens.borderHairline,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    ExcludeSemantics(
                                      child: Icon(
                                        LucideIcons300.gitBranch,
                                        size: 11,
                                        color: tokens.fgMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        space.gitBranch!,
                                        style: AnywhereTypography.terminalMono(
                                          color: tokens.fgSecondary,
                                          fontSize: 11,
                                          height: 1.2,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (space.gitDirtyCount > 0) ...<Widget>[
                                      const SizedBox(width: 5),
                                      Container(
                                        width: 5.5,
                                        height: 5.5,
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
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _summarySubtitle(),
                        style: AnywhereTypography.microMeta(tokens),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (attentionCount > 0) ...<Widget>[
                  AttentionCountPill(count: attentionCount),
                  const SizedBox(width: 6),
                ] else if (working) ...<Widget>[
                  InstrumentSpinner(
                    size: 14,
                    color: tokens.signalWorking,
                  ),
                  const SizedBox(width: 6),
                ] else if (done) ...<Widget>[
                  Container(
                    width: 7.5,
                    height: 7.5,
                    decoration: BoxDecoration(
                      color: tokens.signalDone,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                ExcludeSemantics(
                  child: Icon(
                    LucideIcons300.chevronRight,
                    size: 16,
                    color: tokens.fgMuted.withValues(alpha: 0.7),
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

class _SpaceTabListRow extends StatelessWidget {
  const _SpaceTabListRow({
    required this.tab,
    required this.isActive,
    required this.showActivePill,
    required this.inboxByPane,
    required this.onTap,
  });

  final FfiTabSnapshot tab;
  final bool isActive;
  final bool showActivePill;
  final Map<String, FfiInboxItem> inboxByPane;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final label = spaceTabDisplayLabel(tab, inboxByPane: inboxByPane);
    final attentionCount = tab.panes.where(paneNeedsAttention).length;
    final working =
        tab.panes.any((p) => p.status == 'working') || tab.status == 'working';
    final done =
        tab.panes.any((p) => p.status == 'done') || tab.status == 'done';

    final paneLabels = tab.panes
        .map((p) => paneDisplayLabel(p, inboxByPane[p.id]))
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    final paneCountText =
        '${tab.panes.length} ${tab.panes.length == 1 ? 'pane' : 'panes'}';
    final detailHint = paneLabels.isNotEmpty &&
            !(paneLabels.length == 1 &&
                paneLabels.first.toLowerCase() == label.toLowerCase())
        ? paneLabels.take(3).join(', ')
        : null;
    final subtitle = detailHint != null
        ? '$paneCountText · $detailHint'
        : paneCountText;

    final badgeBg = attentionCount > 0
        ? tokens.signalNeedsYouBg
        : isActive
            ? tokens.signalDone.withValues(alpha: tokens.isLight ? 0.11 : 0.14)
            : tokens.bgSurfaceRaised;
    final badgeBorder = attentionCount > 0
        ? tokens.signalNeedsYou.withValues(alpha: 0.34)
        : isActive
            ? tokens.signalDone.withValues(alpha: 0.30)
            : tokens.borderHairline;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('space-tab-row-${tab.id}'),
        onTap: onTap,
        hoverColor: tokens.bgSurfaceHover,
        splashColor: tokens.bgSurfaceHover,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 34,
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: badgeBorder, width: 0.9),
                  ),
                  alignment: Alignment.center,
                  child: PaneMapIcon(
                    tab: tab,
                    width: 22,
                    height: 16,
                    filledFocused: true,
                    activeTab: isActive,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              label,
                              style: AnywhereTypography.cardPrimary(tokens)
                                  .copyWith(fontSize: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (showActivePill) ...<Widget>[
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.signalDone.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                'Active',
                                style: AnywhereTypography.microMeta(tokens)
                                    .copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.signalDone,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2.5),
                      Text(
                        subtitle,
                        style: AnywhereTypography.microMeta(tokens),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (attentionCount > 0) ...<Widget>[
                  AttentionCountPill(count: attentionCount),
                  const SizedBox(width: 6),
                ] else if (working) ...<Widget>[
                  InstrumentSpinner(
                    size: 14,
                    color: tokens.signalWorking,
                  ),
                  const SizedBox(width: 6),
                ] else if (done) ...<Widget>[
                  Container(
                    width: 7.5,
                    height: 7.5,
                    decoration: BoxDecoration(
                      color: tokens.signalDone,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                ExcludeSemantics(
                  child: Icon(
                    LucideIcons300.chevronRight,
                    size: 16,
                    color: tokens.fgMuted.withValues(alpha: 0.7),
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

class _RecolorSpaceDialog extends StatefulWidget {
  const _RecolorSpaceDialog({
    required this.initialPreset,
    this.initialEmoji,
  });

  final FfiSpaceColorPreset initialPreset;
  final String? initialEmoji;

  @override
  State<_RecolorSpaceDialog> createState() => _RecolorSpaceDialogState();
}

class _RecolorSpaceDialogState extends State<_RecolorSpaceDialog> {
  static const List<FfiSpaceColorPreset> _presets = <FfiSpaceColorPreset>[
    FfiSpaceColorPreset.teal,
    FfiSpaceColorPreset.amber,
    FfiSpaceColorPreset.indigo,
    FfiSpaceColorPreset.slate,
    FfiSpaceColorPreset.moss,
    FfiSpaceColorPreset.rose,
  ];

  late FfiSpaceColorPreset _selectedPreset = widget.initialPreset;
  late final TextEditingController _emojiCtrl =
      TextEditingController(text: widget.initialEmoji ?? '');

  @override
  void dispose() {
    _emojiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      title: const Text('Space Color & Leading Emoji'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              for (final preset in _presets)
                InkWell(
                  onTap: () => setState(() => _selectedPreset = preset),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AnywhereTokens.resolveSpaceColor(
                        FfiSpaceColor(preset: preset),
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _selectedPreset == preset
                            ? tokens.fgPrimary
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _emojiCtrl,
            decoration: const InputDecoration(
              labelText: 'Optional Leading Emoji',
              hintText: 'Leave blank for monogram',
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final trimmed = _emojiCtrl.text.trim();
            Navigator.of(context).pop((
              preset: _selectedPreset,
              emoji: trimmed.isEmpty ? null : trimmed,
            ));
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/anywhere_router.dart';
import '../../core/snapshot_queries.dart';
import '../../theme/anywhere_theme.dart';
import '../../ui/anywhere_ui.dart';
import '../../l10n/l10n.dart';

typedef OpenSpaceOverviewCallback = void Function(
  FfiSpaceSnapshot space, {
  String? tabId,
});

/// Machine-grouped flat Space list. Tapping a Space opens its Pane Overview;
/// long-press opens the Space menu.
class SpacesView extends StatefulWidget {
  const SpacesView({
    super.key,
    required this.controller,
    required this.onOpenTerminal,
    this.onOpenSpaceOverview,
    this.horizontalGutter = 20.0,
    this.bottomClearance = 104.0,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onOpenTerminal;
  final OpenSpaceOverviewCallback? onOpenSpaceOverview;
  final double horizontalGutter;
  final double bottomClearance;

  @override
  State<SpacesView> createState() => _SpacesViewState();
}

class _SpacesViewState extends State<SpacesView> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.ensureConnectedHostReadiness());
  }

  @override
  void didUpdateWidget(covariant SpacesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      unawaited(widget.controller.ensureConnectedHostReadiness());
    }
  }

  Future<void> _openSpace(FfiSpaceSnapshot space) async {
    final tab =
        space.tabs.where((t) => t.id == space.activeTab).firstOrNull ??
        space.tabs.firstOrNull;
    if (tab != null) {
      await _openTab(space, tab);
    } else {
      widget.onOpenSpaceOverview?.call(space);
    }
  }

  Future<void> _openTab(FfiSpaceSnapshot space, FfiTabSnapshot tab) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.tabSelect(tabId: tab.id);
    final pane =
        tab.panes.where((p) => p.id == tab.focusedPane).firstOrNull ??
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
          title: context.l10n.spacesRecentClosedTabsTitle,
          leadingIcon: LucideIcons300.history,
          closeTooltip: context.l10n.spacesCloseRecentTabs,
          showHeaderDivider: false,
          maxHeightFactor: 0.72,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
            child: recent.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        context.l10n.spacesNoRecentTabs,
                        style: AnywhereTypography.cardSecondary(tokens),
                      ),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: recent.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: tokens.borderHairline),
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
                                    '${entry.spaceName} · ${machineDisplayName(widget.controller.snapshot, entry.machineId)} · ${formatRelativeAge(entry.closedMs, l10n: context.l10n)}',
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
                                style: instrumentSecondaryButtonStyle(
                                  context,
                                  borderColor: tokens.borderHairline,
                                ),
                                onPressed: () async {
                                  HapticFeedback.selectionClick();
                                  final reopened = await widget
                                      .controller
                                      .client
                                      .reopenRecent();
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                  await widget.controller.client.setActivePane(
                                    paneId: reopened.paneId,
                                  );
                                },
                                child: Text(context.l10n.spacesReopen),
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
                  label: context.l10n.overviewNewTab,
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
                  label: context.l10n.terminalFiles,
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
                  label: context.l10n.terminalChanges,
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
                  label: context.l10n.terminalWorktrees,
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
                  label: context.l10n.commonRename,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRenameDialog(context, space));
                  },
                ),
                HerdrActionTile(
                  icon: LucideIcons300.palette,
                  label: context.l10n.spacesColorEmoji,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRecolorDialog(context, space));
                  },
                ),
                if (indexInMachine > 0)
                  HerdrActionTile(
                    icon: LucideIcons300.arrowUp,
                    label: context.l10n.spacesMoveUp,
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
                    label: context.l10n.spacesMoveDown,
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
                  label: context.l10n.spacesDeleteSpace,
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
        title: context.l10n.overviewRenameSpace,
        label: context.l10n.overviewSpaceName,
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
        backgroundColor: tokens.bgSurfaceRaised,
        surfaceTintColor: Colors.transparent,
        shape: instrumentDialogShape(tokens),
        title: Text(
          dialogCtx.l10n.spacesDeleteTitle(space.name),
          style: AnywhereTypography.title(tokens),
        ),
        content: Text(
          dialogCtx.l10n.spacesDeleteBody,
          style: AnywhereTypography.cardSecondary(tokens),
        ),
        actions: <Widget>[
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(dialogCtx.l10n.commonCancel),
          ),
          FilledButton(
            style: instrumentDangerButtonStyle(dialogCtx),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(dialogCtx.l10n.commonDelete),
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
        childrenByParent
            .putIfAbsent(parentId, () => <FfiSpaceSnapshot>[])
            .add(s);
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
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[
        widget.controller.snapshotListenable,
        widget.controller.hostReadinessListenable,
      ]),
      builder: (context, _) {
        final snapshot = widget.controller.snapshot;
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
        final spacesById = <String, FfiSpaceSnapshot>{
          for (final s in spaces) s.id: s,
        };

        return _buildSpacesRootLevel(
          context,
          tokens: tokens,
          machines: machines,
          machineIds: machineIds,
          spacesByMachine: spacesByMachine,
          spacesById: spacesById,
          recent: recent,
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
        for (var idx = 0; idx < machineIds.length; idx++)
          SliverToBoxAdapter(
            child: _buildMachineGroup(
              context,
              tokens: tokens,
              machineId: machineIds[idx],
              isFirst: idx == 0,
              status: machines
                  .where((m) => m.machineId == machineIds[idx])
                  .firstOrNull,
              spaces: _orderWithWorktrees(
                spacesByMachine[machineIds[idx]] ?? const <FfiSpaceSnapshot>[],
              ),
              spacesById: spacesById,
            ),
          ),
        if (recent.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Divider(
                    height: 1,
                    indent: widget.horizontalGutter,
                    endIndent: widget.horizontalGutter,
                    color: tokens.borderHairline,
                  ),
                  InkWell(
                    onTap: () => unawaited(_openRecentSheet(context)),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.horizontalGutter,
                          vertical: 12,
                        ),
                        child: Row(
                          children: <Widget>[
                            ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.history,
                                size: 18,
                                color: tokens.fgSecondary,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                context.l10n.spacesRecentClosedTabs,
                                style: AnywhereTypography.cardPrimary(tokens),
                              ),
                            ),
                            Text(
                              '${recent.length}',
                              style: AnywhereTypography.microMeta(tokens),
                            ),
                            const SizedBox(width: 4),
                            ExcludeSemantics(
                              child: Icon(
                                LucideIcons300.chevronRight,
                                size: 16,
                                color: tokens.fgMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        SliverToBoxAdapter(child: SizedBox(height: widget.bottomClearance)),
      ],
    );
  }

  Widget _buildMachineGroup(
    BuildContext context, {
    required AnywhereTokens tokens,
    required String machineId,
    required bool isFirst,
    required FfiMachineStatus? status,
    required List<FfiSpaceSnapshot> spaces,
    required Map<String, FfiSpaceSnapshot> spacesById,
  }) {
    final isRebuilt = status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;
    final readiness = widget.controller.hostReadinessFor(machineId);

    final label = AnywhereTypography.sectionKicker(tokens);
    final machineName = (status?.name.trim().isNotEmpty ?? false)
        ? status!.name.trim()
        : machineId;
    final machineState =
        status?.state ?? FfiMachineConnectionState.disconnected;
    final isConnecting =
        machineState == FfiMachineConnectionState.connectingJump ||
        machineState == FfiMachineConnectionState.connectingTarget ||
        machineState == FfiMachineConnectionState.authenticating ||
        machineState == FfiMachineConnectionState.handshaking;
    final canQuickConnect =
        machineState == FfiMachineConnectionState.disconnected ||
        machineState == FfiMachineConnectionState.suspended ||
        machineState == FfiMachineConnectionState.degraded ||
        machineState == FfiMachineConnectionState.authPaused;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.fromLTRB(
            widget.horizontalGutter,
            isFirst ? 16 : 24,
            widget.horizontalGutter,
            6,
          ),
          child: Row(
            children: <Widget>[
              if (isConnecting)
                InstrumentSpinner(size: 10, color: tokens.signalWorking)
              else
                InstrumentStatusDot(
                  color: tokens.colorForMachineState(machineState),
                  size: 7,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    spaces.isEmpty
                        ? machineName.toUpperCase()
                        : '${machineName.toUpperCase()}  ${spaces.length}',
                    style: label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isRebuilt)
          InkWell(
            key: Key('spaces-rebuilt-$machineId'),
            // A failure is shown on the machine group by its state.
            onTap: () {
              HapticFeedback.selectionClick();
              unawaited(
                widget.controller
                    .connectMachineWithVault(machineId)
                    .catchError((Object _) {}),
              );
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalGutter,
                ),
                child: Row(
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.plugZap,
                        size: 14,
                        color: tokens.signalNeedsYou,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status?.hintLabel ?? context.l10n.spacesRebuiltConnect,
                        style: AnywhereTypography.microMeta(tokens).copyWith(
                          color: tokens.signalNeedsYou,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.chevronRight,
                        size: 15,
                        color: tokens.signalNeedsYou,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (final issue in readiness)
          InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              unawaited(
                AnywhereRouter.maybeOf(context)?.openMachines(context) ??
                    Future<void>.value(),
              );
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.horizontalGutter,
                  vertical: 6,
                ),
                child: Row(
                  children: <Widget>[
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.triangleAlert,
                        size: 13,
                        color: tokens.signalNeedsYou,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        issue.kind == FfiHostReadinessKind.linuxLingerDisabled
                            ? context.l10n.spacesLingerDisabled
                            : context.l10n.spacesFullDiskAccess,
                        style: AnywhereTypography.microMeta(tokens)
                            .copyWith(color: tokens.signalNeedsYou),
                      ),
                    ),
                    ExcludeSemantics(
                      child: Icon(
                        LucideIcons300.chevronRight,
                        size: 14,
                        color: tokens.signalNeedsYou,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (spaces.isEmpty && !isRebuilt && canQuickConnect)
          Padding(
            padding: EdgeInsets.fromLTRB(
              widget.horizontalGutter,
              2,
              widget.horizontalGutter - 8,
              4,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      context.l10n.machinesStateOffline,
                      style: AnywhereTypography.cardSecondary(tokens).copyWith(
                        color: tokens.fgMuted,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: Key('spaces-connect-$machineId'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      foregroundColor: tokens.fgPrimary,
                    ),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      unawaited(
                        widget.controller
                            .connectMachineWithVault(machineId)
                            .catchError((Object _) {}),
                      );
                    },
                    icon: const Icon(LucideIcons300.plugZap, size: 15),
                    label: Text(context.l10n.commonConnect),
                  ),
                ],
              ),
            ),
          ),
        for (var i = 0; i < spaces.length; i++) ...<Widget>[
          if (i > 0)
            Divider(
              height: 1,
              indent: widget.horizontalGutter + 34,
              endIndent: widget.horizontalGutter,
            ),
          Entrance(
            key: ValueKey<String>('enter-${spaces[i].id}'),
            index: i,
            child: _SpaceListRow(
              space: spaces[i],
              gutter: widget.horizontalGutter,
              worktreeParentName: spaces[i].worktreeParentId != null
                  ? spacesById[spaces[i].worktreeParentId!]?.name
                  : null,
              onTap: () => unawaited(_openSpace(spaces[i])),
              onLongPress: () => unawaited(
                _showSpaceMenu(context, spaces[i], i, spaces.length),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SpaceListRow extends StatelessWidget {
  const _SpaceListRow({
    required this.space,
    required this.gutter,
    required this.onTap,
    required this.onLongPress,
    this.worktreeParentName,
  });

  final FfiSpaceSnapshot space;
  final double gutter;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final String? worktreeParentName;

  bool _hasDone() {
    return space.tabs.any(
      (t) => t.panes.any((p) => p.status == 'done') || t.status == 'done',
    );
  }

  String _summarySubtitle(AppLocalizations l10n) {
    final tabCount = space.tabs.length;
    final paneCount = space.tabs.fold<int>(0, (sum, t) => sum + t.panes.length);
    final parts = <String>[
      if (space.worktreeParentId != null)
        worktreeParentName != null
            ? '${l10n.spacesWorktree} · $worktreeParentName'
            : l10n.spacesWorktree,
      l10n.spacesTabCount(tabCount),
      if (paneCount > 0) l10n.spacesPaneCount(paneCount),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final attentionCount = spaceAttentionCount(space);
    final working = spaceIsWorking(space);
    final done = _hasDone();
    final branch = space.gitBranch;
    final meta = AnywhereTypography.microMeta(tokens);

    final Widget? status = attentionCount > 0
        ? AttentionCountPill(count: attentionCount)
        : working
        ? const StatusGlyph(bucket: FfiInboxBucket.working, size: 18)
        : done
        ? const StatusGlyph(bucket: FfiInboxBucket.done, size: 18)
        : null;

    return PressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('space-row-${space.id}'),
          onTap: onTap,
          onLongPress: onLongPress,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: EdgeInsets.fromLTRB(gutter, 13, gutter - 12, 13),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  SpaceIdentityTile(
                    name: space.name,
                    color: space.color,
                    emoji: space.emoji,
                    size: 20,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          space.name,
                          style: AnywhereTypography.cardPrimary(tokens),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        if (branch != null && branch.isNotEmpty)
                          Row(
                            children: <Widget>[
                              ExcludeSemantics(
                                child: Icon(
                                  LucideIcons300.gitBranch,
                                  size: 12,
                                  color: tokens.fgSecondary,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  branch,
                                  style: meta.copyWith(
                                    color: tokens.fgSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (space.gitDirtyCount > 0)
                                Text(
                                  ' ±${space.gitDirtyCount}',
                                  style: meta.copyWith(
                                    color: tokens.signalNeedsYou,
                                  ),
                                ),
                            ],
                          ),
                        Text(
                          _summarySubtitle(context.l10n),
                          style: meta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (status != null) ...<Widget>[
                    const SizedBox(width: 8),
                    status,
                  ],
                  InstrumentIconButton(
                    key: Key('space-actions-${space.id}'),
                    icon: LucideIcons300.ellipsisVertical,
                    tooltip: context.l10n.overviewSpaceActions,
                    iconSize: 16,
                    visualSize: 34,
                    iconColor: tokens.fgMuted,
                    onPressed: onLongPress,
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

class _RecolorSpaceDialog extends StatefulWidget {
  const _RecolorSpaceDialog({required this.initialPreset, this.initialEmoji});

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
  late final TextEditingController _emojiCtrl = TextEditingController(
    text: widget.initialEmoji ?? '',
  );

  @override
  void dispose() {
    _emojiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    return AlertDialog(
      title: Text(context.l10n.spacesColorEmojiTitle),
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
            decoration: InputDecoration(
              labelText: context.l10n.spacesEmojiLabel,
              hintText: context.l10n.spacesEmojiHint,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () {
            final trimmed = _emojiCtrl.text.trim();
            Navigator.of(context).pop((
              preset: _selectedPreset,
              emoji: trimmed.isEmpty ? null : trimmed,
            ));
          },
          child: Text(context.l10n.commonApply),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../core/app_routes.dart';
import '../../theme/anywhere_theme.dart';
import '../inbox/inbox_view.dart';
import '../shell/instrument_widgets.dart';

/// Miniature `CustomPainter` visualizing the exact horizontal/vertical pane
/// split topology of a Space's active tab, highlighting blocked panes in amber.
class PaneTopologyMiniMap extends StatelessWidget {
  const PaneTopologyMiniMap({
    super.key,
    required this.tab,
    this.width = 46,
    this.height = 32,
  });

  final FfiTabSnapshot? tab;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final t = tab;
    if (t == null) {
      return SizedBox(width: width, height: height);
    }
    final paneById = <String, FfiPaneSnapshot>{
      for (final p in t.panes) p.id: p,
    };
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: Container(
          width: width,
          height: height,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: tokens.bgCanvas.withValues(alpha: isLight ? 0.55 : 0.45),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: tokens.borderHairline, width: 0.9),
          ),
          child: CustomPaint(
            size: Size(width - 4, height - 4),
            painter: _PaneTopologyPainter(
              root: t.root,
              paneById: paneById,
              focusedPaneId: t.focusedPane,
              tokens: tokens,
              isLight: isLight,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaneTopologyPainter extends CustomPainter {
  const _PaneTopologyPainter({
    required this.root,
    required this.paneById,
    required this.focusedPaneId,
    required this.tokens,
    required this.isLight,
  });

  final FfiLayoutNode root;
  final Map<String, FfiPaneSnapshot> paneById;
  final String? focusedPaneId;
  final AnywhereTokens tokens;
  final bool isLight;

  @override
  void paint(Canvas canvas, Size size) {
    _paintNode(canvas, root, Offset.zero & size);
  }

  void _paintNode(Canvas canvas, FfiLayoutNode node, Rect rect) {
    if (rect.width <= 1 || rect.height <= 1) return;
    if (node.kind == FfiLayoutNodeKind.block || node.children.isEmpty) {
      final pane = paneById[node.id];
      final needs = pane?.status == 'blocked' || pane?.status == 'error';
      final focused = pane?.id == focusedPaneId || (pane?.focused ?? false);
      final inset = rect.deflate(1.1);
      if (inset.width <= 0 || inset.height <= 0) return;
      final rrect = RRect.fromRectAndRadius(inset, const Radius.circular(3.2));

      if (needs) {
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = tokens.signalNeedsYou.withValues(
              alpha: isLight ? 0.25 : 0.38,
            )
            ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 2.5),
        );
      }

      final fillColor = needs
          ? tokens.signalNeedsYouBg
          : (focused
              ? tokens.signalDone.withValues(alpha: isLight ? 0.16 : 0.22)
              : tokens.bgSurfaceRaised);
      final strokeColor = needs
          ? tokens.signalNeedsYou
          : (focused ? tokens.signalDone : tokens.borderHairline);

      canvas.drawRRect(rrect, Paint()..color = fillColor);

      // Subtle Fluent top inner glass sheen on each miniature pane.
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const <double>[0.0, 0.45],
            colors: <Color>[
              tokens.borderTopHighlight.withValues(
                alpha: isLight ? 0.55 : 0.22,
              ),
              Colors.transparent,
            ],
          ).createShader(inset),
      );

      canvas.drawRRect(
        rrect,
        Paint()
          ..color = strokeColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = needs || focused ? 1.25 : 0.9,
      );
      return;
    }

    if (node.kind == FfiLayoutNodeKind.stack) {
      final active = node.children
              .where((c) => c.id == node.activeChild)
              .firstOrNull ??
          node.children.first;
      _paintNode(canvas, active, rect);
      return;
    }

    final count = node.children.length;
    if (node.kind == FfiLayoutNodeKind.row) {
      final childW = rect.width / count;
      for (var i = 0; i < count; i++) {
        _paintNode(
          canvas,
          node.children[i],
          Rect.fromLTWH(rect.left + i * childW, rect.top, childW, rect.height),
        );
      }
    } else {
      final childH = rect.height / count;
      for (var i = 0; i < count; i++) {
        _paintNode(
          canvas,
          node.children[i],
          Rect.fromLTWH(rect.left, rect.top + i * childH, rect.width, childH),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PaneTopologyPainter oldDelegate) {
    return oldDelegate.root != root ||
        oldDelegate.focusedPaneId != focusedPaneId ||
        oldDelegate.tokens != tokens ||
        oldDelegate.isLight != isLight;
  }
}

/// Machine-grouped Spaces workspace screen with Git status pills, worktree
/// nesting, micro pane topology maps, Recent closed tabs restore, and CRUD menus.
class SpacesView extends StatefulWidget {
  const SpacesView({
    super.key,
    required this.controller,
    this.delegates = const AnywhereExtendedDelegates(),
    required this.onOpenTerminal,
    this.horizontalGutter = 16.0,
    this.bottomClearance = 108.0,
  });

  final AnywhereController controller;
  final AnywhereExtendedDelegates delegates;
  final OpenTerminalCallback onOpenTerminal;
  final double horizontalGutter;
  final double bottomClearance;

  @override
  State<SpacesView> createState() => _SpacesViewState();
}

class _SpacesViewState extends State<SpacesView> {
  final Map<String, List<FfiHostReadinessIssue>> _readinessByMachine =
      <String, List<FfiHostReadinessIssue>>{};
  final Set<String> _checkedReadiness = <String>{};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refreshReadinessIfNeeded);
    _refreshReadinessIfNeeded();
  }

  @override
  void didUpdateWidget(covariant SpacesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refreshReadinessIfNeeded);
      widget.controller.addListener(_refreshReadinessIfNeeded);
      _checkedReadiness.clear();
      _refreshReadinessIfNeeded();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refreshReadinessIfNeeded);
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

  Future<void> _openSpace(FfiSpaceSnapshot space) async {
    final tab = space.tabs.where((t) => t.id == space.activeTab).firstOrNull ??
        space.tabs.firstOrNull;
    final pane = tab?.panes.where((p) => p.id == tab.focusedPane).firstOrNull ??
        tab?.panes.firstOrNull;
    if (pane == null || pane.terminalAddr == null) return;
    HapticFeedback.selectionClick();
    await widget.controller.client.setActivePane(paneId: pane.id);
    widget.onOpenTerminal(space.machineId, pane.terminalAddr!, pane.id);
  }

  Future<void> _openRecentSheet(BuildContext context) async {
    final tokens = AnywhereTokens.of(context);
    final recent = (widget.controller.snapshot?.recent ?? const <FfiRecentEntry>[])
        .take(20)
        .toList(growable: false);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: tokens.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.72,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        LucideIcons300.history,
                        size: 18,
                        color: tokens.signalDone,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Recent Closed Tabs',
                          style: AnywhereTypography.cardPrimary(tokens),
                        ),
                      ),
                      InstrumentIconButton(
                        icon: LucideIcons300.x,
                        tooltip: 'Close recent tabs',
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        visualSize: 34,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (recent.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          'No recently closed tabs.',
                          style: AnywhereTypography.cardSecondary(tokens),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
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
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ),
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
                                      await widget.controller.client
                                          .setActivePane(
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
                ],
              ),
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
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.bgSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    SpaceIdentityTile(
                      name: space.name,
                      color: space.color,
                      emoji: space.emoji,
                      size: 32,
                      radius: 8,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            space.name,
                            style: AnywhereTypography.cardPrimary(tokens),
                          ),
                          Text(
                            space.folder,
                            style: AnywhereTypography.microMeta(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _SpaceActionTile(
                  icon: LucideIcons300.plus,
                  label: 'New Tab',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      widget.delegates.openNewMenu?.call(
                            context,
                            machineId: space.machineId,
                            spaceId: space.id,
                            cwd: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                _SpaceActionTile(
                  icon: LucideIcons300.folder,
                  label: 'Files',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      widget.delegates.openFiles?.call(
                            context,
                            machineId: space.machineId,
                            rootPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                _SpaceActionTile(
                  icon: LucideIcons300.fileDiff,
                  label: 'Changes',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      widget.delegates.openChanges?.call(
                            context,
                            machineId: space.machineId,
                            repoPath: space.folder,
                          ) ??
                          Future<void>.value(),
                    );
                  },
                ),
                _SpaceActionTile(
                  icon: LucideIcons300.gitBranch,
                  label: 'Worktrees',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(
                      widget.delegates.openWorktreeManager?.call(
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
                _SpaceActionTile(
                  icon: LucideIcons300.pencil,
                  label: 'Rename',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRenameDialog(context, space));
                  },
                ),
                _SpaceActionTile(
                  icon: LucideIcons300.palette,
                  label: 'Color & Leading Emoji',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    unawaited(_showRecolorDialog(context, space));
                  },
                ),
                if (indexInMachine > 0)
                  _SpaceActionTile(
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
                  _SpaceActionTile(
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
                _SpaceActionTile(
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
      builder: (_) => _RenameSpaceDialog(initialName: space.name),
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
    final result = await showDialog<({FfiSpaceColorPreset preset, String? emoji})>(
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

  String _machinesStatusLabel(List<FfiMachineStatus> machines) {
    if (machines.isEmpty) return 'Machines';
    if (machines.any((m) => m.hintKind == FfiDisconnectHintKind.rebuiltConnect)) {
      return 'rebuilt · Connect';
    }
    final connected = machines
        .where((m) => m.state == FfiMachineConnectionState.connected)
        .length;
    if (connected == machines.length) return '$connected online';
    if (machines.any((m) => m.state == FfiMachineConnectionState.degraded)) {
      return 'Degraded';
    }
    return '$connected/${machines.length} online';
  }

  Color _machinesStatusColor(
    List<FfiMachineStatus> machines,
    AnywhereTokens tokens,
  ) {
    if (machines.isEmpty) return tokens.fgMuted;
    if (machines.any((m) => m.hintKind == FfiDisconnectHintKind.rebuiltConnect)) {
      return tokens.signalNeedsYou;
    }
    if (machines.every((m) => m.state == FfiMachineConnectionState.connected)) {
      return tokens.signalPositive;
    }
    if (machines.any((m) => m.state == FfiMachineConnectionState.degraded)) {
      return tokens.signalNeedsYou;
    }
    return tokens.signalDanger;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final tokens = AnywhereTokens.of(context);
        final snapshot = widget.controller.snapshot;
        final machines = snapshot?.machines ?? const <FfiMachineStatus>[];
        final spaces = snapshot?.spaces ?? const <FfiSpaceSnapshot>[];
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
        final statusColor = _machinesStatusColor(machines, tokens);

        return CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  widget.horizontalGutter,
                  12,
                  widget.horizontalGutter,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Spaces',
                            style: AnywhereTypography.screenTitle(tokens),
                          ),
                        ),
                        InstrumentIconButton(
                          icon: LucideIcons300.history,
                          tooltip: 'Recent tabs',
                          onPressed: () => unawaited(_openRecentSheet(context)),
                          filled: true,
                        ),
                        InstrumentIconButton(
                          icon: LucideIcons300.plus,
                          tooltip: 'New space or agent',
                          onPressed: () => unawaited(
                            widget.delegates.openNewMenu?.call(context) ??
                                Future<void>.value(),
                          ),
                          filled: true,
                          active: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: 'Search or jump to space',
                            child: InkWell(
                              onTap: () => unawaited(
                                widget.delegates.openJumpAndPalette
                                        ?.call(context) ??
                                    Future<void>.value(),
                              ),
                              borderRadius: BorderRadius.circular(999),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(minHeight: 48),
                                child: Center(
                                  child: Container(
                                    height: 38,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tokens.bgSurface,
                                      borderRadius: BorderRadius.circular(999),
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
                                            'Jump or search…',
                                            style:
                                                AnywhereTypography.cardSecondary(
                                              tokens,
                                            ).copyWith(
                                              fontSize: 13,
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
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Open machines',
                          child: InkWell(
                            onTap: () => unawaited(
                              widget.delegates.openMachines?.call(context) ??
                                  Future<void>.value(),
                            ),
                            borderRadius: BorderRadius.circular(999),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Center(
                                child: Container(
                                  height: 38,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.bgSurface,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: statusColor.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: statusColor,
                                          shape: BoxShape.circle,
                                          boxShadow: <BoxShadow>[
                                            BoxShadow(
                                              color: statusColor.withValues(
                                                alpha: 0.45,
                                              ),
                                              blurRadius: 5,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _machinesStatusLabel(machines),
                                        style: AnywhereTypography.microMeta(
                                          tokens,
                                        ).copyWith(
                                          color: tokens.fgPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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
                ),
              ),
            SliverToBoxAdapter(
              child: SizedBox(height: widget.bottomClearance),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMachineGroup(
    BuildContext context, {
    required AnywhereTokens tokens,
    required String machineId,
    required FfiMachineStatus? status,
    required List<FfiSpaceSnapshot> spaces,
  }) {
    final state = status?.state ?? FfiMachineConnectionState.disconnected;
    final stateColor = machineStateColor(state, tokens);
    final isRebuilt = status?.hintKind == FfiDisconnectHintKind.rebuiltConnect;
    final readiness =
        _readinessByMachine[machineId] ?? const <FfiHostReadinessIssue>[];

    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.horizontalGutter,
        14,
        widget.horizontalGutter,
        4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: stateColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                machineId,
                style: AnywhereTypography.sectionKicker(tokens).copyWith(
                  color: tokens.fgSecondary,
                ),
              ),
              const SizedBox(width: 8),
              if (isRebuilt)
                InkWell(
                  onTap: () => unawaited(
                    widget.controller.connectMachineWithVault(machineId),
                  ),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalNeedsYouBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.signalNeedsYou.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      status?.hintLabel ?? 'rebuilt · Connect',
                      style: AnywhereTypography.microMeta(tokens).copyWith(
                        color: tokens.signalNeedsYou,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (readiness.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final issue in readiness)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.signalNeedsYouBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: tokens.signalNeedsYou.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          LucideIcons300.triangleAlert,
                          size: 12,
                          color: tokens.signalNeedsYou,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          issue.kind == FfiHostReadinessKind.linuxLingerDisabled
                              ? 'Linger disabled'
                              : 'Full Disk Access needed',
                          style: AnywhereTypography.microMeta(tokens).copyWith(
                            color: tokens.signalNeedsYou,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          for (var i = 0; i < spaces.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            _SpaceCard(
              space: spaces[i],
              isWorktreeChild: spaces[i].worktreeParentId != null,
              onTap: () => unawaited(_openSpace(spaces[i])),
              onMenu: () => unawaited(
                _showSpaceMenu(context, spaces[i], i, spaces.length),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SpaceCard extends StatelessWidget {
  const _SpaceCard({
    required this.space,
    required this.isWorktreeChild,
    required this.onTap,
    required this.onMenu,
  });

  final FfiSpaceSnapshot space;
  final bool isWorktreeChild;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  String _gitSummary() {
    final buf = StringBuffer(space.gitBranch ?? '');
    if (space.gitAhead > 0) buf.write(' ↑${space.gitAhead}');
    if (space.gitBehind > 0) buf.write(' ↓${space.gitBehind}');
    if (space.gitDirtyCount > 0) buf.write(' · ${space.gitDirtyCount}');
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final isLight = FluentElevation.isLight(context);
    final activeTab =
        space.tabs.where((t) => t.id == space.activeTab).firstOrNull ??
            space.tabs.firstOrNull;
    final needsAttention = space.tabs.any(
      (t) => t.status == 'blocked' || t.status == 'error',
    );

    final card = FluentSurfaceCard(
      borderRadius: BorderRadius.circular(16),
      borderColor: needsAttention
          ? tokens.signalNeedsYou.withValues(alpha: 0.36)
          : tokens.borderHairline,
      extraShadows: needsAttention
          ? <BoxShadow>[
              BoxShadow(
                color: tokens.signalNeedsYou.withValues(
                  alpha: isLight ? 0.07 : 0.11,
                ),
                blurRadius: 14,
                offset: const Offset(0, 3),
              ),
            ]
          : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: needsAttention
              ? LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const <double>[0.0, 0.45, 1.0],
                  colors: <Color>[
                    tokens.signalNeedsYouBg.withValues(
                      alpha: isLight ? 0.45 : 0.55,
                    ),
                    tokens.signalNeedsYouBg.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                )
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            onLongPress: onMenu,
            borderRadius: BorderRadius.circular(16),
            hoverColor: tokens.bgSurfaceHover,
            splashColor: tokens.bgSurfaceHover,
            child: Padding(
              padding: EdgeInsets.fromLTRB(needsAttention ? 8 : 12, 11, 4, 11),
              child: Row(
                children: <Widget>[
                  if (needsAttention) ...<Widget>[
                    FluentAccentPill(
                      color: tokens.signalNeedsYou,
                      width: 3,
                      height: 20,
                    ),
                    const SizedBox(width: 8),
                  ],
                  SpaceIdentityTile(
                    name: space.name,
                    color: space.color,
                    emoji: space.emoji,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          space.name,
                          style: AnywhereTypography.cardPrimary(tokens),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        if (space.gitBranch != null &&
                            space.gitBranch!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: tokens.bgSurfaceRaised.withValues(
                                alpha: isLight ? 0.9 : 0.85,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: tokens.borderHairline),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  LucideIcons300.gitBranch,
                                  size: 11,
                                  color: tokens.fgMuted,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    _gitSummary(),
                                    style: AnywhereTypography.terminalMono(
                                      color: tokens.fgSecondary,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      height: 1.2,
                                    ),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Text(
                            space.folder,
                            style: AnywhereTypography.microMeta(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PaneTopologyMiniMap(tab: activeTab),
                  InstrumentIconButton(
                    icon: LucideIcons300.ellipsisVertical,
                    tooltip: 'Actions for ${space.name}',
                    onPressed: onMenu,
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

    if (!isWorktreeChild) return card;

    return Padding(
      padding: const EdgeInsets.only(left: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          RepaintBoundary(
            child: ExcludeSemantics(
              child: SizedBox(
                key: const Key('worktree-connector'),
                width: 20,
                height: 48,
                child: CustomPaint(
                  painter: _WorktreeConnectorPainter(
                    strokeColor: tokens.fgMuted.withValues(
                      alpha: isLight ? 0.42 : 0.36,
                    ),
                    nodeColor: tokens.signalDone.withValues(
                      alpha: isLight ? 0.72 : 0.78,
                    ),
                    haloColor: tokens.bgCanvas,
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: card),
        ],
      ),
    );
  }
}

class _WorktreeConnectorPainter extends CustomPainter {
  const _WorktreeConnectorPainter({
    required this.strokeColor,
    required this.nodeColor,
    required this.haloColor,
  });

  final Color strokeColor;
  final Color nodeColor;
  final Color haloColor;

  @override
  void paint(Canvas canvas, Size size) {
    final double stemX = 6.0;
    final double midY = size.height * 0.5;
    final double cornerR = 6.0;
    final double endX = size.width - 4.5;

    final paint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(stemX, 0)
      ..lineTo(stemX, midY - cornerR)
      ..quadraticBezierTo(stemX, midY, stemX + cornerR, midY)
      ..lineTo(endX, midY);
    canvas.drawPath(path, paint);

    // Circular anchor node terminating cleanly beside the child worktree card.
    final nodeCenter = Offset(endX, midY);
    canvas.drawCircle(
      nodeCenter,
      3.6,
      Paint()..color = haloColor,
    );
    canvas.drawCircle(
      nodeCenter,
      2.4,
      Paint()..color = nodeColor,
    );
  }

  @override
  bool shouldRepaint(_WorktreeConnectorPainter oldDelegate) =>
      oldDelegate.strokeColor != strokeColor ||
      oldDelegate.nodeColor != nodeColor ||
      oldDelegate.haloColor != haloColor;
}

class _SpaceActionTile extends StatelessWidget {
  const _SpaceActionTile({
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

class _RenameSpaceDialog extends StatefulWidget {
  const _RenameSpaceDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameSpaceDialog> createState() => _RenameSpaceDialogState();
}

class _RenameSpaceDialogState extends State<_RenameSpaceDialog> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Rename Space'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Space name'),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ctrl.text),
          child: const Text('Save'),
        ),
      ],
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

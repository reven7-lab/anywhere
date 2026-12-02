import 'dart:async';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/anywhere_client.dart';
import '../../terminal/terminal_canvas.dart';
import '../../theme/anywhere_theme.dart';
import '../inbox/inbox_view.dart';
import '../shell/instrument_widgets.dart';

enum PaneOverviewLayout { grid, list }

/// Live Multi-Pane Thumbnail Overview rendering real miniature terminal frames
/// in Grid or List mode with Split, Swap, Rename, Close, and Tap-to-Focus.
class PaneOverviewView extends StatefulWidget {
  const PaneOverviewView({
    super.key,
    required this.controller,
    required this.onSelectPane,
    required this.onClose,
  });

  final AnywhereController controller;
  final OpenTerminalCallback onSelectPane;
  final VoidCallback onClose;

  @override
  State<PaneOverviewView> createState() => _PaneOverviewViewState();
}

class _PaneOverviewViewState extends State<PaneOverviewView> {
  PaneOverviewLayout _layout = PaneOverviewLayout.grid;
  String? _lastAttachedSignature;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_syncThumbnails);
    _syncThumbnails();
  }

  @override
  void didUpdateWidget(covariant PaneOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncThumbnails);
      widget.controller.addListener(_syncThumbnails);
      _lastAttachedSignature = null;
      _syncThumbnails();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncThumbnails);
    unawaited(widget.controller.client.clearOverviewThumbnails());
    super.dispose();
  }

  void _syncThumbnails() {
    final active = resolveActivePane(widget.controller.snapshot);
    if (active == null) return;
    final addrs = active.tab.panes
        .map((p) => p.terminalAddr)
        .whereType<String>()
        .toList(growable: false);
    if (addrs.isEmpty) return;
    final signature = '${active.space.machineId}:${addrs.join(',')}';
    if (signature == _lastAttachedSignature) return;
    _lastAttachedSignature = signature;
    unawaited(
      widget.controller.attachOverviewThumbnails(
        machineId: active.space.machineId,
        terminalAddrs: addrs,
        cols: 60,
        rows: 18,
      ),
    );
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
    ResolvedPaneContext active,
    FfiLayoutAxis axis,
  ) async {
    HapticFeedback.selectionClick();
    await widget.controller.client.paneSplit(
      targetPaneId: active.pane.id,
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
      builder: (_) => _RenamePaneDialog(initialName: pane.name ?? ''),
    );
    if (updated != null && updated.trim().isNotEmpty) {
      await widget.controller.client.paneRename(
        paneId: pane.id,
        name: updated.trim(),
      );
    }
  }

  Future<void> _closePane(FfiPaneSnapshot pane) async {
    HapticFeedback.mediumImpact();
    await widget.controller.client.paneClose(paneId: pane.id);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final tokens = AnywhereTokens.of(context);
        final active = resolveActivePane(widget.controller.snapshot);
        final panes = active?.tab.panes ?? const <FfiPaneSnapshot>[];

        return Material(
          color: tokens.bgCanvas,
          child: Stack(
            children: <Widget>[
              const Positioned.fill(child: MicaAmbientBackdrop()),
              SafeArea(
                child: Column(
                  children: <Widget>[
                    RepaintBoundary(
                      child: ClipRect(
                        key: const Key('overview-acrylic-header'),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: tokens.bgGlass,
                            border: Border(
                              bottom: BorderSide(color: tokens.borderHairline),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        'Panes (${panes.length})',
                                        style: AnywhereTypography.cardPrimary(
                                          tokens,
                                        ).copyWith(
                                          fontFeatures:
                                              AnywhereTypography.tabular,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (active != null)
                                        Text(
                                          '${active.space.name} · ${active.tab.name}',
                                          style: AnywhereTypography.microMeta(
                                            tokens,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                    ],
                                  ),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.layoutGrid,
                                  tooltip: 'Grid view',
                                  active: _layout == PaneOverviewLayout.grid,
                                  visualSize: 34,
                                  onPressed: () => setState(
                                    () => _layout = PaneOverviewLayout.grid,
                                  ),
                                ),
                                InstrumentIconButton(
                                  icon: LucideIcons300.layoutList,
                                  tooltip: 'List view',
                                  active: _layout == PaneOverviewLayout.list,
                                  visualSize: 34,
                                  onPressed: () => setState(
                                    () => _layout = PaneOverviewLayout.list,
                                  ),
                                ),
                                if (active != null) ...<Widget>[
                                  InstrumentIconButton(
                                    icon: LucideIcons300.squareSplitHorizontal,
                                    tooltip: 'Split horizontal',
                                    visualSize: 34,
                                    onPressed: () => unawaited(
                                      _splitPane(active, FfiLayoutAxis.row),
                                    ),
                                  ),
                                  InstrumentIconButton(
                                    icon: LucideIcons300.squareSplitVertical,
                                    tooltip: 'Split vertical',
                                    visualSize: 34,
                                    onPressed: () => unawaited(
                                      _splitPane(active, FfiLayoutAxis.column),
                                    ),
                                  ),
                                ],
                                InstrumentIconButton(
                                  icon: LucideIcons300.x,
                                  tooltip: 'Close overview',
                                  filled: true,
                                  visualSize: 34,
                                  onPressed: widget.onClose,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    ),
                    Expanded(
                      child: active == null || panes.isEmpty
                          ? Center(
                              child: Text(
                                'No panes in this tab.',
                                style: AnywhereTypography.cardSecondary(tokens),
                              ),
                            )
                          : _layout == PaneOverviewLayout.grid
                              ? _buildGrid(context, tokens, active, panes)
                              : _buildList(context, tokens, active, panes),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGrid(
    BuildContext context,
    AnywhereTokens tokens,
    ResolvedPaneContext active,
    List<FfiPaneSnapshot> panes,
  ) {
    final isLight = FluentElevation.isLight(context);
    return GridView.builder(
      padding: const EdgeInsets.all(16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 0.86,
      ),
      itemCount: panes.length,
      itemBuilder: (context, index) {
        final pane = panes[index];
        final label = pane.name ?? pane.terminalAddr ?? pane.id;
        final bucket = StatusGlyph.bucketForStatus(pane.status);
        final needs = bucket == FfiInboxBucket.needsYou;
        final focused = pane.id == active.tab.focusedPane || pane.focused;

        return FluentSurfaceCard(
          borderRadius: BorderRadius.circular(16),
          borderColor: needs
              ? tokens.signalNeedsYou
              : (focused ? tokens.signalDone : tokens.borderHairline),
          borderWidth: needs || focused ? 1.5 : 1.0,
          extraShadows: needs
              ? <BoxShadow>[
                  BoxShadow(
                    color: tokens.signalNeedsYou.withValues(alpha: 0.18),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ]
              : (focused
                  ? <BoxShadow>[
                      BoxShadow(
                        color: tokens.signalDone.withValues(
                          alpha: isLight ? 0.10 : 0.16,
                        ),
                        blurRadius: 12,
                      ),
                    ]
                  : null),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => unawaited(_focusPane(active.space, pane)),
              borderRadius: BorderRadius.circular(16),
              hoverColor: tokens.bgSurfaceHover.withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: needs
                          ? tokens.signalNeedsYouBg.withValues(
                              alpha: isLight ? 0.48 : 0.55,
                            )
                          : tokens.bgSurfaceRaised.withValues(
                              alpha: isLight ? 0.65 : 0.72,
                            ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 0, 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          StatusGlyph(bucket: bucket, size: 12),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  label,
                                  style: AnywhereTypography.cardPrimary(tokens)
                                      .copyWith(fontSize: 12.5, height: 1.2),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                _PaneStatusBadge(bucket: bucket),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'Pane actions for $label',
                            color: tokens.bgSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: tokens.borderHairline),
                            ),
                            onSelected: (value) {
                              if (value == 'swap') {
                                unawaited(_swapPane(panes, pane));
                              } else if (value == 'rename') {
                                unawaited(_renamePane(context, pane));
                              } else if (value == 'close') {
                                unawaited(_closePane(pane));
                              }
                            },
                            itemBuilder: (_) => <PopupMenuEntry<String>>[
                              const PopupMenuItem<String>(
                                value: 'swap',
                                child: Text('Swap'),
                              ),
                              const PopupMenuItem<String>(
                                value: 'rename',
                                child: Text('Rename'),
                              ),
                              const PopupMenuItem<String>(
                                value: 'close',
                                child: Text('Close'),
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
                                  size: 15,
                                  color: tokens.fgMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: tokens.borderHairline),
                  Expanded(
                    child: ColoredBox(
                      key: Key('pane-thumb-frame-$index'),
                      color: GhosttyTerminalPalette.resolve(
                        schemeIdOrConfig:
                            widget.controller.snapshot?.preferences.ghosttyScheme,
                        tokens: tokens,
                        preset: widget.controller.snapshot?.preferences != null
                            ? AnywhereThemePresetMapping.fromFfi(
                                widget.controller.snapshot!.preferences
                                    .themePreset,
                              )
                            : AnywhereThemePreset.graphite,
                      ).background,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: pane.terminalAddr != null
                            ? TerminalCanvasView(
                                controller: widget.controller,
                                machineId: active.space.machineId,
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
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    AnywhereTokens tokens,
    ResolvedPaneContext active,
    List<FfiPaneSnapshot> panes,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        FluentSurfaceCard(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            children: <Widget>[
              for (var i = 0; i < panes.length; i++) ...<Widget>[
                if (i > 0)
                  Divider(
                    height: 1,
                    indent: 16,
                    color: tokens.borderHairline,
                  ),
                _buildListRow(context, tokens, active, panes, panes[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildListRow(
    BuildContext context,
    AnywhereTokens tokens,
    ResolvedPaneContext active,
    List<FfiPaneSnapshot> panes,
    FfiPaneSnapshot pane,
  ) {
    final label = pane.name ?? pane.terminalAddr ?? pane.id;
    final bucket = StatusGlyph.bucketForStatus(pane.status);
    final needs = bucket == FfiInboxBucket.needsYou;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => unawaited(_focusPane(active.space, pane)),
        hoverColor: tokens.bgSurfaceHover,
        child: Padding(
          padding: EdgeInsets.fromLTRB(needs ? 8 : 14, 8, 4, 8),
          child: Row(
            children: <Widget>[
              if (needs) ...<Widget>[
                FluentAccentPill(color: tokens.signalNeedsYou, height: 20),
                const SizedBox(width: 8),
              ],
              StatusGlyph(bucket: bucket, size: 15),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: AnywhereTypography.cardPrimary(tokens),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            pane.terminalAddr ?? pane.id,
                            style: AnywhereTypography.microMeta(tokens),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        _PaneStatusBadge(bucket: bucket),
                      ],
                    ),
                  ],
                ),
              ),
              InstrumentIconButton(
                icon: LucideIcons300.arrowLeftRight,
                tooltip: 'Swap $label',
                visualSize: 32,
                iconSize: 15,
                onPressed: panes.length > 1
                    ? () => unawaited(_swapPane(panes, pane))
                    : null,
              ),
              InstrumentIconButton(
                icon: LucideIcons300.pencil,
                tooltip: 'Rename $label',
                visualSize: 32,
                iconSize: 15,
                onPressed: () => unawaited(_renamePane(context, pane)),
              ),
              InstrumentIconButton(
                icon: LucideIcons300.trash2,
                tooltip: 'Close $label',
                visualSize: 32,
                iconSize: 15,
                accentColor: tokens.signalDanger,
                onPressed: () => unawaited(_closePane(pane)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaneStatusBadge extends StatelessWidget {
  const _PaneStatusBadge({required this.bucket});

  final FfiInboxBucket bucket;

  @override
  Widget build(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final (String label, Color fg, Color bg, Color border) = switch (bucket) {
      FfiInboxBucket.needsYou => (
          'Needs you',
          tokens.signalNeedsYou,
          tokens.signalNeedsYouBg,
          tokens.signalNeedsYou.withValues(alpha: 0.42),
        ),
      FfiInboxBucket.done => (
          'Done',
          tokens.signalDone,
          tokens.signalDone.withValues(alpha: 0.14),
          tokens.signalDone.withValues(alpha: 0.36),
        ),
      FfiInboxBucket.working => (
          'Working',
          tokens.fgSecondary,
          tokens.signalWorking.withValues(alpha: 0.14),
          tokens.borderHairline,
        ),
      FfiInboxBucket.idle => (
          'Idle',
          tokens.fgMuted,
          tokens.bgSurfaceRaised,
          tokens.borderHairline,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Text(
        label,
        style: AnywhereTypography.microMeta(tokens).copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
          height: 1.2,
        ),
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _RenamePaneDialog extends StatefulWidget {
  const _RenamePaneDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenamePaneDialog> createState() => _RenamePaneDialogState();
}

class _RenamePaneDialogState extends State<_RenamePaneDialog> {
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
      title: const Text('Rename Pane'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Pane name'),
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

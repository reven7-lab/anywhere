import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

import '../core/anywhere_client.dart';
import '../core/app_routes.dart';
import '../features/shell/instrument_widgets.dart';
import '../features/shell/key_bar_and_compose.dart';
import '../theme/anywhere_theme.dart';
import 'terminal_canvas.dart';

/// Builder signature for injecting the bottom Tactile Key Bar & Floating Compose
/// controls into `TerminalScreen`.
typedef TerminalBottomControlsBuilder = Widget Function(
  BuildContext context, {
  required bool directKeyboardActive,
  required VoidCallback onToggleDirectKeyboard,
  required bool composeOpen,
  required VoidCallback onToggleCompose,
  required VoidCallback onCloseCompose,
});

/// Full-bleed single-Pane Terminal view with compact 48dp header, Observer vs
/// Fit Phone mode, horizontal pan & pinch zoom, in-terminal search, Copy Mode
/// selection handles, clickable link hit-testing, and direct IME input.
class TerminalScreen extends StatefulWidget {
  const TerminalScreen({
    super.key,
    required this.controller,
    required this.machineId,
    required this.terminalAddr,
    this.delegates = const AnywhereExtendedDelegates(),
    this.compactMode = true,
    this.onBack,
    this.onOpenOverview,
    this.onSwitchTerminal,
    this.bottomControlsBuilder,
  });

  final AnywhereController controller;
  final String machineId;
  final String terminalAddr;
  final AnywhereExtendedDelegates delegates;
  final bool compactMode;
  final VoidCallback? onBack;
  final VoidCallback? onOpenOverview;
  final void Function(String machineId, String terminalAddr, String? paneId)?
      onSwitchTerminal;
  final TerminalBottomControlsBuilder? bottomControlsBuilder;

  @override
  State<TerminalScreen> createState() => _TerminalScreenState();
}

class _TerminalScreenState extends State<TerminalScreen> {
  static const double _canvasInsetHorizontal = 8.0;
  static const double _canvasInsetTop = 6.0;

  final GlobalKey _canvasKey = GlobalKey();
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  FfiAttachMode _attachMode = FfiAttachMode.observer;
  double _panOffsetX = 0.0;
  double _zoomScale = 1.0;
  double _scaleStartZoom = 1.0;
  Offset? _lastFocalPoint;
  double _cellWidth = 7.8;
  double _cellHeight = 18.0;
  Size _viewportSize = Size.zero;

  bool _searchOpen = false;
  FfiSearchState? _searchState;
  bool _copyMode = false;
  int _selStartCol = 0;
  int _selStartRow = 0;
  int _selEndCol = 8;
  int _selEndRow = 0;

  bool _directKeyboardActive = false;
  bool _composeOpen = false;
  StreamSubscription<TerminalInputEvent>? _inputSub;
  double _verticalScrollRemainder = 0.0;

  @override
  void initState() {
    super.initState();
    _inputSub = widget.controller.platform.terminalInputDelegate.events.listen(
      _handleDirectInput,
    );
    _attachCurrentTerminal();
  }

  @override
  void didUpdateWidget(covariant TerminalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.machineId != widget.machineId ||
        oldWidget.terminalAddr != widget.terminalAddr) {
      _panOffsetX = 0.0;
      _copyMode = false;
      _searchOpen = false;
      _searchState = null;
      _searchCtrl.clear();
      _attachCurrentTerminal();
    }
  }

  @override
  void dispose() {
    _inputSub?.cancel();
    if (_directKeyboardActive) {
      unawaited(widget.controller.platform.terminalInputDelegate.unfocus());
    }
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _attachCurrentTerminal() async {
    final dims = _measuredGridSize();
    try {
      final frame = await widget.controller.client.attachTerminal(
        machineId: widget.machineId,
        terminalAddr: widget.terminalAddr,
        mode: _attachMode,
        cols: dims.cols,
        rows: dims.rows,
      );
      if (!mounted) return;
      if (widget.controller.activeFrameFor(
            widget.machineId,
            widget.terminalAddr,
          ) ==
          null) {
        await widget.controller.showTerminal(
          widget.machineId,
          widget.terminalAddr,
          cols: frame.delta.cols,
          rows: frame.delta.rows,
        );
      }
    } catch (_) {
      // Frame stream updates remain authoritative if attach fails transiently.
    }
  }

  ({int cols, int rows}) _measuredGridSize() {
    final w = _viewportSize.width > 0 ? _viewportSize.width : 390.0;
    final h = _viewportSize.height > 0 ? _viewportSize.height : 620.0;
    final cols = math.max(20, (w / _cellWidth).floor());
    final rows = math.max(8, (h / _cellHeight).floor());
    return (cols: cols, rows: rows);
  }

  TerminalCanvasRenderBox? get _renderBox =>
      _canvasKey.currentContext?.findRenderObject() as TerminalCanvasRenderBox?;

  Future<void> _toggleAttachMode() async {
    final next = _attachMode == FfiAttachMode.observer
        ? FfiAttachMode.fitPhone
        : FfiAttachMode.observer;
    final dims = _measuredGridSize();
    setState(() {
      _attachMode = next;
      if (next == FfiAttachMode.fitPhone) {
        _panOffsetX = 0.0;
      }
    });
    await widget.controller.client.setTerminalMode(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      mode: next,
      cols: dims.cols,
      rows: dims.rows,
    );
    if (next == FfiAttachMode.fitPhone) {
      await _sendFitPhoneResize();
    }
  }

  Future<void> _sendFitPhoneResize() async {
    if (_attachMode != FfiAttachMode.fitPhone) return;
    final dims = _measuredGridSize();
    await widget.controller.client.resizeTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      cols: dims.cols,
      rows: dims.rows,
      cellWidthPx: _cellWidth.round(),
      cellHeightPx: _cellHeight.round(),
    );
  }

  void _handleDirectInput(TerminalInputEvent event) {
    if (!_directKeyboardActive) return;
    switch (event.kind) {
      case TerminalInputEventKind.commitText:
        if (event.text.isNotEmpty) {
          unawaited(
            widget.controller.client.sendTerminalBytes(
              machineId: widget.machineId,
              terminalAddr: widget.terminalAddr,
              bytes: utf8.encode(event.text),
            ),
          );
        }
      case TerminalInputEventKind.deleteBackward:
        for (var i = 0; i < event.deleteCount; i++) {
          unawaited(
            widget.controller.client.sendTerminalKeyEvent(
              machineId: widget.machineId,
              terminalAddr: widget.terminalAddr,
              input: const FfiKeyInput(
                action: FfiKeyAction.press,
                key: 'backspace',
                modsBits: 0,
                consumedModsBits: 0,
                composing: false,
                unshiftedCodepoint: 0,
              ),
            ),
          );
        }
      case TerminalInputEventKind.keyEvent:
        unawaited(
          widget.controller.client.sendTerminalKeyEvent(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
            input: FfiKeyInput(
              action: event.isDown ? FfiKeyAction.press : FfiKeyAction.release,
              key: event.key,
              modsBits: event.modsBits,
              consumedModsBits: 0,
              composing: false,
              unshiftedCodepoint: 0,
            ),
          ),
        );
      case TerminalInputEventKind.composingText:
        break;
    }
  }

  Future<void> _toggleDirectKeyboard() async {
    final next = !_directKeyboardActive;
    setState(() {
      _directKeyboardActive = next;
      if (next) _composeOpen = false;
    });
    if (next) {
      await widget.controller.platform.terminalInputDelegate.focus();
    } else {
      await widget.controller.platform.terminalInputDelegate.unfocus();
    }
  }

  Future<void> _toggleCompose() async {
    if (_directKeyboardActive) {
      await widget.controller.platform.terminalInputDelegate.unfocus();
    }
    setState(() {
      _directKeyboardActive = false;
      _composeOpen = !_composeOpen;
    });
  }

  Future<void> _handleTapUp(TapUpDetails details) async {
    final box = _renderBox;
    if (box == null) return;
    final cell = box.cellAtOffset(details.localPosition);
    final hit = await widget.controller.client.hitTestTerminalLink(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      col: cell.col,
      row: cell.row,
    );
    if (!mounted || hit == null) return;
    await _handleLinkHit(hit);
  }

  Future<void> _handleLinkHit(FfiLinkHit hit) async {
    final paneCtx = resolvePaneByTerminal(
      widget.controller.snapshot,
      widget.machineId,
      widget.terminalAddr,
    );
    switch (hit.kind) {
      case FfiLinkHitKind.filePath:
        final path = hit.filePath ?? hit.rawText;
        final openFiles = widget.delegates.openFiles;
        if (openFiles != null) {
          await openFiles(
            context,
            machineId: widget.machineId,
            rootPath: paneCtx?.space.folder ?? '/',
            highlightFilePath: path,
            highlightLine: hit.line,
            highlightEndLine: hit.endLine,
          );
        }
      case FfiLinkHitKind.terminalAddress:
        final targetMachine = hit.terminalMachine ?? widget.machineId;
        final targetAddr = hit.terminalId ?? hit.rawText;
        final dims = _measuredGridSize();
        await widget.controller.showTerminal(
          targetMachine,
          targetAddr,
          cols: dims.cols,
          rows: dims.rows,
        );
        final targetCtx = resolvePaneByTerminal(
          widget.controller.snapshot,
          targetMachine,
          targetAddr,
        );
        if (targetCtx != null) {
          await widget.controller.client.setActivePane(
            paneId: targetCtx.pane.id,
          );
        }
        widget.onSwitchTerminal?.call(
          targetMachine,
          targetAddr,
          targetCtx?.pane.id,
        );
      case FfiLinkHitKind.url:
      case FfiLinkHitKind.osc8Hyperlink:
        final url = hit.uri ?? hit.rawText;
        await _showLinkConfirmationSheet(url);
    }
  }

  Future<void> _showLinkConfirmationSheet(String url) async {
    final tokens = AnywhereTokens.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.bgSurface,
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons300.externalLink,
                      size: 18,
                      color: tokens.signalDone,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Link detected',
                      style: AnywhereTypography.cardPrimary(tokens),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.bgSurfaceRaised,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: tokens.borderHairline),
                  ),
                  child: Text(
                    url,
                    style: AnywhereTypography.terminalMono(
                      color: tokens.fgPrimary,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SizedBox(
                        height: 48,
                        child: FilledButton.icon(
                          onPressed: () async {
                            await widget.controller.platform.mediaAndClipboard
                                .writeClipboardText(url);
                            if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                          },
                          icon: const Icon(LucideIcons300.copy, size: 16),
                          label: const Text('Copy URL'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        child: const Text('Close'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _enterCopyModeAt(Offset localPosition) async {
    HapticFeedback.mediumImpact();
    final box = _renderBox;
    final cell = box?.cellAtOffset(localPosition) ?? (col: 0, row: 0);
    setState(() {
      _copyMode = true;
      _selStartCol = cell.col;
      _selStartRow = cell.row;
      _selEndCol = math.min((box?.gridCols ?? 80) - 1, cell.col + 8);
      _selEndRow = cell.row;
    });
    await widget.controller.client.selectTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      command: FfiSelectionCommand(
        kind: FfiSelectionKind.word,
        startCol: cell.col,
        startRow: cell.row,
        endCol: cell.col,
        endRow: cell.row,
        rectangle: false,
      ),
    );
  }

  Future<void> _updateSelectionHandles() async {
    await widget.controller.client.selectTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      command: FfiSelectionCommand(
        kind: FfiSelectionKind.cells,
        startCol: _selStartCol,
        startRow: _selStartRow,
        endCol: _selEndCol,
        endRow: _selEndRow,
        rectangle: false,
      ),
    );
  }

  Future<void> _copySelectedText() async {
    final copied = await widget.controller.client.selectTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      command: const FfiSelectionCommand(
        kind: FfiSelectionKind.copy,
        startCol: 0,
        startRow: 0,
        endCol: 0,
        endRow: 0,
        rectangle: false,
      ),
    );
    if (copied != null && copied.isNotEmpty) {
      await widget.controller.platform.mediaAndClipboard
          .writeClipboardText(copied);
    }
    await _clearCopyMode();
  }

  Future<void> _clearCopyMode() async {
    await widget.controller.client.selectTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      command: const FfiSelectionCommand(
        kind: FfiSelectionKind.clear,
        startCol: 0,
        startRow: 0,
        endCol: 0,
        endRow: 0,
        rectangle: false,
      ),
    );
    if (mounted) {
      setState(() => _copyMode = false);
    }
  }

  void _handleScaleStart(ScaleStartDetails details) {
    _scaleStartZoom = _zoomScale;
    _lastFocalPoint = details.localFocalPoint;
  }

  void _handleScaleUpdate(ScaleUpdateDetails details) {
    final prev = _lastFocalPoint ?? details.localFocalPoint;
    final delta = details.localFocalPoint - prev;
    _lastFocalPoint = details.localFocalPoint;

    if (details.pointerCount >= 2 && (details.scale - 1.0).abs() > 0.02) {
      setState(() {
        _zoomScale = (_scaleStartZoom * details.scale).clamp(0.65, 2.2);
      });
      return;
    }

    // Observer mode allows smooth horizontal panning across wide desktop columns.
    if (_attachMode == FfiAttachMode.observer && delta.dx.abs() > 0.5) {
      final box = _renderBox;
      final maxPan = math.max(0.0, (box?.contentWidth ?? 0.0) - _viewportSize.width);
      if (maxPan > 0) {
        setState(() {
          _panOffsetX = (_panOffsetX - delta.dx).clamp(0.0, maxPan);
        });
      }
    }

    // Vertical drag scrolls terminal history.
    if (delta.dy.abs() > 0.5) {
      final speed = widget.controller.snapshot?.preferences.scrollSpeed ?? 1.0;
      _verticalScrollRemainder += delta.dy * speed;
      final stepPx = math.max(10.0, _cellHeight);
      final lines = (_verticalScrollRemainder / stepPx).truncate();
      if (lines != 0) {
        _verticalScrollRemainder -= lines * stepPx;
        unawaited(
          widget.controller.client.scrollTerminal(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
            command: FfiScrollCommand(
              kind: FfiScrollKind.delta,
              value: -lines,
            ),
          ),
        );
      }
    }
  }

  Future<void> _runSearch(String query) async {
    final trimmed = query.trim();
    final state = await widget.controller.client.searchTerminal(
      machineId: widget.machineId,
      terminalAddr: widget.terminalAddr,
      query: trimmed.isEmpty ? null : trimmed,
    );
    if (mounted) {
      setState(() => _searchState = state);
    }
  }

  Future<void> _stepSearch(bool forward) async {
    final res = forward
        ? await widget.controller.client.searchNext(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
          )
        : await widget.controller.client.searchPrev(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
          );
    if (mounted) {
      setState(() => _searchState = res.state);
    }
  }

  Future<void> _switchSiblingPane(List<FfiPaneSnapshot> panes, int delta) async {
    if (panes.length <= 1) return;
    final idx = panes.indexWhere(
      (p) => p.terminalAddr == widget.terminalAddr,
    );
    if (idx < 0) return;
    final nextIdx = (idx + delta) % panes.length;
    final target = panes[nextIdx < 0 ? panes.length - 1 : nextIdx];
    HapticFeedback.selectionClick();
    await widget.controller.client.setActivePane(paneId: target.id);
    if (target.terminalAddr != null) {
      widget.onSwitchTerminal?.call(
        widget.machineId,
        target.terminalAddr!,
        target.id,
      );
    }
  }

  Future<void> _handleOverflowAction(
    String action,
    ResolvedPaneContext? paneCtx,
  ) async {
    final folder = paneCtx?.space.folder ?? '/';
    switch (action) {
      case 'search':
        setState(() => _searchOpen = true);
        _searchFocus.requestFocus();
      case 'files':
        await widget.delegates.openFiles?.call(
          context,
          machineId: widget.machineId,
          rootPath: folder,
        );
      case 'changes':
        await widget.delegates.openChanges?.call(
          context,
          machineId: widget.machineId,
          repoPath: folder,
        );
      case 'worktrees':
        await widget.delegates.openWorktreeManager?.call(
          context,
          machineId: widget.machineId,
          repoPath: folder,
          spaceId: paneCtx?.space.id,
        );
      case 'palette':
        await widget.delegates.openJumpAndPalette?.call(
          context,
          startInPaletteMode: true,
        );
      case 'paste_image':
        final picked = await widget.controller.platform.mediaAndClipboard
            .pickImage(source: ImagePickSource.gallery);
        if (picked != null) {
          await widget.controller.client.pasteTerminalImage(
            machineId: widget.machineId,
            terminalAddr: widget.terminalAddr,
            filename: picked.filename,
            bytes: picked.bytes,
            pastePath: true,
          );
        }
      case 'scroll_bottom':
        await widget.controller.client.scrollTerminal(
          machineId: widget.machineId,
          terminalAddr: widget.terminalAddr,
          command: const FfiScrollCommand(
            kind: FfiScrollKind.bottom,
            value: 0,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => _buildScreen(context),
    );
  }

  Widget _buildScreen(BuildContext context) {
    final tokens = AnywhereTokens.of(context);
    final snapshot = widget.controller.snapshot;
    final paneCtx = resolvePaneByTerminal(
      snapshot,
      widget.machineId,
      widget.terminalAddr,
    );
    final panes = paneCtx?.tab.panes ?? const <FfiPaneSnapshot>[];
    final activePaneIndex = panes.indexWhere(
      (p) => p.terminalAddr == widget.terminalAddr,
    );
    final siblingNeedsAttention = panes.any(
      (p) =>
          p.terminalAddr != widget.terminalAddr &&
          (p.status == 'blocked' || p.status == 'error'),
    );
    final title = paneCtx?.pane.name ?? widget.terminalAddr;
    final subtitle = paneCtx != null
        ? '${paneCtx.space.name} · ${widget.machineId}'
        : widget.machineId;

    final machineStatus = snapshot?.machines
        .where((m) => m.machineId == widget.machineId)
        .firstOrNull;
    final connectionState =
        machineStatus?.state ?? FfiMachineConnectionState.connected;

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final prefs = snapshot?.preferences;
    final preset = prefs != null
        ? AnywhereThemePresetMapping.fromFfi(prefs.themePreset)
        : AnywhereThemePreset.graphite;
    final terminalPalette = GhosttyTerminalPalette.resolve(
      schemeIdOrConfig: prefs?.ghosttyScheme,
      tokens: tokens,
      preset: preset,
    );

    return Material(
      color: terminalPalette.background,
      child: SafeArea(
        bottom: true,
        child: Padding(
          padding: EdgeInsets.only(bottom: bottomInset),
          child: Column(
            children: <Widget>[
              _buildHeader(
                context,
                tokens: tokens,
                title: title,
                subtitle: subtitle,
                panes: panes,
                activePaneIndex: activePaneIndex,
                siblingNeedsAttention: siblingNeedsAttention,
                connectionState: connectionState,
                paneCtx: paneCtx,
              ),
              Expanded(
                child: Stack(
                  key: const Key('terminal-viewport-frame'),
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        _canvasInsetHorizontal,
                        _canvasInsetTop,
                        _canvasInsetHorizontal,
                        0,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final nextSize = Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          );
                          if ((nextSize.width - _viewportSize.width).abs() >
                                  1 ||
                              (nextSize.height - _viewportSize.height).abs() >
                                  1) {
                            _viewportSize = nextSize;
                            if (_attachMode == FfiAttachMode.fitPhone) {
                              scheduleMicrotask(_sendFitPhoneResize);
                            }
                          }
                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapUp: _handleTapUp,
                            onLongPressStart: (details) =>
                                _enterCopyModeAt(details.localPosition),
                            onScaleStart: _handleScaleStart,
                            onScaleUpdate: _handleScaleUpdate,
                            child: TerminalCanvasView(
                              controller: widget.controller,
                              machineId: widget.machineId,
                              terminalAddr: widget.terminalAddr,
                              panOffsetX: _panOffsetX,
                              zoomScale: _zoomScale,
                              renderBoxKey: _canvasKey,
                              onMetricsChanged: (cw, ch) {
                                _cellWidth = cw;
                                _cellHeight = ch;
                                if (_attachMode == FfiAttachMode.fitPhone) {
                                  unawaited(_sendFitPhoneResize());
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    // Invisible Android PlatformView host when native input backend is active.
                    Positioned(
                      left: 0,
                      top: 0,
                      child: NativeTerminalInputHost(
                        enabled: widget.controller.platform
                                .terminalInputDelegate.backend ==
                            TerminalInputBackend.androidPlatformView,
                      ),
                    ),
                    if (_searchOpen)
                      Positioned(
                        top: 8,
                        left: 12,
                        right: 12,
                        child: _buildSearchBar(context, tokens),
                      ),
                    if (_copyMode) ..._buildCopyModeOverlays(context, tokens),
                    if (_composeOpen && widget.bottomControlsBuilder == null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: FloatingComposeCard(
                          controller: widget.controller,
                          machineId: widget.machineId,
                          terminalAddr: widget.terminalAddr,
                          onClose: () => setState(() => _composeOpen = false),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.bottomControlsBuilder != null)
                widget.bottomControlsBuilder!(
                  context,
                  directKeyboardActive: _directKeyboardActive,
                  onToggleDirectKeyboard: () => unawaited(_toggleDirectKeyboard()),
                  composeOpen: _composeOpen,
                  onToggleCompose: () => unawaited(_toggleCompose()),
                  onCloseCompose: () => setState(() => _composeOpen = false),
                )
              else
                TactileKeyBar(
                  controller: widget.controller,
                  machineId: widget.machineId,
                  terminalAddr: widget.terminalAddr,
                  directKeyboardActive: _directKeyboardActive,
                  composeOpen: _composeOpen,
                  onToggleDirectKeyboard: () => unawaited(_toggleDirectKeyboard()),
                  onToggleCompose: () => unawaited(_toggleCompose()),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required AnywhereTokens tokens,
    required String title,
    required String subtitle,
    required List<FfiPaneSnapshot> panes,
    required int activePaneIndex,
    required bool siblingNeedsAttention,
    required FfiMachineConnectionState connectionState,
    required ResolvedPaneContext? paneCtx,
  }) {
    final isLight = FluentElevation.isLight(context);
    final animDuration = AnywhereMotion.resolve(context, AnywhereMotion.fluent);
    final connColor = machineStateColor(connectionState, tokens);
    final isFitPhone = _attachMode == FfiAttachMode.fitPhone;

    return RepaintBoundary(
      child: ClipRect(
        key: const Key('terminal-acrylic-header'),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: tokens.bgGlass,
              border: Border(
                top: BorderSide(
                  color: isLight
                      ? tokens.borderHairline
                      : tokens.borderTopHighlight.withValues(alpha: 0.65),
                  width: 1,
                ),
                bottom: BorderSide(color: tokens.borderHairline, width: 1),
              ),
            ),
          child: SizedBox(
            height: 48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: <Widget>[
                  if (widget.compactMode)
                    InstrumentIconButton(
                      icon: LucideIcons300.chevronLeft,
                      tooltip: 'Back',
                      onPressed: widget.onBack,
                      filled: true,
                      visualSize: 34,
                    )
                  else
                    const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragEnd: (details) {
                        final v = details.primaryVelocity ?? 0;
                        if (v < -120) {
                          unawaited(_switchSiblingPane(panes, 1));
                        } else if (v > 120) {
                          unawaited(_switchSiblingPane(panes, -1));
                        }
                      },
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            title,
                            style: AnywhereTypography.cardPrimary(tokens)
                                .copyWith(
                              fontSize: 13.5,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            subtitle,
                            style: AnywhereTypography.microMeta(tokens)
                                .copyWith(
                              fontSize: 11,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (panes.length > 1) ...<Widget>[
                            const SizedBox(height: 3),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List<Widget>.generate(panes.length, (i) {
                                final active = i == activePaneIndex;
                                final needs = panes[i].status == 'blocked' ||
                                    panes[i].status == 'error';
                                final dotColor = needs
                                    ? tokens.signalNeedsYou
                                    : (active
                                        ? tokens.signalDone
                                        : tokens.fgMuted.withValues(alpha: 0.5));
                                return AnimatedContainer(
                                  duration: animDuration,
                                  curve: AnywhereMotion.enterCurve,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 2),
                                  width: active ? 16 : 5,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: dotColor,
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: (active || needs) && !isLight
                                        ? <BoxShadow>[
                                            BoxShadow(
                                              color: dotColor.withValues(
                                                alpha: 0.45,
                                              ),
                                              blurRadius: 4,
                                            ),
                                          ]
                                        : null,
                                  ),
                                );
                              }),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  // Observer / Fit Phone status pill with live connection beacon.
                  Semantics(
                    button: true,
                    label: isFitPhone
                        ? 'Switch to Observe mode'
                        : 'Switch to Fit Phone mode',
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        unawaited(_toggleAttachMode());
                      },
                      borderRadius: BorderRadius.circular(999),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 48,
                          minWidth: 48,
                        ),
                        child: Center(
                          child: AnimatedContainer(
                            duration: animDuration,
                            curve: AnywhereMotion.enterCurve,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: isFitPhone
                                  ? tokens.signalDone.withValues(alpha: 0.16)
                                  : tokens.bgSurfaceRaised.withValues(
                                      alpha: isLight ? 0.92 : 0.85,
                                    ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: isFitPhone
                                    ? tokens.signalDone.withValues(alpha: 0.5)
                                    : tokens.borderHairline,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  key: const Key('terminal-connection-dot'),
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: connColor,
                                    shape: BoxShape.circle,
                                    boxShadow: !isLight
                                        ? <BoxShadow>[
                                            BoxShadow(
                                              color: connColor.withValues(
                                                alpha: 0.55,
                                              ),
                                              blurRadius: 4,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Icon(
                                  isFitPhone
                                      ? LucideIcons300.smartphone
                                      : LucideIcons300.monitor,
                                  size: 12,
                                  color: isFitPhone
                                      ? tokens.signalDone
                                      : tokens.fgSecondary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  isFitPhone ? 'Fit Phone' : 'Observe',
                                  style: AnywhereTypography.microMeta(tokens)
                                      .copyWith(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isFitPhone
                                        ? tokens.signalDone
                                        : tokens.fgSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  InstrumentIconButton(
                    icon: LucideIcons300.layoutGrid,
                    tooltip: 'Multi-pane overview',
                    onPressed: widget.onOpenOverview,
                    visualSize: 34,
                    active: siblingNeedsAttention,
                    accentColor: siblingNeedsAttention
                        ? tokens.signalNeedsYou
                        : tokens.signalDone,
                    badgeDotColor:
                        siblingNeedsAttention ? tokens.signalNeedsYou : null,
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Terminal actions',
                    color: tokens.bgSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: tokens.borderHairline),
                    ),
                    onSelected: (value) =>
                        unawaited(_handleOverflowAction(value, paneCtx)),
                    itemBuilder: (context) => <PopupMenuEntry<String>>[
                      _menuItem(tokens, 'search', LucideIcons300.search, 'Search'),
                      _menuItem(tokens, 'files', LucideIcons300.folder, 'Files'),
                      _menuItem(
                        tokens,
                        'changes',
                        LucideIcons300.fileDiff,
                        'Changes',
                      ),
                      _menuItem(
                        tokens,
                        'worktrees',
                        LucideIcons300.gitBranch,
                        'Worktrees',
                      ),
                      _menuItem(
                        tokens,
                        'palette',
                        LucideIcons300.command,
                        'Command Palette',
                      ),
                      _menuItem(
                        tokens,
                        'paste_image',
                        LucideIcons300.image,
                        'Paste Image',
                      ),
                      _menuItem(
                        tokens,
                        'scroll_bottom',
                        LucideIcons300.arrowDownToLine,
                        'Scroll to Bottom',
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
                          size: 18,
                          color: tokens.fgPrimary,
                        ),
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
    );
  }

  PopupMenuItem<String> _menuItem(
    AnywhereTokens tokens,
    String value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: <Widget>[
          Icon(icon, size: 16, color: tokens.fgSecondary),
          const SizedBox(width: 10),
          Text(label, style: AnywhereTypography.cardSecondary(tokens).copyWith(
            color: tokens.fgPrimary,
          )),
        ],
      ),
    );
  }

  Widget _buildSearchBar(BuildContext context, AnywhereTokens tokens) {
    final total = _searchState?.totalMatches ?? 0;
    final current = _searchState?.selectedIndex != null
        ? _searchState!.selectedIndex! + 1
        : 0;
    return GlassPillContainer(
      borderRadius: BorderRadius.circular(14),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Row(
        children: <Widget>[
          Icon(LucideIcons300.search, size: 16, color: tokens.fgMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              focusNode: _searchFocus,
              style: AnywhereTypography.cardSecondary(tokens).copyWith(
                color: tokens.fgPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'Search terminal...',
                hintStyle: AnywhereTypography.cardSecondary(tokens).copyWith(
                  color: tokens.fgMuted,
                ),
                border: InputBorder.none,
                isDense: true,
              ),
              onChanged: (value) => unawaited(_runSearch(value)),
              onSubmitted: (_) => unawaited(_stepSearch(true)),
            ),
          ),
          Text(
            '$current/$total',
            style: AnywhereTypography.microMeta(tokens),
          ),
          InstrumentIconButton(
            icon: LucideIcons300.chevronUp,
            tooltip: 'Previous match',
            onPressed: total > 0 ? () => unawaited(_stepSearch(false)) : null,
            visualSize: 32,
          ),
          InstrumentIconButton(
            icon: LucideIcons300.chevronDown,
            tooltip: 'Next match',
            onPressed: total > 0 ? () => unawaited(_stepSearch(true)) : null,
            visualSize: 32,
          ),
          InstrumentIconButton(
            icon: LucideIcons300.x,
            tooltip: 'Close search',
            onPressed: () {
              setState(() {
                _searchOpen = false;
                _searchState = null;
                _searchCtrl.clear();
              });
              unawaited(_runSearch(''));
            },
            visualSize: 32,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildCopyModeOverlays(
    BuildContext context,
    AnywhereTokens tokens,
  ) {
    final startLeft = _canvasInsetHorizontal +
        (_selStartCol * _cellWidth - _panOffsetX)
            .clamp(0.0, math.max(0.0, _viewportSize.width - 24))
            .toDouble();
    final startTop = _canvasInsetTop +
        (_selStartRow * _cellHeight)
            .clamp(0.0, math.max(0.0, _viewportSize.height - 24))
            .toDouble();
    final endLeft = _canvasInsetHorizontal +
        (_selEndCol * _cellWidth - _panOffsetX)
            .clamp(0.0, math.max(0.0, _viewportSize.width - 24))
            .toDouble();
    final endTop = _canvasInsetTop +
        ((_selEndRow + 1) * _cellHeight)
            .clamp(0.0, math.max(0.0, _viewportSize.height - 24))
            .toDouble();

    return <Widget>[
      Positioned(
        left: startLeft,
        top: startTop,
        child: _SelectionHandle(
          color: tokens.signalDone,
          tooltip: 'Drag selection start',
          onDragDelta: (delta) {
            final box = _renderBox;
            final next = box?.cellAtOffset(
              Offset(
                startLeft - _canvasInsetHorizontal + delta.dx,
                startTop - _canvasInsetTop + delta.dy,
              ),
            );
            if (next != null) {
              setState(() {
                _selStartCol = next.col;
                _selStartRow = next.row;
              });
              unawaited(_updateSelectionHandles());
            }
          },
        ),
      ),
      Positioned(
        left: endLeft,
        top: endTop,
        child: _SelectionHandle(
          color: tokens.signalDone,
          tooltip: 'Drag selection end',
          onDragDelta: (delta) {
            final box = _renderBox;
            final next = box?.cellAtOffset(
              Offset(
                endLeft - _canvasInsetHorizontal + delta.dx,
                endTop - _canvasInsetTop + delta.dy,
              ),
            );
            if (next != null) {
              setState(() {
                _selEndCol = next.col;
                _selEndRow = next.row;
              });
              unawaited(_updateSelectionHandles());
            }
          },
        ),
      ),
      Positioned(
        top: _searchOpen ? 64 : 10,
        left: 12,
        right: 12,
        child: Center(
          child: GlassPillContainer(
            borderRadius: BorderRadius.circular(14),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.copy,
                    label: 'Copy',
                    primary: true,
                    onTap: () => unawaited(_copySelectedText()),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.alignLeft,
                    label: 'Select Line',
                    onTap: () => unawaited(
                      widget.controller.client.selectTerminal(
                        machineId: widget.machineId,
                        terminalAddr: widget.terminalAddr,
                        command: FfiSelectionCommand(
                          kind: FfiSelectionKind.line,
                          startCol: _selStartCol,
                          startRow: _selStartRow,
                          endCol: _selEndCol,
                          endRow: _selEndRow,
                          rectangle: false,
                        ),
                      ),
                    ),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.maximize2,
                    label: 'Select All',
                    onTap: () => unawaited(
                      widget.controller.client.selectTerminal(
                        machineId: widget.machineId,
                        terminalAddr: widget.terminalAddr,
                        command: const FfiSelectionCommand(
                          kind: FfiSelectionKind.all,
                          startCol: 0,
                          startRow: 0,
                          endCol: 0,
                          endRow: 0,
                          rectangle: false,
                        ),
                      ),
                    ),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.arrowLeftRight,
                    label: 'Expand',
                    onTap: () => unawaited(
                      widget.controller.client.selectTerminal(
                        machineId: widget.machineId,
                        terminalAddr: widget.terminalAddr,
                        command: const FfiSelectionCommand(
                          kind: FfiSelectionKind.adjust,
                          startCol: 0,
                          startRow: 0,
                          endCol: 0,
                          endRow: 0,
                          rectangle: false,
                          adjust: FfiSelectionAdjust.endOfLine,
                        ),
                      ),
                    ),
                  ),
                  _copyToolbarButton(
                    tokens,
                    icon: LucideIcons300.x,
                    label: 'Clear',
                    onTap: () => unawaited(_clearCopyMode()),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _copyToolbarButton(
    AnywhereTokens tokens, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 14,
                color: primary ? tokens.signalDone : tokens.fgSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: AnywhereTypography.microMeta(tokens).copyWith(
                  color: primary ? tokens.signalDone : tokens.fgPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectionHandle extends StatelessWidget {
  const _SelectionHandle({
    required this.color,
    required this.tooltip,
    required this.onDragDelta,
  });

  final Color color;
  final String tooltip;
  final ValueChanged<Offset> onDragDelta;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: tooltip,
      child: GestureDetector(
        onPanUpdate: (details) => onDragDelta(details.delta),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AnywhereTokens.of(context).bgCanvas,
                  width: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

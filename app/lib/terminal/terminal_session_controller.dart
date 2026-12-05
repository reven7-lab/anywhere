import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart' show FrictionSimulation;
import 'package:flutter/scheduler.dart' show Ticker, TickerProvider;

import '../core/anywhere_client.dart';
import '../core/snapshot_queries.dart';

/// Headless controller for a single live Terminal view session.
///
/// Owns attach/mode lifecycle, grid sizing, direct IME input dispatch,
/// Observer-mode horizontal pan & pinch zoom, fractional vertical scroll
/// accumulation, Copy Mode cell selection & clipboard copy, scrollback search,
/// and sibling-Pane cycling so [TerminalScreen] stays a lean view/gesture adapter.
class TerminalSessionController extends ChangeNotifier {
  TerminalSessionController({
    required this.controller,
    required this._machineId,
    required this._terminalAddr,
    this._vsync,
  }) {
    _inputSub = controller.platform.terminalInputDelegate.events.listen(
      handleDirectInput,
    );
    // Going to the background drops every Terminal stream, and a reconnected Machine has none,
    // so an open Terminal attaches again or its screen freezes.
    _lifecycleSub = controller.platform.lifecycleBridge.stream.listen((phase) {
      if (phase == AppLifecyclePhase.foregroundActive) unawaited(_reattach());
    });
    _machineState = _currentMachineState();
    controller.snapshotListenable.addListener(_onSnapshot);
  }

  static const double minZoomScale = 0.65;
  static const double maxZoomScale = 2.2;
  static const Duration viewportSettleDelay = Duration(milliseconds: 220);
  static const double minFlingVelocity = 120.0;
  static const double stopFlingVelocity = 45.0;
  static const double mainFlingDrag = 0.12;
  static const double maxMainFlingVelocity = 5000.0;
  static const double altFlingDrag = 0.03;
  static const double maxAltFlingVelocity = 1400.0;

  final AnywhereController controller;
  final TickerProvider? _vsync;

  String _machineId;
  String _terminalAddr;
  FfiAttachMode _attachMode = FfiAttachMode.fitPhone;
  bool _attachPending = false;
  bool _attachAttempted = false;
  bool _attached = false;
  ({int cols, int rows, int cellWidthPx, int cellHeightPx})? _lastSentResize;
  Timer? _settleTimer;
  double _panOffsetX = 0.0;
  double _zoomScale = 1.0;
  double _scaleStartZoom = 1.0;
  Offset? _lastFocalPoint;
  double _cellWidth = 7.8;
  double _cellHeight = 18.0;
  Size _viewportSize = Size.zero;
  final ValueNotifier<Offset> _viewportOffsetNotifier =
      ValueNotifier<Offset>(Offset.zero);

  bool _searchOpen = false;
  FfiSearchState? _searchState;
  bool _copyMode = false;
  int _selStartCol = 0;
  int _selStartRow = 0;
  int _selEndCol = 8;
  int _selEndRow = 0;

  bool _directKeyboardActive = false;
  bool _composeOpen = false;
  Future<void> _directInputQueue = Future<void>.value();
  StreamSubscription<TerminalInputEvent>? _inputSub;
  StreamSubscription<AppLifecyclePhase>? _lifecycleSub;
  FfiMachineConnectionState? _machineState;
  double _keyboardInset = 0.0;
  double _verticalScrollRemainder = 0.0;
  double _scrollPixelOffsetY = 0.0;
  int _queuedScrollLines = 0;
  int _inFlightScrollLines = 0;
  bool _scrollInFlight = false;
  bool _pinching = false;
  FrictionSimulation? _flingSimulation;
  Ticker? _flingTicker;
  double _lastFlingX = 0.0;
  bool _disposed = false;

  String get machineId => _machineId;
  String get terminalAddr => _terminalAddr;
  FfiAttachMode get attachMode => _attachMode;
  double get panOffsetX => _panOffsetX;
  double get scrollPixelOffsetY => _scrollPixelOffsetY;
  /// High-frequency `(panOffsetX, scrollPixelOffsetY)` stream wired directly to
  /// `TerminalCanvasRenderBox` so drags and flings repaint without widget rebuilds.
  ValueListenable<Offset> get viewportOffsetListenable =>
      _viewportOffsetNotifier;
  bool get isFlinging => _flingSimulation != null;
  double get zoomScale => _zoomScale;
  bool get isZoomed => (_zoomScale - 1.0).abs() > 0.01;
  bool get isLayoutModified =>
      isZoomed || _attachMode != FfiAttachMode.fitPhone || _panOffsetX > 0.5;
  double get cellWidth => _cellWidth;
  double get cellHeight => _cellHeight;
  Size get viewportSize => _viewportSize;

  bool get searchOpen => _searchOpen;
  FfiSearchState? get searchState => _searchState;
  bool get copyMode => _copyMode;
  int get selStartCol => _selStartCol;
  int get selStartRow => _selStartRow;
  int get selEndCol => _selEndCol;
  int get selEndRow => _selEndRow;

  bool get directKeyboardActive => _directKeyboardActive;
  bool get composeOpen => _composeOpen;

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Computes the terminal grid size for the current viewport and cell metrics.
  ({int cols, int rows}) measuredGridSize() {
    final w = _viewportSize.width > 0 ? _viewportSize.width : 390.0;
    final h = _viewportSize.height > 0 ? _viewportSize.height : 620.0;
    final cols = math.max(20, (w / _cellWidth).floor());
    final rows = math.max(8, (h / _cellHeight).floor());
    return (cols: cols, rows: rows);
  }

  void _emitViewportOffset() {
    if (_disposed) return;
    final next = Offset(_panOffsetX, _scrollPixelOffsetY);
    if (_viewportOffsetNotifier.value != next) {
      _viewportOffsetNotifier.value = next;
    }
  }

  ({int cols, int rows, int cellWidthPx, int cellHeightPx})
      _measuredResizeTarget() {
    final dims = measuredGridSize();
    return (
      cols: dims.cols,
      rows: dims.rows,
      cellWidthPx: _cellWidth.round(),
      cellHeightPx: _cellHeight.round(),
    );
  }

  void _scheduleFitPhoneResize() {
    _settleTimer?.cancel();
    if (_attachMode != FfiAttachMode.fitPhone) return;
    if (_attached && _measuredResizeTarget() == _lastSentResize) return;
    _settleTimer = Timer(
      viewportSettleDelay,
      () => unawaited(sendFitPhoneResize()),
    );
  }

  /// Attaches once the view has measured itself, so the Terminal and its replayed history are
  /// sized to this screen rather than to a placeholder.
  Future<void> attach() async {
    if (_viewportSize.isEmpty) {
      _attachPending = true;
      return;
    }
    _attachPending = false;
    _attachAttempted = true;
    final target = _measuredResizeTarget();
    try {
      await controller.attachTerminal(
        machineId: _machineId,
        terminalAddr: _terminalAddr,
        mode: _attachMode,
        cols: target.cols,
        rows: target.rows,
      );
      _attached = true;
      _lastSentResize = target;
      if (_measuredResizeTarget() != target) await sendFitPhoneResize();
    } catch (_) {
      // Frame stream updates remain authoritative if attach fails transiently.
    }
  }

  Future<void> _reattach() async {
    if (_disposed || (!_attached && !_attachAttempted)) return;
    await attach();
  }

  FfiMachineConnectionState? _currentMachineState() => controller.snapshot?.machines
      .where((m) => m.machineId == _machineId)
      .firstOrNull
      ?.state;

  void _onSnapshot() {
    final previous = _machineState;
    _machineState = _currentMachineState();
    if (previous != null &&
        previous != FfiMachineConnectionState.connected &&
        _machineState == FfiMachineConnectionState.connected) {
      unawaited(_reattach());
    }
  }

  /// The soft keyboard's height at the bottom of the window. Back, the keyboard's own hide key or
  /// leaving the app hide it without telling the input connection, so a drop to zero ends
  /// direct input and the next tap shows the keyboard again.
  void updateKeyboardInset(double inset) {
    final wasShown = _keyboardInset > 0;
    _keyboardInset = inset;
    if (wasShown && inset == 0 && _directKeyboardActive) {
      _directKeyboardActive = false;
      _notify();
      unawaited(controller.platform.terminalInputDelegate.unfocus());
    }
  }

  Future<void> switchTarget(String machineId, String terminalAddr) async {
    if (_machineId == machineId && _terminalAddr == terminalAddr) return;
    _machineId = machineId;
    _terminalAddr = terminalAddr;
    _attachAttempted = false;
    _attached = false;
    _lastSentResize = null;
    _panOffsetX = 0.0;
    _copyMode = false;
    _searchOpen = false;
    _searchState = null;
    cancelFling();
    _verticalScrollRemainder = 0.0;
    _scrollPixelOffsetY = 0.0;
    _queuedScrollLines = 0;
    _inFlightScrollLines = 0;
    _pinching = false;
    _emitViewportOffset();
    _notify();
    await attach();
  }

  void updateViewportSize(Size nextSize) {
    if ((nextSize.width - _viewportSize.width).abs() <= 1 &&
        (nextSize.height - _viewportSize.height).abs() <= 1) {
      return;
    }
    _viewportSize = nextSize;
    if (_attachPending) {
      // A new event-loop turn, so the cell metrics measured in this same frame arrive first.
      unawaited(Future<void>(attach));
      return;
    }
    if (_attachMode == FfiAttachMode.fitPhone) {
      // The keyboard animates the viewport every frame; resize the Terminal once it settles and
      // let the canvas keep its bottom rows in view meanwhile.
      _scheduleFitPhoneResize();
    }
  }

  void updateCellMetrics(double cellWidth, double cellHeight) {
    _cellWidth = cellWidth;
    _cellHeight = cellHeight;
    if (_attachMode == FfiAttachMode.fitPhone) {
      if (_pinching) {
        _scheduleFitPhoneResize();
      } else {
        unawaited(sendFitPhoneResize());
      }
    }
  }

  Future<void> toggleAttachMode() async {
    final next = _attachMode == FfiAttachMode.observer
        ? FfiAttachMode.fitPhone
        : FfiAttachMode.observer;
    final dims = measuredGridSize();
    _attachMode = next;
    if (next == FfiAttachMode.fitPhone) {
      _panOffsetX = 0.0;
      _emitViewportOffset();
    }
    _notify();
    await controller.client.setTerminalMode(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      mode: next,
      cols: dims.cols,
      rows: dims.rows,
    );
    if (next == FfiAttachMode.fitPhone) {
      await sendFitPhoneResize(force: true);
    }
  }

  /// Restores unzoomed 1.0x Fit Phone layout and refits the remote PTY to this viewport.
  Future<void> resetLayout() async {
    cancelFling();
    final prevZoom = _zoomScale;
    final modeChanged = _attachMode != FfiAttachMode.fitPhone;
    if ((prevZoom - 1.0).abs() > 0.001) {
      _zoomScale = 1.0;
      _scaleStartZoom = 1.0;
      // Approximate 1.0x cell metrics immediately so the first resize uses unzoomed dimensions
      // before the next frame's exact font measurement arrives.
      _cellWidth /= prevZoom;
      _cellHeight /= prevZoom;
    } else {
      _zoomScale = 1.0;
      _scaleStartZoom = 1.0;
    }
    _attachMode = FfiAttachMode.fitPhone;
    _panOffsetX = 0.0;
    _verticalScrollRemainder = 0.0;
    _scrollPixelOffsetY = 0.0;
    _emitViewportOffset();
    _notify();

    if (modeChanged) {
      final dims = measuredGridSize();
      await controller.client.setTerminalMode(
        machineId: _machineId,
        terminalAddr: _terminalAddr,
        mode: FfiAttachMode.fitPhone,
        cols: dims.cols,
        rows: dims.rows,
      );
    }
    await sendFitPhoneResize(force: true);
  }

  Future<void> sendFitPhoneResize({bool force = false}) async {
    if (_disposed || !_attached || _attachMode != FfiAttachMode.fitPhone) {
      return;
    }
    final target = _measuredResizeTarget();
    if (!force && _lastSentResize == target) {
      return;
    }
    final previous = _lastSentResize;
    _lastSentResize = target;
    try {
      await controller.client.resizeTerminal(
        machineId: _machineId,
        terminalAddr: _terminalAddr,
        cols: target.cols,
        rows: target.rows,
        cellWidthPx: target.cellWidthPx,
        cellHeightPx: target.cellHeightPx,
      );
    } catch (_) {
      if (_lastSentResize == target) {
        _lastSentResize = previous;
      }
      rethrow;
    }
  }

  void _enqueueDirectInput(Future<void> Function() op) {
    _directInputQueue = _directInputQueue
        .then((_) => _disposed ? Future<void>.value() : op())
        .catchError((Object _) {});
  }

  void handleDirectInput(TerminalInputEvent event) {
    if (!_directKeyboardActive) return;
    switch (event.kind) {
      case TerminalInputEventKind.commitText:
        if (event.text.isNotEmpty) {
          final bytes = utf8.encode(event.text);
          _enqueueDirectInput(
            () => controller.client.sendTerminalBytes(
              machineId: _machineId,
              terminalAddr: _terminalAddr,
              bytes: bytes,
            ),
          );
        }
      case TerminalInputEventKind.deleteBackward:
        for (var i = 0; i < event.deleteCount; i++) {
          _enqueueDirectInput(
            () => controller.client.sendTerminalKeyEvent(
              machineId: _machineId,
              terminalAddr: _terminalAddr,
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
        final input = FfiKeyInput(
          action: event.isDown ? FfiKeyAction.press : FfiKeyAction.release,
          key: event.key,
          modsBits: event.modsBits,
          consumedModsBits: 0,
          composing: false,
          unshiftedCodepoint: 0,
        );
        _enqueueDirectInput(
          () => controller.client.sendTerminalKeyEvent(
            machineId: _machineId,
            terminalAddr: _terminalAddr,
            input: input,
          ),
        );
      case TerminalInputEventKind.composingText:
        break;
    }
  }

  Future<void> toggleDirectKeyboard() async {
    final next = !_directKeyboardActive;
    _directKeyboardActive = next;
    if (next) _composeOpen = false;
    _notify();
    if (next) {
      await controller.platform.terminalInputDelegate.focus();
    } else {
      await controller.platform.terminalInputDelegate.unfocus();
    }
  }

  /// Shows the keyboard for typing into the program, as a tap on its input does. Observing only
  /// watches, and an open compose card is already where the user writes.
  Future<void> showDirectKeyboard() async {
    if (_attachMode == FfiAttachMode.observer || _composeOpen) return;
    if (_directKeyboardActive) {
      await controller.platform.terminalInputDelegate.focus();
      return;
    }
    await toggleDirectKeyboard();
  }

  Future<void> toggleCompose() async {
    if (_directKeyboardActive) {
      await controller.platform.terminalInputDelegate.unfocus();
    }
    _directKeyboardActive = false;
    _composeOpen = !_composeOpen;
    _notify();
  }

  void closeCompose() {
    if (!_composeOpen) return;
    _composeOpen = false;
    _notify();
  }

  void beginGesture(Offset localFocalPoint) {
    cancelFling();
    _scaleStartZoom = _zoomScale;
    _lastFocalPoint = localFocalPoint;
    _pinching = false;
    _verticalScrollRemainder = 0.0;
    _syncScrollPixelOffset();
  }

  void updateGesture({
    required Offset localFocalPoint,
    required int pointerCount,
    required double scale,
    required double contentWidth,
  }) {
    final prev = _lastFocalPoint ?? localFocalPoint;
    final delta = localFocalPoint - prev;
    _lastFocalPoint = localFocalPoint;

    if (pointerCount >= 2) {
      _pinching = true;
      if ((scale - 1.0).abs() > 0.02) {
        final nextZoom =
            (_scaleStartZoom * scale).clamp(minZoomScale, maxZoomScale);
        if (nextZoom != _zoomScale) {
          _zoomScale = nextZoom;
          _notify();
        }
      }
      return;
    }
    if (_pinching) return;

    if (_attachMode == FfiAttachMode.observer && delta.dx != 0.0) {
      final maxPan = math.max(0.0, contentWidth - _viewportSize.width);
      if (maxPan > 0) {
        final nextPan = (_panOffsetX - delta.dx).clamp(0.0, maxPan);
        if (nextPan != _panOffsetX) {
          final wasModified = isLayoutModified;
          _panOffsetX = nextPan;
          _emitViewportOffset();
          if (isLayoutModified != wasModified) {
            _notify();
          }
        }
      }
    }

    if (delta.dy != 0.0) {
      final speed = controller.snapshot?.preferences.scrollSpeed ?? 1.0;
      _consumeVerticalScrollPx(delta.dy * speed);
    }
  }

  /// Finishes a drag gesture and launches inertial coasting when released with
  /// vertical velocity (unless pinching or reduced motion is enabled).
  void endGesture({
    required double velocityY,
    bool disableAnimations = false,
  }) {
    final wasPinching = _pinching;
    _pinching = false;
    if (wasPinching) {
      _scheduleFitPhoneResize();
      _verticalScrollRemainder = 0.0;
      _syncScrollPixelOffset();
      return;
    }
    if (disableAnimations || velocityY.abs() < minFlingVelocity) {
      final delta = controller.activeFrameFor(_machineId, _terminalAddr)?.delta;
      final stepPx = math.max(10.0, _cellHeight);
      if (delta != null &&
          !delta.isAltScreen &&
          _verticalScrollRemainder.abs() >= stepPx * 0.5) {
        final maxOffset = math.max(0, delta.totalLines.toInt() - delta.rows);
        final projected = delta.scrollOffset.toInt() +
            _queuedScrollLines +
            _inFlightScrollLines;
        final snapDelta = _verticalScrollRemainder > 0 ? -1 : 1;
        if ((snapDelta < 0 && projected > 0) ||
            (snapDelta > 0 && projected < maxOffset)) {
          _enqueueScrollLines(snapDelta);
        }
      }
      _verticalScrollRemainder = 0.0;
      _syncScrollPixelOffset();
      return;
    }

    final delta = controller.activeFrameFor(_machineId, _terminalAddr)?.delta;
    final isAlt = delta?.isAltScreen ?? false;
    final speed = controller.snapshot?.preferences.scrollSpeed ?? 1.0;
    final drag = isAlt ? altFlingDrag : mainFlingDrag;
    final maxV = isAlt ? maxAltFlingVelocity : maxMainFlingVelocity;
    final initialV = (velocityY * speed).clamp(-maxV, maxV);

    _flingSimulation = FrictionSimulation(drag, 0.0, initialV);
    _lastFlingX = 0.0;
    _flingTicker?.stop();
    if (_vsync != null) {
      _flingTicker ??= _vsync.createTicker(stepFling);
      _flingTicker!.start();
    }
  }

  /// Advances active inertial scroll physics to [elapsed] since fling start.
  void stepFling(Duration elapsed) {
    final sim = _flingSimulation;
    if (sim == null || _disposed) {
      cancelFling();
      return;
    }
    final t = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final nextX = sim.x(t);
    final dy = nextX - _lastFlingX;
    _lastFlingX = nextX;
    final velocity = sim.dx(t);

    final delta = controller.activeFrameFor(_machineId, _terminalAddr)?.delta;
    if (delta != null && !delta.isAltScreen) {
      final maxOffset = math.max(0, delta.totalLines.toInt() - delta.rows);
      final renderedOffset = delta.scrollOffset.toInt();
      if (_queuedScrollLines == 0 && _inFlightScrollLines == 0) {
        if ((dy > 0 && renderedOffset <= 0) ||
            (dy < 0 && renderedOffset >= maxOffset)) {
          cancelFling();
          return;
        }
      }
    }

    _consumeVerticalScrollPx(dy);
    if (velocity.abs() < stopFlingVelocity) {
      cancelFling();
    }
  }

  /// Stops any active fling immediately and settles sub-cell offset to whole rows.
  /// Returns `true` if a fling was actively running.
  bool cancelFling() {
    final wasFlinging = _flingSimulation != null;
    _flingSimulation = null;
    _lastFlingX = 0.0;
    _flingTicker?.stop();
    _verticalScrollRemainder = 0.0;
    _syncScrollPixelOffset();
    return wasFlinging;
  }

  void _consumeVerticalScrollPx(double dyPx) {
    if (dyPx == 0.0) return;
    _verticalScrollRemainder += dyPx;
    final stepPx = math.max(10.0, _cellHeight);
    final lines = (_verticalScrollRemainder / stepPx).truncate();
    if (lines != 0) {
      _verticalScrollRemainder -= lines * stepPx;
      _enqueueScrollLines(-lines);
    }
    _syncScrollPixelOffset();
  }

  void _enqueueScrollLines(int deltaLines) {
    if (deltaLines == 0) return;
    _queuedScrollLines += deltaLines;
    if (!_scrollInFlight) {
      unawaited(_pumpScrollQueue());
    }
  }

  Future<void> _pumpScrollQueue() async {
    if (_scrollInFlight || _disposed) return;
    while (!_disposed && _queuedScrollLines != 0) {
      final batch = _queuedScrollLines;
      _queuedScrollLines = 0;
      _inFlightScrollLines = batch;
      _scrollInFlight = true;
      final targetMachine = _machineId;
      final targetAddr = _terminalAddr;
      try {
        final delta = await controller.client.scrollTerminal(
          machineId: targetMachine,
          terminalAddr: targetAddr,
          command: FfiScrollCommand(
            kind: FfiScrollKind.delta,
            value: batch,
          ),
        );
        // Clear in-flight count before applying delta so rows and sub-cell
        // pixel offset update together without a 1-frame overshoot/snap-back.
        _inFlightScrollLines = 0;
        if (!_disposed &&
            targetMachine == _machineId &&
            targetAddr == _terminalAddr) {
          controller.applyTerminalDelta(
            machineId: targetMachine,
            terminalAddr: targetAddr,
            delta: delta,
          );
          _syncScrollPixelOffset();
        }
      } catch (_) {
        // Ignore transient bridge errors while scrolling.
      } finally {
        _inFlightScrollLines = 0;
        _scrollInFlight = false;
      }
      if (!_disposed &&
          targetMachine == _machineId &&
          targetAddr == _terminalAddr) {
        _syncScrollPixelOffset();
      }
    }
  }

  double _computeScrollPixelOffset() {
    final delta = controller.activeFrameFor(_machineId, _terminalAddr)?.delta;
    if (delta == null || delta.isAltScreen) return 0.0;
    final maxOffset = math.max(0, delta.totalLines.toInt() - delta.rows);
    if (maxOffset <= 0) return 0.0;
    final stepPx = math.max(10.0, _cellHeight);
    final unapplied = _queuedScrollLines + _inFlightScrollLines;
    var px = _verticalScrollRemainder - unapplied * stepPx;
    final renderedOffset = delta.scrollOffset.toInt();
    if (renderedOffset <= 0 && px > 0) px = 0.0;
    if (renderedOffset >= maxOffset && px < 0) px = 0.0;
    return px.clamp(-stepPx, stepPx);
  }

  void _syncScrollPixelOffset() {
    final next = _computeScrollPixelOffset();
    if ((next - _scrollPixelOffsetY).abs() >= 0.05 ||
        (next == 0.0 && _scrollPixelOffsetY != 0.0)) {
      _scrollPixelOffsetY = next;
      _emitViewportOffset();
    }
  }

  Future<void> enterCopyMode({
    required int col,
    required int row,
    int gridCols = 80,
  }) async {
    _copyMode = true;
    _selStartCol = col;
    _selStartRow = row;
    _selEndCol = math.min(math.max(0, gridCols - 1), col + 8);
    _selEndRow = row;
    _notify();
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      command: FfiSelectionCommand(
        kind: FfiSelectionKind.word,
        startCol: col,
        startRow: row,
        endCol: col,
        endRow: row,
        rectangle: false,
      ),
    );
  }

  Future<void> updateSelectionStart({required int col, required int row}) {
    _selStartCol = col;
    _selStartRow = row;
    _notify();
    return _syncCellSelection();
  }

  Future<void> updateSelectionEnd({required int col, required int row}) {
    _selEndCol = col;
    _selEndRow = row;
    _notify();
    return _syncCellSelection();
  }

  Future<void> _syncCellSelection() async {
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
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

  Future<void> selectLine() async {
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      command: FfiSelectionCommand(
        kind: FfiSelectionKind.line,
        startCol: _selStartCol,
        startRow: _selStartRow,
        endCol: _selEndCol,
        endRow: _selEndRow,
        rectangle: false,
      ),
    );
  }

  Future<void> selectAll() async {
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      command: const FfiSelectionCommand(
        kind: FfiSelectionKind.all,
        startCol: 0,
        startRow: 0,
        endCol: 0,
        endRow: 0,
        rectangle: false,
      ),
    );
  }

  Future<void> expandSelectionToEndOfLine() async {
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      command: const FfiSelectionCommand(
        kind: FfiSelectionKind.adjust,
        startCol: 0,
        startRow: 0,
        endCol: 0,
        endRow: 0,
        rectangle: false,
        adjust: FfiSelectionAdjust.endOfLine,
      ),
    );
  }

  Future<void> copySelectedText() async {
    final copied = await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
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
      await controller.platform.mediaAndClipboard.writeClipboardText(copied);
    }
    await clearCopyMode();
  }

  Future<void> clearCopyMode() async {
    await controller.client.selectTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      command: const FfiSelectionCommand(
        kind: FfiSelectionKind.clear,
        startCol: 0,
        startRow: 0,
        endCol: 0,
        endRow: 0,
        rectangle: false,
      ),
    );
    _copyMode = false;
    _notify();
  }

  void openSearch() {
    if (_searchOpen) return;
    _searchOpen = true;
    _notify();
  }

  Future<void> closeSearch() async {
    _searchOpen = false;
    _searchState = null;
    _notify();
    await runSearch('');
  }

  Future<void> runSearch(String query) async {
    final trimmed = query.trim();
    final state = await controller.client.searchTerminal(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      query: trimmed.isEmpty ? null : trimmed,
    );
    if (_disposed) return;
    _searchState = state;
    _notify();
  }

  Future<void> stepSearch({required bool forward}) async {
    final res = forward
        ? await controller.client.searchNext(
            machineId: _machineId,
            terminalAddr: _terminalAddr,
          )
        : await controller.client.searchPrev(
            machineId: _machineId,
            terminalAddr: _terminalAddr,
          );
    if (_disposed) return;
    _searchState = res.state;
    _notify();
  }

  Future<FfiLinkHit?> hitTestLink({required int col, required int row}) {
    return controller.client.hitTestTerminalLink(
      machineId: _machineId,
      terminalAddr: _terminalAddr,
      col: col,
      row: row,
    );
  }

  Future<({String machineId, String terminalAddr, String? paneId})>
      openTerminalAddressLink(FfiLinkHit hit) async {
    final targetMachine = hit.terminalMachine ?? _machineId;
    final targetAddr = hit.terminalId ?? hit.rawText;
    final dims = measuredGridSize();
    await controller.showTerminal(
      targetMachine,
      targetAddr,
      cols: dims.cols,
      rows: dims.rows,
    );
    final targetCtx = resolvePaneByTerminal(
      controller.snapshot,
      targetMachine,
      targetAddr,
    );
    if (targetCtx != null) {
      await controller.client.setActivePane(paneId: targetCtx.pane.id);
    }
    return (
      machineId: targetMachine,
      terminalAddr: targetAddr,
      paneId: targetCtx?.pane.id,
    );
  }

  Future<({String machineId, String terminalAddr, String paneId})?>
      switchSiblingPane(List<FfiPaneSnapshot> panes, int delta) async {
    if (panes.length <= 1) return null;
    final idx = panes.indexWhere((p) => p.terminalAddr == _terminalAddr);
    if (idx < 0) return null;
    final nextIdx = (idx + delta) % panes.length;
    final target = panes[nextIdx < 0 ? panes.length - 1 : nextIdx];
    await controller.client.setActivePane(paneId: target.id);
    if (target.terminalAddr == null) return null;
    return (
      machineId: _machineId,
      terminalAddr: target.terminalAddr!,
      paneId: target.id,
    );
  }

  Future<void> pastePickedImage() async {
    final picked = await controller.platform.mediaAndClipboard
        .pickImage(source: ImagePickSource.gallery);
    if (picked != null) {
      await controller.client.pasteTerminalImage(
        machineId: _machineId,
        terminalAddr: _terminalAddr,
        filename: picked.filename,
        bytes: picked.bytes,
        pastePath: true,
      );
    }
  }

  Future<FfiTerminalFrameDelta> scrollToBottom() async {
    cancelFling();
    _queuedScrollLines = 0;
    _verticalScrollRemainder = 0.0;
    _syncScrollPixelOffset();
    final targetMachine = _machineId;
    final targetAddr = _terminalAddr;
    final delta = await controller.client.scrollTerminal(
      machineId: targetMachine,
      terminalAddr: targetAddr,
      command: const FfiScrollCommand(
        kind: FfiScrollKind.bottom,
        value: 0,
      ),
    );
    if (!_disposed &&
        targetMachine == _machineId &&
        targetAddr == _terminalAddr) {
      controller.applyTerminalDelta(
        machineId: targetMachine,
        terminalAddr: targetAddr,
        delta: delta,
      );
      _syncScrollPixelOffset();
    }
    return delta;
  }

  @override
  void dispose() {
    _disposed = true;
    _flingSimulation = null;
    _flingTicker?.dispose();
    _flingTicker = null;
    _settleTimer?.cancel();
    _inputSub?.cancel();
    _lifecycleSub?.cancel();
    controller.snapshotListenable.removeListener(_onSnapshot);
    _viewportOffsetNotifier.dispose();
    if (_directKeyboardActive) {
      unawaited(controller.platform.terminalInputDelegate.unfocus());
    }
    super.dispose();
  }
}

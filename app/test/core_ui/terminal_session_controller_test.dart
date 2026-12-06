import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Offset, Size;

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/terminal/terminal_session_controller.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_anywhere_client.dart';

class _FakeTerminalInputDelegate implements NativeTerminalInputDelegate {
  final StreamController<TerminalInputEvent> _ctrl =
      StreamController<TerminalInputEvent>.broadcast();
  bool focused = false;

  @override
  TerminalInputBackend get backend => TerminalInputBackend.flutter;

  @override
  Stream<TerminalInputEvent> get events => _ctrl.stream;

  void emit(TerminalInputEvent event) => _ctrl.add(event);

  @override
  Future<void> focus() async => focused = true;

  @override
  Future<void> unfocus() async => focused = false;

  @override
  Future<void> dispose() => _ctrl.close();
}

class _RecordingTerminalClient extends FakeAnywhereClient {
  _RecordingTerminalClient() : super(startWithDemoData: true);

  final List<({String machineId, String terminalAddr, FfiAttachMode mode, int cols, int rows})>
      attaches = <({String machineId, String terminalAddr, FfiAttachMode mode, int cols, int rows})>[];
  final List<FfiAttachMode> setModes = <FfiAttachMode>[];
  final List<({int cols, int rows, int cellWidthPx, int cellHeightPx})>
      resizes = <({int cols, int rows, int cellWidthPx, int cellHeightPx})>[];
  final List<List<int>> sentBytes = <List<int>>[];
  final List<FfiKeyInput> sentKeyEvents = <FfiKeyInput>[];
  final List<FfiScrollCommand> scrollCommands = <FfiScrollCommand>[];
  Completer<FfiTerminalFrameDelta>? holdNextScroll;
  FfiTerminalFrameDelta? nextScrollDelta;
  final List<FfiSelectionCommand> selectionCommands = <FfiSelectionCommand>[];
  final List<String?> searchQueries = <String?>[];
  int searchNextCalls = 0;
  int searchPrevCalls = 0;
  bool failNextAttach = false;
  Completer<void>? holdForegroundResume;
  Completer<void>? foregroundResumeStarted;

  @override
  Future<void> appLifecycleChanged({required FfiLifecycleInput state}) async {
    if (state == FfiLifecycleInput.foregroundActive &&
        holdForegroundResume != null) {
      final gate = holdForegroundResume!;
      holdForegroundResume = null;
      if (foregroundResumeStarted != null &&
          !foregroundResumeStarted!.isCompleted) {
        foregroundResumeStarted!.complete();
      }
      await gate.future;
    }
    await super.appLifecycleChanged(state: state);
  }

  @override
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) {
    attaches.add((machineId: machineId, terminalAddr: terminalAddr, mode: mode, cols: cols, rows: rows));
    if (failNextAttach) {
      failNextAttach = false;
      return Future<FfiTerminalFrame>.error(StateError('machine offline'));
    }
    return super.attachTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      mode: mode,
      cols: cols,
      rows: rows,
    );
  }

  @override
  Future<FfiTerminalFrameDelta> setTerminalMode({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) {
    setModes.add(mode);
    return super.setTerminalMode(
      machineId: machineId,
      terminalAddr: terminalAddr,
      mode: mode,
      cols: cols,
      rows: rows,
    );
  }

  @override
  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  }) {
    resizes.add((
      cols: cols,
      rows: rows,
      cellWidthPx: cellWidthPx,
      cellHeightPx: cellHeightPx,
    ));
    return super.resizeTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      cols: cols,
      rows: rows,
      cellWidthPx: cellWidthPx,
      cellHeightPx: cellHeightPx,
    );
  }

  @override
  Future<void> sendTerminalBytes({
    required String machineId,
    required String terminalAddr,
    required List<int> bytes,
  }) async {
    sentBytes.add(bytes);
  }

  @override
  Future<Uint8List> sendTerminalKeyEvent({
    required String machineId,
    required String terminalAddr,
    required FfiKeyInput input,
  }) async {
    sentKeyEvents.add(input);
    return super.sendTerminalKeyEvent(
      machineId: machineId,
      terminalAddr: terminalAddr,
      input: input,
    );
  }

  @override
  Future<FfiTerminalFrameDelta> scrollTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiScrollCommand command,
  }) async {
    scrollCommands.add(command);
    final held = holdNextScroll;
    if (held != null) {
      holdNextScroll = null;
      return held.future;
    }
    return nextScrollDelta ??
        super.scrollTerminal(
          machineId: machineId,
          terminalAddr: terminalAddr,
          command: command,
        );
  }

  @override
  Future<String?> selectTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiSelectionCommand command,
  }) {
    selectionCommands.add(command);
    return super.selectTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      command: command,
    );
  }

  @override
  Future<FfiSearchState> searchTerminal({
    required String machineId,
    required String terminalAddr,
    String? query,
  }) {
    searchQueries.add(query);
    return super.searchTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      query: query,
    );
  }

  @override
  Future<FfiSearchStepResult> searchNext({
    required String machineId,
    required String terminalAddr,
  }) {
    searchNextCalls++;
    return super.searchNext(machineId: machineId, terminalAddr: terminalAddr);
  }

  @override
  Future<FfiSearchStepResult> searchPrev({
    required String machineId,
    required String terminalAddr,
  }) {
    searchPrevCalls++;
    return super.searchPrev(machineId: machineId, terminalAddr: terminalAddr);
  }
}

void main() {
  late _RecordingTerminalClient client;
  late _FakeTerminalInputDelegate ime;
  late PlatformServices platform;
  late AnywhereController controller;
  late TerminalSessionController session;

  setUp(() async {
    client = _RecordingTerminalClient();
    ime = _FakeTerminalInputDelegate();
    platform = PlatformServices(
      credentialVault: InMemoryCredentialVault(),
      lifecycleBridge: AppLifecycleBridge(attachObserver: false),
      networkMonitor: FakeNetworkMonitor(),
      mediaAndClipboard: FakeMediaAndClipboardBridge(),
      soundAlertPlayer: FakeSoundAlertPlayer(),
      terminalInputDelegate: ime,
      speechDictation: FakeSpeechDictationBridge(),
    );
    controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    session = TerminalSessionController(
      controller: controller,
      machineId: FakeAnywhereClient.demoMachineId,
      terminalAddr: 't1',
    );
  });

  tearDown(() async {
    session.dispose();
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  test('opens fitted to the phone once its size is measured, and can switch to observe and back', () async {
    // Nothing is attached before the view has measured itself.
    await session.attach();
    expect(client.attaches, isEmpty);

    session.updateViewportSize(const Size(400, 720));
    session.updateCellMetrics(8.0, 20.0);
    await Future<void>.delayed(Duration.zero);
    expect(client.attaches, hasLength(1));
    expect(client.attaches.single.mode, FfiAttachMode.fitPhone);
    expect((client.attaches.single.cols, client.attaches.single.rows), (50, 36));
    expect(session.attachMode, FfiAttachMode.fitPhone);
    expect(client.resizes, isEmpty, reason: 'the attach already carries the measured size');

    // Metrics that change after attaching resize the Terminal.
    session.updateCellMetrics(10.0, 20.0);
    await Future<void>.delayed(Duration.zero);
    expect(client.resizes.last, (cols: 40, rows: 36, cellWidthPx: 10, cellHeightPx: 20));
    session.updateCellMetrics(8.0, 20.0);
    await Future<void>.delayed(Duration.zero);

    // Observe keeps the remote size and pans horizontally.
    await session.toggleAttachMode();
    expect(session.attachMode, FfiAttachMode.observer);
    expect(client.setModes, <FfiAttachMode>[FfiAttachMode.observer]);
    session.beginGesture(const Offset(100, 100));
    session.updateGesture(
      localFocalPoint: const Offset(-200, 100),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 550.0,
    );
    expect(session.panOffsetX, 150.0);

    // Back to Fit Phone resets pan and sends the measured size.
    await session.toggleAttachMode();
    expect(session.attachMode, FfiAttachMode.fitPhone);
    expect(session.panOffsetX, 0.0);
    expect(client.resizes.last, (cols: 50, rows: 36, cellWidthPx: 8, cellHeightPx: 20));

    // Switching target resets copy mode, search, and pan, and attaches new terminal.
    session.openSearch();
    await session.enterCopyMode(col: 2, row: 1, gridCols: 50);
    await session.switchTarget(FakeAnywhereClient.demoMachineId, 't2');
    expect(session.terminalAddr, 't2');
    expect(session.searchOpen, isFalse);
    expect(session.copyMode, isFalse);
    expect(client.attaches.last.terminalAddr, 't2');
  });

  test('a viewport that keeps changing (the keyboard sliding in) resizes the Terminal once it settles', () async {
    await session.attach();
    session.updateViewportSize(const Size(400, 720));
    session.updateCellMetrics(8.0, 20.0);
    await Future<void>.delayed(Duration.zero);
    expect(client.attaches, hasLength(1));

    for (final h in <double>[680, 600, 520, 460, 440]) {
      session.updateViewportSize(Size(400, h));
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    expect(client.resizes, isEmpty, reason: 'no resize per animation frame');

    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(client.resizes, <({int cols, int rows, int cellWidthPx, int cellHeightPx})>[
      (cols: 50, rows: 22, cellWidthPx: 8, cellHeightPx: 20),
    ]);
  });

  test('a Terminal left in the background is attached again, at its size, when the app returns', () async {
    session.updateViewportSize(const Size(400, 720));
    session.updateCellMetrics(8.0, 20.0);
    await session.attach();
    expect(client.attaches, hasLength(1));

    platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.paused);
    await Future<void>.delayed(Duration.zero);
    expect(client.attaches, hasLength(1));

    platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(client.attaches, hasLength(2));
    expect(client.attaches.last.mode, FfiAttachMode.fitPhone);
    expect((client.attaches.last.cols, client.attaches.last.rows), (50, 36));
  });

  test('a Terminal is attached again once its Machine reconnects', () async {
    session.updateViewportSize(const Size(400, 720));
    await session.attach();
    expect(client.attaches, hasLength(1));
    // Let the controller's snapshot subscription start.
    await Future<void>.delayed(const Duration(milliseconds: 5));

    client.setMachineState(FakeAnywhereClient.demoMachineId, FfiMachineConnectionState.degraded);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(client.attaches, hasLength(1));

    client.setMachineState(FakeAnywhereClient.demoMachineId, FfiMachineConnectionState.connected);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(client.attaches, hasLength(2));

    client.setMachineState(FakeAnywhereClient.demoMachineId, FfiMachineConnectionState.connected);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(client.attaches, hasLength(2), reason: 'only a reconnect attaches again');
  });

  test('a Terminal not attached yet is not attached by the app returning', () async {
    platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.paused);
    platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.resumed);
    await Future<void>.delayed(Duration.zero);
    expect(client.attaches, isEmpty);
  });

  test(
    'a Terminal whose initial attach failed while offline attaches once its Machine reconnects or resumes',
    () async {
      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.suspended,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      client.failNextAttach = true;
      session.updateViewportSize(const Size(400, 720));
      await session.attach();
      expect(client.attaches, hasLength(1));

      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.connected,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(client.attaches, hasLength(2));
    },
  );

  test(
    'waits to reattach until foregroundActive lifecycle sync completes',
    () async {
      session.updateViewportSize(const Size(400, 720));
      session.updateCellMetrics(8.0, 20.0);
      await session.attach();
      expect(client.attaches, hasLength(1));

      platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(Duration.zero);

      final gate = Completer<void>();
      final started = Completer<void>();
      client.holdForegroundResume = gate;
      client.foregroundResumeStarted = started;

      platform.lifecycleBridge.handleAppLifecycleState(
        AppLifecycleState.resumed,
      );
      await started.future.timeout(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(
        client.attaches,
        hasLength(1),
        reason: 'attach must wait until appLifecycleChanged completes',
      );

      gate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(client.attaches, hasLength(2));
    },
  );

  test(
    'switchTarget to a disconnected Machine tracks its state and reattaches when it connects',
    () async {
      session.updateViewportSize(const Size(400, 720));
      await session.attach();
      expect(client.attaches, hasLength(1));
      await Future<void>.delayed(const Duration(milliseconds: 5));

      client.setMachineState(
        'machine-b',
        FfiMachineConnectionState.disconnected,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(
        controller.snapshot!.machines
            .where((m) => m.machineId == 'machine-b')
            .single
            .state,
        FfiMachineConnectionState.disconnected,
      );

      client.failNextAttach = true;
      await session.switchTarget('machine-b', 't9');
      expect(client.attaches, hasLength(2));
      expect(client.attaches.last.machineId, 'machine-b');

      client.setMachineState(
        'machine-b',
        FfiMachineConnectionState.connected,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(client.attaches, hasLength(3));
      expect(client.attaches.last.machineId, 'machine-b');
      expect(client.attaches.last.terminalAddr, 't9');
    },
  );

  test('a keyboard the system hid turns the direct keyboard off, so the next tap shows it again', () async {
    await session.toggleDirectKeyboard();
    expect(session.directKeyboardActive, isTrue);

    session.updateKeyboardInset(0);
    expect(session.directKeyboardActive, isTrue, reason: 'the keyboard has not appeared yet');

    session.updateKeyboardInset(320);
    session.updateKeyboardInset(0);
    await Future<void>.delayed(Duration.zero);
    expect(session.directKeyboardActive, isFalse);
    expect(ime.focused, isFalse);

    await session.toggleDirectKeyboard();
    expect(session.directKeyboardActive, isTrue);
    expect(ime.focused, isTrue);
  });

  test('a tap on the input shows the keyboard, except while observing or writing in the compose card', () async {
    await session.toggleAttachMode();
    await session.showDirectKeyboard();
    expect(session.directKeyboardActive, isFalse);

    await session.toggleAttachMode();
    await session.toggleCompose();
    await session.showDirectKeyboard();
    expect(session.directKeyboardActive, isFalse);
    expect(session.composeOpen, isTrue);

    session.closeCompose();
    await session.showDirectKeyboard();
    expect(session.directKeyboardActive, isTrue);
    expect(ime.focused, isTrue);
  });

  test('routes direct IME events only while direct keyboard is active and coordinates with compose', () async {
    // Ignored while inactive.
    ime.emit(const TerminalInputEvent.commitText('ignored'));
    await Future<void>.delayed(Duration.zero);
    expect(client.sentBytes, isEmpty);

    await session.toggleCompose();
    expect(session.composeOpen, isTrue);

    // Activating direct keyboard closes compose and focuses delegate.
    await session.toggleDirectKeyboard();
    expect(session.directKeyboardActive, isTrue);
    expect(session.composeOpen, isFalse);
    expect(ime.focused, isTrue);

    ime.emit(const TerminalInputEvent.commitText('ls -la'));
    ime.emit(const TerminalInputEvent.deleteBackward(2));
    ime.emit(const TerminalInputEvent.keyEvent(key: 'enter', isDown: true));
    await Future<void>.delayed(Duration.zero);

    expect(client.sentBytes.map(utf8.decode), <String>['ls -la']);
    expect(client.sentKeyEvents.map((e) => e.key), <String>[
      'backspace',
      'backspace',
      'enter',
    ]);

    // Opening compose unfocuses direct keyboard.
    await session.toggleCompose();
    expect(session.directKeyboardActive, isFalse);
    expect(session.composeOpen, isTrue);
    expect(ime.focused, isFalse);
  });

  test('clamps pinch zoom and accumulates fractional vertical scroll respecting scrollSpeed', () async {
    session.updateViewportSize(const Size(390, 620));
    session.updateCellMetrics(8.0, 20.0);
    await client.updatePreferences(
      prefs: controller.snapshot!.preferences.copyWith(scrollSpeed: 2.0),
    );
    await Future<void>.delayed(Duration.zero);

    // Pinch zoom clamps strictly within 0.65..2.2.
    session.beginGesture(const Offset(100, 100));
    session.updateGesture(
      localFocalPoint: const Offset(100, 100),
      pointerCount: 2,
      scale: 4.0,
      contentWidth: 960.0,
    );
    expect(session.zoomScale, 2.2);

    session.beginGesture(const Offset(100, 100));
    session.updateGesture(
      localFocalPoint: const Offset(100, 100),
      pointerCount: 2,
      scale: 0.1,
      contentWidth: 960.0,
    );
    expect(session.zoomScale, 0.65);

    // Two small vertical drags accumulate across frames until exceeding cellHeight (20px) with 2.0x speed.
    session.beginGesture(const Offset(50, 100));
    session.updateGesture(
      localFocalPoint: const Offset(50, 106), // +6 * 2.0 = 12px (< 20px, no scroll yet)
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(client.scrollCommands, isEmpty);

    session.updateGesture(
      localFocalPoint: const Offset(50, 112), // +6 * 2.0 = +12 -> 24px -> 1 line (rem 4px)
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(client.scrollCommands, hasLength(1));
    expect(client.scrollCommands.single.kind, FfiScrollKind.delta);
    expect(client.scrollCommands.single.value, -1);
  });

  test('manages Copy Mode handles, clipboard copy, search stepping, and sibling pane wrap-around', () async {
    await session.enterCopyMode(col: 76, row: 3, gridCols: 80);
    expect(session.copyMode, isTrue);
    expect(session.selStartCol, 76);
    expect(session.selEndCol, 79); // clamped to gridCols - 1
    expect(client.selectionCommands.last.kind, FfiSelectionKind.word);

    await session.updateSelectionEnd(col: 79, row: 4);
    expect(session.selEndRow, 4);
    expect(client.selectionCommands.last.kind, FfiSelectionKind.cells);

    await session.copySelectedText();
    expect(session.copyMode, isFalse);
    final fakeMedia = platform.mediaAndClipboard as FakeMediaAndClipboardBridge;
    expect(fakeMedia.clipboardText, 'Claude Code · lumen-api (main)');

    session.openSearch();
    await session.runSearch('retry');
    expect(session.searchState?.totalMatches, 1);
    await session.stepSearch(forward: true);
    await session.stepSearch(forward: false);
    expect(client.searchNextCalls, 1);
    expect(client.searchPrevCalls, 1);

    await session.closeSearch();
    expect(session.searchOpen, isFalse);
    expect(client.searchQueries.last, isNull);

    // Sibling pane wrap-around cycling across demo tab's 3 panes (t1 -> t2, t1 -1 -> t3).
    final panes = controller.snapshot!.spaces.first.tabs.first.panes;
    final next = await session.switchSiblingPane(panes, 1);
    expect(next?.terminalAddr, 't2');

    final prev = await session.switchSiblingPane(panes, -1);
    expect(prev?.terminalAddr, 't3');
  });

  test('accumulates sub-half-pixel vertical drags without dropping them', () async {
    session.updateViewportSize(const Size(390, 620));
    session.updateCellMetrics(8.0, 20.0);

    session.beginGesture(const Offset(50, 100));
    for (var i = 1; i <= 50; i++) {
      session.updateGesture(
        localFocalPoint: Offset(50, 100 + i * 0.4), // 50 * 0.4 = 20px -> 1 line
        pointerCount: 1,
        scale: 1.0,
        contentWidth: 390.0,
      );
    }
    await Future<void>.delayed(Duration.zero);

    expect(client.scrollCommands, hasLength(1));
    expect(client.scrollCommands.single.kind, FfiScrollKind.delta);
    expect(client.scrollCommands.single.value, -1);
  });

  test('coalesces vertical scroll deltas while a scroll request is in flight', () async {
    session.updateViewportSize(const Size(390, 620));
    session.updateCellMetrics(8.0, 20.0);

    final pending = Completer<FfiTerminalFrameDelta>();
    client.holdNextScroll = pending;

    session.beginGesture(const Offset(50, 100));
    // First drag crosses 1 line and starts the first in-flight scroll.
    session.updateGesture(
      localFocalPoint: const Offset(50, 120),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(client.scrollCommands, hasLength(1));
    expect(client.scrollCommands.single.value, -1);

    // Three more single-line drags arrive before the first call completes.
    session.updateGesture(
      localFocalPoint: const Offset(50, 140),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    session.updateGesture(
      localFocalPoint: const Offset(50, 160),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    session.updateGesture(
      localFocalPoint: const Offset(50, 180),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    // Still only 1 in-flight call.
    expect(client.scrollCommands, hasLength(1));

    // Completing the first call flushes the queued 3 lines as one batched call.
    final resolvedDelta = await FakeAnywhereClient(startWithDemoData: true).scrollTerminal(
      machineId: FakeAnywhereClient.demoMachineId,
      terminalAddr: 't1',
      command: const FfiScrollCommand(kind: FfiScrollKind.delta, value: -1),
    );
    pending.complete(resolvedDelta);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(client.scrollCommands, hasLength(2));
    expect(client.scrollCommands[1].value, -3);
  });

  test('tracks sub-cell scrollPixelOffsetY on main screen scrollback, clamps at edges, and keeps it zero on alt screen', () async {
    FfiTerminalFrame frameWith({
      required int scrollOffset,
      required int totalLines,
      required bool isAltScreen,
    }) {
      return FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.full,
          cols: 40,
          rows: 20,
          defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
          defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
          cursor: const FfiCursorState(
            visible: true,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.from(scrollOffset),
          totalLines: BigInt.from(totalLines),
          isAltScreen: isAltScreen,
          imagePlacementsGeneration: BigInt.zero,
          imagePlacements: const <FfiImagePlacement>[],
          kittyFrames: const <FfiKittyImageFrame>[],
          removedImageIds: Uint32List(0),
        ),
        clipboardWrites: const <FfiClipboardWriteEvent>[],
        notifications: const <FfiDesktopNotification>[],
        bellCount: BigInt.zero,
        streamClosed: false,
      );
    }

    session.updateViewportSize(const Size(390, 400));
    session.updateCellMetrics(8.0, 20.0);

    // Main screen in the middle of scrollback: sub-cell drag moves pixel offset 1:1.
    client.emitTerminalFrame(frameWith(scrollOffset: 30, totalLines: 100, isAltScreen: false));
    await Future<void>.delayed(Duration.zero);

    session.beginGesture(const Offset(50, 100));
    session.updateGesture(
      localFocalPoint: const Offset(50, 110),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(session.scrollPixelOffsetY, closeTo(10.0, 0.01));

    // Clamped at the top edge (scrollOffset == 0) when dragging further down.
    client.emitTerminalFrame(frameWith(scrollOffset: 0, totalLines: 100, isAltScreen: false));
    await Future<void>.delayed(Duration.zero);
    session.beginGesture(const Offset(50, 100));
    session.updateGesture(
      localFocalPoint: const Offset(50, 110),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(session.scrollPixelOffsetY, 0.0);

    // Clamped at the bottom edge (scrollOffset + rows == totalLines) when dragging up.
    client.emitTerminalFrame(frameWith(scrollOffset: 80, totalLines: 100, isAltScreen: false));
    await Future<void>.delayed(Duration.zero);
    session.beginGesture(const Offset(50, 100));
    session.updateGesture(
      localFocalPoint: const Offset(50, 90),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(session.scrollPixelOffsetY, 0.0);

    // Alternate screen never shifts the fixed canvas vertically.
    client.emitTerminalFrame(frameWith(scrollOffset: 30, totalLines: 100, isAltScreen: true));
    await Future<void>.delayed(Duration.zero);
    session.beginGesture(const Offset(50, 100));
    session.updateGesture(
      localFocalPoint: const Offset(50, 110),
      pointerCount: 1,
      scale: 1.0,
      contentWidth: 390.0,
    );
    expect(session.scrollPixelOffsetY, 0.0);
  });

  test(
    'flings with friction after a swipe, coasts gentler on alt screen, stops on touch or edges, and skips fling on pinch or disableAnimations',
    () async {
      FfiTerminalFrame frameWith({
        required int scrollOffset,
        required int totalLines,
        required bool isAltScreen,
      }) {
        return FfiTerminalFrame(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
          isThumbnail: false,
          delta: FfiTerminalFrameDelta(
            dirty: FfiDirtyKind.full,
            cols: 40,
            rows: 20,
            defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
            defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
            cursor: const FfiCursorState(
              visible: true,
              blinking: false,
              passwordInput: false,
              style: FfiCursorStyle.block,
              wideTail: false,
            ),
            dirtyRows: const <FfiDirtyRow>[],
            hyperlinks: const <String>[],
            selectionRanges: const <FfiSelectionRange>[],
            searchMatches: const <FfiSearchHighlight>[],
            scrollOffset: BigInt.from(scrollOffset),
            totalLines: BigInt.from(totalLines),
            isAltScreen: isAltScreen,
            imagePlacementsGeneration: BigInt.zero,
            imagePlacements: const <FfiImagePlacement>[],
            kittyFrames: const <FfiKittyImageFrame>[],
            removedImageIds: Uint32List(0),
          ),
          clipboardWrites: const <FfiClipboardWriteEvent>[],
          notifications: const <FfiDesktopNotification>[],
          bellCount: BigInt.zero,
          streamClosed: false,
        );
      }

      void setFrameState({
        required int scrollOffset,
        required int totalLines,
        required bool isAltScreen,
      }) {
        final frame = frameWith(
          scrollOffset: scrollOffset,
          totalLines: totalLines,
          isAltScreen: isAltScreen,
        );
        client.nextScrollDelta = frame.delta;
        client.emitTerminalFrame(frame);
      }

      session.updateViewportSize(const Size(390, 400));
      session.updateCellMetrics(8.0, 20.0);
      setFrameState(scrollOffset: 80, totalLines: 200, isAltScreen: false);
      await Future<void>.delayed(Duration.zero);

      // Pinch gesture never triggers a vertical fling on release.
      session.beginGesture(const Offset(50, 100));
      session.updateGesture(
        localFocalPoint: const Offset(50, 100),
        pointerCount: 2,
        scale: 1.4,
        contentWidth: 390.0,
      );
      session.endGesture(velocityY: 2000.0);
      expect(session.isFlinging, isFalse);

      // Reduced motion disables fling coasting.
      session.beginGesture(const Offset(50, 100));
      session.endGesture(velocityY: 2000.0, disableAnimations: true);
      expect(session.isFlinging, isFalse);

      // Main-screen flick coasts over multiple frames until stopped by friction.
      session.beginGesture(const Offset(50, 100));
      session.endGesture(velocityY: 2400.0);
      expect(session.isFlinging, isTrue);

      for (var ms = 16; ms <= 2500 && session.isFlinging; ms += 16) {
        session.stepFling(Duration(milliseconds: ms));
        await Future<void>.delayed(Duration.zero);
      }
      expect(session.isFlinging, isFalse);
      final mainScreenLines = client.scrollCommands
          .where((c) => c.kind == FfiScrollKind.delta)
          .fold<int>(0, (sum, c) => sum + c.value.abs());
      expect(mainScreenLines, greaterThan(30));

      // Alt screen uses gentler fling coasting for remote full-screen programs.
      client.scrollCommands.clear();
      setFrameState(scrollOffset: 0, totalLines: 20, isAltScreen: true);
      await Future<void>.delayed(Duration.zero);
      session.beginGesture(const Offset(50, 100));
      session.endGesture(velocityY: 2400.0);
      expect(session.isFlinging, isTrue);
      for (var ms = 16; ms <= 2500 && session.isFlinging; ms += 16) {
        session.stepFling(Duration(milliseconds: ms));
        await Future<void>.delayed(Duration.zero);
      }
      final altScreenLines = client.scrollCommands
          .where((c) => c.kind == FfiScrollKind.delta)
          .fold<int>(0, (sum, c) => sum + c.value.abs());
      expect(altScreenLines, greaterThan(5));
      expect(altScreenLines, lessThan(mainScreenLines));

      // Touching down arrests an active fling immediately and reports true.
      setFrameState(scrollOffset: 80, totalLines: 200, isAltScreen: false);
      await Future<void>.delayed(Duration.zero);
      session.beginGesture(const Offset(50, 100));
      session.endGesture(velocityY: 2400.0);
      expect(session.isFlinging, isTrue);
      expect(session.cancelFling(), isTrue);
      expect(session.isFlinging, isFalse);
      expect(session.cancelFling(), isFalse);

      // Hitting the top of scrollback stops a downward fling immediately.
      setFrameState(scrollOffset: 0, totalLines: 200, isAltScreen: false);
      await Future<void>.delayed(Duration.zero);
      session.beginGesture(const Offset(50, 100));
      session.endGesture(velocityY: 2400.0);
      session.stepFling(const Duration(milliseconds: 16));
      expect(session.isFlinging, isFalse);
    },
  );

  test(
    'resetLayout clears pinch zoom, horizontal pan and Observer mode and refits PTY',
    () async {
      session.updateViewportSize(const Size(390, 400));
      session.updateCellMetrics(8.0, 18.0);
      await session.attach();

      expect(session.isZoomed, isFalse);
      expect(session.isLayoutModified, isFalse);

      // Pinch zoom to 1.5x, switch to observer mode, and pan horizontally.
      session.beginGesture(const Offset(100, 100));
      session.updateGesture(
        localFocalPoint: const Offset(100, 100),
        pointerCount: 2,
        scale: 1.5,
        contentWidth: 900.0,
      );
      session.endGesture(velocityY: 0.0);
      session.updateCellMetrics(12.0, 27.0);
      expect(session.zoomScale, closeTo(1.5, 0.01));
      expect(session.isZoomed, isTrue);
      expect(session.isLayoutModified, isTrue);

      await session.toggleAttachMode();
      expect(session.attachMode, FfiAttachMode.observer);
      session.beginGesture(const Offset(200, 100));
      session.updateGesture(
        localFocalPoint: const Offset(120, 100),
        pointerCount: 1,
        scale: 1.0,
        contentWidth: 900.0,
      );
      expect(session.panOffsetX, greaterThan(0.0));

      client.setModes.clear();
      client.resizes.clear();

      await session.resetLayout();

      expect(session.zoomScale, 1.0);
      expect(session.isZoomed, isFalse);
      expect(session.panOffsetX, 0.0);
      expect(session.attachMode, FfiAttachMode.fitPhone);
      expect(session.isLayoutModified, isFalse);
      expect(client.setModes, <FfiAttachMode>[FfiAttachMode.fitPhone]);
      expect(client.resizes, isNotEmpty);
      expect(client.resizes.last.cols, 48);
      expect(client.resizes.last.rows, 22);

      // Tapping reset again while already at 1.0x fitPhone still forces a PTY refit.
      client.setModes.clear();
      client.resizes.clear();
      await session.resetLayout();
      expect(client.setModes, isEmpty);
      expect(client.resizes, hasLength(1));
      expect(client.resizes.last.cols, 48);
      expect(client.resizes.last.rows, 22);
    },
  );

  test(
    'sub-cell vertical drags and steady Observer pans avoid broad session notifications',
    () async {
      session.updateViewportSize(const Size(390, 400));
      session.updateCellMetrics(8.0, 20.0);
      client.emitTerminalFrame(
        FfiTerminalFrame(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
          isThumbnail: false,
          delta: FfiTerminalFrameDelta(
            dirty: FfiDirtyKind.full,
            cols: 48,
            rows: 20,
            defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
            defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
            cursor: const FfiCursorState(
              visible: false,
              blinking: false,
              passwordInput: false,
              style: FfiCursorStyle.block,
              wideTail: false,
            ),
            dirtyRows: const <FfiDirtyRow>[],
            hyperlinks: const <String>[],
            selectionRanges: const <FfiSelectionRange>[],
            searchMatches: const <FfiSearchHighlight>[],
            scrollOffset: BigInt.from(30),
            totalLines: BigInt.from(120),
            isAltScreen: false,
            imagePlacementsGeneration: BigInt.zero,
            imagePlacements: const <FfiImagePlacement>[],
            kittyFrames: const <FfiKittyImageFrame>[],
            removedImageIds: Uint32List(0),
          ),
          clipboardWrites: const <FfiClipboardWriteEvent>[],
          notifications: const <FfiDesktopNotification>[],
          bellCount: BigInt.zero,
          streamClosed: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      var broadNotifications = 0;
      session.addListener(() => broadNotifications++);

      session.beginGesture(const Offset(50, 100));
      for (var i = 1; i <= 5; i++) {
        session.updateGesture(
          localFocalPoint: Offset(50, 100 + i * 2.0),
          pointerCount: 1,
          scale: 1.0,
          contentWidth: 390.0,
        );
      }
      expect(session.scrollPixelOffsetY, closeTo(10.0, 0.01));
      expect(broadNotifications, 0);

      // Release past half a row (14px of 20px) snaps forward 1 row instead of jumping backward.
      session.updateGesture(
        localFocalPoint: const Offset(50, 114),
        pointerCount: 1,
        scale: 1.0,
        contentWidth: 390.0,
      );
      session.endGesture(velocityY: 0.0);
      await Future<void>.delayed(Duration.zero);
      expect(client.scrollCommands, hasLength(1));
      expect(client.scrollCommands.single.value, -1);

      // In Observer mode, panning horizontally notifies at most once when layout-modified flips.
      await session.toggleAttachMode();
      broadNotifications = 0;
      session.beginGesture(const Offset(200, 100));
      for (var i = 1; i <= 5; i++) {
        session.updateGesture(
          localFocalPoint: Offset(200 - i * 10.0, 100),
          pointerCount: 1,
          scale: 1.0,
          contentWidth: 900.0,
        );
      }
      expect(session.panOffsetX, closeTo(50.0, 0.01));
      expect(broadNotifications, 0);
    },
  );

  test(
    'debounced viewport resize skips no-op grid dimensions and scrollToBottom applies returned delta',
    () async {
      session.updateViewportSize(const Size(390, 400));
      session.updateCellMetrics(8.0, 20.0);
      await session.attach();
      client.resizes.clear();

      // Shrinking by 4px keeps floor(396 / 20) == 19 vs floor(400 / 20) == 20;
      // first test identical grid dims: 400 -> 405 (both floor to 20 rows).
      session.updateViewportSize(const Size(390, 405));
      await Future<void>.delayed(
        TerminalSessionController.viewportSettleDelay +
            const Duration(milliseconds: 50),
      );
      expect(client.resizes, isEmpty);

      // scrollToBottom applies the returned delta immediately without waiting on broadcast.
      final bottomDelta = FfiTerminalFrameDelta(
        dirty: FfiDirtyKind.full,
        cols: 48,
        rows: 20,
        defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
        defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
        cursor: const FfiCursorState(
          visible: true,
          blinking: false,
          passwordInput: false,
          style: FfiCursorStyle.block,
          wideTail: false,
        ),
        dirtyRows: const <FfiDirtyRow>[],
        hyperlinks: const <String>[],
        selectionRanges: const <FfiSelectionRange>[],
        searchMatches: const <FfiSearchHighlight>[],
        scrollOffset: BigInt.from(80),
        totalLines: BigInt.from(100),
        isAltScreen: false,
        imagePlacementsGeneration: BigInt.zero,
        imagePlacements: const <FfiImagePlacement>[],
        kittyFrames: const <FfiKittyImageFrame>[],
        removedImageIds: Uint32List(0),
      );
      client.nextScrollDelta = bottomDelta;
      await session.scrollToBottom();
      expect(
        controller.activeFrameFor(FakeAnywhereClient.demoMachineId, 't1')?.delta.scrollOffset,
        BigInt.from(80),
      );
    },
  );
}

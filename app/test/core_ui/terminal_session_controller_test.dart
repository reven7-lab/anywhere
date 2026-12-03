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
  final List<FfiSelectionCommand> selectionCommands = <FfiSelectionCommand>[];
  final List<String?> searchQueries = <String?>[];
  int searchNextCalls = 0;
  int searchPrevCalls = 0;

  @override
  Future<FfiTerminalFrame> attachTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) {
    attaches.add((machineId: machineId, terminalAddr: terminalAddr, mode: mode, cols: cols, rows: rows));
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
  }) {
    scrollCommands.add(command);
    return super.scrollTerminal(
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
}

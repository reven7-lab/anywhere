import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import 'package:anywhere/l10n/l10n.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FilesSpyRouter extends AnywhereRouter {
  _FilesSpyRouter({
    required super.controller,
    required this.onOpenFiles,
  }) : super(onOpenTerminal: (_, _, _) {});

  final void Function(String? highlightFilePath, int? highlightLine) onOpenFiles;

  @override
  Future<void> openFiles(
    BuildContext context, {
    required String machineId,
    required String rootPath,
    String? highlightFilePath,
    int? highlightLine,
    int? highlightEndLine,
    void Function(String path)? onInsertPath,
  }) async {
    onOpenFiles(highlightFilePath, highlightLine);
  }
}

class _LinkFakeClient extends FakeAnywhereClient {
  _LinkFakeClient() : super(startWithDemoData: true);

  FfiLinkHit? nextLinkHit;
  final List<FfiAttachMode> recordedModes = <FfiAttachMode>[];
  final List<(int, int)> recordedResizes = <(int, int)>[];
  final List<FfiSelectionKind> recordedSelections = <FfiSelectionKind>[];
  final List<String?> recordedSearches = <String?>[];
  int kittyTickCount = 0;

  @override
  Future<FfiTerminalFrameDelta> setTerminalMode({
    required String machineId,
    required String terminalAddr,
    required FfiAttachMode mode,
    required int cols,
    required int rows,
  }) async {
    recordedModes.add(mode);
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
  }) async {
    recordedResizes.add((cols, rows));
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
  Future<FfiLinkHit?> hitTestTerminalLink({
    required String machineId,
    required String terminalAddr,
    required int col,
    required int row,
  }) async =>
      nextLinkHit;

  @override
  Future<String?> selectTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiSelectionCommand command,
  }) async {
    recordedSelections.add(command.kind);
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
  }) async {
    recordedSearches.add(query);
    return super.searchTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      query: query,
    );
  }

  @override
  Future<FfiKittyTickResult> tickKittyAnimations({
    required BigInt nowMs,
  }) async {
    kittyTickCount++;
    return super.tickKittyAnimations(nowMs: nowMs);
  }
}

FfiTerminalFrame _frameWithStyledRowsAndKitty() {
  return FfiTerminalFrame(
    machineId: FakeAnywhereClient.demoMachineId,
    terminalAddr: 't1',
    isThumbnail: false,
    delta: FfiTerminalFrameDelta(
      dirty: FfiDirtyKind.full,
      cols: 120,
      rows: 36,
      defaultFg: const FfiRgb(r: 230, g: 233, b: 239),
      defaultBg: const FfiRgb(r: 40, g: 44, b: 52),
      cursorColor: const FfiRgb(r: 126, g: 166, b: 255),
      cursor: const FfiCursorState(
        visible: true,
        blinking: false,
        passwordInput: false,
        style: FfiCursorStyle.block,
        viewportCol: 4,
        viewportRow: 1,
        wideTail: false,
      ),
      dirtyRows: const <FfiDirtyRow>[
        FfiDirtyRow(
          y: 0,
          wrapped: false,
          runs: <FfiStyledRun>[
            FfiStyledRun(
              startCol: 0,
              colWidth: 16,
              text: 'src/retry.py:42 ',
              style: FfiCellStyle(
                fg: FfiRgb(r: 245, g: 158, b: 11),
                bg: FfiRgb(r: 28, g: 31, b: 38),
                underlineColor: FfiRgb(r: 245, g: 158, b: 11),
                underline: FfiUnderlineStyle.curly,
                bold: true,
                italic: false,
                faint: false,
                blink: false,
                inverse: false,
                invisible: false,
                strikethrough: false,
                overline: false,
              ),
              hyperlinkId: 0,
              wide: false,
              grapheme: false,
            ),
            FfiStyledRun(
              startCol: 16,
              colWidth: 4,
              text: '中文',
              style: FfiCellStyle(
                underline: FfiUnderlineStyle.double,
                bold: false,
                italic: true,
                faint: false,
                blink: false,
                inverse: false,
                invisible: false,
                strikethrough: true,
                overline: true,
              ),
              wide: true,
              grapheme: false,
            ),
          ],
        ),
      ],
      hyperlinks: const <String>['https://herdr.dev'],
      selectionRanges: const <FfiSelectionRange>[
        FfiSelectionRange(row: 0, startCol: 0, endCol: 11),
      ],
      searchMatches: const <FfiSearchHighlight>[
        FfiSearchHighlight(row: 0, startCol: 4, endCol: 9, isSelected: true),
      ],
      scrollOffset: BigInt.zero,
      totalLines: BigInt.from(36),
      isAltScreen: false,
      imagePlacementsGeneration: BigInt.from(1),
      imagePlacements: <FfiImagePlacement>[
        FfiImagePlacement(
          imageId: 7,
          imageGeneration: BigInt.from(1),
          placementId: 1,
          kind: FfiKittyPlacementKind.fixed,
          layer: FfiImageLayer.aboveText,
          z: 1,
          viewportCol: 0,
          viewportRow: 2,
          gridCols: 6,
          gridRows: 3,
          cellOffsetX: 0,
          cellOffsetY: 0,
          pixelWidth: 0,
          pixelHeight: 0,
          sourceX: 0,
          sourceY: 0,
          sourceWidth: 0,
          sourceHeight: 0,
        ),
      ],
      kittyFrames: <FfiKittyImageFrame>[
        FfiKittyImageFrame(
          imageId: 7,
          generation: BigInt.from(1),
          width: 2,
          height: 2,
          rgba: Uint8List.fromList(<int>[
            255, 0, 0, 255, 0, 255, 0, 255,
            0, 0, 255, 255, 255, 255, 0, 255,
          ]),
        ),
      ],
      removedImageIds: Uint32List(0),
    ),
    clipboardWrites: const <FfiClipboardWriteEvent>[],
    notifications: const <FfiDesktopNotification>[],
    bellCount: BigInt.zero,
    streamClosed: false,
  );
}

FfiDirtyRow _row(int y, String text, {bool wrapped = false, FfiRgb? bg}) => FfiDirtyRow(
      y: y,
      wrapped: wrapped,
      runs: <FfiStyledRun>[
        FfiStyledRun(
          startCol: 0,
          colWidth: text.length,
          text: text,
          style: FfiCellStyle(
            bg: bg,
            underline: FfiUnderlineStyle.none,
            bold: false,
            italic: false,
            faint: false,
            blink: false,
            inverse: false,
            invisible: false,
            strikethrough: false,
            overline: false,
          ),
          wide: false,
          grapheme: false,
        ),
      ],
    );

Map<int, FfiDirtyRow> _rows(List<FfiDirtyRow> rows) => <int, FfiDirtyRow>{for (final r in rows) r.y: r};

void main() {
  test('the input area is the cursor row, the rows that continue into it, and one row either side', () {
    // A shell prompt below some output.
    final shell = _rows(<FfiDirtyRow>[
      _row(0, 'total 8'),
      _row(1, 'README.md'),
      _row(2, r'dev@box:~$ echo a very long command that', wrapped: true),
      _row(3, ' wraps onto a second line'),
    ]);
    expect(<int>[for (var y = 0; y < 6; y++) if (rowIsInInput(shell, 3, y)) y], <int>[1, 2, 3, 4]);

    // A boxed agent input with two typed lines and a status bar below.
    final boxed = _rows(<FfiDirtyRow>[
      _row(4, 'assistant: done'),
      _row(5, '╭──────────────╮'),
      _row(6, '│ first line   │'),
      _row(7, '│ second line  │'),
      _row(8, '╰──────────────╯'),
      _row(9, '~/project  model'),
    ]);
    expect(<int>[for (var y = 0; y < 11; y++) if (rowIsInInput(boxed, 7, y)) y], <int>[5, 6, 7, 8]);

    // An input drawn as a shaded block.
    const shade = FfiRgb(r: 40, g: 40, b: 40);
    final shaded = _rows(<FfiDirtyRow>[
      _row(10, 'Ran tests'),
      _row(11, '', bg: shade),
      _row(12, '› fix the bug', bg: shade),
      _row(13, '  and add a test', bg: shade),
      _row(14, '', bg: shade),
      _row(15, '100% context left'),
    ]);
    expect(<int>[for (var y = 9; y < 17; y++) if (rowIsInInput(shaded, 13, y)) y], <int>[10, 11, 12, 13, 14]);

    // Scrolled back: the cursor is not on screen.
    expect(rowIsInInput(shell, null, 3), isFalse);
  });
  testWidgets(
    'TerminalCanvasView paints dirty rows, Kitty RGBA8888 image overlay, and isolates repaints',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      final frame = _frameWithStyledRowsAndKitty();
      client.emitTerminalFrame(frame);
      await tester.pump();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: SizedBox(
              width: 390,
              height: 600,
              child: TerminalCanvasView(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      final renderBox = tester.renderObject<TerminalCanvasRenderBox>(
        find.byType(TerminalCanvasLeaf),
      );
      expect(renderBox.gridCols, 120);
      expect(renderBox.gridRows, 36);
      expect(renderBox.cachedRowCount, 1);
      expect(
        find.ancestor(
          of: find.byType(TerminalCanvasLeaf),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'TerminalScreen opens fitted to the phone, toggles Observe and Fit Phone from the menu, search bar, Copy Mode, and clickable file links',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      String? openedFile;
      int? openedLine;

      final router = _FilesSpyRouter(
        controller: controller,
        onOpenFiles: (path, line) {
          openedFile = path;
          openedLine = line;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: AnywhereRouterScope(
              router: router,
              child: TerminalScreen(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts fitted to the phone; the menu offers Observe, then Fit Phone again.
      await tester.tap(find.byTooltip('Terminal actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch to Observe'));
      await tester.pumpAndSettle();
      expect(client.recordedModes, <FfiAttachMode>[FfiAttachMode.observer]);
      final resizesBefore = client.recordedResizes.length;
      await tester.tap(find.byTooltip('Terminal actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch to Fit Phone'));
      await tester.pumpAndSettle();
      expect(client.recordedModes.last, FfiAttachMode.fitPhone);
      expect(client.recordedResizes.length, greaterThan(resizesBefore));

      // Tap clickable remoteFile link -> opens Files viewer at file:line.
      client.nextLinkHit = const FfiLinkHit(
        kind: FfiLinkHitKind.filePath,
        rawText: 'src/retry.py:42',
        filePath: 'src/retry.py',
        line: 42,
        spans: <FfiSelectionRange>[],
      );
      await tester.tap(find.byType(TerminalCanvasLeaf));
      await tester.pumpAndSettle();
      expect(openedFile, 'src/retry.py');
      expect(openedLine, 42);

      // Long-press enters Copy Mode with matte Copy toolbar.
      await tester.longPress(find.byType(TerminalCanvasLeaf));
      await tester.pumpAndSettle();
      expect(client.recordedSelections, contains(FfiSelectionKind.word));
      expect(find.text('Copy'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(client.recordedSelections, contains(FfiSelectionKind.clear));

      // Open overflow menu -> Search -> run search query.
      await tester.tap(find.byTooltip('Terminal actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'retry');
      await tester.pumpAndSettle();
      expect(client.recordedSearches, contains('retry'));

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'while the keyboard slides in, the terminal stays anchored to its bottom row so the prompt stays visible',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      Widget screen(double keyboard) => MaterialApp(
            theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(390, 844),
                viewInsets: EdgeInsets.only(bottom: keyboard),
              ),
              child: TerminalScreen(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
              ),
            ),
          );
      await tester.pumpWidget(screen(0));
      await tester.pumpAndSettle();

      // Mid-animation: the view is shorter than the grid, which is not refitted yet.
      await tester.pumpWidget(screen(300));
      await tester.pump();
      final box = tester.renderObject<TerminalCanvasRenderBox>(find.byType(TerminalCanvasLeaf));
      expect(box.gridRows * box.cellHeight, greaterThan(box.size.height));
      expect(box.cellAtOffset(Offset(0, box.size.height - 1)).row, box.gridRows - 1);
      expect(box.cellAtOffset(Offset.zero).row, greaterThan(0));

      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'tapping the input the cursor sits in shows the keyboard; tapping output above it does not',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: TerminalScreen(
            controller: controller,
            machineId: FakeAnywhereClient.demoMachineId,
            terminalAddr: 't1',
          ),
        ),
      );
      await tester.pumpAndSettle();
      client.emitTerminalFrame(client.frameWithLines(
        FakeAnywhereClient.demoMachineId,
        't1',
        lines: <int, String>{for (var y = 0; y < 10; y++) y: 'output $y', 10: r'dev@box:~$ '},
        dirty: FfiDirtyKind.full,
        cursorRow: 10,
      ));
      await tester.pumpAndSettle();
      bool keyboardOn() => tester.widget<TactileKeyBar>(find.byType(TactileKeyBar)).directKeyboardActive;
      final leaf = find.byType(TerminalCanvasLeaf);
      final box = tester.renderObject<TerminalCanvasRenderBox>(leaf);
      Offset rowCenter(int row) => tester.getTopLeft(leaf) + Offset(40, (row + 0.5) * box.cellHeight - box.rowShift);

      await tester.tapAt(rowCenter(3));
      await tester.pumpAndSettle();
      expect(keyboardOn(), isFalse);

      await tester.tapAt(rowCenter(10));
      await tester.pumpAndSettle();
      expect(keyboardOn(), isTrue);

      await tester.tapAt(rowCenter(10));
      await tester.pumpAndSettle();
      expect(keyboardOn(), isTrue, reason: 'a second tap keeps the keyboard up');

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'a keyboard hidden by back or its own hide key turns the keyboard button off',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: TerminalScreen(
            controller: controller,
            machineId: FakeAnywhereClient.demoMachineId,
            terminalAddr: 't1',
          ),
        ),
      );
      await tester.pumpAndSettle();
      bool keyboardOn() => tester.widget<TactileKeyBar>(find.byType(TactileKeyBar)).directKeyboardActive;

      await tester.tap(find.byKey(const Key('keybar-keyboard-btn')));
      await tester.pump();
      expect(keyboardOn(), isTrue);

      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pump();
      expect(keyboardOn(), isTrue);

      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump();
      expect(keyboardOn(), isFalse);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'the compose card sits above the key bar and the terminal ends above it, so nothing covers the last rows',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: TerminalScreen(
              controller: controller,
              machineId: FakeAnywhereClient.demoMachineId,
              terminalAddr: 't1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rowsBefore = client.recordedResizes.isEmpty ? null : client.recordedResizes.last.$2;

      await tester.tap(find.byKey(const Key('keybar-compose-btn')));
      await tester.pumpAndSettle();

      final terminal = tester.getRect(find.byKey(const Key('terminal-viewport-frame')));
      final compose = tester.getRect(find.byType(FloatingComposeCard));
      final keyBar = tester.getRect(find.byKey(const Key('keybar-strip')));
      expect(terminal.bottom, lessThanOrEqualTo(compose.top));
      expect(compose.bottom, lessThanOrEqualTo(keyBar.top));
      // The Terminal is refitted to the rows still visible.
      expect(client.recordedResizes.last.$2, lessThan(rowsBefore ?? 1 << 30));

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'TerminalScreen pans horizontally in Observer mode without resizing and handles URL / terminalAddress links',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      String? switchedTarget;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: TerminalScreen(
              controller: controller,
              machineId: FakeAnywhereClient.demoMachineId,
              terminalAddr: 't1',
              onSwitchTerminal: (m, addr, paneId) {
                switchedTarget = '$m/$addr';
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Horizontal drag in Observer mode pans without triggering PTY resize.
      await tester.tap(find.byTooltip('Terminal actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Switch to Observe'));
      await tester.pumpAndSettle();
      final resizesBefore = client.recordedResizes.length;
      await tester.drag(find.byType(TerminalCanvasLeaf), const Offset(-120, 0));
      await tester.pump();
      expect(client.recordedResizes, hasLength(resizesBefore));

      // URL link tap opens confirmation sheet with Copy URL action.
      client.nextLinkHit = const FfiLinkHit(
        kind: FfiLinkHitKind.url,
        rawText: 'https://herdr.dev',
        uri: 'https://herdr.dev',
        spans: <FfiSelectionRange>[],
      );
      await tester.tap(find.byType(TerminalCanvasLeaf));
      await tester.pumpAndSettle();
      expect(find.text('https://herdr.dev'), findsOneWidget);
      await tester.tap(find.text('Copy URL'));
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge)
            .clipboardText,
        'https://herdr.dev',
      );

      // Terminal address link tap jumps to target terminal.
      client.nextLinkHit = const FfiLinkHit(
        kind: FfiLinkHitKind.terminalAddress,
        rawText: 't2',
        terminalId: 't2',
        spans: <FfiSelectionRange>[],
      );
      await tester.tap(find.byType(TerminalCanvasLeaf));
      await tester.pumpAndSettle();
      expect(switchedTarget, '${FakeAnywhereClient.demoMachineId}/t2');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'TerminalScreen shows floating scroll-to-bottom chip only when scrolled up in main screen and shows inline connection banner when machine is not connected',
    (WidgetTester tester) async {
      final client = _ScrollSpyClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: TerminalScreen(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      FfiTerminalFrame makeScrollFrame({
        required int scrollOffset,
        bool isAltScreen = false,
      }) => FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.full,
          cols: 48,
          rows: 36,
          defaultFg: const FfiRgb(r: 237, g: 237, b: 232),
          defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
          cursor: const FfiCursorState(
            visible: true,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            viewportCol: 0,
            viewportRow: 0,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.from(scrollOffset),
          totalLines: BigInt.from(120),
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

      // Connected and pinned to live bottom (120 - 36 = 84): both overlays hidden.
      client.emitTerminalFrame(makeScrollFrame(scrollOffset: 84));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-scroll-bottom-chip')), findsNothing);
      expect(find.byKey(const Key('terminal-connection-banner')), findsNothing);

      // Scrolled up in main screen: floating jump-to-bottom chip appears (>= 48dp).
      client.emitTerminalFrame(makeScrollFrame(scrollOffset: 20));
      await tester.pumpAndSettle();
      final chip = find.byKey(const Key('terminal-scroll-bottom-chip'));
      expect(chip, findsOneWidget);
      final chipRect = tester.getRect(chip);
      expect(chipRect.width, greaterThanOrEqualTo(48));
      expect(chipRect.height, greaterThanOrEqualTo(48));

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(
        client.scrollCommands,
        contains(const FfiScrollCommand(kind: FfiScrollKind.bottom, value: 0)),
      );

      // Alt-screen suppresses scroll-to-bottom chip.
      client.emitTerminalFrame(
        makeScrollFrame(scrollOffset: 20, isAltScreen: true),
      );
      await tester.pumpAndSettle();
      expect(chip, findsNothing);

      // Disconnected machine shows inline banner with one-tap Reconnect.
      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.disconnected,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('terminal-connection-banner')),
        findsOneWidget,
      );
      final reconnectBtn = find.byKey(const Key('terminal-banner-reconnect'));
      expect(reconnectBtn, findsOneWidget);
      expect(tester.getRect(reconnectBtn).height, greaterThanOrEqualTo(48));

      // Reconnecting shows spinner without duplicate Reconnect button.
      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.connectingTarget,
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const Key('terminal-connection-banner')),
        findsOneWidget,
      );
      expect(reconnectBtn, findsNothing);

      // Restored connection hides the banner cleanly.
      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.connected,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('terminal-connection-banner')), findsNothing);

      // Grouped overflow menu contains dividers and labels.
      await tester.tap(find.byTooltip('Terminal actions'));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuDivider), findsAtLeastNWidgets(2));
      Navigator.of(tester.element(find.text('Search'))).pop();
      await tester.pumpAndSettle();

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'TerminalScreen uses seamless terminal background across Graphite and Paper, centered minimal header with PaneMapIcon, and 8dp horizontal / 6dp top canvas inset',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in const <AnywhereThemePreset>[
        AnywhereThemePreset.graphite,
        AnywhereThemePreset.paper,
      ]) {
        final client = _LinkFakeClient();
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');
        if (preset == AnywhereThemePreset.paper) {
          final current = controller.snapshot!.preferences;
          await client.updatePreferences(
            prefs: current.copyWith(
              themePreset: FfiThemePreset.paper,
              ghosttyScheme: 'Default',
            ),
          );
        }

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAnywhereTheme(preset),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: TerminalScreen(
              controller: controller,
              machineId: FakeAnywhereClient.demoMachineId,
              terminalAddr: 't1',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rootMaterial = tester.widget<Material>(
          find.descendant(
            of: find.byType(TerminalScreen),
            matching: find.byType(Material),
          ).first,
        );
        expect(
          rootMaterial.color,
          AnywhereTokens.forPreset(preset).bgTerminal,
        );

        final header = find.byKey(const Key('terminal-header'));
        expect(header, findsOneWidget);
        expect(tester.getSize(header).height, greaterThanOrEqualTo(48));
        expect(find.byType(PaneMapIcon), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        final frameRect = tester.getRect(
          find.byKey(const Key('terminal-viewport-frame')),
        );
        final canvasRect = tester.getRect(find.byType(TerminalCanvasLeaf));
        expect(canvasRect.left - frameRect.left, closeTo(8.0, 0.5));
        expect(frameRect.right - canvasRect.right, closeTo(8.0, 0.5));
        expect(canvasRect.top - frameRect.top, closeTo(6.0, 0.5));
        expect(canvasRect.height / 844.0, greaterThanOrEqualTo(0.78));

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  test(
    'TerminalCanvasRenderBox aligns each wide character to its 2-column cell next to narrow digits and keeps wide graphemes intact',
    () {
      const plainStyle = FfiCellStyle(
        underline: FfiUnderlineStyle.none,
        bold: false,
        italic: false,
        faint: false,
        blink: false,
        inverse: false,
        invisible: false,
        strikethrough: false,
        overline: false,
      );
      final frame = FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.full,
          cols: 40,
          rows: 4,
          defaultFg: const FfiRgb(r: 230, g: 233, b: 239),
          defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
          cursor: const FfiCursorState(
            visible: false,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[
            FfiDirtyRow(
              y: 0,
              wrapped: false,
              runs: <FfiStyledRun>[
                FfiStyledRun(
                  startCol: 0,
                  colWidth: 8,
                  text: '中文测试',
                  style: plainStyle,
                  wide: true,
                  grapheme: false,
                ),
                FfiStyledRun(
                  startCol: 8,
                  colWidth: 3,
                  text: '123',
                  style: plainStyle,
                  wide: false,
                  grapheme: false,
                ),
              ],
            ),
            FfiDirtyRow(
              y: 1,
              wrapped: false,
              runs: <FfiStyledRun>[
                FfiStyledRun(
                  startCol: 0,
                  colWidth: 2,
                  text: '👨‍👩‍👧‍👦',
                  style: plainStyle,
                  wide: true,
                  grapheme: true,
                ),
              ],
            ),
          ],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.zero,
          totalLines: BigInt.from(4),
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
      );

      final box = TerminalCanvasRenderBox(
        frame: frame,
        palette: GhosttyTerminalPalette.forThemeTokens(
          AnywhereTokens.graphite,
          AnywhereThemePreset.graphite,
        ),
        tokens: AnywhereTokens.graphite,
        fontFamily: AnywhereTypography.defaultMonoFontFamily,
        fontSize: 13.0,
        ligatures: true,
        panOffsetX: 0.0,
        kittyImages: const <int, ui.Image>{},
        isThumbnail: false,
      );
      box.layout(const BoxConstraints.tightFor(width: 390, height: 120));

      final recorder = ui.PictureRecorder();
      final spy = _RecordingCanvas(Canvas(recorder));
      final context = _SpyPaintingContext(spy, const Rect.fromLTWH(0, 0, 390, 120));
      box.paint(context, Offset.zero);
      recorder.endRecording().dispose();

      final cw = box.cellWidth;
      final row0 = spy.paragraphs.where((p) => p.dy < box.cellHeight * 0.5).toList();
      final row1 = spy.paragraphs.where((p) => p.dy >= box.cellHeight * 0.5).toList();

      // 4 wide characters painted individually into 2-column slots + 1 narrow '123' run.
      expect(row0, hasLength(5));
      for (var i = 0; i < 4; i++) {
        final slotLeft = i * 2 * cw;
        final slotRight = (i + 1) * 2 * cw;
        expect(row0[i].dx, greaterThanOrEqualTo(slotLeft - 0.01));
        expect(row0[i].dx + row0[i].paintedWidth, lessThanOrEqualTo(slotRight + 0.01));
      }
      // The narrow '123' run starts at column 8 right after the 4th wide cell.
      expect(row0[4].dx, closeTo(8 * cw, 0.01));
      // Wide grapheme cluster stays intact as one paragraph within its 2-column slot.
      expect(row1, hasLength(1));
      expect(row1.single.dx, greaterThanOrEqualTo(-0.01));
      expect(row1.single.dx + row1.single.paintedWidth, lessThanOrEqualTo(2 * cw + 0.01));

      box.dispose();
    },
  );

  test(
    'TerminalCanvasRenderBox translates painted rows and hit-testing by scrollOffsetY and reuses cached paragraphs until font metrics change',
    () {
      const plainStyle = FfiCellStyle(
        underline: FfiUnderlineStyle.none,
        bold: false,
        italic: false,
        faint: false,
        blink: false,
        inverse: false,
        invisible: false,
        strikethrough: false,
        overline: false,
      );
      final frame = FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.full,
          cols: 40,
          rows: 4,
          defaultFg: const FfiRgb(r: 230, g: 233, b: 239),
          defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
          cursor: const FfiCursorState(
            visible: false,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[
            FfiDirtyRow(
              y: 0,
              wrapped: false,
              runs: <FfiStyledRun>[
                FfiStyledRun(
                  startCol: 0,
                  colWidth: 5,
                  text: 'hello',
                  style: plainStyle,
                  wide: false,
                  grapheme: false,
                ),
              ],
            ),
            FfiDirtyRow(
              y: 1,
              wrapped: false,
              runs: <FfiStyledRun>[
                FfiStyledRun(
                  startCol: 0,
                  colWidth: 4,
                  text: '中文',
                  style: plainStyle,
                  wide: true,
                  grapheme: false,
                ),
              ],
            ),
          ],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.zero,
          totalLines: BigInt.from(4),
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
      );

      final box = TerminalCanvasRenderBox(
        frame: frame,
        palette: GhosttyTerminalPalette.forThemeTokens(
          AnywhereTokens.graphite,
          AnywhereThemePreset.graphite,
        ),
        tokens: AnywhereTokens.graphite,
        fontFamily: AnywhereTypography.defaultMonoFontFamily,
        fontSize: 13.0,
        ligatures: true,
        panOffsetX: 0.0,
        scrollOffsetY: 9.0,
        kittyImages: const <int, ui.Image>{},
        isThumbnail: false,
      );
      box.layout(const BoxConstraints.tightFor(width: 390, height: 120));

      List<_DrawnParagraph> paintOnce() {
        final recorder = ui.PictureRecorder();
        final spy = _RecordingCanvas(Canvas(recorder));
        final context = _SpyPaintingContext(spy, const Rect.fromLTWH(0, 0, 390, 120));
        box.paint(context, Offset.zero);
        recorder.endRecording().dispose();
        return spy.paragraphs;
      }

      final first = paintOnce();
      expect(first.first.dy, closeTo(9.0, 0.01));
      // A point shifted down by scrollOffsetY=9 still maps to row 0, not row 1.
      expect(box.cellAtOffset(Offset(0, box.cellHeight + 2.0)).row, 0);

      // Repainting the same frame reuses the laid-out paragraphs instead of recreating them.
      final second = paintOnce();
      expect(second, hasLength(first.length));
      for (var i = 0; i < first.length; i++) {
        expect(identical(second[i].paragraph, first[i].paragraph), isTrue);
      }

      // Changing font size invalidates cached paragraphs.
      box.fontSize = 16.0;
      final resized = paintOnce();
      expect(identical(resized.first.paragraph, first.first.paragraph), isFalse);

      box.dispose();
    },
  );

  testWidgets(
    'TerminalScreen continues scrolling with inertia after a fast flick and a tap mid-fling stops it without showing the keyboard',
    (WidgetTester tester) async {
      final client = _LinkFakeClient();
      final recordedScrolls = <FfiScrollCommand>[];
      final platform = PlatformServices.fake();
      final spyClient = _ScrollSpyFakeClient(recordedScrolls);
      final controller = AnywhereController(client: spyClient, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(390, 844)),
            child: TerminalScreen(
              controller: controller,
              machineId: FakeAnywhereClient.demoMachineId,
              terminalAddr: 't1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Emit a frame with scrollback and cursor near the middle so a tap there would normally show the keyboard.
      spyClient.emitTerminalFrame(
        FfiTerminalFrame(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
          isThumbnail: false,
          delta: FfiTerminalFrameDelta(
            dirty: FfiDirtyKind.full,
            cols: 48,
            rows: 30,
            defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
            defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
            cursor: const FfiCursorState(
              visible: true,
              blinking: false,
              passwordInput: false,
              style: FfiCursorStyle.block,
              viewportCol: 2,
              viewportRow: 10,
              wideTail: false,
            ),
            dirtyRows: <FfiDirtyRow>[_row(10, r'$ ')],
            hyperlinks: const <String>[],
            selectionRanges: const <FfiSelectionRange>[],
            searchMatches: const <FfiSearchHighlight>[],
            scrollOffset: BigInt.from(80),
            totalLines: BigInt.from(200),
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
      await tester.pump();

      final canvasFinder = find.byType(TerminalCanvasLeaf);
      await tester.fling(canvasFinder, const Offset(0, 220), 2200);
      final countAtLift = recordedScrolls.length;

      // Advance frames so inertia emits additional scroll steps after the finger lifts.
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 80));
      expect(recordedScrolls.length, greaterThan(countAtLift));

      // Tapping right on the prompt mid-fling arrests scrolling without focusing the keyboard.
      final box = tester.renderObject<TerminalCanvasRenderBox>(canvasFinder);
      final canvasOrigin = tester.getTopLeft(canvasFinder);
      final promptCenter = canvasOrigin + Offset(20, 10.5 * box.cellHeight);
      await tester.tapAt(promptCenter);
      await tester.pump();
      final countAfterTap = recordedScrolls.length;
      await tester.pump(const Duration(milliseconds: 120));
      expect(recordedScrolls.length, countAfterTap);

      // Direct keyboard button must remain off because the tap only arrested the fling.
      final keyBtn = tester.widget<TactileKeyBar>(find.byType(TactileKeyBar));
      expect(keyBtn.directKeyboardActive, isFalse);

      controller.dispose();
      await platform.dispose();
      await spyClient.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'TerminalScreen shows a one-tap reset layout chip when zoomed or observing and exposes Reset layout in overflow menu at 360dp 1.3x Chinese',
    (WidgetTester tester) async {
      final platform = PlatformServices.fake();
      final spyClient = _LayoutSpyFakeClient();
      final controller = AnywhereController(client: spyClient, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          localizationsDelegates: anywhereLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(1.3),
            ),
            child: TerminalScreen(
              controller: controller,
              machineId: FakeAnywhereClient.demoMachineId,
              terminalAddr: 't1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final resetChip = find.byKey(const Key('terminal-reset-layout-chip'));
      expect(resetChip, findsNothing);

      final canvasFinder = find.byType(TerminalCanvasLeaf);
      final baseFontSize = tester.widget<TerminalCanvasLeaf>(canvasFinder).fontSize;
      final center = tester.getCenter(canvasFinder);

      // Two-finger pinch out to zoom the terminal canvas.
      final p1 = await tester.startGesture(center + const Offset(-30, 0));
      final p2 = await tester.startGesture(center + const Offset(30, 0));
      await tester.pump();
      await p1.moveBy(const Offset(-30, 0));
      await p2.moveBy(const Offset(30, 0));
      await tester.pump();
      await p1.up();
      await p2.up();
      await tester.pumpAndSettle();

      expect(
        tester.widget<TerminalCanvasLeaf>(canvasFinder).fontSize,
        greaterThan(baseFontSize),
      );
      expect(resetChip, findsOneWidget);
      expect(tester.getSize(resetChip).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);

      // Tapping the floating chip restores unzoomed 1.0x layout and refits the PTY.
      spyClient.resizeCount = 0;
      await tester.tap(resetChip);
      await tester.pumpAndSettle();

      expect(
        tester.widget<TerminalCanvasLeaf>(canvasFinder).fontSize,
        closeTo(baseFontSize, 0.05),
      );
      expect(resetChip, findsNothing);
      expect(spyClient.resizeCount, greaterThanOrEqualTo(1));

      // Switching to Observe mode also reveals the one-tap reset chip.
      await tester.tap(find.byTooltip('终端操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('切换到观察模式'));
      await tester.pumpAndSettle();
      expect(resetChip, findsOneWidget);
      expect(find.text('重置布局'), findsOneWidget);

      await tester.tap(resetChip);
      await tester.pumpAndSettle();
      expect(resetChip, findsNothing);

      // Overflow menu also keeps a permanent Reset layout action even at 100%.
      spyClient.resizeCount = 0;
      await tester.tap(find.byTooltip('终端操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重置布局'));
      await tester.pumpAndSettle();
      expect(spyClient.resizeCount, greaterThanOrEqualTo(1));
      expect(tester.takeException(), isNull);

      controller.dispose();
      await platform.dispose();
      await spyClient.dispose();
    },
  );

  test(
    'TerminalCanvasRenderBox culls off-screen rows above rowShift and keeps CJK paragraph cache warm across 1200 unique glyphs',
    () {
      const plainStyle = FfiCellStyle(
        underline: FfiUnderlineStyle.none,
        bold: false,
        italic: false,
        faint: false,
        blink: false,
        inverse: false,
        invisible: false,
        strikethrough: false,
        overline: false,
      );
      // 40 rows x 30 unique CJK runes = 1200 distinct cached TextPainter entries (> 1024).
      final rows = List<FfiDirtyRow>.generate(40, (y) {
        final buf = StringBuffer();
        for (var x = 0; x < 30; x++) {
          buf.writeCharCode(0x4E00 + y * 30 + x);
        }
        return FfiDirtyRow(
          y: y,
          wrapped: false,
          runs: <FfiStyledRun>[
            FfiStyledRun(
              startCol: 0,
              colWidth: 60,
              text: buf.toString(),
              style: plainStyle,
              wide: true,
              grapheme: false,
            ),
          ],
        );
      });
      final frame = FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.full,
          cols: 60,
          rows: 40,
          defaultFg: const FfiRgb(r: 230, g: 233, b: 239),
          defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
          cursor: const FfiCursorState(
            visible: false,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: rows,
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.zero,
          totalLines: BigInt.from(40),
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
      );

      final box = TerminalCanvasRenderBox(
        frame: frame,
        palette: GhosttyTerminalPalette.forThemeTokens(
          AnywhereTokens.graphite,
          AnywhereThemePreset.graphite,
        ),
        tokens: AnywhereTokens.graphite,
        fontFamily: AnywhereTypography.defaultMonoFontFamily,
        fontSize: 13.0,
        ligatures: true,
        panOffsetX: 0.0,
        kittyImages: const <int, ui.Image>{},
        isThumbnail: false,
      );

      List<_DrawnParagraph> paintAtHeight(double height) {
        box.layout(BoxConstraints.tightFor(width: 500, height: height));
        final recorder = ui.PictureRecorder();
        final spy = _RecordingCanvas(Canvas(recorder));
        final ctx = _SpyPaintingContext(spy, Rect.fromLTWH(0, 0, 500, height));
        box.paint(ctx, Offset.zero);
        recorder.endRecording().dispose();
        return spy.paragraphs;
      }

      // Keyboard-shrunk viewport: rows completely above the top edge must be culled.
      final shrunk = paintAtHeight(box.cellHeight * 8);
      expect(shrunk.length, lessThan(400));

      // Full viewport: repainting 1200 unique CJK glyphs must reuse row 0's paragraph.
      final full1 = paintAtHeight(box.cellHeight * 42);
      final full2 = paintAtHeight(box.cellHeight * 42);
      expect(full1, hasLength(1200));
      expect(identical(full1.first.paragraph, full2.first.paragraph), isTrue);

      box.dispose();
    },
  );

  test('GhosttyTerminalPalette implements structural value equality', () {
    final a = GhosttyTerminalPalette.forThemeTokens(
      AnywhereTokens.graphite,
      AnywhereThemePreset.graphite,
    );
    final b = GhosttyTerminalPalette.forThemeTokens(
      AnywhereTokens.graphite,
      AnywhereThemePreset.graphite,
    );
    expect(a, equals(b));
    expect(a.hashCode, equals(b.hashCode));
  });

  testWidgets(
    'HerdrSheetFrame keeps bottom clearance monotonic while keyboard insets rise past navigation bar padding',
    (WidgetTester tester) async {
      const navBar = 34.0;
      Widget buildSheet(double inset) => MaterialApp(
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            viewPadding: const EdgeInsets.only(bottom: navBar),
            padding: EdgeInsets.only(bottom: math.max(0.0, navBar - inset)),
            viewInsets: EdgeInsets.only(bottom: inset),
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: HerdrSheetFrame(
              title: 'Input sheet',
              child: const SizedBox(
                key: Key('sheet-probe-child'),
                height: 120,
                width: double.infinity,
              ),
            ),
          ),
        ),
      );

      double? prevBottom;
      for (final inset in const <double>[0, 10, 17, 34, 120, 280]) {
        await tester.pumpWidget(buildSheet(inset));
        await tester.pump();
        final bottom = tester.getRect(find.byKey(const Key('sheet-probe-child'))).bottom;
        if (prevBottom != null) {
          expect(
            bottom,
            lessThanOrEqualTo(prevBottom + 0.01),
            reason: 'sheet bottom must not dip downward at viewInsets.bottom=$inset',
          );
        }
        prevBottom = bottom;
      }
    },
  );

  testWidgets(
    'TerminalScreen lifts TactileKeyBar monotonically across nav bar crossing without double-insetting',
    (WidgetTester tester) async {
      const navBar = 34.0;
      const screenSize = Size(390, 844);
      tester.view.physicalSize = screenSize;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final controller = AnywhereController(
        client: FakeAnywhereClient(startWithDemoData: true),
        platform: PlatformServices.fake(),
      );
      await controller.initialize(dbPath: ':memory:');
      addTearDown(controller.dispose);
      final router = _FilesSpyRouter(
        controller: controller,
        onOpenFiles: (_, _) {},
      );
      final insetNotifier = ValueNotifier<double>(0.0);
      addTearDown(insetNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ValueListenableBuilder<double>(
            valueListenable: insetNotifier,
            builder: (context, inset, child) => MediaQuery(
              data: MediaQueryData(
                size: screenSize,
                viewPadding: const EdgeInsets.only(bottom: navBar),
                padding: EdgeInsets.only(bottom: math.max(0.0, navBar - inset)),
                viewInsets: EdgeInsets.only(bottom: inset),
              ),
              child: child!,
            ),
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              body: AnywhereRouterScope(
                router: router,
                child: TerminalScreen(
                  controller: controller,
                  machineId: FakeAnywhereClient.demoMachineId,
                  terminalAddr: 't1',
                  onBack: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      double? prevBottom;
      for (final inset in const <double>[0, 10, 17, 34, 180, 260]) {
        insetNotifier.value = inset;
        await tester.pump();
        final keyBarBottom = tester.getRect(find.byType(TactileKeyBar)).bottom;
        expect(
          screenSize.height - keyBarBottom,
          closeTo(math.max(navBar, inset), 0.5),
          reason: 'expected exact bottom clearance at viewInsets.bottom=$inset',
        );
        if (prevBottom != null) {
          expect(keyBarBottom, lessThanOrEqualTo(prevBottom + 0.01));
        }
        prevBottom = keyBarBottom;
      }
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
}

class _LayoutSpyFakeClient extends FakeAnywhereClient {
  _LayoutSpyFakeClient() : super(startWithDemoData: true);

  int resizeCount = 0;

  @override
  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  }) {
    resizeCount++;
    return super.resizeTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      cols: cols,
      rows: rows,
      cellWidthPx: cellWidthPx,
      cellHeightPx: cellHeightPx,
    );
  }
}

class _ScrollSpyFakeClient extends FakeAnywhereClient {
  _ScrollSpyFakeClient(this._scrolls) : super(startWithDemoData: true);

  final List<FfiScrollCommand> _scrolls;

  @override
  Future<FfiTerminalFrameDelta> scrollTerminal({
    required String machineId,
    required String terminalAddr,
    required FfiScrollCommand command,
  }) async {
    _scrolls.add(command);
    return FfiTerminalFrameDelta(
      dirty: FfiDirtyKind.clean,
      cols: 48,
      rows: 30,
      defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
      defaultBg: const FfiRgb(r: 11, g: 11, b: 10),
      cursor: const FfiCursorState(
        visible: true,
        blinking: false,
        passwordInput: false,
        style: FfiCursorStyle.block,
        viewportCol: 2,
        viewportRow: 10,
        wideTail: false,
      ),
      dirtyRows: const <FfiDirtyRow>[],
      hyperlinks: const <String>[],
      selectionRanges: const <FfiSelectionRange>[],
      searchMatches: const <FfiSearchHighlight>[],
      scrollOffset: BigInt.from(80),
      totalLines: BigInt.from(200),
      isAltScreen: false,
      imagePlacementsGeneration: BigInt.zero,
      imagePlacements: const <FfiImagePlacement>[],
      kittyFrames: const <FfiKittyImageFrame>[],
      removedImageIds: Uint32List(0),
    );
  }
}

class _DrawnParagraph {
  const _DrawnParagraph({
    required this.paragraph,
    required this.dx,
    required this.dy,
    required this.paintedWidth,
  });

  final ui.Paragraph paragraph;
  final double dx;
  final double dy;
  final double paintedWidth;
}

class _RecordingCanvas implements Canvas {
  _RecordingCanvas(this._inner);

  final Canvas _inner;
  final List<_DrawnParagraph> paragraphs = <_DrawnParagraph>[];
  final List<({double tx, double ty, double sx})> _stack =
      <({double tx, double ty, double sx})>[];
  double _tx = 0.0;
  double _ty = 0.0;
  double _sx = 1.0;

  @override
  void save() {
    _stack.add((tx: _tx, ty: _ty, sx: _sx));
    _inner.save();
  }

  @override
  void restore() {
    if (_stack.isNotEmpty) {
      final prev = _stack.removeLast();
      _tx = prev.tx;
      _ty = prev.ty;
      _sx = prev.sx;
    }
    _inner.restore();
  }

  @override
  void translate(double dx, double dy) {
    _tx += dx * _sx;
    _ty += dy;
    _inner.translate(dx, dy);
  }

  @override
  void scale(double sx, [double? sy]) {
    _sx *= sx;
    _inner.scale(sx, sy);
  }

  @override
  void drawParagraph(ui.Paragraph paragraph, Offset offset) {
    paragraphs.add(
      _DrawnParagraph(
        paragraph: paragraph,
        dx: _tx + offset.dx * _sx,
        dy: _ty + offset.dy,
        paintedWidth: paragraph.maxIntrinsicWidth * _sx,
      ),
    );
    _inner.drawParagraph(paragraph, offset);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Function.apply(_innerNoSuch, <Object?>[invocation]);

  dynamic _innerNoSuch(Invocation invocation) {
    // Forward all other Canvas draw calls to the backing Canvas.
    final m = invocation.memberName;
    final a = invocation.positionalArguments;
    if (m == #clipRect) {
      _inner.clipRect(a[0] as Rect);
      return null;
    }
    if (m == #drawRect) {
      _inner.drawRect(a[0] as Rect, a[1] as Paint);
      return null;
    }
    if (m == #drawRRect) {
      _inner.drawRRect(a[0] as RRect, a[1] as Paint);
      return null;
    }
    if (m == #drawLine) {
      _inner.drawLine(a[0] as Offset, a[1] as Offset, a[2] as Paint);
      return null;
    }
    if (m == #drawPath) {
      _inner.drawPath(a[0] as Path, a[1] as Paint);
      return null;
    }
    if (m == #drawImageRect) {
      _inner.drawImageRect(a[0] as ui.Image, a[1] as Rect, a[2] as Rect, a[3] as Paint);
      return null;
    }
    return null;
  }
}

class _ScrollSpyClient extends FakeAnywhereClient {
  _ScrollSpyClient() : super(startWithDemoData: true);

  final List<FfiScrollCommand> scrollCommands = <FfiScrollCommand>[];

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
}

class _SpyPaintingContext extends PaintingContext {
  _SpyPaintingContext(this._spyCanvas, Rect bounds)
      : super(ContainerLayer(), bounds);

  final Canvas _spyCanvas;

  @override
  Canvas get canvas => _spyCanvas;
}

import 'dart:typed_data';

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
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
}

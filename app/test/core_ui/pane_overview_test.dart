import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _OverviewTestClient extends FakeAnywhereClient {
  _OverviewTestClient() : super(startWithDemoData: true);

  final List<List<String>> attachedThumbnailSets = <List<String>>[];
  int clearThumbnailCalls = 0;
  final List<FfiLayoutAxis> splitAxes = <FfiLayoutAxis>[];
  final List<(String, String)> swappedPanes = <(String, String)>[];
  final List<(String, String)> renamedPanes = <(String, String)>[];
  final List<String> closedPanes = <String>[];

  @override
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) async {
    attachedThumbnailSets.add(List<String>.from(terminalAddrs));
    return super.attachOverviewThumbnails(
      machineId: machineId,
      terminalAddrs: terminalAddrs,
      cols: cols,
      rows: rows,
    );
  }

  @override
  Future<void> clearOverviewThumbnails() async {
    clearThumbnailCalls++;
  }

  @override
  Future<String> paneSplit({
    required String targetPaneId,
    required FfiLayoutAxis axis,
    required List<String> argv,
  }) async {
    splitAxes.add(axis);
    return super.paneSplit(targetPaneId: targetPaneId, axis: axis, argv: argv);
  }

  @override
  Future<void> paneSwap({
    required String paneA,
    required String paneB,
  }) async {
    swappedPanes.add((paneA, paneB));
  }

  @override
  Future<void> paneRename({
    required String paneId,
    required String name,
  }) async {
    renamedPanes.add((paneId, name));
  }

  @override
  Future<void> paneClose({required String paneId}) async {
    closedPanes.add(paneId);
  }
}

void main() {
  testWidgets(
    'PaneOverviewView attaches live thumbnails, switches Grid/List, and supports split, swap, rename, close, and focus',
    (WidgetTester tester) async {
      final client = _OverviewTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      String? selectedPaneId;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: PaneOverviewView(
              controller: controller,
              onSelectPane: (machineId, addr, paneId) {
                selectedPaneId = paneId;
              },
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Attached live thumbnails for all 3 sibling panes (t1, t2, t3).
      expect(client.attachedThumbnailSets, isNotEmpty);
      expect(client.attachedThumbnailSets.first, <String>['t1', 't2', 't3']);
      expect(find.byType(TerminalCanvasView), findsNWidgets(3));
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('Codex'), findsOneWidget);
      expect(find.text('zsh'), findsOneWidget);

      // Split Horizontal & Split Vertical.
      await tester.tap(find.byTooltip('Split horizontal'));
      await tester.pump();
      await tester.tap(find.byTooltip('Split vertical'));
      await tester.pump();
      expect(
        client.splitAxes,
        <FfiLayoutAxis>[FfiLayoutAxis.row, FfiLayoutAxis.column],
      );

      // Switch to List view and invoke Swap, Rename, Close.
      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Swap Codex'));
      await tester.pump();
      expect(client.swappedPanes, hasLength(1));

      await tester.tap(find.byTooltip('Rename Codex'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Codex QA');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        client.renamedPanes,
        <(String, String)>[('${FakeAnywhereClient.demoMachineId}/p2', 'Codex QA')],
      );

      await tester.tap(find.byTooltip('Close zsh'));
      await tester.pump();
      expect(client.closedPanes, <String>['${FakeAnywhereClient.demoMachineId}/p3']);

      // Tap a pane row to focus it.
      await tester.tap(find.text('Codex'));
      await tester.pumpAndSettle();
      expect(selectedPaneId, '${FakeAnywhereClient.demoMachineId}/p2');

      // Disposing widget clears overview thumbnails.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(client.clearThumbnailCalls, 1);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'PaneOverviewView ingests returned thumbnail frames directly even when stream does not push and demo timestamps are recent',
    (WidgetTester tester) async {
      final client = _ReturnOnlyThumbnailClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      // Demo inbox timestamps must be relative to current wall-clock time (within last 2 hours).
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final items = controller.snapshot!.inbox.sections
          .expand((s) => s.items)
          .toList();
      expect(items, isNotEmpty);
      for (final item in items) {
        final ageMs = nowMs - item.sinceMs.toInt();
        expect(ageMs, lessThan(2 * 60 * 60 * 1000));
        expect(ageMs, greaterThanOrEqualTo(0));
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: PaneOverviewView(
              controller: controller,
              onSelectPane: (_, _, _) {},
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Even though _ReturnOnlyThumbnailClient does NOT push thumbnails onto subscribeTerminalFrames,
      // controller.attachOverviewThumbnails must ingest every returned frame so thumbnails are populated!
      for (final addr in const <String>['t1', 't2', 't3']) {
        final frame = controller.thumbnailFrameFor(
          FakeAnywhereClient.demoMachineId,
          addr,
        );
        expect(
          frame,
          isNotNull,
          reason: 'thumbnail frame for $addr must be ingested from return value',
        );
        expect(frame!.delta.dirtyRows, isNotEmpty);
      }

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'PaneOverviewView renders Mica backdrop, Acrylic header, 8dp padded live thumbnails, and semantic status badges without overflow at 360dp 1.3x scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in AnywhereThemePreset.values) {
        final client = _OverviewTestClient();
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAnywhereTheme(preset),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: PaneOverviewView(
                controller: controller,
                onSelectPane: (_, _, _) {},
                onClose: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('mica-ambient-backdrop')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('overview-acrylic-header')),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );
        expect(find.text('Needs you'), findsAtLeastNWidgets(1));
        expect(find.text('Done'), findsAtLeastNWidgets(1));
        expect(find.text('Idle'), findsAtLeastNWidgets(1));

        final frameRect = tester.getRect(
          find.byKey(const Key('pane-thumb-frame-0')),
        );
        final thumbRect = tester.getRect(find.byType(TerminalCanvasView).first);
        expect(thumbRect.left - frameRect.left, closeTo(8.0, 0.5));
        expect(frameRect.right - thumbRect.right, closeTo(8.0, 0.5));
        expect(thumbRect.top - frameRect.top, closeTo(8.0, 0.5));
        expect(frameRect.bottom - thumbRect.bottom, closeTo(8.0, 0.5));
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

class _ReturnOnlyThumbnailClient extends FakeAnywhereClient {
  _ReturnOnlyThumbnailClient() : super(startWithDemoData: true);

  @override
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) async {
    // Mimic real Rust FFI: return populated frames directly without emitting on stream.
    final frames = <FfiTerminalFrame>[];
    for (final addr in terminalAddrs) {
      final delta = await resizeTerminal(
        machineId: machineId,
        terminalAddr: addr,
        cols: cols,
        rows: rows,
        cellWidthPx: 8,
        cellHeightPx: 16,
      );
      frames.add(
        FfiTerminalFrame(
          machineId: machineId,
          terminalAddr: addr,
          isThumbnail: true,
          delta: delta,
          clipboardWrites: const <FfiClipboardWriteEvent>[],
          notifications: const <FfiDesktopNotification>[],
          bellCount: BigInt.zero,
          streamClosed: false,
        ),
      );
    }
    return frames;
  }
}

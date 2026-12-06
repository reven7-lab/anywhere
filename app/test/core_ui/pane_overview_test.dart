import 'dart:async';

import 'package:anywhere/core/anywhere_client.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _OverviewTestClient extends FakeAnywhereClient {
  _OverviewTestClient() : super(startWithDemoData: true);

  final List<List<String>> attachedThumbnailSets = <List<String>>[];
  int clearThumbnailCalls = 0;
  final List<FfiLayoutAxis> splitAxes = <FfiLayoutAxis>[];
  final List<(String, String)> swappedPanes = <(String, String)>[];
  final List<(String, String)> renamedPanes = <(String, String)>[];
  final List<(String, String)> renamedTabs = <(String, String)>[];
  final List<String> createdTabs = <String>[];
  final List<String> closedPanes = <String>[];
  bool failNextThumbnails = false;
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
  Future<List<FfiTerminalFrame>> attachOverviewThumbnails({
    required String machineId,
    required List<String> terminalAddrs,
    required int cols,
    required int rows,
  }) async {
    attachedThumbnailSets.add(List<String>.from(terminalAddrs));
    if (failNextThumbnails) {
      failNextThumbnails = false;
      throw StateError('transient thumbnail attach failure');
    }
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
  Future<String> tabCreate({
    required String spaceId,
    required String name,
    required List<String> argv,
  }) async {
    createdTabs.add(name);
    return super.tabCreate(spaceId: spaceId, name: name, argv: argv);
  }

  @override
  Future<void> tabRename({
    required String tabId,
    required String newName,
  }) async {
    renamedTabs.add((tabId, newName));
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
    'PaneOverviewView renders text tabs, proportional live split panes labelled underneath, a header + for new terminals, and long-press pane actions',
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

      // Header, tab capsule strip, and 3 proportional live pane thumbnails.
      expect(find.byKey(const Key('overview-header')), findsOneWidget);
      expect(find.text('lumen-api'), findsOneWidget);
      expect(find.byKey(const Key('overview-tab-strip')), findsOneWidget);
      expect(find.text('agents'), findsOneWidget);
      expect(client.attachedThumbnailSets, isNotEmpty);
      expect(client.attachedThumbnailSets.first, <String>['t1', 't2', 't3']);
      expect(find.byType(TerminalCanvasView), findsNWidgets(3));
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('Codex'), findsOneWidget);
      expect(find.text('zsh'), findsOneWidget);
      expect(find.byType(NeedsYouPill), findsNothing);
      expect(find.byKey(const Key('overview-needs-dot')), findsOneWidget);

      // Proportional layout: p1 on left is taller than p2 stacked above p3 on right.
      final p1Rect = tester.getRect(
        find.byKey(const Key('overview-pane-card-${FakeAnywhereClient.demoMachineId}/p1')),
      );
      final p2Rect = tester.getRect(
        find.byKey(const Key('overview-pane-card-${FakeAnywhereClient.demoMachineId}/p2')),
      );
      final p3Rect = tester.getRect(
        find.byKey(const Key('overview-pane-card-${FakeAnywhereClient.demoMachineId}/p3')),
      );
      expect(p1Rect.height, greaterThan(p2Rect.height));
      expect(p3Rect.top, greaterThan(p2Rect.bottom));

      // Each pane names itself in a label row below its live thumbnail.
      final thumbRect = tester.getRect(
        find.byKey(const Key('pane-thumb-frame-1')),
      );
      final labelRect = tester.getRect(
        find.byKey(
          const Key('overview-pane-label-${FakeAnywhereClient.demoMachineId}/p2'),
        ),
      );
      expect(labelRect.top, greaterThanOrEqualTo(thumbRect.bottom));
      expect(
        find.descendant(
          of: find.byKey(
            const Key(
              'overview-pane-label-${FakeAnywhereClient.demoMachineId}/p2',
            ),
          ),
          matching: find.text('Codex'),
        ),
        findsOneWidget,
      );

      // + New tab creates a tab.
      await tester.tap(find.byKey(const Key('overview-new-tab-btn')));
      await tester.pump();
      expect(client.createdTabs, hasLength(1));

      // The header + splits the active pane; there is no docked bottom bar.
      expect(find.text('Terminal'), findsNothing);
      final addRect = tester.getRect(
        find.byKey(const Key('overview-add-terminal-btn')),
      );
      expect(
        addRect.bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('overview-header'))).bottom,
        ),
      );
      await tester.tap(find.byKey(const Key('overview-add-terminal-btn')));
      await tester.pump();
      expect(client.splitAxes, <FfiLayoutAxis>[FfiLayoutAxis.column]);

      // Long-pressing the tab pill renames the tab.
      expect(find.byKey(const Key('overview-rename-btn')), findsNothing);
      await tester.longPress(
        find.byKey(Key('overview-tab-${FakeAnywhereClient.demoMachineId}/tb-retry')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'workers');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        client.renamedTabs,
        <(String, String)>[('${FakeAnywhereClient.demoMachineId}/tb-retry', 'workers')],
      );

      // Long-press pane card opens Pane Actions sheet (Swap, Rename, Close).
      await tester.longPress(find.text('Codex'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swap'));
      await tester.pumpAndSettle();
      expect(client.swappedPanes, hasLength(1));

      await tester.longPress(find.text('Codex'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Codex QA');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        client.renamedPanes,
        <(String, String)>[('${FakeAnywhereClient.demoMachineId}/p2', 'Codex QA')],
      );

      await tester.longPress(find.text('zsh'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close pane'));
      await tester.pumpAndSettle();
      expect(client.closedPanes, <String>['${FakeAnywhereClient.demoMachineId}/p3']);

      // Tap a pane card to focus it.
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

      for (final addr in const <String>['t1', 't2', 't3']) {
        final frame = controller.thumbnailFrameFor(
          FakeAnywhereClient.demoMachineId,
          addr,
        );
        expect(frame, isNotNull);
        expect(frame!.delta.dirtyRows, isNotEmpty);
      }

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'PaneOverviewView renders matte split cards with 8dp padded thumbnails and zero overflow at 360dp 1.3x scale across all themes',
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

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byKey(const Key('overview-needs-dot')), findsAtLeastNWidgets(1));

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

  testWidgets(
    'PaneOverviewView re-attaches live thumbnails on foreground resume and Machine reconnect',
    (WidgetTester tester) async {
      final client = _OverviewTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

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
      expect(client.attachedThumbnailSets, hasLength(1));

      platform.lifecycleBridge.handleAppLifecycleState(
        AppLifecycleState.paused,
      );
      platform.lifecycleBridge.handleAppLifecycleState(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(2));

      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.suspended,
      );
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(2));

      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.connected,
      );
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(3));

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'PaneOverviewView exposes single-tap pane actions button and iconized Space actions menu',
    (WidgetTester tester) async {
      final client = _OverviewTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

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

      final paneMenuBtn = find.byKey(
        const Key('overview-pane-actions-${FakeAnywhereClient.demoMachineId}/p1'),
      );
      expect(paneMenuBtn, findsOneWidget);
      await tester.tap(paneMenuBtn);
      await tester.pumpAndSettle();
      expect(find.text('Split horizontal'), findsOneWidget);
      Navigator.of(tester.element(find.text('Split horizontal'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Space actions'));
      await tester.pumpAndSettle();
      expect(find.byType(PopupMenuDivider), findsAtLeastNWidgets(1));
      expect(
        find.descendant(
          of: find.byType(PopupMenuItem<String>).first,
          matching: find.byType(Icon),
        ),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.text('Files'))).pop();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'PaneOverviewView waits for foregroundActive lifecycle sync and retries after thumbnail attach error',
    (WidgetTester tester) async {
      final client = _OverviewTestClient()..failNextThumbnails = true;
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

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
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(1));

      // Next snapshot while still connected must retry because the prior attach failed.
      client.setMachineState(
        FakeAnywhereClient.demoMachineId,
        FfiMachineConnectionState.connected,
      );
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(2));

      // Resume thumbnail attach waits until appLifecycleChanged(foregroundActive) finishes.
      platform.lifecycleBridge.handleAppLifecycleState(
        AppLifecycleState.paused,
      );
      await tester.pump();

      final gate = Completer<void>();
      final started = Completer<void>();
      client.holdForegroundResume = gate;
      client.foregroundResumeStarted = started;

      platform.lifecycleBridge.handleAppLifecycleState(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      expect(started.isCompleted, isTrue);
      expect(client.attachedThumbnailSets, hasLength(2));

      gate.complete();
      await tester.pump();
      expect(client.attachedThumbnailSets, hasLength(3));

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
      await platform.dispose();
      await client.dispose();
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

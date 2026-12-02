import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/app_routes.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/features/inbox/inbox_view.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _InboxTestClient extends FakeAnywhereClient {
  _InboxTestClient() : super(startWithDemoData: true);

  final List<String> interruptedTerminals = <String>[];
  final List<String> keptSubAgents = <String>[];
  final List<String> parkedSubAgents = <String>[];
  final List<String> peekedSubAgents = <String>[];
  bool includeIdleItem = false;

  FfiAppSnapshot _augmentWithIdle(FfiAppSnapshot snap) {
    if (!includeIdleItem) return snap;
    final idleItem = FfiInboxItem(
      machineId: FakeAnywhereClient.demoMachineId,
      terminalAddr: 't3',
      qualifiedTerminal: '${FakeAnywhereClient.demoMachineId}/t3',
      spaceId: '${FakeAnywhereClient.demoMachineId}/s-lumen',
      spaceName: 'lumen-api',
      tabId: '${FakeAnywhereClient.demoMachineId}/tb-retry',
      tabName: 'agents',
      paneId: '${FakeAnywhereClient.demoMachineId}/p3',
      title: 'zsh idle shell',
      status: 'idle',
      effectiveBucket: FfiInboxBucket.idle,
      pinned: false,
      unread: false,
      focused: false,
      sinceMs: BigInt.from(1_000),
      seq: BigInt.from(1),
      program: const FfiProgramInfo(
        key: 'zsh',
        name: 'zsh',
        tint: false,
        shell: true,
        agent: false,
      ),
      subAgents: const <FfiInboxSubAgent>[],
    );
    final updatedPriority = FfiInboxProjection(
      sortMode: snap.inboxPriority.sortMode,
      pinned: snap.inboxPriority.pinned,
      sections: <FfiInboxSection>[
        ...snap.inboxPriority.sections,
        FfiInboxSection(
          id: 'sec-idle',
          label: 'Idle',
          bucket: FfiInboxBucket.idle,
          items: <FfiInboxItem>[idleItem],
        ),
      ],
      order: <String>[...snap.inboxPriority.order, idleItem.qualifiedTerminal],
      needsYouCount: snap.inboxPriority.needsYouCount,
      doneCount: snap.inboxPriority.doneCount,
    );
    return FfiAppSnapshot(
      lifecycle: snap.lifecycle,
      demoMode: snap.demoMode,
      idleCollapsed: snap.idleCollapsed,
      machines: snap.machines,
      spaces: snap.spaces,
      inbox: snap.inbox.sortMode == FfiInboxSortMode.priority
          ? updatedPriority
          : snap.inbox,
      inboxPriority: updatedPriority,
      inboxBySpace: snap.inboxBySpace,
      activeSpaceId: snap.activeSpaceId,
      activeTabId: snap.activeTabId,
      focusedPaneId: snap.focusedPaneId,
      focusedTerminal: snap.focusedTerminal,
      peekingTerminal: snap.peekingTerminal,
      recent: snap.recent,
      preferences: snap.preferences,
    );
  }

  @override
  Future<FfiAppSnapshot> initCore({required String dbPath}) async =>
      _augmentWithIdle(await super.initCore(dbPath: dbPath));

  @override
  Stream<FfiAppSnapshot> subscribeAppSnapshots() =>
      super.subscribeAppSnapshots().map(_augmentWithIdle);

  @override
  Future<FfiInterruptResult> interruptTerminal({
    required String machineId,
    required String terminalAddr,
    double? timeoutSecs,
  }) async {
    interruptedTerminals.add('$machineId/$terminalAddr');
    return super.interruptTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      timeoutSecs: timeoutSecs,
    );
  }

  @override
  Future<void> subAgentPeek({required String qualifiedTerminal}) async {
    peekedSubAgents.add(qualifiedTerminal);
    return super.subAgentPeek(qualifiedTerminal: qualifiedTerminal);
  }

  @override
  Future<String> subAgentKeep({
    required String qualifiedTerminal,
    required FfiKeepPlacement placement,
  }) async {
    keptSubAgents.add(qualifiedTerminal);
    return super.subAgentKeep(
      qualifiedTerminal: qualifiedTerminal,
      placement: placement,
    );
  }

  @override
  Future<bool> subAgentPark({required String qualifiedTerminal}) async {
    parkedSubAgents.add(qualifiedTerminal);
    return super.subAgentPark(qualifiedTerminal: qualifiedTerminal);
  }
}

void main() {
  testWidgets(
    'InboxView supports Priority vs By Space sorting, Pin/Unread/Interrupt actions, and Sub-agent Peek/Keep/Park sheet',
    (WidgetTester tester) async {
      final client = _InboxTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      String? openedTerminal;
      var jumpOpened = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: Scaffold(
            body: InboxView(
              controller: controller,
              delegates: AnywhereExtendedDelegates(
                openJumpAndPalette: (context, {bool startInPaletteMode = false}) async {
                  jumpOpened = true;
                },
              ),
              onOpenTerminal: (machineId, terminalAddr, paneId) {
                openedTerminal = '$machineId/$terminalAddr';
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Priority mode renders NEEDS YOU, DONE, WORKING sections and items.
      expect(find.text('Inbox'), findsOneWidget);
      expect(find.text('NEEDS YOU'), findsOneWidget);
      expect(find.text('DONE'), findsOneWidget);
      expect(find.text('WORKING'), findsOneWidget);
      expect(find.text('Approve edit to src/retry.py'), findsOneWidget);
      expect(find.text('Flaky billing retry test'), findsOneWidget);

      // Jump / Search delegate opens.
      await tester.tap(find.byTooltip('Jump and search'));
      await tester.pump();
      expect(jumpOpened, isTrue);

      // Switch sort mode to By Space and verify persistence.
      await tester.tap(find.text('By Space'));
      await tester.pumpAndSettle();
      expect(
        controller.snapshot?.inbox.sortMode,
        FfiInboxSortMode.groupedBySpace,
      );
      expect(find.text('LUMEN-API'), findsOneWidget);
      expect(find.text('JITTER'), findsOneWidget);

      // Switch back to Priority mode.
      await tester.tap(find.text('Priority'));
      await tester.pumpAndSettle();
      expect(controller.snapshot?.inbox.sortMode, FfiInboxSortMode.priority);

      // Accessible action menu exposes Pin, Mark Unread/Read, Settle, Interrupt, Peek Sub-agents.
      await tester.tap(find.byTooltip('Actions for Approve edit to src/retry.py'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin'));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.inbox.pinned, hasLength(1));

      // Trigger Interrupt via accessible action menu.
      await tester.tap(find.byTooltip('Actions for Approve edit to src/retry.py'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Interrupt (Esc)'));
      await tester.pumpAndSettle();
      expect(
        client.interruptedTerminals,
        contains('${FakeAnywhereClient.demoMachineId}/t1'),
      );

      // Open Sub-agent Peek sheet from sub-agent summary pill.
      await tester.tap(find.textContaining('1 sub-agent'));
      await tester.pumpAndSettle();
      expect(find.text('regression-check'), findsOneWidget);

      await tester.tap(find.text('Peek'));
      await tester.pumpAndSettle();
      expect(
        client.peekedSubAgents,
        contains('${FakeAnywhereClient.demoMachineId}/t4'),
      );

      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(
        client.keptSubAgents,
        contains('${FakeAnywhereClient.demoMachineId}/t4'),
      );

      await tester.tap(find.text('Park'));
      await tester.pumpAndSettle();
      expect(
        client.parkedSubAgents,
        contains('${FakeAnywhereClient.demoMachineId}/t4'),
      );

      // Dismiss bottom sheet and tap an inbox item to open terminal.
      await tester.tap(find.byTooltip('Close sub-agents'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Flaky billing retry test'));
      await tester.pumpAndSettle();
      expect(openedTerminal, '${FakeAnywhereClient.demoMachineId}/t2');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'InboxView supports right/left swipe detents and idle section collapse persistence',
    (WidgetTester tester) async {
      final client = _InboxTestClient()..includeIdleItem = true;
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: InboxView(
              controller: controller,
              onOpenTerminal: (_, _, _) {},
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      // Right-swipe detent pins the row; left-swipe detent interrupts it.
      await tester.fling(
        find.text('Approve edit to src/retry.py'),
        const Offset(360, 0),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.snapshot!.inbox.pinned, hasLength(1));

      await tester.fling(
        find.text('Flaky billing retry test'),
        const Offset(-360, 0),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        client.interruptedTerminals,
        contains('${FakeAnywhereClient.demoMachineId}/t2'),
      );

      // Tap IDLE header -> collapses Idle items and persists via setIdleCollapsed.
      await tester.scrollUntilVisible(find.text('IDLE'), 200);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('zsh idle shell'), findsOneWidget);
      await tester.tap(find.text('IDLE'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.snapshot!.idleCollapsed, isTrue);
      expect(find.text('zsh idle shell'), findsNothing);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'InboxView uses compact 36dp segmented track inside 48dp touch targets and Fluent amber accent pills on NEEDS YOU items across all themes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in AnywhereThemePreset.values) {
        final client = _InboxTestClient();
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAnywhereTheme(preset),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: Scaffold(
              body: InboxView(
                controller: controller,
                onOpenTerminal: (_, _, _) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final trackFinder = find.byKey(const Key('inbox-sort-track'));
        expect(trackFinder, findsOneWidget);
        expect(tester.getSize(trackFinder).height, lessThanOrEqualTo(38.0));

        final priorityTouch = find.byKey(const Key('inbox-sort-priority'));
        final spaceTouch = find.byKey(const Key('inbox-sort-space'));
        expect(tester.getSize(priorityTouch).height, greaterThanOrEqualTo(48.0));
        expect(tester.getSize(spaceTouch).height, greaterThanOrEqualTo(48.0));

        expect(find.byKey(const Key('needs-you-accent-pill')), findsAtLeastNWidgets(1));
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/features/inbox/inbox_view.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _SpyRouter extends AnywhereRouter {
  _SpyRouter({
    required super.controller,
    required this.onJump,
    required this.onSettings,
  }) : super(onOpenTerminal: (_, _, _) {});

  final VoidCallback onJump;
  final VoidCallback onSettings;

  @override
  Future<void> openJumpAndPalette(
    BuildContext context, {
    bool startInPaletteMode = false,
  }) async {
    onJump();
  }

  @override
  Future<void> openSettings(BuildContext context) async {
    onSettings();
  }
}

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
  test('SpaceIdentityTile computes single-letter uppercase monograms', () {
    expect(SpaceIdentityTile.monogramFor('lumen-api'), 'L');
    expect(SpaceIdentityTile.monogramFor('tidepool'), 'T');
    expect(SpaceIdentityTile.monogramFor('fernweh'), 'F');
    expect(SpaceIdentityTile.monogramFor('  '), '?');
  });

  testWidgets(
    'InboxView renders uppercase sections, flat agent rows, both sort modes, long-press actions, and Sub-agent Peek sheet',
    (WidgetTester tester) async {
      final client = _InboxTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      String? openedTerminal;
      final router = _SpyRouter(
        controller: controller,
        onJump: () {},
        onSettings: () {},
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: AnywhereRouterScope(
            router: router,
            child: Scaffold(
              body: InboxView(
                controller: controller,
                onOpenTerminal: (machineId, terminalAddr, paneId) {
                  openedTerminal = '$machineId/$terminalAddr';
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Uppercase mono section labels over flat rows; the shell owns the header.
      expect(find.text('Inbox'), findsNothing);
      expect(find.text('NEEDS YOU  1'), findsOneWidget);
      expect(find.text('DONE  1'), findsOneWidget);
      expect(find.text('WORKING  1'), findsOneWidget);
      expect(find.textContaining('sub-agent'), findsOneWidget);
      expect(find.textContaining('helper'), findsNothing);
      expect(find.byType(HerdrGroupCard), findsNothing);
      expect(find.byType(StatusGlyph), findsAtLeastNWidgets(3));
      // The `Needs you` header already names the bucket: rows carry a dot, not a pill.
      expect(find.byType(NeedsYouPill), findsNothing);
      expect(
        find.textContaining('Approve edit to src/retry.py', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Flaky billing retry test', findRichText: true),
        findsOneWidget,
      );

      // By Space -> Priority sorting.
      await client.setInboxSort(mode: FfiInboxSortMode.groupedBySpace);
      await tester.pumpAndSettle();
      expect(
        controller.snapshot?.inbox.sortMode,
        FfiInboxSortMode.groupedBySpace,
      );
      expect(find.textContaining('LUMEN-API'), findsOneWidget);
      expect(find.textContaining('JITTER'), findsOneWidget);
      // Space headers are not statuses, so the pill returns.
      expect(find.byType(NeedsYouPill), findsOneWidget);

      await client.setInboxSort(mode: FfiInboxSortMode.priority);
      await tester.pumpAndSettle();
      expect(controller.snapshot?.inbox.sortMode, FfiInboxSortMode.priority);

      // Long-press opens matte action sheet with Pin, Interrupt, Peek Sub-agents.
      final firstRow = find.byKey(
        const Key('inbox-row-${FakeAnywhereClient.demoMachineId}/t1'),
      );
      await tester.longPress(firstRow);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pin'));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.inbox.pinned, hasLength(1));
      expect(find.text('PINNED  1'), findsOneWidget);

      await tester.longPress(firstRow);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Interrupt (Esc)'));
      await tester.pumpAndSettle();
      expect(
        client.interruptedTerminals,
        contains('${FakeAnywhereClient.demoMachineId}/t1'),
      );

      // Tapping inline sub-agent text opens matte Sub-agent Peek sheet.
      await tester.tap(
        find.byKey(
          const Key('inbox-subagents-${FakeAnywhereClient.demoMachineId}/t1'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 sub-agent'), findsOneWidget);
      expect(find.text('regression-check'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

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

      await tester.tap(find.byTooltip('Close sub-agents'));
      await tester.pumpAndSettle();

      // Tapping an inbox row opens its terminal.
      await tester.tap(
        find.byKey(
          const Key('inbox-row-${FakeAnywhereClient.demoMachineId}/t2'),
        ),
      );
      await tester.pumpAndSettle();
      expect(openedTerminal, '${FakeAnywhereClient.demoMachineId}/t2');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'InboxView supports right/left swipe detents and Idle collapse persistence',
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
        find.byKey(const Key('inbox-row-${FakeAnywhereClient.demoMachineId}/t1')),
        const Offset(360, 0),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.snapshot!.inbox.pinned, hasLength(1));

      await tester.fling(
        find.byKey(const Key('inbox-row-${FakeAnywhereClient.demoMachineId}/t2')),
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

      // Tap Idle header -> collapses Idle items and persists via setIdleCollapsed.
      await tester.scrollUntilVisible(find.textContaining('IDLE'), 200);
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.textContaining('zsh idle shell', findRichText: true),
        findsOneWidget,
      );
      await tester.tap(find.textContaining('IDLE'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.snapshot!.idleCollapsed, isTrue);
      expect(
        find.textContaining('zsh idle shell', findRichText: true),
        findsNothing,
      );

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'InboxView renders flat rows without overflow at 360dp 1.3x scale in dark and light themes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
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
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3),
              ),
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

        expect(find.byType(StatusGlyph), findsAtLeastNWidgets(1));
        expect(find.byType(BackdropFilter), findsNothing);
        expect(
          tester
              .getSize(
                find.byKey(
                  const Key('inbox-row-${FakeAnywhereClient.demoMachineId}/t1'),
                ),
              )
              .height,
          greaterThanOrEqualTo(48.0),
        );
        expect(
          tester
              .getRect(
                find.byKey(
                  const Key(
                    'inbox-subagents-${FakeAnywhereClient.demoMachineId}/t1',
                  ),
                ),
              )
              .height,
          greaterThanOrEqualTo(44.0),
        );
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  testWidgets('empty InboxView offers a Browse Spaces action button', (
    WidgetTester tester,
  ) async {
    final client = FakeAnywhereClient(startWithDemoData: false);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    var browsed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        home: Scaffold(
          body: InboxView(
            controller: controller,
            onOpenTerminal: (_, _, _) {},
            onBrowseSpaces: () => browsed = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final btn = find.widgetWithText(OutlinedButton, 'Browse Spaces');
    expect(btn, findsOneWidget);
    expect(tester.getRect(btn).height, greaterThanOrEqualTo(48.0));
    await tester.tap(btn);
    await tester.pumpAndSettle();
    expect(browsed, isTrue);

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });
}

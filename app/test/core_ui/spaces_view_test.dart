import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import 'package:anywhere/core/snapshot_queries.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/features/spaces/spaces_view.dart';
import 'package:anywhere/features/worktree/worktree_manager_sheet.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _SpacesSpyRouter extends AnywhereRouter {
  _SpacesSpyRouter({
    required super.controller,
    required this.onNewMenu,
    required this.onSettings,
    required this.onFiles,
    required this.onChanges,
    required this.onWorktrees,
    this.onMachines,
  }) : super(onOpenTerminal: (_, _, _) {});

  final VoidCallback onNewMenu;
  final VoidCallback onSettings;
  final VoidCallback onFiles;
  final VoidCallback onChanges;
  final VoidCallback onWorktrees;
  final VoidCallback? onMachines;

  @override
  Future<void> openMachines(BuildContext context) async {
    onMachines?.call();
  }

  @override
  Future<void> openNewMenu(
    BuildContext context, {
    String? machineId,
    String? spaceId,
    String? cwd,
  }) async {
    onNewMenu();
  }

  @override
  Future<void> openSettings(BuildContext context) async {
    onSettings();
  }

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
    onFiles();
  }

  @override
  Future<void> openChanges(
    BuildContext context, {
    required String machineId,
    required String repoPath,
  }) async {
    onChanges();
  }

  @override
  Future<void> openWorktreeManager(
    BuildContext context, {
    required String machineId,
    required String repoPath,
    String? spaceId,
    WorktreeInitialAction initialAction = WorktreeInitialAction.none,
  }) async {
    onWorktrees();
  }
}

class _SpacesTestClient extends FakeAnywhereClient {
  _SpacesTestClient() : super(startWithDemoData: true);

  int reopenCalls = 0;
  final List<(String, int)> recordedReorders = <(String, int)>[];
  List<FfiHostReadinessIssue> readinessIssues = const <FfiHostReadinessIssue>[];

  @override
  Future<List<FfiHostReadinessIssue>> checkHostReadiness({
    required String machineId,
  }) async =>
      readinessIssues;

  @override
  Future<void> spaceReorder({
    required String spaceId,
    required int index1Based,
  }) async {
    recordedReorders.add((spaceId, index1Based));
  }

  @override
  Future<FfiReopenedTab> reopenRecent() async {
    reopenCalls++;
    return super.reopenRecent();
  }
}

void main() {
  testWidgets(
    'SpacesView renders flat machine-grouped Space rows without tree indentation and opens the overview on tap',
    (WidgetTester tester) async {
      final client = _SpacesTestClient()
        ..readinessIssues = const <FfiHostReadinessIssue>[
          FfiHostReadinessIssue(
            kind: FfiHostReadinessKind.linuxLingerDisabled,
            user: 'demo',
            command: 'loginctl enable-linger demo',
          ),
        ];
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      // Seed a closed recent tab so Recent sheet can restore it.
      await client.tabClose(tabId: 'old-tab');

      String? openedOverviewSpace;
      String? openedOverviewTab;
      var filesOpened = false;
      var changesOpened = false;
      var worktreesOpened = false;
      var machinesOpened = false;

      final router = _SpacesSpyRouter(
        controller: controller,
        onNewMenu: () {},
        onSettings: () {},
        onFiles: () => filesOpened = true,
        onChanges: () => changesOpened = true,
        onWorktrees: () => worktreesOpened = true,
        onMachines: () => machinesOpened = true,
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
              body: SpacesView(
                controller: controller,
                onOpenTerminal: (_, _, _) {},
                onOpenSpaceOverview: (space, {tabId}) {
                  openedOverviewSpace = space.id;
                  openedOverviewTab = tabId;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Flat machine-grouped Space rows, zero tree connector, zero inline PaneMapIcon.
      expect(find.text('Spaces'), findsNothing);
      expect(
        find.textContaining(FakeAnywhereClient.demoMachineId.toUpperCase()),
        findsOneWidget,
      );
      expect(find.textContaining('Linger disabled'), findsOneWidget);
      await tester.tap(find.textContaining('Linger disabled'));
      await tester.pumpAndSettle();
      expect(machinesOpened, isTrue);

      // Single-tap overflow button exposes Space actions without requiring long-press.
      final spaceActionsBtn = find.byKey(
        const Key('space-actions-${FakeAnywhereClient.demoMachineId}/s-lumen'),
      );
      expect(spaceActionsBtn, findsOneWidget);
      expect(tester.getRect(spaceActionsBtn).height, greaterThanOrEqualTo(48));
      await tester.tap(spaceActionsBtn);
      await tester.pumpAndSettle();
      expect(find.text('Rename'), findsOneWidget);
      Navigator.of(tester.element(find.text('Rename'))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(HerdrGroupCard), findsNothing);
      expect(find.byType(AttentionCountPill), findsOneWidget);
      expect(find.text('lumen-api'), findsOneWidget);
      expect(find.text('jitter'), findsOneWidget);
      expect(find.text('feat/jitter'), findsOneWidget);
      expect(find.byKey(const Key('worktree-connector')), findsNothing);
      expect(find.byType(PaneMapIcon), findsNothing);

      // Worktree Space sits flush at the same horizontal alignment as root Spaces (no tree indentation).
      final parentX = tester.getTopLeft(find.text('lumen-api')).dx;
      final childX = tester.getTopLeft(find.text('jitter')).dx;
      expect(childX, closeTo(parentX, 0.5));

      // Open Recent closed tabs sheet and restore a tab.
      await tester.tap(find.textContaining('Recent closed tabs'));
      await tester.pumpAndSettle();
      expect(find.text('Recent Closed Tabs'), findsOneWidget);
      expect(find.text('old-tab'), findsOneWidget);
      await tester.tap(find.text('Reopen'));
      await tester.pumpAndSettle();
      expect(client.reopenCalls, 1);

      // Long-press on Space row opens Space actions sheet.
      await tester.longPress(find.text('lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Files'));
      await tester.pumpAndSettle();
      expect(filesOpened, isTrue);

      await tester.longPress(find.text('lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Changes'));
      await tester.pumpAndSettle();
      expect(changesOpened, isTrue);

      await tester.longPress(find.text('lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Worktrees'));
      await tester.pumpAndSettle();
      expect(worktreesOpened, isTrue);

      // Tapping a Space opens its Pane Overview on the active tab.
      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(openedOverviewSpace, '${FakeAnywhereClient.demoMachineId}/s-lumen');
      expect(openedOverviewTab, '${FakeAnywhereClient.demoMachineId}/tb-retry');

      // Rebuilt machine state shows inline "rebuilt · Connect" pill.
      await client.disconnectMachine(
        machineId: FakeAnywhereClient.demoMachineId,
        rebuilt: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('rebuilt · Connect'), findsWidgets);
      final rebuiltBtn = find.byKey(
        const Key('spaces-rebuilt-${FakeAnywhereClient.demoMachineId}'),
      );
      expect(tester.getRect(rebuiltBtn).height, greaterThanOrEqualTo(48));

      // Offline machine with zero spaces displays a one-tap Connect button.
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'm-offline-1',
          name: 'cold-box',
          host: '10.0.0.9',
          port: 22,
          username: 'dev',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.one,
          updatedMs: BigInt.one,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('spaces-connect-m-offline-1')), findsOneWidget);
      expect(find.text('offline'), findsOneWidget);

      client.setMachineState('m-offline-1', FfiMachineConnectionState.degraded);
      await tester.pumpAndSettle();
      expect(find.text('degraded'), findsOneWidget);
      expect(find.text('offline'), findsNothing);

      client.setMachineState(
        'm-offline-1',
        FfiMachineConnectionState.authPaused,
      );
      await tester.pumpAndSettle();
      expect(find.text('auth paused'), findsOneWidget);
      expect(find.text('offline'), findsNothing);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'SpacesView renders cleanly in dark and light themes at 360dp 1.3x text scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in AnywhereThemePreset.values) {
        final client = _SpacesTestClient();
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
              body: SpacesView(
                controller: controller,
                onOpenTerminal: (_, _, _) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(BackdropFilter), findsNothing);
        expect(tester.takeException(), isNull);


        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  test('spaceTabDisplayLabel surfaces pane names for auto-numbered unnamed tabs', () {
    expect(
      spaceTabDisplayLabel(
        const FfiTabSnapshot(
          id: 'm/t1',
          name: '1',
          named: false,
          active: true,
          settled: false,
          panes: <FfiPaneSnapshot>[
            FfiPaneSnapshot(
              id: 'm/p1',
              name: 'pi-agent',
              status: 'working',
              focused: true,
            ),
          ],
          root: FfiLayoutNode(
            id: 'm/p1',
            kind: FfiLayoutNodeKind.block,
            children: <FfiLayoutNode>[],
          ),
        ),
      ),
      'pi-agent',
    );
    expect(
      spaceTabDisplayLabel(
        const FfiTabSnapshot(
          id: 'm/t2',
          name: 'agents',
          named: true,
          active: true,
          settled: false,
          panes: <FfiPaneSnapshot>[
            FfiPaneSnapshot(
              id: 'm/p2',
              name: 'Claude Code',
              status: 'blocked',
              focused: true,
            ),
          ],
          root: FfiLayoutNode(
            id: 'm/p2',
            kind: FfiLayoutNodeKind.block,
            children: <FfiLayoutNode>[],
          ),
        ),
      ),
      'agents',
    );
  });
}

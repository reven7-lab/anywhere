import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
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
  }) : super(onOpenTerminal: (_, _, _) {});

  final VoidCallback onNewMenu;
  final VoidCallback onSettings;
  final VoidCallback onFiles;
  final VoidCallback onChanges;
  final VoidCallback onWorktrees;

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
    'SpacesView displays machine grouped cards, single-letter tiles, miniature tab maps, attention counts, worktree indentation, and long-press actions',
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
      var newMenuOpened = false;
      var settingsOpened = false;
      var filesOpened = false;
      var changesOpened = false;
      var worktreesOpened = false;

      final router = _SpacesSpyRouter(
        controller: controller,
        onNewMenu: () => newMenuOpened = true,
        onSettings: () => settingsOpened = true,
        onFiles: () => filesOpened = true,
        onChanges: () => changesOpened = true,
        onWorktrees: () => worktreesOpened = true,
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
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Machine group header, readiness badge, grouped HerdrGroupCard, and single-letter tiles.
      expect(find.text('Spaces'), findsOneWidget);
      expect(find.text(FakeAnywhereClient.demoMachineId), findsOneWidget);
      expect(find.textContaining('Linger disabled'), findsOneWidget);
      expect(find.byType(HerdrGroupCard), findsAtLeastNWidgets(1));
      expect(find.byType(AttentionCountPill), findsOneWidget);
      expect(find.text('L'), findsOneWidget);
      expect(find.text('J'), findsOneWidget);

      // Space rows, worktree branch text, and miniature tab wireframe maps.
      expect(find.text('lumen-api'), findsOneWidget);
      expect(find.text('jitter'), findsOneWidget);
      expect(find.text('feat/jitter'), findsOneWidget);
      expect(find.byType(PaneMapIcon), findsNWidgets(2));

      // Verify worktree child row is visually indented relative to parent row.
      final parentX = tester.getTopLeft(find.text('lumen-api')).dx;
      final childX = tester.getTopLeft(find.text('jitter')).dx;
      expect(childX, greaterThan(parentX));

      // Open Recent closed tabs sheet and restore a tab.
      await tester.tap(find.textContaining('Recent closed tabs'));
      await tester.pumpAndSettle();
      expect(find.text('Recent Closed Tabs'), findsOneWidget);
      expect(find.text('old-tab'), findsOneWidget);
      await tester.tap(find.text('Reopen'));
      await tester.pumpAndSettle();
      expect(client.reopenCalls, 1);

      // Header + New & Settings buttons invoke delegates.
      await tester.tap(find.byTooltip('New'));
      await tester.tap(find.byTooltip('Settings'));
      await tester.pump();
      expect(newMenuOpened, isTrue);
      expect(settingsOpened, isTrue);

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

      // Tapping a Space row opens Space Pane Overview.
      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(openedOverviewSpace, '${FakeAnywhereClient.demoMachineId}/s-lumen');

      // Rebuilt machine state shows inline "rebuilt · Connect" pill.
      await client.disconnectMachine(
        machineId: FakeAnywhereClient.demoMachineId,
        rebuilt: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('rebuilt · Connect'), findsWidgets);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'SpacesView isolates worktree connector in RepaintBoundary and renders cleanly across all themes at 360dp 1.3x text scale',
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

        final connector = find.byKey(const Key('worktree-connector'));
        expect(connector, findsOneWidget);
        expect(
          find.ancestor(
            of: connector,
            matching: find.byType(RepaintBoundary),
          ),
          findsWidgets,
        );
        expect(find.byType(PaneMapIcon), findsNWidgets(2));
        expect(find.byType(BackdropFilter), findsNothing);
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  testWidgets(
    'SpacesView renders multi-pane partition breakdown and smart pane labels for auto-numbered tabs',
    (WidgetTester tester) async {
      final client = _SpacesTestClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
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

      // Multi-pane tab ('agents') reveals its pane count and live pane chips.
      expect(find.text('agents'), findsOneWidget);
      expect(find.text('3 panes'), findsOneWidget);
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('Codex'), findsOneWidget);
      expect(find.text('zsh'), findsOneWidget);

      // Single-pane named tab ('bench') shows its label without redundant pane count.
      expect(find.text('bench'), findsOneWidget);

      // Auto-numbered unnamed single-pane tabs surface the underlying pane name.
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

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );
}

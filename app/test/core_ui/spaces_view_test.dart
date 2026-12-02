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
    'SpacesView renders flat machine-grouped Spaces at Level 1 without tree indentation and drills down to Tabs on tap',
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
                  openedOverviewTab = tabId;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Level 1: flat machine-grouped Space cards, zero tree connector, zero inline PaneMapIcon.
      expect(find.text('Spaces'), findsOneWidget);
      expect(find.text(FakeAnywhereClient.demoMachineId), findsOneWidget);
      expect(find.textContaining('Linger disabled'), findsOneWidget);
      expect(find.byType(HerdrGroupCard), findsAtLeastNWidgets(1));
      expect(find.byType(AttentionCountPill), findsOneWidget);
      expect(find.text('L'), findsOneWidget);
      expect(find.text('J'), findsOneWidget);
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

      // Tapping a Space drills into Level 2 (Space -> Tabs), showing its Tabs and linked Worktrees.
      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to Spaces'), findsOneWidget);
      expect(find.text('Tabs'), findsOneWidget);
      expect(find.text('agents'), findsOneWidget);
      expect(find.byType(PaneMapIcon), findsOneWidget);
      expect(find.text('Worktrees'), findsOneWidget);
      expect(find.text('jitter'), findsOneWidget);

      // Tapping a Tab opens Level 3 (Space Pane Overview) for that exact tab.
      await tester.tap(find.text('agents'));
      await tester.pumpAndSettle();
      expect(openedOverviewSpace, '${FakeAnywhereClient.demoMachineId}/s-lumen');
      expect(openedOverviewTab, '${FakeAnywhereClient.demoMachineId}/tb-retry');

      // Tapping Back returns cleanly to Level 1 (Spaces).
      await tester.tap(find.byTooltip('Back to Spaces'));
      await tester.pumpAndSettle();
      expect(find.text('Spaces'), findsOneWidget);
      expect(find.byTooltip('Back to Spaces'), findsNothing);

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
    'SpacesView renders Level 1 and Level 2 cleanly across all themes at 360dp 1.3x text scale',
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

        // Drill into Level 2 (Space Tabs) and verify zero overflow at 360dp 1.3x.
        await tester.tap(find.text('lumen-api'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Back to Spaces'), findsOneWidget);
        expect(find.text('agents'), findsOneWidget);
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

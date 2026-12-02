import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/app_routes.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/features/spaces/spaces_view.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
    'SpacesView displays machine groups, git branch pills, worktree nesting, micro pane topology, and space actions',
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

      String? openedTerminal;
      var newMenuOpened = false;
      var filesOpened = false;
      var changesOpened = false;
      var worktreesOpened = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: SpacesView(
              controller: controller,
              delegates: AnywhereExtendedDelegates(
                openNewMenu: (context, {machineId, spaceId, cwd}) async {
                  newMenuOpened = true;
                },
                openFiles: (
                  context, {
                  required machineId,
                  required rootPath,
                  highlightFilePath,
                  highlightLine,
                  highlightEndLine,
                  onInsertPath,
                }) async {
                  filesOpened = true;
                },
                openChanges: (context, {required machineId, required repoPath}) async {
                  changesOpened = true;
                },
                openWorktreeManager: (
                  context, {
                  required machineId,
                  required repoPath,
                  spaceId,
                }) async {
                  worktreesOpened = true;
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

      // Machine group + host readiness warning chip.
      expect(find.text('Spaces'), findsOneWidget);
      expect(find.text(FakeAnywhereClient.demoMachineId), findsOneWidget);
      expect(find.textContaining('Linger disabled'), findsOneWidget);

      // Space cards, git branch/ahead/dirty pills, worktree child, and PaneTopologyMiniMap.
      expect(find.text('lumen-api'), findsOneWidget);
      expect(find.text('jitter'), findsOneWidget);
      expect(find.textContaining('main'), findsOneWidget);
      expect(find.textContaining('feat/jitter'), findsOneWidget);
      expect(find.byType(PaneTopologyMiniMap), findsNWidgets(2));

      // Verify worktree child card is visually indented relative to parent card.
      final parentX = tester.getTopLeft(find.text('lumen-api')).dx;
      final childX = tester.getTopLeft(find.text('jitter')).dx;
      expect(childX, greaterThan(parentX));

      // Open Recent sheet and restore a closed tab.
      await tester.tap(find.byTooltip('Recent tabs'));
      await tester.pumpAndSettle();
      expect(find.text('Recent Closed Tabs'), findsOneWidget);
      expect(find.text('old-tab'), findsOneWidget);
      await tester.tap(find.text('Reopen'));
      await tester.pumpAndSettle();
      expect(client.reopenCalls, 1);

      // Tap + New button.
      await tester.tap(find.byTooltip('New space or agent'));
      await tester.pump();
      expect(newMenuOpened, isTrue);

      // Overflow menu triggers Files, Changes, Worktrees, Rename, Recolor, Move.
      await tester.tap(find.byTooltip('Actions for lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Files'));
      await tester.pumpAndSettle();
      expect(filesOpened, isTrue);

      await tester.tap(find.byTooltip('Actions for lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Changes'));
      await tester.pumpAndSettle();
      expect(changesOpened, isTrue);

      await tester.tap(find.byTooltip('Actions for lumen-api'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Worktrees'));
      await tester.pumpAndSettle();
      expect(worktreesOpened, isTrue);

      // Tap a space card -> opens its active terminal.
      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(openedTerminal, '${FakeAnywhereClient.demoMachineId}/t1');

      // Rebuilt machine state shows inline "rebuilt · Connect" button.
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
    'SpacesView isolates worktree L-branch connector in RepaintBoundary and renders cleanly across all themes at 360dp 1.3x text scale',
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
        expect(find.byType(PaneTopologyMiniMap), findsNWidgets(2));
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

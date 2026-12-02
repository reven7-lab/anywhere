import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/new_menu/new_terminal_menu_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late TestAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = TestAnywhereClient(startWithDemoData: true);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  Future<void> initController(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'loads cached known agents and templates, supports background force refresh, and launches agent',
    (WidgetTester tester) async {
      await initController(tester);
      client.agentsBundleOverride = const FfiKnownAgentsBundle(
        agents: <FfiKnownAgent>[
          FfiKnownAgent(
            key: 'claude',
            name: 'Claude Code',
            tint: true,
            run: <String>['claude', '--dangerously-skip-permissions'],
            installed: true,
          ),
          FfiKnownAgent(
            key: 'aider',
            name: 'Aider',
            tint: false,
            run: <String>['aider'],
            installed: false,
          ),
        ],
        templates: <FfiTemplateInfo>[
          FfiTemplateInfo(
            name: 'reviewer',
            description: 'Focused code reviewer',
            command: 'claude --role reviewer',
          ),
        ],
        fromCache: true,
        stale: false,
      );

      var openedTerminal = 0;
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: NewTerminalMenuSheet(
            controller: controller,
            machineId: 'demo-studio',
            spaceId: 'demo-studio/s-lumen',
            cwd: '/home/demo/lumen-api',
            onOpenTerminalView: () => openedTerminal++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(client.recordedAgentsRefreshFlags, <bool>[false]);
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('reviewer'), findsOneWidget);
      expect(find.text('Focused code reviewer'), findsOneWidget);

      // Force refresh button triggers forceRefresh: true
      await tester.tap(
        find.byKey(const ValueKey<String>('new-menu-refresh-btn')),
      );
      await tester.pumpAndSettle();
      expect(client.recordedAgentsRefreshFlags, <bool>[false, true]);

      // Tap installed agent launches runNewTerminalOrAgent
      await tester.tap(find.byKey(const ValueKey<String>('agent-tile-claude')));
      await tester.pumpAndSettle();

      expect(client.recordedLaunchedRuns, hasLength(1));
      expect(
        client.recordedLaunchedRuns.single.argv,
        <String>['claude', '--dangerously-skip-permissions'],
      );
      expect(openedTerminal, 1);
    },
  );

  testWidgets('launches Default Shell (Terminal) with empty argv', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    var openedTerminal = 0;

    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: NewTerminalMenuSheet(
          controller: controller,
          machineId: 'demo-studio',
          spaceId: 'demo-studio/s-lumen',
          cwd: '/home/demo/lumen-api',
          onOpenTerminalView: () => openedTerminal++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Default Shell (Terminal)'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey<String>('new-menu-default-shell')),
    );
    await tester.pumpAndSettle();

    expect(client.recordedLaunchedRuns, hasLength(1));
    expect(client.recordedLaunchedRuns.single.argv, isEmpty);
    expect(client.recordedLaunchedRuns.single.cwd, '/home/demo/lumen-api');
    expect(openedTerminal, 1);
  });

  testWidgets('launches template and custom command with optional cwd', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    var openedTerminal = 0;

    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: NewTerminalMenuSheet(
          controller: controller,
          machineId: 'demo-studio',
          spaceId: 'demo-studio/s-lumen',
          cwd: '/home/demo/lumen-api',
          onOpenTerminalView: () => openedTerminal++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Launch template
    await tester.tap(find.byKey(const ValueKey<String>('template-tile-reviewer')));
    await tester.pumpAndSettle();
    expect(client.recordedLaunchedRuns, hasLength(1));
    expect(
      client.recordedLaunchedRuns.last.argv,
      <String>['claude', '--role', 'reviewer'],
    );
    expect(openedTerminal, 1);

    // Scroll to custom command section and launch with custom cwd
    final listScroll = find.byType(Scrollable).first;
    final cmdField = find.byKey(const ValueKey<String>('custom-cmd-field'));
    await tester.scrollUntilVisible(cmdField, 200, scrollable: listScroll);
    await tester.enterText(cmdField, 'cargo test --workspace');
    await tester.enterText(
      find.byKey(const ValueKey<String>('custom-cwd-field')),
      '/home/demo/lumen-api/crates',
    );
    final launchBtn = find.byKey(const ValueKey<String>('custom-cmd-launch'));
    await tester.scrollUntilVisible(launchBtn, 120, scrollable: listScroll);
    await tester.tap(launchBtn);
    await tester.pumpAndSettle();

    expect(client.recordedLaunchedRuns, hasLength(2));
    expect(
      client.recordedLaunchedRuns.last.argv,
      <String>['cargo', 'test', '--workspace'],
    );
    expect(
      client.recordedLaunchedRuns.last.cwd,
      '/home/demo/lumen-api/crates',
    );
  });

  testWidgets('creates a new Space and triggers worktree callbacks', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    var newWorktreeTapped = false;
    var openWorktreeTapped = false;

    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: NewTerminalMenuSheet(
          controller: controller,
          machineId: 'demo-studio',
          spaceId: 'demo-studio/s-lumen',
          cwd: '/home/demo/lumen-api',
          onOpenNewWorktree: () async => newWorktreeTapped = true,
          onOpenExistingWorktree: () async => openWorktreeTapped = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listScroll = find.byType(Scrollable).first;
    final newWtBtn = find.byKey(const ValueKey<String>('action-new-worktree'));
    await tester.scrollUntilVisible(newWtBtn, 200, scrollable: listScroll);
    await tester.tap(newWtBtn);
    await tester.pumpAndSettle();
    expect(newWorktreeTapped, isTrue);

    final openWtBtn = find.byKey(const ValueKey<String>('action-open-worktree'));
    await tester.scrollUntilVisible(openWtBtn, 200, scrollable: listScroll);
    await tester.tap(openWtBtn);
    await tester.pumpAndSettle();
    expect(openWorktreeTapped, isTrue);

    // Create a New Space with color and user-chosen Leading Emoji
    final newSpaceBtn = find.byKey(const ValueKey<String>('action-new-space'));
    await tester.scrollUntilVisible(newSpaceBtn, 200, scrollable: listScroll);
    await tester.tap(newSpaceBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('new-space-name-field')),
      'billing-svc',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('new-space-folder-field')),
      '/home/demo/billing-svc',
    );
    await tester.tap(find.byKey(const ValueKey<String>('new-space-submit')));
    await tester.pumpAndSettle();

    expect(
      controller.snapshot!.spaces.any((s) => s.name == 'billing-svc'),
      isTrue,
    );
  });
}

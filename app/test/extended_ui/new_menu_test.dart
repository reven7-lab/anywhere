import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/new_menu/new_terminal_menu_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: true);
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
            run: <String>['claude'],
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
      // Stage 1 lists no launch targets and no per-Agent play buttons.
      expect(
        find.byKey(const ValueKey<String>('new-menu-start-btn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('agent-tile-claude')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey<String>('new-menu-default-shell')),
        findsNothing,
      );

      // Force refresh button triggers forceRefresh: true
      await tester.tap(
        find.byKey(const ValueKey<String>('new-menu-refresh-btn')),
      );
      await tester.pumpAndSettle();
      expect(client.recordedAgentsRefreshFlags, <bool>[false, true]);

      // The one entry into a launch reveals the list of what can run here.
      await tester.tap(
        find.byKey(const ValueKey<String>('new-menu-start-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Claude Code'), findsOneWidget);
      expect(find.text('reviewer'), findsOneWidget);
      expect(find.text('Focused code reviewer'), findsOneWidget);

      // Choosing the Agent launches its bundled argv plus the configured flags.
      await tester.tap(find.byKey(const ValueKey<String>('agent-tile-claude')));
      await tester.pumpAndSettle();

      expect(client.recordedLaunchedRuns, hasLength(1));
      expect(
        client.recordedLaunchedRuns.single.argv,
        <String>['claude', '--dangerously-skip-permissions'],
      );
      expect(client.recordedLaunchedRuns.single.name, 'Claude Code');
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

    await tester.tap(
      find.byKey(const ValueKey<String>('new-menu-start-btn')),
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

  testWidgets('launches a custom command from stage 1 with its own cwd', (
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

    expect(client.recordedLaunchedRuns, hasLength(1));
    expect(
      client.recordedLaunchedRuns.single.argv,
      <String>['cargo', 'test', '--workspace'],
    );
    expect(
      client.recordedLaunchedRuns.single.cwd,
      '/home/demo/lumen-api/crates',
    );
    expect(openedTerminal, 1);
  });

  testWidgets('launches a template from the stage 2 launch list', (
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

    await tester.tap(
      find.byKey(const ValueKey<String>('new-menu-start-btn')),
    );
    await tester.pumpAndSettle();

    final listScroll = find.byType(Scrollable).first;
    final templateTile = find.byKey(
      const ValueKey<String>('template-tile-reviewer'),
    );
    await tester.scrollUntilVisible(templateTile, 200, scrollable: listScroll);
    await tester.tap(templateTile);
    await tester.pumpAndSettle();

    expect(client.recordedLaunchedRuns, hasLength(1));
    expect(
      client.recordedLaunchedRuns.single.argv,
      <String>['claude', '--role', 'reviewer'],
    );
    expect(client.recordedLaunchedRuns.single.name, 'reviewer');
    expect(openedTerminal, 1);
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

  testWidgets(
    'picks a launch directory graphically, navigates parent/child folders, toggles hidden folders, and launches agent in the chosen folder',
    (WidgetTester tester) async {
      await initController(tester);
      client.directoryListingsByRoot['/home/demo/lumen-api'] =
          const FfiDirectoryListing(
            root: '/home/demo/lumen-api',
            relPath: '',
            entries: <FfiFileEntry>[
              FfiFileEntry(name: '.cache', relPath: '.cache', isDir: true),
              FfiFileEntry(name: 'crates', relPath: 'crates', isDir: true),
              FfiFileEntry(name: 'README.md', relPath: 'README.md', isDir: false),
            ],
            limited: false,
          );
      client.directoryListingsByRoot['/home/demo'] = const FfiDirectoryListing(
        root: '/home/demo',
        relPath: '',
        entries: <FfiFileEntry>[
          FfiFileEntry(name: 'lumen-api', relPath: 'lumen-api', isDir: true),
          FfiFileEntry(name: 'other-repo', relPath: 'other-repo', isDir: true),
        ],
        limited: false,
      );
      client.directoryListingsByRoot['/home/demo/other-repo'] =
          const FfiDirectoryListing(
            root: '/home/demo/other-repo',
            relPath: '',
            entries: <FfiFileEntry>[],
            limited: false,
          );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: NewTerminalMenuSheet(
            controller: controller,
            machineId: 'demo-studio',
            spaceId: 'demo-studio/s-lumen',
            cwd: '/home/demo/lumen-api',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open graphical folder picker from the top launch-directory row.
      await tester.tap(
        find.byKey(const ValueKey<String>('new-menu-launch-dir-btn')),
      );
      await tester.pumpAndSettle();

      // Only non-hidden subdirectories show by default (files and dot-dirs stay hidden).
      expect(find.text('crates'), findsOneWidget);
      expect(find.text('README.md'), findsNothing);
      expect(find.text('.cache'), findsNothing);

      // Toggling hidden folders reveals '.cache'.
      await tester.tap(
        find.byKey(const ValueKey<String>('dir-picker-toggle-hidden')),
      );
      await tester.pumpAndSettle();
      expect(find.text('.cache'), findsOneWidget);

      // Navigate up to parent '/home/demo' and enter 'other-repo'.
      await tester.tap(find.byKey(const ValueKey<String>('dir-picker-parent')));
      await tester.pumpAndSettle();
      expect(find.text('other-repo'), findsOneWidget);

      await tester.tap(find.text('other-repo'));
      await tester.pumpAndSettle();

      // Confirm selected directory.
      await tester.tap(find.byKey(const ValueKey<String>('dir-picker-confirm')));
      await tester.pumpAndSettle();

      // Choosing an Agent in the launch list uses '/home/demo/other-repo' and does not force the old Space.
      await tester.tap(
        find.byKey(const ValueKey<String>('new-menu-start-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('agent-tile-claude')));
      await tester.pumpAndSettle();

      expect(client.recordedLaunchedRuns, hasLength(1));
      expect(client.recordedLaunchedRuns.single.cwd, '/home/demo/other-repo');
      expect(client.recordedLaunchedRuns.single.spaceId, isNull);
    },
  );
}

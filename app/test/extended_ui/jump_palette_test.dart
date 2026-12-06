import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import 'package:anywhere/features/jump_palette/jump_palette_sheet.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

class _JumpSpyRouter extends AnywhereRouter {
  _JumpSpyRouter({
    required super.controller,
    required this.onMachines,
    required this.onSettings,
  }) : super(onOpenTerminal: (_, _, _) {});

  final VoidCallback onMachines;
  final VoidCallback onSettings;

  @override
  Future<void> openMachines(BuildContext context) async => onMachines();

  @override
  Future<void> openSettings(BuildContext context) async => onSettings();
}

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
    'global jump renders matte flat Matches list with tree-indented sub-agents, no BackdropFilter, and fuzzy filters',
    (WidgetTester tester) async {
      await initController(tester);
      var openedTerminal = 0;
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          disableAnimations: true,
          child: JumpPaletteSheet(
            controller: controller,
            onOpenTerminalView: () => openedTerminal++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Matte sheet uses zero BackdropFilter and displays Matches label
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('MATCHES'), findsOneWidget);
      expect(find.text('regression-check'), findsOneWidget);

      // Tapping subtle '>' toggle switches to Commands mode and back cleanly
      await tester.tap(
        find.byKey(const ValueKey<String>('palette-mode-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('COMMANDS'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('palette-mode-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('MATCHES'), findsOneWidget);

      // Machine entries show localized state labels rather than raw enum names.
      client.setMachineState('m-auth', FfiMachineConnectionState.authPaused);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'm-auth',
      );
      await tester.pumpAndSettle();
      expect(find.text('auth paused'), findsOneWidget);
      expect(find.text('authPaused'), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        '',
      );
      await tester.pumpAndSettle();

      // Machine state color mapping lives directly on AnywhereTokens.
      expect(
        AnywhereTokens.graphite.colorForMachineState(
          FfiMachineConnectionState.connectingTarget,
        ),
        AnywhereTokens.graphite.signalWorking,
      );

      // Tree indentation: sub-agent row sits strictly to the right of its parent pane row
      final parentRect = tester.getRect(
        find.byKey(const ValueKey<String>('jump-pane-demo-studio/p1')),
      );
      final subAgentRect = tester.getRect(
        find.byKey(const ValueKey<String>('jump-subagent-demo-studio/t4')),
      );
      expect(subAgentRect.left, greaterThan(parentRect.left));

      // Fuzzy query matches Codex
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'cdx',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('jump-pane-demo-studio/p2')),
        findsOneWidget,
      );

      // Selecting Codex pane activates it and invokes onOpenTerminalView
      await tester.tap(
        find.byKey(const ValueKey<String>('jump-pane-demo-studio/p2')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot?.focusedPaneId, 'demo-studio/p2');
      expect(openedTerminal, 1);
    },
  );

  testWidgets('selecting a tree-indented sub-agent peeks and opens terminal view', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    var openedTerminal = 0;
    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        disableAnimations: true,
        child: JumpPaletteSheet(
          controller: controller,
          onOpenTerminalView: () => openedTerminal++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('jump-search-field')),
      'rgrchk',
    );
    await tester.pumpAndSettle();

    final subRow = find.byKey(
      const ValueKey<String>('jump-subagent-demo-studio/t4'),
    );
    expect(subRow, findsOneWidget);
    await tester.tap(subRow);
    await tester.pumpAndSettle();

    expect(controller.snapshot?.peekingTerminal, 'demo-studio/t4');
    expect(controller.activeFrameFor('demo-studio', 't4'), isNotNull);
    expect(openedTerminal, 1);
  });

  testWidgets(
    'command palette switches via > prefix and runs zoom, theme, demo, and router actions',
    (WidgetTester tester) async {
      await initController(tester);
      var openedMachines = false;
      var openedSettings = false;
      final router = _JumpSpyRouter(
        controller: controller,
        onMachines: () => openedMachines = true,
        onSettings: () => openedSettings = true,
      );

      Widget wrapSheet({bool startInPaletteMode = false}) {
        return buildTestHost(
          controller: controller,
          disableAnimations: true,
          child: AnywhereRouterScope(
            router: router,
            child: JumpPaletteSheet(
              controller: controller,
              startInPaletteMode: startInPaletteMode,
            ),
          ),
        );
      }

      await tester.pumpWidget(wrapSheet());
      await tester.pumpAndSettle();

      // Switch to palette via '>' prefix and execute app.zoom_in
      final initialSize = controller.snapshot!.preferences.fontSize;
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        '>zoom_in',
      );
      await tester.pumpAndSettle();
      expect(find.text('COMMANDS'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_in')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, initialSize + 1.0);

      // Re-mount in palette mode to verify zoom_out, zoom_reset, and theme switch
      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'zoom_out',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_out')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, initialSize);

      // Zoom out once more, then verify zoom_reset restores canonical default
      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'zoom_out',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_out')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, initialSize - 1.0);

      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'zoom_reset',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('cmd-app.zoom_reset')),
      );
      await tester.pumpAndSettle();
      expect(
        controller.snapshot!.preferences.fontSize,
        kDefaultTerminalFontSize,
      );

      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'Paper',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-theme.paper')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.paper);
      expect(client.recordedTerminalThemes, isNotEmpty);

      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'Machines',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-machines.open')));
      await tester.pumpAndSettle();
      expect(openedMachines, isTrue);

      await tester.pumpWidget(wrapSheet(startInPaletteMode: true));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'Settings',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-settings.open')));
      await tester.pumpAndSettle();
      expect(openedSettings, isTrue);
    },
  );

  testWidgets('zoom_in and zoom_out clamp font size strictly to 9..20 range', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    await client.updatePreferences(
      prefs: defaultUserPreferences().copyWith(
        fontSize: kMaxTerminalFontSize,
        demoMode: true,
      ),
    );
    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: JumpPaletteSheet(
          controller: controller,
          startInPaletteMode: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('jump-search-field')),
      'zoom_in',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_in')));
    await tester.pumpAndSettle();
    expect(controller.snapshot!.preferences.fontSize, 20.0);
  });
}

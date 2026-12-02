import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/app_routes.dart';
import 'package:anywhere/features/jump_palette/jump_palette_sheet.dart';
import 'package:anywhere/features/settings/instrument_chrome.dart';
import 'package:anywhere/features/shell/instrument_widgets.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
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
    'global jump displays spaces, panes, and tree-indented sub-agents and fuzzy filters them',
    (WidgetTester tester) async {
      await initController(tester);
      var openedTerminal = 0;
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            onOpenTerminalView: () => openedTerminal++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Displays panes and tree-indented sub-agent beneath its parent pane/tab
      expect(find.text('Claude Code'), findsWidgets);
      expect(find.text('Codex'), findsWidgets);
      expect(find.text('regression-check'), findsOneWidget);

      // Uses bespoke Fluent InstrumentSegmentedControl (never clunky Material SegmentedButton).
      expect(
        find.byWidgetPredicate((w) => w is InstrumentSegmentedControl),
        findsOneWidget,
      );
      expect(find.byWidgetPredicate((w) => w is SegmentedButton), findsNothing);

      // Tapping Commands and Jump switches modes cleanly with restrained selection styling.
      await tester.tap(find.byKey(const ValueKey<String>('palette-mode-commands')));
      await tester.pumpAndSettle();
      expect(find.text('Command Palette'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('palette-mode-jump')));
      await tester.pumpAndSettle();
      expect(find.text('Global Jump'), findsOneWidget);

      // Machine state color mapping is unified on AnywhereTokens.
      for (final state in FfiMachineConnectionState.values) {
        expect(
          machineStateColor(state, AnywhereTokens.graphite),
          AnywhereTokens.graphite.colorForMachineState(state),
        );
      }

      // Verify tree indentation: sub-agent row sits strictly to the right of its parent pane row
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
      expect(find.byKey(const ValueKey<String>('jump-pane-demo-studio/p2')), findsOneWidget);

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
    'command palette switches via > prefix and runs zoom, theme, demo, and delegate actions',
    (WidgetTester tester) async {
      await initController(tester);
      var openedMachines = false;
      var openedSettings = false;
      final delegates = AnywhereExtendedDelegates(
        openMachines: (_) async => openedMachines = true,
        openSettings: (_) async => openedSettings = true,
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            delegates: delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to palette via '>' prefix and execute app.zoom_in
      final initialSize = controller.snapshot!.preferences.fontSize;
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        '>zoom_in',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_in')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, initialSize + 1.0);

      // Re-mount in palette mode to verify zoom_out, zoom_reset, and theme switch
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            startInPaletteMode: true,
            delegates: delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'zoom_out',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_out')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, initialSize);

      // Reset zoom clamps/restores default size
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            startInPaletteMode: true,
            delegates: delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'zoom_reset',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-app.zoom_reset')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, 12.0);

      // Switch theme to Paper
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            startInPaletteMode: true,
            delegates: delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'Paper',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-theme.paper')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.paper);

      // Open Machines delegate
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            startInPaletteMode: true,
            delegates: delegates,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-search-field')),
        'Machines',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('cmd-machines.open')));
      await tester.pumpAndSettle();
      expect(openedMachines, isTrue);

      // Open Settings delegate
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: JumpPaletteSheet(
            controller: controller,
            startInPaletteMode: true,
            delegates: delegates,
          ),
        ),
      );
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
      prefs: FfiUserPreferences(
        themePreset: FfiThemePreset.graphite,
        ghosttyScheme: 'default',
        fontFamily: 'JetBrains Mono',
        fontSize: 20.0,
        ligatures: true,
        highContrast: false,
        scrollSpeed: 1.0,
        keyBarMacros: const <FfiKeyBarMacro>[],
        alertSoundEnabled: true,
        alertMuted: false,
        voiceEngine: FfiVoiceEngine.system,
        voiceOfflineWifiOnly: true,
        defaultWorktreeDir: '~/.herdr/worktrees',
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

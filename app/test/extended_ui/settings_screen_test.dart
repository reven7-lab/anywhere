import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/settings/settings_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: true);
    platform = PlatformServices.fake(initialNetwork: NetworkStatus.cellular);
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
    'renders grouped Machines, Look, Input, and More sections and switches Appearance, Terminal theme, and Font via picker sheets',
    (WidgetTester tester) async {
      await initController(tester);
      tester.view.physicalSize = const Size(800, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Uppercase mono group labels
      expect(find.text('MACHINES'), findsOneWidget);
      expect(find.text('LOOK'), findsOneWidget);
      expect(find.text('INPUT'), findsOneWidget);
      expect(find.text('MORE'), findsOneWidget);

      // Machines list shows active machine with direct route and + Add machine
      expect(find.text('demo-studio'), findsOneWidget);
      expect(find.text('direct'), findsOneWidget);
      expect(find.text('Add machine'), findsOneWidget);

      // Look rows show current values and rounded icon badges
      expect(find.text('Appearance'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey<String>('settings-row-appearance')),
          matching: find.text('System'),
        ),
        findsOneWidget,
      );
      expect(find.text('Terminal theme'), findsOneWidget);
      expect(find.text('Ghostty Default'), findsOneWidget);
      expect(find.text('Font'), findsOneWidget);
      expect(find.text('JetBrains Mono 13'), findsOneWidget);
      expect(find.byType(SettingsBadgeIcon), findsWidgets);

      // 1. Appearance picker switches to Light, pushes resolved terminal theme, and closes cleanly in 2 taps
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-row-appearance')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('theme-option-paper')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.paper);
      expect(client.recordedTerminalThemes, hasLength(1));
      expect(find.text('Light'), findsOneWidget);

      // Switch to Dark via Appearance picker
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-row-appearance')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('theme-option-graphite')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.graphite);
      expect(client.recordedTerminalThemes, hasLength(2));

      // 2. Terminal theme sheet selects Tokyo Night and custom Ghostty paste
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-row-terminal-theme')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ghostty-scheme-tokyo-night')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ghosttyScheme, 'tokyo-night');
      expect(client.recordedTerminalThemes, isNotEmpty);

      // Re-open Terminal theme sheet to paste custom Ghostty config
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-row-terminal-theme')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('ghostty-paste-config-btn')),
      );
      await tester.pumpAndSettle();

      const customGhostty =
          'background = #101218\nforeground = #e2e8f0\ncursor-color = #f59e0b';
      await tester.enterText(
        find.byKey(const ValueKey<String>('ghostty-config-input')),
        customGhostty,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('ghostty-config-apply')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ghosttyScheme, customGhostty);
      // Dismiss Terminal theme sheet if still open
      if (find.byKey(const ValueKey<String>('ghostty-paste-config-btn'))
          .evaluate()
          .isNotEmpty) {
        Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
        await tester.pumpAndSettle();
      }

      // 3. Font sheet adjusts font size zoom, ligatures, contrast boost, and scroll speed
      await tester.tap(
        find.byKey(const ValueKey<String>('settings-row-font')),
      );
      await tester.pumpAndSettle();

      final beforeSize = controller.snapshot!.preferences.fontSize;
      await tester.tap(find.byKey(const ValueKey<String>('settings-zoom-in')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, beforeSize + 1.0);

      await tester.tap(
        find.byKey(const ValueKey<String>('settings-ligatures-toggle')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ligatures, isFalse);

      await tester.tap(
        find.byKey(const ValueKey<String>('settings-contrast-toggle')),
      );
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.highContrast, isTrue);

      final scrollSlider = find.byKey(
        const ValueKey<String>('settings-scroll-speed-slider'),
      );
      final sheetScroll = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(scrollSlider, 120, scrollable: sheetScroll);
      await tester.pumpAndSettle();
      await tester.drag(scrollSlider, const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.scrollSpeed, greaterThan(1.0));
    },
  );

  testWidgets(
    'edits agent launch args, configures dictation with Wi-Fi guard, toggles demo mode, and runs alerts and JSON backup',
    (WidgetTester tester) async {
      await initController(tester);
      final soundPlayer = platform.soundAlertPlayer as FakeSoundAlertPlayer;
      final netMonitor = platform.networkMonitor as FakeNetworkMonitor;
      var openedMachines = 0;

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: SettingsScreen(
            controller: controller,
            onOpenMachines: () => openedMachines++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mainScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;

      // Agent launch args sheet: edit an Agent's flags and verify persistence.
      final argsRow = find.byKey(
        const ValueKey<String>('settings-row-agent-launch-args'),
      );
      await tester.scrollUntilVisible(argsRow, 160, scrollable: mainScroll);
      await tester.tap(argsRow);
      await tester.pumpAndSettle();

      final claudeRow = find.byKey(
        const ValueKey<String>('agent-args-row-claude'),
      );
      final claudeRowRect = tester.getRect(claudeRow);
      final claudeLabelRect = tester.getRect(find.text('claude'));
      expect(claudeRowRect.height, greaterThanOrEqualTo(52));
      expect(claudeLabelRect.left - claudeRowRect.left, greaterThanOrEqualTo(12));

      await tester.tap(claudeRow);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.widgetWithText(TextButton, 'Cancel')).height,
        greaterThanOrEqualTo(48),
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('agent-args-args-field')),
        '--dangerously-skip-permissions --verbose',
      );
      await tester.tap(find.byKey(const ValueKey<String>('agent-args-save')));
      await tester.pumpAndSettle();
      // Editing preserves row ordering in place instead of moving it to the end.
      expect(controller.snapshot!.preferences.agentLaunchArgs.first.key, 'claude');
      expect(
        controller.snapshot!.preferences.agentLaunchArgs.first.args,
        '--dangerously-skip-permissions --verbose',
      );

      // Add dialog validates empty Agent key inline instead of silently doing nothing.
      await tester.tap(find.byKey(const ValueKey<String>('agent-args-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('agent-args-add-save')));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();

      // Dictation sheet: switch mode and enforce offline Wi-Fi guard
      final dictationRow = find.byKey(
        const ValueKey<String>('settings-row-dictation'),
      );
      await tester.scrollUntilVisible(
        dictationRow,
        160,
        scrollable: mainScroll,
      );
      await tester.tap(dictationRow);
      await tester.pumpAndSettle();

      final prepareBtn = find.byKey(
        const ValueKey<String>('voice-prepare-offline-btn'),
      );
      await tester.tap(prepareBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Wi-Fi'), findsWidgets);

      netMonitor.emit(NetworkStatus.wifi);
      await tester.tap(prepareBtn);
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('dictation-option-offlineWhisper')),
      );
      await tester.pumpAndSettle();
      expect(
        controller.snapshot!.preferences.voiceEngine,
        FfiVoiceEngine.offlineWhisper,
      );
      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();
      expect(find.text('On-device'), findsOneWidget);

      // More section: Demo mode inline switch
      final demoSwitch = find.byKey(
        const ValueKey<String>('settings-demo-mode-switch'),
      );
      await tester.scrollUntilVisible(demoSwitch, 160, scrollable: mainScroll);
      expect(controller.snapshot!.demoMode, isTrue);
      await tester.tap(demoSwitch);
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isFalse);
      await tester.tap(demoSwitch);
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isTrue);

      // Add machine row invokes callback
      final machinesRow = find.byKey(
        const ValueKey<String>('settings-add-machine'),
      );
      await tester.scrollUntilVisible(machinesRow, -200);
      tester.widget<HerdrSettingsRow>(machinesRow).onTap!();
      await tester.pumpAndSettle();
      expect(openedMachines, 1);

      // Alerts & backup sheet: sound previews and JSON export/import
      final alertsRow = find.byKey(
        const ValueKey<String>('settings-row-alerts-backup'),
      );
      await tester.scrollUntilVisible(alertsRow, 160, scrollable: mainScroll);
      await tester.ensureVisible(alertsRow);
      await tester.pumpAndSettle();
      await tester.tap(alertsRow);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('alert-preview-blocked')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('alert-preview-done')),
      );
      await tester.pumpAndSettle();
      expect(
        soundPlayer.playedTones,
        <AlertToneKind>[AlertToneKind.blocked, AlertToneKind.done],
      );

      final exportBtn = find.byKey(const ValueKey<String>('config-export-btn'));
      await tester.ensureVisible(exportBtn);
      await tester.tap(exportBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Private keys'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('config-export-copy')));
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge)
            .clipboardText,
        contains('"format_version":1'),
      );

      final importBtn = find.byKey(const ValueKey<String>('config-import-btn'));
      await tester.ensureVisible(importBtn);
      await tester.tap(importBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('config-import-input')),
        '{"format_version":1,"jump_hosts":[],"ssh_profiles":[]}',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('config-import-submit')),
      );
      await tester.pumpAndSettle();
      expect(client.recordedImportedJson, hasLength(1));

      Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
      await tester.pumpAndSettle();

      // About & licenses dialog displays version from AppEnvironmentBridge and libghostty-vt version
      final env = platform.appEnvironment as FakeAppEnvironmentBridge;
      env.appVersion = '3.4.5';
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: SettingsScreen(
            key: const ValueKey<String>('settings-version-check'),
            controller: controller,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final aboutScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first;
      final aboutRow = find.byKey(const ValueKey<String>('settings-row-about'));
      await tester.scrollUntilVisible(aboutRow, 160, scrollable: aboutScroll);
      await tester.ensureVisible(aboutRow);
      await tester.pumpAndSettle();
      expect(find.text('v3.4.5'), findsOneWidget);
      await tester.tap(aboutRow);
      await tester.pumpAndSettle();
      expect(find.textContaining('Version 3.4.5'), findsOneWidget);
      expect(
        find.textContaining('libghostty-vt ${client.vtLibraryVersion()}'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'fits grouped Settings layout cleanly on 360dp phone across dark Graphite and light Paper themes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await initController(tester);

      for (final preset in const <AnywhereThemePreset>[
        AnywhereThemePreset.graphite,
        AnywhereThemePreset.paper,
      ]) {
        await client.updatePreferences(
          prefs: controller.snapshot!.preferences.copyWith(
            themePreset: preset.toFfi(),
          ),
        );
        await tester.pumpWidget(
          buildTestHost(
            controller: controller,
            mediaSize: const Size(360, 800),
            child: SettingsScreen(
              key: ValueKey<String>('settings-${preset.name}'),
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(HerdrGroupCard), findsNWidgets(4));
        expect(find.byType(BackdropFilter), findsNothing);

        // Open Font sheet and verify single-row 3-segment stepper fits 360dp width
        await tester.tap(
          find.byKey(const ValueKey<String>('settings-row-font')),
        );
        await tester.pumpAndSettle();
        final outRect = tester.getRect(
          find.byKey(const ValueKey<String>('settings-zoom-out')),
        );
        final resetRect = tester.getRect(
          find.byKey(const ValueKey<String>('settings-zoom-reset')),
        );
        final inRect = tester.getRect(
          find.byKey(const ValueKey<String>('settings-zoom-in')),
        );
        expect(outRect.top, closeTo(resetRect.top, 0.5));
        expect(resetRect.top, closeTo(inRect.top, 0.5));
        expect(outRect.height, greaterThanOrEqualTo(48));
        expect(inRect.right, lessThanOrEqualTo(360));
        Navigator.of(tester.element(find.byType(SettingsScreen))).pop();
        await tester.pumpAndSettle();
      }
    },
  );
}

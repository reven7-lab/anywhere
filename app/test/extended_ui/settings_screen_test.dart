import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/settings/instrument_chrome.dart';
import 'package:anywhere/features/settings/settings_screen.dart';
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
    'updates theme presets, Ghostty config paste, typography, ligatures, contrast, and scroll speed',
    (WidgetTester tester) async {
      await initController(tester);

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Switch through theme preset swatches (Moss)
      await tester.tap(find.byKey(const ValueKey<String>('theme-swatch-moss')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.moss);

      // Select a built-in Ghostty terminal theme
      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      final tokyoBtn = find.byKey(
        const ValueKey<String>('ghostty-scheme-tokyo-night'),
      );
      await tester.scrollUntilVisible(tokyoBtn, 150, scrollable: listScroll);
      await tester.tap(tokyoBtn);
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ghosttyScheme, 'tokyo-night');
      expect(client.recordedTerminalThemes, isNotEmpty);

      // Paste custom Ghostty config
      final pasteBtn = find.byKey(
        const ValueKey<String>('ghostty-paste-config-btn'),
      );
      await tester.scrollUntilVisible(pasteBtn, 150, scrollable: listScroll);
      await tester.tap(pasteBtn);
      await tester.pumpAndSettle();

      const customGhostty = 'background = #101218\nforeground = #e2e8f0\ncursor-color = #f59e0b';
      await tester.enterText(
        find.byKey(const ValueKey<String>('ghostty-config-input')),
        customGhostty,
      );
      await tester.tap(find.byKey(const ValueKey<String>('ghostty-config-apply')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ghosttyScheme, customGhostty);

      // Quick zoom in + ligatures toggle + minimum contrast slider
      final zoomIn = find.byKey(const ValueKey<String>('settings-zoom-in'));
      await tester.scrollUntilVisible(zoomIn, 150, scrollable: listScroll);
      final beforeSize = controller.snapshot!.preferences.fontSize;
      await tester.tap(zoomIn);
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.fontSize, beforeSize + 1.0);

      final ligaturesSwitch = find.byKey(
        const ValueKey<String>('settings-ligatures-toggle'),
      );
      await tester.scrollUntilVisible(
        ligaturesSwitch,
        150,
        scrollable: listScroll,
      );
      await tester.tap(ligaturesSwitch);
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.ligatures, isFalse);

      // Minimum contrast slider -> drag right to enable highContrast
      final contrastSlider = find.byKey(
        const ValueKey<String>('settings-contrast-slider'),
      );
      await tester.scrollUntilVisible(
        contrastSlider,
        150,
        scrollable: listScroll,
      );
      await tester.drag(contrastSlider, const Offset(200, 0));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.highContrast, isTrue);

      // Scroll speed slider -> drag right
      final scrollSlider = find.byKey(
        const ValueKey<String>('settings-scroll-speed-slider'),
      );
      await tester.scrollUntilVisible(
        scrollSlider,
        150,
        scrollable: listScroll,
      );
      await tester.drag(scrollSlider, const Offset(150, 0));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.preferences.scrollSpeed, greaterThan(1.0));
    },
  );

  testWidgets(
    'previews alert sounds, edits key bar macros, enforces voice Wi-Fi guard, and exports/imports non-secret JSON',
    (WidgetTester tester) async {
      await initController(tester);
      final soundPlayer = platform.soundAlertPlayer as FakeSoundAlertPlayer;
      final netMonitor = platform.networkMonitor as FakeNetworkMonitor;

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;

      // Preview Blocked & Preview Done tones (bypass mute because preview: true)
      final previewBlocked = find.byKey(
        const ValueKey<String>('alert-preview-blocked'),
      );
      await tester.scrollUntilVisible(
        previewBlocked,
        250,
        scrollable: listScroll,
      );
      await tester.ensureVisible(previewBlocked);
      await tester.pumpAndSettle();
      await tester.tap(previewBlocked);
      await tester.tap(
        find.byKey(const ValueKey<String>('alert-preview-done')),
      );
      await tester.pumpAndSettle();
      expect(
        soundPlayer.playedTones,
        <AlertToneKind>[AlertToneKind.blocked, AlertToneKind.done],
      );

      // Add a Key Bar macro and verify updatePreferences persisted it
      final addMacroBtn = find.byKey(const ValueKey<String>('keybar-add-macro'));
      await tester.scrollUntilVisible(
        addMacroBtn,
        250,
        scrollable: listScroll,
      );
      await tester.tap(addMacroBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('macro-label-field')),
        'approve',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('macro-keys-field')),
        'enter',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('macro-text-field')),
        'yes',
      );
      await tester.tap(find.byKey(const ValueKey<String>('macro-save-btn')));
      await tester.pumpAndSettle();
      expect(
        controller.snapshot!.preferences.keyBarMacros.any(
          (m) => m.label == 'approve' && m.sendText == 'yes',
        ),
        isTrue,
      );

      // Voice offline model download blocked on cellular when Wi-Fi-only is ON
      final prepareBtn = find.byKey(
        const ValueKey<String>('voice-prepare-offline-btn'),
      );
      await tester.scrollUntilVisible(
        prepareBtn,
        250,
        scrollable: listScroll,
      );
      await tester.tap(prepareBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Wi-Fi'), findsWidgets);

      // Switch network to Wi-Fi and prepare succeeds
      netMonitor.emit(NetworkStatus.wifi);
      await tester.tap(prepareBtn);
      await tester.pumpAndSettle();
      expect(find.text('Ready'), findsOneWidget);

      // Export non-secret JSON config
      final exportBtn = find.byKey(const ValueKey<String>('config-export-btn'));
      await tester.scrollUntilVisible(exportBtn, 250, scrollable: listScroll);
      await tester.tap(exportBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Private keys'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('config-export-copy')));
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).clipboardText,
        contains('"format_version":1'),
      );

      // Import config JSON
      final importBtn = find.byKey(const ValueKey<String>('config-import-btn'));
      await tester.scrollUntilVisible(importBtn, 250, scrollable: listScroll);
      await tester.tap(importBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('config-import-input')),
        '{"format_version":1,"jump_hosts":[],"ssh_profiles":[]}',
      );
      await tester.tap(find.byKey(const ValueKey<String>('config-import-submit')));
      await tester.pumpAndSettle();
      expect(client.recordedImportedJson, hasLength(1));
    },
  );

  testWidgets(
    'renders Fluent Mica backdrop, mini-UI theme previews, single-row 3-segment font stepper, and Fluent voice selector on 360dp phone',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await initController(tester);

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          mediaSize: const Size(360, 800),
          child: SettingsScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(InstrumentMicaBackdrop), findsOneWidget);
      for (final preset in AnywhereThemePreset.values) {
        expect(
          find.byKey(ValueKey<String>('theme-preview-${preset.name}')),
          findsOneWidget,
        );
      }

      // Single-row precision stepper on 360dp phone: all 3 segments share the same row.
      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      final zoomOut = find.byKey(const ValueKey<String>('settings-zoom-out'));
      final zoomReset = find.byKey(const ValueKey<String>('settings-zoom-reset'));
      final zoomIn = find.byKey(const ValueKey<String>('settings-zoom-in'));
      await tester.scrollUntilVisible(zoomIn, 180, scrollable: listScroll);
      await tester.pumpAndSettle();

      final outRect = tester.getRect(zoomOut);
      final resetRect = tester.getRect(zoomReset);
      final inRect = tester.getRect(zoomIn);
      expect(outRect.top, closeTo(resetRect.top, 0.5));
      expect(resetRect.top, closeTo(inRect.top, 0.5));
      expect(outRect.right, lessThanOrEqualTo(resetRect.left + 2));
      expect(resetRect.right, lessThanOrEqualTo(inRect.left + 2));
      expect(outRect.height, greaterThanOrEqualTo(48));
      expect(inRect.right, lessThanOrEqualTo(360));

      // Voice dictation uses InstrumentSegmentedControl instead of Material SegmentedButton.
      final voiceSeg = find.byType(InstrumentSegmentedControl<FfiVoiceEngine>);
      await tester.scrollUntilVisible(voiceSeg, 220, scrollable: listScroll);
      await tester.pumpAndSettle();
      expect(voiceSeg, findsOneWidget);
      expect(find.byType(SegmentedButton<FfiVoiceEngine>), findsNothing);
    },
  );
}

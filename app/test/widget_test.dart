import 'dart:math' as math;

import 'package:anywhere/core/anywhere_client.dart';
import 'support/fake_anywhere_client.dart';
import 'package:anywhere/main.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  test('dark and light palettes satisfy WCAG AA text contrast', () {
    for (final preset in AnywhereThemePreset.values) {
      final tokens = AnywhereTokens.forPreset(preset);
      for (final surface in <Color>[tokens.bgCanvas, tokens.bgSurface, tokens.bgSurfaceRaised]) {
        expect(
          _contrastRatio(tokens.fgPrimary, surface),
          greaterThanOrEqualTo(4.5),
          reason: '$preset fgPrimary contrast',
        );
        expect(
          _contrastRatio(tokens.fgSecondary, surface),
          greaterThanOrEqualTo(4.5),
          reason: '$preset fgSecondary contrast',
        );
        expect(
          _contrastRatio(tokens.fgMuted, surface),
          greaterThanOrEqualTo(4.5),
          reason: '$preset fgMuted contrast on $surface',
        );
      }
    }
  });

  test('parses Ghostty theme config lines over fallback palette', () {
    final fallback = GhosttyTerminalPalette.forThemeTokens(
      AnywhereTokens.graphite,
      AnywhereThemePreset.graphite,
    );
    final parsed = GhosttyTerminalPalette.parseGhosttyConfig(
      '''
      # sample ghostty theme
      background = #111216
      foreground = #e6e8ef
      cursor-color = #f59e0b
      palette = 1=#ef4444
      ''',
      fallback: fallback,
    );
    expect(parsed.background, const Color(0xFF111216));
    expect(parsed.foreground, const Color(0xFFE6E8EF));
    expect(parsed.cursor, const Color(0xFFF59E0B));
    expect(parsed.ansi16[1], const Color(0xFFEF4444));
  });

  testWidgets(
    'AnywhereApp wires AnywhereShell with AnywhereRouter and switches theme preset live',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeClient = FakeAnywhereClient(startWithDemoData: false);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(
        client: fakeClient,
        platform: platform,
      );
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(AnywhereApp(controller: controller));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // The default theme follows the device, which is light under test.
      final initialScaffold = tester.widget<Scaffold>(
        find.byType(Scaffold).first,
      );
      expect(initialScaffold.backgroundColor, AnywhereTokens.paper.bgCanvas);

      // Enable Demo Mode from welcome screen and verify Inbox renders.
      await tester.tap(find.text('Try the demo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Inbox'), findsWidgets);

      // Open Settings via AnywhereRouter and switch to the dark theme.
      await tester.tap(find.byTooltip('Settings').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Settings'), findsWidgets);
      await tester.tap(find.text('Appearance'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Dark'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final darkScaffold = tester.widget<Scaffold>(
        find.byType(Scaffold).first,
      );
      expect(darkScaffold.backgroundColor, AnywhereTokens.graphite.bgCanvas);
      expect(fakeClient.recordedTerminalThemes, isNotEmpty);

      controller.dispose();
      await platform.dispose();
      await fakeClient.dispose();
    },
  );
}

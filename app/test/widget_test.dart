import 'dart:math' as math;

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
  test('all four theme presets satisfy WCAG AA text contrast', () {
    for (final preset in AnywhereThemePreset.values) {
      final tokens = AnywhereTokens.forPreset(preset);
      for (final surface in <Color>[tokens.bgCanvas, tokens.bgSurface]) {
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

  testWidgets('renders bootstrap shell with default graphite theme tokens', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AnywhereApp());

    expect(find.text('anywhere'), findsOneWidget);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AnywhereTokens.graphite.bgCanvas);
  });

  testWidgets('switches scaffold surface tokens when paper preset is selected', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const AnywhereApp(preset: AnywhereThemePreset.paper));

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, AnywhereTokens.paper.bgCanvas);
  });
}

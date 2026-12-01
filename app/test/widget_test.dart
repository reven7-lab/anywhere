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
      }

      final mutedPeak = math.max(
        _contrastRatio(tokens.fgMuted, tokens.bgCanvas),
        _contrastRatio(tokens.fgMuted, tokens.bgSurface),
      );
      expect(
        mutedPeak,
        greaterThanOrEqualTo(4.5),
        reason: '$preset fgMuted contrast on primary surface',
      );
    }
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

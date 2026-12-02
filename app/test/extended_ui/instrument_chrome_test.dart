import 'package:anywhere/features/settings/instrument_chrome.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons_300.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapWithTheme(
  AnywhereThemePreset preset,
  Widget child, {
  Size size = const Size(390, 844),
  bool disableAnimations = false,
}) {
  return MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: disableAnimations),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAnywhereTheme(preset),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'InstrumentSegmentedControl switches selection, fits 4 compact tabs on 360dp phone, and enforces 48dp touch targets',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var selected = 'machines';
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return _wrapWithTheme(
              AnywhereThemePreset.graphite,
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: InstrumentSegmentedControl<String>(
                    compact: true,
                    selected: selected,
                    onChanged: (String next) => setState(() => selected = next),
                    segments: const <InstrumentSegment<String>>[
                      InstrumentSegment<String>(
                        key: ValueKey<String>('seg-machines'),
                        value: 'machines',
                        label: 'Machines',
                        icon: LucideIcons300.server,
                      ),
                      InstrumentSegment<String>(
                        key: ValueKey<String>('seg-jumps'),
                        value: 'jumps',
                        label: 'Jump',
                        semanticsLabel: 'Jump Hosts',
                        icon: LucideIcons300.network,
                      ),
                      InstrumentSegment<String>(
                        key: ValueKey<String>('seg-creds'),
                        value: 'creds',
                        label: 'Keys',
                        semanticsLabel: 'Credentials',
                        icon: LucideIcons300.keyRound,
                      ),
                      InstrumentSegment<String>(
                        key: ValueKey<String>('seg-discover'),
                        value: 'discover',
                        label: 'Import',
                        semanticsLabel: 'Import and Discover',
                        icon: LucideIcons300.download,
                      ),
                    ],
                  ),
                ),
              ),
              size: const Size(360, 800),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      // All four tabs fit strictly within the 360dp viewport with >=48dp touch height.
      for (final id in const <String>[
        'seg-machines',
        'seg-jumps',
        'seg-creds',
        'seg-discover',
      ]) {
        final rect = tester.getRect(find.byKey(ValueKey<String>(id)));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.right, lessThanOrEqualTo(360 - 16 + 0.5));
      }

      await tester.tap(find.byKey(const ValueKey<String>('seg-discover')));
      await tester.pumpAndSettle();
      expect(selected, 'discover');
    },
  );

  testWidgets(
    'InstrumentSheetFrame, InstrumentCard, InstrumentCallout, and InstrumentMicaBackdrop render cleanly across all 4 themes and disableAnimations',
    (WidgetTester tester) async {
      for (final preset in AnywhereThemePreset.values) {
        for (final disableAnim in const <bool>[false, true]) {
          await tester.pumpWidget(
            _wrapWithTheme(
              preset,
              InstrumentMicaBackdrop(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: InstrumentSheetFrame(
                    title: 'Acrylic Sheet',
                    subtitle: 'Preset ${preset.displayName}',
                    leadingIcon: LucideIcons300.sparkles,
                    frosted: true,
                    bottomBar: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Bottom Dock'),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: <Widget>[
                        const InstrumentCard(
                          padding: EdgeInsets.all(12),
                          child: Text('Layered Fluent Card'),
                        ),
                        const SizedBox(height: 8),
                        InstrumentCallout(
                          icon: LucideIcons300.shieldAlert,
                          title: 'Guard Warning',
                          body: 'Left-accented Fluent callout',
                          accentColor: AnywhereTokens.forPreset(preset).signalDanger,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              disableAnimations: disableAnim,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Acrylic Sheet'), findsOneWidget);
          expect(find.text('Layered Fluent Card'), findsOneWidget);
          expect(find.text('Guard Warning'), findsOneWidget);
          expect(find.text('Bottom Dock'), findsOneWidget);
          expect(
            find.byType(BackdropFilter),
            disableAnim ? findsNothing : findsOneWidget,
          );
        }
      }
    },
  );
}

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
    'InstrumentSegmentedControl switches selection, fits 4 compact tabs on 360dp phone, and enforces 48dp touch targets without shadows',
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
    'matte chrome widgets render flat across all 4 themes with zero BackdropFilter, Title Case headers, and grouped settings rows',
    (WidgetTester tester) async {
      var tapped = false;
      for (final preset in AnywhereThemePreset.values) {
        for (final disableAnim in const <bool>[false, true]) {
          await tester.pumpWidget(
            _wrapWithTheme(
              preset,
              InstrumentMicaBackdrop(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: InstrumentSheetFrame(
                    title: 'Matte Sheet',
                    subtitle: 'Preset ${preset.displayName}',
                    leadingIcon: LucideIcons300.sparkles,
                    bottomBar: const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('Bottom Dock'),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      children: <Widget>[
                        const InstrumentSectionHeader('Look'),
                        HerdrGroupedListCard(
                          children: <Widget>[
                            HerdrSettingsRow(
                              key: const ValueKey<String>('row-appearance'),
                              leading: const SettingsBadgeIcon(
                                color: Color(0xFF5856D6),
                                icon: LucideIcons300.contrast,
                              ),
                              label: 'Appearance',
                              value: preset.displayName,
                              onTap: () => tapped = true,
                            ),
                            const HerdrSettingsRow(
                              leading: SettingsBadgeIcon(
                                color: Color(0xFF5E606B),
                                icon: LucideIcons300.palette,
                              ),
                              label: 'Terminal theme',
                              value: 'Ghostty Default',
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const InstrumentCard(
                          padding: EdgeInsets.all(12),
                          child: Text('Flat Matte Card'),
                        ),
                        const SizedBox(height: 8),
                        InstrumentCallout(
                          icon: LucideIcons300.shieldAlert,
                          title: 'Guard Warning',
                          body: 'Flat matte callout',
                          accentColor:
                              AnywhereTokens.forPreset(preset).signalDanger,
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

          expect(find.text('Matte Sheet'), findsOneWidget);
          expect(find.text('Look'), findsOneWidget);
          expect(find.text('LOOK'), findsNothing);
          expect(find.text('Appearance'), findsOneWidget);
          expect(find.text('Flat Matte Card'), findsOneWidget);
          expect(find.text('Guard Warning'), findsOneWidget);
          expect(find.text('Bottom Dock'), findsOneWidget);
          expect(find.byType(BackdropFilter), findsNothing);
          expect(find.byType(SettingsBadgeIcon), findsNWidgets(2));

          final rowRect = tester.getRect(
            find.byKey(const ValueKey<String>('row-appearance')),
          );
          expect(rowRect.height, greaterThanOrEqualTo(48));
        }
      }

      await tester.tap(find.byKey(const ValueKey<String>('row-appearance')));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    },
  );
}

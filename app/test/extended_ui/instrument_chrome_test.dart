import 'dart:math' as math;

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/snapshot_queries.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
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

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('dark and light palettes satisfy WCAG AA (>= 4.5:1) for every text and signal pairing', () {
    for (final preset in AnywhereThemePreset.values) {
      final t = AnywhereTokens.forPreset(preset);
      final pairs = <(String, Color, Color)>[
        ('fgPrimary/bgCanvas', t.fgPrimary, t.bgCanvas),
        ('fgPrimary/bgSurface', t.fgPrimary, t.bgSurface),
        ('fgSecondary/bgSurface', t.fgSecondary, t.bgSurface),
        ('fgMuted/bgSurface', t.fgMuted, t.bgSurface),
        ('fgMuted/bgCanvas', t.fgMuted, t.bgCanvas),
        ('signalNeedsYou/bg', t.signalNeedsYou, t.signalNeedsYouBg),
        ('signalNeedsYou/bgCanvas', t.signalNeedsYou, t.bgCanvas),
        ('signalDone/bgSurface', t.signalDone, t.bgSurface),
        ('signalWorking/bgSurface', t.signalWorking, t.bgSurface),
        ('onAccent/accentButton', t.onAccent, t.accentButton),
        ('fgMuted/bgSurfaceRaised', t.fgMuted, t.bgSurfaceRaised),
        ('badgeFg/badgeFill', t.badgeForeground, t.badgeFill),
        ('signalPositive/bgSurface', t.signalPositive, t.bgSurface),
        ('signalDanger/bgSurface', t.signalDanger, t.bgSurface),
      ];
      for (final (label, fg, bg) in pairs) {
        expect(
          _contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${preset.name} $label must meet WCAG AA 4.5:1',
        );
      }
      // Connecting states use working blue rather than connected green.
      for (final s in const <FfiMachineConnectionState>[
        FfiMachineConnectionState.connectingJump,
        FfiMachineConnectionState.connectingTarget,
        FfiMachineConnectionState.authenticating,
        FfiMachineConnectionState.handshaking,
      ]) {
        expect(t.colorForMachineState(s), t.signalWorking);
      }
      expect(
        t.colorForMachineState(FfiMachineConnectionState.connected),
        t.signalPositive,
      );
    }
  });

  test('formatRelativeAge formats seconds, minutes, hours, and days', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(formatRelativeAge(BigInt.from(now - 5_000)), 'now');
    expect(formatRelativeAge(BigInt.from(now - 5 * 60_000)), '5m');
    expect(formatRelativeAge(BigInt.from(now - 3 * 3600_000)), '3h');
    expect(formatRelativeAge(BigInt.from(now - 2 * 86400_000)), '2d');
  });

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
    'unified matte UI kit renders HerdrSheetFrame, HerdrGroupCard foreground borders, HerdrActionTile, and SpaceIdentityTile across all 4 themes',
    (WidgetTester tester) async {
      var tappedRow = false;
      var tappedAction = false;
      for (final preset in AnywhereThemePreset.values) {
        final tokens = AnywhereTokens.forPreset(preset);
        for (final disableAnim in const <bool>[false, true]) {
          await tester.pumpWidget(
            _wrapWithTheme(
              preset,
              Align(
                alignment: Alignment.bottomCenter,
                child: HerdrSheetFrame(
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
                      HerdrGroupCard.list(
                        children: <Widget>[
                          HerdrSettingsRow(
                            key: const ValueKey<String>('row-appearance'),
                            leading: const SettingsBadgeIcon(
                              icon: LucideIcons300.contrast,
                            ),
                            label: 'Appearance',
                            value: preset.displayName,
                            onTap: () => tappedRow = true,
                          ),
                          const HerdrSettingsRow(
                            leading: SettingsBadgeIcon(
                              icon: LucideIcons300.palette,
                            ),
                            label: 'Terminal theme',
                            value: 'Ghostty Default',
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      HerdrGroupCard(
                        key: const ValueKey<String>('accent-card'),
                        borderColor: tokens.signalNeedsYou,
                        borderWidth: 1.5,
                        padding: const EdgeInsets.all(12),
                        child: const Row(
                          children: <Widget>[
                            SpaceIdentityTile(
                              name: 'lumen-api',
                              color: FfiSpaceColor(
                                preset: FfiSpaceColorPreset.amber,
                              ),
                            ),
                            SizedBox(width: 10),
                            Text('Flat Matte Card'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      HerdrActionTile(
                        key: const ValueKey<String>('sheet-action-tile'),
                        icon: LucideIcons300.pencil,
                        label: 'Rename',
                        onTap: () => tappedAction = true,
                      ),
                      const SizedBox(height: 8),
                      InstrumentCallout(
                        icon: LucideIcons300.shieldAlert,
                        title: 'Guard Warning',
                        body: 'Flat matte callout',
                        accentColor: tokens.signalDanger,
                      ),
                    ],
                  ),
                ),
              ),
              disableAnimations: disableAnim,
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Matte Sheet'), findsOneWidget);
          expect(find.text('LOOK'), findsOneWidget);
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

          final actionRect = tester.getRect(
            find.byKey(const ValueKey<String>('sheet-action-tile')),
          );
          expect(actionRect.height, greaterThanOrEqualTo(48));
        }
      }

      await tester.tap(find.byKey(const ValueKey<String>('row-appearance')));
      await tester.tap(find.byKey(const ValueKey<String>('sheet-action-tile')));
      await tester.pumpAndSettle();
      expect(tappedRow, isTrue);
      expect(tappedAction, isTrue);
    },
  );

  testWidgets('HerdrRenameDialog edits and submits trimmed name', (
    WidgetTester tester,
  ) async {
    String? renamed;
    await tester.pumpWidget(
      _wrapWithTheme(
        AnywhereThemePreset.graphite,
        Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () async {
                renamed = await showDialog<String>(
                  context: context,
                  builder: (_) => const HerdrRenameDialog(
                    title: 'Rename Space',
                    label: 'Space name',
                    initialName: 'lumen-api',
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Rename Space'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'billing-api');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(renamed, 'billing-api');
  });

  testWidgets('InstrumentCallout supports dismiss button with 48dp target and light HerdrGroupCard shows hairline border', (
    WidgetTester tester,
  ) async {
    var dismissed = false;
    await tester.pumpWidget(
      _wrapWithTheme(
        AnywhereThemePreset.paper,
        Column(
          children: <Widget>[
            HerdrGroupCard(
              key: const ValueKey<String>('light-card'),
              padding: const EdgeInsets.all(12),
              child: const Text('Paper surface'),
            ),
            InstrumentCallout(
              icon: LucideIcons300.check,
              title: 'Saved',
              accentColor: AnywhereTokens.paper.signalPositive,
              onDismiss: () => dismissed = true,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final cardMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byKey(const ValueKey<String>('light-card')),
        matching: find.byType(Material),
      ),
    );
    final shape = cardMaterial.shape as RoundedRectangleBorder?;
    expect(shape?.side.color, AnywhereTokens.paper.borderHairline);

    final closeBtn = find.byTooltip('Close');
    expect(closeBtn, findsOneWidget);
    expect(tester.getRect(closeBtn).height, greaterThanOrEqualTo(48));
    await tester.tap(closeBtn);
    await tester.pumpAndSettle();
    expect(dismissed, isTrue);
  });

  testWidgets('showHerdrConfirmDialog, showHerdrRenameDialog, and showHerdrSnackBar handle dialogs and no-Scaffold contexts safely', (
    WidgetTester tester,
  ) async {
    // Calling showHerdrSnackBar outside a Scaffold must not throw.
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        home: Builder(
          builder: (context) => GestureDetector(
            onTap: () => showHerdrSnackBar(context, 'no scaffold', isError: true),
            child: const Text('Bare'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Bare'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsNothing);

    bool? confirmed;
    String? renamed;
    await tester.pumpWidget(
      _wrapWithTheme(
        AnywhereThemePreset.graphite,
        Builder(
          builder: (context) => Column(
            children: <Widget>[
              TextButton(
                onPressed: () async {
                  confirmed = await showHerdrConfirmDialog(
                    context: context,
                    title: 'Delete item?',
                    body: 'Cannot be undone.',
                  );
                },
                child: const Text('Confirm'),
              ),
              TextButton(
                onPressed: () async {
                  renamed = await showHerdrRenameDialog(
                    context: context,
                    title: 'Rename',
                    label: 'Name',
                    initialName: 'old',
                  );
                },
                child: const Text('Rename'),
              ),
              TextButton(
                onPressed: () => showHerdrSnackBar(
                  context,
                  'boom',
                  isError: true,
                ),
                child: const Text('Snack'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(confirmed, isFalse);

    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);

    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(renamed, isNull);

    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  trimmed  ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(renamed, 'trimmed');

    await tester.tap(find.text('Snack'));
    await tester.pumpAndSettle();
    expect(find.text('boom'), findsOneWidget);
  });
}

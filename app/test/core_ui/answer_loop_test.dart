import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/features/settings/settings_screen.dart';
import 'package:anywhere/features/shell/anywhere_shell.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

Future<(FakeAnywhereClient, PlatformServices, AnywhereController)> _pumpShell(
  WidgetTester tester, {
  bool demo = true,
}) async {
  final client = FakeAnywhereClient(startWithDemoData: demo);
  final platform = PlatformServices.fake();
  final controller = AnywhereController(client: client, platform: platform);
  await controller.initialize(dbPath: ':memory:');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: AnywhereShell(controller: controller),
    ),
  );
  await tester.pumpAndSettle();
  return (client, platform, controller);
}

Future<void> _teardown(
  (FakeAnywhereClient, PlatformServices, AnywhereController) h,
) async {
  h.$3.dispose();
  await h.$2.dispose();
  await h.$1.dispose();
}

Future<void> _openBlockedAgentFromInbox(WidgetTester tester) async {
  await tester.tap(find.text('Approve edit to src/retry.py'));
  await tester.pumpAndSettle();
  expect(find.byType(TerminalScreen), findsOneWidget);
}

void main() {
  testWidgets('tapping a Space opens its pane overview directly, and Back from '
      'a terminal opened there returns to the overview', (tester) async {
    final h = await _pumpShell(tester);

    await tester.tap(find.byKey(const Key('nav-tab-spaces')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lumen-api'));
    await tester.pumpAndSettle();
    expect(find.byType(PaneOverviewView), findsOneWidget);
    expect(find.byTooltip('Back to Spaces'), findsNothing);

    await tester.tap(find.text('Codex'));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalScreen), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PaneOverviewView), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(PaneOverviewView), findsNothing);
    expect(find.text('lumen-api'), findsOneWidget);
    await _teardown(h);
  });

  testWidgets('overview drops the docked Rename button; long-pressing a tab '
      'pill renames the tab', (tester) async {
    final h = await _pumpShell(tester);
    await tester.tap(find.byKey(const Key('nav-tab-spaces')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('lumen-api'));
    await tester.pumpAndSettle();

    expect(find.text('Rename'), findsNothing);
    await tester.longPress(find.text('agents'));
    await tester.pumpAndSettle();
    expect(find.text('Rename Tab'), findsOneWidget);
    await _teardown(h);
  });

  testWidgets('terminal header names the agent by its task title and program',
      (tester) async {
    final h = await _pumpShell(tester);
    await _openBlockedAgentFromInbox(tester);

    expect(find.text('Approve edit to src/retry.py'), findsOneWidget);
    expect(find.text('Claude Code · lumen-api'), findsOneWidget);
    // Left-aligned next to Back, not centred.
    expect(
      tester.getRect(find.text('Approve edit to src/retry.py')).left,
      lessThan(64),
    );
    await _teardown(h);
  });

  testWidgets('a blocked agent shows an answer strip that sends digits, esc, '
      'and opens Compose', (tester) async {
    final h = await _pumpShell(tester);
    await _openBlockedAgentFromInbox(tester);

    final strip = find.byKey(const Key('answer-strip'));
    expect(strip, findsOneWidget);
    expect(
      find.descendant(of: strip, matching: find.text('NEEDS YOU')),
      findsOneWidget,
    );
    expect(
      tester.getRect(strip).bottom,
      lessThanOrEqualTo(
        tester.getRect(find.byKey(const Key('keybar-strip'))).top,
      ),
    );

    await tester.tap(find.descendant(of: strip, matching: find.text('1')));
    await tester.pumpAndSettle();
    expect(h.$1.recordedSentTexts, contains('1'));
    expect(h.$1.recordedSentForcedTexts, <bool>[true]);

    await tester.tap(find.descendant(of: strip, matching: find.text('esc')));
    await tester.pumpAndSettle();
    expect(h.$1.recordedSentKeys.last, <String>['escape']);

    await tester.tap(find.descendant(of: strip, matching: find.text('Reply')));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingComposeCard), findsOneWidget);
    expect(find.byKey(const Key('answer-strip')), findsNothing);
    await _teardown(h);
  });

  testWidgets('an agent that does not need you shows no answer strip',
      (tester) async {
    final h = await _pumpShell(tester);
    await tester.tap(find.text('Flaky billing retry test'));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalScreen), findsOneWidget);
    expect(find.byKey(const Key('answer-strip')), findsNothing);
    await _teardown(h);
  });

  testWidgets('inbox states each status once: no summary strip and no '
      'Needs you pill under the Needs you section', (tester) async {
    final h = await _pumpShell(tester);
    expect(find.text('1 needs you'), findsNothing);
    expect(find.text('NEEDS YOU  1'), findsOneWidget);
    expect(find.byType(NeedsYouPill), findsNothing);
    await _teardown(h);
  });

  testWidgets('demo mode is a compact chip beside the title that exits demo',
      (tester) async {
    final h = await _pumpShell(tester, demo: false);

    expect(find.text('libghostty-vt'), findsNothing);
    await tester.tap(find.text('Try the demo'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('demo-mode-banner')), findsNothing);
    final chip = find.byKey(const Key('demo-mode-chip'));
    expect(chip, findsOneWidget);
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));

    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(h.$3.snapshot!.demoMode, isFalse);
    expect(find.text('Try the demo'), findsOneWidget);
    await _teardown(h);
  });

  testWidgets('machines live in a top-level tab rather than inside settings', (
    tester,
  ) async {
    final h = await _pumpShell(tester);
    expect(find.byKey(const Key('nav-tab-machines')), findsOneWidget);
    await tester.tap(find.byTooltip('Settings').first);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('MACHINES'), findsNothing);
    expect(find.text('Machines & SSH'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('settings-add-machine')),
      findsNothing,
    );
    await _teardown(h);
  });
}

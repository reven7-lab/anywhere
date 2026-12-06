import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/features/shell/anywhere_shell.dart';
import 'package:anywhere/l10n/l10n.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

Future<(FakeAnywhereClient, PlatformServices, AnywhereController)> _pumpZhShell(
  WidgetTester tester, {
  required Size size,
  double textScale = 1.0,
}) async {
  final client = FakeAnywhereClient(startWithDemoData: true);
  final platform = PlatformServices.fake();
  final controller = AnywhereController(client: client, platform: platform);
  await controller.initialize(dbPath: ':memory:');
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
      locale: const Locale('zh'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: anywhereLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: true,
          textScaler: TextScaler.linear(textScale),
        ),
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

void main() {
  testWidgets('in Chinese the inbox, spaces, overview and terminal read '
      'in Chinese while data stays as written', (tester) async {
    final h = await _pumpZhShell(tester, size: const Size(390, 844));

    expect(find.text('收件箱'), findsOneWidget);
    expect(find.text('空间'), findsOneWidget);
    expect(find.text('机器'), findsOneWidget);
    expect(find.textContaining('待你处理'), findsWidgets);
    expect(find.text('跳转到终端…'), findsOneWidget);
    expect(find.text('Approve edit to src/retry.py'), findsOneWidget);
    expect(find.textContaining('NEEDS YOU'), findsNothing);

    await tester.tap(find.text('Approve edit to src/retry.py'));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalScreen), findsOneWidget);
    expect(find.byKey(const Key('answer-strip')), findsNothing);
    expect(find.byTooltip('撰写回复'), findsOneWidget);
    expect(find.byTooltip('返回'), findsOneWidget);
    expect(find.byTooltip('分屏总览'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-tab-spaces')));
    await tester.pumpAndSettle();
    expect(find.textContaining('个标签页'), findsWidgets);

    await tester.tap(find.text('lumen-api'));
    await tester.pumpAndSettle();
    expect(find.byType(PaneOverviewView), findsOneWidget);
    expect(find.byTooltip('新建终端'), findsOneWidget);
    expect(find.byTooltip('空间操作'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _teardown(h);
  });

  testWidgets('Chinese core flows fit a 360dp phone at 1.3x text', (
    tester,
  ) async {
    final h = await _pumpZhShell(
      tester,
      size: const Size(360, 740),
      textScale: 1.3,
    );
    expect(find.text('收件箱'), findsOneWidget);
    expect(find.text('机器'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('nav-tab-machines')));
    await tester.pumpAndSettle();
    expect(find.text('添加 SSH 配置'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('nav-tab-inbox')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Approve edit to src/retry.py'));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('nav-tab-spaces')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('lumen-api'));
    await tester.pumpAndSettle();
    expect(find.byType(PaneOverviewView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _teardown(h);
  });

  testWidgets('the expanded sidebar reads in Chinese', (tester) async {
    final h = await _pumpZhShell(tester, size: const Size(1280, 800));
    expect(find.text('跳转到终端…'), findsWidgets);
    expect(find.text('收件箱'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
    expect(find.text('添加机器'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _teardown(h);
  });
}

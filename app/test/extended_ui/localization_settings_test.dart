import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/machines/machines_manager_screen.dart';
import 'package:anywhere/features/settings/settings_screen.dart';
import 'package:anywhere/l10n/l10n.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

/// A Chinese-locale host at 360dp with 1.3x text, the tightest phone layout.
Widget _zhHost(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
    locale: const Locale('zh'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: anywhereLocalizationsDelegates,
    builder: (BuildContext context, Widget? app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(1.3),
        disableAnimations: true,
      ),
      child: app!,
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: true);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  Future<void> setUpPhone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'Settings reads in Chinese and fits a 360dp phone at 1.3x text',
    (WidgetTester tester) async {
      await setUpPhone(tester);
      await tester.pumpWidget(_zhHost(SettingsScreen(controller: controller)));
      await tester.pumpAndSettle();

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('机器'), findsWidgets);
      expect(find.text('添加机器'), findsOneWidget);
      expect(find.text('外观'), findsOneWidget);
      expect(find.text('语言'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);

      final scroll = find.byType(Scrollable).first;
      final launchArgs = find.byKey(
        const ValueKey<String>('settings-row-agent-launch-args'),
      );
      await tester.scrollUntilVisible(launchArgs, 160, scrollable: scroll);
      expect(find.text('Agent 启动参数'), findsOneWidget);
      final about = find.byKey(const ValueKey<String>('settings-row-about'));
      await tester.scrollUntilVisible(about, 160, scrollable: scroll);
      expect(find.text('演示模式'), findsOneWidget);
      expect(find.text('提醒与备份'), findsOneWidget);

      await tester.tap(launchArgs);
      await tester.pumpAndSettle();
      expect(find.text('添加 Agent'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey<String>('agent-args-add')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('agent-args-add-save')),
      );
      await tester.pumpAndSettle();
      expect(find.text('必填'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Machines and the new-profile editor read in Chinese and fit a 360dp '
    'phone at 1.3x text',
    (WidgetTester tester) async {
      await setUpPhone(tester);
      await tester.pumpWidget(
        _zhHost(MachinesManagerScreen(controller: controller)),
      );
      await tester.pumpAndSettle();

      expect(find.text('机器与 SSH'), findsOneWidget);
      expect(find.text('添加 SSH 配置'), findsOneWidget);
      for (final (key, label) in const <(String, String)>[
        ('machines-tab-jumps', '添加跳板机'),
        ('machines-tab-creds', '生成密钥'),
        ('machines-tab-discover', '解析配置'),
        ('machines-tab-list', '添加 SSH 配置'),
      ]) {
        await tester.tap(find.byKey(ValueKey<String>(key)));
        await tester.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
      }

      await tester.tap(find.byKey(const ValueKey<String>('add-profile-btn')));
      await tester.pumpAndSettle();
      expect(find.text('新建 SSH 配置'), findsOneWidget);
      expect(find.text('保存'), findsOneWidget);
      expect(find.text('取消'), findsOneWidget);
      expect(find.text('路由'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('profile-save-btn')));
      await tester.pumpAndSettle();
      expect(find.text('请填写名称'), findsOneWidget);
      expect(find.text('请填写用户名'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

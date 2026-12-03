import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/snapshot_queries.dart';
import 'package:anywhere/l10n/l10n.dart';
import 'package:anywhere/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

Future<(FakeAnywhereClient, PlatformServices, AnywhereController)> _pumpApp(
  WidgetTester tester,
) async {
  final client = FakeAnywhereClient(startWithDemoData: true);
  final platform = PlatformServices.fake();
  final controller = AnywhereController(client: client, platform: platform);
  await controller.initialize(dbPath: ':memory:');
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // Spinners stop under reduced motion, so pumpAndSettle can settle.
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(AnywhereApp(controller: controller));
  await tester.pumpAndSettle();
  return (client, platform, controller);
}

Future<void> _dispose(
  (FakeAnywhereClient, PlatformServices, AnywhereController) h,
) async {
  h.$3.dispose();
  await h.$2.dispose();
  await h.$1.dispose();
}

void main() {
  test('relative ages read naturally in English and Chinese', () {
    final now = DateTime.now().millisecondsSinceEpoch;
    final zh = lookupAppLocalizations(const Locale('zh'));
    expect(formatRelativeAge(BigInt.from(now - 5 * 60000)), '5m');
    expect(formatRelativeAge(BigInt.from(now - 5 * 60000), l10n: zh), '5分钟');
    expect(formatRelativeAge(BigInt.from(now - 3 * 3600000), l10n: zh), '3小时');
    expect(formatRelativeAge(BigInt.from(now - 1000), l10n: zh), '刚刚');
  });

  testWidgets('choosing 简体中文 in Settings switches the whole app to Chinese '
      'and System follows the device again', (tester) async {
    final h = await _pumpApp(tester);
    expect(find.text('Inbox'), findsOneWidget);

    await tester.tap(find.byTooltip('Settings').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('settings-row-language')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('language-option-zh')));
    await tester.pumpAndSettle();

    expect(h.$3.snapshot!.preferences.locale, 'zh');
    expect(find.text('语言'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    expect(find.text('收件箱'), findsOneWidget);
    expect(find.text('空间'), findsOneWidget);

    await h.$3.updateLocale('');
    await tester.pumpAndSettle();
    expect(find.text('Inbox'), findsOneWidget);
    await _dispose(h);
  });
}

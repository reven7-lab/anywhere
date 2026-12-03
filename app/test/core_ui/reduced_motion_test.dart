import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

void main() {
  testWidgets('with reduced motion, switching pages and opening a Space '
      'land in place on the first frame', (tester) async {
    final client = FakeAnywhereClient(startWithDemoData: true);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(AnywhereApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('nav-tab-spaces')));
    await tester.pump();
    final pages = tester.widget<PageView>(find.byType(PageView));
    expect(pages.controller!.page, 1);

    await tester.tap(find.text('lumen-api').first);
    await tester.pump();
    expect(tester.getTopLeft(find.byType(PaneOverviewView)).dx, 0);
    final opacities = tester.widgetList<Opacity>(
      find.ancestor(
        of: find.byType(PaneOverviewView),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacities.every((o) => o.opacity == 1), isTrue);

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });
}

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/jump_palette/jump_palette_sheet.dart';
import 'package:anywhere/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

void main() {
  testWidgets('an offline machine is called by its profile name in Spaces '
      'and Jump, never by its id', (tester) async {
    final client = FakeAnywhereClient(startWithDemoData: true);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    await client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'm-1796264385814',
        name: 'docker-pw',
        host: '10.0.2.2',
        port: 2222,
        username: 'dev',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        createdMs: BigInt.one,
        updatedMs: BigInt.one,
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(AnywhereApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('nav-tab-spaces')));
    await tester.pumpAndSettle();
    expect(find.textContaining('DOCKER-PW'), findsOneWidget);
    expect(find.textContaining('M-1796264385814'), findsNothing);

    await tester.tap(find.byKey(const Key('jump-pill')));
    await tester.pumpAndSettle();
    final jump = find.byType(JumpPaletteSheet);
    expect(
      find.descendant(of: jump, matching: find.text('docker-pw')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: jump, matching: find.textContaining('m-1796264385814')),
      findsNothing,
    );

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });
}

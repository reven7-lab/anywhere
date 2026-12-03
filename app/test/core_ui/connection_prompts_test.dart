import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/machines/host_key_prompt_dialog.dart';
import 'package:anywhere/features/machines/machines_manager_screen.dart';
import 'package:anywhere/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_anywhere_client.dart';

void main() {
  testWidgets('a host key prompt shows over Machines & SSH, where a first '
      'connection is started', (tester) async {
    final client = FakeAnywhereClient(startWithDemoData: false);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(AnywhereApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Connect a machine'));
    await tester.pumpAndSettle();
    expect(find.byType(MachinesManagerScreen), findsOneWidget);

    client.emitHostKeyPrompt(
      const FfiHostKeyPrompt(
        requestId: 'hk-first',
        machineId: 'm-1',
        hop: FfiHopKind.target,
        host: '10.0.2.2',
        port: 2222,
        keyType: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:first',
        publicKeyOpenssh: 'ssh-ed25519 AAAA',
        failureReason: FfiHostKeyFailureReason.unknown,
        expectedFingerprints: <String>[],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HostKeyPromptDialog).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('hk-accept-trust')));
    await tester.pumpAndSettle();
    expect(client.resolvedHostKeys['hk-first'], FfiHostKeyDecision.acceptAndTrust);
    expect(find.byType(HostKeyPromptDialog), findsNothing);
    expect(find.byType(MachinesManagerScreen), findsOneWidget);

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });
}

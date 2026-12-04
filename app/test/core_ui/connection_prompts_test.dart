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

  testWidgets('forever OpenSSH host cert (u64::MAX) renders without overflow crash '
      'and consecutive auth prompts rebuild fresh fields per requestId', (tester) async {
    final client = FakeAnywhereClient(startWithDemoData: false);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(AnywhereApp(controller: controller));
    await tester.pumpAndSettle();

    // 1. Forever cert (validBefore = u64::MAX) must render 'forever', not throw ArgumentError.
    client.emitHostKeyPrompt(
      FfiHostKeyPrompt(
        requestId: 'hk-forever',
        machineId: 'm-1',
        hop: FfiHopKind.target,
        host: '10.144.144.2',
        port: 22,
        keyType: 'ssh-ed25519-cert-v01@openssh.com',
        fingerprintSha256: 'SHA256:forever',
        publicKeyOpenssh: 'ssh-ed25519-cert-v01@openssh.com AAAA',
        failureReason: FfiHostKeyFailureReason.unknown,
        expectedFingerprints: const <String>[],
        certDetails: FfiHostKeyCertDetails(
          keyId: 'host-forever',
          serial: BigInt.one,
          validPrincipals: const <String>['10.144.144.2'],
          validAfter: BigInt.from(1700000000),
          validBefore: BigInt.parse('18446744073709551615'),
          caFingerprintSha256: 'SHA256:ca',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(HostKeyPromptDialog), findsOneWidget);
    expect(find.textContaining('→ forever'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('hk-reject')));
    await tester.pumpAndSettle();

    // 2. Two consecutive auth prompts with different field counts must get distinct State.
    client.emitAuthPrompt(
      const FfiAuthPrompt(
        requestId: 'auth-jump',
        machineId: 'm-1',
        hop: FfiHopKind.jumpHost,
        host: 'jump.internal',
        username: 'ops',
        kind: FfiAuthPromptKind.password,
        title: 'Jump Password',
        instructions: '',
        fields: <FfiAuthPromptField>[
          FfiAuthPromptField(prompt: 'Jump PW', echo: false),
        ],
      ),
    );
    client.emitAuthPrompt(
      const FfiAuthPrompt(
        requestId: 'auth-target-mfa',
        machineId: 'm-1',
        hop: FfiHopKind.target,
        host: 'target.internal',
        username: 'ops',
        kind: FfiAuthPromptKind.keyboardInteractive,
        title: 'Target MFA',
        instructions: 'Enter password and OTP',
        fields: <FfiAuthPromptField>[
          FfiAuthPromptField(prompt: 'Target PW', echo: false),
          FfiAuthPromptField(prompt: 'OTP Code', echo: true),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('auth-field-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('auth-field-1')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-field-0')),
      'jump-secret',
    );
    await tester.tap(find.byKey(const ValueKey<String>('auth-submit')));
    await tester.pumpAndSettle();

    // Second prompt MUST have 2 fresh fields (not reusing 1-field State from first prompt).
    expect(find.byKey(const ValueKey<String>('auth-field-0')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('auth-field-1')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-field-0')),
      'target-secret',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-field-1')),
      '123456',
    );
    await tester.tap(find.byKey(const ValueKey<String>('auth-submit')));
    await tester.pumpAndSettle();

    expect(
      client.resolvedAuthPrompts['auth-target-mfa']?.answers,
      <String>['target-secret', '123456'],
    );

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });
}

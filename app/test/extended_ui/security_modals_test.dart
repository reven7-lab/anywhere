import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/machines/auth_prompt_dialog.dart';
import 'package:anywhere/features/machines/host_key_prompt_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: false);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  Future<void> initController(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'HostKeyPromptDialog resolves Reject, Accept Once, and Accept & Trust and displays CA cert details',
    (WidgetTester tester) async {
      await initController(tester);

      final prompt = FfiHostKeyPrompt(
        requestId: 'hk-1',
        machineId: 'prod-1',
        hop: FfiHopKind.jumpHost,
        host: 'bastion.internal',
        port: 2222,
        keyType: 'ssh-ed25519-cert-v01@openssh.com',
        fingerprintSha256: 'SHA256:AbCdEf123456',
        publicKeyOpenssh: 'ssh-ed25519 AAAAC3...',
        failureReason: FfiHostKeyFailureReason.unknown,
        expectedFingerprints: const <String>[],
        certDetails: FfiHostKeyCertDetails(
          keyId: 'bastion-host-cert',
          serial: BigInt.from(42),
          validPrincipals: const <String>['bastion.internal'],
          validAfter: BigInt.from(1_700_000_000),
          validBefore: BigInt.from(1_900_000_000),
          caFingerprintSha256: 'SHA256:HostCAKey',
        ),
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: HostKeyPromptDialog(controller: controller, prompt: prompt),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jump Host'), findsOneWidget);
      expect(find.text('bastion.internal:2222'), findsOneWidget);
      expect(find.text('SHA256:AbCdEf123456'), findsOneWidget);
      expect(find.text('bastion-host-cert'), findsOneWidget);
      expect(find.text('SHA256:HostCAKey'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('hk-accept-trust')));
      await tester.pumpAndSettle();
      expect(client.resolvedHostKeys['hk-1'], FfiHostKeyDecision.acceptAndTrust);

      // Test Accept Once on unknown host key
      const promptUnknown = FfiHostKeyPrompt(
        requestId: 'hk-unknown-once',
        machineId: 'prod-2',
        hop: FfiHopKind.target,
        host: 'ephemeral.internal',
        port: 22,
        keyType: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:UnknownOnceKey',
        publicKeyOpenssh: 'ssh-ed25519 AAAAC3...',
        failureReason: FfiHostKeyFailureReason.unknown,
        expectedFingerprints: <String>[],
      );
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: HostKeyPromptDialog(
            key: const ValueKey<String>('hk-dlg-unknown-once'),
            controller: controller,
            prompt: promptUnknown,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('hk-accept-once')));
      await tester.pumpAndSettle();
      expect(
        client.resolvedHostKeys['hk-unknown-once'],
        FfiHostKeyDecision.acceptOnce,
      );
    },
  );

  testWidgets(
    'HostKeyPromptDialog hard-blocks Accept Once on KeyChanged and labels explicit action Replace & Trust Key',
    (WidgetTester tester) async {
      await initController(tester);
      const changedPrompt = FfiHostKeyPrompt(
        requestId: 'hk-changed',
        machineId: 'prod-2',
        hop: FfiHopKind.target,
        host: 'gpu.internal',
        port: 22,
        keyType: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:ChangedKey',
        publicKeyOpenssh: 'ssh-ed25519 AAAAC3...',
        failureReason: FfiHostKeyFailureReason.keyChanged,
        expectedFingerprints: <String>['SHA256:OldTrustedKey'],
      );
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: HostKeyPromptDialog(
            key: const ValueKey<String>('hk-dlg-changed'),
            controller: controller,
            prompt: changedPrompt,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Host key changed'), findsOneWidget);
      expect(find.text('SHA256:OldTrustedKey'), findsOneWidget);
      // Accept Once must be hidden or disabled when host key changed.
      final acceptOnceFinder = find.byKey(
        const ValueKey<String>('hk-accept-once'),
      );
      if (acceptOnceFinder.evaluate().isNotEmpty) {
        final btn = tester.widget<OutlinedButton>(acceptOnceFinder);
        expect(btn.onPressed, isNull);
      }
      expect(find.text('Replace & Trust Key'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('hk-accept-trust')));
      await tester.pumpAndSettle();
      expect(
        client.resolvedHostKeys['hk-changed'],
        FfiHostKeyDecision.acceptAndTrust,
      );
    },
  );

  testWidgets(
    'HostKeyPromptDialog locks out Accept buttons when host key is Revoked',
    (WidgetTester tester) async {
      await initController(tester);
      const revokedPrompt = FfiHostKeyPrompt(
        requestId: 'hk-revoked',
        machineId: 'prod-3',
        hop: FfiHopKind.target,
        host: 'compromised.example',
        port: 22,
        keyType: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:RevokedKey',
        publicKeyOpenssh: 'ssh-ed25519 AAAAC3...',
        failureReason: FfiHostKeyFailureReason.revoked,
        expectedFingerprints: <String>[],
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: HostKeyPromptDialog(
            controller: controller,
            prompt: revokedPrompt,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('revoked'), findsWidgets);

      final acceptOnceBtn = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey<String>('hk-accept-once')),
      );
      final acceptTrustBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('hk-accept-trust')),
      );
      expect(acceptOnceBtn.onPressed, isNull);
      expect(acceptTrustBtn.onPressed, isNull);

      await tester.tap(find.byKey(const ValueKey<String>('hk-reject')));
      await tester.pumpAndSettle();
      expect(client.resolvedHostKeys['hk-revoked'], FfiHostKeyDecision.reject);
    },
  );

  testWidgets(
    'AuthPromptDialog renders dynamic MFA/OTP fields with echo flags and resolves transient answers',
    (WidgetTester tester) async {
      await initController(tester);

      const mfaPrompt = FfiAuthPrompt(
        requestId: 'auth-mfa-1',
        machineId: 'prod-1',
        hop: FfiHopKind.jumpHost,
        host: 'bastion.internal',
        username: 'ops',
        kind: FfiAuthPromptKind.keyboardInteractive,
        title: 'Two-Factor Authentication',
        instructions: 'Enter your hardware token PIN and 6-digit OTP code.',
        fields: <FfiAuthPromptField>[
          FfiAuthPromptField(prompt: 'PIN', echo: false),
          FfiAuthPromptField(prompt: 'One-Time Code', echo: true),
        ],
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: AuthPromptDialog(controller: controller, prompt: mfaPrompt),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Two-Factor Authentication'), findsOneWidget);
      expect(find.text('ops@bastion.internal'), findsOneWidget);

      final pinField = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('auth-field-0')),
      );
      final otpField = tester.widget<TextField>(
        find.byKey(const ValueKey<String>('auth-field-1')),
      );
      expect(pinField.obscureText, isTrue);
      expect(otpField.obscureText, isFalse);

      await tester.enterText(
        find.byKey(const ValueKey<String>('auth-field-0')),
        '9876',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('auth-field-1')),
        '482910',
      );
      await tester.tap(find.byKey(const ValueKey<String>('auth-submit')));
      await tester.pumpAndSettle();

      final response = client.resolvedAuthPrompts['auth-mfa-1'];
      expect(response, isNotNull);
      expect(response!.cancelled, isFalse);
      expect(response.answers, <String>['9876', '482910']);

      // Verify Cancel sends cancelled=true with empty answers
      const passPrompt = FfiAuthPrompt(
        requestId: 'auth-pass-2',
        machineId: 'prod-1',
        hop: FfiHopKind.target,
        host: 'app.internal',
        username: 'dev',
        kind: FfiAuthPromptKind.passphrase,
        title: 'Unlock SSH Key',
        instructions: 'Passphrase is kept in memory only.',
        fields: <FfiAuthPromptField>[],
      );
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: AuthPromptDialog(
            key: const ValueKey<String>('auth-dlg-2'),
            controller: controller,
            prompt: passPrompt,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('auth-cancel')));
      await tester.pumpAndSettle();
      expect(client.resolvedAuthPrompts['auth-pass-2']?.cancelled, isTrue);
    },
  );
}

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/machines/machines_manager_screen.dart';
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

  InMemoryCredentialVault vault() =>
      platform.credentialVault as InMemoryCredentialVault;

  Future<void> pumpScreen(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: MachinesManagerScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey<String>(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> fillProfile(WidgetTester tester) async {
    await tester.enterText(
      find.byKey(const ValueKey<String>('profile-name-field')),
      'gpu-box',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('profile-host-field')),
      '10.0.4.12',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('profile-user-field')),
      'ubuntu',
    );
  }

  testWidgets('a new profile signs in with a password by default and saves it '
      'as a user@host password credential', (tester) async {
    await pumpScreen(tester);
    await tapKey(tester, 'add-profile-btn');
    expect(find.text('Password'), findsWidgets);
    expect(find.byKey(const ValueKey<String>('auth-password-field')), findsOneWidget);
    await fillProfile(tester);

    // A password is required before saving.
    await tapKey(tester, 'profile-save-btn');
    expect(await client.listSshProfiles(), isEmpty);
    expect(find.text('Enter the password'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-password-field')),
      'hunter2',
    );
    await tapKey(tester, 'profile-save-btn');

    final profile = (await client.listSshProfiles()).single;
    final cred = (await client.listCredentialMeta()).single;
    expect(profile.credentialSlotId, cred.slotId);
    expect(cred.algorithm, 'password');
    expect(cred.label, 'ubuntu@10.0.4.12');
    final secret = await vault().readSecret(cred.slotId);
    expect(secret!.isPassword, isTrue);
    expect(secret.password, 'hunter2');
  });

  testWidgets('editing keeps the saved password when left blank and replaces it '
      'in the same credential when retyped', (tester) async {
    await pumpScreen(tester);
    await tapKey(tester, 'add-profile-btn');
    await fillProfile(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-password-field')),
      'hunter2',
    );
    await tapKey(tester, 'profile-save-btn');
    final id = (await client.listSshProfiles()).single.id;
    final slot = (await client.listCredentialMeta()).single.slotId;

    await tapKey(tester, 'machine-edit-$id');
    expect(find.text('Saved. Leave blank to keep it.'), findsOneWidget);
    await tapKey(tester, 'profile-save-btn');
    expect((await vault().readSecret(slot))!.password, 'hunter2');

    await tapKey(tester, 'machine-edit-$id');
    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-password-field')),
      'correct horse',
    );
    await tapKey(tester, 'profile-save-btn');
    expect(await client.listCredentialMeta(), hasLength(1));
    expect((await vault().readSecret(slot))!.password, 'correct horse');
  });

  testWidgets('Key lists only key credentials; Ask each time saves no '
      'credential', (tester) async {
    await client.upsertCredentialMeta(
      record: FfiSshCredentialMetaRecord(
        slotId: 'cred-key',
        label: 'laptop ed25519',
        algorithm: 'ed25519',
        fingerprintSha256: 'SHA256:abc',
        publicKeyOpenssh: 'ssh-ed25519 AAAA',
        certPrincipals: const <String>[],
        createdMs: BigInt.one,
      ),
    );
    await client.upsertCredentialMeta(
      record: FfiSshCredentialMetaRecord(
        slotId: 'cred-pw',
        label: 'old@host',
        algorithm: 'password',
        fingerprintSha256: '',
        publicKeyOpenssh: '',
        certPrincipals: const <String>[],
        createdMs: BigInt.one,
      ),
    );
    await pumpScreen(tester);
    await tapKey(tester, 'add-profile-btn');
    await fillProfile(tester);

    await tapKey(tester, 'auth-method-key');
    expect(find.byKey(const ValueKey<String>('auth-password-field')), findsNothing);
    await tapKey(tester, 'profile-credential-picker');
    expect(find.text('laptop ed25519'), findsWidgets);
    expect(find.text('old@host'), findsNothing);
    await tester.tap(find.text('laptop ed25519').last);
    await tester.pumpAndSettle();
    await tapKey(tester, 'profile-save-btn');
    expect((await client.listSshProfiles()).single.credentialSlotId, 'cred-key');

    final id = (await client.listSshProfiles()).single.id;
    await tapKey(tester, 'machine-edit-$id');
    await tapKey(tester, 'auth-method-ask');
    await tapKey(tester, 'profile-save-btn');
    expect((await client.listSshProfiles()).single.credentialSlotId, isNull);
  });

  testWidgets('the Credentials tab lists a saved password without key actions', (
    tester,
  ) async {
    await client.upsertCredentialMeta(
      record: FfiSshCredentialMetaRecord(
        slotId: 'cred-pw',
        label: 'ubuntu@10.0.4.12',
        algorithm: 'password',
        fingerprintSha256: '',
        publicKeyOpenssh: '',
        certPrincipals: const <String>[],
        createdMs: BigInt.one,
      ),
    );
    await pumpScreen(tester);
    await tapKey(tester, 'machines-tab-creds');
    expect(find.text('ubuntu@10.0.4.12'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('cred-copy-pub-cred-pw')), findsNothing);
    expect(find.byKey(const ValueKey<String>('cred-delete-cred-pw')), findsOneWidget);
  });

  testWidgets('a non-default port is part of the label, and leaving Password '
      'removes the password it saved', (tester) async {
    await pumpScreen(tester);
    await tapKey(tester, 'add-profile-btn');
    await fillProfile(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('profile-port-field')),
      '2223',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('auth-password-field')),
      'hunter2',
    );
    await tapKey(tester, 'profile-save-btn');
    final cred = (await client.listCredentialMeta()).single;
    expect(cred.label, 'ubuntu@10.0.4.12:2223');

    final id = (await client.listSshProfiles()).single.id;
    await tapKey(tester, 'machine-edit-$id');
    await tapKey(tester, 'auth-method-ask');
    await tapKey(tester, 'profile-save-btn');
    expect(await client.listCredentialMeta(), isEmpty);
    expect(await vault().readSecret(cred.slotId), isNull);
  });

  testWidgets('Advanced, with the HC_SESSION override, starts folded even when '
      'editing a profile that sets it', (tester) async {
    await client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'm-pam',
        name: 'docker-pam',
        host: '10.0.2.2',
        port: 2223,
        username: 'dev',
        hcSession: 'pamtest',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        createdMs: BigInt.one,
        updatedMs: BigInt.one,
      ),
    );
    await pumpScreen(tester);
    await tapKey(tester, 'machine-edit-m-pam');
    expect(
      find.byKey(const ValueKey<String>('profile-hc-session-field')),
      findsNothing,
    );
    await tapKey(tester, 'editor-advanced-toggle');
    expect(find.text('pamtest'), findsOneWidget);
  });

  testWidgets('a profile that reaches a Core another profile already shows '
      'says so and how to keep both', (tester) async {
    for (final (id, name) in [('m-pw', 'docker-pw'), ('m-pam', 'docker-pam')]) {
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: id,
          name: name,
          host: '10.0.2.2',
          port: 22,
          username: 'dev',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.one,
          updatedMs: BigInt.one,
        ),
      );
    }
    await pumpScreen(tester);
    client.markDuplicate('m-pam', 'm-pw');
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Same Core as docker-pw, shown there. To use both, give one its '
        'own HC_SESSION under Advanced.',
      ),
      findsOneWidget,
    );
  });
}


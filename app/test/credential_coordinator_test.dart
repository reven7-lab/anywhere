import 'package:anywhere/core/anywhere_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_anywhere_client.dart';

class _FaultyAnywhereClient extends FakeAnywhereClient {
  _FaultyAnywhereClient() : super(startWithDemoData: false);

  bool failUpsertProfile = false;
  bool failUpsertJumpHost = false;
  bool failUpsertCredentialMeta = false;
  bool failUpsertEasyTier = false;
  int listProfilesCalls = 0;
  int listJumpHostsCalls = 0;
  int listEasyTierCalls = 0;

  @override
  Future<List<FfiSshProfileRecord>> listSshProfiles() {
    listProfilesCalls++;
    return super.listSshProfiles();
  }

  @override
  Future<List<FfiJumpHostRecord>> listJumpHosts() {
    listJumpHostsCalls++;
    return super.listJumpHosts();
  }

  @override
  Future<List<FfiEasyTierNetworkRecord>> listEasyTierNetworks() {
    listEasyTierCalls++;
    return super.listEasyTierNetworks();
  }

  @override
  Future<void> upsertSshProfile({required FfiSshProfileRecord record}) async {
    if (failUpsertProfile) throw StateError('profile db write failed');
    return super.upsertSshProfile(record: record);
  }

  @override
  Future<void> upsertJumpHost({required FfiJumpHostRecord record}) async {
    if (failUpsertJumpHost) throw StateError('jump host db write failed');
    return super.upsertJumpHost(record: record);
  }

  @override
  Future<void> upsertCredentialMeta({
    required FfiSshCredentialMetaRecord record,
  }) async {
    if (failUpsertCredentialMeta) {
      throw StateError('credential meta db write failed');
    }
    return super.upsertCredentialMeta(record: record);
  }

  @override
  Future<void> upsertEasyTierNetwork({
    required FfiEasyTierNetworkRecord record,
  }) async {
    if (failUpsertEasyTier) throw StateError('invalid easytier config');
    return super.upsertEasyTierNetwork(record: record);
  }
}

class _FaultyCredentialVault extends InMemoryCredentialVault {
  bool failNextWrite = false;

  @override
  Future<void> writeSecret(
    String slotId,
    CredentialSecretPayload payload,
  ) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('keystore write failed');
    }
    return super.writeSecret(slotId, payload);
  }
}

FfiSshProfileRecord _profile(String id, {String? slotId, String? jumpHostId}) =>
    FfiSshProfileRecord(
      id: id,
      name: 'Box $id',
      host: '10.0.1.5',
      port: 22,
      username: 'dev',
      jumpHostId: jumpHostId,
      credentialSlotId: slotId,
      remoteOs: FfiRemoteOs.unix,
      enabled: true,
      createdMs: BigInt.one,
      updatedMs: BigInt.one,
    );

FfiJumpHostRecord _jump(String id, {String? slotId}) => FfiJumpHostRecord(
      id: id,
      name: 'Bastion $id',
      host: 'jump.internal',
      port: 22,
      username: 'ops',
      credentialSlotId: slotId,
      createdMs: BigInt.one,
      updatedMs: BigInt.one,
    );

FfiEasyTierNetworkRecord _easyTier(String id, {String? secretSlotId}) =>
    FfiEasyTierNetworkRecord(
      id: id,
      name: 'Mesh $id',
      networkName: 'lab',
      secretSlotId: secretSlotId,
      peers: const <String>['tcp://198.51.100.10:11010'],
      encryptionAlgorithm: 'aes-gcm',
      disableP2P: false,
      stunServers: const <String>[],
      createdMs: BigInt.one,
      updatedMs: BigInt.one,
    );

void main() {
  late _FaultyAnywhereClient client;
  late _FaultyCredentialVault vault;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() async {
    client = _FaultyAnywhereClient();
    vault = _FaultyCredentialVault();
    platform = PlatformServices(
      credentialVault: vault,
      lifecycleBridge: AppLifecycleBridge(attachObserver: false),
      networkMonitor: FakeNetworkMonitor(),
      mediaAndClipboard: FakeMediaAndClipboardBridge(),
      soundAlertPlayer: FakeSoundAlertPlayer(),
      terminalInputDelegate: FlutterTerminalInputDelegate(),
      speechDictation: FakeSpeechDictationBridge(),
    );
    controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  test('deleting a profile cleans up its owned password slot but keeps shared SSH key slots',
      () async {
    final savedPw = await controller.credentials.saveProfileWithSignIn(
      profile: _profile('m-pw'),
      signIn: const SignInSpec(
        method: SignInMethod.password,
        password: 'secret-pw',
      ),
    );
    final pwSlot = savedPw.credentialSlotId!;
    expect(await vault.hasSecret(pwSlot), isTrue);
    expect(await client.listCredentialMeta(), hasLength(1));

    await controller.credentials.deleteProfile('m-pw');
    expect(await client.listSshProfiles(), isEmpty);
    expect(await vault.hasSecret(pwSlot), isFalse);
    expect(await client.listCredentialMeta(), isEmpty);

    // Key credential must NOT be deleted when deleting a profile bound to it.
    await controller.credentials.generateKeyCredential(
      algorithm: FfiKeyAlgorithm.ed25519,
      label: 'shared-key',
    );
    final keySlot = (await client.listCredentialMeta()).single.slotId;
    await controller.credentials.saveProfileWithSignIn(
      profile: _profile('m-key'),
      signIn: SignInSpec(method: SignInMethod.key, keySlotId: keySlot),
    );

    await controller.credentials.deleteProfile('m-key');
    expect(await vault.hasSecret(keySlot), isTrue);
    expect(await client.listCredentialMeta(), hasLength(1));
  });

  test('deleting a jump host cleans up its owned password slot but keeps shared SSH key slots',
      () async {
    final savedJump = await controller.credentials.saveJumpHostWithSignIn(
      jumpHost: _jump('jh-pw'),
      signIn: const SignInSpec(
        method: SignInMethod.password,
        password: 'jump-pw',
      ),
    );
    final pwSlot = savedJump.credentialSlotId!;
    expect(await vault.hasSecret(pwSlot), isTrue);

    await controller.credentials.deleteJumpHost('jh-pw');
    expect(await client.listJumpHosts(), isEmpty);
    expect(await vault.hasSecret(pwSlot), isFalse);
    expect(await client.listCredentialMeta(), isEmpty);

    await controller.credentials.generateKeyCredential(
      algorithm: FfiKeyAlgorithm.ed25519,
      label: 'jump-key',
    );
    final keySlot = (await client.listCredentialMeta()).single.slotId;
    await controller.credentials.saveJumpHostWithSignIn(
      jumpHost: _jump('jh-key'),
      signIn: SignInSpec(method: SignInMethod.key, keySlotId: keySlot),
    );

    await controller.credentials.deleteJumpHost('jh-key');
    expect(await vault.hasSecret(keySlot), isTrue);
    expect(await client.listCredentialMeta(), hasLength(1));
  });

  test('switching sign-in method cleans up superseded password only after profile save succeeds',
      () async {
    final initial = await controller.credentials.saveProfileWithSignIn(
      profile: _profile('m-1'),
      signIn: const SignInSpec(
        method: SignInMethod.password,
        password: 'old-pw',
      ),
    );
    final pwSlot = initial.credentialSlotId!;

    // Failed profile save must keep the previously saved password intact.
    client.failUpsertProfile = true;
    await expectLater(
      () => controller.credentials.saveProfileWithSignIn(
        profile: initial,
        signIn: SignInSpec(
          method: SignInMethod.ask,
          savedPasswordSlot: pwSlot,
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(await vault.hasSecret(pwSlot), isTrue);
    expect(await client.listCredentialMeta(), hasLength(1));

    // Once profile save succeeds, the superseded password slot is removed.
    client.failUpsertProfile = false;
    final updated = await controller.credentials.saveProfileWithSignIn(
      profile: initial,
      signIn: SignInSpec(
        method: SignInMethod.ask,
        savedPasswordSlot: pwSlot,
      ),
    );
    expect(updated.credentialSlotId, isNull);
    expect(await vault.hasSecret(pwSlot), isFalse);
    expect(await client.listCredentialMeta(), isEmpty);
  });

  test('rolls back newly written vault secrets when DB writes fail for profile, keygen, and import',
      () async {
    // 1. Profile DB failure rolls back newly created password slot.
    client.failUpsertProfile = true;
    await expectLater(
      () => controller.credentials.saveProfileWithSignIn(
        profile: _profile('m-fail'),
        signIn: const SignInSpec(
          method: SignInMethod.password,
          password: 'temp-pw',
        ),
      ),
      throwsA(isA<StateError>()),
    );
    expect(await vault.listSlotIds(), isEmpty);
    expect(await client.listCredentialMeta(), isEmpty);
    client.failUpsertProfile = false;

    // 2. Credential meta failure rolls back keygen vault secret.
    client.failUpsertCredentialMeta = true;
    await expectLater(
      () => controller.credentials.generateKeyCredential(
        algorithm: FfiKeyAlgorithm.ed25519,
        label: 'fail-gen',
        requireBiometric: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect(await vault.listSlotIds(), isEmpty);

    // 3. Credential meta failure rolls back imported key vault secret.
    await expectLater(
      () => controller.credentials.importKeyCredential(
        label: 'fail-import',
        privateKeyPem: '-----BEGIN OPENSSH PRIVATE KEY-----\nKEY\n-----END OPENSSH PRIVATE KEY-----',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await vault.listSlotIds(), isEmpty);
  });

  test('EasyTier save writes SQLite first, rolls back on vault write failure, and fails closed on missing secret',
      () async {
    // 1. Invalid config rejected by SQLite never touches Vault.
    client.failUpsertEasyTier = true;
    await expectLater(
      () => controller.credentials.saveEasyTierNetwork(
        record: _easyTier('et-bad'),
        secret: 'never-write',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await vault.listSlotIds(), isEmpty);
    client.failUpsertEasyTier = false;

    // 2. Vault write failure rolls back newly inserted SQLite network.
    vault.failNextWrite = true;
    await expectLater(
      () => controller.credentials.saveEasyTierNetwork(
        record: _easyTier('et-vault-fail'),
        secret: 'mesh-secret',
      ),
      throwsA(isA<StateError>()),
    );
    expect(await client.listEasyTierNetworks(), isEmpty);

    // 3. Successful save + delete cleans up vault secret.
    final saved = await controller.credentials.saveEasyTierNetwork(
      record: _easyTier('et-ok'),
      secret: 'mesh-secret',
    );
    expect(saved.secretSlotId, isNotNull);
    expect(await vault.hasSecret(saved.secretSlotId!), isTrue);

    // If vault secret disappears, connectMachine fails closed.
    await vault.deleteSecret(saved.secretSlotId!);
    await client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'm-et',
        name: 'Mesh Box',
        host: '10.144.144.2',
        port: 22,
        username: 'dev',
        easytierNetworkId: 'et-ok',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        createdMs: BigInt.one,
        updatedMs: BigInt.one,
      ),
    );
    await expectLater(
      () => controller.credentials.connectMachine('m-et'),
      throwsA(isA<StateError>()),
    );

    // Re-save secret and delete EasyTier network -> removes secret from vault.
    await controller.credentials.saveEasyTierNetwork(
      record: saved,
      previous: saved,
      secret: 'mesh-secret-2',
    );
    expect(await vault.hasSecret(saved.secretSlotId!), isTrue);
    await controller.credentials.deleteEasyTierNetwork('et-ok');
    expect(await vault.hasSecret(saved.secretSlotId!), isFalse);
  });

  test('replaceCertificateAndReconnect preserves requireBiometric, rolls back on DB failure, and reconnects authPaused machines',
      () async {
    await controller.credentials.generateKeyCredential(
      algorithm: FfiKeyAlgorithm.ed25519,
      label: 'prod-ca',
      requireBiometric: true,
    );
    final meta = (await client.listCredentialMeta()).single;
    expect(vault.isSlotBiometricProtected(meta.slotId), isTrue);

    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    client.certInspectorOverride = (String cert) => FfiCertificateInfo(
          keyId: 'renewed-cert',
          serial: BigInt.from(7),
          certType: FfiCertificateKind.user,
          validPrincipals: const <String>['ops'],
          validAfter: BigInt.from(nowSec - 60),
          validBefore: BigInt.from(nowSec + 86400 * 7),
          caFingerprintSha256: 'SHA256:CA',
          publicKeyFingerprintSha256: meta.fingerprintSha256,
          algorithm: 'ssh-ed25519-cert-v01@openssh.com',
          validityStatus: FfiCertValidityStatus.valid,
          remainingSeconds: BigInt.from(86400 * 7),
        );

    await client.upsertSshProfile(
      record: _profile('m-paused', slotId: meta.slotId),
    );
    client.setMachineState('m-paused', FfiMachineConnectionState.authPaused);

    // If DB meta update fails, vault must roll back to previous payload (no cert).
    client.failUpsertCredentialMeta = true;
    await expectLater(
      () => controller.credentials.replaceCertificateAndReconnect(
        meta: meta,
        certificateOpenssh: 'ssh-ed25519-cert-v01@openssh.com NEW_CERT',
        biometricPromptTitle: 'Verify',
        missingKeyMessage: 'Missing key',
      ),
      throwsA(isA<StateError>()),
    );
    final rolledBack = await vault.readSecret(meta.slotId);
    expect(rolledBack?.certificateOpenssh, isNull);
    expect(rolledBack?.requireBiometric, isTrue);
    client.failUpsertCredentialMeta = false;

    // On success, requireBiometric stays true and authPaused machine reconnects.
    final result = await controller.credentials.replaceCertificateAndReconnect(
      meta: meta,
      certificateOpenssh: 'ssh-ed25519-cert-v01@openssh.com NEW_CERT',
      biometricPromptTitle: 'Verify',
      missingKeyMessage: 'Missing key',
    );
    expect(result.reconnectedCount, 1);
    expect(result.meta.certKeyId, 'renewed-cert');
    expect(vault.isSlotBiometricProtected(meta.slotId), isTrue);
    final updatedSecret = await vault.readSecret(meta.slotId);
    expect(updatedSecret?.requireBiometric, isTrue);
    expect(
      updatedSecret?.certificateOpenssh,
      'ssh-ed25519-cert-v01@openssh.com NEW_CERT',
    );
    expect(client.recordedConnectCredentials['m-paused']?.target.kind,
        FfiCredentialKind.certificate);
  });

  test('restoreVaultMachines queries profiles, jump hosts, and EasyTier networks once per batch',
      () async {
    await vault.writeSecret(
      'slot-target',
      const CredentialSecretPayload(privateKeyPem: 'KEY_TARGET'),
    );
    await vault.writeSecret(
      'slot-jump',
      const CredentialSecretPayload(privateKeyPem: 'KEY_JUMP'),
    );
    await vault.writeSecret(
      'slot-et',
      const CredentialSecretPayload.password('mesh-secret'),
    );

    await client.upsertJumpHost(record: _jump('jh-1', slotId: 'slot-jump'));
    await client.upsertEasyTierNetwork(
      record: _easyTier('et-1', secretSlotId: 'slot-et'),
    );
    await client.upsertSshProfile(
      record: _profile('m-direct', slotId: 'slot-target'),
    );
    await client.upsertSshProfile(
      record: _profile('m-jump', jumpHostId: 'jh-1'),
    );
    await client.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'm-et',
        name: 'Box m-et',
        host: '10.144.0.2',
        port: 22,
        username: 'dev',
        easytierNetworkId: 'et-1',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        createdMs: BigInt.one,
        updatedMs: BigInt.one,
      ),
    );
    await client.upsertSshProfile(record: _profile('m-ask'));

    client.listProfilesCalls = 0;
    client.listJumpHostsCalls = 0;
    client.listEasyTierCalls = 0;

    await controller.credentials.restoreVaultMachines(
      <String>{'m-direct', 'm-jump', 'm-et', 'm-ask'},
    );

    expect(client.listProfilesCalls, 1);
    expect(client.listJumpHostsCalls, 1);
    expect(client.listEasyTierCalls, 1);
    expect(
      client.recordedConnectCredentials['m-direct']?.target.privateKeyPem,
      'KEY_TARGET',
    );
    expect(
      client.recordedConnectCredentials['m-jump']?.jumpHost?.privateKeyPem,
      'KEY_JUMP',
    );
    expect(
      client.recordedConnectCredentials['m-et']?.easytierNetworkSecret,
      'mesh-secret',
    );
    expect(client.recordedConnectCredentials.containsKey('m-ask'), isFalse);
  });
}

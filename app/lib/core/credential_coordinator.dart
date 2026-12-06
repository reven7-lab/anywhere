import 'anywhere_client.dart';

/// `algorithm` stored in the metadata of an SSH Credential that holds a
/// saved login password instead of a key.
const String kPasswordCredentialAlgorithm = 'password';

bool isPasswordCredential(FfiSshCredentialMetaRecord meta) =>
    meta.algorithm == kPasswordCredentialAlgorithm;

/// `user@host`, plus `:port` when it is not 22.
String passwordCredentialLabel(String user, String host, int port) =>
    port == 22 ? '$user@$host' : '$user@$host:$port';

/// How a Machine or Jump Host authenticates.
enum SignInMethod { password, key, ask }

/// Headless sign-in configuration submitted when saving an SSH Profile or Jump Host.
class SignInSpec {
  const SignInSpec({
    required this.method,
    this.keySlotId,
    this.password,
    this.savedPasswordSlot,
  });

  final SignInMethod method;
  final String? keySlotId;
  final String? password;
  final String? savedPasswordSlot;
}

class _PreparedSignInSlot {
  const _PreparedSignInSlot({
    required this.slotId,
    this.writtenSlotId,
    this.createdNewSlot = false,
    this.previousSecret,
    this.previousMeta,
  });

  final String? slotId;
  final String? writtenSlotId;
  final bool createdNewSlot;
  final CredentialSecretPayload? previousSecret;
  final FfiSshCredentialMetaRecord? previousMeta;
}

/// Deep headless coordinator owning all multi-step orchestration between
/// Rust SQLite records (`SSH Profile`, `Jump Host`, `EasyTier`, `CredentialMeta`)
/// and platform `CredentialVault` secrets, with transactional rollback and
/// owned-password lifecycle cleanup.
class CredentialCoordinator {
  CredentialCoordinator(this._controller);

  final AnywhereController _controller;
  int _slotSeq = 0;
  final Set<String> _restoreInFlight = <String>{};

  static bool _hasSlot(String? id) => id != null && id.trim().isNotEmpty;

  AnywhereClient get _client => _controller.client;
  CredentialVault get _vault => _controller.platform.credentialVault;

  String _allocateSlotId(int nowMs) => 'cred-$nowMs-${++_slotSeq}';

  /// Saves an SSH Profile together with its sign-in credential, rolling back
  /// any newly written password secret if persistence fails and cleaning up
  /// superseded password slots after persistence succeeds.
  Future<FfiSshProfileRecord> saveProfileWithSignIn({
    required FfiSshProfileRecord profile,
    required SignInSpec signIn,
  }) async {
    final prepared = await _prepareSignInSlot(
      signIn,
      label: passwordCredentialLabel(
        profile.username,
        profile.host,
        profile.port,
      ),
    );
    final updated = FfiSshProfileRecord(
      id: profile.id,
      name: profile.name,
      host: profile.host,
      port: profile.port,
      username: profile.username,
      jumpHostId: profile.jumpHostId,
      easytierNetworkId: profile.easytierNetworkId,
      credentialSlotId: prepared.slotId,
      hcSession: profile.hcSession,
      herdrCoreBin: profile.herdrCoreBin,
      remoteOs: profile.remoteOs,
      enabled: profile.enabled,
      lastCoreId: profile.lastCoreId,
      createdMs: profile.createdMs,
      updatedMs: profile.updatedMs,
    );
    try {
      await _client.upsertSshProfile(record: updated);
    } catch (_) {
      await _rollbackPreparedSignInSlot(prepared);
      rethrow;
    }
    if (signIn.method != SignInMethod.password &&
        signIn.savedPasswordSlot != null) {
      await _deleteOwnedPasswordSlot(
        signIn.savedPasswordSlot,
        excludingProfileId: updated.id,
      );
    }
    return updated;
  }

  /// Deletes an SSH Profile and removes its owned password credential from
  /// both SQLite metadata and `CredentialVault` when no other record uses it.
  Future<bool> deleteProfile(String profileId) async {
    final existing = (await _client.listSshProfiles())
        .where((p) => p.id == profileId)
        .firstOrNull;
    final deleted = await _client.deleteSshProfile(id: profileId);
    if (deleted && existing?.credentialSlotId != null) {
      await _deleteOwnedPasswordSlot(
        existing!.credentialSlotId,
        excludingProfileId: profileId,
      );
    }
    return deleted;
  }

  /// Saves a Jump Host together with its sign-in credential, rolling back
  /// any newly written password secret if persistence fails and cleaning up
  /// superseded password slots after persistence succeeds.
  Future<FfiJumpHostRecord> saveJumpHostWithSignIn({
    required FfiJumpHostRecord jumpHost,
    required SignInSpec signIn,
  }) async {
    final prepared = await _prepareSignInSlot(
      signIn,
      label: passwordCredentialLabel(
        jumpHost.username,
        jumpHost.host,
        jumpHost.port,
      ),
    );
    final updated = FfiJumpHostRecord(
      id: jumpHost.id,
      name: jumpHost.name,
      host: jumpHost.host,
      port: jumpHost.port,
      username: jumpHost.username,
      credentialSlotId: prepared.slotId,
      createdMs: jumpHost.createdMs,
      updatedMs: jumpHost.updatedMs,
    );
    try {
      await _client.upsertJumpHost(record: updated);
    } catch (_) {
      await _rollbackPreparedSignInSlot(prepared);
      rethrow;
    }
    if (signIn.method != SignInMethod.password &&
        signIn.savedPasswordSlot != null) {
      await _deleteOwnedPasswordSlot(
        signIn.savedPasswordSlot,
        excludingJumpHostId: updated.id,
      );
    }
    return updated;
  }

  /// Deletes a Jump Host and removes its owned password credential from both
  /// SQLite metadata and `CredentialVault` when no other record uses it.
  Future<bool> deleteJumpHost(String jumpHostId) async {
    final existing = (await _client.listJumpHosts())
        .where((j) => j.id == jumpHostId)
        .firstOrNull;
    final deleted = await _client.deleteJumpHost(id: jumpHostId);
    if (deleted && existing?.credentialSlotId != null) {
      await _deleteOwnedPasswordSlot(
        existing!.credentialSlotId,
        excludingJumpHostId: jumpHostId,
      );
    }
    return deleted;
  }

  /// Persists an EasyTier network in SQLite BEFORE mutating `CredentialVault`
  /// so rejected configurations never touch the vault, rolling back SQLite if
  /// the vault write fails.
  Future<FfiEasyTierNetworkRecord> saveEasyTierNetwork({
    required FfiEasyTierNetworkRecord record,
    String? secret,
    FfiEasyTierNetworkRecord? previous,
  }) async {
    final hasNewSecret = secret != null && secret.isNotEmpty;
    final existingSlotId = previous?.secretSlotId ?? record.secretSlotId;
    final secretSlotId = hasNewSecret
        ? (existingSlotId ?? 'et-secret-${record.id}')
        : existingSlotId;
    final savedRecord = FfiEasyTierNetworkRecord(
      id: record.id,
      name: record.name,
      networkName: record.networkName,
      secretSlotId: secretSlotId,
      peers: record.peers,
      ipv4: record.ipv4,
      encryptionAlgorithm: record.encryptionAlgorithm,
      disableP2P: record.disableP2P,
      stunServers: record.stunServers,
      createdMs: previous?.createdMs ?? record.createdMs,
      updatedMs: record.updatedMs,
    );

    await _client.upsertEasyTierNetwork(record: savedRecord);
    if (hasNewSecret && secretSlotId != null) {
      try {
        await _vault.writeSecret(
          secretSlotId,
          CredentialSecretPayload.password(secret),
        );
      } catch (_) {
        if (previous != null) {
          await _client.upsertEasyTierNetwork(record: previous).catchError((_) {});
        } else {
          await _client.deleteEasyTierNetwork(id: savedRecord.id).catchError((_) => false);
        }
        rethrow;
      }
    }
    return savedRecord;
  }

  /// Deletes an EasyTier network and removes its secret slot from `CredentialVault`.
  Future<bool> deleteEasyTierNetwork(String networkId) async {
    final existing = (await _client.listEasyTierNetworks())
        .where((n) => n.id == networkId)
        .firstOrNull;
    final deleted = await _client.deleteEasyTierNetwork(id: networkId);
    final slotId = existing?.secretSlotId;
    if (deleted && slotId != null && slotId.isNotEmpty) {
      await _vault.deleteSecret(slotId);
    }
    return deleted;
  }

  /// Generates a new SSH keypair, stores the private key in `CredentialVault`,
  /// and persists its metadata in SQLite with rollback on DB failure.
  Future<FfiGeneratedKeyPair> generateKeyCredential({
    required FfiKeyAlgorithm algorithm,
    required String label,
    String comment = '',
    String? passphrase,
    bool requireBiometric = false,
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final slotId = _allocateSlotId(nowMs);
    final kp = await _client.generateSshKeypair(
      algorithm: algorithm,
      comment: comment.trim(),
      passphrase: passphrase,
    );
    await _vault.writeSecret(
      slotId,
      CredentialSecretPayload(
        privateKeyPem: kp.privateKeyPem,
        passphrase: passphrase,
        requireBiometric: requireBiometric,
      ),
    );
    try {
      await _client.upsertCredentialMeta(
        record: FfiSshCredentialMetaRecord(
          slotId: slotId,
          label: label.trim(),
          algorithm: algorithm.name,
          fingerprintSha256: kp.fingerprintSha256,
          publicKeyOpenssh: kp.publicKeyOpenssh,
          certPrincipals: const <String>[],
          createdMs: BigInt.from(nowMs),
        ),
      );
    } catch (_) {
      await _vault.deleteSecret(slotId).catchError((_) {});
      rethrow;
    }
    return kp;
  }

  /// Validates an optional OpenSSH certificate against [privateKeyPem], stores
  /// the credential in `CredentialVault`, and persists metadata with rollback.
  Future<FfiSshCredentialMetaRecord> importKeyCredential({
    required String label,
    required String privateKeyPem,
    String? passphrase,
    String? certificateOpenssh,
    bool requireBiometric = false,
  }) async {
    final keyPem = privateKeyPem.trim();
    final certPem = certificateOpenssh?.trim() ?? '';
    FfiCertificateInfo? certInfo;
    if (certPem.isNotEmpty) {
      certInfo = await _client.verifyCertificateMatchesKey(
        certOpenssh: certPem,
        privateKeyPem: keyPem,
        passphrase: passphrase,
      );
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final slotId = _allocateSlotId(nowMs);
    await _vault.writeSecret(
      slotId,
      CredentialSecretPayload(
        privateKeyPem: keyPem,
        passphrase: passphrase,
        certificateOpenssh: certPem.isEmpty ? null : certPem,
        requireBiometric: requireBiometric,
      ),
    );
    final record = FfiSshCredentialMetaRecord(
      slotId: slotId,
      label: label.trim(),
      algorithm: certInfo?.algorithm ?? 'openssh',
      fingerprintSha256: certInfo?.publicKeyFingerprintSha256 ?? 'imported',
      publicKeyOpenssh: certPem.isNotEmpty ? certPem : 'imported',
      certKeyId: certInfo?.keyId,
      certPrincipals: certInfo?.validPrincipals ?? const <String>[],
      certValidAfter: certInfo?.validAfter,
      certValidBefore: certInfo?.validBefore,
      certCaFingerprint: certInfo?.caFingerprintSha256,
      createdMs: BigInt.from(nowMs),
    );
    try {
      await _client.upsertCredentialMeta(record: record);
    } catch (_) {
      await _vault.deleteSecret(slotId).catchError((_) {});
      rethrow;
    }
    return record;
  }

  /// Replaces the OpenSSH certificate on [meta]'s vault slot while preserving
  /// its `requireBiometric` policy, rolls back on DB failure, and automatically
  /// reconnects any `authPaused` machines referencing that slot.
  Future<({FfiSshCredentialMetaRecord meta, int reconnectedCount})>
      replaceCertificateAndReconnect({
    required FfiSshCredentialMetaRecord meta,
    required String certificateOpenssh,
    required String biometricPromptTitle,
    required String missingKeyMessage,
  }) async {
    final newCert = certificateOpenssh.trim();
    final existing = await _vault.readSecret(
      meta.slotId,
      biometricPromptTitle: biometricPromptTitle,
    );
    if (existing == null) {
      throw StateError(missingKeyMessage);
    }
    final info = await _client.verifyCertificateMatchesKey(
      certOpenssh: newCert,
      privateKeyPem: existing.privateKeyPem,
      passphrase: existing.passphrase,
    );
    await _vault.writeSecret(
      meta.slotId,
      CredentialSecretPayload(
        privateKeyPem: existing.privateKeyPem,
        passphrase: existing.passphrase,
        certificateOpenssh: newCert,
        requireBiometric: existing.requireBiometric,
      ),
    );
    final updatedMeta = FfiSshCredentialMetaRecord(
      slotId: meta.slotId,
      label: meta.label,
      algorithm: meta.algorithm,
      fingerprintSha256: meta.fingerprintSha256,
      publicKeyOpenssh: meta.publicKeyOpenssh,
      certKeyId: info.keyId,
      certPrincipals: info.validPrincipals,
      certValidAfter: info.validAfter,
      certValidBefore: info.validBefore,
      certCaFingerprint: info.caFingerprintSha256,
      createdMs: meta.createdMs,
    );
    try {
      await _client.upsertCredentialMeta(record: updatedMeta);
    } catch (_) {
      await _vault.writeSecret(meta.slotId, existing).catchError((_) {});
      rethrow;
    }
    final reconnectedCount = await _reconnectAuthPausedForSlot(meta.slotId);
    return (meta: updatedMeta, reconnectedCount: reconnectedCount);
  }

  /// Deletes a credential's metadata from SQLite and its secret from `CredentialVault`.
  Future<void> deleteCredential(String slotId) async {
    await _client.deleteCredentialMeta(slotId: slotId);
    await _vault.deleteSecret(slotId);
  }

  /// Resolves credentials dynamically from `CredentialVault` (target, optional
  /// Jump Host, and optional EasyTier network secret) and dials [machineId].
  Future<void> connectMachine(String machineId) async {
    final profiles = await _client.listSshProfiles();
    final profile = profiles.where((p) => p.id == machineId).firstOrNull;
    if (profile == null) {
      await _client.connectMachine(machineId: machineId);
      return;
    }
    final jumpsById = profile.jumpHostId != null
        ? <String, FfiJumpHostRecord>{
            for (final j in await _client.listJumpHosts()) j.id: j,
          }
        : const <String, FfiJumpHostRecord>{};
    final networksById = profile.easytierNetworkId != null
        ? <String, FfiEasyTierNetworkRecord>{
            for (final n in await _client.listEasyTierNetworks()) n.id: n,
          }
        : const <String, FfiEasyTierNetworkRecord>{};
    await _connectProfile(
      profile,
      jumpsById: jumpsById,
      networksById: networksById,
    );
  }

  /// Connects every enabled profile in [candidateIds] backed by at least one
  /// `CredentialVault` slot (target, Jump Host, or EasyTier secret), querying
  /// the profile, jump host, and EasyTier tables once for the entire batch.
  Future<void> restoreVaultMachines(
    Set<String> candidateIds, {
    bool Function(String machineId)? shouldConnect,
  }) async {
    final pending = candidateIds.difference(_restoreInFlight);
    if (pending.isEmpty) return;

    final profiles = await _client.listSshProfiles();
    final jumps = await _client.listJumpHosts();
    final networks = await _client.listEasyTierNetworks();

    final jumpsById = <String, FfiJumpHostRecord>{
      for (final j in jumps) j.id: j,
    };
    final networksById = <String, FfiEasyTierNetworkRecord>{
      for (final n in networks) n.id: n,
    };

    final targets = <FfiSshProfileRecord>[];
    for (final profile in profiles) {
      if (!profile.enabled || !pending.contains(profile.id)) continue;
      final jump =
          profile.jumpHostId == null ? null : jumpsById[profile.jumpHostId!];
      final network = profile.easytierNetworkId == null
          ? null
          : networksById[profile.easytierNetworkId!];
      final usesVault = _hasSlot(profile.credentialSlotId) ||
          _hasSlot(jump?.credentialSlotId) ||
          _hasSlot(network?.secretSlotId);
      if (usesVault) {
        targets.add(profile);
      }
    }
    if (targets.isEmpty) return;

    await Future.wait(
      targets.map((profile) async {
        if (shouldConnect != null && !shouldConnect(profile.id)) return;
        if (!_restoreInFlight.add(profile.id)) return;
        try {
          await _connectProfile(
            profile,
            jumpsById: jumpsById,
            networksById: networksById,
          );
        } catch (_) {
          // Leave per-machine status diagnostics updated by the bridge; one failure must not block peers.
        } finally {
          _restoreInFlight.remove(profile.id);
        }
      }),
    );
  }

  Future<void> _connectProfile(
    FfiSshProfileRecord profile, {
    required Map<String, FfiJumpHostRecord> jumpsById,
    required Map<String, FfiEasyTierNetworkRecord> networksById,
  }) async {
    final l10n = _controller.systemLocalizations;
    final targetInput = await _loadCredentialInput(
      profile.credentialSlotId,
      promptTitle: l10n.appUnlockKeyFor(profile.name),
    );
    FfiCredentialInput? jumpInput;
    final jump =
        profile.jumpHostId == null ? null : jumpsById[profile.jumpHostId!];
    if (jump != null) {
      jumpInput = await _loadCredentialInput(
        jump.credentialSlotId,
        promptTitle: l10n.appUnlockKeyFor(jump.name),
      );
    }
    String? easytierNetworkSecret;
    final network = profile.easytierNetworkId == null
        ? null
        : networksById[profile.easytierNetworkId!];
    final secretSlotId = network?.secretSlotId;
    if (network != null && secretSlotId != null && secretSlotId.isNotEmpty) {
      final payload = await _vault.readSecret(
        secretSlotId,
        biometricPromptTitle: l10n.appUnlockKeyFor(network.name),
      );
      final secret = payload?.password;
      if (secret == null || secret.isEmpty) {
        throw StateError(
          'EasyTier network "${network.name}" secret is missing from the device vault; '
          'open EasyTier settings and re-enter the network secret.',
        );
      }
      easytierNetworkSecret = secret;
    }

    await _client.connectMachine(
      machineId: profile.id,
      credentials: FfiConnectCredentials(
        target: targetInput,
        jumpHost: jumpInput,
        easytierNetworkSecret: easytierNetworkSecret,
      ),
    );
  }

  Future<_PreparedSignInSlot> _prepareSignInSlot(
    SignInSpec signIn, {
    required String label,
  }) async {
    switch (signIn.method) {
      case SignInMethod.ask:
        return const _PreparedSignInSlot(slotId: null);
      case SignInMethod.key:
        return _PreparedSignInSlot(slotId: signIn.keySlotId);
      case SignInMethod.password:
        final rawPassword = signIn.password ?? '';
        if (rawPassword.isEmpty) {
          return _PreparedSignInSlot(slotId: signIn.savedPasswordSlot);
        }
        final nowMs = DateTime.now().millisecondsSinceEpoch;
        final existingSlot = signIn.savedPasswordSlot;
        final isNew = existingSlot == null || existingSlot.isEmpty;
        final slotId = isNew ? _allocateSlotId(nowMs) : existingSlot;
        CredentialSecretPayload? previousSecret;
        FfiSshCredentialMetaRecord? previousMeta;
        if (!isNew) {
          previousSecret = await _vault.readSecret(slotId);
          previousMeta = (await _client.listCredentialMeta())
              .where((m) => m.slotId == slotId)
              .firstOrNull;
        }
        await _vault.writeSecret(
          slotId,
          CredentialSecretPayload.password(rawPassword),
        );
        try {
          await _client.upsertCredentialMeta(
            record: FfiSshCredentialMetaRecord(
              slotId: slotId,
              label: label,
              algorithm: kPasswordCredentialAlgorithm,
              fingerprintSha256: '',
              publicKeyOpenssh: '',
              certPrincipals: const <String>[],
              createdMs: previousMeta?.createdMs ?? BigInt.from(nowMs),
            ),
          );
        } catch (_) {
          if (isNew) {
            await _vault.deleteSecret(slotId).catchError((_) {});
          } else if (previousSecret != null) {
            await _vault.writeSecret(slotId, previousSecret).catchError((_) {});
          }
          rethrow;
        }
        return _PreparedSignInSlot(
          slotId: slotId,
          writtenSlotId: slotId,
          createdNewSlot: isNew,
          previousSecret: previousSecret,
          previousMeta: previousMeta,
        );
    }
  }

  Future<void> _rollbackPreparedSignInSlot(_PreparedSignInSlot prepared) async {
    final slotId = prepared.writtenSlotId;
    if (slotId == null) return;
    if (prepared.createdNewSlot) {
      await _client.deleteCredentialMeta(slotId: slotId).catchError((_) => false);
      await _vault.deleteSecret(slotId).catchError((_) {});
      return;
    }
    if (prepared.previousSecret != null) {
      await _vault
          .writeSecret(slotId, prepared.previousSecret!)
          .catchError((_) {});
    }
    if (prepared.previousMeta != null) {
      await _client
          .upsertCredentialMeta(record: prepared.previousMeta!)
          .catchError((_) {});
    }
  }

  Future<void> _deleteOwnedPasswordSlot(
    String? slotId, {
    String? excludingProfileId,
    String? excludingJumpHostId,
  }) async {
    if (slotId == null || slotId.isEmpty) return;
    final meta = (await _client.listCredentialMeta())
        .where((c) => c.slotId == slotId)
        .firstOrNull;
    if (meta == null || !isPasswordCredential(meta)) return;

    final profiles = await _client.listSshProfiles();
    final stillUsedByProfile = profiles.any(
      (p) => p.id != excludingProfileId && p.credentialSlotId == slotId,
    );
    if (stillUsedByProfile) return;

    final jumps = await _client.listJumpHosts();
    final stillUsedByJump = jumps.any(
      (j) => j.id != excludingJumpHostId && j.credentialSlotId == slotId,
    );
    if (stillUsedByJump) return;

    await _client.deleteCredentialMeta(slotId: slotId);
    await _vault.deleteSecret(slotId);
  }

  Future<int> _reconnectAuthPausedForSlot(String slotId) async {
    final snapshot = _controller.snapshot;
    if (snapshot == null) return 0;
    final authPausedIds = snapshot.machines
        .where((m) => m.state == FfiMachineConnectionState.authPaused)
        .map((m) => m.machineId)
        .toSet();
    if (authPausedIds.isEmpty) return 0;

    final profiles = await _client.listSshProfiles();
    final jumps = await _client.listJumpHosts();
    final jumpsById = <String, FfiJumpHostRecord>{
      for (final j in jumps) j.id: j,
    };
    final matchingJumpIds = jumps
        .where((j) => j.credentialSlotId == slotId)
        .map((j) => j.id)
        .toSet();

    final matching = profiles.where((profile) {
      if (!authPausedIds.contains(profile.id)) return false;
      return profile.credentialSlotId == slotId ||
          (profile.jumpHostId != null &&
              matchingJumpIds.contains(profile.jumpHostId));
    }).toList(growable: false);
    if (matching.isEmpty) return 0;

    final networksById = matching.any((p) => p.easytierNetworkId != null)
        ? <String, FfiEasyTierNetworkRecord>{
            for (final n in await _client.listEasyTierNetworks()) n.id: n,
          }
        : const <String, FfiEasyTierNetworkRecord>{};

    var triggered = 0;
    for (final profile in matching) {
      try {
        await _connectProfile(
          profile,
          jumpsById: jumpsById,
          networksById: networksById,
        );
        triggered++;
      } catch (_) {
        // Leave machine diagnostics updated by connectMachine.
      }
    }
    return triggered;
  }

  Future<FfiCredentialInput> _loadCredentialInput(
    String? slotId, {
    required String promptTitle,
  }) async {
    if (slotId == null || slotId.isEmpty) {
      return const FfiCredentialInput(kind: FfiCredentialKind.interactive);
    }
    final payload = await _vault.readSecret(
      slotId,
      biometricPromptTitle: promptTitle,
    );
    if (payload == null) {
      return const FfiCredentialInput(kind: FfiCredentialKind.interactive);
    }
    if (payload.isPassword) {
      return FfiCredentialInput(
        kind: FfiCredentialKind.password,
        password: payload.password,
      );
    }
    final hasCert = payload.certificateOpenssh != null &&
        payload.certificateOpenssh!.trim().isNotEmpty;
    return FfiCredentialInput(
      kind: hasCert
          ? FfiCredentialKind.certificate
          : FfiCredentialKind.privateKey,
      privateKeyPem: payload.privateKeyPem,
      passphrase: payload.passphrase,
      certificateOpenssh: payload.certificateOpenssh,
    );
  }
}

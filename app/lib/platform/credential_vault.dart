import 'package:flutter/services.dart';

/// Sensitive SSH authentication material kept strictly inside the platform
/// keystore: a private key (with optional passphrase and certificate) or a
/// saved login password.
class CredentialSecretPayload {
  const CredentialSecretPayload({
    required this.privateKeyPem,
    this.passphrase,
    this.certificateOpenssh,
    this.password,
    this.requireBiometric = false,
  });

  /// A saved login password with no key material.
  const CredentialSecretPayload.password(
    String this.password, {
    this.requireBiometric = false,
  }) : privateKeyPem = '',
       passphrase = null,
       certificateOpenssh = null;

  final String privateKeyPem;
  final String? passphrase;
  final String? certificateOpenssh;
  final String? password;
  final bool requireBiometric;

  bool get isPassword => privateKeyPem.isEmpty && (password ?? '').isNotEmpty;

  Map<String, Object?> toMap() => <String, Object?>{
    'privateKeyPem': privateKeyPem,
    'passphrase': passphrase,
    'certificateOpenssh': certificateOpenssh,
    'password': password,
  };

  static CredentialSecretPayload? fromMap(Map<Object?, Object?>? raw) {
    if (raw == null) return null;
    final key = raw['privateKeyPem'] as String? ?? '';
    final password = raw['password'] as String?;
    if (key.isEmpty && (password == null || password.isEmpty)) return null;
    return CredentialSecretPayload(
      privateKeyPem: key,
      passphrase: raw['passphrase'] as String?,
      certificateOpenssh: raw['certificateOpenssh'] as String?,
      password: password,
      requireBiometric: raw['requireBiometric'] as bool? ?? false,
    );
  }

  @override
  String toString() =>
      'CredentialSecretPayload(hasKey: ${privateKeyPem.isNotEmpty}, '
      'hasPassphrase: ${passphrase != null && passphrase!.isNotEmpty}, '
      'hasCert: ${certificateOpenssh != null && certificateOpenssh!.isNotEmpty}, '
      'hasPassword: ${password != null && password!.isNotEmpty})';
}

/// Platform-agnostic secure vault storing SSH private keys, passphrases, and certificates.
abstract class CredentialVault {
  Future<void> writeSecret(
    String slotId,
    CredentialSecretPayload payload, {
    bool requireBiometric = false,
  });

  Future<CredentialSecretPayload?> readSecret(
    String slotId, {
    String? biometricPromptTitle,
  });

  Future<void> deleteSecret(String slotId);

  Future<bool> hasSecret(String slotId);

  Future<List<String>> listSlotIds();

  Future<bool> isBiometricAvailable();
}

/// Production `CredentialVault` backed by the native platform Keystore/Keychain channel.
class MethodChannelCredentialVault implements CredentialVault {
  MethodChannelCredentialVault({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.anywhere/credential_vault';

  final MethodChannel _channel;

  @override
  Future<void> writeSecret(
    String slotId,
    CredentialSecretPayload payload, {
    bool requireBiometric = false,
  }) async {
    await _channel.invokeMethod<void>('writeSecret', <String, Object?>{
      'slotId': slotId,
      'payload': payload.toMap(),
      'requireBiometric': requireBiometric,
    });
  }

  @override
  Future<CredentialSecretPayload?> readSecret(
    String slotId, {
    String? biometricPromptTitle,
  }) async {
    final result = await _channel.invokeMapMethod<Object?, Object?>(
      'readSecret',
      <String, Object?>{
        'slotId': slotId,
        'biometricPromptTitle': biometricPromptTitle,
      },
    );
    return CredentialSecretPayload.fromMap(result);
  }

  @override
  Future<void> deleteSecret(String slotId) async {
    await _channel.invokeMethod<void>('deleteSecret', <String, Object?>{
      'slotId': slotId,
    });
  }

  @override
  Future<bool> hasSecret(String slotId) async {
    final ok = await _channel.invokeMethod<bool>('hasSecret', <String, Object?>{
      'slotId': slotId,
    });
    return ok ?? false;
  }

  @override
  Future<List<String>> listSlotIds() async {
    final list = await _channel.invokeListMethod<String>('listSlotIds');
    return list ?? const <String>[];
  }

  @override
  Future<bool> isBiometricAvailable() async {
    final ok = await _channel.invokeMethod<bool>('isBiometricAvailable');
    return ok ?? false;
  }
}

/// Deterministic in-memory `CredentialVault` test double (never touches disk or keystore).
class InMemoryCredentialVault implements CredentialVault {
  InMemoryCredentialVault({this.biometricAvailable = true});

  final Map<String, CredentialSecretPayload> _secrets =
      <String, CredentialSecretPayload>{};
  final Set<String> _biometricSlots = <String>{};
  bool biometricAvailable;
  bool simulateBiometricFailure = false;

  bool isSlotBiometricProtected(String slotId) =>
      _biometricSlots.contains(slotId);

  @override
  Future<void> writeSecret(
    String slotId,
    CredentialSecretPayload payload, {
    bool requireBiometric = false,
  }) async {
    _secrets[slotId] = payload;
    if (requireBiometric) {
      _biometricSlots.add(slotId);
    } else {
      _biometricSlots.remove(slotId);
    }
  }

  @override
  Future<CredentialSecretPayload?> readSecret(
    String slotId, {
    String? biometricPromptTitle,
  }) async {
    if (_biometricSlots.contains(slotId) && simulateBiometricFailure) {
      throw PlatformException(
        code: 'biometric_cancelled',
        message: 'Biometric authentication cancelled',
      );
    }
    final stored = _secrets[slotId];
    if (stored == null) return null;
    return CredentialSecretPayload(
      privateKeyPem: stored.privateKeyPem,
      passphrase: stored.passphrase,
      certificateOpenssh: stored.certificateOpenssh,
      password: stored.password,
      requireBiometric: _biometricSlots.contains(slotId),
    );
  }

  @override
  Future<void> deleteSecret(String slotId) async {
    _secrets.remove(slotId);
    _biometricSlots.remove(slotId);
  }

  @override
  Future<bool> hasSecret(String slotId) async => _secrets.containsKey(slotId);

  @override
  Future<List<String>> listSlotIds() async =>
      _secrets.keys.toList(growable: false)..sort();

  @override
  Future<bool> isBiometricAvailable() async => biometricAvailable;
}

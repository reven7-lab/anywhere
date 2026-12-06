import 'dart:io';

import 'package:flutter/services.dart';

/// Fallback app version used when the host platform does not expose package metadata.
const String kFallbackAppVersion = '1.2.10';

/// Platform-agnostic bridge for resolving local database storage path and installed app version.
abstract class AppEnvironmentBridge {
  Future<String> getDatabasePath();

  Future<String> getAppVersion();
}

/// Production `AppEnvironmentBridge` backed by the `dev.anywhere/app_paths` channel.
class MethodChannelAppEnvironmentBridge implements AppEnvironmentBridge {
  MethodChannelAppEnvironmentBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.anywhere/app_paths';

  final MethodChannel _channel;
  String? _cachedVersion;

  @override
  Future<String> getDatabasePath() async {
    try {
      final filesDir = await _channel.invokeMethod<String>('getFilesDir');
      if (filesDir != null && filesDir.isNotEmpty) {
        return '$filesDir/anywhere.db';
      }
    } on MissingPluginException {
      // Non-Android / host test environment falls back to system temp directory.
    } on PlatformException {
      // Fall back safely when platform channel is unavailable.
    }
    return '${Directory.systemTemp.path}/anywhere.db';
  }

  @override
  Future<String> getAppVersion() async {
    final cached = _cachedVersion;
    if (cached != null) return cached;
    try {
      final version = await _channel.invokeMethod<String>('getAppVersion');
      if (version != null && version.trim().isNotEmpty) {
        _cachedVersion = version.trim();
        return _cachedVersion!;
      }
    } on MissingPluginException {
      // Non-Android / host test environment falls back to compile-time version.
    } on PlatformException {
      // Fall back safely when platform channel is unavailable.
    }
    return kFallbackAppVersion;
  }
}

/// Deterministic test double for `AppEnvironmentBridge`.
class FakeAppEnvironmentBridge implements AppEnvironmentBridge {
  FakeAppEnvironmentBridge({
    this.databasePath = ':memory:',
    this.appVersion = kFallbackAppVersion,
  });

  String databasePath;
  String appVersion;

  @override
  Future<String> getDatabasePath() async => databasePath;

  @override
  Future<String> getAppVersion() async => appVersion;
}

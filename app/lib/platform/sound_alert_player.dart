import 'package:flutter/services.dart';

/// Distinct subtle alert tones matching human attention transitions.
enum AlertToneKind {
  blocked,
  done,
}

/// Platform-agnostic tactile sound alert player respecting system mute, DND, and user preferences.
abstract class SoundAlertPlayer {
  Future<bool> playAlert(
    AlertToneKind kind, {
    bool muted = false,
    bool preview = false,
  });

  Future<bool> isSystemMuted();
}

/// Production `SoundAlertPlayer` delegating to native audio playback with ringer/DND checks.
class MethodChannelSoundAlertPlayer implements SoundAlertPlayer {
  MethodChannelSoundAlertPlayer({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'dev.anywhere/sound_alert';

  final MethodChannel _channel;

  @override
  Future<bool> playAlert(
    AlertToneKind kind, {
    bool muted = false,
    bool preview = false,
  }) async {
    if (muted && !preview) return false;
    final played = await _channel.invokeMethod<bool>(
      'playAlert',
      <String, Object?>{
        'kind': kind.name,
        'muted': muted,
        'preview': preview,
      },
    );
    return played ?? false;
  }

  @override
  Future<bool> isSystemMuted() async {
    final muted = await _channel.invokeMethod<bool>('isSystemMuted');
    return muted ?? false;
  }
}

/// Deterministic test double recording played alert tones.
class FakeSoundAlertPlayer implements SoundAlertPlayer {
  bool systemMuted = false;
  final List<AlertToneKind> playedTones = <AlertToneKind>[];

  @override
  Future<bool> playAlert(
    AlertToneKind kind, {
    bool muted = false,
    bool preview = false,
  }) async {
    if (!preview && (muted || systemMuted)) {
      return false;
    }
    playedTones.add(kind);
    return true;
  }

  @override
  Future<bool> isSystemMuted() async => systemMuted;
}

import 'dart:async';

import 'package:flutter/services.dart';

import 'network_monitor.dart';

/// Dictation engine preference passed to the native recognizer.
enum SpeechDictationMode {
  system,
  offline,
}

/// Live recognizer status emitted to the Compose voice sheet.
enum SpeechDictationState {
  idle,
  listening,
  processing,
  error,
  permissionDenied,
}

/// Status of an optional on-device offline speech pack.
enum OfflineModelStatus {
  notInstalled,
  downloading,
  ready,
  blockedNeedsWifi,
}

/// Event streamed by `SpeechDictationBridge` carrying live transcripts and waveform dB levels.
class SpeechDictationEvent {
  const SpeechDictationEvent({
    required this.state,
    this.partialText = '',
    this.finalText = '',
    this.rmsDb = 0.0,
    this.errorMessage,
  });

  final SpeechDictationState state;
  final String partialText;
  final String finalText;
  final double rmsDb;
  final String? errorMessage;

  static SpeechDictationEvent fromMap(Map<Object?, Object?> raw) {
    final stateName = (raw['state'] as String?) ?? 'idle';
    final state = SpeechDictationState.values.firstWhere(
      (s) => s.name == stateName,
      orElse: () => SpeechDictationState.idle,
    );
    return SpeechDictationEvent(
      state: state,
      partialText: (raw['partialText'] as String?) ?? '',
      finalText: (raw['finalText'] as String?) ?? '',
      rmsDb: ((raw['rmsDb'] as num?) ?? 0.0).toDouble(),
      errorMessage: raw['errorMessage'] as String?,
    );
  }
}

/// Shared connectivity policy gating offline speech model downloads.
Future<bool> isOfflineSpeechDownloadAllowed({
  required bool wifiOnly,
  required NetworkMonitor networkMonitor,
}) async {
  final status = await networkMonitor.refresh();
  return status.online && (!wifiOnly || status.isWifi);
}

/// Platform-agnostic speech dictation bridge supporting live partial results, RMS waveform
/// levels, runtime microphone permissions, and Wi-Fi-guarded offline model preparation.
abstract class SpeechDictationBridge {
  Stream<SpeechDictationEvent> get events;

  Future<bool> hasMicrophonePermission();

  Future<bool> requestMicrophonePermission();

  Future<bool> isRecognitionAvailable();

  Future<void> startListening({
    SpeechDictationMode mode = SpeechDictationMode.system,
    String? localeId,
  });

  Future<void> stopListening();

  Future<void> cancelListening();

  Future<OfflineModelStatus> getOfflineModelStatus();

  Future<OfflineModelStatus> prepareOfflineModel({
    required bool wifiOnly,
    required NetworkMonitor networkMonitor,
    String? localeId,
  });

  Future<void> dispose();
}

/// Production `SpeechDictationBridge` backed by Android `SpeechRecognizer`.
class MethodChannelSpeechDictationBridge implements SpeechDictationBridge {
  MethodChannelSpeechDictationBridge({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName) {
    _eventSub = _eventChannel.receiveBroadcastStream().listen(
      (dynamic raw) {
        if (raw is Map<Object?, Object?> && !_controller.isClosed) {
          _controller.add(SpeechDictationEvent.fromMap(raw));
        }
      },
      onError: (_) {},
    );
  }

  static const String methodChannelName = 'dev.anywhere/speech_dictation';
  static const String eventChannelName = 'dev.anywhere/speech_dictation_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final StreamController<SpeechDictationEvent> _controller =
      StreamController<SpeechDictationEvent>.broadcast();
  StreamSubscription<dynamic>? _eventSub;

  @override
  Stream<SpeechDictationEvent> get events => _controller.stream;

  @override
  Future<bool> hasMicrophonePermission() async {
    return (await _methodChannel.invokeMethod<bool>('hasMicrophonePermission')) ??
        false;
  }

  @override
  Future<bool> requestMicrophonePermission() async {
    return (await _methodChannel
            .invokeMethod<bool>('requestMicrophonePermission')) ??
        false;
  }

  @override
  Future<bool> isRecognitionAvailable() async {
    return (await _methodChannel.invokeMethod<bool>('isRecognitionAvailable')) ??
        false;
  }

  @override
  Future<void> startListening({
    SpeechDictationMode mode = SpeechDictationMode.system,
    String? localeId,
  }) async {
    await _methodChannel.invokeMethod<void>('startListening', <String, Object?>{
      'mode': mode.name,
      'localeId': localeId,
    });
  }

  @override
  Future<void> stopListening() async {
    await _methodChannel.invokeMethod<void>('stopListening');
  }

  @override
  Future<void> cancelListening() async {
    await _methodChannel.invokeMethod<void>('cancelListening');
  }

  @override
  Future<OfflineModelStatus> getOfflineModelStatus() async {
    final name =
        await _methodChannel.invokeMethod<String>('getOfflineModelStatus');
    return _parseModelStatus(name);
  }

  @override
  Future<OfflineModelStatus> prepareOfflineModel({
    required bool wifiOnly,
    required NetworkMonitor networkMonitor,
    String? localeId,
  }) async {
    final allowed = await isOfflineSpeechDownloadAllowed(
      wifiOnly: wifiOnly,
      networkMonitor: networkMonitor,
    );
    if (!allowed) {
      return OfflineModelStatus.blockedNeedsWifi;
    }
    final name = await _methodChannel.invokeMethod<String>(
      'prepareOfflineModel',
      <String, Object?>{'localeId': localeId},
    );
    return _parseModelStatus(name);
  }

  OfflineModelStatus _parseModelStatus(String? name) {
    return OfflineModelStatus.values.firstWhere(
      (s) => s.name == name,
      orElse: () => OfflineModelStatus.notInstalled,
    );
  }

  @override
  Future<void> dispose() async {
    await _eventSub?.cancel();
    await _controller.close();
  }
}

/// Deterministic test double for `SpeechDictationBridge`.
class FakeSpeechDictationBridge implements SpeechDictationBridge {
  final StreamController<SpeechDictationEvent> _controller =
      StreamController<SpeechDictationEvent>.broadcast();
  bool microphonePermission = true;
  bool recognitionAvailable = true;
  OfflineModelStatus offlineModelStatus = OfflineModelStatus.notInstalled;
  SpeechDictationMode? lastMode;
  bool listening = false;

  @override
  Stream<SpeechDictationEvent> get events => _controller.stream;

  void emitEvent(SpeechDictationEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  @override
  Future<bool> hasMicrophonePermission() async => microphonePermission;

  @override
  Future<bool> requestMicrophonePermission() async => microphonePermission;

  @override
  Future<bool> isRecognitionAvailable() async => recognitionAvailable;

  @override
  Future<void> startListening({
    SpeechDictationMode mode = SpeechDictationMode.system,
    String? localeId,
  }) async {
    lastMode = mode;
    if (!microphonePermission) {
      emitEvent(
        const SpeechDictationEvent(
          state: SpeechDictationState.permissionDenied,
          errorMessage: 'Microphone permission denied',
        ),
      );
      return;
    }
    listening = true;
    emitEvent(
      const SpeechDictationEvent(
        state: SpeechDictationState.listening,
        rmsDb: 12.0,
      ),
    );
  }

  @override
  Future<void> stopListening() async {
    listening = false;
    emitEvent(const SpeechDictationEvent(state: SpeechDictationState.idle));
  }

  @override
  Future<void> cancelListening() async {
    listening = false;
    emitEvent(const SpeechDictationEvent(state: SpeechDictationState.idle));
  }

  @override
  Future<OfflineModelStatus> getOfflineModelStatus() async =>
      offlineModelStatus;

  @override
  Future<OfflineModelStatus> prepareOfflineModel({
    required bool wifiOnly,
    required NetworkMonitor networkMonitor,
    String? localeId,
  }) async {
    final allowed = await isOfflineSpeechDownloadAllowed(
      wifiOnly: wifiOnly,
      networkMonitor: networkMonitor,
    );
    if (!allowed) {
      return OfflineModelStatus.blockedNeedsWifi;
    }
    offlineModelStatus = OfflineModelStatus.ready;
    return offlineModelStatus;
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

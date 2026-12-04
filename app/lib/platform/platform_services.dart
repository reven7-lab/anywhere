import 'app_environment_bridge.dart';
import 'app_lifecycle_bridge.dart';
import 'credential_vault.dart';
import 'media_clipboard_bridge.dart';
import 'native_terminal_input.dart';
import 'network_monitor.dart';
import 'sound_alert_player.dart';
import 'speech_dictation_bridge.dart';

export 'app_environment_bridge.dart';
export 'app_lifecycle_bridge.dart';
export 'credential_vault.dart';
export 'media_clipboard_bridge.dart';
export 'native_terminal_input.dart';
export 'network_monitor.dart';
export 'sound_alert_player.dart';
export 'speech_dictation_bridge.dart';

/// Aggregate bundle of thin platform abstractions injected into `AnywhereController`.
class PlatformServices {
  PlatformServices({
    required this.credentialVault,
    required this.lifecycleBridge,
    required this.networkMonitor,
    required this.mediaAndClipboard,
    required this.soundAlertPlayer,
    required this.terminalInputDelegate,
    required this.speechDictation,
    AppEnvironmentBridge? appEnvironment,
  }) : appEnvironment = appEnvironment ?? FakeAppEnvironmentBridge();

  factory PlatformServices.live({
    TerminalInputBackend terminalInputBackend = TerminalInputBackend.flutter,
  }) {
    return PlatformServices(
      credentialVault: MethodChannelCredentialVault(),
      lifecycleBridge: AppLifecycleBridge(),
      networkMonitor: MethodChannelNetworkMonitor(),
      mediaAndClipboard: MethodChannelMediaAndClipboardBridge(),
      soundAlertPlayer: MethodChannelSoundAlertPlayer(),
      terminalInputDelegate:
          terminalInputBackend == TerminalInputBackend.androidPlatformView
              ? AndroidPlatformTerminalInputDelegate()
              : FlutterTerminalInputDelegate(),
      speechDictation: MethodChannelSpeechDictationBridge(),
      appEnvironment: MethodChannelAppEnvironmentBridge(),
    );
  }

  factory PlatformServices.fake({
    Duration graceDuration = const Duration(seconds: 15),
    NetworkStatus initialNetwork = NetworkStatus.wifi,
    String appVersion = kFallbackAppVersion,
  }) {
    return PlatformServices(
      credentialVault: InMemoryCredentialVault(),
      lifecycleBridge: AppLifecycleBridge(
        graceDuration: graceDuration,
        attachObserver: false,
      ),
      networkMonitor: FakeNetworkMonitor(initial: initialNetwork),
      mediaAndClipboard: FakeMediaAndClipboardBridge(),
      soundAlertPlayer: FakeSoundAlertPlayer(),
      terminalInputDelegate: FlutterTerminalInputDelegate(),
      speechDictation: FakeSpeechDictationBridge(),
      appEnvironment: FakeAppEnvironmentBridge(appVersion: appVersion),
    );
  }

  final CredentialVault credentialVault;
  final AppLifecycleBridge lifecycleBridge;
  final NetworkMonitor networkMonitor;
  final MediaAndClipboardBridge mediaAndClipboard;
  final SoundAlertPlayer soundAlertPlayer;
  final NativeTerminalInputDelegate terminalInputDelegate;
  final SpeechDictationBridge speechDictation;
  final AppEnvironmentBridge appEnvironment;
  bool _disposed = false;

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    lifecycleBridge.dispose();
    await networkMonitor.dispose();
    await terminalInputDelegate.dispose();
    await speechDictation.dispose();
  }
}

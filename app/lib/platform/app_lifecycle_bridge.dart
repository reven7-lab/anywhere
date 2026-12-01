import 'dart:async';

import 'package:flutter/widgets.dart';

/// Application foreground/background lifecycle phase forwarded to Rust Core.
enum AppLifecyclePhase {
  foregroundActive,
  backgroundGrace,
  suspended,
}

/// Observes Flutter lifecycle transitions and enforces the 15-second background grace window
/// before transitioning to `suspended`.
class AppLifecycleBridge with WidgetsBindingObserver {
  AppLifecycleBridge({
    this.graceDuration = const Duration(seconds: 15),
    bool attachObserver = true,
  }) : attachObserverFlag = attachObserver {
    if (attachObserverFlag) {
      WidgetsBinding.instance.addObserver(this);
    }
  }

  final Duration graceDuration;
  final bool attachObserverFlag;
  final StreamController<AppLifecyclePhase> _controller =
      StreamController<AppLifecyclePhase>.broadcast();

  AppLifecyclePhase _current = AppLifecyclePhase.foregroundActive;
  Timer? _graceTimer;
  bool _disposed = false;

  AppLifecyclePhase get current => _current;

  Stream<AppLifecyclePhase> get stream => _controller.stream;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    handleAppLifecycleState(state);
  }

  /// Processes a Flutter `AppLifecycleState` transition deterministically.
  void handleAppLifecycleState(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.resumed:
        _graceTimer?.cancel();
        _graceTimer = null;
        _emit(AppLifecyclePhase.foregroundActive);
      case AppLifecycleState.inactive:
        // Brief system sheets or biometric prompts mark inactive without backgrounding.
        break;
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (_current == AppLifecyclePhase.foregroundActive) {
          _emit(AppLifecyclePhase.backgroundGrace);
          _graceTimer?.cancel();
          _graceTimer = Timer(graceDuration, () {
            if (!_disposed && _current == AppLifecyclePhase.backgroundGrace) {
              _emit(AppLifecyclePhase.suspended);
            }
          });
        }
      case AppLifecycleState.detached:
        _graceTimer?.cancel();
        _graceTimer = null;
        _emit(AppLifecyclePhase.suspended);
    }
  }

  void _emit(AppLifecyclePhase phase) {
    if (_current == phase) return;
    _current = phase;
    if (!_controller.isClosed) {
      _controller.add(phase);
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _graceTimer?.cancel();
    _graceTimer = null;
    if (attachObserverFlag) {
      WidgetsBinding.instance.removeObserver(this);
    }
    _controller.close();
  }
}

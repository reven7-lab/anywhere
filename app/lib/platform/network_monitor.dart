import 'dart:async';

import 'package:flutter/services.dart';

/// Current device network connectivity and transport classification.
class NetworkStatus {
  const NetworkStatus({
    required this.online,
    required this.isWifi,
    required this.isMetered,
    this.transport = 'unknown',
  });

  static const NetworkStatus offline = NetworkStatus(
    online: false,
    isWifi: false,
    isMetered: true,
    transport: 'none',
  );

  static const NetworkStatus wifi = NetworkStatus(
    online: true,
    isWifi: true,
    isMetered: false,
    transport: 'wifi',
  );

  static const NetworkStatus cellular = NetworkStatus(
    online: true,
    isWifi: false,
    isMetered: true,
    transport: 'cellular',
  );

  final bool online;
  final bool isWifi;
  final bool isMetered;
  final String transport;

  static NetworkStatus fromMap(Map<Object?, Object?>? map) {
    if (map == null) return NetworkStatus.offline;
    return NetworkStatus(
      online: (map['online'] as bool?) ?? false,
      isWifi: (map['isWifi'] as bool?) ?? false,
      isMetered: (map['isMetered'] as bool?) ?? true,
      transport: (map['transport'] as String?) ?? 'unknown',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NetworkStatus &&
          online == other.online &&
          isWifi == other.isWifi &&
          isMetered == other.isMetered &&
          transport == other.transport;

  @override
  int get hashCode => Object.hash(online, isWifi, isMetered, transport);

  @override
  String toString() =>
      'NetworkStatus(online: $online, isWifi: $isWifi, isMetered: $isMetered, transport: $transport)';
}

/// Platform-agnostic connectivity monitor streaming network changes.
abstract class NetworkMonitor {
  NetworkStatus get current;

  Stream<NetworkStatus> get stream;

  Future<NetworkStatus> refresh();

  Future<void> dispose();
}

/// Production `NetworkMonitor` backed by native `ConnectivityManager.NetworkCallback`.
class MethodChannelNetworkMonitor implements NetworkMonitor {
  MethodChannelNetworkMonitor({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName) {
    _eventSub = _eventChannel.receiveBroadcastStream().listen(
      (dynamic raw) {
        if (raw is Map<Object?, Object?>) {
          _update(NetworkStatus.fromMap(raw));
        }
      },
      onError: (_) {},
    );
  }

  static const String methodChannelName = 'dev.anywhere/network_monitor';
  static const String eventChannelName = 'dev.anywhere/network_monitor_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  final StreamController<NetworkStatus> _controller =
      StreamController<NetworkStatus>.broadcast();
  StreamSubscription<dynamic>? _eventSub;
  NetworkStatus _current = NetworkStatus.wifi;

  @override
  NetworkStatus get current => _current;

  @override
  Stream<NetworkStatus> get stream => _controller.stream;

  @override
  Future<NetworkStatus> refresh() async {
    final map = await _methodChannel
        .invokeMapMethod<Object?, Object?>('getStatus');
    final next = NetworkStatus.fromMap(map);
    _update(next);
    return next;
  }

  void _update(NetworkStatus next) {
    if (_current == next) return;
    _current = next;
    if (!_controller.isClosed) {
      _controller.add(next);
    }
  }

  @override
  Future<void> dispose() async {
    await _eventSub?.cancel();
    await _controller.close();
  }
}

/// Deterministic `NetworkMonitor` test double.
class FakeNetworkMonitor implements NetworkMonitor {
  FakeNetworkMonitor({NetworkStatus initial = NetworkStatus.wifi})
      : _current = initial;

  final StreamController<NetworkStatus> _controller =
      StreamController<NetworkStatus>.broadcast();
  NetworkStatus _current;

  @override
  NetworkStatus get current => _current;

  @override
  Stream<NetworkStatus> get stream => _controller.stream;

  void emit(NetworkStatus status) {
    _current = status;
    if (!_controller.isClosed) {
      _controller.add(status);
    }
  }

  @override
  Future<NetworkStatus> refresh() async => _current;

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

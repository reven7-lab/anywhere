import 'dart:async';

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/shell/anywhere_shell.dart';
import 'package:anywhere/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_anywhere_client.dart';

class _LifecycleSpyClient extends FakeAnywhereClient {
  _LifecycleSpyClient() : super(startWithDemoData: false);

  final List<String> initDbPaths = <String>[];
  int failInitCount = 0;
  int shutdownCalls = 0;
  Completer<void>? holdNextInit;

  @override
  Future<FfiAppSnapshot> initCore({required String dbPath}) async {
    initDbPaths.add(dbPath);
    final gate = holdNextInit;
    if (gate != null) {
      holdNextInit = null;
      await gate.future;
    }
    if (failInitCount > 0) {
      failInitCount--;
      throw StateError('database locked');
    }
    return super.initCore(dbPath: dbPath);
  }

  @override
  Future<void> shutdownCore() async {
    shutdownCalls++;
    return super.shutdownCore();
  }
}

class _TrackingPlatformServices extends PlatformServices {
  _TrackingPlatformServices({String dbPath = '/mock/anywhere.db'})
      : super(
          credentialVault: InMemoryCredentialVault(),
          lifecycleBridge: AppLifecycleBridge(attachObserver: false),
          networkMonitor: FakeNetworkMonitor(),
          mediaAndClipboard: FakeMediaAndClipboardBridge(),
          soundAlertPlayer: FakeSoundAlertPlayer(),
          terminalInputDelegate: FlutterTerminalInputDelegate(),
          speechDictation: FakeSpeechDictationBridge(),
          appEnvironment: FakeAppEnvironmentBridge(databasePath: dbPath),
        );

  int disposeCalls = 0;

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await super.dispose();
  }
}

void main() {
  testWidgets(
    'AnywhereApp bootstraps via factories and AppEnvironmentBridge, recovers from init error on retry, and disposes owned resources',
    (WidgetTester tester) async {
      final client = _LifecycleSpyClient()
        ..holdNextInit = Completer<void>()
        ..failInitCount = 1;
      final platform = _TrackingPlatformServices(dbPath: '/vault/custom.db');
      final initGate = client.holdNextInit!;

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await tester.pumpWidget(
        AnywhereApp(
          clientFactory: () => client,
          platformFactory: () => platform,
        ),
      );
      await tester.pump();

      // While initCore is pending, loading screen is shown.
      expect(find.text('anywhere'), findsOneWidget);
      expect(find.byType(AnywhereShell), findsNothing);

      // First initCore attempt fails -> error screen with Retry button appears.
      initGate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('database locked'), findsOneWidget);
      expect(find.byType(FilledButton), findsOneWidget);
      expect(client.initDbPaths, <String>['/vault/custom.db']);

      // Tapping Retry re-runs bootstrap and transitions into AnywhereShell.
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(client.initDbPaths, <String>['/vault/custom.db', '/vault/custom.db']);
      expect(find.byType(AnywhereShell), findsOneWidget);

      // Unmounting AnywhereApp shuts down owned core and disposes owned platform.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(client.shutdownCalls, 1);
      expect(platform.disposeCalls, 1);

      await client.dispose();
    },
  );

  testWidgets(
    'AnywhereApp does not shut down or dispose an externally injected controller',
    (WidgetTester tester) async {
      final client = _LifecycleSpyClient();
      final platform = _TrackingPlatformServices();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

      await tester.pumpWidget(AnywhereApp(controller: controller));
      await tester.pumpAndSettle();
      expect(find.byType(AnywhereShell), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(client.shutdownCalls, 0);
      expect(platform.disposeCalls, 0);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );
}

import 'package:anywhere/platform/platform_services.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppLifecycleBridge', () {
    test('enters backgroundGrace on pause and suspends after 15s grace timer',
        () async {
      final bridge = AppLifecycleBridge(
        graceDuration: const Duration(milliseconds: 60),
        attachObserver: false,
      );
      final phases = <AppLifecyclePhase>[];
      final sub = bridge.stream.listen(phases.add);

      expect(bridge.current, AppLifecyclePhase.foregroundActive);
      bridge.handleAppLifecycleState(AppLifecycleState.paused);
      expect(bridge.current, AppLifecyclePhase.backgroundGrace);

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(bridge.current, AppLifecyclePhase.suspended);
      expect(phases, <AppLifecyclePhase>[
        AppLifecyclePhase.backgroundGrace,
        AppLifecyclePhase.suspended,
      ]);

      await sub.cancel();
      bridge.dispose();
    });

    test('cancels grace timer and returns to foregroundActive if resumed early',
        () async {
      final bridge = AppLifecycleBridge(
        graceDuration: const Duration(milliseconds: 80),
        attachObserver: false,
      );
      final phases = <AppLifecyclePhase>[];
      final sub = bridge.stream.listen(phases.add);

      bridge.handleAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 25));
      bridge.handleAppLifecycleState(AppLifecycleState.resumed);
      await Future<void>.delayed(const Duration(milliseconds: 90));

      expect(bridge.current, AppLifecyclePhase.foregroundActive);
      expect(phases, <AppLifecyclePhase>[
        AppLifecyclePhase.backgroundGrace,
        AppLifecyclePhase.foregroundActive,
      ]);

      await sub.cancel();
      bridge.dispose();
    });
  });

  group('CredentialVault', () {
    test('InMemoryCredentialVault stores, reads, deletes, and enforces biometric flag',
        () async {
      final vault = InMemoryCredentialVault();
      const payload = CredentialSecretPayload(
        privateKeyPem: '-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----',
        passphrase: 'secret',
        certificateOpenssh: 'ssh-ed25519-cert-v01@openssh.com AAAA...',
        requireBiometric: true,
      );

      // toString must never expose raw key or passphrase.
      expect(payload.toString(), isNot(contains('secret')));
      expect(payload.toString(), isNot(contains('OPENSSH PRIVATE KEY')));

      await vault.writeSecret('slot-a', payload);
      expect(await vault.hasSecret('slot-a'), isTrue);
      expect(await vault.listSlotIds(), <String>['slot-a']);

      final read = await vault.readSecret('slot-a');
      expect(read?.privateKeyPem, payload.privateKeyPem);
      expect(read?.passphrase, 'secret');

      vault.simulateBiometricFailure = true;
      await expectLater(
        () => vault.readSecret('slot-a'),
        throwsA(isA<PlatformException>()),
      );

      await vault.deleteSecret('slot-a');
      expect(await vault.hasSecret('slot-a'), isFalse);
    });

    test('MethodChannelCredentialVault encodes and decodes method channel payloads',
        () async {
      const channel = MethodChannel(MethodChannelCredentialVault.channelName);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'readSecret':
            return <String, Object?>{
              'privateKeyPem': 'PEM_DATA',
              'passphrase': null,
              'certificateOpenssh': 'CERT_DATA',
            };
          case 'hasSecret':
            return true;
          case 'listSlotIds':
            return <String>['slot-1'];
          case 'isBiometricAvailable':
            return true;
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final vault = MethodChannelCredentialVault(channel: channel);
      await vault.writeSecret(
        'slot-1',
        const CredentialSecretPayload(
          privateKeyPem: 'PEM_DATA',
          requireBiometric: true,
        ),
      );
      final loaded = await vault.readSecret('slot-1', biometricPromptTitle: 'Unlock');
      expect(loaded?.privateKeyPem, 'PEM_DATA');
      expect(loaded?.certificateOpenssh, 'CERT_DATA');
      expect(await vault.hasSecret('slot-1'), isTrue);
      expect(await vault.listSlotIds(), <String>['slot-1']);
      expect(await vault.isBiometricAvailable(), isTrue);
      await vault.deleteSecret('slot-1');

      expect(calls.first.method, 'writeSecret');
      expect((calls.first.arguments as Map)['requireBiometric'], isTrue);
    });
  });

  group('NetworkMonitor', () {
    test('MethodChannelNetworkMonitor refreshes status via channel codec', () async {
      const methodChannel = MethodChannel(MethodChannelNetworkMonitor.methodChannelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (call) async {
        if (call.method == 'getStatus') {
          return <String, Object?>{
            'online': true,
            'isWifi': false,
            'isMetered': true,
            'transport': 'cellular',
          };
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(methodChannel, null);
      });

      final monitor = MethodChannelNetworkMonitor(methodChannel: methodChannel);
      final status = await monitor.refresh();
      expect(status.online, isTrue);
      expect(status.isWifi, isFalse);
      expect(status.isMetered, isTrue);
      expect(status.transport, 'cellular');
      await monitor.dispose();
    });
  });

  group('MediaAndClipboardBridge', () {
    test('handles document pick, photo pick, and sensitive clipboard write over channel',
        () async {
      const channel = MethodChannel(MethodChannelMediaAndClipboardBridge.channelName);
      final recorded = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        recorded.add(call);
        switch (call.method) {
          case 'pickDocument':
            return <String, Object?>{
              'filename': 'id_ed25519',
              'bytes': Uint8List.fromList(<int>[1, 2, 3]),
              'mimeType': 'application/octet-stream',
            };
          case 'pickImage':
            return <String, Object?>{
              'filename': 'photo.jpg',
              'bytes': Uint8List.fromList(<int>[0xFF, 0xD8]),
              'mimeType': 'image/jpeg',
            };
          case 'readClipboardText':
            return 'clipboard-value';
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelMediaAndClipboardBridge(channel: channel);
      final doc = await bridge.pickDocument();
      expect(doc?.filename, 'id_ed25519');
      expect(doc?.bytes, Uint8List.fromList(<int>[1, 2, 3]));

      final img = await bridge.pickImage(source: ImagePickSource.camera);
      expect(img?.filename, 'photo.jpg');
      expect(img?.mimeType, 'image/jpeg');

      await bridge.writeClipboardText('secret-token', sensitive: true);
      expect(await bridge.readClipboardText(), 'clipboard-value');

      final writeCall = recorded.firstWhere((c) => c.method == 'writeClipboardText');
      expect((writeCall.arguments as Map)['sensitive'], isTrue);
    });
  });

  group('SoundAlertPlayer', () {
    test('suppresses playback when user muted unless preview=true', () async {
      const channel = MethodChannel(MethodChannelSoundAlertPlayer.channelName);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'isSystemMuted') return false;
        if (call.method == 'playAlert') return true;
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final player = MethodChannelSoundAlertPlayer(channel: channel);
      expect(await player.playAlert(AlertToneKind.blocked, muted: true), isFalse);
      expect(calls, isEmpty);

      expect(
        await player.playAlert(AlertToneKind.done, muted: true, preview: true),
        isTrue,
      );
      expect(calls.length, 1);
      expect((calls.single.arguments as Map)['kind'], 'done');
      expect(await player.isSystemMuted(), isFalse);
    });
  });

  group('NativeTerminalInputDelegate', () {
    test('FlutterTerminalInputDelegate emits composing, commit, delete, and enter events',
        () async {
      final delegate = FlutterTerminalInputDelegate();
      final events = <TerminalInputEvent>[];
      final sub = delegate.events.listen(events.add);

      // Composing IME input emits composingText without committing yet.
      delegate.updateEditingValue(
        const TextEditingValue(
          text: '\u200Bni',
          composing: TextRange(start: 1, end: 3),
        ),
      );
      // Final committed CJK text emits commitText.
      delegate.updateEditingValue(
        const TextEditingValue(text: '\u200B你好'),
      );
      // Deleting the sentinel triggers deleteBackward(1).
      delegate.updateEditingValue(const TextEditingValue(text: ''));
      // Enter action triggers keyEvent('enter').
      delegate.performAction(TextInputAction.newline);

      await Future<void>.delayed(Duration.zero);
      expect(events, <TerminalInputEvent>[
        const TerminalInputEvent.composingText('ni'),
        const TerminalInputEvent.commitText('你好'),
        const TerminalInputEvent.deleteBackward(1),
        const TerminalInputEvent.keyEvent(key: 'enter'),
      ]);

      await sub.cancel();
      await delegate.dispose();
    });

    test(
        'FlutterTerminalInputDelegate turns committed newlines, all IME actions, and hardware Enter into enter key events',
        () async {
      final delegate = FlutterTerminalInputDelegate();
      final events = <TerminalInputEvent>[];
      final sub = delegate.events.listen(events.add);

      // Bare newline or CR/CRLF committed via IME becomes keyEvent('enter').
      delegate.updateEditingValue(const TextEditingValue(text: '\u200B\n'));
      delegate.updateEditingValue(const TextEditingValue(text: '\u200B\r\n'));

      // Text + newline committed together splits into commitText then enter,
      // even if the IME leaves composing non-collapsed.
      delegate.updateEditingValue(
        const TextEditingValue(
          text: '\u200Bpwd\n',
          composing: TextRange(start: 1, end: 4),
        ),
      );

      // Android IMEs may send unspecified, none, go, next, or search for Enter.
      delegate.performAction(TextInputAction.unspecified);
      delegate.performAction(TextInputAction.none);
      delegate.performAction(TextInputAction.go);
      delegate.performAction(TextInputAction.next);
      delegate.performAction(TextInputAction.search);

      // Uncommitted text still sitting in composing is flushed before enter on performAction.
      delegate.updateEditingValue(
        const TextEditingValue(
          text: '\u200Bls',
          composing: TextRange(start: 1, end: 3),
        ),
      );
      delegate.performAction(TextInputAction.done);

      await Future<void>.delayed(Duration.zero);
      expect(events, <TerminalInputEvent>[
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.commitText('pwd'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.composingText('ls'),
        const TerminalInputEvent.commitText('ls'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
      ]);

      // Hardware Enter is captured while focused and not mid-composing, and ignored when unfocused.
      events.clear();
      await delegate.focus();
      final handled = delegate.handleHardwareKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
      );
      expect(handled, isTrue);

      // KeyUpEvent for Enter is consumed without emitting a second enter press.
      final handledUp = delegate.handleHardwareKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
      );
      expect(handledUp, isTrue);

      // Mid-composing hardware Enter lets the IME commit candidates instead.
      delegate.updateEditingValue(
        const TextEditingValue(
          text: '\u200Bni',
          composing: TextRange(start: 1, end: 3),
        ),
      );
      final handledWhileComposing = delegate.handleHardwareKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
      );
      expect(handledWhileComposing, isFalse);

      await delegate.unfocus();
      final handledUnfocused = delegate.handleHardwareKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.enter,
          logicalKey: LogicalKeyboardKey.enter,
          timeStamp: Duration.zero,
        ),
      );
      expect(handledUnfocused, isFalse);

      await Future<void>.delayed(Duration.zero);
      expect(events, <TerminalInputEvent>[
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.composingText('ni'),
      ]);

      await sub.cancel();
      await delegate.dispose();
    });

    test(
      'FlutterTerminalInputDelegate recovers backspace after voice cursor drift, sentinel-only composing, out-of-range composing, and KEYCODE_DEL',
      () async {
        final setEditingStates = <Map<Object?, Object?>>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.textInput, (call) async {
          if (call.method == 'TextInput.setEditingState' &&
              call.arguments is Map<Object?, Object?>) {
            setEditingStates.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.textInput, null);
        });

        final delegate = FlutterTerminalInputDelegate();
        final events = <TerminalInputEvent>[];
        final sub = delegate.events.listen(events.add);
        await delegate.focus();
        setEditingStates.clear();

        // 1. Voice cancel leaves sentinel with cursor moved before it (offset 0) -> must reset to offset 1.
        delegate.updateEditingValue(
          const TextEditingValue(
            text: '\u200B',
            selection: TextSelection.collapsed(offset: 0),
          ),
        );
        expect(
          delegate.currentTextEditingValue,
          const TextEditingValue(
            text: '\u200B',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );
        expect(setEditingStates, hasLength(1));

        // 2. Voice IME leaves composing span wrapping only the sentinel -> clears composing and resets sentinel.
        setEditingStates.clear();
        delegate.updateEditingValue(
          const TextEditingValue(
            text: '\u200B',
            selection: TextSelection.collapsed(offset: 1),
            composing: TextRange(start: 0, end: 1),
          ),
        );
        expect(delegate.currentTextEditingValue!.composing.isValid, isFalse);
        expect(setEditingStates, hasLength(1));

        // 3. Hardware / IME-dispatched Backspace (KEYCODE_DEL) works while focused and not composing.
        final handledDown = delegate.handleHardwareKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: LogicalKeyboardKey.backspace,
            timeStamp: Duration.zero,
          ),
        );
        final handledRepeat = delegate.handleHardwareKeyEvent(
          const KeyRepeatEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: LogicalKeyboardKey.backspace,
            timeStamp: Duration(milliseconds: 50),
          ),
        );
        final handledUp = delegate.handleHardwareKeyEvent(
          const KeyUpEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: LogicalKeyboardKey.backspace,
            timeStamp: Duration(milliseconds: 80),
          ),
        );
        expect(handledDown, isTrue);
        expect(handledRepeat, isTrue);
        expect(handledUp, isTrue);

        // 4. Out-of-range composing span from a buggy voice IME does not throw RangeError.
        delegate.updateEditingValue(
          const TextEditingValue(
            text: '\u200B你好',
            selection: TextSelection.collapsed(offset: 3),
            composing: TextRange(start: 1, end: 10),
          ),
        );
        // While real non-sentinel composing is active, Backspace stays with the IME.
        final handledMidComposing = delegate.handleHardwareKeyEvent(
          const KeyDownEvent(
            physicalKey: PhysicalKeyboardKey.backspace,
            logicalKey: LogicalKeyboardKey.backspace,
            timeStamp: Duration(milliseconds: 100),
          ),
        );
        expect(handledMidComposing, isFalse);

        // 5. Cancelling uncommitted voice text (no sentinel) directly to empty resets sentinel without deleting terminal output.
        delegate.updateEditingValue(
          const TextEditingValue(
            text: '语音草稿',
            selection: TextSelection.collapsed(offset: 4),
            composing: TextRange(start: 0, end: 4),
          ),
        );
        delegate.updateEditingValue(TextEditingValue.empty);
        expect(
          delegate.currentTextEditingValue,
          const TextEditingValue(
            text: '\u200B',
            selection: TextSelection.collapsed(offset: 1),
          ),
        );

        // Next backspace on the clean sentinel deletes normally.
        delegate.updateEditingValue(TextEditingValue.empty);

        await Future<void>.delayed(Duration.zero);
        expect(events, <TerminalInputEvent>[
          const TerminalInputEvent.deleteBackward(1),
          const TerminalInputEvent.deleteBackward(1),
          const TerminalInputEvent.composingText('你好'),
          const TerminalInputEvent.composingText('语音草稿'),
          const TerminalInputEvent.deleteBackward(1),
        ]);

        await sub.cancel();
        await delegate.dispose();
      },
    );

    test('AndroidPlatformTerminalInputDelegate relays native callbacks over MethodChannel',
        () async {
      const channel =
          MethodChannel(AndroidPlatformTerminalInputDelegate.channelName);
      final delegate = AndroidPlatformTerminalInputDelegate(channel: channel);
      final events = <TerminalInputEvent>[];
      final sub = delegate.events.listen(events.add);

      Future<void> dispatchFromNative(String method, Map<String, Object?> args) async {
        final data = const StandardMethodCodec()
            .encodeMethodCall(MethodCall(method, args));
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
          AndroidPlatformTerminalInputDelegate.channelName,
          data,
          (_) {},
        );
      }

      await dispatchFromNative('onComposingText', <String, Object?>{'text': 'zhong'});
      await dispatchFromNative('onCommitText', <String, Object?>{'text': '中文\n'});
      await dispatchFromNative('onDeleteBackward', <String, Object?>{'count': 2});
      await dispatchFromNative('onKeyEvent', <String, Object?>{
        'key': 'arrow_up',
        'modsBits': 2,
        'isDown': true,
      });

      await Future<void>.delayed(Duration.zero);
      expect(events, <TerminalInputEvent>[
        const TerminalInputEvent.composingText('zhong'),
        const TerminalInputEvent.commitText('中文'),
        const TerminalInputEvent.keyEvent(key: 'enter'),
        const TerminalInputEvent.deleteBackward(2),
        const TerminalInputEvent.keyEvent(key: 'arrow_up', modsBits: 2),
      ]);

      await sub.cancel();
      await delegate.dispose();
    });
  });

  group('SpeechDictationBridge', () {
    test('enforces Wi-Fi-only guard when preparing offline speech model', () async {
      final net = FakeNetworkMonitor(initial: NetworkStatus.cellular);
      final bridge = FakeSpeechDictationBridge();

      final blocked = await bridge.prepareOfflineModel(
        wifiOnly: true,
        networkMonitor: net,
      );
      expect(blocked, OfflineModelStatus.blockedNeedsWifi);

      net.emit(NetworkStatus.wifi);
      final ready = await bridge.prepareOfflineModel(
        wifiOnly: true,
        networkMonitor: net,
      );
      expect(ready, OfflineModelStatus.ready);

      await bridge.dispose();
      await net.dispose();
    });

    test('MethodChannelSpeechDictationBridge forwards permission and dictation commands',
        () async {
      const channel = MethodChannel(MethodChannelSpeechDictationBridge.methodChannelName);
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'hasMicrophonePermission':
            return true;
          case 'isRecognitionAvailable':
            return true;
          case 'prepareOfflineModel':
            return 'downloading';
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelSpeechDictationBridge(methodChannel: channel);
      final net = FakeNetworkMonitor(initial: NetworkStatus.wifi);

      expect(await bridge.hasMicrophonePermission(), isTrue);
      expect(await bridge.isRecognitionAvailable(), isTrue);
      await bridge.startListening(mode: SpeechDictationMode.offline, localeId: 'zh-CN');
      await bridge.stopListening();
      final status = await bridge.prepareOfflineModel(
        wifiOnly: true,
        networkMonitor: net,
        localeId: 'zh-CN',
      );
      expect(status, OfflineModelStatus.downloading);
      expect(
        calls.any((c) =>
            c.method == 'startListening' &&
            (c.arguments as Map)['mode'] == 'offline'),
        isTrue,
      );

      await bridge.dispose();
      await net.dispose();
    });

    test('MethodChannelSpeechDictationBridge shares Wi-Fi/offline guard and skips native call when blocked',
        () async {
      const channel = MethodChannel(MethodChannelSpeechDictationBridge.methodChannelName);
      var nativeCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        nativeCalls++;
        return 'downloading';
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelSpeechDictationBridge(methodChannel: channel);
      final net = FakeNetworkMonitor(initial: NetworkStatus.offline);
      expect(
        await bridge.prepareOfflineModel(wifiOnly: false, networkMonitor: net),
        OfflineModelStatus.blockedNeedsWifi,
      );
      expect(nativeCalls, 0);

      net.emit(NetworkStatus.cellular);
      expect(
        await bridge.prepareOfflineModel(wifiOnly: true, networkMonitor: net),
        OfflineModelStatus.blockedNeedsWifi,
      );
      expect(nativeCalls, 0);

      expect(
        await bridge.prepareOfflineModel(wifiOnly: false, networkMonitor: net),
        OfflineModelStatus.downloading,
      );
      expect(nativeCalls, 1);

      await bridge.dispose();
      await net.dispose();
    });
  });

  group('AppEnvironmentBridge', () {
    test('MethodChannelAppEnvironmentBridge resolves files dir and app version with safe fallback',
        () async {
      const channel = MethodChannel(MethodChannelAppEnvironmentBridge.channelName);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'getFilesDir':
            return '/data/user/0/dev.anywhere/files';
          case 'getAppVersion':
            return '9.8.7';
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final bridge = MethodChannelAppEnvironmentBridge(channel: channel);
      expect(
        await bridge.getDatabasePath(),
        '/data/user/0/dev.anywhere/files/anywhere.db',
      );
      expect(await bridge.getAppVersion(), '9.8.7');

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      final fallbackBridge = MethodChannelAppEnvironmentBridge(channel: channel);
      expect(await fallbackBridge.getAppVersion(), kFallbackAppVersion);
      expect(await fallbackBridge.getDatabasePath(), endsWith('/anywhere.db'));
    });

    test('FakeAppEnvironmentBridge returns configured version and database path', () async {
      final env = FakeAppEnvironmentBridge(
        databasePath: ':memory:',
        appVersion: '2.3.4',
      );
      expect(await env.getDatabasePath(), ':memory:');
      expect(await env.getAppVersion(), '2.3.4');
    });
  });
}

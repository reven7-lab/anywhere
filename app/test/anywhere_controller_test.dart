import 'dart:async';
import 'dart:typed_data';

import 'package:anywhere/core/anywhere_client.dart';
import 'support/fake_anywhere_client.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('frames that arrive between two redraws are all kept, so a partial update never blanks the screen', () async {
    final client = FakeAnywhereClient(startWithDemoData: false);
    final platform = PlatformServices.fake();
    final controller = AnywhereController(client: client, platform: platform);
    await controller.initialize(dbPath: ':memory:');
    String rowText(FfiDirtyRow r) => r.runs.map((x) => x.text).join();
    Map<int, String> screen() => <int, String>{
          for (final r in controller.activeFrameFor('m', 't9')!.delta.dirtyRows) r.y: rowText(r),
        };

    // A resize redraws every row, then the program repaints just its prompt.
    client.emitTerminalFrame(client.frameWithLines('m', 't9',
        dirty: FfiDirtyKind.full,
        lines: <int, String>{for (var y = 0; y < 19; y++) y: '${62 + y}', 19: r'$'}));
    client.emitTerminalFrame(client.frameWithLines('m', 't9',
        dirty: FfiDirtyKind.partial, lines: <int, String>{19: r'$ ls'}));
    await Future<void>.delayed(Duration.zero);

    expect(screen(), hasLength(20));
    expect(screen()[0], '62');
    expect(screen()[19], r'$ ls');

    // A different size starts over from what that frame carries.
    client.emitTerminalFrame(client.frameWithLines('m', 't9',
        dirty: FfiDirtyKind.partial, rows: 10, lines: <int, String>{9: 'x'}));
    await Future<void>.delayed(Duration.zero);
    expect(screen(), <int, String>{9: 'x'});

    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnywhereController & FakeAnywhereClient', () {
    test('initializes streams, demo mode, dual inbox projections, and commands',
        () async {
      final client = FakeAnywhereClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');
      expect(controller.isInitialized, isTrue);
      expect(controller.snapshot?.demoMode, isFalse);

      await controller.enableDemoMode();
      await Future<void>.delayed(Duration.zero);

      final snap = controller.snapshot!;
      expect(snap.demoMode, isTrue);
      expect(snap.spaces.length, 2);
      expect(snap.inboxPriority.needsYouCount, 1);
      expect(snap.inboxPriority.doneCount, 1);
      expect(snap.inboxBySpace.sortMode, FfiInboxSortMode.groupedBySpace);

      await client.togglePinned(
        qualifiedTerminal: '${FakeAnywhereClient.demoMachineId}/t1',
        pinned: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot!.inbox.pinned.length, 1);

      await client.setIdleCollapsed(collapsed: true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot!.idleCollapsed, isTrue);

      await controller.disableDemoMode();
      expect(controller.snapshot!.demoMode, isFalse);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('tracks terminal frames, Kitty RGBA8888 cache, eviction, and OSC 52 clipboard',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      final kittyFrame = FfiKittyImageFrame(
        imageId: 42,
        generation: BigInt.from(1),
        width: 2,
        height: 2,
        rgba: Uint8List.fromList(List<int>.filled(16, 255)),
      );
      final frameWithKittyAndOsc52 = FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.partial,
          cols: 120,
          rows: 36,
          defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
          defaultBg: const FfiRgb(r: 16, g: 16, b: 20),
          cursor: const FfiCursorState(
            visible: true,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.zero,
          totalLines: BigInt.from(36),
          isAltScreen: false,
          imagePlacementsGeneration: BigInt.from(1),
          imagePlacements: const <FfiImagePlacement>[],
          kittyFrames: <FfiKittyImageFrame>[kittyFrame],
          removedImageIds: Uint32List(0),
        ),
        clipboardWrites: const <FfiClipboardWriteEvent>[
          FfiClipboardWriteEvent(
            location: FfiClipboardLocation.standard,
            text: 'osc52-copied-secret',
            clear: false,
            programName: 'vim',
          ),
        ],
        notifications: const <FfiDesktopNotification>[],
        bellCount: BigInt.zero,
        streamClosed: false,
      );

      client.emitTerminalFrame(frameWithKittyAndOsc52);
      await Future<void>.delayed(Duration.zero);

      expect(
        controller.activeFrameFor(FakeAnywhereClient.demoMachineId, 't1'),
        isNotNull,
      );
      expect(
        controller
            .kittyFramesFor(FakeAnywhereClient.demoMachineId, 't1')[42]
            ?.width,
        2,
      );
      final fakeClip =
          platform.mediaAndClipboard as FakeMediaAndClipboardBridge;
      expect(fakeClip.clipboardText, 'osc52-copied-secret');
      expect(fakeClip.lastWriteWasSensitive, isTrue);

      // Evict image id 42 via removedImageIds.
      client.emitTerminalFrame(
        FfiTerminalFrame(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
          isThumbnail: false,
          delta: FfiTerminalFrameDelta(
            dirty: FfiDirtyKind.partial,
            cols: 120,
            rows: 36,
            defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
            defaultBg: const FfiRgb(r: 16, g: 16, b: 20),
            cursor: const FfiCursorState(
              visible: true,
              blinking: false,
              passwordInput: false,
              style: FfiCursorStyle.block,
              wideTail: false,
            ),
            dirtyRows: const <FfiDirtyRow>[],
            hyperlinks: const <String>[],
            selectionRanges: const <FfiSelectionRange>[],
            searchMatches: const <FfiSearchHighlight>[],
            scrollOffset: BigInt.zero,
            totalLines: BigInt.from(36),
            isAltScreen: false,
            imagePlacementsGeneration: BigInt.from(2),
            imagePlacements: const <FfiImagePlacement>[],
            kittyFrames: const <FfiKittyImageFrame>[],
            removedImageIds: Uint32List.fromList(<int>[42]),
          ),
          clipboardWrites: const <FfiClipboardWriteEvent>[],
          notifications: const <FfiDesktopNotification>[],
          bellCount: BigInt.zero,
          streamClosed: false,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.kittyFramesFor(FakeAnywhereClient.demoMachineId, 't1'),
        isEmpty,
      );

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('queues alerts, plays distinct sound tones, and resolves host-key/auth prompts',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      final alert = FfiAlertEvent(
        kind: FfiAlertKind.blocked,
        machineId: FakeAnywhereClient.demoMachineId,
        spaceId: '${FakeAnywhereClient.demoMachineId}/s-lumen',
        tabId: '${FakeAnywhereClient.demoMachineId}/tb-retry',
        terminalAddr: 't1',
        qualifiedTerminal: '${FakeAnywhereClient.demoMachineId}/t1',
        turn: BigInt.from(2),
        title: 'Approve edit',
        timestampMs: BigInt.from(5_000),
      );
      client.emitAlert(alert);
      await Future<void>.delayed(Duration.zero);

      expect(controller.pendingAlerts, hasLength(1));
      final sound = platform.soundAlertPlayer as FakeSoundAlertPlayer;
      expect(sound.playedTones, <AlertToneKind>[AlertToneKind.blocked]);

      controller.dismissAlert(alert);
      expect(controller.pendingAlerts, isEmpty);

      const hkPrompt = FfiHostKeyPrompt(
        requestId: 'hk-1',
        machineId: 'prod-1',
        hop: FfiHopKind.target,
        host: 'prod.example',
        port: 22,
        keyType: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:abc',
        publicKeyOpenssh: 'ssh-ed25519 AAAA...',
        failureReason: FfiHostKeyFailureReason.unknown,
        expectedFingerprints: <String>[],
      );
      client.emitHostKeyPrompt(hkPrompt);
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentHostKeyPrompt?.requestId, 'hk-1');

      await controller.resolveHostKeyPrompt(
        'hk-1',
        FfiHostKeyDecision.acceptAndTrust,
      );
      expect(controller.pendingHostKeyPrompts, isEmpty);
      expect(client.resolvedHostKeys['hk-1'], FfiHostKeyDecision.acceptAndTrust);

      const authPrompt = FfiAuthPrompt(
        requestId: 'auth-1',
        machineId: 'prod-1',
        hop: FfiHopKind.target,
        host: 'prod.example',
        username: 'dev',
        kind: FfiAuthPromptKind.keyboardInteractive,
        title: 'MFA',
        instructions: 'Enter OTP',
        fields: <FfiAuthPromptField>[
          FfiAuthPromptField(prompt: 'Code', echo: false),
        ],
      );
      client.emitAuthPrompt(authPrompt);
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentAuthPrompt?.requestId, 'auth-1');

      await controller.resolveAuthPrompt(
        'auth-1',
        const FfiAuthResponse(cancelled: false, answers: <String>['123456']),
      );
      expect(controller.pendingAuthPrompts, isEmpty);
      expect(client.resolvedAuthPrompts['auth-1']?.answers, <String>['123456']);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('connectMachineWithVault resolves target and Jump Host secrets from CredentialVault',
        () async {
      final client = FakeAnywhereClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      await platform.credentialVault.writeSecret(
        'slot-jump',
        const CredentialSecretPayload(
          privateKeyPem: 'JUMP_KEY_PEM',
          certificateOpenssh: 'JUMP_CERT_OPENSSH',
        ),
      );
      await platform.credentialVault.writeSecret(
        'slot-target',
        const CredentialSecretPayload(
          privateKeyPem: 'TARGET_KEY_PEM',
          passphrase: 'pass',
        ),
      );

      await client.upsertJumpHost(
        record: FfiJumpHostRecord(
          id: 'jh-prod',
          name: 'Bastion',
          host: 'jump.internal',
          port: 22,
          username: 'ops',
          credentialSlotId: 'slot-jump',
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'box-prod',
          name: 'Prod Box',
          host: '10.0.1.5',
          port: 22,
          username: 'dev',
          jumpHostId: 'jh-prod',
          credentialSlotId: 'slot-target',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );

      await controller.connectMachineWithVault('box-prod');

      final supplied = client.recordedConnectCredentials['box-prod'];
      expect(supplied, isNotNull);
      expect(supplied!.target.kind, FfiCredentialKind.privateKey);
      expect(supplied.target.privateKeyPem, 'TARGET_KEY_PEM');
      expect(supplied.target.passphrase, 'pass');
      expect(supplied.jumpHost?.kind, FfiCredentialKind.certificate);
      expect(supplied.jumpHost?.certificateOpenssh, 'JUMP_CERT_OPENSSH');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('connectMachineWithVault hands a saved password to Rust as a password credential',
        () async {
      final client = FakeAnywhereClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await platform.credentialVault.writeSecret(
        'slot-pw',
        const CredentialSecretPayload.password('hunter2'),
      );
      final stored = await platform.credentialVault.readSecret('slot-pw');
      expect(stored?.password, 'hunter2');
      expect(stored.toString(), isNot(contains('hunter2')));

      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'box-pw',
          name: 'Password Box',
          host: '10.0.1.9',
          port: 22,
          username: 'dev',
          credentialSlotId: 'slot-pw',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );

      await controller.connectMachineWithVault('box-pw');

      final supplied = client.recordedConnectCredentials['box-pw']!;
      expect(supplied.target.kind, FfiCredentialKind.password);
      expect(supplied.target.password, 'hunter2');
      expect(supplied.target.privateKeyPem, isNull);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('connectMachineWithVault forwards EasyTier network secret from CredentialVault',
        () async {
      final client = FakeAnywhereClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await platform.credentialVault.writeSecret(
        'et-secret-home',
        const CredentialSecretPayload.password('mesh-top-secret'),
      );
      await client.upsertEasyTierNetwork(
        record: FfiEasyTierNetworkRecord(
          id: 'et-home',
          name: 'Home Mesh',
          networkName: 'home-lab',
          secretSlotId: 'et-secret-home',
          peers: const <String>['tcp://198.51.100.10:11010'],
          encryptionAlgorithm: 'aes-gcm',
          disableP2P: false,
          stunServers: const <String>[],
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'box-mesh',
          name: 'Mesh Box',
          host: '10.144.144.1',
          port: 22,
          username: 'dev',
          easytierNetworkId: 'et-home',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );

      await controller.connectMachineWithVault('box-mesh');

      final supplied = client.recordedConnectCredentials['box-mesh']!;
      expect(supplied.easytierNetworkSecret, 'mesh-top-secret');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('forwards AppLifecycleBridge and NetworkMonitor events into AnywhereClient',
        () async {
      final client = FakeAnywhereClient();
      final platform = PlatformServices.fake(
        graceDuration: const Duration(milliseconds: 50),
      );
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      platform.lifecycleBridge.handleAppLifecycleState(AppLifecycleState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      platform.lifecycleBridge
          .handleAppLifecycleState(AppLifecycleState.resumed);

      final fakeNet = platform.networkMonitor as FakeNetworkMonitor;
      fakeNet.emit(NetworkStatus.offline);
      fakeNet.emit(NetworkStatus.wifi);
      await Future<void>.delayed(Duration.zero);

      expect(client.recordedLifecycleInputs, <FfiLifecycleInput>[
        FfiLifecycleInput.backgroundGrace,
        FfiLifecycleInput.suspended,
        FfiLifecycleInput.foregroundActive,
      ]);
      expect(client.recordedNetworkOnline, <bool>[false, true]);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('frame emissions notify only the matching frameListenableFor target',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');
      await Future<void>.delayed(Duration.zero);

      var snapshotHits = 0;
      var themeHits = 0;
      var alertsHits = 0;
      var t1FullHits = 0;
      var t2FullHits = 0;
      var t1ThumbHits = 0;

      controller.snapshotListenable.addListener(() => snapshotHits++);
      controller.themePresetListenable.addListener(() => themeHits++);
      controller.alertsListenable.addListener(() => alertsHits++);
      controller
          .frameListenableFor(FakeAnywhereClient.demoMachineId, 't1')
          .addListener(() => t1FullHits++);
      controller
          .frameListenableFor(FakeAnywhereClient.demoMachineId, 't2')
          .addListener(() => t2FullHits++);
      controller
          .frameListenableFor(
            FakeAnywhereClient.demoMachineId,
            't1',
            isThumbnail: true,
          )
          .addListener(() => t1ThumbHits++);

      final frame = FfiTerminalFrame(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        isThumbnail: false,
        delta: FfiTerminalFrameDelta(
          dirty: FfiDirtyKind.partial,
          cols: 80,
          rows: 24,
          defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
          defaultBg: const FfiRgb(r: 16, g: 16, b: 20),
          cursor: const FfiCursorState(
            visible: true,
            blinking: false,
            passwordInput: false,
            style: FfiCursorStyle.block,
            wideTail: false,
          ),
          dirtyRows: const <FfiDirtyRow>[],
          hyperlinks: const <String>[],
          selectionRanges: const <FfiSelectionRange>[],
          searchMatches: const <FfiSearchHighlight>[],
          scrollOffset: BigInt.zero,
          totalLines: BigInt.zero,
          isAltScreen: false,
          imagePlacementsGeneration: BigInt.zero,
          imagePlacements: const <FfiImagePlacement>[],
          kittyFrames: const <FfiKittyImageFrame>[],
          removedImageIds: Uint32List(0),
        ),
        clipboardWrites: const <FfiClipboardWriteEvent>[],
        notifications: const <FfiDesktopNotification>[],
        bellCount: BigInt.zero,
        streamClosed: false,
      );

      client.emitTerminalFrame(frame);
      client.emitTerminalFrame(frame);
      await Future<void>.delayed(Duration.zero);

      expect(t1FullHits, 2);
      expect(t2FullHits, 0);
      expect(t1ThumbHits, 0);
      expect(snapshotHits, 0);
      expect(themeHits, 0);
      expect(alertsHits, 0);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('attachTerminal atomically attaches and populates target frame listenable',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');
      await Future<void>.delayed(Duration.zero);

      var snapshotHits = 0;
      var t2Hits = 0;
      controller.snapshotListenable.addListener(() => snapshotHits++);
      final listenable = controller.frameListenableFor(
        FakeAnywhereClient.demoMachineId,
        't2',
      );
      listenable.addListener(() => t2Hits++);

      final attached = await controller.attachTerminal(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't2',
        mode: FfiAttachMode.observer,
        cols: 120,
        rows: 36,
      );
      await Future<void>.delayed(Duration.zero);

      expect(attached.terminalAddr, 't2');
      expect(listenable.value, isNotNull);
      expect(listenable.value!.terminalAddr, 't2');
      expect(listenable.value!.delta.cols, 120);
      expect(t2Hits, greaterThanOrEqualTo(1));
      expect(snapshotHits, 0);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('updateAppearance persists preferences and pushes resolved FfiTerminalTheme',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');
      expect(controller.themePresetListenable.value, FfiThemePreset.system);

      await controller.updateAppearance(preset: FfiThemePreset.paper);
      await Future<void>.delayed(Duration.zero);

      expect(controller.snapshot!.preferences.themePreset, FfiThemePreset.paper);
      expect(controller.themePresetListenable.value, FfiThemePreset.paper);
      expect(client.recordedTerminalThemes, hasLength(1));

      final expectedPaper = GhosttyTerminalPalette.resolve(
        schemeIdOrConfig: 'default',
        tokens: AnywhereTokens.forPreset(AnywhereThemePreset.paper),
        preset: AnywhereThemePreset.paper,
      ).toFfiTerminalTheme();
      expect(client.recordedTerminalThemes.last.background, expectedPaper.background);
      expect(client.recordedTerminalThemes.last.foreground, expectedPaper.foreground);

      await controller.updateAppearance(ghosttyScheme: 'tokyo-night');
      await Future<void>.delayed(Duration.zero);
      expect(controller.snapshot!.preferences.ghosttyScheme, 'tokyo-night');
      expect(client.recordedTerminalThemes, hasLength(2));

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('RemoteOpScope cancels superseded operations on start and in-flight operations on dispose',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      final scope = RemoteOpScope(controller);
      final op1 = scope.start('ls');
      expect(scope.isBusy, isTrue);
      expect(scope.activeOpId, op1);

      final op2 = scope.start('preview');
      await Future<void>.delayed(Duration.zero);
      expect(client.cancelledRemoteOps, <String>[op1]);
      expect(scope.activeOpId, op2);

      scope.finish(op2);
      expect(scope.isBusy, isFalse);

      final op3 = scope.start('git-status');
      scope.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(client.cancelledRemoteOps, <String>[op1, op3]);
      expect(scope.isBusy, isFalse);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('blocks OSC 52 clipboard writes from thumbnails and background terminals, '
        'fails closed on missing EasyTier secret, and preserves requireBiometric',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);

      await controller.initialize(dbPath: ':memory:');

      // 1. Vault readSecret preserves requireBiometric flag.
      await platform.credentialVault.writeSecret(
        'slot-bio',
        const CredentialSecretPayload(
          privateKeyPem: 'KEY-PEM',
          requireBiometric: true,
        ),
      );
      final readBack = await platform.credentialVault.readSecret('slot-bio');
      expect(readBack?.requireBiometric, isTrue);

      // 2. Missing EasyTier secret in Vault fails closed instead of downgrading to null.
      final now = BigInt.from(1700000000000);
      await client.upsertEasyTierNetwork(
        record: FfiEasyTierNetworkRecord(
          id: 'et-missing',
          name: 'Home Mesh',
          networkName: 'mesh',
          secretSlotId: 'et-secret-et-missing',
          peers: const <String>['tcp://1.2.3.4:11010'],
          encryptionAlgorithm: 'aes-gcm',
          disableP2P: true,
          stunServers: const <String>[],
          createdMs: now,
          updatedMs: now,
        ),
      );
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'm-et-missing',
          name: 'Mesh Box',
          host: '10.144.144.2',
          port: 22,
          username: 'dev',
          easytierNetworkId: 'et-missing',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: now,
          updatedMs: now,
        ),
      );
      await expectLater(
        () => controller.connectMachineWithVault('m-et-missing'),
        throwsA(isA<StateError>()),
      );

      // 3. Thumbnail and background terminal OSC 52 writes are ignored.
      await controller.attachTerminal(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't-focused',
        mode: FfiAttachMode.fitPhone,
      );
      final fakeClip =
          platform.mediaAndClipboard as FakeMediaAndClipboardBridge;
      fakeClip.clipboardText = 'user-clip';

      FfiTerminalFrame mkClipFrame({
        required String addr,
        required bool isThumbnail,
        required String text,
      }) =>
          FfiTerminalFrame(
            machineId: FakeAnywhereClient.demoMachineId,
            terminalAddr: addr,
            isThumbnail: isThumbnail,
            delta: FfiTerminalFrameDelta(
              dirty: FfiDirtyKind.partial,
              cols: 80,
              rows: 24,
              defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
              defaultBg: const FfiRgb(r: 16, g: 16, b: 20),
              cursor: const FfiCursorState(
                visible: true,
                blinking: false,
                passwordInput: false,
                style: FfiCursorStyle.block,
                wideTail: false,
              ),
              dirtyRows: const <FfiDirtyRow>[],
              hyperlinks: const <String>[],
              selectionRanges: const <FfiSelectionRange>[],
              searchMatches: const <FfiSearchHighlight>[],
              scrollOffset: BigInt.zero,
              totalLines: BigInt.from(24),
              isAltScreen: false,
              imagePlacementsGeneration: BigInt.zero,
              imagePlacements: const <FfiImagePlacement>[],
              kittyFrames: const <FfiKittyImageFrame>[],
              removedImageIds: Uint32List(0),
            ),
            clipboardWrites: <FfiClipboardWriteEvent>[
              FfiClipboardWriteEvent(
                location: FfiClipboardLocation.standard,
                text: text,
                clear: false,
                programName: 'vim',
              ),
            ],
            notifications: const <FfiDesktopNotification>[],
            bellCount: BigInt.zero,
            streamClosed: false,
          );

      // Thumbnail frame must not overwrite clipboard.
      client.emitTerminalFrame(
        mkClipFrame(addr: 't-focused', isThumbnail: true, text: 'thumb-hijack'),
      );
      // Background non-focused terminal must not overwrite clipboard.
      client.emitTerminalFrame(
        mkClipFrame(addr: 't-bg', isThumbnail: false, text: 'bg-hijack'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeClip.clipboardText, 'user-clip');

      // Focused non-thumbnail terminal IS allowed to write clipboard.
      client.emitTerminalFrame(
        mkClipFrame(addr: 't-focused', isThumbnail: false, text: 'allowed-copy'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fakeClip.clipboardText, 'allowed-copy');

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('host readiness retries after transient errors and invalidates cached issues on disconnect and reconnect',
        () async {
      final client = _ReadinessSpyClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      const machineId = FakeAnywhereClient.demoMachineId;
      client.setMachineState(machineId, FfiMachineConnectionState.connected);
      await Future<void>.delayed(Duration.zero);

      // 1. Transient error must NOT permanently mark the machine as checked.
      client.failNextReadiness = true;
      await expectLater(
        () => controller.ensureHostReadiness(machineId),
        throwsA(isA<StateError>()),
      );
      expect(client.readinessCalls, 1);
      expect(controller.hostReadinessFor(machineId), isEmpty);

      // Next call retries and caches the returned issues.
      client.nextIssues = const <FfiHostReadinessIssue>[
        FfiHostReadinessIssue(
          kind: FfiHostReadinessKind.linuxLingerDisabled,
          user: 'dev',
        ),
      ];
      final issues = await controller.ensureHostReadiness(machineId);
      expect(client.readinessCalls, 2);
      expect(issues, hasLength(1));
      expect(controller.hostReadinessFor(machineId), hasLength(1));

      // Subsequent ensureHostReadiness uses cache without re-querying.
      await controller.ensureHostReadiness(machineId);
      expect(client.readinessCalls, 2);

      // Explicit refreshHostReadiness forces a fresh query.
      await controller.refreshHostReadiness(machineId);
      expect(client.readinessCalls, 3);

      // 2. Disconnecting invalidates cached issues and allows re-checking on reconnect.
      client.setMachineState(machineId, FfiMachineConnectionState.disconnected);
      await Future<void>.delayed(Duration.zero);
      expect(controller.hostReadinessFor(machineId), isEmpty);

      client.nextIssues = const <FfiHostReadinessIssue>[];
      client.setMachineState(machineId, FfiMachineConnectionState.connected);
      await Future<void>.delayed(Duration.zero);
      await controller.ensureHostReadiness(machineId);
      expect(client.readinessCalls, 4);
      expect(controller.hostReadinessFor(machineId), isEmpty);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('RemoteOpScope.run cleans up activeOpId on success and error and cancels superseded ops',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      final scope = RemoteOpScope(controller);

      final value = await scope.run('wt-list', (String opId) async {
        expect(scope.isBusy, isTrue);
        expect(scope.activeOpId, opId);
        return 42;
      });
      expect(value, 42);
      expect(scope.isBusy, isFalse);

      await expectLater(
        () => scope.run('wt-remove', (String opId) async {
          expect(scope.activeOpId, opId);
          throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
      expect(scope.isBusy, isFalse);

      scope.dispose();
      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('openInboxItem marks unread items seen and focuses their pane', () async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');
      await Future<void>.delayed(Duration.zero);

      final unreadItem = controller.snapshot!.inboxPriority.sections
          .expand((s) => s.items)
          .firstWhere((item) => item.unread);

      await controller.openInboxItem(unreadItem);
      await Future<void>.delayed(Duration.zero);

      final updated = controller.snapshot!.inboxPriority.sections
          .expand((s) => s.items)
          .firstWhere((i) => i.qualifiedTerminal == unreadItem.qualifiedTerminal);
      expect(updated.unread, isFalse);
      expect(controller.snapshot!.focusedPaneId, unreadItem.paneId);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('accumulates partial terminal rows in-place and exposes live row map and revision',
        () async {
      final client = FakeAnywhereClient(startWithDemoData: false);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      client.emitTerminalFrame(
        client.frameWithLines(
          'm1',
          't1',
          dirty: FfiDirtyKind.full,
          lines: const <int, String>{0: 'line0', 1: 'line1'},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final rev1 = controller.frameRevisionFor('m1', 't1');
      final rows = controller.frameRowsFor('m1', 't1');
      expect(rows, isNotNull);
      expect(rows!.length, 2);

      client.emitTerminalFrame(
        client.frameWithLines(
          'm1',
          't1',
          dirty: FfiDirtyKind.partial,
          lines: const <int, String>{1: 'line1-updated', 2: 'line2'},
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.frameRevisionFor('m1', 't1'), greaterThan(rev1));
      expect(controller.frameRowsFor('m1', 't1')!.length, 3);
      expect(
        controller.frameRowsFor('m1', 't1')![1]!.runs.map((r) => r.text).join(),
        'line1-updated',
      );
      // Full merged snapshot remains available on demand.
      expect(controller.activeFrameFor('m1', 't1')!.delta.dirtyRows, hasLength(3));

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    });

    test('drives a single central Kitty animation timer across terminals and stops on eviction and dispose',
        () async {
      final client = _KittyTickSpyClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      FfiTerminalFrame mkKittyFrame(String addr, int imageId) => FfiTerminalFrame(
            machineId: 'm1',
            terminalAddr: addr,
            isThumbnail: false,
            delta: FfiTerminalFrameDelta(
              dirty: FfiDirtyKind.partial,
              cols: 80,
              rows: 24,
              defaultFg: const FfiRgb(r: 230, g: 230, b: 230),
              defaultBg: const FfiRgb(r: 16, g: 16, b: 20),
              cursor: const FfiCursorState(
                visible: true,
                blinking: false,
                passwordInput: false,
                style: FfiCursorStyle.block,
                wideTail: false,
              ),
              dirtyRows: const <FfiDirtyRow>[],
              hyperlinks: const <String>[],
              selectionRanges: const <FfiSelectionRange>[],
              searchMatches: const <FfiSearchHighlight>[],
              scrollOffset: BigInt.zero,
              totalLines: BigInt.from(24),
              isAltScreen: false,
              imagePlacementsGeneration: BigInt.one,
              imagePlacements: const <FfiImagePlacement>[],
              kittyFrames: <FfiKittyImageFrame>[
                FfiKittyImageFrame(
                  imageId: imageId,
                  generation: BigInt.one,
                  width: 1,
                  height: 1,
                  rgba: Uint8List.fromList(<int>[255, 0, 0, 255]),
                ),
              ],
              removedImageIds: Uint32List(0),
            ),
            clipboardWrites: const <FfiClipboardWriteEvent>[],
            notifications: const <FfiDesktopNotification>[],
            bellCount: BigInt.zero,
            streamClosed: false,
          );

      // Emit Kitty images on two terminals -> must still schedule only one central timer.
      client.nextDelayMs = 40;
      client.emitTerminalFrame(mkKittyFrame('t1', 1));
      client.emitTerminalFrame(mkKittyFrame('t2', 2));
      await Future<void>.delayed(const Duration(milliseconds: 190));

      expect(client.kittyTicks, greaterThanOrEqualTo(1));
      // Must not fire duplicate competing ticks per terminal.
      expect(client.kittyTicks, lessThanOrEqualTo(3));

      // Disposing stops all further ticks cleanly.
      controller.dispose();
      final countAtDispose = client.kittyTicks;
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(client.kittyTicks, countAtDispose);

      await platform.dispose();
      await client.dispose();
    });

    test(
      'foreground resume refreshes stale offline network, serializes lifecycle calls, and restores uncached vault machines while respecting manual disconnect',
      () async {
        final suspendGate = Completer<void>();
        final suspendStarted = Completer<void>();
        final client = _SerializedLifecycleSpyClient(
          suspendGate: suspendGate,
          suspendStarted: suspendStarted,
        );
        final network = _RefreshableFakeNetworkMonitor(NetworkStatus.wifi);
        final platform = PlatformServices(
          credentialVault: InMemoryCredentialVault(),
          lifecycleBridge: AppLifecycleBridge(
            graceDuration: const Duration(milliseconds: 20),
            attachObserver: false,
          ),
          networkMonitor: network,
          mediaAndClipboard: FakeMediaAndClipboardBridge(),
          soundAlertPlayer: FakeSoundAlertPlayer(),
          terminalInputDelegate: FlutterTerminalInputDelegate(),
          speechDictation: FakeSpeechDictationBridge(),
          appEnvironment: FakeAppEnvironmentBridge(),
        );
        final controller = AnywhereController(
          client: client,
          platform: platform,
        );
        await controller.initialize(dbPath: ':memory:');

        await platform.credentialVault.writeSecret(
          'slot-key',
          const CredentialSecretPayload(privateKeyPem: 'KEY_PEM'),
        );
        await platform.credentialVault.writeSecret(
          'slot-et',
          const CredentialSecretPayload.password('mesh-secret'),
        );
        await platform.credentialVault.writeSecret(
          'slot-manual',
          const CredentialSecretPayload(privateKeyPem: 'MANUAL_PEM'),
        );
        await platform.credentialVault.writeSecret(
          'slot-paused',
          const CredentialSecretPayload(privateKeyPem: 'PAUSED_PEM'),
        );
        await platform.credentialVault.writeSecret(
          'slot-dis',
          const CredentialSecretPayload(privateKeyPem: 'DIS_PEM'),
        );

        await client.upsertEasyTierNetwork(
          record: FfiEasyTierNetworkRecord(
            id: 'et-1',
            name: 'Home Mesh',
            networkName: 'home-net',
            secretSlotId: 'slot-et',
            peers: const <String>['tcp://198.51.100.1:11010'],
            encryptionAlgorithm: 'aes-gcm',
            disableP2P: true,
            stunServers: const <String>[],
            createdMs: BigInt.from(1),
            updatedMs: BigInt.from(1),
          ),
        );

        Future<void> addProfile(
          String id, {
          String? credSlot,
          String? easytierId,
          bool enabled = true,
        }) =>
            client.upsertSshProfile(
              record: FfiSshProfileRecord(
                id: id,
                name: id,
                host: '$id.example',
                port: 22,
                username: 'dev',
                credentialSlotId: credSlot,
                easytierNetworkId: easytierId,
                remoteOs: FfiRemoteOs.unix,
                enabled: enabled,
                createdMs: BigInt.from(1),
                updatedMs: BigInt.from(1),
              ),
            );

        await addProfile('m-key', credSlot: 'slot-key');
        await addProfile('m-et', easytierId: 'et-1');
        await addProfile('m-manual', credSlot: 'slot-manual');
        await addProfile('m-ask');
        await addProfile('m-paused', credSlot: 'slot-paused');
        await addProfile('m-disabled', credSlot: 'slot-dis', enabled: false);

        client.setMachineState('m-key', FfiMachineConnectionState.disconnected);
        client.setMachineState('m-et', FfiMachineConnectionState.suspended);
        client.setMachineState('m-manual', FfiMachineConnectionState.connected);
        client.setMachineState('m-ask', FfiMachineConnectionState.disconnected);
        client.setMachineState('m-paused', FfiMachineConnectionState.authPaused);
        client.setMachineState(
          'm-disabled',
          FfiMachineConnectionState.disconnected,
        );
        await controller.disconnectMachine('m-manual');

        // Background drops network to offline, then network quietly returns without pushing an event.
        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.paused,
        );
        network.emit(NetworkStatus.offline);
        await suspendStarted.future.timeout(const Duration(seconds: 2));

        network.nextRefreshStatus = NetworkStatus.wifi;
        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          client.events,
          isNot(contains('lifecycle:foregroundActive:start')),
          reason: 'foreground resume must wait for pending suspended teardown',
        );

        suspendGate.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(network.refreshCalls, greaterThanOrEqualTo(1));
        final netOnlineIdx = client.events.indexOf('network:true');
        final suspendEndIdx = client.events.indexOf('lifecycle:suspended:end');
        final fgStartIdx = client.events.indexOf(
          'lifecycle:foregroundActive:start',
        );
        expect(suspendEndIdx, greaterThanOrEqualTo(0));
        expect(fgStartIdx, greaterThan(suspendEndIdx));
        expect(netOnlineIdx, greaterThan(suspendEndIdx));
        expect(netOnlineIdx, lessThan(fgStartIdx));

        expect(
          client.recordedConnectCredentials['m-key']?.target.privateKeyPem,
          'KEY_PEM',
        );
        expect(
          client.recordedConnectCredentials['m-et']?.easytierNetworkSecret,
          'mesh-secret',
        );
        expect(client.recordedConnectCredentials.containsKey('m-manual'), isFalse);
        expect(client.recordedConnectCredentials.containsKey('m-ask'), isFalse);
        expect(client.recordedConnectCredentials.containsKey('m-paused'), isFalse);
        expect(
          client.recordedConnectCredentials.containsKey('m-disabled'),
          isFalse,
        );

        // Reconnecting m-manual explicitly clears its manual-disconnect suppression.
        await controller.connectMachineWithVault('m-manual');
        client.recordedConnectCredentials.clear();
        client.setMachineState('m-manual', FfiMachineConnectionState.suspended);
        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.paused,
        );
        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.resumed,
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          client.recordedConnectCredentials['m-manual']?.target.privateKeyPem,
          'MANUAL_PEM',
        );

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      },
    );

    test(
      'restoreConnectionsOnStartup reconnects saved enabled vault profiles without prompting ask profiles',
      () async {
        final client = FakeAnywhereClient();
        final platform = PlatformServices.fake();
        final controller = AnywhereController(
          client: client,
          platform: platform,
        );
        await controller.initialize(dbPath: ':memory:');

        await platform.credentialVault.writeSecret(
          'slot-pw',
          const CredentialSecretPayload.password('s3cr3t'),
        );
        await client.upsertSshProfile(
          record: FfiSshProfileRecord(
            id: 'm-saved',
            name: 'Saved Box',
            host: 'saved.example',
            port: 22,
            username: 'dev',
            credentialSlotId: 'slot-pw',
            remoteOs: FfiRemoteOs.unix,
            enabled: true,
            createdMs: BigInt.from(1),
            updatedMs: BigInt.from(1),
          ),
        );
        await client.upsertSshProfile(
          record: FfiSshProfileRecord(
            id: 'm-ask',
            name: 'Ask Box',
            host: 'ask.example',
            port: 22,
            username: 'dev',
            remoteOs: FfiRemoteOs.unix,
            enabled: true,
            createdMs: BigInt.from(1),
            updatedMs: BigInt.from(1),
          ),
        );
        client.setMachineState('m-saved', FfiMachineConnectionState.disconnected);
        client.setMachineState('m-ask', FfiMachineConnectionState.disconnected);

        await controller.restoreConnectionsOnStartup();
        expect(
          client.recordedConnectCredentials['m-saved']?.target.password,
          's3cr3t',
        );
        expect(client.recordedConnectCredentials.containsKey('m-ask'), isFalse);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      },
    );

    test(
      'serializes network stream updates behind a slow foreground network refresh',
      () async {
        final refreshStarted = Completer<void>();
        final refreshGate = Completer<NetworkStatus>();
        final network = _GatedNetworkMonitor(
          initial: NetworkStatus.wifi,
          refreshStarted: refreshStarted,
          refreshGate: refreshGate,
        );
        final client = _SerializedLifecycleSpyClient(
          suspendGate: Completer<void>()..complete(),
          suspendStarted: Completer<void>(),
        );
        final platform = PlatformServices(
          credentialVault: InMemoryCredentialVault(),
          lifecycleBridge: AppLifecycleBridge(attachObserver: false),
          networkMonitor: network,
          mediaAndClipboard: FakeMediaAndClipboardBridge(),
          soundAlertPlayer: FakeSoundAlertPlayer(),
          terminalInputDelegate: FlutterTerminalInputDelegate(),
          speechDictation: FakeSpeechDictationBridge(),
          appEnvironment: FakeAppEnvironmentBridge(),
        );
        final controller = AnywhereController(
          client: client,
          platform: platform,
        );
        await controller.initialize(dbPath: ':memory:');

        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.paused,
        );
        platform.lifecycleBridge.handleAppLifecycleState(
          AppLifecycleState.resumed,
        );
        await refreshStarted.future.timeout(const Duration(seconds: 2));

        // While foregroundActive refresh is still pending and about to return stale wifi,
        // an offline event arrives on networkMonitor.stream.
        network.emit(NetworkStatus.offline);
        await Future<void>.delayed(Duration.zero);
        expect(
          client.events,
          isNot(contains('network:false')),
          reason: 'network updates must wait for the in-flight lifecycle refresh',
        );

        refreshGate.complete(NetworkStatus.wifi);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(client.recordedNetworkOnline, <bool>[false]);
        final fgEndIdx = client.events.indexOf('lifecycle:foregroundActive:end');
        final netOfflineIdx = client.events.indexOf('network:false');
        expect(fgEndIdx, greaterThanOrEqualTo(0));
        expect(netOfflineIdx, greaterThan(fgEndIdx));

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      },
    );
  });
}

class _GatedNetworkMonitor extends FakeNetworkMonitor {
  _GatedNetworkMonitor({
    required super.initial,
    required this.refreshStarted,
    required this.refreshGate,
  });

  final Completer<void> refreshStarted;
  final Completer<NetworkStatus> refreshGate;

  @override
  Future<NetworkStatus> refresh() {
    if (!refreshStarted.isCompleted) {
      refreshStarted.complete();
    }
    return refreshGate.future;
  }
}

class _RefreshableFakeNetworkMonitor extends FakeNetworkMonitor {
  _RefreshableFakeNetworkMonitor(NetworkStatus initial)
      : nextRefreshStatus = initial,
        super(initial: initial);

  NetworkStatus nextRefreshStatus;
  int refreshCalls = 0;

  @override
  Future<NetworkStatus> refresh() async {
    refreshCalls++;
    return nextRefreshStatus;
  }
}

class _SerializedLifecycleSpyClient extends FakeAnywhereClient {
  _SerializedLifecycleSpyClient({
    required this.suspendGate,
    required this.suspendStarted,
  }) : super(startWithDemoData: false);

  final Completer<void> suspendGate;
  final Completer<void> suspendStarted;
  final List<String> events = <String>[];
  bool _heldOnce = false;

  @override
  Future<void> appLifecycleChanged({required FfiLifecycleInput state}) async {
    events.add('lifecycle:${state.name}:start');
    if (state == FfiLifecycleInput.suspended && !_heldOnce) {
      _heldOnce = true;
      suspendStarted.complete();
      await suspendGate.future;
    }
    await super.appLifecycleChanged(state: state);
    events.add('lifecycle:${state.name}:end');
  }

  @override
  Future<void> networkConnectivityChanged({required bool online}) async {
    events.add('network:$online');
    await super.networkConnectivityChanged(online: online);
  }
}

class _KittyTickSpyClient extends FakeAnywhereClient {
  _KittyTickSpyClient() : super(startWithDemoData: false);

  int kittyTicks = 0;
  int? nextDelayMs;

  @override
  Future<FfiKittyTickResult> tickKittyAnimations({
    required BigInt nowMs,
  }) async {
    kittyTicks++;
    final delay = nextDelayMs;
    return FfiKittyTickResult(
      updatedFrames: const <FfiTerminalFrame>[],
      nextDueMs: delay == null ? null : nowMs + BigInt.from(delay),
    );
  }
}

class _ReadinessSpyClient extends FakeAnywhereClient {
  _ReadinessSpyClient() : super(startWithDemoData: true);

  int readinessCalls = 0;
  bool failNextReadiness = false;
  List<FfiHostReadinessIssue> nextIssues = const <FfiHostReadinessIssue>[];

  @override
  Future<List<FfiHostReadinessIssue>> checkHostReadiness({
    required String machineId,
  }) async {
    readinessCalls++;
    if (failNextReadiness) {
      failNextReadiness = false;
      throw StateError('transient ssh timeout');
    }
    return nextIssues;
  }
}

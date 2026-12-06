import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/machines/machines_manager_screen.dart';
import 'package:anywhere/l10n/l10n.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: false);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  Future<void> initController(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'has no demo toggle, performs Jump Host and 0/1-hop SSH Profile CRUD in full-screen forms, and displays FDA & linger readiness cards',
    (WidgetTester tester) async {
      // Tall enough that the whole profile form is built at once.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await initController(tester);
      client.readinessIssuesOverride = const <FfiHostReadinessIssue>[
        FfiHostReadinessIssue(
          kind: FfiHostReadinessKind.macOsFullDiskAccess,
          binaryPath: '/usr/local/bin/herdr-core',
          settingsUrl: 'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
        ),
        FfiHostReadinessIssue(
          kind: FfiHostReadinessKind.linuxLingerDisabled,
          user: 'dev',
          command: 'sudo loginctl enable-linger dev',
        ),
      ];

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: MachinesManagerScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Demo mode lives in Settings only.
      expect(find.text('Try the Demo'), findsNothing);
      expect(find.byKey(const ValueKey<String>('demo-mode-toggle')), findsNothing);
      await controller.enableDemoMode();
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isTrue);

      // Machine rows: status label and mono route line, no button-styled hint chip.
      expect(
        find.byKey(
          const ValueKey<String>('machine-state-${FakeAnywhereClient.demoMachineId}'),
        ),
        findsOneWidget,
      );

      // Connected demo machine triggers readiness cards (macOS FDA + Linux linger)
      expect(find.text('macOS Full Disk Access Required'), findsOneWidget);
      expect(find.textContaining('loginctl enable-linger dev'), findsWidgets);

      // Copy linger fix command
      final copyLingerBtn = find.byKey(
        const ValueKey<String>('readiness-copy-linuxLingerDisabled'),
      );
      await tester.ensureVisible(copyLingerBtn);
      await tester.pumpAndSettle();
      await tester.tap(copyLingerBtn);
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).clipboardText,
        'sudo loginctl enable-linger dev',
      );
      expect(find.text('1 / 1 connected'), findsOneWidget);
      // Feedback banner can be dismissed via its Close action.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Copied readiness command to clipboard.'), findsNothing);

      // Switch to Jump Hosts tab and add a Jump Host
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-jumps')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('add-jump-host-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-name-field')),
        'corp-jump',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-host-field')),
        'jump.corp.example',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('jump-user-field')),
        'ops',
      );
      await tester.tap(find.byKey(const ValueKey<String>('auth-method-ask')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('jump-save-btn')));
      await tester.pumpAndSettle();

      final jumps = await client.listJumpHosts();
      expect(jumps, hasLength(1));
      expect(jumps.single.name, 'corp-jump');

      // Switch back to Machines tab and create a 1-hop SSH Profile referencing corp-jump
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-list')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('add-profile-btn')));
      await tester.pumpAndSettle();

      // Full-screen form: required fields first, optional fields behind Advanced.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('New SSH profile'), findsOneWidget);
      expect(find.text('AUTHENTICATION'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('profile-hc-session-field')),
        findsNothing,
      );
      final advancedToggle = find.byKey(
        const ValueKey<String>('editor-advanced-toggle'),
      );
      await tester.ensureVisible(advancedToggle);
      await tester.pumpAndSettle();
      await tester.tap(advancedToggle);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('profile-hc-session-field')),
        findsOneWidget,
      );
      expect(find.text('Windows'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-name-field')),
        'gpu-box',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-host-field')),
        '10.0.4.12',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-user-field')),
        'ubuntu',
      );
      // Select the Jump Host
      final jumpPicker = find.byKey(
        const ValueKey<String>('profile-jump-picker'),
      );
      await tester.ensureVisible(jumpPicker);
      await tester.pumpAndSettle();
      await tester.tap(jumpPicker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('corp-jump (jump.corp.example)').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('auth-password-field')),
        'hunter2',
      );

      await tester.tap(find.byKey(const ValueKey<String>('profile-save-btn')));
      await tester.pumpAndSettle();

      final profiles = await client.listSshProfiles();
      expect(profiles, hasLength(1));
      expect(profiles.single.name, 'gpu-box');
      expect(profiles.single.jumpHostId, jumps.single.id);
    },
  );

  testWidgets(
    'generates Ed25519 keypair into CredentialVault, displays CA cert expiry badge, and replaces CA cert in-place',
    (WidgetTester tester) async {
      await initController(tester);
      final vault = platform.credentialVault as InMemoryCredentialVault;

      // Seed an expiring-soon CA cert slot to test expiry badge + in-place cert replacement
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      await vault.writeSecret(
        'slot-cert-1',
        const CredentialSecretPayload(
          privateKeyPem: '-----BEGIN OPENSSH PRIVATE KEY-----\nORIGINAL_KEY\n-----END OPENSSH PRIVATE KEY-----',
          passphrase: 'keep-me-passphrase',
          certificateOpenssh: 'ssh-ed25519-cert-v01@openssh.com OLD_CERT',
        ),
      );
      await client.upsertCredentialMeta(
        record: FfiSshCredentialMetaRecord(
          slotId: 'slot-cert-1',
          label: 'prod-ca-key',
          algorithm: 'ed25519',
          fingerprintSha256: 'SHA256:OrigKeyFP',
          publicKeyOpenssh: 'ssh-ed25519 AAAAC3Orig',
          certKeyId: 'user-expiring',
          certPrincipals: const <String>['ops', 'deploy'],
          certValidAfter: BigInt.from(nowSec - 3600),
          certValidBefore: BigInt.from(nowSec + 3600), // < 24h -> Expiring
          certCaFingerprint: 'SHA256:OldCA',
          createdMs: BigInt.from(1_000),
        ),
      );
      client.certInspectorOverride = (String cert) => FfiCertificateInfo(
            keyId: 'user-renewed-2026',
            serial: BigInt.from(99),
            certType: FfiCertificateKind.user,
            validPrincipals: const <String>['ops', 'deploy'],
            validAfter: BigInt.from(nowSec - 60),
            validBefore: BigInt.from(nowSec + 86400 * 30),
            caFingerprintSha256: 'SHA256:RenewedCA',
            publicKeyFingerprintSha256: 'SHA256:OrigKeyFP',
            algorithm: 'ssh-ed25519-cert-v01@openssh.com',
            validityStatus: FfiCertValidityStatus.valid,
            remainingSeconds: BigInt.from(86400 * 30),
          );

      // Seed an AuthPaused machine referencing slot-cert-1 so cert replacement auto-reconnects it.
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'm-ca-paused',
          name: 'CA Paused Box',
          host: '10.0.9.5',
          port: 22,
          username: 'ops',
          credentialSlotId: 'slot-cert-1',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.from(1_000),
          updatedMs: BigInt.from(1_000),
        ),
      );
      client.setMachineState(
        'm-ca-paused',
        FfiMachineConnectionState.authPaused,
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: MachinesManagerScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Credentials tab
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-creds')));
      await tester.pumpAndSettle();

      // Verify <24h Expiring badge for seeded CA cert
      expect(find.text('prod-ca-key'), findsOneWidget);
      expect(find.textContaining('Expiring'), findsOneWidget);

      // Copy ssh-copy-id / authorized_keys install snippet in one tap
      final copySshCopyIdBtn = find.byKey(
        const ValueKey<String>('cred-copy-ssh-copy-id-slot-cert-1'),
      );
      await tester.ensureVisible(copySshCopyIdBtn);
      await tester.pumpAndSettle();
      await tester.tap(copySshCopyIdBtn);
      await tester.pumpAndSettle();
      final copiedSnippet =
          (platform.mediaAndClipboard as FakeMediaAndClipboardBridge)
              .clipboardText;
      expect(copiedSnippet, contains('ssh-ed25519 AAAAC3Orig'));
      expect(copiedSnippet, contains('authorized_keys'));

      // In-place CA Certificate replacement keeps privateKeyPem & passphrase intact AND auto-reconnects AuthPaused machine
      final replaceCertBtn = find.byKey(
        const ValueKey<String>('cred-replace-cert-slot-cert-1'),
      );
      await tester.ensureVisible(replaceCertBtn);
      await tester.pumpAndSettle();
      await tester.tap(replaceCertBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('replace-cert-pem-field')),
        'ssh-ed25519-cert-v01@openssh.com NEW_CERT_DATA',
      );
      await tester.tap(find.byKey(const ValueKey<String>('replace-cert-submit')));
      await tester.pumpAndSettle();

      final updatedSecret = await vault.readSecret('slot-cert-1');
      expect(
        updatedSecret?.privateKeyPem,
        '-----BEGIN OPENSSH PRIVATE KEY-----\nORIGINAL_KEY\n-----END OPENSSH PRIVATE KEY-----',
      );
      expect(updatedSecret?.passphrase, 'keep-me-passphrase');
      expect(
        updatedSecret?.certificateOpenssh,
        'ssh-ed25519-cert-v01@openssh.com NEW_CERT_DATA',
      );
      expect(
        client.recordedConnectCredentials['m-ca-paused']?.target.certificateOpenssh,
        'ssh-ed25519-cert-v01@openssh.com NEW_CERT_DATA',
      );
      expect(
        controller.snapshot!.machines
            .firstWhere((m) => m.machineId == 'm-ca-paused')
            .state,
        FfiMachineConnectionState.connected,
      );
      expect(find.text('Valid'), findsWidgets);
      expect(find.textContaining('user-renewed-2026'), findsOneWidget);

      // Generate a new Ed25519 keypair and copy public key
      final credsScroll = find.byType(Scrollable).last;
      final keygenBtn = find.byKey(const ValueKey<String>('cred-keygen-btn'));
      await tester.scrollUntilVisible(
        keygenBtn,
        -200,
        scrollable: credsScroll,
      );
      await tester.tap(keygenBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('keygen-label-field')),
        'phone-ed25519',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('keygen-comment-field')),
        'phone@anywhere',
      );
      await tester.tap(find.byKey(const ValueKey<String>('keygen-submit-btn')));
      await tester.pumpAndSettle();

      // Copy public key from the generated result dialog (which closes the dialog)
      await tester.tap(find.byKey(const ValueKey<String>('keygen-copy-pub')));
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).clipboardText,
        contains('phone@anywhere'),
      );
      expect((await vault.listSlotIds()).length, 2);

      final credsList = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(
        find.text('phone-ed25519'),
        200,
        scrollable: credsList,
      );
      expect(find.text('phone-ed25519'), findsOneWidget);
    },
  );

  testWidgets(
    'imports single-hop ~/.ssh/config while listing skipped multi-hop entries and runs 3-source cascade discovery',
    (WidgetTester tester) async {
      await initController(tester);
      await controller.enableDemoMode();
      await tester.pump();

      client.sshConfigImportOverride = const FfiSshConfigImportResult(
        jumpHosts: <FfiImportedJumpHost>[
          FfiImportedJumpHost(
            id: 'jump-eu',
            host: 'bastion.eu.example',
            user: 'ops',
            port: 22,
            credentials: FfiCredentialSlotHint(
              identityFiles: <String>['~/.ssh/id_ed25519'],
              certificateFiles: <String>[],
            ),
          ),
        ],
        profiles: <FfiImportedSshProfile>[
          FfiImportedSshProfile(
            alias: 'eu-dev',
            aliases: <String>['eu-dev'],
            host: '10.10.0.5',
            user: 'dev',
            port: 22,
            jumpHostId: 'jump-eu',
            credentials: FfiCredentialSlotHint(
              identityFiles: <String>['~/.ssh/id_ed25519'],
              certificateFiles: <String>[],
            ),
          ),
        ],
        skipped: <FfiSkippedHostEntry>[
          FfiSkippedHostEntry(
            alias: 'deep-chain',
            stage: 'proxy_jump',
            reason: 'Multi-hop ProxyJump (>1 jump) is not supported',
          ),
        ],
      );
      client.discoveredMachinesOverride = const <FfiDiscoveredMachine>[
        FfiDiscoveredMachine(
          name: 'studio-m4',
          host: '100.64.0.9',
          port: 22,
          username: 'loki',
          online: true,
          sources: <FfiDiscoverySource>[
            FfiDiscoverySource.hcMachine,
            FfiDiscoverySource.tailscale,
          ],
        ),
      ];

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: MachinesManagerScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Import & Discover tab
      await tester.tap(
        find.byKey(const ValueKey<String>('machines-tab-discover')),
      );
      await tester.pumpAndSettle();

      // Parse pasted ~/.ssh/config
      await tester.enterText(
        find.byKey(const ValueKey<String>('ssh-config-paste-field')),
        'Host eu-dev\n  HostName 10.10.0.5\n  ProxyJump bastion.eu.example\n',
      );
      await tester.tap(find.byKey(const ValueKey<String>('ssh-config-parse-btn')));
      await tester.pumpAndSettle();

      expect(find.text('eu-dev'), findsOneWidget);
      expect(find.textContaining('deep-chain'), findsOneWidget);
      expect(
        find.textContaining('Multi-hop ProxyJump (>1 jump)'),
        findsOneWidget,
      );

      // Batch import single-hop jump host & profile
      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first;
      final importAllBtn = find.byKey(
        const ValueKey<String>('ssh-config-import-all-btn'),
      );
      await tester.scrollUntilVisible(importAllBtn, 200, scrollable: listScroll);
      await tester.ensureVisible(importAllBtn);
      await tester.pumpAndSettle();
      await tester.tap(importAllBtn);
      await tester.pumpAndSettle();

      expect((await client.listJumpHosts()).any((j) => j.id == 'jump-eu'), isTrue);
      expect((await client.listSshProfiles()).any((p) => p.name == 'eu-dev'), isTrue);

      // Run 3-source cascade discovery and add discovered machine as SSH Profile
      final discoverBtn = find.byKey(
        const ValueKey<String>('cascade-discover-btn'),
      );
      await tester.scrollUntilVisible(discoverBtn, 200, scrollable: listScroll);
      await tester.ensureVisible(discoverBtn);
      await tester.pumpAndSettle();
      await tester.tap(discoverBtn);
      await tester.pumpAndSettle();

      expect(find.text('studio-m4'), findsOneWidget);
      expect(find.text('hc machine'), findsOneWidget);
      expect(find.text('tailscale'), findsOneWidget);

      final addDiscovered = find.byKey(
        const ValueKey<String>('discover-add-studio-m4'),
      );
      await tester.scrollUntilVisible(addDiscovered, 200, scrollable: listScroll);
      await tester.ensureVisible(addDiscovered);
      await tester.pumpAndSettle();
      await tester.tap(addDiscovered);
      await tester.pumpAndSettle();

      expect(
        (await client.listSshProfiles()).any((p) => p.name == 'studio-m4'),
        isTrue,
      );
    },
  );

  testWidgets(
    'fits all 4 matte navigation tabs cleanly without clipping on 360dp phone across Graphite and Paper themes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await initController(tester);

      for (final preset in const <FfiThemePreset>[
        FfiThemePreset.graphite,
        FfiThemePreset.paper,
      ]) {
        await client.updatePreferences(
          prefs: controller.snapshot!.preferences.copyWith(themePreset: preset),
        );
        await tester.pumpWidget(
          buildTestHost(
            controller: controller,
            mediaSize: const Size(360, 800),
            child: MachinesManagerScreen(
              key: ValueKey<String>('machines-${preset.name}'),
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsNothing);
        expect(
          find.byWidgetPredicate((w) => w is InstrumentSegmentedControl),
          findsOneWidget,
        );

        for (final keyName in const <String>[
          'machines-tab-list',
          'machines-tab-jumps',
          'machines-tab-creds',
          'machines-tab-discover',
        ]) {
          final rect = tester.getRect(find.byKey(ValueKey<String>(keyName)));
          expect(rect.height, greaterThanOrEqualTo(48));
          expect(rect.right, lessThanOrEqualTo(360));
        }
      }
    },
  );

  testWidgets(
    'creates EasyTier network in vault, binds it to an SSH profile, displays via EasyTier, and deletes secret on removal',
    (WidgetTester tester) async {
      await initController(tester);

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          mediaSize: const Size(360, 800),
          child: MachinesManagerScreen(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Jump hosts / EasyTier tab
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-jumps')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('add-easytier-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('easytier-name-field')),
        'Home Mesh',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('easytier-network-name-field')),
        'lab-net',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('easytier-secret-field')),
        'super-strong-passphrase',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('easytier-peers-field')),
        'tcp://198.51.100.10:11010',
      );
      final stunField = find.byKey(const ValueKey<String>('easytier-stun-field'));
      await tester.scrollUntilVisible(
        stunField,
        200,
        scrollable: find.descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        ).last,
      );
      await tester.ensureVisible(stunField);
      await tester.pumpAndSettle();
      await tester.enterText(stunField, 'txt:stun.easytier.cn');
      await tester.tap(find.byKey(const ValueKey<String>('easytier-save-btn')));
      await tester.pumpAndSettle();
      expect(await client.listEasyTierNetworks(), isEmpty);

      await tester.enterText(stunField, 'stun.example.com:3478');
      await tester.tap(find.byKey(const ValueKey<String>('easytier-save-btn')));
      await tester.pumpAndSettle();

      final networks = await client.listEasyTierNetworks();
      expect(networks, hasLength(1));
      expect(networks.first.name, 'Home Mesh');
      expect(networks.first.networkName, 'lab-net');
      expect(networks.first.peers, const <String>['tcp://198.51.100.10:11010']);
      expect(networks.first.encryptionAlgorithm, 'aes-gcm');
      expect(networks.first.stunServers, const <String>['stun.example.com:3478']);
      final slotId = networks.first.secretSlotId!;
      expect(
        (await platform.credentialVault.readSecret(slotId))?.password,
        'super-strong-passphrase',
      );

      // Bind SSH profile to the created EasyTier network
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-list')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey<String>('add-profile-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-name-field')),
        'Lab Box',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-host-field')),
        '10.144.144.1',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('profile-user-field')),
        'dev',
      );
      final picker = find.byKey(const ValueKey<String>('profile-easytier-picker'));
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Home Mesh (lab-net)').last);
      await tester.pumpAndSettle();

      final askBtn = find.byKey(const ValueKey<String>('auth-method-ask'));
      await tester.ensureVisible(askBtn);
      await tester.pumpAndSettle();
      await tester.tap(askBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('profile-save-btn')));
      await tester.pumpAndSettle();

      final profiles = await client.listSshProfiles();
      expect(profiles.single.easytierNetworkId, networks.first.id);
      expect(find.textContaining('via EasyTier Home Mesh'), findsOneWidget);

      // Delete EasyTier network prompts before removing record and Vault secret.
      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-jumps')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(ValueKey<String>('easytier-delete-${networks.first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(await client.listEasyTierNetworks(), hasLength(1));

      await tester.tap(
        find.byKey(ValueKey<String>('easytier-delete-${networks.first.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(await client.listEasyTierNetworks(), isEmpty);
      expect(await platform.credentialVault.hasSecret(slotId), isFalse);
    },
  );

  testWidgets(
    'EasyTier section and editor render cleanly in Simplified Chinese on 360dp phone at 1.3x text scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await initController(tester);
      await client.updatePreferences(
        prefs: controller.snapshot!.preferences.copyWith(locale: 'zh'),
      );
      await client.upsertEasyTierNetwork(
        record: FfiEasyTierNetworkRecord(
          id: 'et-zh',
          name: '家庭组网',
          networkName: 'home-lab-mesh',
          secretSlotId: 'et-secret-zh',
          peers: const <String>['tcp://198.51.100.10:11010'],
          encryptionAlgorithm: 'aes-gcm',
          disableP2P: false,
          stunServers: const <String>[],
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(1.3),
          ),
          child: MaterialApp(
            locale: const Locale('zh'),
            localizationsDelegates: anywhereLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: buildAnywhereTheme(AnywhereThemePreset.paper),
            darkTheme: buildAnywhereTheme(AnywhereThemePreset.graphite),
            home: MachinesManagerScreen(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey<String>('machines-tab-jumps')));
      await tester.pumpAndSettle();
      expect(find.text('家庭组网'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('add-easytier-btn')));
      await tester.pumpAndSettle();
      expect(find.text('新建 EasyTier 网络'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'surfaces deleteProfile failure in inline error callout instead of throwing uncaught',
    (WidgetTester tester) async {
      final failingClient = _FailingDeleteClient();
      final localPlatform = PlatformServices.fake();
      final localController = AnywhereController(
        client: failingClient,
        platform: localPlatform,
      );
      await localController.initialize(dbPath: ':memory:');
      await failingClient.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'm-del-fail',
          name: 'Locked Box',
          host: '10.0.0.8',
          port: 22,
          username: 'dev',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.one,
          updatedMs: BigInt.one,
        ),
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: localController,
          child: MachinesManagerScreen(controller: localController),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('machine-delete-m-del-fail')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('disk locked'), findsOneWidget);

      localController.dispose();
      await localPlatform.dispose();
      await failingClient.dispose();
    },
  );
}

class _FailingDeleteClient extends FakeAnywhereClient {
  _FailingDeleteClient() : super(startWithDemoData: false);

  @override
  Future<bool> deleteSshProfile({required String id}) async {
    throw StateError('disk locked');
  }
}

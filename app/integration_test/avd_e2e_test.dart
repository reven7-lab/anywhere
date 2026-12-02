import 'dart:convert';
import 'dart:io';

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/frb_anywhere_client.dart';
import 'package:anywhere/features/code_git/remote_changes_sheet.dart';
import 'package:anywhere/features/code_git/remote_files_sheet.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import 'package:anywhere/main.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

const String _sshHost = String.fromEnvironment('AVD_SSH_HOST');
const int _sshPort = int.fromEnvironment('AVD_SSH_PORT', defaultValue: 0);
const String _sshUser = String.fromEnvironment('AVD_SSH_USER');
const String _userKeyB64 = String.fromEnvironment('AVD_USER_KEY_B64');
const String _userCertB64 = String.fromEnvironment('AVD_USER_CERT_B64');
const String _knownHostLine = String.fromEnvironment('AVD_KNOWN_HOST_LINE');
const String _herdrCoreBin = String.fromEnvironment('AVD_HERDR_CORE_BIN');
const String _repoPath = String.fromEnvironment('AVD_REPO_PATH');
const bool _foldableOnly = bool.fromEnvironment('AVD_FOLDABLE_ONLY');

Future<void> _settleFrames(WidgetTester tester, {int count = 8}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Future<void> _popTopRoute(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await _settleFrames(tester, count: 6);
}

Future<void> _captureShot(WidgetTester tester, String name) async {
  await _settleFrames(tester, count: 6);
  debugPrint('ANYWHERE_SHOT_READY:$name');
  await Future<void>.delayed(const Duration(milliseconds: 1800));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('real Android AVD end-to-end verification and visual capture', (
    WidgetTester tester,
  ) async {
    final client = FrbAnywhereClient();
    final platform = PlatformServices.live();
    final controller = AnywhereController(client: client, platform: platform);

    final filesDir = await resolveAnywhereDatabasePath();
    final dbFile = File(filesDir);
    if (dbFile.existsSync()) {
      dbFile.deleteSync();
    }
    await controller.initialize(dbPath: filesDir);

    // Verify native Rust FFI + libghostty-vt v1.0.2 archive is loaded on device.
    expect(client.vtLibraryVersion(), '1.0.2');

    await tester.pumpWidget(AnywhereApp(controller: controller));
    await _settleFrames(tester, count: 8);

    if (_foldableOnly) {
      await controller.enableDemoMode();
      await _settleFrames(tester, count: 8);
      // Expanded foldable/tablet layout (>=720dp) shows dual-zone left rail beside Terminal.
      expect(find.byType(TerminalScreen), findsOneWidget);
      await _captureShot(tester, '11_foldable_dual_pane_graphite');
      await controller.shutdown();
      controller.dispose();
      return;
    }

    // 1. Welcome onboarding screen (Graphite dark theme).
    expect(find.text('Try the demo'), findsOneWidget);
    await _captureShot(tester, '01_welcome_graphite');

    // 2. Enable Demo Mode -> Inbox view (4-state Priority list + Twin-Pill nav).
    await tester.tap(find.text('Try the demo'));
    await _settleFrames(tester, count: 8);
    expect(find.text('Inbox'), findsWidgets);
    await _captureShot(tester, '02_inbox_graphite');

    // 3. Switch to Spaces tab (Level 1 flat list), then drill down to Level 2 (Space -> Tabs).
    await tester.tap(find.text('Spaces').last);
    await _settleFrames(tester, count: 8);
    await _captureShot(tester, '03_spaces_graphite');

    await tester.tap(find.text('lumen-api').first);
    await _settleFrames(tester, count: 8);
    await _captureShot(tester, '03b_space_tabs_graphite');
    if (find.byTooltip('Back to Spaces').evaluate().isNotEmpty) {
      await tester.tap(find.byTooltip('Back to Spaces').first);
      await _settleFrames(tester, count: 6);
    }

    // 4. Enter live Terminal view, open Floating Compose, verify Chinese text input.
    await tester.tap(find.text('Inbox').last);
    await _settleFrames(tester, count: 6);
    final demoSnap = controller.snapshot!;
    final firstItem = demoSnap.inboxPriority.sections
        .expand((s) => s.items)
        .firstOrNull ??
        demoSnap.inboxPriority.pinned.first;
    await tester.tap(
      find.textContaining(firstItem.title, findRichText: true).first,
    );
    await _settleFrames(tester, count: 10);
    expect(find.byType(TerminalCanvasView), findsOneWidget);

    await tester.tap(find.byTooltip('Compose prompt'));
    await _settleFrames(tester, count: 6);
    expect(find.byType(FloatingComposeCard), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(FloatingComposeCard),
        matching: find.byType(TextField),
      ),
      '测试中文输入法与草稿保存',
    );
    await _settleFrames(tester, count: 6);
    await _captureShot(tester, '04_terminal_compose_graphite');

    await tester.tap(find.byTooltip('Close compose'));
    await _settleFrames(tester, count: 4);

    // 5. Open Live Multi-Pane Thumbnail Overview.
    await tester.tap(find.byTooltip('Multi-pane overview'));
    await _settleFrames(tester, count: 10);
    await _captureShot(tester, '05_pane_overview_graphite');

    // Return back from Overview -> Terminal -> Inbox.
    await tester.tap(find.byTooltip('Close overview').first);
    await _settleFrames(tester, count: 6);
    await tester.tap(find.byTooltip('Back').first);
    await _settleFrames(tester, count: 6);

    // 6. Open Global Jump & Command Palette.
    await tester.tap(find.byTooltip('Jump and search'));
    await _settleFrames(tester, count: 6);
    await _captureShot(tester, '06_jump_palette_graphite');
    await _popTopRoute(tester);

    // 7. Open Settings (Graphite dark), then switch via Appearance picker to Paper light.
    await tester.tap(find.byTooltip('Settings').first);
    await _settleFrames(tester, count: 6);
    await _captureShot(tester, '07_settings_graphite');

    await tester.tap(find.text('Appearance'));
    await _settleFrames(tester, count: 6);
    await tester.tap(find.text('Paper'));
    await _settleFrames(tester, count: 8);
    await _captureShot(tester, '07b_settings_paper');

    // Switch back to Graphite for live SSH / herdr-core verification.
    await tester.tap(find.text('Appearance'));
    await _settleFrames(tester, count: 6);
    await tester.tap(find.text('Graphite'));
    await _settleFrames(tester, count: 6);
    await _popTopRoute(tester);

    // 8. Disable Demo Mode and connect LIVE over SSH + OpenSSH CA Cert to host
    //    isolated temp-dir herdr-core running pi & codex (when configured via dart-define).
    if (_sshHost.isNotEmpty && _sshPort > 0 && _userKeyB64.isNotEmpty) {
      await controller.disableDemoMode();
      await _settleFrames(tester, count: 6);

      final privateKeyPem = utf8.decode(base64Decode(_userKeyB64));
      final certOpenssh = _userCertB64.isNotEmpty
          ? utf8.decode(base64Decode(_userCertB64))
          : null;

      // Verify OpenSSH CA certificate inspection & key match in native Rust.
      expect(certOpenssh, isNotNull);
      final certInfo = await client.verifyCertificateMatchesKey(
        certOpenssh: certOpenssh!,
        privateKeyPem: privateKeyPem,
      );
      expect(certInfo.validPrincipals, contains(_sshUser));

      // Store real SSH key + OpenSSH CA cert inside AndroidKeyStore CredentialVault.
      const slotId = 'avd-ca-slot';
      await platform.credentialVault.writeSecret(
        slotId,
        CredentialSecretPayload(
          privateKeyPem: privateKeyPem,
          certificateOpenssh: certOpenssh,
        ),
        requireBiometric: false,
      );
      final nowMs = BigInt.from(DateTime.now().millisecondsSinceEpoch);
      await client.upsertCredentialMeta(
        record: FfiSshCredentialMetaRecord(
          slotId: slotId,
          label: 'Host CA User Cert',
          algorithm: certInfo.algorithm,
          fingerprintSha256: certInfo.publicKeyFingerprintSha256,
          publicKeyOpenssh: certOpenssh,
          certKeyId: certInfo.keyId,
          certPrincipals: certInfo.validPrincipals,
          certValidAfter: certInfo.validAfter,
          certValidBefore: certInfo.validBefore,
          certCaFingerprint: certInfo.caFingerprintSha256,
          createdMs: nowMs,
        ),
      );

      if (_knownHostLine.isNotEmpty) {
        await client.addKnownHost(line: _knownHostLine);
      }

      const machineId = 'avd-host-hc';
      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: machineId,
          name: 'Local Isolated Core',
          host: _sshHost,
          port: _sshPort,
          username: _sshUser,
          credentialSlotId: slotId,
          herdrCoreBin: _herdrCoreBin.isEmpty ? null : _herdrCoreBin,
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: nowMs,
          updatedMs: nowMs,
        ),
      );

      // Open Machines screen & screenshot real OpenSSH CA cert badge + profile.
      await tester.tap(find.text('Connect a machine'));
      await _settleFrames(tester, count: 8);
      await _captureShot(tester, '08_machines_ca_cert');
      await _popTopRoute(tester);

      // Dial real SSH + CA cert -> herdr-core connect!
      await controller.connectMachineWithVault(machineId);

      // Wait up to 20s for live snapshot with real isolated herdr-core spaces & pi/codex terminals.
      var connected = false;
      String lastDiag = 'no snapshot';
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        final snap = controller.snapshot;
        if (snap != null) {
          final m = snap.machines
              .where((x) => x.machineId == machineId)
              .firstOrNull;
          lastDiag =
              'state=${m?.state} hint=${m?.hintKind}:${m?.hintLabel} spaces=${snap.spaces.length} '
              'hkPrompt=${controller.currentHostKeyPrompt?.failureReason} '
              'authPrompt=${controller.currentAuthPrompt?.kind}';
          if (m != null &&
              m.state == FfiMachineConnectionState.connected &&
              snap.spaces.isNotEmpty) {
            connected = true;
            break;
          }
        }
      }
      expect(
        connected,
        isTrue,
        reason:
            'Failed to connect AVD to host isolated herdr-core over SSH CA ($lastDiag)',
      );
      await _settleFrames(tester, count: 8);

      // Switch to Spaces tab & screenshot live connected isolated herdr-core (vt-showcase, pi, codex).
      await tester.tap(find.text('Spaces').last);
      await _settleFrames(tester, count: 8);
      await _captureShot(tester, '09_live_herdr_core_pi_codex');

      // Tap into the live Space (Level 1 -> Level 2 Tabs -> Level 3 Overview -> Level 4 Terminal).
      final liveSnap = controller.snapshot!;
      final firstSpace = liveSnap.spaces.first;
      final firstTab = firstSpace.tabs.first;
      final firstPane = firstTab.panes.first;
      final addr = firstPane.terminalAddr!;
      await client.setActivePane(paneId: firstPane.id);
      if (find.text(firstSpace.name).evaluate().isNotEmpty) {
        await tester.tap(find.text(firstSpace.name).first);
      } else if (find.textContaining(firstSpace.folder).evaluate().isNotEmpty) {
        await tester.tap(find.textContaining(firstSpace.folder).first);
      }
      await _settleFrames(tester, count: 8);
      await _captureShot(tester, '09b_live_space_tabs');

      // Tap first Tab row at Level 2 to enter Pane Overview (Level 3).
      final tabRowFinder = find.byKey(Key('space-tab-row-${firstTab.id}'));
      if (tabRowFinder.evaluate().isNotEmpty) {
        await tester.tap(tabRowFinder.first);
        await _settleFrames(tester, count: 10);
      }
      // Tap the first live pane thumbnail card to enter Terminal (Level 4).
      if (find.byType(TerminalScreen).evaluate().isEmpty &&
          find.byType(TerminalCanvasView).evaluate().isNotEmpty) {
        await tester.tap(find.byType(TerminalCanvasView).first);
        await _settleFrames(tester, count: 12);
      }
      expect(find.byType(TerminalScreen), findsOneWidget);

      // Send real text via terminal.send (echo + pi/codex version check) and screenshot real live VT!
      await client.sendTerminalText(
        machineId: machineId,
        terminalAddr: addr,
        text: 'echo "AVD_LIVE_OK 中文测试" && pi --version && codex --version',
      );
      await _settleFrames(tester, count: 16);
      await _captureShot(tester, '10_live_terminal_ghostty_vt');

      // Verify Remote Files & Changes Diff against real host temporary git repo!
      if (_repoPath.isNotEmpty) {
        final repoStatus = await client.getRepoStatus(
          machineId: machineId,
          cwd: _repoPath,
        );
        expect(repoStatus.branch, isNotEmpty);
        expect(repoStatus.files, isNotEmpty);

        final listing = await client.listRemoteDirectory(
          machineId: machineId,
          root: _repoPath,
          relPath: '',
          totalSoFar: 0,
        );
        expect(listing.entries, isNotEmpty);

        // Open real RemoteChangesSheet & capture diff screenshot!
        final navState = tester.state<NavigatorState>(find.byType(Navigator).first);
        navState.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: SafeArea(
                child: RemoteChangesSheet(
                  controller: controller,
                  machineId: machineId,
                  repoPath: _repoPath,
                ),
              ),
            ),
          ),
        );
        await _settleFrames(tester, count: 10);
        // Tap first changed file to display real unified diff.
        final firstChanged = repoStatus.files.first.path;
        if (find.text(firstChanged).evaluate().isNotEmpty) {
          await tester.tap(find.text(firstChanged).first);
          await _settleFrames(tester, count: 10);
        }
        await _captureShot(tester, '10b_live_remote_diff_commit');
        navState.pop();
        await _settleFrames(tester, count: 4);

        // Also smoke-check RemoteFilesSheet live render.
        navState.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              body: SafeArea(
                child: RemoteFilesSheet(
                  controller: controller,
                  machineId: machineId,
                  rootPath: _repoPath,
                ),
              ),
            ),
          ),
        );
        await _settleFrames(tester, count: 8);
        navState.pop();
        await _settleFrames(tester, count: 4);
      }

      await client.disconnectMachine(machineId: machineId);
    }

    await controller.shutdown();
    controller.dispose();
  });
}

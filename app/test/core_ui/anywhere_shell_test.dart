import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/anywhere_router.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/features/jump_palette/jump_palette_sheet.dart';
import 'package:anywhere/features/machines/host_key_prompt_dialog.dart';
import 'package:anywhere/features/machines/machines_manager_screen.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/features/settings/settings_screen.dart';
import 'package:anywhere/features/shell/anywhere_shell.dart';
import 'package:anywhere/features/shell/connection_prompts.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:anywhere/ui/anywhere_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'AnywhereShell renders editorial welcome onboarding, opens Machines screen, and toggles Demo mode',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: false);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: AnywhereShell(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Editorial welcome: small wordmark emblem, headline, primary + text CTAs.
      expect(find.byKey(const Key('welcome-emblem')), findsOneWidget);
      expect(tester.getSize(find.byKey(const Key('welcome-emblem'))), const Size(28, 28));
      expect(find.text('Your agents,\nwherever you are.'), findsOneWidget);
      expect(find.text('anywhere'), findsOneWidget);
      expect(find.text('Connect a machine'), findsOneWidget);
      expect(find.text('Try the demo'), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

      // Real AnywhereRouter opens MachinesManagerScreen and returns cleanly.
      await tester.tap(find.text('Connect a machine'));
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsNothing);

      await tester.tap(find.text('Try the demo'));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isTrue);
      expect(find.byKey(const Key('demo-mode-chip')), findsOneWidget);

      await tester.tap(find.byKey(const Key('demo-mode-chip')));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isFalse);
      expect(find.text('Try the demo'), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Compact Portrait (<720dp) shows the Inbox/Spaces header and Jump pill, opens Space Overview and full-bleed Terminal (>=78% height), and handles Floating Alert Banner',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: AnywhereShell(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Typographic Inbox / Spaces / Machines header and a floating Jump pill; no bottom nav.
      expect(find.byKey(const Key('compact-header')), findsOneWidget);
      expect(find.byKey(const Key('nav-tab-machines')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const Key('nav-tab-inbox'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getRect(find.byKey(const Key('nav-tab-spaces'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getRect(find.byKey(const Key('nav-tab-machines'))).height,
        greaterThanOrEqualTo(48),
      );
      expect(find.byKey(const Key('bottom-nav-bar')), findsNothing);
      final pill = tester.getRect(find.byKey(const Key('jump-pill')));
      expect(pill.height, greaterThanOrEqualTo(48));
      expect(pill.bottom, greaterThan(844 * 0.85));
      expect(find.byType(BackdropFilter), findsNothing);

      // Horizontal swipes stay with the rows (pin / interrupt), not the pages.
      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('lumen-api'), findsNothing);

      // Tapping Machines shows the embedded manager with header Refresh and hides Jump pill.
      await tester.tap(find.byKey(const Key('nav-tab-machines')));
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.byKey(const Key('machines-tab-refresh')), findsOneWidget);
      expect(find.byTooltip('Refresh machines and readiness'), findsOneWidget);
      expect(find.byKey(const Key('jump-pill')), findsNothing);
      expect(find.text('demo-studio'), findsOneWidget);

      await client.upsertSshProfile(
        record: FfiSshProfileRecord(
          id: 'p-refresh-check',
          name: 'fresh-box',
          host: 'fresh.internal',
          port: 22,
          username: 'dev',
          hcSession: 'default',
          remoteOs: FfiRemoteOs.unix,
          enabled: true,
          createdMs: BigInt.from(1),
          updatedMs: BigInt.from(1),
        ),
      );
      await tester.tap(find.byKey(const Key('machines-tab-refresh')));
      await tester.pumpAndSettle();
      expect(find.text('fresh-box'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('nav-tab-spaces')));
      await tester.pumpAndSettle();
      expect(find.text('lumen-api'), findsOneWidget);
      expect(find.byKey(const Key('jump-pill')), findsOneWidget);

      // AnywhereRouter.openMachines switches directly to the Machines tab in compact mode.
      final shellCtx = tester.element(find.byKey(const Key('compact-header')));
      await AnywhereRouter.of(shellCtx).openMachines(shellCtx);
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsOneWidget);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.byKey(const Key('jump-pill')), findsNothing);

      await tester.tap(find.byKey(const Key('nav-tab-spaces')));
      await tester.pumpAndSettle();
      expect(find.text('lumen-api'), findsOneWidget);

      // Tapping a Space opens its Pane Overview directly; Back returns to Spaces.
      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(find.byType(PaneOverviewView), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(PaneOverviewView), findsNothing);
      expect(find.text('lumen-api'), findsOneWidget);

      // Emit a live Alert -> Floating capsule alert pill jumps to terminal on tap.
      client.emitAlert(
        FfiAlertEvent(
          kind: FfiAlertKind.blocked,
          machineId: FakeAnywhereClient.demoMachineId,
          spaceId: '${FakeAnywhereClient.demoMachineId}/s-lumen',
          tabId: '${FakeAnywhereClient.demoMachineId}/tb-retry',
          terminalAddr: 't1',
          qualifiedTerminal: '${FakeAnywhereClient.demoMachineId}/t1',
          turn: BigInt.from(2),
          title: 'Flaky test',
          body: 'Waiting for permission',
          timestampMs: BigInt.from(5_000),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('floating-alert-banner')), findsOneWidget);
      expect(
        find.textContaining('needs you', findRichText: true),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('floating-alert-banner')));
      await tester.pumpAndSettle();

      // Now in full-bleed Terminal view: shell chrome hidden, canvas >= 78% height.
      expect(find.byType(TerminalScreen), findsOneWidget);
      expect(find.byKey(const Key('jump-pill')), findsNothing);
      final canvasSize = tester.getSize(find.byType(TerminalCanvasLeaf));
      expect(canvasSize.height / 844.0, greaterThanOrEqualTo(0.78));

      // Open Multi-Pane Overview from Terminal Header PaneMapIcon button.
      await tester.tap(find.byTooltip('Multi-pane overview'));
      await tester.pumpAndSettle();
      expect(find.byType(PaneOverviewView), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(TerminalScreen), findsOneWidget);

      // Back button returns cleanly to Inbox/Spaces with the shell header.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compact-header')), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Expanded Foldable/Tablet (>=720dp) renders toggleable 272dp sidebar, routes directly to Settings/Machines/Jump, and mounts HostKey/Auth dialogs directly',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      tester.view.physicalSize = const Size(960, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: ConnectionPrompts(controller: controller, child: child!),
          ),
          home: AnywhereShell(controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // Persistent 272dp left sidebar + right active TerminalScreen.
      final railFinder = find.byKey(const Key('expanded-left-rail'));
      expect(railFinder, findsOneWidget);
      expect(tester.getSize(railFinder).width, 272.0);
      expect(find.byType(TerminalScreen), findsOneWidget);
      expect(find.byKey(const Key('bottom-nav-bar')), findsNothing);
      expect(find.byType(SpaceIdentityTile), findsWidgets);

      // Tapping a Space in sidebar drills into its Tabs and opens Space Overview on the right.
      await tester.tap(find.text('lumen-api').first);
      await tester.pumpAndSettle();
      expect(find.byType(PaneOverviewView), findsOneWidget);
      expect(find.byTooltip('Back to Spaces'), findsOneWidget);
      expect(find.text('agents').first, findsOneWidget);

      // Tapping a Tab in sidebar drills into its Panes; tapping Back unwinds cleanly.
      await tester.tap(
        find.descendant(
          of: railFinder,
          matching: find.text('agents'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to Tabs'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to Tabs'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to Spaces'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to Spaces'));
      await tester.pumpAndSettle();

      // Toggle sidebar collapses and restores the 272dp sidebar.
      await tester.tap(find.byTooltip('Toggle sidebar'));
      await tester.pumpAndSettle();
      expect(railFinder, findsNothing);

      await tester.tap(find.byTooltip('Toggle sidebar'));
      await tester.pumpAndSettle();
      expect(railFinder, findsOneWidget);

      // Flat footer rows route directly to SettingsScreen and MachinesManagerScreen.
      await tester.tap(find.text('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);

      await tester.tap(find.text('Add machine'));
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(MachinesManagerScreen), findsNothing);

      // Jump button in sidebar opens JumpPaletteSheet directly.
      await tester.tap(find.byTooltip('Jump and search'));
      await tester.pumpAndSettle();
      expect(find.byType(JumpPaletteSheet), findsOneWidget);
      Navigator.of(tester.element(find.byType(JumpPaletteSheet))).pop();
      await tester.pumpAndSettle();

      // Emit unknown Host Key prompt -> full HostKeyPromptDialog resolves decision.
      client.emitHostKeyPrompt(
        const FfiHostKeyPrompt(
          requestId: 'hk-shell-1',
          machineId: 'prod-1',
          hop: FfiHopKind.target,
          host: 'prod.internal',
          port: 22,
          keyType: 'ssh-ed25519',
          fingerprintSha256: 'SHA256:TestKeyFingerprint',
          publicKeyOpenssh: 'ssh-ed25519 AAAA...',
          failureReason: FfiHostKeyFailureReason.unknown,
          expectedFingerprints: <String>[],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HostKeyPromptDialog), findsOneWidget);
      expect(find.text('Verify Host Key'), findsOneWidget);
      await tester.tap(find.text('Accept & Trust'));
      await tester.pumpAndSettle();
      expect(
        client.resolvedHostKeys['hk-shell-1'],
        FfiHostKeyDecision.acceptAndTrust,
      );

      // Emit revoked Host Key prompt -> Accept buttons locked out; only Reject active.
      client.emitHostKeyPrompt(
        const FfiHostKeyPrompt(
          requestId: 'hk-shell-revoked',
          machineId: 'prod-1',
          hop: FfiHopKind.target,
          host: 'prod.internal',
          port: 22,
          keyType: 'ssh-ed25519',
          fingerprintSha256: 'SHA256:RevokedKeyFingerprint',
          publicKeyOpenssh: 'ssh-ed25519 AAAA...',
          failureReason: FfiHostKeyFailureReason.revoked,
          expectedFingerprints: <String>[],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HostKeyPromptDialog), findsOneWidget);
      expect(find.text('Host key is revoked'), findsOneWidget);
      final acceptTrustBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('hk-accept-trust')),
      );
      final acceptOnceBtn = tester.widget<OutlinedButton>(
        find.byKey(const ValueKey<String>('hk-accept-once')),
      );
      expect(acceptTrustBtn.onPressed, isNull);
      expect(acceptOnceBtn.onPressed, isNull);
      await tester.tap(find.byKey(const ValueKey<String>('hk-reject')));
      await tester.pumpAndSettle();
      expect(
        client.resolvedHostKeys['hk-shell-revoked'],
        FfiHostKeyDecision.reject,
      );

      // Emit Auth prompt -> full AuthPromptDialog submits answer without popping shell.
      client.emitAuthPrompt(
        const FfiAuthPrompt(
          requestId: 'auth-shell-1',
          machineId: 'prod-1',
          hop: FfiHopKind.target,
          host: 'prod.internal',
          username: 'dev',
          kind: FfiAuthPromptKind.keyboardInteractive,
          title: 'Two-Factor Auth',
          instructions: 'Enter verification code',
          fields: <FfiAuthPromptField>[
            FfiAuthPromptField(prompt: 'One-time code', echo: false),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Two-Factor Auth'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '654321');
      await tester.tap(find.text('Authenticate'));
      await tester.pumpAndSettle();
      expect(
        client.resolvedAuthPrompts['auth-shell-1']?.answers,
        <String>['654321'],
      );
      expect(find.byType(AnywhereShell), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Dark and light themes render cleanly without overflow under reduced motion',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in AnywhereThemePreset.values) {
        final client = FakeAnywhereClient(startWithDemoData: true);
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAnywhereTheme(preset),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: AnywhereShell(controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.backgroundColor, AnywhereTokens.forPreset(preset).bgCanvas);
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  testWidgets(
    'Small phone (360dp) with 1.3x system text scale renders Welcome, Inbox, Spaces, Overview, and Terminal without overflow across dark and light themes',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in const <AnywhereThemePreset>[
        AnywhereThemePreset.graphite,
        AnywhereThemePreset.paper,
      ]) {
        final client = FakeAnywhereClient(startWithDemoData: false);
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAnywhereTheme(preset),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: true,
                textScaler: const TextScaler.linear(1.3),
              ),
              child: child!,
            ),
            home: AnywhereShell(controller: controller),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Try the demo'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('compact-header')), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('nav-tab-machines')));
        await tester.pumpAndSettle();
        expect(find.byType(MachinesManagerScreen), findsOneWidget);
        expect(
          tester.getRect(find.byKey(const Key('nav-tab-machines'))).height,
          greaterThanOrEqualTo(48),
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('nav-tab-spaces')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('lumen-api'));
        await tester.pumpAndSettle();
        expect(find.byType(PaneOverviewView), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Claude Code'));
        await tester.pumpAndSettle();
        expect(find.byType(TerminalScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

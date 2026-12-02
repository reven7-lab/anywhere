import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/app_routes.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/features/overview/pane_overview_view.dart';
import 'package:anywhere/features/shell/anywhere_shell.dart';
import 'package:anywhere/terminal/terminal_canvas.dart';
import 'package:anywhere/terminal/terminal_screen.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'AnywhereShell renders empty welcome onboarding, Try the demo, and Demo Mode exit',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: false);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var machinesOpened = false;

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
          home: AnywhereShell(
            controller: controller,
            delegates: AnywhereExtendedDelegates(
              openMachines: (_) async => machinesOpened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty welcome state offers Connect a machine & Try the demo.
      expect(find.text('Connect a machine'), findsOneWidget);
      expect(find.text('Try the demo'), findsOneWidget);

      await tester.tap(find.text('Connect a machine'));
      await tester.pump();
      expect(machinesOpened, isTrue);

      await tester.tap(find.text('Try the demo'));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isTrue);
      expect(find.text('Demo Mode'), findsOneWidget);
      expect(find.text('Exit demo'), findsOneWidget);

      await tester.tap(find.text('Exit demo'));
      await tester.pumpAndSettle();
      expect(controller.snapshot!.demoMode, isFalse);
      expect(find.text('Try the demo'), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Compact Portrait (<720dp) shows Twin-Pill nav, enters full-bleed Terminal (>=78% height), and handles Floating Alert Banner',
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

      // Floating Twin-Pill nav switches between Inbox and Spaces.
      expect(find.byKey(const Key('twin-pill-nav')), findsOneWidget);
      await tester.tap(find.byKey(const Key('nav-pill-spaces')));
      await tester.pumpAndSettle();
      expect(find.text('lumen-api'), findsOneWidget);

      // Emit a live Alert -> Floating Glass Alert Banner slides in and jumps to terminal on tap.
      client.emitAlert(
        FfiAlertEvent(
          kind: FfiAlertKind.blocked,
          machineId: FakeAnywhereClient.demoMachineId,
          spaceId: '${FakeAnywhereClient.demoMachineId}/s-lumen',
          tabId: '${FakeAnywhereClient.demoMachineId}/tb-retry',
          terminalAddr: 't1',
          qualifiedTerminal: '${FakeAnywhereClient.demoMachineId}/t1',
          turn: BigInt.from(2),
          title: 'Approve edit to src/retry.py',
          body: 'Waiting for permission',
          timestampMs: BigInt.from(5_000),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('floating-alert-banner')), findsOneWidget);

      await tester.tap(find.byKey(const Key('floating-alert-banner')));
      await tester.pumpAndSettle();

      // Now in full-bleed Terminal view: Twin-Pill hidden, canvas >= 78% of screen height.
      expect(find.byType(TerminalScreen), findsOneWidget);
      expect(find.byKey(const Key('twin-pill-nav')), findsNothing);
      final canvasSize = tester.getSize(find.byType(TerminalCanvasLeaf));
      expect(canvasSize.height / 844.0, greaterThanOrEqualTo(0.78));

      // Open Multi-Pane Overview from Terminal Header map button.
      await tester.tap(find.byTooltip('Multi-pane overview'));
      await tester.pumpAndSettle();
      expect(find.byType(PaneOverviewView), findsOneWidget);

      await tester.tap(find.byTooltip('Close overview'));
      await tester.pumpAndSettle();
      expect(find.byType(TerminalScreen), findsOneWidget);

      // Back button returns cleanly to Inbox/Spaces with Twin-Pill nav.
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('twin-pill-nav')), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Expanded Foldable/Tablet (>=720dp) renders persistent 304dp dual-zone rail beside Terminal canvas and handles HostKey/Auth modals',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var settingsOpened = false;
      var machinesOpened = false;

      tester.view.physicalSize = const Size(960, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.ink),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: AnywhereShell(
            controller: controller,
            delegates: AnywhereExtendedDelegates(
              openSettings: (_) async => settingsOpened = true,
              openMachines: (_) async => machinesOpened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Persistent 304dp left dual-zone rail + right active TerminalScreen.
      final railFinder = find.byKey(const Key('expanded-left-rail'));
      expect(railFinder, findsOneWidget);
      expect(tester.getSize(railFinder).width, 304.0);
      expect(find.byKey(const Key('rail-active-accent')), findsAtLeastNWidgets(1));
      expect(find.byType(TerminalScreen), findsOneWidget);
      expect(find.byKey(const Key('twin-pill-nav')), findsNothing);

      // Footer buttons open Settings and Machines.
      await tester.tap(find.text('Settings'));
      await tester.tap(find.text('Add machine'));
      await tester.pump();
      expect(settingsOpened, isTrue);
      expect(machinesOpened, isTrue);

      // Emit Host Key prompt -> fallback modal resolves decision.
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
      expect(find.text('Verify Host Key'), findsOneWidget);
      await tester.tap(find.text('Accept & Trust'));
      await tester.pumpAndSettle();
      expect(
        client.resolvedHostKeys['hk-shell-1'],
        FfiHostKeyDecision.acceptAndTrust,
      );

      // Emit Auth prompt -> fallback modal submits answer.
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

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'All four theme presets (Graphite, Ink, Moss, Paper) render cleanly without overflow under reduced motion',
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
    'Small phone (360dp) with 1.3x system text scale renders Inbox, Spaces, and Terminal without overflow',
    (WidgetTester tester) async {
      final client = FakeAnywhereClient(startWithDemoData: true);
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.paper),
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

      await tester.tap(find.byKey(const Key('nav-pill-spaces')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('lumen-api'));
      await tester.pumpAndSettle();
      expect(find.byType(TerminalScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'Welcome onboarding shows capability strip and Mica backdrop across dark and light themes at 360dp 1.3x scale, and Twin-Pill nav uses Acrylic blur',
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

        expect(find.text('Direct & 1-Hop SSH'), findsOneWidget);
        expect(find.text('OpenSSH CA'), findsOneWidget);
        expect(find.text('libghostty-vt'), findsOneWidget);
        expect(find.byKey(const Key('mica-ambient-backdrop')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('mica-ambient-backdrop')),
            matching: find.byType(DecoratedBox),
          ),
          findsWidgets,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('mica-ambient-backdrop')),
            matching: find.byType(RepaintBoundary),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Try the demo'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('demo-mode-banner')), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const Key('demo-mode-banner'))).height,
          inInclusiveRange(48.0, 52.0),
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('twin-pill-nav')),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/extended_delegates.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

void main() {
  late TestAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = TestAnywhereClient(startWithDemoData: true);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  testWidgets(
    'createAnywhereExtendedDelegates wires every sheet, screen, and security modal',
    (WidgetTester tester) async {
      await controller.initialize(dbPath: ':memory:');
      await tester.pump();

      final delegates = createAnywhereExtendedDelegates(
        controller: controller,
        onOpenTerminalView: () {},
      );

      expect(delegates.openJumpAndPalette, isNotNull);
      expect(delegates.openNewMenu, isNotNull);
      expect(delegates.openFiles, isNotNull);
      expect(delegates.openChanges, isNotNull);
      expect(delegates.openWorktreeManager, isNotNull);
      expect(delegates.openMachines, isNotNull);
      expect(delegates.openSettings, isNotNull);
      expect(delegates.buildHostKeyPromptModal, isNotNull);
      expect(delegates.buildAuthPromptModal, isNotNull);

      late BuildContext hostContext;
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          disableAnimations: true,
          child: Builder(
            builder: (BuildContext context) {
              hostContext = context;
              return const Center(child: Text('Root Host'));
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Open Jump & Command Palette modal sheet
      final jumpFuture = delegates.openJumpAndPalette!(
        hostContext,
        startInPaletteMode: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Command Palette'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await jumpFuture;

      // 2. Open New Terminal / Agent sheet
      final newFuture = delegates.openNewMenu!(
        hostContext,
        machineId: 'demo-studio',
        spaceId: 'demo-studio/s-lumen',
        cwd: '/home/demo/lumen-api',
      );
      await tester.pumpAndSettle();
      expect(find.text('New Terminal / Agent'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await newFuture;

      // 3. Open Remote Files sheet
      final filesFuture = delegates.openFiles!(
        hostContext,
        machineId: 'demo-studio',
        rootPath: '/home/demo/lumen-api',
      );
      await tester.pumpAndSettle();
      expect(find.text('Remote Files'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await filesFuture;

      // 4. Open Remote Changes sheet
      final changesFuture = delegates.openChanges!(
        hostContext,
        machineId: 'demo-studio',
        repoPath: '/home/demo/lumen-api',
      );
      await tester.pumpAndSettle();
      expect(find.text('Remote Changes'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await changesFuture;

      // 5. Open Worktree Manager sheet
      final wtFuture = delegates.openWorktreeManager!(
        hostContext,
        machineId: 'demo-studio',
        repoPath: '/home/demo/lumen-api',
        spaceId: 'demo-studio/s-lumen',
      );
      await tester.pumpAndSettle();
      expect(find.text('Git Worktrees'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await wtFuture;

      // 6. Push Machines Manager screen
      final machinesFuture = delegates.openMachines!(hostContext);
      await tester.pumpAndSettle();
      expect(find.text('Machines & SSH'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await machinesFuture;

      // 7. Push Settings screen
      final settingsFuture = delegates.openSettings!(hostContext);
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      Navigator.of(hostContext).pop();
      await tester.pumpAndSettle();
      await settingsFuture;

      // 8. Build HostKey & Auth prompt modals
      final hkWidget = delegates.buildHostKeyPromptModal!(
        hostContext,
        const FfiHostKeyPrompt(
          requestId: 'hk-w',
          machineId: 'demo-studio',
          hop: FfiHopKind.target,
          host: 'example.test',
          port: 22,
          keyType: 'ssh-ed25519',
          fingerprintSha256: 'SHA256:Test',
          publicKeyOpenssh: 'ssh-ed25519 AAAA',
          failureReason: FfiHostKeyFailureReason.unknown,
          expectedFingerprints: <String>[],
        ),
      );
      expect(hkWidget, isA<HostKeyPromptDialog>());

      final authWidget = delegates.buildAuthPromptModal!(
        hostContext,
        const FfiAuthPrompt(
          requestId: 'auth-w',
          machineId: 'demo-studio',
          hop: FfiHopKind.target,
          host: 'example.test',
          username: 'dev',
          kind: FfiAuthPromptKind.password,
          title: 'Password',
          instructions: '',
          fields: <FfiAuthPromptField>[],
        ),
      );
      expect(authWidget, isA<AuthPromptDialog>());
    },
  );

  testWidgets(
    'settings, machines, and extended sheets render cleanly across all four theme presets on compact and expanded layouts',
    (WidgetTester tester) async {
      await controller.initialize(dbPath: ':memory:');
      await tester.pump();

      for (final preset in AnywhereThemePreset.values) {
        await client.updatePreferences(
          prefs: controller.snapshot!.preferences.copyWith(
            themePreset: preset.toFfi(),
          ),
        );
        await tester.pump();

        for (final size in const <Size>[Size(390, 844), Size(840, 900)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            buildTestHost(
              controller: controller,
              mediaSize: size,
              disableAnimations: true,
              child: SettingsScreen(
                key: ValueKey<String>('s-${preset.name}-${size.width}'),
                controller: controller,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Settings'), findsOneWidget);

          await tester.pumpWidget(
            buildTestHost(
              controller: controller,
              mediaSize: size,
              disableAnimations: true,
              child: MachinesManagerScreen(
                key: ValueKey<String>('m-${preset.name}-${size.width}'),
                controller: controller,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Machines & SSH'), findsOneWidget);

          await tester.pumpWidget(
            buildTestHost(
              controller: controller,
              mediaSize: size,
              disableAnimations: true,
              child: JumpPaletteSheet(
                key: ValueKey<String>('j-${preset.name}-${size.width}'),
                controller: controller,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Global Jump'), findsOneWidget);
        }
      }
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}

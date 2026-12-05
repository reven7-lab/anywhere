import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/code_git/remote_changes_sheet.dart';
import 'package:anywhere/features/jump_palette/jump_palette_sheet.dart';
import 'package:anywhere/features/new_menu/new_terminal_menu_sheet.dart';
import 'package:anywhere/features/worktree/worktree_manager_sheet.dart';
import 'package:anywhere/l10n/l10n.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

class _PromptRecordingVault extends InMemoryCredentialVault {
  final List<String?> prompts = <String?>[];

  @override
  Future<CredentialSecretPayload?> readSecret(
    String slotId, {
    String? biometricPromptTitle,
  }) {
    prompts.add(biometricPromptTitle);
    return super.readSecret(slotId, biometricPromptTitle: biometricPromptTitle);
  }
}

void main() {
  late FakeAnywhereClient client;
  late PlatformServices platform;
  late AnywhereController controller;

  setUp(() {
    client = FakeAnywhereClient(startWithDemoData: true);
    platform = PlatformServices.fake();
    controller = AnywhereController(client: client, platform: platform);
  });

  tearDown(() async {
    controller.dispose();
    await platform.dispose();
    await client.dispose();
  });

  /// Pumps [child] in Chinese on a 360dp-wide phone with 1.3x text.
  Future<void> pumpZh(WidgetTester tester, Widget child) async {
    await controller.initialize(dbPath: ':memory:');
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('zh'),
        localizationsDelegates: anywhereLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.3),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Jump palette reads in Chinese in both modes without overflow', (
    tester,
  ) async {
    await pumpZh(tester, JumpPaletteSheet(controller: controller));

    expect(find.text('跳转到终端…'), findsOneWidget);
    expect(find.text('匹配结果'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey<String>('palette-mode-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('搜索命令…'), findsOneWidget);
    expect(find.text('命令'), findsOneWidget);
    expect(find.text('放大终端'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('New terminal menu reads in Chinese without overflow', (
    tester,
  ) async {
    await pumpZh(
      tester,
      NewTerminalMenuSheet(
        controller: controller,
        machineId: 'demo-studio',
        spaceId: 'demo-studio/s-lumen',
        cwd: '/home/demo/lumen-api',
      ),
    );

    expect(find.text('新建终端 / Agent'), findsOneWidget);
    expect(find.text('选择要启动的内容'), findsOneWidget);
    // The launch list only appears after the single start entry is used.
    expect(find.text('默认 Shell（终端）'), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey<String>('new-menu-start-btn')));
    await tester.pumpAndSettle();
    expect(find.text('默认 Shell（终端）'), findsOneWidget);
    final backRect = tester.getRect(
      find.byKey(const ValueKey<String>('new-menu-back-btn')),
    );
    final titleRect = tester.getRect(find.text('新建终端 / Agent'));
    expect(backRect.left, lessThan(titleRect.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Worktree manager reads in Chinese without overflow', (
    tester,
  ) async {
    client.worktreesOverride = <FfiWorktreeInfo>[
      FfiWorktreeInfo(
        path: '/home/demo/lumen-api',
        branch: 'main',
        isMain: true,
        committedAtUnix: BigInt.from(1_760_000_000),
      ),
      FfiWorktreeInfo(
        path: '/home/demo/.herdr/worktrees/lumen-api/existing',
        branch: 'feat/existing',
        isMain: false,
        committedAtUnix: BigInt.from(1_760_000_100),
      ),
    ];
    await pumpZh(
      tester,
      WorktreeManagerSheet(
        controller: controller,
        machineId: 'demo-studio',
        repoPath: '/home/demo/lumen-api',
        spaceId: 'demo-studio/s-lumen',
      ),
    );

    expect(find.text('Git 工作树'), findsOneWidget);
    expect(find.text('新建工作树'), findsOneWidget);
    expect(find.text('关联'), findsOneWidget);
    expect(find.text('作为空间打开'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Remote changes reads in Chinese without overflow', (
    tester,
  ) async {
    await pumpZh(
      tester,
      RemoteChangesSheet(
        controller: controller,
        machineId: 'demo-studio',
        repoPath: '/home/demo/lumen-api',
      ),
    );

    expect(find.text('远程改动'), findsOneWidget);
    expect(find.textContaining('已暂存'), findsWidgets);
    expect(find.text('全部暂存并提交'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('the key-unlock prompt follows the Chinese language preference', () async {
    final vault = _PromptRecordingVault();
    final zhPlatform = PlatformServices(
      credentialVault: vault,
      lifecycleBridge: AppLifecycleBridge(attachObserver: false),
      networkMonitor: FakeNetworkMonitor(initial: NetworkStatus.wifi),
      mediaAndClipboard: FakeMediaAndClipboardBridge(),
      soundAlertPlayer: FakeSoundAlertPlayer(),
      terminalInputDelegate: FlutterTerminalInputDelegate(),
      speechDictation: FakeSpeechDictationBridge(),
    );
    final zhClient = FakeAnywhereClient();
    final zhController = AnywhereController(
      client: zhClient,
      platform: zhPlatform,
    );
    await zhController.initialize(dbPath: ':memory:');
    await zhController.updateLocale('zh');
    await vault.writeSecret(
      'slot-target',
      const CredentialSecretPayload(privateKeyPem: 'KEY'),
    );
    await zhClient.upsertSshProfile(
      record: FfiSshProfileRecord(
        id: 'box-prod',
        name: 'Prod Box',
        host: '10.0.1.5',
        port: 22,
        username: 'dev',
        credentialSlotId: 'slot-target',
        remoteOs: FfiRemoteOs.unix,
        enabled: true,
        createdMs: BigInt.from(1),
        updatedMs: BigInt.from(1),
      ),
    );

    await zhController.connectMachineWithVault('box-prod');

    expect(vault.prompts, <String>['解锁 Prod Box 的密钥']);
    zhController.dispose();
    await zhPlatform.dispose();
    await zhClient.dispose();
  });
}

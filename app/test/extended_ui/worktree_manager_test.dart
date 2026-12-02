import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/worktree/worktree_manager_sheet.dart';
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

  Future<void> initController(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'creates a worktree with auto-slugified directory path and opens nested space',
    (WidgetTester tester) async {
      await initController(tester);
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

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: WorktreeManagerSheet(
            controller: controller,
            machineId: 'demo-studio',
            repoPath: '/home/demo/lumen-api',
            spaceId: 'demo-studio/s-lumen',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open existing linked worktree
      await tester.tap(
        find.byKey(
          const ValueKey<String>(
            'wt-open-/home/demo/.herdr/worktrees/lumen-api/existing',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(client.recordedWorktreeOpens, hasLength(1));
      expect(
        client.recordedWorktreeOpens.single.worktreePath,
        '/home/demo/.herdr/worktrees/lumen-api/existing',
      );

      // Launch New Worktree dialog and verify slug auto-fill
      await tester.tap(find.byKey(const ValueKey<String>('wt-new-btn')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey<String>('wt-branch-field')),
        'feat/Retry Policy',
      );
      await tester.pump();

      final targetField = tester.widget<TextFormField>(
        find.byKey(const ValueKey<String>('wt-target-dir-field')),
      );
      expect(
        targetField.controller?.text,
        contains('feat-retry-policy'),
      );

      await tester.enterText(
        find.byKey(const ValueKey<String>('wt-base-ref-field')),
        'main',
      );
      await tester.tap(find.byKey(const ValueKey<String>('wt-create-submit')));
      await tester.pumpAndSettle();

      expect(client.recordedWorktreeCreates, hasLength(1));
      expect(client.recordedWorktreeCreates.single.branch, 'feat/Retry Policy');
      expect(client.recordedWorktreeCreates.single.baseRef, 'main');
      // Default target directory passes the base worktree root (not double-appended <repo>/<slug>).
      expect(
        client.recordedWorktreeCreates.single.override,
        '~/.herdr/worktrees',
      );
      expect(
        controller.snapshot!.spaces.any(
          (s) => s.worktreeParentId == 'demo-studio/s-lumen' &&
              s.folder.contains('feat/Retry Policy'),
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'removal guards block normal delete on dirty tree and unpushed submodule until force confirmed, and strictly disable force remove when locked',
    (WidgetTester tester) async {
      await initController(tester);
      const dirtyPath = '/home/demo/.herdr/worktrees/lumen-api/risky';
      const lockedPath = '/home/demo/.herdr/worktrees/lumen-api/locked-wt';
      const cleanPath = '/home/demo/.herdr/worktrees/lumen-api/clean';

      client.worktreesOverride = <FfiWorktreeInfo>[
        FfiWorktreeInfo(
          path: '/home/demo/lumen-api',
          branch: 'main',
          isMain: true,
          committedAtUnix: BigInt.from(1_760_000_000),
        ),
        FfiWorktreeInfo(
          path: dirtyPath,
          branch: 'feat/risky',
          isMain: false,
          committedAtUnix: BigInt.from(1_760_000_200),
        ),
        FfiWorktreeInfo(
          path: lockedPath,
          branch: 'feat/locked',
          isMain: false,
          locked: 'CI deploy in progress',
          committedAtUnix: BigInt.from(1_760_000_250),
        ),
        FfiWorktreeInfo(
          path: cleanPath,
          branch: 'feat/clean',
          isMain: false,
          committedAtUnix: BigInt.from(1_760_000_300),
        ),
      ];
      client.removalChecksByPath = <String, FfiWorktreeRemovalCheck>{
        dirtyPath: const FfiWorktreeRemovalCheck(
          repoMain: '/home/demo/lumen-api',
          worktreeTop: dirtyPath,
          isLinked: true,
          dirty: true,
          hasSubmodules: true,
          unpushedSubmodules: <String>['vendor/proto'],
        ),
        lockedPath: const FfiWorktreeRemovalCheck(
          repoMain: '/home/demo/lumen-api',
          worktreeTop: lockedPath,
          isLinked: true,
          dirty: true,
          hasSubmodules: false,
          unpushedSubmodules: <String>[],
          locked: 'CI deploy in progress',
        ),
        cleanPath: const FfiWorktreeRemovalCheck(
          repoMain: '/home/demo/lumen-api',
          worktreeTop: cleanPath,
          isLinked: true,
          dirty: false,
          hasSubmodules: false,
          unpushedSubmodules: <String>[],
        ),
      };

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: WorktreeManagerSheet(
            controller: controller,
            machineId: 'demo-studio',
            repoPath: '/home/demo/lumen-api',
            spaceId: 'demo-studio/s-lumen',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Locked worktree strictly blocks BOTH Remove and Force Remove.
      final lockedRemoveBtn = find.byKey(
        const ValueKey<String>('wt-remove-$lockedPath'),
      );
      await tester.ensureVisible(lockedRemoveBtn);
      await tester.pumpAndSettle();
      await tester.tap(lockedRemoveBtn);
      await tester.pumpAndSettle();

      final lockedDialog = find.byType(AlertDialog);
      expect(
        find.descendant(
          of: lockedDialog,
          matching: find.textContaining('CI deploy in progress'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: lockedDialog,
          matching: find.textContaining('unlock'),
        ),
        findsWidgets,
      );
      final lockedNormalBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('wt-confirm-remove-normal')),
      );
      expect(lockedNormalBtn.onPressed, isNull);
      final lockedForceFinder = find.byKey(
        const ValueKey<String>('wt-confirm-remove-force'),
      );
      if (lockedForceFinder.evaluate().isNotEmpty) {
        final lockedForceBtn = tester.widget<FilledButton>(lockedForceFinder);
        expect(lockedForceBtn.onPressed, isNull);
      }
      expect(
        find.byKey(const ValueKey<String>('wt-force-confirm-toggle')),
        findsNothing,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(client.recordedWorktreeRemovals, isEmpty);

      // 2. Dirty + unpushed submodule (unlocked) allows Force Remove after second-step toggle.
      final dirtyRemoveBtn = find.byKey(
        const ValueKey<String>('wt-remove-$dirtyPath'),
      );
      await tester.ensureVisible(dirtyRemoveBtn);
      await tester.pumpAndSettle();
      await tester.tap(dirtyRemoveBtn);
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining('Dirty working tree'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.textContaining('vendor/proto'),
        ),
        findsOneWidget,
      );

      final normalRemoveBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('wt-confirm-remove-normal')),
      );
      expect(normalRemoveBtn.onPressed, isNull);

      final forceRemoveBefore = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('wt-confirm-remove-force')),
      );
      expect(forceRemoveBefore.onPressed, isNull);

      await tester.tap(
        find.byKey(const ValueKey<String>('wt-force-confirm-toggle')),
      );
      await tester.pumpAndSettle();

      final forceRemoveAfter = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('wt-confirm-remove-force')),
      );
      expect(forceRemoveAfter.onPressed, isNotNull);

      await tester.tap(
        find.byKey(const ValueKey<String>('wt-confirm-remove-force')),
      );
      await tester.pumpAndSettle();

      expect(client.recordedWorktreeRemovals, hasLength(1));
      expect(client.recordedWorktreeRemovals.single.worktreePath, dirtyPath);
      expect(client.recordedWorktreeRemovals.single.force, isTrue);

      // 3. Clean worktree removes via normal (non-force) delete.
      final cleanRemoveBtn = find.byKey(
        const ValueKey<String>('wt-remove-$cleanPath'),
      );
      await tester.ensureVisible(cleanRemoveBtn);
      await tester.pumpAndSettle();
      await tester.tap(cleanRemoveBtn);
      await tester.pumpAndSettle();

      final cleanNormalBtn = tester.widget<FilledButton>(
        find.byKey(const ValueKey<String>('wt-confirm-remove-normal')),
      );
      expect(cleanNormalBtn.onPressed, isNotNull);
      await tester.tap(
        find.byKey(const ValueKey<String>('wt-confirm-remove-normal')),
      );
      await tester.pumpAndSettle();

      expect(client.recordedWorktreeRemovals, hasLength(2));
      expect(client.recordedWorktreeRemovals.last.worktreePath, cleanPath);
      expect(client.recordedWorktreeRemovals.last.force, isFalse);
    },
  );
}

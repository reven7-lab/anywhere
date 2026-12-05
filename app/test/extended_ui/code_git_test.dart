import 'dart:async';

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/features/code_git/remote_changes_sheet.dart';
import 'package:anywhere/features/code_git/remote_files_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_harness.dart';

class _SlowListingClient extends FakeAnywhereClient {
  _SlowListingClient() : super(startWithDemoData: true);

  final Completer<FfiDirectoryListing> listingCompleter =
      Completer<FfiDirectoryListing>();
  final Completer<FfiRepoStatus> repoStatusCompleter =
      Completer<FfiRepoStatus>();
  String? lastOpId;

  @override
  Future<FfiDirectoryListing> listRemoteDirectory({
    String? opId,
    required String machineId,
    required String root,
    required String relPath,
    required int totalSoFar,
  }) {
    lastOpId = opId;
    return listingCompleter.future;
  }

  @override
  Future<FfiRepoStatus> getRepoStatus({
    String? opId,
    required String machineId,
    required String cwd,
  }) {
    lastOpId = opId;
    return repoStatusCompleter.future;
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

  Future<void> initController(WidgetTester tester) async {
    await controller.initialize(dbPath: ':memory:');
    await tester.pump();
  }

  testWidgets(
    'remote files lazily expands directories, shows truncation banner, previews file, and inserts path',
    (WidgetTester tester) async {
      await initController(tester);
      client.directoryListingsByRelPath = <String, FfiDirectoryListing>{
        '': const FfiDirectoryListing(
          root: '/home/demo/lumen-api',
          relPath: '',
          entries: <FfiFileEntry>[
            FfiFileEntry(name: 'src', relPath: 'src', isDir: true),
            FfiFileEntry(name: 'README.md', relPath: 'README.md', isDir: false),
          ],
          limited: true,
        ),
        'src': const FfiDirectoryListing(
          root: '/home/demo/lumen-api',
          relPath: 'src',
          entries: <FfiFileEntry>[
            FfiFileEntry(name: 'retry.py', relPath: 'src/retry.py', isDir: false),
          ],
          limited: false,
        ),
      };
      client.filePreviewsByPath = <String, FfiFilePreview>{
        '/home/demo/lumen-api/src/retry.py': const FfiFilePreview(
          path: '/home/demo/lumen-api/src/retry.py',
          language: 'py',
          isBinary: false,
          truncated: true,
          totalLines: 4,
          content: '# retry policy\nclass RetryPolicy:\n    jitter = True\n    return jitter\n',
        ),
      };

      String? insertedPath;
      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: RemoteFilesSheet(
            controller: controller,
            machineId: 'demo-studio',
            rootPath: '/home/demo/lumen-api',
            onInsertPath: (path) => insertedPath = path,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Truncation banner visible when directory cap hit
      expect(find.textContaining('truncated'), findsOneWidget);
      expect(find.text('src'), findsOneWidget);
      expect(find.text('retry.py'), findsNothing);

      // Lazily expand 'src' directory
      await tester.tap(find.byKey(const ValueKey<String>('tree-entry-src')));
      await tester.pumpAndSettle();
      expect(find.text('retry.py'), findsOneWidget);

      // Open file preview
      await tester.tap(
        find.byKey(const ValueKey<String>('tree-entry-src/retry.py')),
      );
      await tester.pumpAndSettle();

      // 400 KiB truncation notice, line numbers, and vertical gutter divider shown
      expect(find.text('Preview truncated at 400 KiB'), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('preview-line-2')), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('preview-gutter-divider-2')),
        findsOneWidget,
      );
      final rootCrumbRect = tester.getRect(
        find.byKey(const ValueKey<String>('breadcrumb-root')),
      );
      expect(rootCrumbRect.height, greaterThanOrEqualTo(48));

      // Copy path writes to clipboard
      await tester.tap(find.byKey(const ValueKey<String>('preview-copy-path')));
      await tester.pumpAndSettle();
      expect(
        (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).clipboardText,
        '/home/demo/lumen-api/src/retry.py',
      );

      // Insert path invokes callback
      await tester.tap(
        find.byKey(const ValueKey<String>('preview-insert-path')),
      );
      await tester.pumpAndSettle();
      expect(insertedPath, '/home/demo/lumen-api/src/retry.py');
    },
  );

  testWidgets('remote files opens directly to highlighted line range and supports cancel', (
    WidgetTester tester,
  ) async {
    await initController(tester);
    client.filePreviewsByPath = <String, FfiFilePreview>{
      '/home/demo/lumen-api/src/retry.py': const FfiFilePreview(
        path: '/home/demo/lumen-api/src/retry.py',
        language: 'py',
        isBinary: false,
        truncated: false,
        totalLines: 5,
        content: 'line 1\nline 2\nline 3\nline 4\nline 5\n',
      ),
    };

    await tester.pumpWidget(
      buildTestHost(
        controller: controller,
        child: RemoteFilesSheet(
          controller: controller,
          machineId: 'demo-studio',
          rootPath: '/home/demo/lumen-api',
          highlightFilePath: '/home/demo/lumen-api/src/retry.py',
          highlightLine: 3,
          highlightEndLine: 4,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('preview-line-highlighted-3')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('preview-line-highlighted-4')),
      findsOneWidget,
    );

    // Cancel active remote operation invokes cancelRemoteOp
    final slowClient = _SlowListingClient();
    final slowCtrl = AnywhereController(client: slowClient, platform: platform);
    await slowCtrl.initialize(dbPath: ':memory:');
    await tester.pump();
    await tester.pumpWidget(
      buildTestHost(
        controller: slowCtrl,
        child: RemoteFilesSheet(
          key: const ValueKey<String>('slow-remote-files'),
          controller: slowCtrl,
          machineId: 'demo-studio',
          rootPath: '/home/demo/lumen-api',
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('remote-op-cancel')));
    await tester.pump();
    expect(slowClient.cancelledRemoteOps, contains(slowClient.lastOpId));

    slowCtrl.dispose();
    await slowClient.dispose();
  });

  testWidgets(
    'remote changes renders repo status, unified diff with truncation notice, and commits all changes',
    (WidgetTester tester) async {
      await initController(tester);
      client.repoStatusOverride = const FfiRepoStatus(
        root: '/home/demo/lumen-api',
        branch: 'feat/jitter',
        ahead: 3,
        behind: 1,
        dirtyCount: 2,
        stagedCount: 1,
        unstagedCount: 1,
        untrackedCount: 1,
        hasHead: true,
        files: <FfiChangedFile>[
          FfiChangedFile(
            path: 'src/retry.py',
            status: 'M',
            staged: false,
            unstaged: true,
            untracked: false,
            additions: 18,
            deletions: 4,
            binary: false,
          ),
          FfiChangedFile(
            path: 'src/new_file.py',
            status: '?',
            staged: false,
            unstaged: false,
            untracked: true,
            additions: 12,
            deletions: 0,
            binary: false,
          ),
        ],
        limited: false,
      );
      client.fileDiffOverride = const FfiFileDiff(
        path: 'src/retry.py',
        lines: <FfiDiffLine>[
          FfiDiffLine(kind: '@', text: '@@ -10,2 +10,3 @@'),
          FfiDiffLine(kind: ' ', lineNumber: 10, text: 'def backoff():'),
          FfiDiffLine(kind: '-', lineNumber: 11, text: '    return 1'),
          FfiDiffLine(kind: '+', lineNumber: 11, text: '    return jitter()'),
        ],
        truncated: true,
        isBinary: false,
      );

      await tester.pumpWidget(
        buildTestHost(
          controller: controller,
          child: RemoteChangesSheet(
            controller: controller,
            machineId: 'demo-studio',
            repoPath: '/home/demo/lumen-api',
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Repo summary header
      expect(find.text('feat/jitter'), findsOneWidget);
      expect(find.textContaining('↑3'), findsOneWidget);
      expect(find.textContaining('↓1'), findsOneWidget);
      expect(find.text('src/retry.py'), findsOneWidget);

      // Tap changed file to view unified diff
      await tester.tap(
        find.byKey(const ValueKey<String>('changed-file-src/retry.py')),
      );
      await tester.pumpAndSettle();

      expect(find.text('@@ -10,2 +10,3 @@'), findsOneWidget);
      expect(find.textContaining('return jitter()'), findsOneWidget);
      expect(find.text('Diff truncated at 1500 lines'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('diff-gutter-divider-1')),
        findsOneWidget,
      );

      // Stage all & Commit via pinned bottom bar
      await tester.enterText(
        find.byKey(const ValueKey<String>('git-commit-message')),
        'feat: add jitter to backoff',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey<String>('git-commit-submit')),
      );
      await tester.pumpAndSettle();

      expect(client.recordedCommits, hasLength(1));
      expect(client.recordedCommits.single.message, 'feat: add jitter to backoff');
      expect(find.text('Committed 9f8e7d6'), findsOneWidget);
      expect(find.text('[main 9f8e7d6] feat: add jitter to backoff'), findsOneWidget);
    },
  );

  testWidgets(
    'RemoteChangesSheet and RemoteFilesSheet auto-cancel in-flight remote operations on dispose',
    (WidgetTester tester) async {
      final slowClient = _SlowListingClient();
      final slowCtrl = AnywhereController(client: slowClient, platform: platform);
      await slowCtrl.initialize(dbPath: ':memory:');
      await tester.pump();

      await tester.pumpWidget(
        buildTestHost(
          controller: slowCtrl,
          child: RemoteChangesSheet(
            controller: slowCtrl,
            machineId: 'demo-studio',
            repoPath: '/home/demo/lumen-api',
          ),
        ),
      );
      await tester.pump();
      final changesOpId = slowClient.lastOpId;
      expect(changesOpId, isNotNull);

      // Unmounting RemoteChangesSheet disposes its RemoteOpScope and cancels the active op.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(slowClient.cancelledRemoteOps, contains(changesOpId));

      await tester.pumpWidget(
        buildTestHost(
          controller: slowCtrl,
          child: RemoteFilesSheet(
            controller: slowCtrl,
            machineId: 'demo-studio',
            rootPath: '/home/demo/lumen-api',
          ),
        ),
      );
      await tester.pump();
      final filesOpId = slowClient.lastOpId;
      expect(filesOpId, isNotNull);

      // Unmounting RemoteFilesSheet also cancels its active op cleanly.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(slowClient.cancelledRemoteOps, contains(filesOpId));

      slowCtrl.dispose();
      await slowClient.dispose();
    },
  );

  testWidgets(
    'remote changes loading indicator does not overflow on narrow phone widths',
    (WidgetTester tester) async {
      final slowClient = _SlowListingClient();
      final slowCtrl = AnywhereController(client: slowClient, platform: platform);
      await slowCtrl.initialize(dbPath: ':memory:');
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestHost(
          controller: slowCtrl,
          mediaSize: const Size(360, 800),
          child: RemoteChangesSheet(
            controller: slowCtrl,
            machineId: 'demo-studio',
            repoPath: '/home/demo/lumen-api',
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      slowCtrl.dispose();
      await slowClient.dispose();
    },
  );
}

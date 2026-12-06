import 'dart:async';
import 'dart:typed_data';

import 'package:anywhere/core/anywhere_client.dart';
import '../support/fake_anywhere_client.dart';
import 'package:anywhere/features/shell/compose_command_suggestions.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingComposeClient extends FakeAnywhereClient {
  _RecordingComposeClient() : super(startWithDemoData: true);

  final List<String> uploadedFilenames = <String>[];
  final List<bool> recordedPastePaths = <bool>[];
  final List<(int, int)> recordedResizes = <(int, int)>[];

  @override
  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  }) async {
    uploadedFilenames.add(filename);
    recordedPastePaths.add(pastePath);
    return super.pasteTerminalImage(
      machineId: machineId,
      terminalAddr: terminalAddr,
      filename: filename,
      bytes: bytes,
      pastePath: pastePath,
    );
  }

  @override
  Future<FfiTerminalFrameDelta> resizeTerminal({
    required String machineId,
    required String terminalAddr,
    required int cols,
    required int rows,
    required int cellWidthPx,
    required int cellHeightPx,
  }) async {
    recordedResizes.add((cols, rows));
    return super.resizeTerminal(
      machineId: machineId,
      terminalAddr: terminalAddr,
      cols: cols,
      rows: rows,
      cellWidthPx: cellWidthPx,
      cellHeightPx: cellHeightPx,
    );
  }
}

void main() {
  testWidgets(
    'TactileKeyBar renders unified matte pill with swipeable pages, sticky modifiers, and trailing keyboard/compose circles without resizing PTY',
    (WidgetTester tester) async {
      final client = _RecordingComposeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var directToggled = 0;
      var composeToggled = 0;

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
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: TactileKeyBar(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                directKeyboardActive: false,
                composeOpen: false,
                onToggleDirectKeyboard: () => directToggled++,
                onToggleCompose: () => composeToggled++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('keybar-pill')), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);

      // One flat strip docked edge to edge, holding the keyboard and compose
      // buttons too (no floating capsule).
      final strip = find.byKey(const Key('keybar-strip'));
      expect(tester.getSize(strip).width, tester.view.physicalSize.width);
      for (final key in const <String>[
        'keybar-keyboard-btn',
        'keybar-compose-btn',
      ]) {
        expect(
          find.descendant(of: strip, matching: find.byKey(Key(key))),
          findsOneWidget,
        );
      }

      // Page 1: esc and ^C.
      await tester.tap(find.text('esc').first);
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['escape']);

      await tester.tap(find.text('^C').first);
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['ctrl+c']);

      // Sticky ctrl modifier combines with tab and disarms.
      await tester.tap(find.text('ctrl').first);
      await tester.pump();
      await tester.tap(find.text('tab').first);
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['ctrl+tab']);

      // Swipe pill to Page 2: arrows and Return only, with no quick-reply macros.
      await tester.drag(
        find.byKey(const Key('keybar-pageview')),
        const Offset(-240, 0),
      );
      await tester.pumpAndSettle();

      for (final macroLabel in const <String>['1', 'yes', '/clear']) {
        expect(
          find.text(macroLabel),
          findsNothing,
          reason: 'quick reply macro $macroLabel must be gone from the Key Bar',
        );
      }

      await tester.tap(find.byTooltip('Return'));
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['enter']);

      // Trailing circular keyboard and compose buttons.
      await tester.tap(find.byTooltip('Direct keyboard'));
      await tester.tap(find.byTooltip('Compose prompt'));
      await tester.pump();
      expect(directToggled, 1);
      expect(composeToggled, 1);

      expect(client.recordedResizes, isEmpty);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard restores/auto-saves drafts, pastes clipboard, uploads image thumbnails, and inserts live voice transcripts',
    (WidgetTester tester) async {
      final client = _RecordingComposeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await client.saveComposeDraft(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        text: 'Check retry backoff',
      );

      final fakeMedia =
          platform.mediaAndClipboard as FakeMediaAndClipboardBridge;
      fakeMedia.clipboardText = 'now';
      fakeMedia.nextImage = PickedFile(
        filename: 'trace.png',
        bytes: Uint8List.fromList(<int>[137, 80, 78, 71, 13, 10, 26, 10]),
        mimeType: 'image/png',
      );
      final fakeSpeech = platform.speechDictation as FakeSpeechDictationBridge;

      var closed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingComposeCard(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Draft restored and matte card has no blur filter.
      expect(find.byKey(const Key('floating-compose-card')), findsOneWidget);
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('Check retry backoff'), findsOneWidget);

      // Paste clipboard appends clipboard text.
      await tester.tap(find.byTooltip('Paste clipboard'));
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Check retry backoff now'), findsOneWidget);
      expect(find.byKey(const Key('draft-saved-label')), findsOneWidget);

      // Typing triggers debounced auto-save.
      await tester.enterText(
        find.byType(TextField),
        'Check retry backoff please',
      );
      await tester.pump(const Duration(milliseconds: 450));
      expect(
        await client.getComposeDraft(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
        ),
        'Check retry backoff please',
      );

      // Attach image -> renders 56x56 thumbnail with remove badge.
      await tester.tap(find.byTooltip('Attach image'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Remove trace.png'), findsOneWidget);

      // Start Voice Dictation -> live partial & final transcript inserted.
      await tester.tap(find.byTooltip('Voice dictation'));
      await tester.pump();
      expect(fakeSpeech.listening, isTrue);

      fakeSpeech.emitEvent(
        const SpeechDictationEvent(
          state: SpeechDictationState.listening,
          partialText: 'with jitter',
          rmsDb: 18.0,
        ),
      );
      await tester.pump();
      expect(find.text('with jitter'), findsOneWidget);

      // Simulate focus lost to microphone permission prompt or system speech dialog.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isFalse);

      fakeSpeech.emitEvent(
        const SpeechDictationEvent(
          state: SpeechDictationState.idle,
          finalText: 'with jitter tests',
          rmsDb: 0.0,
        ),
      );
      await tester.pump();
      final composeField = tester.widget<TextField>(find.byType(TextField));
      expect(composeField.focusNode!.hasFocus, isTrue);
      expect(composeField.controller!.value.composing, TextRange.empty);
      expect(
        composeField.controller!.selection,
        TextSelection.collapsed(offset: composeField.controller!.text.length),
      );

      // Submit delivers the attachment path and the text in one forced send.
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      expect(client.uploadedFilenames, <String>['trace.png']);
      expect(client.recordedPastePaths, <bool>[false]);
      expect(
        client.recordedSentTexts,
        <String>['/tmp/trace.png Check retry backoff please with jitter tests'],
      );
      expect(client.recordedSentForcedTexts, <bool>[true]);
      expect(client.recordedResizes, isEmpty);
      expect(closed, isTrue);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard and TactileKeyBar render together with 48dp touch targets across dark and light themes at 360dp 1.3x scale',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final preset in const <AnywhereThemePreset>[
        AnywhereThemePreset.graphite,
        AnywhereThemePreset.paper,
      ]) {
        final client = _RecordingComposeClient();
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');
        await client.saveComposeDraft(
          machineId: FakeAnywhereClient.demoMachineId,
          terminalAddr: 't1',
          text: 'Draft prompt',
        );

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
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    FloatingComposeCard(
                      controller: controller,
                      machineId: FakeAnywhereClient.demoMachineId,
                      terminalAddr: 't1',
                      onClose: () {},
                    ),
                    TactileKeyBar(
                      controller: controller,
                      machineId: FakeAnywhereClient.demoMachineId,
                      terminalAddr: 't1',
                      directKeyboardActive: false,
                      composeOpen: true,
                      onToggleDirectKeyboard: () {},
                      onToggleCompose: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('draft-saved-label')), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
        expect(
          tester.getSize(find.byKey(const Key('keybar-keyboard-btn'))).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(
          tester.getSize(find.byKey(const Key('keybar-compose-btn'))).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(
          tester.getSize(find.byKey(const Key('compose-send-btn'))).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );

  testWidgets(
    'FloatingComposeCard syncs remote slash and dollar commands, filters live on / and \$, inserts without sending, and supports manual resync',
    (WidgetTester tester) async {
      final client = _RecordingComposeClient()
        ..failUnmatchedDirectoryRoots = true;
      client.directoryListingsByRoot['~/.agents/skills'] =
          const FfiDirectoryListing(
            root: '/home/demo/.agents/skills',
            relPath: '',
            entries: <FfiFileEntry>[
              FfiFileEntry(name: 'wayfinder', relPath: 'wayfinder', isDir: true),
              FfiFileEntry(name: 'tdd', relPath: 'tdd', isDir: true),
            ],
            limited: false,
          );
      client.directoryListingsByRoot['/home/demo/lumen-api/.claude/commands'] =
          const FfiDirectoryListing(
            root: '/home/demo/lumen-api/.claude/commands',
            relPath: '',
            entries: <FfiFileEntry>[
              FfiFileEntry(name: 'ship.md', relPath: 'ship.md', isDir: false),
            ],
            limited: false,
          );
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');
      final catalog = ComposeCommandCatalog();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingComposeCard(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                commandCatalog: catalog,
                onClose: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Typing '/' surfaces synced slash commands (project custom + built-in).
      await tester.enterText(find.byType(TextField), '/sh');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('compose-command-suggestions')), findsOneWidget);
      expect(find.text('/ship'), findsOneWidget);

      // Tapping '/ship' completes the command with trailing space and does not send yet.
      await tester.tap(find.text('/ship'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '/ship ');
      expect(client.recordedSentTexts, isEmpty);

      // Typing '$' mid-message surfaces synced skills and preserves leading text on tap.
      await tester.enterText(find.byType(TextField), r'run $way');
      await tester.pumpAndSettle();
      expect(find.text(r'$wayfinder'), findsOneWidget);

      // Add a new remote skill and tap manual sync button to pull it live.
      client.directoryListingsByRoot['~/.agents/skills'] =
          const FfiDirectoryListing(
            root: '/home/demo/.agents/skills',
            relPath: '',
            entries: <FfiFileEntry>[
              FfiFileEntry(name: 'wayfinder', relPath: 'wayfinder', isDir: true),
              FfiFileEntry(name: 'way-extra', relPath: 'way-extra', isDir: true),
            ],
            limited: false,
          );
      await tester.tap(find.byKey(const Key('compose-commands-refresh-btn')));
      await tester.pumpAndSettle();
      expect(find.text(r'$way-extra'), findsOneWidget);

      await tester.tap(find.text(r'$way-extra'));
      await tester.pumpAndSettle();
      expect(field.controller!.text, r'run $way-extra ');
      expect(client.recordedSentTexts, isEmpty);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard keeps the draft and shows the failure when a send is refused',
    (WidgetTester tester) async {
      final client = _RefusingSendClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingComposeCard(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'approve the plan');
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('compose-send-error')), findsOneWidget);
      expect(find.textContaining('program is blocked'), findsOneWidget);
      expect(closed, isFalse);
      expect(find.text('approve the plan'), findsOneWidget);

      // Editing the draft clears the stale error banner.
      await tester.enterText(find.byType(TextField), 'approve updated');
      await tester.pump();
      expect(find.byKey(const Key('compose-send-error')), findsNothing);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard caches uploaded attachments across retries and quotes paths with spaces',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final client = _FlakyComposeClient(
        remotePath: '/Users/Jane Doe/trace.png',
        failFirstSend: true,
      );
      final platform = PlatformServices.fake();
      (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).nextImage =
          PickedFile(
            filename: 'trace.png',
            bytes: Uint8List.fromList(const <int>[137, 80, 78, 71]),
            mimeType: 'image/png',
          );
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.3),
            ),
            child: child!,
          ),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingComposeCard(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Attach image'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'inspect this');
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      final errRect = tester.getRect(find.byKey(const Key('compose-send-error')));
      expect(errRect.width, greaterThan(220));
      expect(client.uploadCount, 1);
      expect(closed, isFalse);

      // Retrying reuses the uploaded remote path instead of uploading a duplicate.
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      expect(client.uploadCount, 1);
      expect(
        client.recordedSentTexts,
        <String>["'/Users/Jane Doe/trace.png' inspect this"],
      );
      expect(closed, isTrue);
      expect(tester.takeException(), isNull);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard surfaces an error when attachment upload returns an empty path',
    (WidgetTester tester) async {
      final client = _FlakyComposeClient(remotePath: '', failFirstSend: false);
      final platform = PlatformServices.fake();
      (platform.mediaAndClipboard as FakeMediaAndClipboardBridge).nextImage =
          PickedFile(
            filename: 'trace.png',
            bytes: Uint8List.fromList(const <int>[137, 80, 78, 71]),
            mimeType: 'image/png',
          );
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingComposeCard(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                onClose: () => closed = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Attach image'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('compose-send-error')), findsOneWidget);
      expect(closed, isFalse);
      expect(find.byTooltip('Remove trace.png'), findsOneWidget);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'AnswerStrip forces blocked sends and reports refused deliveries via snackbar',
    (WidgetTester tester) async {
      final client = _RefusingSendClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: AnswerStrip(
                controller: controller,
                machineId: FakeAnywhereClient.demoMachineId,
                terminalAddr: 't1',
                onReply: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();

      expect(client.lastForce, isTrue);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('program is blocked'), findsOneWidget);
      expect(tester.takeException(), isNull);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  group('ComposeSessionController target isolation', () {
    test(
      'cancels pending debounce save on switch, ignores stale draft loads, and clears empty target text and attachments',
      () async {
        final draftAGate = Completer<String?>();
        final client = _LeakTestComposeClient(draftGates: <String, Completer<String?>>{
          'm1/t1': draftAGate,
        });
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        final session = ComposeSessionController(
          controller: controller,
          machineId: 'm1',
          terminalAddr: 't1',
          commandCatalog: ComposeCommandCatalog(),
        );

        // Slow getComposeDraft for t1 finishes AFTER switching to empty t2 -> ignored.
        session.switchTarget('m1', 't2');
        await Future<void>.delayed(Duration.zero);
        expect(session.textController.text, isEmpty);

        draftAGate.complete('stale draft for t1');
        await Future<void>.delayed(Duration.zero);
        expect(session.textController.text, isEmpty);

        // Edit t2 and attach an image, then switch to empty t3 BEFORE the 350ms debounce fires.
        session.textController.text = 'draft for t2';
        session.onTextChanged('draft for t2');
        session.addAttachment(
          PickedFile(
            filename: 'shot.png',
            bytes: Uint8List.fromList(const <int>[1, 2, 3]),
            mimeType: 'image/png',
          ),
        );
        expect(session.attachments, hasLength(1));

        session.switchTarget('m1', 't3');
        await Future<void>.delayed(const Duration(milliseconds: 420));

        expect(session.textController.text, isEmpty);
        expect(session.attachments, isEmpty);
        expect(client.savedDraftCalls.where((c) => c.addr == 't3'), isEmpty);

        session.dispose();
        controller.dispose();
        await platform.dispose();
        await client.dispose();
      },
    );

    test(
      'mid-upload switchTarget prevents delivering prior terminal attachment to the new terminal',
      () async {
        final uploadStarted = Completer<void>();
        final uploadGate = Completer<FfiPutResult>();
        final client = _LeakTestComposeClient(
          uploadStarted: uploadStarted,
          uploadGate: uploadGate,
        );
        final platform = PlatformServices.fake();
        final controller = AnywhereController(client: client, platform: platform);
        await controller.initialize(dbPath: ':memory:');

        final session = ComposeSessionController(
          controller: controller,
          machineId: 'm1',
          terminalAddr: 't1',
          commandCatalog: ComposeCommandCatalog(),
        );
        await Future<void>.delayed(Duration.zero);

        session.textController.text = 'secret for t1';
        session.addAttachment(
          PickedFile(
            filename: 'a.png',
            bytes: Uint8List.fromList(const <int>[9, 8, 7]),
            mimeType: 'image/png',
          ),
        );

        final submitFuture = session.submit();
        await uploadStarted.future.timeout(const Duration(seconds: 2));

        // Switch to t2 while t1's image upload is still in flight.
        session.switchTarget('m1', 't2');
        await Future<void>.delayed(Duration.zero);
        expect(session.attachments, isEmpty);
        expect(session.sending, isFalse);

        uploadGate.complete(
          FfiPutResult(path: '/tmp/a.png', bytes: BigInt.from(3)),
        );
        final sent = await submitFuture;
        expect(sent, isFalse);
        expect(client.sentTargets, isEmpty);
        expect(client.savedDraftCalls.where((c) => c.addr == 't2'), isEmpty);

        session.dispose();
        controller.dispose();
        await platform.dispose();
        await client.dispose();
      },
    );
  });
}

class _LeakTestComposeClient extends FakeAnywhereClient {
  _LeakTestComposeClient({
    this.draftGates = const <String, Completer<String?>>{},
    this.uploadStarted,
    this.uploadGate,
  }) : super(startWithDemoData: false);

  final Map<String, Completer<String?>> draftGates;
  final Completer<void>? uploadStarted;
  final Completer<FfiPutResult>? uploadGate;
  final List<({String machineId, String addr, String text})> savedDraftCalls =
      <({String machineId, String addr, String text})>[];
  final List<({String machineId, String addr, String text})> sentTargets =
      <({String machineId, String addr, String text})>[];

  @override
  Future<String?> getComposeDraft({
    required String machineId,
    required String terminalAddr,
  }) {
    final gate = draftGates['$machineId/$terminalAddr'];
    if (gate != null) return gate.future;
    return super.getComposeDraft(
      machineId: machineId,
      terminalAddr: terminalAddr,
    );
  }

  @override
  Future<void> saveComposeDraft({
    required String machineId,
    required String terminalAddr,
    required String text,
  }) {
    savedDraftCalls.add((machineId: machineId, addr: terminalAddr, text: text));
    return super.saveComposeDraft(
      machineId: machineId,
      terminalAddr: terminalAddr,
      text: text,
    );
  }

  @override
  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  }) {
    if (uploadGate != null) {
      if (uploadStarted != null && !uploadStarted!.isCompleted) {
        uploadStarted!.complete();
      }
      return uploadGate!.future;
    }
    return super.pasteTerminalImage(
      machineId: machineId,
      terminalAddr: terminalAddr,
      filename: filename,
      bytes: bytes,
      pastePath: pastePath,
    );
  }

  @override
  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  }) {
    sentTargets.add((machineId: machineId, addr: terminalAddr, text: text));
    return super.sendTerminalText(
      machineId: machineId,
      terminalAddr: terminalAddr,
      text: text,
      force: force,
    );
  }
}

class _FlakyComposeClient extends FakeAnywhereClient {
  _FlakyComposeClient({
    required this.remotePath,
    required this.failFirstSend,
  }) : super(startWithDemoData: true);

  final String remotePath;
  bool failFirstSend;
  int uploadCount = 0;

  @override
  Future<FfiPutResult> pasteTerminalImage({
    required String machineId,
    required String terminalAddr,
    required String filename,
    required List<int> bytes,
    required bool pastePath,
  }) async {
    uploadCount++;
    return FfiPutResult(path: remotePath, bytes: BigInt.from(bytes.length));
  }

  @override
  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  }) async {
    if (failFirstSend) {
      failFirstSend = false;
      throw Exception('temporary transport timeout');
    }
    return super.sendTerminalText(
      machineId: machineId,
      terminalAddr: terminalAddr,
      text: text,
      force: force,
    );
  }
}

class _RefusingSendClient extends FakeAnywhereClient {
  _RefusingSendClient() : super(startWithDemoData: true);

  bool? lastForce;

  @override
  Future<FfiSendResult> sendTerminalText({
    required String machineId,
    required String terminalAddr,
    required String text,
    bool force = false,
  }) async {
    lastForce = force;
    throw Exception('program is blocked: send refused without force');
  }
}

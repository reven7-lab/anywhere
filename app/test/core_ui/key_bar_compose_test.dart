import 'dart:typed_data';

import 'package:anywhere/core/anywhere_client.dart';
import 'package:anywhere/core/fake_anywhere_client.dart';
import 'package:anywhere/features/shell/key_bar_and_compose.dart';
import 'package:anywhere/theme/anywhere_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RecordingComposeClient extends FakeAnywhereClient {
  _RecordingComposeClient() : super(startWithDemoData: true);

  final List<String> uploadedFilenames = <String>[];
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
    'TactileKeyBar sends control keys and user macros via sendTerminalKeys without resizing PTY',
    (WidgetTester tester) async {
      final client = _RecordingComposeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      var directToggled = 0;
      var composeToggled = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAnywhereTheme(AnywhereThemePreset.graphite),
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

      // Control key: esc
      await tester.tap(find.text('esc').first);
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['escape']);

      // Control key: ^C
      await tester.tap(find.text('^C').first);
      await tester.pump();
      expect(client.recordedSentKeys.last, <String>['ctrl+c']);

      // Macro key: yes (from default accent macro set)
      final yesFinder = find.text('yes');
      await tester.ensureVisible(yesFinder);
      await tester.tap(yesFinder);
      await tester.pump();
      expect(client.recordedSentTexts, contains('yes'));

      // Trailing toggles (keyboard + compose)
      await tester.tap(find.byTooltip('Direct keyboard'));
      await tester.tap(find.byTooltip('Compose prompt'));
      await tester.pump();
      expect(directToggled, 1);
      expect(composeToggled, 1);

      // Zero remote PTY resize.
      expect(client.recordedResizes, isEmpty);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard restores/auto-saves drafts, uploads photo attachments, and inserts live voice transcripts',
    (WidgetTester tester) async {
      final client = _RecordingComposeClient();
      final platform = PlatformServices.fake();
      final controller = AnywhereController(client: client, platform: platform);
      await controller.initialize(dbPath: ':memory:');

      // Pre-seed a saved draft for this terminal.
      await client.saveComposeDraft(
        machineId: FakeAnywhereClient.demoMachineId,
        terminalAddr: 't1',
        text: 'Check retry backoff',
      );

      final fakeMedia =
          platform.mediaAndClipboard as FakeMediaAndClipboardBridge;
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

      // Draft was restored.
      expect(find.text('Check retry backoff'), findsOneWidget);

      // Typing triggers debounced auto-save and displays "Draft saved".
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
      expect(find.text('Draft saved'), findsOneWidget);

      // Attach a photo -> renders attachment chip with filename.
      await tester.tap(find.byTooltip('Attach photo'));
      await tester.pumpAndSettle();
      expect(find.text('trace.png'), findsOneWidget);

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

      fakeSpeech.emitEvent(
        const SpeechDictationEvent(
          state: SpeechDictationState.idle,
          finalText: 'with jitter tests',
          rmsDb: 0.0,
        ),
      );
      await tester.pump();

      // Submit uploads photo + sends composed text without resizing PTY.
      await tester.tap(find.byTooltip('Send prompt'));
      await tester.pumpAndSettle();

      expect(client.uploadedFilenames, <String>['trace.png']);
      expect(
        client.recordedSentTexts.last,
        'Check retry backoff please with jitter tests',
      );
      expect(client.recordedResizes, isEmpty);
      expect(closed, isTrue);

      controller.dispose();
      await platform.dispose();
      await client.dispose();
    },
  );

  testWidgets(
    'FloatingComposeCard uses Acrylic blur with Draft saved micro-pill and TactileKeyBar enforces 48dp touch targets across themes',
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
          text: 'Ship Fluent polish',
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
                child: TerminalBottomDeck(
                  controller: controller,
                  machineId: FakeAnywhereClient.demoMachineId,
                  terminalAddr: 't1',
                  directKeyboardActive: false,
                  composeOpen: true,
                  onToggleDirectKeyboard: () {},
                  onToggleCompose: () {},
                  onCloseCompose: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('draft-saved-pill')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(FloatingComposeCard),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byTooltip('Return')).height,
          greaterThanOrEqualTo(48.0),
        );
        expect(tester.takeException(), isNull);

        controller.dispose();
        await platform.dispose();
        await client.dispose();
      }
    },
  );
}

// Files added to a turn (D91): the composer's + adds text files for the
// models to reference. They go to every model ahead of the prompt, to the
// Distillation Model and into training, and are kept with the turn.

import 'dart:convert';

import 'package:alembra/data/consultation_json.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/consultation.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/platform/paste_image.dart';
import 'package:alembra/state/app_state.dart';
import 'package:crypto/crypto.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;
import 'workbench_test.dart' show appStateOf, pumpApp;
import 'eligible.dart';

(String, List<int>) textFile(String name, String text) => (name, utf8.encode(text));

void main() {
  group('adding files', () {
    test('takes text files and says why others were left out', () async {
      final state = await loadedState();
      final problems = await state.addPendingFiles([
        textFile('notes.md', '# Notes\nUse Drive.'),
        ('blob.bin', [0xff, 0xfe, 0x00, 0x81]),
        ('nul.txt', utf8.encode('a\u0000b')),
        ('big.log', List.filled(AppState.maxTurnFileBytes + 1, 0x61)),
      ]);
      expect(state.pendingFiles.map((f) => f.name), ['notes.md']);
      expect(problems, hasLength(3));
      expect(problems[0], 'blob.bin is not a text, PDF or image file.');
      expect(problems[1], 'nul.txt is not a text, PDF or image file.');
      expect(problems[2], contains('big.log is larger than 256 KB'));
    });

    test('a file with the same name replaces the one added', () async {
      final state = await loadedState();
      await state.addPendingFiles([textFile('a.txt', 'one')]);
      await state.addPendingFiles([textFile('a.txt', 'two')]);
      expect(state.pendingFiles, [const TurnFile(name: 'a.txt', text: 'two')]);
    });

    test('at most ten files', () async {
      final state = await loadedState();
      final problems = await state.addPendingFiles([for (var i = 0; i < 11; i++) textFile('f$i.txt', '$i')]);
      expect(state.pendingFiles, hasLength(AppState.maxTurnFiles));
      expect(problems.single, 'f10.txt was not added: a turn can have at most 10 files.');
      state.removePendingFile(state.pendingFiles.first);
      expect(state.pendingFiles, hasLength(9));
    });
  });

  group('images and PDFs (D92)', () {
    // A 1×1 PNG.
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    List<int> pdf(String text) => latin1.encode('%PDF-1.4\n1 0 obj <</Type/Page/Parent 2 0 R>> ($text) Tj\n%%EOF');

    test('an image is kept as an image, a PDF as its text', () async {
      final state = await loadedState();
      final problems = await state.addPendingFiles([('dot.png', png), ('spec.pdf', pdf('The limit is 42.'))]);
      expect(problems, isEmpty);
      final [image, doc] = state.pendingFiles;
      expect(image.kind, TurnFileKind.image);
      expect(image.mimeType, 'image/png');
      expect(image.size, png.length);
      expect(base64Decode(image.image!), png);
      expect(doc.kind, TurnFileKind.pdf);
      expect(doc.text, 'The limit is 42.');
      expect(doc.pages, 1);
    });

    test('says why an image or PDF was left out', () async {
      final state = await loadedState();
      final big = [...png, ...List.filled(AppState.maxImageBytes, 0)];
      final problems = await state.addPendingFiles([('big.png', big), ('scan.pdf', pdf(''))]);
      expect(state.pendingFiles, isEmpty);
      expect(problems[0], 'big.png is larger than 5.0 MB, the most an image can be.');
      expect(problems[1], 'scan.pdf has no text to read; it may be scanned.');
    });

    test('a PDF needs the Local Model Gateway', () async {
      final state = await loadedState();
      final mock = state.services.onDevice as MockOnDeviceService;
      mock.localModelGatewayState = LocalModelGatewayState.stopped;
      final problems = await state.addPendingFiles([('spec.pdf', pdf('x'))]);
      expect(problems.single, contains('the Local Model Gateway reads PDFs'));
    });

    test('models that can see get the images; the others only their names', () async {
      final state = await loadedState();
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final gemma = state.modelById('gemma-12b')!;
      final qwen = state.modelById('qwen-coder')!;
      expect(state.seesImages(gemma), isTrue);
      expect(state.seesImages(qwen), isFalse);
      expect(state.seesImages(state.modelById('claude')!), isTrue);

      final c = state.selectedConversation!;
      final turn = Turn(
        id: 'tx',
        prompt: 'What is this?',
        createdAt: DateTime(2026, 12, 28),
        responses: [],
        files: [TurnFile(name: 'dot.png', kind: TurnFileKind.image, image: base64Encode(png), mimeType: 'image/png')],
      );
      expect(turn.fullPrompt, '<image name="dot.png"/>\n\nWhat is this?');
      final seeing = chatHistoryFor(c, gemma.id, turn.fullPrompt, images: turn.images, seesImages: true);
      final blind = chatHistoryFor(c, qwen.id, turn.fullPrompt, images: turn.images);
      expect(seeing.last.images, [base64Encode(png)]);
      expect(blind.last.images, isEmpty);
      expect(blind.last.content, contains('<image name="dot.png"/>'));
    });

    test('the composer names the models that cannot see the images', () async {
      final state = await loadedState();
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(state.blindToPendingImages, isEmpty);
      await state.addPendingFiles([('dot.png', png)]);
      expect(state.blindToPendingImages, isNotEmpty);
      expect(state.blindToPendingImages.every((m) => !state.seesImages(m)), isTrue);
    });

    test('the Distillation Model gets the images only when it can see them (D93)', () async {
      final state = await loadedState();
      await state.checkAllHealth();
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final gateway = state.services.gateway as MockGatewayClient;
      for (final (model, sees) in [('gemma-12b', true), ('qwen-coder', false)]) {
        state.newConversation();
        await state.addPendingFiles([('dot.png', png)]);
        state.sendPrompt('What is this?');
        final turn = state.selectedTurn!;
        state.setDistillationModel(turn, model);
        await waitForStreams(state);
        expect(turn.summaryModelId, model);
        final request = gateway.distillationRequests.last;
        expect(request.images, sees ? [base64Encode(png)] : isEmpty, reason: model);
        expect(request.userMessage, contains('<image name="dot.png"/>'));
      }
    });

    test('a Distillation Model that can see is given room for the images (D93)', () async {
      final state = await loadedState();
      await state.checkAllHealth();
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      state.newConversation();
      await state.addPendingFiles([('dot.png', png), ('dot2.png', png)]);
      state.sendPrompt('What are these?');
      final turn = state.selectedTurn!;
      await waitForStreams(state);
      final gemma = state.modelById('gemma-12b')!;
      final qwen = state.modelById('qwen-coder')!;
      expect(
        state.distillationTokensFor(turn, gemma) - state.distillationTokensFor(turn, qwen),
        2 * DistillationRequest.imageTokens,
      );
      expect(state.distillationTokensFor(turn), state.distillationTokensFor(turn, qwen));
    });

    test('the composer names a Distillation Model that cannot see the images', () async {
      final state = await loadedState();
      await state.checkAllHealth();
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      state.newConversation();
      state.sendPrompt('First');
      state.setDistillationModel(state.selectedTurn!, 'qwen-coder');
      await waitForStreams(state);
      await state.addPendingFiles([('dot.png', png)]);
      expect(state.blindToPendingImages.map((m) => m.id), contains('qwen-coder'));
    });

    test('Preference Pairs and the training export carry the images (D93)', () {
      final turn = Turn(
        id: 't1',
        prompt: 'What is this?',
        createdAt: DateTime(2026, 12, 29),
        files: [TurnFile(name: 'dot.png', kind: TurnFileKind.image, image: base64Encode(png), mimeType: 'image/png')],
        responses: [
          ModelResponse(modelId: 'm1', blindLabel: 'A')
            ..provenance = eligible()
            ..text = 'A square'
            ..status = ResponseStatus.done,
        ],
      )..refinementVersions.add(Refinement(text: 'A single dot.', savedAt: DateTime(2026, 12, 29)));
      final pair = preferencePairsFor(turn).single;
      final uri = 'data:image/png;base64,${base64Encode(png)}';
      expect(pair.images, [uri]);
      expect(pairToTrainingJson(pair), {
        'prompt': '<image name="dot.png"/>\n\nWhat is this?',
        'chosen': 'A single dot.',
        'rejected': 'A square',
        'images': [uri],
      });
      expect(pairFromJson(pairToJson(pair)).images, [uri]);
      expect(pairFromJson(pairToJson(pair)).trainingKey, pair.trainingKey);

      // The images are part of the training content; a pair without any keeps
      // the key it always had.
      final plain = PreferencePair(
        id: 'p',
        prompt: pair.prompt,
        chosen: pair.chosen,
        rejectedModelId: 'm1',
        rejected: pair.rejected,
        createdAt: DateTime(2026, 12, 29),
      );
      expect(plain.trainingKey, isNot(pair.trainingKey));
      expect(
        plain.trainingKey,
        sha256
            .convert(utf8.encode('${plain.prompt}\u0000${plain.chosen}\u0000${plain.rejected}'))
            .toString()
            .substring(0, 32),
      );
      expect(pairToTrainingJson(plain).containsKey('images'), isFalse);
    });

    test('images and PDFs are stored with the turn', () {
      final turn = Turn(
        id: 't1',
        prompt: 'Read these',
        createdAt: DateTime(2026, 12, 28),
        responses: [],
        files: [
          TurnFile(name: 'dot.png', kind: TurnFileKind.image, image: base64Encode(png), mimeType: 'image/png'),
          const TurnFile(name: 'a.pdf', kind: TurnFileKind.pdf, text: 'PDF text', pages: 3),
        ],
      );
      expect(turnFromJson(turnToJson(turn)).files, turn.files);
    });
  });

  group('a turn with files', () {
    test('sends them to every model ahead of the prompt, and keeps them with the turn', () async {
      final state = await loadedState();
      final gateway = state.services.gateway as MockGatewayClient;
      await state.addPendingFiles([textFile('schema.sql', 'CREATE TABLE t (id INT);')]);
      expect(state.sendPrompt('What does this schema store?'), isNull);
      final turn = state.selectedTurn!;
      expect(state.pendingFiles, isEmpty);
      expect(turn.files.single.name, 'schema.sql');
      expect(
        turn.fullPrompt,
        '<file name="schema.sql">\nCREATE TABLE t (id INT);\n</file>\n\nWhat does this schema store?',
      );
      await waitForStreams(state);
      final sent = gateway.requests.takeLast(turn.responses.length);
      expect(sent.every((m) => m.last.content == turn.fullPrompt), isTrue);

      // The next turn carries it forward in the shared thread.
      final history = chatHistoryFor(state.selectedConversation!, 'claude', 'And next?');
      expect(history.any((m) => m.content.contains('CREATE TABLE t')), isTrue);
    });

    test('the Distillation Model sees the files with the prompt', () async {
      final state = await loadedState();
      await state.addPendingFiles([textFile('spec.md', 'The cache holds 100 items.')]);
      state.sendPrompt('How big is the cache?');
      await waitForStreams(state);
      final request = state.assembledDistillationPrompt(state.config.distillation.current.content);
      expect(request.userMessage, contains('The cache holds 100 items.'));
    });

    test('Preference Pairs train on the prompt with its files', () {
      final turn = Turn(
        id: 't1',
        prompt: 'Summarize',
        createdAt: DateTime(2026, 12, 28),
        files: const [TurnFile(name: 'a.txt', text: 'Alpha')],
        responses: [
          ModelResponse(modelId: 'm1', blindLabel: 'A')
            ..provenance = eligible()
            ..text = 'Something else'
            ..status = ResponseStatus.done,
        ],
      )..refinementVersions.add(Refinement(text: 'Alpha, summarized.', savedAt: DateTime(2026, 12, 28)));
      final pair = preferencePairsFor(turn).single;
      expect(pair.prompt, turn.fullPrompt);
      expect(pair.prompt, contains('Alpha'));
    });

    test('are stored with the turn', () {
      final turn = Turn(
        id: 't1',
        prompt: 'Read this',
        createdAt: DateTime(2026, 12, 28),
        responses: [],
        files: const [TurnFile(name: 'r.md', text: 'Readme')],
      );
      final back = turnFromJson(turnToJson(turn));
      expect(back.files, turn.files);
      // A turn stored before files existed reads with none.
      final json = turnToJson(turn)..remove('files');
      expect(turnFromJson(json).files, isEmpty);
    });

    test('Stop hands the files back to the composer with the prompt', () async {
      final state = await loadedState();
      await state.addPendingFiles([textFile('a.txt', 'A')]);
      state.sendPrompt('Explain a.txt');
      await state.addPendingFiles([textFile('b.txt', 'B')]);
      expect(state.stopConsultation(), 'Explain a.txt');
      expect(state.pendingFiles.map((f) => f.name), ['a.txt', 'b.txt']);
    });
  });

  group('on screen', () {
    testWidgets('+ beside the composer offers Add files', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      await tester.tap(find.byKey(const Key('add-context')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-files')), findsOneWidget);
      expect(find.text('Add files…'), findsOneWidget);
      // The + sits to the left of the prompt.
      expect(
        tester.getCenter(find.byKey(const Key('add-context'))).dx,
        lessThan(tester.getTopLeft(find.byKey(const Key('composer'))).dx),
      );
    });

    testWidgets('files dropped onto the composer are added; a folder is not', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      final drop = tester.widget<DropTarget>(find.byKey(const Key('composer-drop')));
      drop.onDragEntered!(DropEventDetails(localPosition: Offset.zero, globalPosition: Offset.zero));
      await tester.pump();
      expect(find.text('Drop files to add them to this turn'), findsOneWidget);
      await tester.runAsync(() async {
        drop.onDragDone!(
          DropDoneDetails(
            files: [
              DropItemFile.fromData(
                Uint8List.fromList(utf8.encode('Dropped notes')),
                name: 'dropped.md',
                path: '/tmp/dropped.md',
              ),
              DropItemDirectory('/tmp/folder', const [], name: 'folder'),
            ],
            localPosition: Offset.zero,
            globalPosition: Offset.zero,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(state.pendingFiles.map((f) => (f.name, f.text)), [('dropped.md', 'Dropped notes')]);
      expect(find.textContaining('folder is a folder'), findsOneWidget);
      expect(find.text('Drop files to add them to this turn'), findsNothing);
    });

    group('pasting an image (D94)', () {
      // A 1×1 PNG, and a 1×1 24-bit BMP as the Windows clipboard gives.
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8/5+hHgAHggJ/PchI7wAAAABJRU5ErkJggg==',
      );
      final bmp = Uint8List.fromList([
        0x42, 0x4d, 58, 0, 0, 0, 0, 0, 0, 0, 54, 0, 0, 0, // file header
        40, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 24, 0, 0, 0, 0, 0, 4, 0, 0, 0, // info header
        0x13, 0x0b, 0, 0, 0x13, 0x0b, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0x00, 0x00, 0xff, 0x00, // one red pixel, padded to four bytes
      ]);

      String? clipboardText;
      Uint8List? clipboardPicture;
      setUp(() {
        clipboardText = null;
        clipboardPicture = null;
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.getData') return clipboardText == null ? null : {'text': clipboardText};
          if (call.method == 'Clipboard.hasStrings') return {'value': clipboardText != null};
          return null;
        });
        messenger.setMockMethodCallHandler(
          const MethodChannel('pasteboard'),
          (call) async => call.method == 'image' ? clipboardPicture : null,
        );
      });
      tearDown(() {
        final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        messenger.setMockMethodCallHandler(const MethodChannel('pasteboard'), null);
      });

      testWidgets('a PNG, JPEG or GIF is kept; another image becomes a PNG; anything else is refused', (tester) async {
        await tester.runAsync(() async {
          expect(await pastedImage(png, 'a'), ('a.png', png));
          final (name, converted) = (await pastedImage(bmp, 'b'))!;
          expect(name, 'b.png');
          expect(converted.sublist(0, 4), [0x89, 0x50, 0x4e, 0x47]);
          expect(await pastedImage(Uint8List.fromList(utf8.encode('not an image')), 'c'), isNull);
        });
        expect(pastedImageName(DateTime(2026, 12, 29, 9, 5, 7)), 'Pasted image 09.05.07');
        expect(pastedImageName(DateTime(2026, 12, 29, 9, 5, 7), 1), 'Pasted image 09.05.07-2');
      });

      Future<void> paste(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('composer')));
        await tester.pump();
        await tester.runAsync(() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();
      }

      testWidgets('Ctrl+V adds the clipboard\'s image to the turn, as a PNG', (tester) async {
        await pumpApp(tester, size: const Size(1600, 1200));
        final state = appStateOf(tester);
        clipboardPicture = bmp;
        await paste(tester);
        final file = state.pendingFiles.single;
        expect(file.kind, TurnFileKind.image);
        expect(file.name, startsWith('Pasted image '));
        expect(file.name, endsWith('.png'));
        expect(file.mimeType, 'image/png');
        expect(tester.widget<TextField>(find.byKey(const Key('composer'))).controller!.text, isEmpty);
      });

      testWidgets('Ctrl+V with text on the clipboard pastes the text', (tester) async {
        await pumpApp(tester, size: const Size(1600, 1200));
        final state = appStateOf(tester);
        clipboardText = 'Pasted words';
        clipboardPicture = png;
        await paste(tester);
        expect(state.pendingFiles, isEmpty);
        expect(tester.widget<TextField>(find.byKey(const Key('composer'))).controller!.text, 'Pasted words');
      });
    });

    testWidgets('the chips sit just above the prompt', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      await state.addPendingFiles([textFile('notes.md', 'n')]);
      await tester.pumpAndSettle();
      final gap =
          tester.getTopLeft(find.byKey(const Key('composer'))).dy -
          tester.getBottomLeft(find.byKey(const Key('pending-files'))).dy;
      expect(gap, inInclusiveRange(0, 6));
    });

    testWidgets('added files show as chips that can be removed, and stay with the turn', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      await state.addPendingFiles([textFile('notes.md', 'Remember the cache.'), textFile('x.txt', 'x')]);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pending-files')), findsOneWidget);
      await tester.tap(find.byTooltip('Remove x.txt'));
      await tester.pumpAndSettle();
      expect(state.pendingFiles.map((f) => f.name), ['notes.md']);

      state.setView(AppView.consultation);
      state.sendPrompt('What should I remember?');
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pending-files')), findsNothing);
      expect(find.byKey(const Key('turn-files')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('turn-file-notes.md')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('turn-file-dialog')), findsOneWidget);
      expect(find.text('Remember the cache.'), findsOneWidget);
    });
  });
}

extension<T> on List<T> {
  List<T> takeLast(int n) => sublist(length - n);
}

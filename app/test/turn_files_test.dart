// Files added to a turn (D91): the composer's + adds text files for the
// models to reference. They go to every model ahead of the prompt, to the
// Distillation Model and into training, and are kept with the turn.

import 'dart:convert';

import 'package:alembra/data/consultation_json.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/domain/consultation.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;
import 'workbench_test.dart' show appStateOf, pumpApp;

(String, List<int>) textFile(String name, String text) => (name, utf8.encode(text));

void main() {
  group('adding files', () {
    test('takes text files and says why others were left out', () async {
      final state = await loadedState();
      final problems = state.addPendingFiles([
        textFile('notes.md', '# Notes\nUse Drive.'),
        ('image.png', [0x89, 0x50, 0x4e, 0x47, 0xff, 0xfe, 0x00]),
        ('nul.txt', utf8.encode('a\u0000b')),
        ('big.log', List.filled(AppState.maxTurnFileBytes + 1, 0x61)),
      ]);
      expect(state.pendingFiles.map((f) => f.name), ['notes.md']);
      expect(problems, hasLength(3));
      expect(problems[0], 'image.png is not a text file.');
      expect(problems[1], 'nul.txt is not a text file.');
      expect(problems[2], contains('big.log is larger than 256 KB'));
    });

    test('a file with the same name replaces the one added', () async {
      final state = await loadedState();
      state.addPendingFiles([textFile('a.txt', 'one')]);
      state.addPendingFiles([textFile('a.txt', 'two')]);
      expect(state.pendingFiles, [const TurnFile(name: 'a.txt', text: 'two')]);
    });

    test('at most ten files', () async {
      final state = await loadedState();
      final problems = state.addPendingFiles([for (var i = 0; i < 11; i++) textFile('f$i.txt', '$i')]);
      expect(state.pendingFiles, hasLength(AppState.maxTurnFiles));
      expect(problems.single, 'f10.txt was not added: a turn can have at most 10 files.');
      state.removePendingFile(state.pendingFiles.first);
      expect(state.pendingFiles, hasLength(9));
    });
  });

  group('a turn with files', () {
    test('sends them to every model ahead of the prompt, and keeps them with the turn', () async {
      final state = await loadedState();
      final gateway = state.services.gateway as MockGatewayClient;
      state.addPendingFiles([textFile('schema.sql', 'CREATE TABLE t (id INT);')]);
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
      state.addPendingFiles([textFile('spec.md', 'The cache holds 100 items.')]);
      state.sendPrompt('How big is the cache?');
      await waitForStreams(state);
      final request = state.assembledDistillationPrompt(state.config.distillation.latest.content);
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
      state.addPendingFiles([textFile('a.txt', 'A')]);
      state.sendPrompt('Explain a.txt');
      state.addPendingFiles([textFile('b.txt', 'B')]);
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

    testWidgets('the chips sit just above the prompt', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      state.addPendingFiles([textFile('notes.md', 'n')]);
      await tester.pumpAndSettle();
      final gap =
          tester.getTopLeft(find.byKey(const Key('composer'))).dy -
          tester.getBottomLeft(find.byKey(const Key('pending-files'))).dy;
      expect(gap, inInclusiveRange(0, 6));
    });

    testWidgets('added files show as chips that can be removed, and stay with the turn', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      state.addPendingFiles([textFile('notes.md', 'Remember the cache.'), textFile('x.txt', 'x')]);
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

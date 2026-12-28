// Stop, above Consult in Panel 3's composer: it works only after Consult,
// until the Distillation is complete. It stops every model, withdraws the
// turn and puts its prompt back in the composer (docs/UX_Layout.md).

import 'package:alembra/domain/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;
import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  group('stopConsultation', () {
    test('has nothing to stop before Consult', () async {
      final state = await loadedState();
      expect(state.shownConversation!.turns, isNotEmpty);
      expect(state.stoppableTurn, isNull, reason: 'earlier turns were not sent by this Consult');
      expect(state.stopConsultation(), isNull);
    });

    test('withdraws the turn, shows the one before it and returns the prompt', () async {
      final state = await loadedState();
      final c = state.shownConversation!;
      final before = [...c.turns];
      expect(state.sendPrompt('Which database should we use?'), isNull);
      final sent = state.selectedTurn!;
      expect(state.stoppableTurn, sent);

      expect(state.stopConsultation(), 'Which database should we use?');
      expect(c.turns, before);
      expect(state.selectedTurn, before.last, reason: 'the tabs show the previous turn');
      expect(state.stoppableTurn, isNull);
      expect(state.isStreaming, isFalse);
      expect(state.takeReturnedPrompt(), 'Which database should we use?');
      expect(state.takeReturnedPrompt(), isNull, reason: 'taken once');

      // No model keeps working on it, and it is gone from the Knowledge Cloud.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(sent.responses.every((r) => r.text.isEmpty), isTrue);
      expect(sent.summary, isEmpty);
      final stored = await state.services.knowledgeCloud.loadConsultation(c.id);
      expect(stored!.turns.map((t) => t.id), isNot(contains(sent.id)));
    });

    test('with no turn before it, clears the responses and the title the prompt gave', () async {
      final state = await loadedState();
      state.newConversation();
      final c = state.shownConversation!;
      state.sendPrompt('A first question');
      expect(c.title, 'A first question');
      state.stopConsultation();
      expect(c.turns, isEmpty);
      expect(state.selectedTurn, isNull);
      expect(c.title, isEmpty);
    });

    test('keeps a description the user gave', () async {
      final state = await loadedState();
      state.newConversation();
      state.describeConsultation('Pricing research');
      state.sendPrompt('A first question');
      state.stopConsultation();
      expect(state.shownConversation!.title, 'Pricing research');
    });

    test('is no longer possible once the Distillation is complete', () async {
      final state = await loadedState();
      state.sendPrompt('Compare these');
      final turn = state.selectedTurn!;
      await waitForStreams(state);
      expect(turn.summaryStatus, ResponseStatus.done);
      expect(state.stoppableTurn, isNull);
      expect(state.stopConsultation(), isNull);
      expect(state.shownConversation!.turns.last, turn);
    });
  });

  group('the Stop button', () {
    final stop = find.byKey(const Key('stop-consultation'));
    final send = find.byKey(const Key('send'));
    final composer = find.byKey(const Key('composer'));
    OutlinedButton stopButton(WidgetTester tester) => tester.widget<OutlinedButton>(stop);

    testWidgets('sits above Consult, works only after Consult, and puts the prompt back', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      expect(tester.getBottomLeft(stop).dy, lessThan(tester.getTopLeft(send).dy));
      expect(stopButton(tester).onPressed, isNull);

      final before = state.shownConversation!.turns.length;
      await tester.enterText(composer, 'Is everyone there?');
      await tester.pump();
      await tester.tap(send);
      for (var i = 0; i < 200 && state.stoppableTurn == null; i++) {
        await tester.pump(const Duration(milliseconds: 1));
        // A model in the roster is unreachable: continue without it.
        if (find.text('Continue').evaluate().isNotEmpty) await tester.tap(find.text('Continue'));
      }
      await tester.pump();
      expect(state.stoppableTurn, isNotNull, reason: 'the turn is still running');
      expect(state.shownConversation!.turns, hasLength(before + 1));
      expect(tester.widget<TextField>(composer).controller!.text, isEmpty);
      expect(stopButton(tester).onPressed, isNotNull);

      await tester.tap(stop);
      await tester.pump();
      await tester.pump();
      expect(state.shownConversation!.turns, hasLength(before));
      expect(tester.widget<TextField>(composer).controller!.text, 'Is everyone there?');
      expect(stopButton(tester).onPressed, isNull);
      await tester.pumpAndSettle();
    });

    testWidgets('turns off when the Distillation is complete', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      await tester.enterText(composer, 'Is everyone there?');
      await tester.pump();
      await tester.tap(send);
      await tester.pumpAndSettle();
      await tester.runAsync(() => waitForStreams(state));
      await tester.pumpAndSettle();
      expect(state.selectedTurn!.summaryStatus, ResponseStatus.done);
      expect(stopButton(tester).onPressed, isNull);
    });
  });
}

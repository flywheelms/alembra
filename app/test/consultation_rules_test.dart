import 'package:alembra/domain/consultation.dart';
import 'package:alembra/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

ModelResponse answer(String modelId, String text, {ResponseStatus status = ResponseStatus.done}) =>
    ModelResponse(modelId: modelId, blindLabel: modelId.toUpperCase())
      ..text = text
      ..status = status;

Turn turn(String id, String prompt, List<ModelResponse> responses) =>
    Turn(id: id, prompt: prompt, createdAt: DateTime(2026, 12, 23), responses: responses);

void main() {
  group('Preference Pairs (D47)', () {
    test('the latest Refinement against every finished response, with stable ids', () {
      final t = turn('t1', 'Q', [answer('a', 'A1'), answer('b', '', status: ResponseStatus.error), answer('c', 'C1')]);
      expect(preferencePairsFor(t), isEmpty);
      t.addRefinementVersion('First', savedAt: DateTime(2026, 12, 23));
      t.addRefinementVersion('Mine', savedAt: DateTime(2026, 12, 24));
      final pairs = preferencePairsFor(t);
      expect(pairs.map((p) => p.id), ['t1~a', 't1~c']);
      expect(pairs.every((p) => p.chosen == 'Mine'), isTrue);
      expect(pairs.map((p) => p.rejected), ['A1', 'C1']);
      // The same turn always gives the same pairs.
      expect(preferencePairsFor(t).map((p) => p.id), pairs.map((p) => p.id));
    });

    test('a pair on a sample response is marked sample', () {
      final t = turn('t1', 'Q', [answer('a', 'A1')..sample = true, answer('b', 'B1')])
        ..addRefinementVersion('Mine', savedAt: DateTime(2026, 12, 23));
      expect(preferencePairsFor(t).map((p) => p.sample), [true, false]);
    });
  });

  group('What each model is sent (K7)', () {
    final c = Conversation(
      id: 'c1',
      title: '',
      turns: [
        turn('t1', 'First?', [answer('a', 'A says 1'), answer('b', 'B says 1')]),
        turn('t2', 'Second?', [answer('a', 'A says 2'), answer('b', 'B says 2')])
          ..addRefinementVersion('My answer 2', savedAt: DateTime(2026, 12, 23)),
        turn('t3', 'Third?', [answer('a', 'A failed', status: ResponseStatus.error)]),
      ],
    );

    test('each model sees its own answers, with the Refinement in their place', () {
      expect(chatHistoryFor(c, 'b', 'Next?'), const [
        ChatMessage(ChatRole.user, 'First?'),
        ChatMessage(ChatRole.assistant, 'B says 1'),
        ChatMessage(ChatRole.user, 'Second?'),
        ChatMessage(ChatRole.assistant, 'My answer 2'),
        ChatMessage(ChatRole.user, 'Next?'),
      ]);
    });

    test('a turn the model failed and nobody refined is left out', () {
      final a = chatHistoryFor(c, 'a', 'Next?');
      expect(a.map((m) => m.content), ['First?', 'A says 1', 'Second?', 'My answer 2', 'Next?']);
    });

    test('a model new to the consultation sees prompts and Refinements only', () {
      expect(chatHistoryFor(c, 'new', 'Next?').map((m) => m.content), ['Second?', 'My answer 2', 'Next?']);
    });

    test('the first prompt is sent alone', () {
      expect(chatHistoryFor(Conversation(id: 'c2', title: '', turns: []), 'a', 'Hi'), const [
        ChatMessage(ChatRole.user, 'Hi'),
      ]);
    });
  });
}

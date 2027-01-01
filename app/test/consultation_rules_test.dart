import 'package:alembra/domain/consultation.dart';
import 'package:alembra/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'eligible.dart';

ModelResponse answer(String modelId, String text, {ResponseStatus status = ResponseStatus.done}) =>
    ModelResponse(modelId: modelId, blindLabel: modelId.toUpperCase())
      ..provenance = eligible(modelId)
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

    test('a RAG-only response, or one without recorded governance, is never paired (D122)', () {
      final rag = answer('r', 'R1')
        ..provenance = const ResponseProvenance(
          modelName: 'Frontier',
          provider: 'test',
          llmType: LlmType.frontierSaas,
          governance: Governance.ragOnly,
          temperature: 0.7,
          contextWindow: 8192,
        );
      final unknown = answer('u', 'U1')..provenance = null;
      final t = turn('t1', 'Q', [answer('a', 'A1'), rag, unknown])
        ..addRefinementVersion('Mine', savedAt: DateTime(2026, 12, 23));
      expect(preferencePairsFor(t).map((p) => p.rejectedModelId), ['a']);
      expect(pairable(rag), isFalse);
      expect(pairable(unknown), isFalse);
    });

    test('a pair on a sample response is marked sample', () {
      final t = turn('t1', 'Q', [answer('a', 'A1')..sample = true, answer('b', 'B1')])
        ..addRefinementVersion('Mine', savedAt: DateTime(2026, 12, 23));
      expect(preferencePairsFor(t).map((p) => p.sample), [true, false]);
    });
  });

  group('Without a Refinement, the Distillation is training material (D81)', () {
    Turn distilled({Governance governance = Governance.trainingEligible}) =>
        turn('t1', 'Q', [answer('a', 'A1'), answer('b', 'B1')])
          ..summary = 'The distilled answer'
          ..summaryStatus = ResponseStatus.done
          ..summaryGovernance = governance;

    test('the Distilled Response is the chosen side until a Refinement is saved', () {
      final t = distilled();
      var pairs = preferencePairsFor(t);
      expect(pairs.map((p) => p.id), ['t1~a', 't1~b']);
      expect(pairs.every((p) => p.chosen == 'The distilled answer' && p.source == PairSource.distillation), isTrue);

      t.addRefinementVersion('Mine', savedAt: DateTime(2026, 12, 24));
      pairs = preferencePairsFor(t);
      expect(pairs.map((p) => p.id), ['t1~a', 't1~b'], reason: 'the same pairs, now from the Refinement');
      expect(pairs.every((p) => p.chosen == 'Mine' && p.source == PairSource.refinement), isTrue);
    });

    test('a Distillation by a RAG-only model, such as an OpenRouter Model, never trains', () {
      expect(preferencePairsFor(distilled(governance: Governance.ragOnly)), isEmpty);
    });

    test('an unfinished, failed or out-of-date Distillation does not train', () {
      expect(preferencePairsFor(distilled()..summaryStatus = ResponseStatus.streaming), isEmpty);
      expect(preferencePairsFor(distilled()..summaryStatus = ResponseStatus.error), isEmpty);
      expect(preferencePairsFor(distilled()..summaryOutOfDate = true), isEmpty);
    });
  });

  group('What each model is sent (D51)', () {
    Turn summarized(Turn t, String summary) => t
      ..summary = summary
      ..summaryStatus = ResponseStatus.done;

    final c = Conversation(
      id: 'c1',
      title: '',
      turns: [
        summarized(turn('t1', 'First?', [answer('a', 'A says 1'), answer('b', 'B says 1')]), 'Distillation 1'),
        summarized(turn('t2', 'Second?', [answer('a', 'A says 2'), answer('b', 'B says 2')]), 'Distillation 2')
          ..addRefinementVersion('My answer 2', savedAt: DateTime(2026, 12, 23)),
        turn('t3', 'Third?', [answer('a', 'A says 3'), answer('b', 'B failed', status: ResponseStatus.error)])
          ..summary = 'Half a summary'
          ..summaryStatus = ResponseStatus.error,
      ],
    );

    test('each turn carries its Refinement, else its Distillation, in one shared thread', () {
      expect(chatHistoryFor(c, 'a', 'Next?'), const [
        ChatMessage(ChatRole.user, 'First?'),
        ChatMessage(ChatRole.assistant, 'Distillation 1'),
        ChatMessage(ChatRole.user, 'Second?'),
        ChatMessage(ChatRole.assistant, 'My answer 2'),
        ChatMessage(ChatRole.user, 'Third?'),
        ChatMessage(ChatRole.assistant, 'A says 3'),
        ChatMessage(ChatRole.user, 'Next?'),
      ]);
    });

    test('without a finished Distillation or a Refinement, the model\'s own answer stands in', () {
      expect(carriedForward(c.turns[2], 'a'), 'A says 3');
      // A model that failed the turn, or is new to the consultation, skips it.
      expect(chatHistoryFor(c, 'b', 'Next?').map((m) => m.content), [
        'First?',
        'Distillation 1',
        'Second?',
        'My answer 2',
        'Next?',
      ]);
      expect(chatHistoryFor(c, 'new', 'Next?').map((m) => m.content), [
        'First?',
        'Distillation 1',
        'Second?',
        'My answer 2',
        'Next?',
      ]);
    });

    test('a Distillation still being written is not carried forward', () {
      final t = turn('t', 'Q', [answer('a', 'A')])
        ..summary = 'Partial'
        ..summaryStatus = ResponseStatus.streaming;
      expect(carriedForward(t, 'a'), 'A');
    });

    test('the first prompt is sent alone', () {
      expect(chatHistoryFor(Conversation(id: 'c2', title: '', turns: []), 'a', 'Hi'), const [
        ChatMessage(ChatRole.user, 'Hi'),
      ]);
    });
  });
}

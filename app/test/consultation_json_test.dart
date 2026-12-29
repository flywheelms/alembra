import 'dart:convert';

import 'package:alembra/data/consultation_json.dart';
import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// A consultation that uses every field of the capture format.
Conversation fullConsultation() {
  final at = DateTime.utc(2026, 12, 23, 10);
  final ok = ModelResponse(modelId: 'gemma-12b', blindLabel: 'A')
    ..text = 'Use a repository.'
    ..status = ResponseStatus.done
    ..tokens = 4
    ..latency = const Duration(milliseconds: 820)
    ..promptTokens = 37
    ..tokensPerSecond = 54.2
    ..duration = const Duration(milliseconds: 3100)
    ..provenance = const ResponseProvenance(
      modelName: 'Gemma 3 12B',
      provider: 'Ollama',
      llmType: LlmType.onDevice,
      governance: Governance.trainingEligible,
      temperature: 0.7,
      contextWindow: 8192,
      providerModelId: 'gemma3:12b',
      quantization: 'Q4_K_M',
    );
  final failed = ModelResponse(modelId: 'claude', blindLabel: 'B')
    ..status = ResponseStatus.error
    ..failure = ResponseFailure.timeout
    ..errorDetail = 'timed out'
    ..sample = true;
  final turn = Turn(id: 't1', prompt: 'How?', createdAt: at, responses: [ok, failed])
    ..summary = 'Where they agree: …'
    ..summaryStatus = ResponseStatus.done
    ..summaryModelId = 'gemma-12b'
    ..summaryTemplateVersion = '1'
    ..summaryOutOfDate = true
    ..summaryTokens = 310
    ..summaryPromptTokens = 2900
    ..summaryContextWindow = 8192;
  turn.addRefinementVersion('First', savedAt: at.add(const Duration(minutes: 1)));
  turn.addRefinementVersion(
    'Use a repository, behind an interface.',
    savedAt: at.add(const Duration(minutes: 2)),
    contributions: [
      Contribution(
        id: 'k1',
        source: ContributionSource.response,
        modelId: 'gemma-12b',
        blindLabel: 'A',
        text: 'Use a repository',
        start: 0,
        end: 16,
        addedAt: at.add(const Duration(seconds: 30)),
        order: 1,
        insertedAt: 0,
        survivingChars: 16,
      ),
    ],
  );
  return Conversation(
    id: 'c1',
    title: 'Data layer',
    turns: [turn],
    createdAt: at,
    updatedAt: at.add(const Duration(minutes: 2)),
    activeSince: at,
    pinnedOrder: 2,
    archivedAt: at.add(const Duration(days: 1)),
    blindMode: true,
  );
}

void main() {
  test('a consultation round-trips through the capture format, through JSON text', () {
    final c = fullConsultation();
    final json = conversationToJson(c);
    expect(json['schemaVersion'], 1);
    final back = conversationFromJson((jsonDecode(jsonEncode(json)) as Map).cast<String, Object?>());

    // Writing it again gives the same document: nothing is lost.
    expect(conversationToJson(back), json);
    expect(back.pinnedOrder, 2);
    expect(back.blindMode, isTrue);
    expect(back.isArchived, isTrue);
    final t = back.turns.single;
    expect(t.responses.first.provenance!.providerModelId, 'gemma3:12b');
    expect(t.responses.first.latency, const Duration(milliseconds: 820));
    expect(t.responses.first.promptTokens, 37);
    expect(t.responses.first.tokensPerSecond, 54.2);
    expect(t.responses.first.duration, const Duration(milliseconds: 3100));
    expect(t.responses.last.promptTokens, isNull);
    expect(t.responses.last.failure, ResponseFailure.timeout);
    expect(t.responses.last.sample, isTrue);
    expect(t.summaryOutOfDate, isTrue);
    expect([t.summaryTokens, t.summaryPromptTokens, t.summaryContextWindow], [310, 2900, 8192]);
    expect(t.refinementVersions.map((r) => r.version), [1, 2]);
    expect(t.refinement!.contributions.single.survivingChars, 16);
  });

  test('every sample consultation round-trips', () {
    for (final c in mockConversations()) {
      final json = conversationToJson(c);
      expect(conversationToJson(conversationFromJson(json)), json, reason: c.id);
    }
  });

  test('a document from a newer version of the format is refused, not misread', () {
    final json = conversationToJson(fullConsultation())..['schemaVersion'] = 2;
    expect(() => conversationFromJson(json), throwsFormatException);
  });

  test('an imported consultation keeps who shared it; one of the user\'s own has none', () {
    final c = fullConsultation();
    expect(conversationFromJson(conversationToJson(c)).importedFrom, isNull);
    expect(conversationToJson(c).containsKey('importedFrom'), isFalse);
    final shared = conversationFromJson({
      ...conversationToJson(c),
      'importedFrom': {'name': 'Grace Hopper', 'email': 'grace@example.com', 'sharedAt': '2026-12-27T10:00:00.000Z'},
    });
    expect(shared.importedFrom!.name, 'Grace Hopper');
    expect(shared.importedFrom!.email, 'grace@example.com');
    expect(shared.importedFrom!.sharedAt, DateTime.utc(2026, 12, 27, 10));
    expect(conversationToJson(conversationFromJson(conversationToJson(shared))), conversationToJson(shared));
  });

  test('a consultation written before Blind Mode was kept reads as not blind', () {
    final json = conversationToJson(fullConsultation())..remove('blindMode');
    expect(conversationFromJson(json).blindMode, isFalse);
  });

  test('values this client does not know read as safe defaults', () {
    final json = turnToJson(fullConsultation().turns.single);
    (json['responses']! as List<Object?>)[0] = {
      ...((json['responses']! as List<Object?>)[0]! as Map<String, Object?>),
      'status': 'paused',
    };
    expect(turnFromJson(json).responses.first.status, ResponseStatus.waiting);
  });

  test('a Preference Pair round-trips, and its training line has only prompt, chosen and rejected', () {
    final p = PreferencePair(
      id: 't1~gemma-12b',
      turnId: 't1',
      prompt: 'How?',
      chosen: 'Mine',
      rejectedModelId: 'gemma-12b',
      rejected: 'Theirs',
      createdAt: DateTime.utc(2026, 12, 23),
      status: PairStatus.approved,
      tags: ['code'],
      sample: true,
    );
    expect(pairToJson(pairFromJson(pairToJson(p))), pairToJson(p));
    expect(pairToTrainingJson(p), {'prompt': 'How?', 'chosen': 'Mine', 'rejected': 'Theirs'});
  });

  test('a pair from a Distillation keeps its source; one written before D81 reads as from a Refinement', () {
    final p = PreferencePair(
      id: 't1~a',
      prompt: 'How?',
      chosen: 'Distilled',
      source: PairSource.distillation,
      rejectedModelId: 'a',
      rejected: 'Theirs',
      createdAt: DateTime.utc(2026, 12, 28),
    );
    expect(pairFromJson(pairToJson(p)).source, PairSource.distillation);
    expect(pairFromJson(pairToJson(p)..remove('source')).source, PairSource.refinement);
  });

  test('a turn keeps its Distillation\'s governance; one written before D81 reads as RAG-only', () {
    final t = fullConsultation().turns.single..summaryGovernance = Governance.trainingEligible;
    expect(turnFromJson(turnToJson(t)).summaryGovernance, Governance.trainingEligible);
    final old = turnToJson(t);
    (old['summary']! as Map<String, Object?>).remove('governance');
    expect(turnFromJson(old).summaryGovernance, Governance.ragOnly);
  });
}

import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'eligible.dart';
import 'package:alembra/domain/consultation.dart';

ModelResponse waiting(String modelId, String label) =>
    ModelResponse(modelId: modelId, blindLabel: label)..provenance = eligible(modelId);

Future<List<String>> idsIn(KnowledgeCloudService s, ConsultationTab tab) async => [
  for (final h in (await s.listConsultations(tab: tab)).items) h.id,
];

/// Records what each model is sent, and answers with the mock.
class RecordingGateway implements GatewayClient {
  final inner = MockGatewayClient(tokenInterval: const Duration(milliseconds: 1));
  final sent = <String, List<ChatMessage>>{};

  /// Sent after each answer, as a model that reports its counts does.
  CompletionUsage? usage;

  @override
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages) async* {
    sent[model.id] = messages;
    yield* inner.streamCompletion(model, messages);
    if (usage case final u?) yield u;
  }

  @override
  bool isSample(RosterModel model) => inner.isSample(model);

  @override
  Stream<CompletionEvent> streamDistillation(RosterModel model, DistillationRequest request) =>
      inner.streamDistillation(model, request);

  @override
  Future<HealthStatus> checkHealth(RosterModel model) => inner.checkHealth(model);
}

void main() {
  group('The Knowledge Cloud contract (mock)', () {
    late MockKnowledgeCloudService store;
    setUp(() => store = MockKnowledgeCloudService(seeded: false));

    Future<void> create(String id, {DateTime? at}) =>
        store.createConsultation(Conversation(id: id, title: id, turns: [], createdAt: at));

    test('Active, Pinned, History and Archived (K8)', () async {
      await create('a', at: DateTime(2026, 12, 1));
      await create('b', at: DateTime(2026, 12, 2));
      await create('c', at: DateTime(2026, 12, 3));
      expect(await idsIn(store, ConsultationTab.history), ['c', 'b', 'a']);
      expect(await idsIn(store, ConsultationTab.active), isEmpty);

      await store.setActive('a', true);
      await store.setPinOrder('b', 0);
      await store.setPinOrder('a', 1);
      expect(await idsIn(store, ConsultationTab.active), ['a']);
      expect(await idsIn(store, ConsultationTab.pinned), ['b', 'a']);
      await store.setPinOrder('a', -1); // moved ahead of b: only its own key changes
      expect(await idsIn(store, ConsultationTab.pinned), ['a', 'b']);

      // Closing never archives.
      await store.setActive('a', false);
      expect(await idsIn(store, ConsultationTab.active), isEmpty);
      expect(await idsIn(store, ConsultationTab.history), contains('a'));

      // Archiving takes it out of Active, Pinned and History.
      await store.setActive('a', true);
      await store.archive('a');
      expect(await idsIn(store, ConsultationTab.active), isEmpty);
      expect(await idsIn(store, ConsultationTab.pinned), ['b']);
      expect(await idsIn(store, ConsultationTab.history), ['c', 'b']);
      expect(await idsIn(store, ConsultationTab.archived), ['a']);

      // An archived consultation cannot be continued, opened or pinned until restored.
      final t = Turn(id: 't1', prompt: 'Q', createdAt: DateTime.now(), responses: []);
      expect(() => store.appendTurn('a', t), throwsStateError);
      expect(() => store.setActive('a', true), throwsStateError);
      await store.restore('a');
      await store.appendTurn('a', t);
      expect((await store.loadConsultation('a'))!.turns.single.id, 't1');
    });

    test('any consultation can be deleted, and its pairs go with it', () async {
      await create('a');
      await store.appendTurn(
        'a',
        Turn(id: 't1', prompt: 'Q', createdAt: DateTime.now(), responses: [waiting('m', 'A')]),
      );
      await store.recordResponse(
        'a',
        't1',
        waiting('m', 'A')
          ..text = 'Answer'
          ..status = ResponseStatus.done,
      );
      await store.saveRefinement('a', 't1', Refinement(text: 'Mine', savedAt: DateTime.now()));
      expect(await store.listPairs(), hasLength(1));
      await store.delete('a');
      expect(await store.loadConsultation('a'), isNull);
      expect(await store.listPairs(), isEmpty);
    });

    test('a consultation removed from the lists keeps its data', () async {
      await create('a');
      await store.appendTurn(
        'a',
        Turn(id: 't1', prompt: 'Unique question', createdAt: DateTime.now(), responses: [waiting('m', 'A')]),
      );
      await store.recordResponse(
        'a',
        't1',
        waiting('m', 'A')
          ..text = 'Answer'
          ..status = ResponseStatus.done,
      );
      await store.saveRefinement('a', 't1', Refinement(text: 'Mine', savedAt: DateTime.now()));
      await store.setPinOrder('a', 0);
      await store.remove('a');
      // Only the removed tab, which the Dataset view reads, lists it.
      for (final tab in ConsultationTab.values) {
        final ids = (await store.listConsultations(tab: tab)).items.map((h) => h.id);
        expect(ids, tab == ConsultationTab.removed ? contains('a') : isNot(contains('a')), reason: tab.name);
      }
      expect(await store.search('Unique question'), isEmpty);
      // Its data stays: the consultation, its Refinement and its pair.
      final kept = (await store.loadConsultation('a'))!;
      expect(kept.isRemoved, isTrue);
      expect(kept.pinnedOrder, isNull);
      expect(kept.turns.single.refinement?.text, 'Mine');
      expect(await store.listPairs(), hasLength(1));
    });

    test('the store derives Preference Pairs itself (D47)', () async {
      await create('a');
      await store.appendTurn(
        'a',
        Turn(id: 't1', prompt: 'Q', createdAt: DateTime.now(), responses: [waiting('m', 'A'), waiting('n', 'B')]),
      );
      ModelResponse done(String id, String text, {bool sample = false}) => waiting(id, 'A')
        ..text = text
        ..status = ResponseStatus.done
        ..sample = sample;
      await store.recordResponse('a', 't1', done('m', 'M says'));
      await store.saveRefinement('a', 't1', Refinement(text: 'Mine', savedAt: DateTime.now()));
      expect((await store.listPairs()).map((p) => p.rejectedModelId), ['m']);

      // A response that finishes later joins the pairs.
      await store.recordResponse('a', 't1', done('n', 'N says', sample: true));
      expect((await store.listPairs()).map((p) => p.rejectedModelId).toSet(), {'m', 'n'});

      // Sample pairs are left out of exports unless asked for.
      expect((await store.exportPairs()).split('\n'), hasLength(1));
      expect((await store.exportPairs(includeSample: true)).split('\n'), hasLength(2));

      // A new version replaces the pairs; the versions are kept.
      await store.saveRefinement('a', 't1', Refinement(text: 'Mine, better', savedAt: DateTime.now(), version: 2));
      expect((await store.listPairs()).every((p) => p.chosen == 'Mine, better'), isTrue);
      expect((await store.loadConsultation('a'))!.turns.single.refinementVersions, hasLength(2));

      await store.deleteRefinement('a', 't1');
      expect(await store.listPairs(), isEmpty);
    });

    test('lists come a page at a time', () async {
      for (var i = 0; i < 5; i++) {
        await create('c$i', at: DateTime(2026, 12, 1 + i));
      }
      final first = await store.listConsultations(limit: 2);
      expect(first.items.map((h) => h.id), ['c4', 'c3']);
      final second = await store.listConsultations(limit: 2, cursor: first.nextCursor);
      final third = await store.listConsultations(limit: 2, cursor: second.nextCursor);
      expect(third.items.map((h) => h.id), ['c0']);
      expect(third.nextCursor, isNull);
    });

    test('search finds prompts, responses and Refinements; archived ones only when asked', () async {
      await create('a');
      await store.appendTurn(
        'a',
        Turn(id: 't1', prompt: 'About repositories', createdAt: DateTime.now(), responses: []),
      );
      await create('b');
      await store.appendTurn('b', Turn(id: 't2', prompt: 'Something else', createdAt: DateTime.now(), responses: []));
      await store.saveRefinement('b', 't2', Refinement(text: 'Use a Repository here', savedAt: DateTime.now()));
      expect((await store.search('repositor')).map((h) => h.turnId).toSet(), {'t1', 't2'});
      await store.archive('b');
      expect((await store.search('repositor')).map((h) => h.turnId), ['t1']);
      expect(await store.search('repositor', includeArchived: true), hasLength(2));
    });

    test('the export leaves out sample responses unless asked for', () async {
      await create('a');
      await store.appendTurn(
        'a',
        Turn(id: 't1', prompt: 'Q', createdAt: DateTime.now(), responses: [waiting('m', 'A')..sample = true]),
      );
      expect(await store.exportConsultations(), isNot(contains('"modelId":"m"')));
      expect(await store.exportConsultations(includeSample: true), contains('"modelId":"m"'));
    });

    test('info counts what it holds', () async {
      final seeded = MockKnowledgeCloudService();
      final info = await seeded.info();
      expect(info.sample, isTrue);
      expect(info.consultations, 3);
      expect(info.refinements, 2);
      expect(info.pairs, (await seeded.listPairs()).length);
      expect(info.storageBytes, greaterThan(0));
    });
  });

  group('The app keeps every consultation in the Knowledge Cloud', () {
    Future<(AppState, RecordingGateway)> start() async {
      final base = fastServices();
      final gateway = RecordingGateway();
      final state = AppState(
        Services(
          gateway: gateway,
          onDevice: base.onDevice,
          launcher: base.launcher,
          roster: base.roster,
          knowledgeCloud: MockKnowledgeCloudService(),
          training: base.training,
          memory: base.memory,
          stewardship: base.stewardship,
          config: base.config,
        ),
      );
      await state.load();
      await state.checkAllHealth(); // Consult needs a healthy model
      return (state, gateway);
    }

    Future<void> settle(AppState state) async {
      for (var i = 0; i < 1000 && state.isStreaming; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }

    test("a model's own counts and timings replace the client's, and are stored (C2)", () async {
      final (state, gateway) = await start();
      gateway.usage = const CompletionUsage(
        promptTokens: 42,
        tokens: 7,
        tokensPerSecond: 61.5,
        duration: Duration(milliseconds: 1250),
      );
      state.newConversation();
      final id = state.selectedConversationId!;
      expect(state.sendPrompt('Explain the repository pattern'), isNull);
      await settle(state);
      final stored = (await state.services.knowledgeCloud.loadConsultation(id))!.turns.single.responses;
      for (final r in [...state.selectedConversation!.turns.single.responses, ...stored]) {
        expect(r.status, ResponseStatus.done);
        expect(r.tokens, 7);
        expect(r.promptTokens, 42);
        expect(r.tokensPerSecond, 61.5);
        expect(r.duration, const Duration(milliseconds: 1250));
        expect(r.latency, isNotNull);
      }
    });

    test('a consultation, its responses, Distillation and Refinement are stored as they happen', () async {
      final (state, _) = await start();
      final store = state.services.knowledgeCloud;
      state.newConversation();
      final id = state.selectedConversationId!;
      // Opening a new consultation stores nothing yet.
      expect(await store.loadConsultation(id), isNull);

      expect(state.sendPrompt('Explain the repository pattern'), isNull);
      final stored = (await store.loadConsultation(id))!;
      expect(stored.title, 'Explain the repository pattern');
      expect(stored.activeSince, isNotNull);
      expect(stored.turns.single.responses.every((r) => r.status == ResponseStatus.waiting), isTrue);

      await settle(state);
      var t = (await store.loadConsultation(id))!.turns.single;
      expect(t.responses.every((r) => r.status == ResponseStatus.done && r.text.isNotEmpty), isTrue);
      expect(t.responses.every((r) => r.sample && r.provenance != null), isTrue);
      expect(t.summaryStatus, ResponseStatus.done);
      expect(t.summary, isNotEmpty);

      expect(state.saveRefinement('My own answer.'), isNull);
      t = (await store.loadConsultation(id))!.turns.single;
      expect(t.refinement!.text, 'My own answer.');
      // The store derived the same pairs as the app.
      final storePairs = (await store.listPairs()).where((p) => p.turnId == t.id).map((p) => p.id).toSet();
      expect(storePairs, state.pairs.where((p) => p.turnId == t.id).map((p) => p.id).toSet());
      expect(storePairs, hasLength(t.responses.where(pairable).length));

      // A restart reads it back from the Knowledge Cloud.
      final again = AppState(state.services);
      await again.load();
      expect(again.conversations.first.id, id);
      expect(again.conversations.first.turns.single.refinement!.text, 'My own answer.');
    });

    test('a follow-up prompt sends each model its history, with the Refinement in place of its answer', () async {
      final (state, gateway) = await start();
      state.newConversation();
      state.sendPrompt('First question');
      await settle(state);
      expect(state.saveRefinement('My answer to the first.'), isNull);
      state.sendPrompt('Second question');
      await settle(state);
      for (final messages in gateway.sent.values) {
        expect(messages.map((m) => m.content), ['First question', 'My answer to the first.', 'Second question']);
        expect(messages.map((m) => m.role), [ChatRole.user, ChatRole.assistant, ChatRole.user]);
      }
    });

    test('Reset sample data forgets stored consultations', () async {
      final (state, _) = await start();
      state.newConversation();
      state.sendPrompt('A question');
      await settle(state);
      expect(state.conversations, hasLength(4));
      final store = state.services.knowledgeCloud as MockKnowledgeCloudService;
      await store.reset();
      await state.load();
      await state.checkAllHealth(); // Consult needs a healthy model
      expect(state.conversations, hasLength(3));
    });
  });
}

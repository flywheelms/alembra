import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Future<AppState> loadedState() async {
  final state = AppState(fastServices());
  await state.load();
  return state;
}

Future<void> waitForStreams(AppState state) async {
  for (var i = 0; i < 500 && state.isStreaming; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('load populates every view', () async {
    final state = await loadedState();
    expect(state.loaded, isTrue);
    expect(state.roster, isNotEmpty);
    expect(state.conversations, isNotEmpty);
    expect(state.pairs, isNotEmpty);
    expect(state.checkpoints, isNotEmpty);
    expect(state.memorySources, isNotEmpty);
    expect(state.stewardQueue, isNotEmpty);
  });

  test('sendPrompt fans out to the Active Roster and streams to completion', () async {
    final state = await loadedState();
    state.newConversation();
    final active = state.activeRoster.length;
    expect(state.sendPrompt('Hello roster'), isNull);
    expect(state.selectedTurn!.responses, hasLength(active));
    await waitForStreams(state);
    expect(state.selectedTurn!.responses.every((r) => r.status == ResponseStatus.done && r.text.isNotEmpty), isTrue);
    expect(state.selectedConversation!.title, 'Hello roster');
  });

  test('a description given before the first prompt is kept; a blank one changes nothing', () async {
    final state = await loadedState();
    state.newConversation();
    expect(state.selectedConversation!.title, isEmpty);
    expect(state.selectedConversation!.displayTitle, 'New consultation');
    state.describeConsultation('   ');
    expect(state.selectedConversation!.title, isEmpty);
    state.describeConsultation('  Pricing research  ');
    expect(state.selectedConversation!.title, 'Pricing research');
    expect(state.sendPrompt('Hello roster'), isNull);
    expect(state.selectedConversation!.title, 'Pricing research');
    state.stopStreaming();
  });

  test('sendPrompt rejects empty prompts and a disconnected Gateway', () async {
    final state = await loadedState();
    expect(state.sendPrompt('   '), isNotNull);
    state.toggleGateway();
    expect(state.sendPrompt('Hi'), contains('Gateway'));
  });

  test('Offline Lock consults only On Device Knowledge Cloud models', () async {
    final state = await loadedState();
    state.newConversation();
    state.toggleOfflineLock();
    expect(state.sendPrompt('Offline question'), isNull);
    final sources = state.selectedTurn!.responses.map((r) => state.modelById(r.modelId)!.llmType).toSet();
    expect(sources, {LlmType.onDevice});
    state.stopStreaming();
  });

  test('the Consultation LLM analyzes the responses once they have all arrived', () async {
    final state = await loadedState();
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    expect(turn.summaryStatus, ResponseStatus.waiting);
    await waitForStreams(state);
    expect(turn.summaryStatus, ResponseStatus.done);
    expect(turn.summary, contains('Response A'));
    // It names responses only by blind label.
    for (final r in turn.responses) {
      expect(turn.summary, isNot(contains(state.modelById(r.modelId)!.name)));
    }
  });

  test('tabs: a Model tab per response, then Summary, then Refinement', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    expect(state.summaryTabIndex, n);
    expect(state.refinementTabIndex, n + 1);
    state.selectResponse(n + 1);
    expect(state.activeResponseIndex, n + 1);
    state.cycleResponse(1);
    expect(state.activeResponseIndex, 0);
    state.cycleResponse(-1);
    expect(state.activeResponseIndex, n + 1);
    state.selectResponse(n + 2);
    expect(state.activeResponseIndex, n + 1);
  });

  test('sections: Models reopens on the Model tab last shown (D38)', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    expect(state.section, ConsultationSection.models);
    state.selectResponse(n - 1);
    state.selectSection(ConsultationSection.summary);
    expect(state.section, ConsultationSection.summary);
    expect(state.activeResponseIndex, n);
    state.selectSection(ConsultationSection.refinement);
    expect(state.activeResponseIndex, n + 1);
    state.selectSection(ConsultationSection.models);
    expect(state.activeResponseIndex, n - 1);
  });

  test('only a Refined Winner is training material (D28)', () async {
    final state = await loadedState();
    state.newConversation();
    state.sendPrompt('Pick the best');
    await waitForStreams(state);
    final turn = state.selectedTurn!;
    final n = turn.responses.length;
    List<PreferencePair> turnPairs() => state.pairs.where((p) => p.turnId == turn.id).toList();

    // Marking a Winner alone records no training material.
    state.toggleWinner(0);
    expect(turnPairs(), isEmpty);
    final base = turn.responses[0];

    // A Refinement needs a Winner and an edit; for now any edit qualifies.
    expect(state.saveRefinement('Mine', turn.responses[1].modelId), contains('Mark a Winner'));
    expect(state.saveRefinement(base.text, base.modelId), contains('Refine the Winner first'));
    expect(state.saveRefinement('${base.text}!', base.modelId), isNull);

    // Paired against the original Winner and every other response.
    expect(turnPairs(), hasLength(n));
    expect(turnPairs().every((p) => p.winner == '${base.text}!' && p.winnerModelId == base.modelId), isTrue);
    expect(turnPairs().where((p) => p.loserModelId == base.modelId).single.loser, base.text);

    // Another Winner is not a Loser.
    state.toggleWinner(1);
    expect(turnPairs(), hasLength(n - 1));

    // Unmarking the refined Winner removes its pairs; marking it again restores them.
    state.toggleWinner(0);
    expect(turnPairs(), isEmpty);
    state.toggleWinner(0);
    expect(turnPairs(), hasLength(n - 1));

    state.markNoneAcceptable();
    expect(turnPairs(), isEmpty);
    expect(turn.responses.any((r) => r.winner), isFalse);

    state.markNoneAcceptable();
    state.toggleWinner(0);
    state.discardRefinement();
    expect(turn.refinement, isNull);
    expect(turnPairs(), isEmpty);
  });

  test('sample Preference Pairs all come from Refined Winners', () async {
    final state = await loadedState();
    expect(state.pairs, isNotEmpty);
    final turns = {for (final c in state.conversations) ...c.turns}.toList();
    for (final p in state.pairs) {
      final t = turns.firstWhere((t) => t.id == p.turnId);
      expect(t.refinement, isNotNull);
      expect(p.winner, t.refinement!.text);
    }
  });

  test('there is one Alembra: every view is shown, Data Steward Review only to Data Stewards', () async {
    final state = await loadedState();
    expect(
      state.visibleViews,
      containsAll([AppView.roster, AppView.consultation, AppView.dataset, AppView.training, AppView.memory]),
    );
    expect(state.visibleViews, isNot(contains(AppView.stewardship)));

    await state.saveConfig(state.config.copy()..isDataSteward = true);
    expect(state.visibleViews, contains(AppView.stewardship));
  });

  test('training produces a new active checkpoint', () async {
    final state = await loadedState();
    final before = state.checkpoints.length;
    state.trainNow();
    for (var i = 0; i < 500 && state.training; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(state.checkpoints, hasLength(before + 1));
    expect(state.activeCheckpoint, same(state.checkpoints.first));
  });

  test('rollback only activates checkpoints that passed the Eval Gate', () async {
    final state = await loadedState();
    final failed = state.checkpoints.firstWhere((c) => !c.passedGate);
    state.rollbackTo(failed);
    expect(failed.active, isFalse);
    final older = state.checkpoints.lastWhere((c) => c.passedGate);
    state.rollbackTo(older);
    expect(state.activeCheckpoint, same(older));
  });

  test('dataset filtering and search', () async {
    final state = await loadedState();
    state.setPairFilter(PairFilter.approved);
    expect(state.filteredPairs.every((p) => p.status == PairStatus.approved), isTrue);
    state.setPairFilter(PairFilter.all);
    state.setPairSearch('strategy memo');
    expect(state.filteredPairs, isNotEmpty);
    expect(state.filteredPairs.every((p) => p.prompt.toLowerCase().contains('strategy memo')), isTrue);
  });

  test('Blind Mode hides model names', () async {
    final state = await loadedState();
    final r = state.selectedTurn!.responses.first;
    expect(state.responseLabel(r), isNot(startsWith('Response')));
    state.toggleBlindMode();
    expect(state.responseLabel(r), 'Response ${r.blindLabel}');
  });

  test('cycleResponse wraps around the tabs, Summary and Refinement included', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    expect(state.activeResponseIndex, 0);
    state.cycleResponse(-1);
    expect(state.activeResponseIndex, n + 1);
    state.cycleResponse(1);
    expect(state.activeResponseIndex, 0);
  });
}

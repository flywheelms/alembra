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

  test('sendPrompt rejects empty prompts and a disconnected Gateway', () async {
    final state = await loadedState();
    expect(state.sendPrompt('   '), isNotNull);
    state.toggleGateway();
    expect(state.sendPrompt('Hi'), contains('Gateway'));
  });

  test('Offline Lock excludes frontier models', () async {
    final state = await loadedState();
    state.newConversation();
    state.toggleOfflineLock();
    expect(state.sendPrompt('Offline question'), isNull);
    final sources = state.selectedTurn!.responses.map((r) => state.modelById(r.modelId)!.llmType);
    expect(sources, isNot(contains(LlmType.frontier)));
    state.stopStreaming();
  });

  test('marking Winners records every Winner × Loser pair (placeholder for Q3)', () async {
    final state = await loadedState();
    state.newConversation();
    state.sendPrompt('Pick the best');
    await waitForStreams(state);
    final turn = state.selectedTurn!;
    final n = turn.responses.length;
    state.toggleWinner(0);
    expect(state.pairs.where((p) => p.turnId == turn.id), hasLength(n - 1));
    state.toggleWinner(1);
    expect(state.pairs.where((p) => p.turnId == turn.id), hasLength(2 * (n - 2)));
    state.markNoneAcceptable();
    expect(state.pairs.where((p) => p.turnId == turn.id), isEmpty);
    expect(turn.responses.any((r) => r.winner), isFalse);
  });

  test('Panel 1 views follow the product configuration', () async {
    final state = await loadedState();
    expect(state.visibleViews, contains(AppView.training));
    expect(state.showAccount, isFalse);

    await state.saveConfig(state.config.copy()..product = ProductConfig.alembraTeam);
    expect(state.visibleViews, isNot(contains(AppView.training)));
    expect(state.visibleViews, isNot(contains(AppView.stewardship)));
    expect(state.showAccount, isTrue);
    expect(state.availableRoster.any((m) => m.llmType == LlmType.onDevice), isFalse);
    expect(state.availableRoster.any((m) => m.llmType == LlmType.personalCloud), isFalse);
    expect(state.availableRoster.any((m) => m.llmType == LlmType.sharedCloud), isTrue);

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

  test('cycleResponse wraps around the response tabs', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    expect(state.activeResponseIndex, 0);
    state.cycleResponse(-1);
    expect(state.activeResponseIndex, n - 1);
    state.cycleResponse(1);
    expect(state.activeResponseIndex, 0);
  });
}

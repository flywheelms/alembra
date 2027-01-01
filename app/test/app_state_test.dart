import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'package:alembra/domain/consultation.dart';

Future<AppState> loadedState() async {
  final state = AppState(fastServices());
  await state.load();
  await state.checkAllHealth(); // Consult needs a healthy model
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

  test('the first prompt names a consultation with a name no other has: Hello roster-2', () async {
    final state = await loadedState();
    state.newConversation();
    expect(state.sendPrompt('Hello roster'), isNull);
    await waitForStreams(state);
    state.newConversation();
    expect(state.sendPrompt('Hello roster'), isNull);
    expect(state.selectedConversation!.title, 'Hello roster-2');
    // Stopped before its Distillation, the turn takes the name it gave.
    state.stopConsultation();
    expect(state.selectedConversation!.title, isEmpty);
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
    expect(state.sendPrompt('   '), 'Type a prompt first.');
    expect(state.sendPrompt(' Hi '), 'Type at least ${AppState.minPromptLength} characters.');
    state.toggleGateway();
    expect(state.sendPrompt('Hello'), contains('Gateway'));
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

  test('the Distillation Model analyzes the responses once they have all arrived', () async {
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

  test('tabs: a Model tab per response, then Distillation, then Refinement', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    expect(state.summaryTabIndex, n);
    expect(state.refinementTabIndex, n + 1);
    state.selectResponse(n + 1);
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

  test('only a saved Refinement is training material, paired against every training-eligible response', () async {
    final state = await loadedState();
    state.newConversation();
    state.sendPrompt('Explain it');
    await waitForStreams(state);
    final turn = state.selectedTurn!;
    // Only training-eligible models' responses are paired (D122); the
    // default roster has RAG-only OpenRouter Models too.
    final paired = turn.responses.where(pairable).map((r) => r.modelId).toSet();
    final n = paired.length;
    expect(n, inInclusiveRange(1, turn.responses.length - 1));
    List<PreferencePair> turnPairs() => state.pairs.where((p) => p.turnId == turn.id).toList();

    // Nothing is training material until a Refinement is saved.
    expect(turnPairs(), isEmpty);

    // A Refinement can be written from scratch, but not be empty, a response
    // as it is, or the Distillation as it is.
    expect(state.saveRefinement('   '), contains('empty'));
    expect(state.saveRefinement(' ${turn.responses[1].text}  '), contains('response as it is'));
    if (turn.summary.isNotEmpty) expect(state.saveRefinement(turn.summary), contains('Distillation as it is'));
    expect(state.saveRefinement('My own answer.'), isNull);

    // The Refinement is the chosen side against every finished response.
    expect(turnPairs(), hasLength(n));
    expect(turnPairs().every((p) => p.chosen == 'My own answer.'), isTrue);
    expect(turnPairs().map((p) => p.rejectedModelId).toSet(), paired);

    // Saving again replaces the pairs; discarding removes them.
    expect(state.saveRefinement('${turn.responses[0].text} Refined.'), isNull);
    expect(turnPairs(), hasLength(n));
    expect(turnPairs().every((p) => p.chosen.endsWith('Refined.')), isTrue);
    state.discardRefinement();
    expect(turn.refinement, isNull);
    expect(turnPairs(), isEmpty);
  });

  test('sample Preference Pairs come from saved Refinements, else from the Distillation (D81)', () async {
    final state = await loadedState();
    expect(state.pairs, isNotEmpty);
    final turns = {for (final c in state.conversations) ...c.turns}.toList();
    for (final p in state.pairs) {
      final t = turns.firstWhere((t) => t.id == p.turnId);
      if (t.refinement case final r?) {
        expect(p.source, PairSource.refinement);
        expect(p.chosen, r.text);
      } else {
        expect(p.source, PairSource.distillation);
        expect(p.chosen, TurnDistillationParts.parse(t.summary).distilledResponse.trim());
      }
    }
    expect(state.pairs.map((p) => p.source).toSet(), {PairSource.refinement, PairSource.distillation});
  });

  test('there is one Alembra: every view is shown, Data Steward Review only to Data Stewards', () async {
    final state = await loadedState();
    expect(state.visibleViews, containsAll([AppView.roster, AppView.consultation, AppView.dataset, AppView.training]));
    // Long-Term Memory returns when its implementation begins.
    expect(state.visibleViews, isNot(contains(AppView.memory)));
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

  test('Blind Mode hides model names', () async {
    final state = await loadedState();
    final r = state.selectedTurn!.responses.first;
    expect(state.responseLabel(r), isNot(startsWith('Response')));
    state.toggleBlindMode();
    expect(state.responseLabel(r), 'Response ${r.blindLabel}');
  });

  test('cycleSection moves through Models, Distillation and Refinement, wrapping around', () async {
    final state = await loadedState();
    final n = state.selectedTurn!.responses.length;
    state.selectResponse(1);
    state.cycleSection(1);
    expect(state.section, ConsultationSection.summary);
    state.cycleSection(1);
    expect(state.section, ConsultationSection.refinement);
    state.cycleSection(1);
    // Models reopens on the Model tab last shown.
    expect(state.activeResponseIndex, 1);
    state.cycleSection(-1);
    expect(state.activeResponseIndex, n + 1);
  });

  test('each consultation is on exactly one of Active, Pinned and Archived', () async {
    final state = await loadedState();
    final c = state.conversations.first;
    void onlyOn(CollaborationTab tab) {
      for (final t in CollaborationTab.values) {
        expect(state.consultationsIn(t).any((x) => x.id == c.id), t == tab, reason: '$t');
      }
    }

    onlyOn(CollaborationTab.active);
    state.togglePin(c.id);
    onlyOn(CollaborationTab.pinned);
    state.archiveConsultation(c.id);
    onlyOn(CollaborationTab.archived);
    for (final other in state.conversations) {
      expect(CollaborationTab.values.where((t) => t.lists(other)).length, 1, reason: other.title);
    }
  });

  test('cycleCollaborationTab moves through Active, Pinned and Archived, wrapping around', () async {
    final state = await loadedState();
    expect(state.collaborationTab, CollaborationTab.active);
    state.cycleCollaborationTab(-1);
    expect(state.collaborationTab, CollaborationTab.archived);
    state.cycleCollaborationTab(1);
    expect(state.collaborationTab, CollaborationTab.active);
    state.cycleCollaborationTab(1);
    expect(state.collaborationTab, CollaborationTab.pinned);
  });

  test('an interrupted Distillation is not shown as running, and Distill now or a new pick runs it', () async {
    final state = await loadedState();
    final t = state.selectedTurn!;
    expect(t.responses.every((r) => r.status == ResponseStatus.done || r.status == ResponseStatus.error), isTrue);
    // As a reload leaves a turn whose Distillation failed or was cut short.
    t
      ..summary = ''
      ..summaryModelId =
          'qwen-coder' // a context window the sample responses fit
      ..summaryStatus = ResponseStatus.waiting;
    expect(state.distillationStalled(t), isTrue);
    expect(state.isStreaming, isFalse);

    state.distillNow(t);
    expect(state.distillationStalled(t), isFalse, reason: t.summaryError);
    expect(t.summaryStatus, ResponseStatus.streaming, reason: t.summaryError);
    for (var i = 0; i < 500 && t.summaryStatus == ResponseStatus.streaming; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(t.summaryStatus, ResponseStatus.done);
    expect(t.summary, isNotEmpty);

    // A response a reload cut off is interrupted, not still running.
    final cut = t.responses.first..status = ResponseStatus.streaming;
    expect(state.responseInterrupted(cut), isTrue);
    expect(state.isStreaming, isFalse);
    cut.status = ResponseStatus.done;

    // Picking another Distillation Model for an interrupted turn runs it too.
    t
      ..summary = ''
      ..summaryStatus = ResponseStatus.waiting;
    final other = state.distillationCandidates.firstWhere((m) => m.id != t.summaryModelId && m.contextWindow >= 16384);
    state.setDistillationModel(t, other.id);
    expect(t.summaryStatus, ResponseStatus.streaming);
    expect(t.summaryModelId, other.id);
    state.stopStreaming();
  });
}

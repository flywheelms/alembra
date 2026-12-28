// A consultation's dataset (D79): Dataset Panel 2 lists one dataset per
// consultation, searchable by description, tags and prompts; Consultation
// Panel 3's Dataset button opens it on that consultation alone, where its
// tags are edited and a turn's data can be deleted.

import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show waitForStreams;
import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

Future<AppState> stateOn(MockKnowledgeCloudService store) async {
  final state = AppState(fastServices(knowledgeCloud: store));
  await state.load();
  await state.checkAllHealth();
  return state;
}

Future<String> consult(AppState state, String prompt, {String? title}) async {
  state.setView(AppView.consultation);
  state.showCollaborationTab(CollaborationTab.active);
  state.newConversation();
  if (title != null) state.describeConsultation(title);
  expect(state.sendPrompt(prompt), isNull);
  await waitForStreams(state);
  return state.selectedConversationId!;
}

List<String> listed(AppState state) => [for (final c in state.datasetConsultations) c.id];

void main() {
  test('Panel 2 lists one dataset per consultation with turns, and searches descriptions, tags and prompts', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final a = await consult(state, 'How do glaciers move?', title: 'Glaciology');
    final b = await consult(state, 'Best sourdough hydration?', title: 'Baking');
    state.newConversation(); // no turns: no dataset
    final empty = state.selectedConversationId!;
    expect(listed(state), containsAll([a, b]));
    expect(listed(state), isNot(contains(empty)));

    state.setDatasetSearch('glacio');
    expect(listed(state), [a]);
    state.setDatasetSearch('HYDRATION');
    expect(listed(state), [b], reason: 'prompts, any case');
    state.addConsultationTag(a, 'Earth Science');
    state.setDatasetSearch('earth');
    expect(listed(state), [a], reason: 'tags');
  });

  test('opening from a consultation lists only it, with its description in the search', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final a = await consult(state, 'Question one', title: 'Same words');
    final b = await consult(state, 'Question two', title: 'Same words too');
    state.openDatasetFor(a);
    expect(state.view, AppView.dataset);
    expect(state.datasetSearch, 'Same words');
    expect(listed(state), [a], reason: 'only this consultation, though another matches the words');
    expect(state.datasetConsultation!.id, a);
    // Editing the search lists all that match again.
    state.setDatasetSearch('Same words');
    expect(listed(state), containsAll([a, b]));
  });

  test('tags are kept once, normalized, sorted, and in the next session', () async {
    final store = MockKnowledgeCloudService();
    final state = await stateOn(store);
    final a = await consult(state, 'Tag me');
    state.addConsultationTag(a, '  Climate   Policy ');
    state.addConsultationTag(a, 'climate policy');
    state.addConsultationTag(a, 'Arctic');
    state.addConsultationTag(a, '   ');
    final c = state.conversations.firstWhere((c) => c.id == a);
    expect(c.tags, ['arctic', 'climate policy']);
    state.removeConsultationTag(a, 'arctic');
    expect(c.tags, ['climate policy']);
    expect(state.allConsultationTags, contains('climate policy'));

    await Future<void>.delayed(Duration.zero);
    final next = await stateOn(store);
    expect(next.conversations.firstWhere((c) => c.id == a).tags, ['climate policy']);
  });

  test('deleting a turn deletes its data and the consultation no longer shows it', () async {
    final store = MockKnowledgeCloudService();
    final state = await stateOn(store);
    final a = await consult(state, 'First turn');
    state.sendPrompt('Second turn');
    await waitForStreams(state);
    final c = state.conversations.firstWhere((c) => c.id == a);
    final second = c.turns.last;
    expect(state.saveRefinement('My own answer, refined.'), isNull);
    expect(state.pairsOf(second), isNotEmpty);
    expect(state.selectedTurnId, second.id);

    state.deleteTurn(a, second.id);
    expect(c.turns.map((t) => t.prompt), ['First turn']);
    expect(state.pairs.where((p) => p.turnId == second.id), isEmpty);
    expect(state.selectedTurnId, c.turns.single.id);
    await Future<void>.delayed(Duration.zero);
    final stored = (await store.loadConsultation(a))!;
    expect(stored.turns.map((t) => t.id), isNot(contains(second.id)));
    expect((await store.listPairs()).where((p) => p.turnId == second.id), isEmpty);
  });

  group('the views', () {
    testWidgets('Consultation Panel 3\'s Dataset button opens its dataset, where tags are edited', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      expect(c.turns, isNotEmpty);
      // Right of Share.
      final share = tester.getCenter(find.byKey(const Key('share-consultation')));
      final dataset = tester.getCenter(find.byKey(const Key('open-dataset')));
      expect(dataset.dx, greaterThan(share.dx));
      expect((dataset.dy - share.dy).abs(), lessThan(2));

      await tester.tap(find.byKey(const Key('open-dataset')));
      await tester.pumpAndSettle();
      expect(state.view, AppView.dataset);
      expect(tester.widget<TextField>(find.byKey(const Key('dataset-search'))).controller!.text, c.displayTitle);
      expect(find.byWidgetPredicate((w) => w is ListTile && '${w.key}'.contains('dataset-row-')), findsOneWidget);
      expect(find.byKey(ValueKey('dataset-row-${c.id}')), findsOneWidget);
      // Tags come first in Panel 3, then each turn.
      final tags = tester.getTopLeft(find.byKey(const Key('dataset-tags'))).dy;
      final firstTurn = tester.getTopLeft(find.byKey(ValueKey('dataset-turn-${c.turns.first.id}'))).dy;
      expect(tags, lessThan(firstTurn));
      // The Distillation names its model and the configuration version it used.
      final t = c.turns.first;
      expect(
        find.descendant(
          of: find.byKey(ValueKey('dataset-turn-${t.id}')),
          matching: find.text('Distillation · ${state.modelById(t.summaryModelId!)!.name} · Configuration 1.0'),
        ),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('add-tag')), 'Strategy');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(c.tags, contains('strategy'));
      expect(find.byKey(const ValueKey('tag-strategy')), findsOneWidget);

      await tester.tap(
        find.descendant(of: find.byKey(const ValueKey('tag-strategy')), matching: find.byTooltip('Delete tag')),
      );
      await tester.pumpAndSettle();
      expect(c.tags, isNot(contains('strategy')));
    });

    testWidgets('Open consultation shows it in Consultation Panel 3, switching Panel 2 to its tab', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      for (final (tab, put) in [
        (CollaborationTab.pinned, () => state.togglePin(c.id)),
        (CollaborationTab.archived, () => state.archiveConsultation(c.id)),
      ]) {
        put();
        state.showCollaborationTab(CollaborationTab.active);
        state.openDatasetFor(c.id);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dataset-open-consultation')));
        await tester.pumpAndSettle();
        expect(state.view, AppView.consultation);
        expect(state.collaborationTab, tab);
        expect(state.shownConversation, c, reason: 'Panel 3 shows it, not "No consultation selected"');
        expect(find.text('No consultation selected.'), findsNothing);
      }
    });

    testWidgets('Delete turn asks first, then removes it from the consultation', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      final t = c.turns.first;
      final count = c.turns.length;
      state.openDatasetFor(c.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('delete-turn-${t.id}')));
      await tester.pumpAndSettle();
      expect(find.text('Delete turn 1?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delete-turn-confirm')));
      await tester.pumpAndSettle();
      expect(c.turns, hasLength(count - 1));
      expect(c.turns, isNot(contains(t)));
      expect(find.byKey(ValueKey('dataset-turn-${t.id}')), findsNothing);
    });
  });

  test('a tag is a field of its own: normalizeTag', () {
    expect(Conversation.normalizeTag('  Machine   Learning\n'), 'machine learning');
    expect(Conversation.normalizeTag('   '), isEmpty);
  });
}

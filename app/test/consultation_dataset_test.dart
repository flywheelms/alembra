// A consultation's dataset (D79): Dataset Panel 2 lists one dataset per
// consultation, searchable by description, tags and prompts; Consultation
// Panel 3's Dataset button opens it on that consultation alone, where its
// tags are edited and a turn's data can be deleted.

import 'dart:convert';

import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/domain/consultation.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/links.dart';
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
  test('Panel 2 lists one dataset per consultation with turns, searching what the Search drop-down picks', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final a = await consult(state, 'How do glaciers move?', title: 'Glaciology');
    final b = await consult(state, 'Best sourdough hydration?', title: 'Baking');
    state.newConversation(); // no turns: no dataset
    final empty = state.selectedConversationId!;
    expect(listed(state), containsAll([a, b]));
    expect(listed(state), isNot(contains(empty)));
    state.addConsultationTag(b, 'Glacial pace');

    // Description & Tags, the default.
    expect(state.datasetSearchField, DatasetSearchField.descriptionAndTags);
    state.setDatasetSearch('GLACI');
    expect(listed(state), unorderedEquals([a, b]), reason: 'a description and a tag, any case');
    state.setDatasetSearchField(DatasetSearchField.description);
    expect(listed(state), [a]);
    state.setDatasetSearchField(DatasetSearchField.tags);
    expect(listed(state), [b]);
    // Prompts only when picked, or with All.
    state.setDatasetSearchField(DatasetSearchField.descriptionAndTags);
    state.setDatasetSearch('hydration');
    expect(listed(state), isEmpty);
    state.setDatasetSearchField(DatasetSearchField.prompts);
    expect(listed(state), [b]);
    state.setDatasetSearch('glaci');
    expect(listed(state), [a], reason: 'only a\'s prompt says glaciers');
    state.setDatasetSearchField(DatasetSearchField.all);
    expect(listed(state), unorderedEquals([a, b]));

    // Import Source: who shared an imported consultation (D80).
    final imported = Conversation(
      id: 'imported',
      title: 'From a colleague',
      turns: [Turn(id: 'imported-t1', prompt: 'Q', createdAt: DateTime(2026, 12, 28), responses: [])],
      importedFrom: ImportSource(name: 'Grace Hopper', email: 'grace@example.com', sharedAt: DateTime(2026, 12, 27)),
    );
    state.conversations.add(imported);
    state.setDatasetSearchField(DatasetSearchField.importSource);
    state.setDatasetSearch('hopper');
    expect(listed(state), ['imported']);
    state.setDatasetSearch('example.com');
    expect(listed(state), ['imported'], reason: 'or the email');
    state.setDatasetSearch('glaci');
    expect(listed(state), isEmpty, reason: 'the user\'s own consultations have no import source');
    state.setDatasetSearchField(DatasetSearchField.all);
    state.setDatasetSearch('hopper');
    expect(listed(state), ['imported'], reason: 'All includes the import source');
  });

  test(
    'a consultation deleted from the lists with its data kept stays in the Dataset view until its data is deleted',
    () async {
      final store = MockKnowledgeCloudService();
      final state = await stateOn(store);
      final a = await consult(state, 'Keep my data', title: 'Kept');
      state.removeConsultation(a);
      await pumpEventQueue();
      for (final tab in CollaborationTab.values) {
        expect(state.consultationsIn(tab).map((c) => c.id), isNot(contains(a)), reason: tab.label);
      }
      expect(listed(state), contains(a));
      state.addConsultationTag(a, 'still mine');
      expect(state.datasetConsultations.firstWhere((c) => c.id == a).tags, ['still mine']);

      // After a reload too.
      final again = await stateOn(store);
      expect(listed(again), contains(a));
      expect(again.consultationsIn(CollaborationTab.active).map((c) => c.id), isNot(contains(a)));
      expect(again.conversations.map((c) => c.id), isNot(contains(a)), reason: 'nothing but the Dataset view lists it');

      // Deleting its data is what takes it away.
      again.deleteDataset(a);
      await pumpEventQueue();
      expect(listed(again), isNot(contains(a)));
      expect(listed(await stateOn(store)), isNot(contains(a)));
    },
  );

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
    testWidgets('Dataset, right of Share on a consultation\'s row, opens its dataset, where tags are edited (D100)', (
      tester,
    ) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      expect(c.turns, isNotEmpty);
      expect(find.byKey(const Key('open-dataset')), findsNothing, reason: 'no longer in Panel 3');
      final share = tester.getCenter(find.byKey(Key('share-${c.id}')));
      final dataset = tester.getCenter(find.byKey(Key('dataset-${c.id}')));
      expect(dataset.dx, greaterThan(share.dx));
      expect((dataset.dy - share.dy).abs(), lessThan(2));

      await tester.tap(find.byKey(Key('dataset-${c.id}')));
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
          matching: find.text(
            'Distillation · ${state.modelById(t.summaryModelId!)!.name} · Configuration Standard 1.0',
          ),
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

    testWidgets('Delete, right of Open consultation, warns that it also leaves the Consultations view', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      final turnIds = {for (final t in c.turns) t.id};
      expect(state.pairs.where((p) => turnIds.contains(p.turnId)), isNotEmpty);
      state.openDatasetFor(c.id);
      await tester.pumpAndSettle();
      final open = tester.getCenter(find.byKey(const Key('dataset-open-consultation')));
      final delete = tester.getCenter(find.byKey(const Key('dataset-delete')));
      expect(delete.dx, greaterThan(open.dx));
      expect((delete.dy - open.dy).abs(), lessThan(2));

      // Cancel changes nothing.
      await tester.tap(find.byKey(const Key('dataset-delete')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dataset-delete-warning')), findsOneWidget);
      expect(find.textContaining('also deleted from the Consultations view: it leaves the Active tab'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.conversations, contains(c));

      await tester.tap(find.byKey(const Key('dataset-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dataset-delete-confirm')));
      await tester.pumpAndSettle();
      expect(state.conversations, isNot(contains(c)));
      expect(state.consultationsIn(CollaborationTab.active), isNot(contains(c)));
      expect(state.pairs.where((p) => turnIds.contains(p.turnId)), isEmpty);
      // The search that held only it lists every consultation again.
      expect(state.datasetScopeId, isNull);
      expect(tester.widget<TextField>(find.byKey(const Key('dataset-search'))).controller!.text, isEmpty);
      expect(find.byKey(ValueKey('dataset-row-${c.id}')), findsNothing);
      expect(state.datasetConsultations, isNotEmpty);
    });

    testWidgets('a consultation deleted from the lists shows its data, says so, and deletes without the warning', (
      tester,
    ) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      state.removeConsultation(c.id);
      state.setView(AppView.dataset);
      state.selectDataset(c.id);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('dataset-row-${c.id}')), findsOneWidget);
      expect(find.byKey(const Key('dataset-removed-note')), findsOneWidget);
      expect(tester.widget<TextButton>(find.byKey(const Key('dataset-open-consultation'))).onPressed, isNull);

      await tester.tap(find.byKey(const Key('dataset-delete')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dataset-delete-warning')),
        findsNothing,
        reason: 'no longer in the Consultations view',
      );
      await tester.tap(find.byKey(const Key('dataset-delete-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('dataset-row-${c.id}')), findsNothing);
    });

    testWidgets('Panel 2\'s Export JSONL saves the consultations it lists, one per line', (tester) async {
      final saved = <String, String>{};
      final previous = textFileSaver;
      textFileSaver = (name, text) async {
        saved[name] = text;
        return '/home/me/Downloads/$name';
      };
      addTearDown(() => textFileSaver = previous);
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.setView(AppView.dataset);
      await tester.pumpAndSettle();
      final listedNow = [for (final c in state.datasetConsultations) c.id];
      expect(listedNow.length, greaterThan(1));

      await tester.tap(find.byKey(const Key('dataset-export-listed')));
      await tester.pumpAndSettle();
      final (name, text) = (saved.keys.single, saved.values.single);
      expect(name, matches(RegExp(r'^alembra-consultations-\d{4}-\d{2}-\d{2}-\d{4}\.jsonl$')));
      final lines = [for (final l in text.split('\n')) jsonDecode(l) as Map<String, Object?>];
      expect(lines.map((j) => j['id']), listedNow);
      expect(lines.first['turns'], isNotEmpty);
      expect(find.textContaining('Exported ${listedNow.length} consultations to /home/me/Downloads/'), findsOneWidget);

      // A search narrows what is exported.
      saved.clear();
      final one = state.datasetConsultations.first;
      state.setView(AppView.consultation);
      state.openDatasetFor(one.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dataset-export-listed')));
      await tester.pumpAndSettle();
      expect([for (final l in saved.values.single.split('\n')) (jsonDecode(l) as Map)['id']], [one.id]);

      // Nothing listed, nothing to export.
      state.setDatasetSearch('no consultation says this');
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(find.byKey(const Key('dataset-export-listed'))).onPressed, isNull);
    });

    testWidgets('Panel 3\'s Export JSONL saves only its consultation, the same way', (tester) async {
      final saved = <String, String>{};
      final previous = textFileSaver;
      textFileSaver = (name, text) async {
        saved[name] = text;
        return name; // as in the browser
      };
      addTearDown(() => textFileSaver = previous);
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      state.describeConsultation('Glaciers & Ice: a review');
      state.openDatasetFor(c.id);
      state.setDatasetSearch(''); // Panel 2 lists them all; Panel 3 still shows this one
      state.selectDataset(c.id);
      await tester.pumpAndSettle();
      expect(state.datasetConsultations.length, greaterThan(1));

      await tester.tap(find.byKey(const Key('dataset-export-one')));
      await tester.pumpAndSettle();
      final (name, text) = (saved.keys.single, saved.values.single);
      expect(name, matches(RegExp(r'^alembra-consultation-glaciers-ice-a-review-\d{4}-\d{2}-\d{2}-\d{4}\.jsonl$')));
      expect(text, state.datasetExportJsonl(only: c));
      expect(text.split('\n'), hasLength(1));
      expect((jsonDecode(text) as Map)['id'], c.id);
      expect(find.text('Exported 1 consultation as $name.'), findsOneWidget);
    });

    testWidgets('the search is two rows: a Search drop-down, then the search field', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.setView(AppView.dataset);
      await tester.pumpAndSettle();
      final dropdown = find.byKey(const Key('dataset-search-field'));
      expect(find.text('Search:'), findsOneWidget);
      expect(tester.getTopLeft(dropdown).dy, lessThan(tester.getTopLeft(find.byKey(const Key('dataset-search'))).dy));
      expect(find.text('Search descriptions and tags'), findsOneWidget);

      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      for (final label in ['Description', 'Tags', 'Description & Tags', 'Import Source', 'Prompts', 'All']) {
        expect(find.text(label), findsWidgets);
      }
      await tester.tap(find.text('Tags').last);
      await tester.pumpAndSettle();
      expect(state.datasetSearchField, DatasetSearchField.tags);
      expect(find.text('Search tags'), findsOneWidget);
    });

    testWidgets('the count line reads how many consultations are listed, of all of them', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.setView(AppView.dataset);
      await tester.pumpAndSettle();
      final total = state.datasetTotal;
      expect(total, greaterThan(1));
      String line() => tester.widget<Text>(find.byKey(const Key('dataset-count'))).data!;
      expect(line(), '$total of $total Consultations');

      final one = state.datasetConsultations.first;
      state.setDatasetSearchField(DatasetSearchField.prompts);
      state.setDatasetSearch(one.turns.first.prompt);
      await tester.pumpAndSettle();
      final listed = state.datasetConsultations.length;
      expect(listed, lessThan(total));
      expect(line(), '$listed of $total Consultations');
    });

    testWidgets('Approve all approves every pair of a turn, then is disabled', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1600));
      final state = appStateOf(tester);
      final c = state.conversations.firstWhere((c) => c.turns.any((t) => state.pairsOf(t).length > 1));
      final t = c.turns.firstWhere((t) => state.pairsOf(t).length > 1);
      state.setPairStatus(state.pairsOf(t).first, PairStatus.excluded);
      state.setView(AppView.consultation);
      state.openDatasetFor(c.id);
      await tester.pumpAndSettle();
      final button = find.byKey(ValueKey('approve-all-${t.id}'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(state.pairsOf(t).every((p) => p.status == PairStatus.approved), isTrue);
      expect(tester.widget<ButtonStyleButton>(button).onPressed, isNull);
    });

    testWidgets('a RAG-only model is listed under the pairs with a note, and has no pair (D122)', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1600));
      final state = appStateOf(tester);
      bool hasRagOnly(Turn t) =>
          state.pairsOf(t).isNotEmpty &&
          t.responses.any((r) => r.provenance?.governance == Governance.ragOnly && r.status == ResponseStatus.done);
      final c = state.conversations.firstWhere((c) => c.turns.any(hasRagOnly));
      final t = c.turns.firstWhere(hasRagOnly);
      final rag = t.responses.firstWhere((r) => r.provenance?.governance == Governance.ragOnly);
      expect(state.pairsOf(t).map((p) => p.rejectedModelId), isNot(contains(rag.modelId)));
      state.setView(AppView.consultation);
      state.openDatasetFor(c.id);
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey('unpaired-${t.id}-${rag.modelId}'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      final name = state.modelById(rag.modelId)!.name;
      expect(
        find.descendant(
          of: row,
          matching: find.text('$name: RAG-only, so no Preference Pair is generated from its response'),
        ),
        findsOneWidget,
      );
      final tip = tester.widget<Tooltip>(find.ancestor(of: row, matching: find.byType(Tooltip)).first);
      expect(tip.message, startsWith('Alembra generates no Preference Pairs from RAG-only responses.'));
    });

    testWidgets('a pair reads which answer it prefers, opens side by side, and ? explains pairs', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1600));
      final state = appStateOf(tester);
      final c = state.conversations.firstWhere((c) => c.turns.any((t) => state.pairsOf(t).isNotEmpty));
      final t = c.turns.firstWhere((t) => state.pairsOf(t).isNotEmpty);
      final p = state.pairsOf(t).first;
      final model = state.modelById(p.rejectedModelId)?.name ?? p.rejectedModelId;
      final chosen = p.source == PairSource.refinement ? 'Your Refinement' : 'The Distillation';
      state.setView(AppView.consultation);
      state.openDatasetFor(c.id);
      await tester.pumpAndSettle();
      final toggle = find.byKey(ValueKey('pair-toggle-${p.id}'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: toggle, matching: find.text("$chosen preferred over $model's response")),
        findsOneWidget,
      );
      expect(find.textContaining(' › '), findsNothing);

      // Side by side: the preferred answer on the left, the rejected response on the right.
      final compare = find.byKey(ValueKey('pair-compare-${p.id}'));
      expect(compare, findsNothing);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(compare, findsOneWidget);
      final left = find.descendant(of: compare, matching: find.textContaining('Preferred: '));
      final right = find.descendant(of: compare, matching: find.text("Rejected: $model's response"));
      expect(tester.getCenter(left).dx, lessThan(tester.getCenter(right).dx));
      final texts = tester
          .widgetList<SelectableText>(find.descendant(of: compare, matching: find.byType(SelectableText)))
          .map((w) => w.data)
          .toList();
      expect(texts, [p.chosen, p.rejected]);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(compare, findsNothing);

      // The ? right of Approve all explains how pairs work.
      final help = find.byKey(ValueKey('pairs-help-${t.id}'));
      final approveAll = find.byKey(ValueKey('approve-all-${t.id}'));
      expect(tester.getCenter(help).dx, greaterThan(tester.getCenter(approveAll).dx));
      await tester.tap(help);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pairs-help-dialog')), findsOneWidget);
      expect(find.text('Where the pairs come from'), findsOneWidget);
      expect(find.text('Approve, Exclude and Delete'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pairs-help-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('pairs-help-dialog')), findsNothing);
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

    testWidgets('Delete in Panel 3\'s header deletes the selected turn and its data (D97)', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      final t = state.selectedTurn!;
      final number = c.turns.indexOf(t) + 1;
      final count = c.turns.length;
      final delete = find.byKey(const Key('delete-selected-turn'));
      expect(find.byKey(const Key('share-consultation')), findsNothing, reason: 'Share is on the row in Panel 2');

      // Cancel keeps it.
      await tester.tap(delete);
      await tester.pumpAndSettle();
      expect(find.text('Delete turn $number?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(c.turns, contains(t));

      expect(state.saveRefinement('My own answer, refined for this test.'), isNull);
      expect(state.pairsOf(t), isNotEmpty);
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('delete-turn-confirm')));
      await tester.pumpAndSettle();
      expect(c.turns, hasLength(count - 1));
      expect(c.turns, isNot(contains(t)));
      expect(state.pairs.where((p) => p.turnId == t.id), isEmpty);
      expect(state.selectedTurn, isNot(t));
      // And from the stored data.
      final stored = await state.services.knowledgeCloud.loadConsultation(c.id);
      expect(stored!.turns.map((x) => x.id), isNot(contains(t.id)));
      expect((await state.services.knowledgeCloud.listPairs()).where((p) => p.turnId == t.id), isEmpty);
    });
  });

  test('rebuilt pairs keep their review when their content is unchanged', () {
    PreferencePair pair(String chosen, {PairStatus status = PairStatus.pending, List<String>? tags}) => PreferencePair(
      id: 'p',
      turnId: 't',
      prompt: 'Q',
      chosen: chosen,
      rejectedModelId: 'm',
      rejected: 'R',
      createdAt: DateTime(2027),
      status: status,
      tags: tags,
    );
    final old = pair('A', status: PairStatus.approved, tags: ['x']);
    final same = keepReviews([pair('A')], [old]).single;
    expect(same.status, PairStatus.approved);
    expect(same.tags, ['x']);
    expect(same.trainingKey, old.trainingKey);
    final edited = keepReviews([pair('A, edited')], [old]).single;
    expect(edited.status, PairStatus.pending);
    expect(edited.trainingKey, isNot(old.trainingKey));
  });

  test('a tag is a field of its own: normalizeTag', () {
    expect(Conversation.normalizeTag('  Machine   Learning\n'), 'machine learning');
    expect(Conversation.normalizeTag('   '), isEmpty);
  });
}

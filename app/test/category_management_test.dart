import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/brand.dart';
import 'package:alembra/ui/views/category_manager.dart';
import 'package:alembra/ui/views/roster_view.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show openView, pumpApp;

AppState stateOf(WidgetTester tester) => AppScope.of(tester.element(find.byType(RosterList)));

void main() {
  testWidgets('each category header has a Manage button; the panel header has no add buttons', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    expect(find.byTooltip('Add a model'), findsNothing);
    expect(find.byTooltip('Pull an On Device model (Ollama)'), findsNothing);
    for (final type in LlmType.values) {
      expect(find.byKey(ValueKey('manage-${type.name}')), findsOneWidget, reason: type.name);
      expect(find.byTooltip('Manage ${type.label} models'), findsOneWidget);
      // The category icon stays beside the label.
      expect(find.byIcon(type.icon), findsWidgets);
    }
  });

  testWidgets('Panel 2 starts wide enough to show every category name in full', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    for (final type in LlmType.values) {
      final header = find.ancestor(
        of: find.byKey(ValueKey('roster-header-rule-${type.name}')),
        matching: find.byType(Column),
      );
      final label = find.descendant(of: header.first, matching: find.text(type.label));
      final paragraph = tester.renderObject<RenderParagraph>(label);
      expect(paragraph.didExceedMaxLines, isFalse, reason: type.label);
    }
  });

  testWidgets('an empty category is still shown, and invites the user to manage it', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    stateOf(tester).removeModel('team-llm');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('roster-header-rule-sharedKnowledgeCloud')), findsOneWidget);
    final empty = find.byKey(const ValueKey('empty-category-sharedKnowledgeCloud'));
    expect(find.descendant(of: empty, matching: find.text('Join a Shared Knowledge Cloud')), findsOneWidget);
    await tester.tap(empty);
    await tester.pumpAndSettle();
    expect(find.text('MANAGE SHARED KNOWLEDGE CLOUD'), findsOneWidget);
    expect(find.byKey(const Key('shared-invite')), findsOneWidget);
  });

  testWidgets('Manage Frontier Models adds a model through its provider, RAG-only, and shows it', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
    await tester.pumpAndSettle();
    expect(find.text('MANAGE FRONTIER MODELS'), findsOneWidget);
    expect(find.byType(CategoryManager), findsOneWidget);

    await tester.tap(find.byKey(const Key('frontier-provider')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mistral').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('frontier-model-name')), 'Mistral Large');
    await tester.tap(find.byKey(const Key('add-frontier')));
    await tester.pumpAndSettle();

    final state = stateOf(tester);
    final added = state.roster.last;
    expect(added.name, 'Mistral Large');
    expect(added.llmType, LlmType.frontierSaas);
    expect(added.provider, 'Mistral via LiteLLM');
    expect(added.governance, Governance.ragOnly);
    // Panel 3 moves on to the new model's details.
    expect(state.managedCategory, isNull);
    expect(state.selectedModelId, added.id);
    expect(find.byType(CategoryManager), findsNothing);
  });

  testWidgets('Manage On Device Knowledge Cloud pulls a model by its Ollama tag', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-onDevice')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-on-device')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab-ollama')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('ollama-tag')), 'phi4:14b');
    await tester.tap(find.byKey(const Key('pull-on-device')));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('Downloading phi4:14b'), findsWidgets);
    await tester.pumpAndSettle();
    final added = stateOf(tester).roster.last;
    expect(added.name, 'phi4:14b');
    expect(added.llmType, LlmType.onDevice);
  });

  testWidgets('a model is removed from its details page after confirming', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    await openView(tester, 'Model Library');
    final state = stateOf(tester);
    state.toggleActive('gemma-12b');
    await tester.tap(find.text('Gemma 3 12B'));
    await tester.pumpAndSettle();

    // The details page is a lazy list: scroll until the button is built.
    await tester.scrollUntilVisible(
      find.byKey(const Key('remove-model')),
      200,
      scrollable: find.descendant(of: find.byType(DetailBody), matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove-model')));
    await tester.pumpAndSettle();
    expect(find.text('Remove Gemma 3 12B?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(state.modelById('gemma-12b'), isNotNull);

    await tester.tap(find.byKey(const Key('remove-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-remove')));
    await tester.pumpAndSettle();
    expect(state.modelById('gemma-12b'), isNull);
    expect(state.activeRoster.map((m) => m.id), isNot(contains('gemma-12b')));
    expect(find.text('Gemma 3 12B'), findsNothing);
  });

  test('a removed model stays removed after a reload', () async {
    final db = seededMockFirestore();
    final first = AppState(fastServices(firestore: db));
    await first.load();
    first.removeModel('llama-8b');
    expect(db.get(FirestorePaths.rosterModel(mockUid, 'llama-8b')), isNull);

    final second = AppState(fastServices(firestore: db));
    await second.load();
    expect(second.modelById('llama-8b'), isNull);
  });

  test('the command palette can open each management page', () async {
    final state = AppState(fastServices());
    await state.load();
    state.manageCategory(LlmType.personalKnowledgeCloud);
    expect(state.view, AppView.roster);
    expect(state.managedCategory, LlmType.personalKnowledgeCloud);
    state.selectModel('claude');
    expect(state.managedCategory, isNull);
  });
}

import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/openrouter_catalog.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/brand.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/views/category_manager.dart';
import 'package:alembra/ui/views/roster_view.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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

  testWidgets('with no OpenRouter Models, the Library says what they are and how to add one', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    final state = stateOf(tester);
    expect(find.byKey(const ValueKey('empty-category-help-frontierSaas')), findsNothing);
    for (final m in state.roster.where((m) => m.llmType == LlmType.frontierSaas).toList()) {
      state.removeModel(m.id);
    }
    await tester.pumpAndSettle();
    final help = find.byKey(const ValueKey('empty-category-help-frontierSaas'));
    expect(help, findsOneWidget);
    expect(tester.widget<Text>(help).data, startsWith('No OpenRouter Models in your Library yet.'));
    expect(find.byKey(const ValueKey('empty-category-help-sharedKnowledgeCloud')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('empty-category-frontierSaas')));
    await tester.pumpAndSettle();
    expect(find.text('MANAGE OPENROUTER MODELS'), findsOneWidget);
  });

  Future<void> openAddFrontier(WidgetTester tester, {OpenRouterCatalog? openRouter}) async {
    await pumpApp(tester, size: const Size(1600, 1400), openRouter: openRouter);
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
    await tester.pumpAndSettle();
    expect(find.text('MANAGE OPENROUTER MODELS'), findsOneWidget);
    expect(find.byType(CategoryManager), findsOneWidget);
    await tester.tap(find.byKey(const Key('add-frontier')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-frontier-dialog')), findsOneWidget);
  }

  TextField field(WidgetTester tester, String key) => tester.widget<TextField>(find.byKey(Key(key)));
  Finder confirm() => find.byKey(const Key('add-frontier-confirm'));

  testWidgets('Add model in Frontier Models suggests the newest model from OpenRouter, RAG-only by default', (
    tester,
  ) async {
    await openAddFrontier(tester);
    // Claude first, with Anthropic's newest model, ready: Add model has the focus.
    expect(field(tester, 'frontier-model-id').controller!.text, 'anthropic/claude-opus-5.6');
    expect(field(tester, 'frontier-display-name').controller!.text, 'Claude Opus 5.6');
    expect(find.text(r'1M tokens of context · $4 in, $20 out per 1M tokens'), findsOneWidget);
    expect(tester.widget<FilledButton>(confirm()).focusNode!.hasFocus, isTrue);
    expect(find.text('Get your Anthropic key'), findsOneWidget);
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('training-data-toggle'))).value, isFalse);

    // The list has Anthropic's models, newest first, without variants.
    await tester.tap(find.byKey(const Key('frontier-openrouter-model')));
    await tester.pumpAndSettle();
    expect(find.text('Claude Opus 5.6 (batch)'), findsNothing);
    await tester.tap(find.text('Claude Sonnet 5.6').last);
    await tester.pumpAndSettle();
    expect(field(tester, 'frontier-model-id').controller!.text, 'anthropic/claude-sonnet-5.6');
    expect(field(tester, 'frontier-display-name').controller!.text, 'Claude Sonnet 5.6');

    await tester.tap(find.byKey(const ValueKey('frontier-preset-Mistral')));
    await tester.pumpAndSettle();
    expect(field(tester, 'frontier-model-id').controller!.text, 'mistralai/pixtral-large-2502');
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-frontier-dialog')), findsNothing);

    final state = stateOf(tester);
    final added = state.roster.last;
    expect(added.name, 'Pixtral Large 2502');
    expect(added.providerModelId, 'mistralai/pixtral-large-2502');
    expect(added.llmType, LlmType.frontierSaas);
    expect(added.provider, 'Mistral');
    expect(added.openWeight, isFalse);
    expect(added.governance, Governance.ragOnly);
    // Panel 3 moves on to the new model's details, with the same toggle.
    expect(state.managedCategory, isNull);
    expect(state.selectedModelId, added.id);
    expect(find.byType(CategoryManager), findsNothing);
    expect(find.text('mistralai/pixtral-large-2502'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('training-data-toggle')));
    await tester.tap(find.byKey(const Key('training-data-toggle')));
    await tester.pumpAndSettle();
    expect(added.governance, Governance.trainingEligible);
  });

  testWidgets('Gemini lists only text models that are not open-weight', (tester) async {
    await openAddFrontier(tester);
    await tester.tap(find.byKey(const ValueKey('frontier-preset-Gemini')));
    await tester.pumpAndSettle();
    expect(field(tester, 'frontier-model-id').controller!.text, 'google/gemini-helium');
    await tester.tap(find.byKey(const Key('frontier-openrouter-model')));
    await tester.pumpAndSettle();
    expect(find.text('Nano Banana 3'), findsNothing);
    expect(find.text('Gemma 4 27B'), findsNothing);
  });

  testWidgets('the Add a Frontier Model dialog can allow training, needs a Model ID, and refuses a duplicate', (
    tester,
  ) async {
    await openAddFrontier(tester);
    final state = stateOf(tester);
    bool enabled() => tester.widget<FilledButton>(confirm()).onPressed != null;

    await tester.tap(find.byKey(const ValueKey('frontier-preset-GPT')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('frontier-model-id')), '');
    await tester.pumpAndSettle();
    expect(enabled(), isFalse);
    await tester.enterText(find.byKey(const Key('frontier-model-id')), 'openai/gpt-6.3-astra');
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);
    await tester.ensureVisible(find.byKey(const Key('training-data-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('training-data-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Check the provider's terms first", findRichText: true), findsOneWidget);
    await tester.ensureVisible(confirm());
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    final added = state.roster.last;
    expect(added.name, 'GPT-6.3 Astra');
    expect(added.providerModelId, 'openai/gpt-6.3-astra');
    expect(added.provider, 'OpenAI');
    expect(added.governance, Governance.trainingEligible);

    // The same model again is refused.
    state.manageCategory(LlmType.frontierSaas);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-frontier')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('frontier-preset-GPT')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frontier-already-added')), findsOneWidget);
    expect(enabled(), isFalse);

    // Another model, through LiteLLM: no list and no provider key here.
    await tester.tap(find.byKey(const ValueKey('frontier-preset-Other')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frontier-openrouter-model')), findsNothing);
    expect(find.byKey(const Key('frontier-get-key')), findsNothing);
    expect(find.byKey(const Key('frontier-enter-key')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('frontier-model-id')), 'xai/grok');
    await tester.pumpAndSettle();
    await tester.ensureVisible(confirm());
    await tester.tap(confirm());
    await tester.pumpAndSettle();
    expect(state.roster.last.provider, 'xai');
    expect(state.roster.last.name, 'xai/grok');
  });

  testWidgets('without OpenRouter, the Model ID is entered by hand, and Try again loads the list', (tester) async {
    final catalog = _FlakyCatalog();
    await openAddFrontier(tester, openRouter: catalog);
    expect(find.byKey(const Key('frontier-catalog-failed')), findsOneWidget);
    expect(field(tester, 'frontier-model-id').controller!.text, isEmpty);
    expect(field(tester, 'frontier-model-id').focusNode!.hasFocus, isTrue);
    catalog.up = true;
    await tester.tap(find.byKey(const Key('frontier-catalog-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frontier-catalog-failed')), findsNothing);
    expect(field(tester, 'frontier-model-id').controller!.text, 'anthropic/claude-opus-5.6');
  });

  testWidgets("the Add a Frontier Model dialog links to the provider's key page and to Settings", (tester) async {
    final opened = <String>[];
    final previous = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => urlOpener = previous);
    await openAddFrontier(tester);
    await tester.tap(find.byKey(const Key('frontier-get-key')));
    expect(opened, ['https://console.anthropic.com/settings/keys']);
    await tester.ensureVisible(find.byKey(const Key('frontier-enter-key')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('frontier-enter-key')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('provider-key-row-mistral')),
      200,
      scrollable: find.descendant(of: find.byType(Dialog).last, matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Anthropic API key'), findsOneWidget);
    expect(find.text('Mistral API key'), findsOneWidget);
  });

  testWidgets('Manage OpenRouter Models has Frontier and Open-weight tabs, each adding and listing its own', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    await openView(tester, 'Model Library');
    final state = stateOf(tester);
    Future<void> manage() async {
      await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
      await tester.pumpAndSettle();
    }

    await manage();
    expect(find.byKey(const Key('openrouter-tab-frontier')), findsOneWidget);
    expect(find.byKey(const Key('openrouter-tab-open-weight')), findsOneWidget);
    // Frontier Models first: the sample ones are all frontier models.
    expect(find.text('Add a Frontier Model'), findsOneWidget);
    expect(find.text('Your Frontier Models'), findsOneWidget);
    expect(find.byKey(const ValueKey('managed-claude')), findsOneWidget);

    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
    expect(find.text('Find an Open-weight Model'), findsOneWidget);
    expect(find.text('Your Open-weight Models'), findsOneWidget);
    expect(find.byKey(const ValueKey('managed-claude')), findsNothing);
    const id = 'deepseek/deepseek-v4.1-flash-1214';
    await tester.ensureVisible(find.byKey(const ValueKey('ow-add-$id')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ow-add-$id')));
    await tester.pumpAndSettle();
    final added = state.roster.last;
    expect(added.name, 'DeepSeek V4.1 Flash 1214');
    expect(added.providerModelId, id);
    expect(added.llmType, LlmType.frontierSaas);
    expect(added.provider, 'DeepSeek');
    expect(added.openWeight, isTrue);
    expect(added.governance, Governance.ragOnly);
    // Kept in Firestore, so the next launch lists it under Open-weight Models too.
    final doc = rosterModelToDoc(added, order: 0);
    expect(rosterModelFromDoc(added.id, doc).openWeight, isTrue);
    expect(rosterModelFromDoc(added.id, {...doc}..remove(RosterFields.openWeight)).openWeight, isFalse);

    await manage();
    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('managed-${added.id}')), findsOneWidget);
    await tester.tap(find.byKey(const Key('openrouter-tab-frontier')));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('managed-${added.id}')), findsNothing);
  });

  testWidgets('Manage OpenRouter Models: tabs side by side at the left, Alt+n shows them, no badge for 27.1', (
    tester,
  ) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
    await tester.pumpAndSettle();
    expect(find.byType(ReleaseBadge), findsNothing);
    final frontier = find.byKey(const Key('openrouter-tab-frontier'));
    final openWeight = find.byKey(const Key('openrouter-tab-open-weight'));
    final bar = find.byKey(const Key('openrouter-tabs'));
    expect(tester.getTopLeft(frontier).dx - tester.getTopLeft(bar).dx, lessThan(40), reason: 'at the left');
    expect(tester.getTopLeft(openWeight).dx - tester.getTopRight(frontier).dx, lessThan(40), reason: 'side by side');
    expect(find.byTooltip('Frontier Models (Alt+1)'), findsOneWidget);
    expect(find.byTooltip('Open-weight Models (Alt+2)'), findsOneWidget);

    // From anywhere in the workbench, not only with the focus in the tabs.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(find.text('Find an Open-weight Model'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(find.text('Add a Frontier Model'), findsOneWidget);

    // Later releases keep their badge.
    await tester.tap(find.byKey(const ValueKey('manage-sharedKnowledgeCloud')));
    await tester.pumpAndSettle();
    expect(find.byType(ReleaseBadge), findsOneWidget);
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

/// Fails until [up], as when OpenRouter cannot be reached for a while.
class _FlakyCatalog implements OpenRouterCatalog {
  bool up = false;

  @override
  Future<List<OpenRouterModel>> models({String? category, String? sort}) async =>
      up ? MockOpenRouterCatalog.sample : throw StateError('OpenRouter unreachable');
}

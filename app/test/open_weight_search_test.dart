import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/openrouter_catalog.dart';
import 'package:alembra/domain/models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, openView, pumpApp;

/// Fails until [up], as when OpenRouter cannot be reached for a while.
class _FlakyCatalog implements OpenRouterCatalog {
  bool up = false;

  @override
  Future<List<OpenRouterModel>> models({String? category, String? sort}) async =>
      up ? MockOpenRouterCatalog.sample : throw StateError('OpenRouter unreachable');
}

void main() {
  Future<void> open(WidgetTester tester, OpenRouterCatalog catalog) async {
    await pumpApp(tester, size: const Size(1800, 2400), openRouter: catalog);
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
  }

  String count(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('ow-count'))).data!;
  Finder result(String id) => find.byKey(ValueKey('ow-result-$id'));

  Future<void> choose(WidgetTester tester, String dropdown, String option) async {
    await tester.tap(find.byKey(Key(dropdown)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> chip(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key('ow-chip-$key')));
    await tester.pumpAndSettle();
  }

  testWidgets('lists the open-weight chat models, most popular first, without tiers or aliases', (tester) async {
    final catalog = MockOpenRouterCatalog();
    await open(tester, catalog);
    expect(catalog.queries, ['|most-popular']);
    expect(count(tester), '4 of 6 open-weight models');
    expect(result('deepseek/deepseek-v4.1-flash-1214'), findsOneWidget);
    expect(result('qwen/qwen4-coder:free'), findsNothing);
    expect(result('baai/bge-m3'), findsNothing);
    expect(result('anthropic/claude-opus-5.6'), findsNothing);
    expect(find.textContaining('Tool calling · Structured outputs · Reasoning'), findsOneWidget);
    expect(find.byKey(const Key('ow-clear')), findsNothing);
  });

  testWidgets('searches names, IDs and descriptions, and filters by capability, context and maker', (tester) async {
    await open(tester, MockOpenRouterCatalog());
    await tester.enterText(find.byKey(const Key('ow-search')), 'agents');
    await tester.pumpAndSettle();
    expect(count(tester), '1 of 6 open-weight models');
    expect(result('deepseek/deepseek-v4.1-flash-1214'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ow-search')), '');
    await tester.pumpAndSettle();

    await chip(tester, 'tools');
    expect(count(tester), '2 of 6 open-weight models');
    await chip(tester, 'reasoning');
    expect(count(tester), '1 of 6 open-weight models');
    await chip(tester, 'tools');
    await chip(tester, 'reasoning');

    await chip(tester, 'image');
    expect(count(tester), '1 of 6 open-weight models');
    expect(result('google/gemma-4-27b'), findsOneWidget);
    await chip(tester, 'image');

    await choose(tester, 'ow-context', '256K+');
    expect(count(tester), '2 of 6 open-weight models');
    await choose(tester, 'ow-maker', 'Qwen');
    expect(count(tester), '1 of 6 open-weight models');
    expect(result('qwen/qwen4-coder'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ow-clear')));
    await tester.pumpAndSettle();
    expect(count(tester), '4 of 6 open-weight models');
  });

  testWidgets('Free shows the :free tier; other outputs and routes are listed but cannot be added', (tester) async {
    await open(tester, MockOpenRouterCatalog());
    await choose(tester, 'ow-price', 'Free');
    expect(count(tester), '1 of 6 open-weight models');
    expect(result('qwen/qwen4-coder:free'), findsOneWidget);
    expect(tester.widget<FilterChip>(find.byKey(const Key('ow-chip-free'))).selected, isTrue);
    await tester.tap(find.byKey(const Key('ow-clear')));
    await tester.pumpAndSettle();

    await choose(tester, 'ow-output', 'Embeddings');
    await choose(tester, 'ow-endpoint', 'Embeddings');
    expect(result('baai/bge-m3'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byKey(const ValueKey('ow-add-baai/bge-m3'))).onPressed, isNull);
    expect(find.byTooltip('Alembra consults chat models that answer in text'), findsOneWidget);
  });

  testWidgets('use cases and orders are asked of OpenRouter', (tester) async {
    final catalog = MockOpenRouterCatalog();
    await open(tester, catalog);
    await choose(tester, 'ow-category', 'Programming');
    expect(catalog.queries.last, 'programming|most-popular');
    expect(count(tester), contains("top 20 for Programming by the past week's usage"));
    expect(result('google/gemma-4-27b'), findsNothing);
    await choose(tester, 'ow-sort', 'Price: low to high');
    expect(catalog.queries.last, 'programming|pricing-low-to-high');
    await tester.tap(find.byKey(const Key('ow-clear')));
    await tester.pumpAndSettle();
    expect(catalog.queries.last, '|most-popular');
  });

  testWidgets('adds a result, or another model by its ID, once', (tester) async {
    await open(tester, MockOpenRouterCatalog());
    final state = appStateOf(tester);
    await tester.tap(find.byKey(const ValueKey('ow-add-qwen/qwen4-coder')));
    await tester.pumpAndSettle();
    final added = state.roster.last;
    expect(added.name, 'Qwen4 Coder');
    expect(added.provider, 'Qwen via OpenRouter');
    expect(added.providerModelId, 'qwen/qwen4-coder');
    expect(added.openWeight, isTrue);
    expect(added.governance, Governance.ragOnly);

    state.manageCategory(LlmType.frontierSaas);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('ow-manual-id')), 'nousresearch/hermes-5');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-open-weight')));
    await tester.pumpAndSettle();
    expect(state.roster.last.providerModelId, 'nousresearch/hermes-5');
    expect(state.roster.last.provider, 'nousresearch via OpenRouter');
  });

  testWidgets('without OpenRouter, a model is added by its ID, and Try again searches again', (tester) async {
    final catalog = _FlakyCatalog();
    await open(tester, catalog);
    expect(find.byKey(const Key('ow-failed')), findsOneWidget);
    catalog.up = true;
    await tester.tap(find.byKey(const Key('ow-retry')));
    await tester.pumpAndSettle();
    expect(count(tester), '4 of 6 open-weight models');
  });
}

import 'dart:async';

import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/openrouter_catalog.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/ui/links.dart';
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
    final add = find.byKey(const ValueKey('ow-add-qwen/qwen4-coder'));
    final name = find.descendant(of: result('qwen/qwen4-coder'), matching: find.text('Qwen4 Coder'));
    expect(tester.getTopRight(add).dx, lessThan(tester.getTopLeft(name).dx));
    expect(tester.getTopLeft(find.byKey(const Key('ow-count'))).dx, tester.getTopLeft(name).dx);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final added = state.roster.last;
    expect(added.name, 'Qwen4 Coder');
    expect(added.provider, 'Qwen');
    expect(added.providerModelId, 'qwen/qwen4-coder');
    expect(added.openWeight, isTrue);
    expect(added.governance, Governance.ragOnly);
    // All the catalog says it can read, so it has room to distill.
    expect(added.contextWindow, 262144);
    // It is the model's own, so its details show it without a way to change it.
    expect(
      find.descendant(of: find.byKey(const Key('context-window-fixed')), matching: find.text('262144 tokens')),
      findsOneWidget,
    );
    expect(find.text('Context window (tokens)'), findsNothing);
    state.selectModel('qwen-coder');
    await tester.pumpAndSettle();
    expect(find.text('Context window (tokens)'), findsOneWidget);
    expect(state.reachableContextWindow(added), greaterThan(state.distillationContextNeeded));

    state.manageCategory(LlmType.frontierSaas);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
    expect(find.text('Added'), findsOneWidget);
    // Add and Added leave every model's text on one edge.
    double textLeft(String id, String name) =>
        tester.getTopLeft(find.descendant(of: result(id), matching: find.text(name))).dx;
    expect(textLeft('qwen/qwen4-coder', 'Qwen4 Coder'), tester.getTopLeft(find.byKey(const Key('ow-count'))).dx);
    await tester.enterText(find.byKey(const Key('ow-manual-id')), 'nousresearch/hermes-5');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-open-weight')));
    await tester.pumpAndSettle();
    expect(state.roster.last.providerModelId, 'nousresearch/hermes-5');
    expect(state.roster.last.provider, 'nousresearch');
    // Not in the catalog: the default.
    expect(state.roster.last.contextWindow, 8192);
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

  group('Connect OpenRouter', () {
    final prompt = find.byKey(const Key('ow-connect-prompt'));
    final connect = find.byKey(const Key('openrouter-connect'));
    MockOnDeviceService mock(WidgetTester tester) => appStateOf(tester).services.onDevice as MockOnDeviceService;
    String why(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('ow-connect-why'))).data!;

    testWidgets('is offered until the key is set, with the same waiting state as Settings', (tester) async {
      final opened = <String>[];
      final previous = urlOpener;
      urlOpener = (url) async {
        opened.add(url);
        return true;
      };
      addTearDown(() => urlOpener = previous);
      await open(tester, MockOpenRouterCatalog());
      expect(prompt, findsOneWidget);
      // The ? sits right after the text.
      final textEnd = tester.getTopRight(find.byKey(const Key('ow-connect-why'))).dx;
      expect(tester.getTopLeft(find.byKey(const Key('ow-connect-help'))).dx - textEnd, inInclusiveRange(0, 8));

      mock(tester).openRouterConnectOutcome = 'waiting';
      await tester.tap(connect);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('openrouter-connecting')), findsOneWidget);
      await tester.tap(find.byKey(const Key('openrouter-connect-reopen')));
      expect(opened, hasLength(2));
      await tester.tap(find.byKey(const Key('openrouter-connect-cancel')));
      await tester.pumpAndSettle();
      expect(connect, findsOneWidget);

      mock(tester).openRouterConnectOutcome = 'failed';
      await tester.tap(connect);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('OpenRouter was not approved, so no key was made.'), findsOneWidget);

      mock(tester).openRouterConnectOutcome = 'connected';
      await tester.tap(connect);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      await tester.pump();
      expect(prompt, findsNothing);
      expect(find.textContaining('Connected. OpenRouter made a key named Alembra'), findsOneWidget);
      await tester.pumpAndSettle();

      // Removed in Settings: offered again.
      unawaited(appStateOf(tester).setProviderKey('openrouter', ''));
      await tester.pumpAndSettle();
      expect(prompt, findsOneWidget);
    });

    testWidgets('says why not under Offline Lock, which can be turned off from there', (tester) async {
      await open(tester, MockOpenRouterCatalog());
      appStateOf(tester).toggleOfflineLock();
      await tester.pumpAndSettle();
      expect(connect, findsNothing);
      expect(why(tester), contains('Offline Lock is on'));
      await tester.tap(find.byKey(const Key('ow-connect-offline-lock')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('offline-lock-switch')));
      await tester.pumpAndSettle();
      expect(connect, findsOneWidget);
    });

    testWidgets('says why not while the Local Model Gateway is not running, and checks again', (tester) async {
      await open(tester, MockOpenRouterCatalog());
      final state = appStateOf(tester);
      mock(tester).localModelGatewayState = LocalModelGatewayState.stopped;
      unawaited(state.refreshLocalModelGateway());
      await tester.pumpAndSettle();
      expect(connect, findsNothing);
      expect(why(tester), contains('Local Model Gateway is not running'));
      expect(find.byKey(const Key('ow-connect-doctor')), findsOneWidget);
      mock(tester).localModelGatewayState = LocalModelGatewayState.running;
      await tester.tap(find.byKey(const Key('ow-connect-retry')));
      await tester.pumpAndSettle();
      expect(connect, findsOneWidget);
      mock(tester).localModelGatewayState = LocalModelGatewayState.stopped;
      unawaited(state.refreshLocalModelGateway());
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('ow-connect-doctor')));
      await tester.pumpAndSettle();
      expect(state.doctorOpen, isTrue);
    });
  });
}

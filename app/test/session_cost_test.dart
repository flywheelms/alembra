// Session cost: what OpenRouter charged, or a model's price for the tokens its
// provider counted.

import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show waitForStreams;
import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, openView, pumpApp;

/// Every model answers in two pieces, then reports [usage]; Distillations
/// report [distillationUsage].
class _Gateway implements GatewayClient {
  CompletionUsage? usage;
  CompletionUsage? distillationUsage;

  @override
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages) async* {
    yield const CompletionText('An ');
    yield const CompletionText('answer.');
    if (usage case final u?) yield u;
  }

  @override
  Stream<CompletionEvent> streamDistillation(RosterModel model, DistillationRequest request) async* {
    yield const CompletionText('A Distillation.');
    if (distillationUsage case final u?) yield u;
  }

  @override
  bool isSample(RosterModel model) => false;

  @override
  Future<HealthStatus> checkHealth(RosterModel model) async => HealthStatus.healthy;
}

void main() {
  /// One consultation with only a priced OpenRouter Model, which also distills.
  Future<double> costOfOneTurn({CompletionUsage? usage, CompletionUsage? distillation, bool priced = true}) async {
    final base = fastServices();
    final state = AppState(
      Services(
        gateway: _Gateway()
          ..usage = usage
          ..distillationUsage = distillation,
        onDevice: base.onDevice,
        launcher: base.launcher,
        roster: base.roster,
        knowledgeCloud: base.knowledgeCloud,
        training: base.training,
        memory: base.memory,
        stewardship: base.stewardship,
        config: base.config,
      ),
    );
    await state.load();
    final model = state.addModel(
      'DeepSeek V4.1 Flash',
      LlmType.frontierSaas,
      'DeepSeek',
      providerModelId: 'deepseek/deepseek-v4.1-flash',
      openWeight: true,
      promptPrice: priced ? 0.001 : null,
      completionPrice: priced ? 0.01 : null,
    );
    model.contextWindow = 200000; // room to distill
    await state.checkAllHealth();
    for (final m in state.roster) {
      m
        ..inRosterBar = m == model
        ..active = m == model;
    }
    state.config.distillationModelId = model.id;
    state.newConversation();
    expect(state.sendPrompt('What does this cost?'), isNull);
    await waitForStreams(state);
    for (var i = 0; i < 200 && state.selectedTurn!.summaryStatus != ResponseStatus.done; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(state.selectedTurn!.summaryStatus, ResponseStatus.done);
    expect(state.selectedTurn!.summaryModelId, model.id);
    return state.consultationCost;
  }

  test("OpenRouter's own charge is counted, for answers and Distillations, in place of any estimate", () async {
    const usage = CompletionUsage(promptTokens: 1000, tokens: 1000, cost: 0.25);
    const distillation = CompletionUsage(promptTokens: 1000, tokens: 1000, cost: 0.5);
    expect(await costOfOneTurn(usage: usage, distillation: distillation), closeTo(0.75, 1e-9));
    // A model added before prices were kept is counted too.
    expect(await costOfOneTurn(usage: usage, distillation: distillation, priced: false), closeTo(0.75, 1e-9));
  });

  test('reached directly, the price is applied to the tokens the provider counted', () async {
    const usage = CompletionUsage(promptTokens: 10, tokens: 20);
    expect(await costOfOneTurn(usage: usage, distillation: usage), closeTo(2 * (10 * 0.001 + 20 * 0.01), 1e-9));
  });

  test('without usage, such as an answer stopped part way, what streamed is estimated', () async {
    expect(await costOfOneTurn(), closeTo(3 * 0.01, 1e-9));
  });

  test('prices are stored with the model, and may be missing', () {
    final m = RosterModel(
      id: 'm1',
      name: 'x',
      provider: 'y',
      llmType: LlmType.frontierSaas,
      promptPrice: 0.00000005,
      completionPrice: 0.00000024,
    );
    final doc = rosterModelToDoc(m, order: 0);
    final back = rosterModelFromDoc('m1', doc);
    expect((back.promptPrice, back.completionPrice), (0.00000005, 0.00000024));
    expect(modelRate(back), r'$0.05 in, $0.24 out per 1M tokens');
    doc
      ..remove('promptPrice')
      ..remove('completionPrice');
    expect(modelRate(rosterModelFromDoc('m1', doc)), isNull);
  });

  test('a cost under a cent is not shown as nothing', () {
    expect(formatSessionCost(0), r'$0.000');
    expect(formatSessionCost(0.00012), r'$0.00012');
    expect(formatSessionCost(1.2345), r'$1.234');
  });

  testWidgets("a model added from the search keeps OpenRouter's price", (tester) async {
    await pumpApp(tester, size: const Size(1800, 2400), openRouter: MockOpenRouterCatalog());
    await openView(tester, 'Model Library');
    await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('openrouter-tab-open-weight')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ow-add-qwen/qwen4-coder')));
    await tester.pumpAndSettle();
    final added = appStateOf(tester).roster.last;
    expect(added.promptPrice, 0.0000003);
    expect(added.completionPrice, isNotNull);
    expect(find.text(modelRate(added)!), findsOneWidget);
  });
}

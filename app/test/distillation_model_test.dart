// Any model can be the Distillation Model (D67): picked for each turn from
// the healthy models in the Model Inventory, recorded in the turn, with one
// settings page that applies to whichever model it is.

import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;
import 'workbench_test.dart' show openView, pumpApp;

Future<AppState> healthyState() async {
  final state = await loadedState();
  await state.checkAllHealth();
  return state;
}

void main() {
  test('every healthy model, and only a healthy one, can distill', () async {
    final state = await healthyState();
    final ids = state.distillationCandidates.map((m) => m.id).toSet();
    expect(ids, containsAll(['claude', 'meta-muse', 'alembra-personal', 'qwen-coder']));
    // Unreachable (a solid square) and offline (an empty circle) models cannot.
    expect(ids, isNot(contains('openai-gpt')));
    expect(ids, isNot(contains('team-llm')));
    expect(ids, isNot(contains('llama-8b')));
    // Every category can.
    expect(
      state.distillationCandidates.map((m) => m.llmType).toSet(),
      containsAll([LlmType.frontierSaas, LlmType.onDevice]),
    );
  });

  test('Offline Lock leaves only On Device models to distill', () async {
    final state = await healthyState();
    state.toggleOfflineLock();
    expect(state.distillationCandidates, isNotEmpty);
    expect(state.distillationCandidates.every((m) => m.llmType == LlmType.onDevice), isTrue);
    expect(state.distillationModel!.llmType, LlmType.onDevice);
  });

  test('each turn records the model that distilled it, and the settings version', () async {
    final state = await healthyState();
    state.newConversation();
    state.sendPrompt('First question');
    final first = state.selectedTurn!;
    await waitForStreams(state);
    expect(first.summaryModelId, state.distillationModel!.id);
    expect(first.summaryTemplateVersion, 'v1');

    // Picking Claude for the next turn: it distills that turn, and the first keeps its own.
    final before = first.summaryModelId;
    state.sendPrompt('Second question');
    final second = state.selectedTurn!;
    state.setDistillationModel(second, 'claude');
    await waitForStreams(state);
    expect(second.summaryModelId, 'claude');
    expect(second.summaryStatus, ResponseStatus.done);
    expect(first.summaryModelId, before);
    expect(state.config.distillationModelId, 'claude');

    // And the turns after it.
    state.sendPrompt('Third question');
    expect(state.selectedTurn!.summaryModelId, 'claude');
    state.stopStreaming();
  });

  test('picking another model for a distilled turn distills it again', () async {
    final state = await healthyState();
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    await waitForStreams(state);
    expect(turn.summaryStatus, ResponseStatus.done);
    state.setDistillationModel(turn, 'meta-muse');
    expect(turn.summaryModelId, 'meta-muse');
    expect(turn.summaryStatus, isNot(ResponseStatus.done));
    await waitForStreams(state);
    expect(turn.summaryStatus, ResponseStatus.done);
    expect(turn.summary, contains('Response A'));
  });

  test('an unhealthy model cannot be picked', () async {
    final state = await healthyState();
    final turn = state.selectedTurn!;
    final before = turn.summaryModelId;
    state.setDistillationModel(turn, 'openai-gpt');
    expect(turn.summaryModelId, before);
    expect(state.config.distillationModelId, isNull);
  });

  test('saving changed settings takes a new version; saving the same ones does not', () async {
    final state = await healthyState();
    expect(state.config.distillation.version, 1);
    await state.saveDistillationSettings(instructions: 'Distill briefly.', temperature: 0.5);
    expect(state.config.distillation.version, 2);
    expect(state.config.distillation.instructions, 'Distill briefly.');
    await state.saveDistillationSettings(instructions: 'Distill briefly.', temperature: 0.5);
    expect(state.config.distillation.version, 2);
    // Blank instructions mean the defaults.
    await state.saveDistillationSettings(instructions: '  ', temperature: 0.5);
    expect(state.config.distillation.instructions, DistillationSettings.defaultInstructions);
  });

  test('the settings and the picked model are saved with the app config', () {
    final config = AppConfig(
      distillationModelId: 'claude',
      distillation: DistillationSettings(instructions: 'Distill.', temperature: 0.2, version: 4),
    );
    final back = appConfigFromDoc(appConfigToDoc(config));
    expect(back.distillationModelId, 'claude');
    expect(
      (back.distillation.instructions, back.distillation.temperature, back.distillation.version),
      ('Distill.', 0.2, 4),
    );
    // A config saved before D67 gets the defaults.
    final old = appConfigToDoc(AppConfig())
      ..remove('distillation')
      ..remove('distillationModelId');
    final defaults = appConfigFromDoc(old);
    expect(defaults.distillationModelId, isNull);
    expect(defaults.distillation.instructions, DistillationSettings.defaultInstructions);
  });

  testWidgets('the Model Inventory header opens the Distillation Model settings in Panel 3', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.byKey(const Key('inventory-distillation-settings')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-settings')), findsOneWidget);
    expect(find.text('Any model can distill'), findsOneWidget);

    // Save is enabled only by a change.
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const Key('distillation-save')));
    expect(save().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('distillation-instructions')), 'Distill in one paragraph.');
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('distillation-save')));
    await tester.pumpAndSettle();
    expect(find.text('Version 2'), findsOneWidget);
  });

  testWidgets('the Distillation tab picks the Distillation Model from the healthy models', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-model-picker')), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-model-picker')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('distillation-option-claude')), findsWidgets);
    expect(find.byKey(const ValueKey('distillation-option-openai-gpt')), findsNothing);
    expect(find.byKey(const ValueKey('distillation-option-llama-8b')), findsNothing);
  });
}

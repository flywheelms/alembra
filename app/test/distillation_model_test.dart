// Any model can be the Distillation Model (D67): picked for each turn from
// the healthy models in the Model Inventory, recorded in the turn, with one
// Distillation Configuration, every version kept (D69), edited in its own
// view (D70).

import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/activity_bar.dart';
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
    expect(ids, containsAll(['claude', 'meta-muse', 'qwen-coder', 'gemma-12b']));
    // Healthy, but its 8192-token window cannot hold a Distillation (D90).
    expect(ids, isNot(contains('alembra-personal')));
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

  test('each turn records the model that distilled it, and the configuration version', () async {
    final state = await healthyState();
    state.newConversation();
    state.sendPrompt('First question');
    final first = state.selectedTurn!;
    await waitForStreams(state);
    expect(first.summaryModelId, state.distillationModel!.id);
    expect(first.summaryTemplateVersion, '1.1');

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

  test(
    'without a Refinement, a Distillation by a training-eligible model trains; a Frontier Model\'s never does (D81)',
    () async {
      final state = await healthyState();
      state.newConversation();
      state.sendPrompt('Compare these');
      final turn = state.selectedTurn!;
      state.setDistillationModel(turn, 'qwen-coder');
      await waitForStreams(state);
      expect(turn.summaryError, isNull);
      expect(turn.summaryGovernance, Governance.trainingEligible);
      expect(state.pairsOf(turn), isNotEmpty);
      expect(state.pairsOf(turn).every((p) => p.source == PairSource.distillation), isTrue);

      state.setDistillationModel(turn, 'claude');
      await waitForStreams(state);
      expect(turn.summaryGovernance, Governance.ragOnly);
      expect(state.pairsOf(turn), isEmpty, reason: 'a Frontier Model is always reference-only');
    },
  );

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

  test('out of the box, the first healthy model in the Model Inventory distills (D69)', () async {
    final state = await healthyState();
    expect(state.config.distillationModelId, isNull);
    expect(state.distillationModel, state.distillationCandidates.first);
  });

  test('each Save keeps a new minor version; Raise major starts the next major (D69)', () async {
    final state = await healthyState();
    expect(state.distillationConfig.latest.label, '1.1');
    expect(await state.saveDistillation(), isNotNull, reason: 'nothing to save');

    state.editDistillation((c) => c.texts[DistillationSection.persona] = 'You distill briefly.');
    expect(state.unsavedDistillationSections, {DistillationSection.persona});
    expect(await state.saveDistillation(), isNull);
    expect(state.distillationConfig.latest.label, '1.2');
    expect(state.unsavedDistillationSections, isEmpty);

    state.editDistillation((c) => c.temperature = 0.4);
    expect(await state.saveDistillation(major: true), isNull);
    expect(state.distillationConfig.versions.map((v) => v.label), ['1.0', '1.1', '1.2', '2.0']);
    // Every version is kept as it was saved.
    expect(state.distillationConfig.version('1.1')!.content.temperature, 0.2);
    expect(state.distillationConfig.version('1.2')!.content.texts[DistillationSection.persona], 'You distill briefly.');
  });

  test('an edit back to the latest version leaves no draft; Discard forgets one', () async {
    final state = await healthyState();
    final before = state.distillationConfig.latest.content.temperature;
    state.editDistillation((c) => c.temperature = 0.7);
    expect(state.distillationConfig.draft, isNotNull);
    state.editDistillation((c) => c.temperature = before);
    expect(state.distillationConfig.draft, isNull);
    state.editDistillation((c) => c.name = 'Brief');
    state.discardDistillationDraft();
    expect(state.unsavedDistillationSections, isEmpty);
    expect(state.distillationShown.name, 'Standard');
  });

  test('a section that cannot work blocks Save', () async {
    final state = await healthyState();
    state.editDistillation((c) => c.texts[DistillationSection.outputContract] = 'Answer in one line.');
    expect(state.distillationSaveProblem, isNotNull);
    expect(await state.saveDistillation(), isNotNull);
    expect(state.distillationConfig.latest.label, '1.1');
  });

  test('restoring an older version saves it as the next version', () async {
    final state = await healthyState();
    state.editDistillation((c) => c.name = 'Brief');
    await state.saveDistillation();
    state.restoreDistillationVersion('1.1');
    expect(state.distillationConfig.latest.label, '1.3');
    expect(state.distillationConfig.latest.content.name, 'Standard');
  });

  test('a turn can be distilled with an older version, and records it', () async {
    final state = await healthyState();
    state.editDistillation((c) => c.name = 'Brief');
    await state.saveDistillation();
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    await waitForStreams(state);
    expect(turn.summaryTemplateVersion, '1.2');
    expect(state.distillationVersionPickedFor(turn), isNull);
    state.setDistillationVersion(turn, '1.0');
    await waitForStreams(state);
    expect(turn.summaryTemplateVersion, '1.0');
    expect(state.distillationVersionPickedFor(turn), '1.0');
  });

  test('the configuration, its versions and its draft are saved with the app config', () {
    final distillation = DistillationConfiguration()
      ..save(DistillationContent(name: 'Brief', temperature: 0.3), at: DateTime(2026, 12, 27));
    distillation.draft = DistillationContent(name: 'Draft');
    final config = AppConfig(distillationModelId: 'claude', distillation: distillation);
    final back = appConfigFromDoc(appConfigToDoc(config));
    expect(back.distillationModelId, 'claude');
    expect(back.distillation.versions.map((v) => v.label), ['1.0', '1.1', '1.2']);
    expect(back.distillation.latest.content.name, 'Brief');
    expect(back.distillation.latest.content.temperature, 0.3);
    expect(back.distillation.latest.content.sameAs(distillation.latest.content), isTrue);
    expect(back.distillation.draft!.name, 'Draft');
    // A config saved before D67 gets the defaults.
    final old = appConfigToDoc(AppConfig())
      ..remove('distillation')
      ..remove('distillationModelId');
    final defaults = appConfigFromDoc(old);
    expect(defaults.distillationModelId, isNull);
    expect(defaults.distillation.latest.label, '1.1');
  });

  test('1.1 asks for a complete Distilled Response; 1.0 is kept as it was (D95)', () {
    final c = DistillationConfiguration();
    expect(c.versions.map((v) => v.label), ['1.0', '1.1']);
    final v1 = c.version('1.0')!.content;
    final v11 = c.latest.content;
    expect(v11.sameAs(DistillationContent()), isTrue);
    expect(v1.sameAs(v11), isFalse);
    for (final s in [DistillationSection.taskDirective, DistillationSection.synthesis]) {
      expect(v11.texts[s], isNot(v1.texts[s]));
    }
    expect(v11.texts[DistillationSection.synthesis], contains('Complete, not minimal'));
    expect(v11.texts[DistillationSection.taskDirective], contains('Inventory what each response adds'));
    expect(v1.texts[DistillationSection.synthesis], isNot(contains('Complete, not minimal')));
    expect(
      v1.texts[DistillationSection.outputContract],
      contains('The standalone answer, written only after O1–O5.\n'),
    );
    expect(v11.texts[DistillationSection.outputContract], contains('carries in every contribution O4 lists'));
    for (final content in [v1, v11]) {
      for (final s in DistillationSection.values) {
        expect(content.problemIn(s), isNull, reason: '$s');
      }
    }
  });

  test('a saved configuration still on the built-in 1.0 gets 1.1; an edited one is left alone (D95)', () {
    Map<String, Object?> saved(List<DistillationContent> contents) => {
      'versions': [
        for (final (i, c) in contents.indexed)
          DistillationVersion(major: 1, minor: i, savedAt: DateTime(2026, 12, 26), content: c).toJson(),
      ],
    };
    final upgraded = DistillationConfiguration.fromJson(saved([DistillationContent.v1()]));
    expect(upgraded.versions.map((v) => v.label), ['1.0', '1.1']);
    expect(upgraded.latest.content.sameAs(DistillationContent()), isTrue);

    final edited = DistillationConfiguration.fromJson(
      saved([DistillationContent.v1(), DistillationContent(name: 'Mine')]),
    );
    expect(edited.versions.map((v) => v.label), ['1.0', '1.1']);
    expect(edited.latest.content.name, 'Mine');

    // Loading again adds nothing more.
    final again = DistillationConfiguration.fromJson(upgraded.toJson());
    expect(again.versions.map((v) => v.label), ['1.0', '1.1']);
  });

  test('settings saved before D69 become a version of the configuration', () {
    final legacy = DistillationConfiguration.fromJson({'instructions': 'Distill.', 'temperature': 0.1, 'version': 4});
    expect(legacy.versions.single.label, '4.0');
    expect(legacy.latest.content.temperature, 0.1);
    expect(legacy.latest.content.texts[DistillationSection.taskDirective], 'Distill.');
  });

  test('a Turn Distillation splits into the Distilled Response, its audit and telemetry', () {
    final text = mockSummaryFor('Capital?', {'A': 'Rome', 'B': 'Roma'});
    final parts = TurnDistillationParts.parse(text);
    expect(parts.distilledResponse, isNotEmpty);
    expect(parts.distilledResponse, isNot(contains('<!-- O')));
    expect(parts.audit, contains('Response A'));
    // Text without anchors is all Distilled Response.
    expect(TurnDistillationParts.parse('Just an answer.').distilledResponse, 'Just an answer.');
  });

  test('the next turn is distilled by the model and version picked above the Model Roster', () async {
    final state = await healthyState();
    state.editDistillation((c) => c.name = 'Brief');
    await state.saveDistillation();
    state.setNextDistillationModel('claude');
    state.setNextDistillationVersion('1.0');
    expect(state.distillationModel!.id, 'claude');
    expect(state.nextDistillationVersion, '1.0');
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    await waitForStreams(state);
    expect(turn.summaryModelId, 'claude');
    expect(turn.summaryTemplateVersion, '1.0');
    // An unhealthy model cannot be picked; Latest is null.
    state.setNextDistillationModel('openai-gpt');
    expect(state.distillationModel!.id, 'claude');
    state.setNextDistillationVersion(null);
    expect(state.nextDistillationVersion, isNull);
  });

  testWidgets('the Distillation Model and Configuration pickers sit on one line above the Model Roster', (
    tester,
  ) async {
    await pumpApp(tester);
    final model = find.byKey(const Key('next-distillation-model-picker'));
    final version = find.byKey(const Key('next-distillation-version-picker'));
    final roster = find.byKey(const Key('active-roster-link'));
    expect(model, findsOneWidget);
    expect(version, findsOneWidget);
    expect(tester.getCenter(model).dy, closeTo(tester.getCenter(version).dy, 1));
    expect(tester.getCenter(model).dy, lessThan(tester.getCenter(roster).dy));
    await tester.tap(model);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('distillation-option-claude')), findsWidgets);
    expect(find.byKey(const ValueKey('distillation-option-openai-gpt')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('distillation-option-claude')).last);
    await tester.pumpAndSettle();
    expect(AppScope.of(tester.element(model)).distillationModel!.id, 'claude');
    // Its glyph and label open the Distillation Configuration view.
    await tester.tap(find.byKey(const Key('next-distillation-link')));
    await tester.pumpAndSettle();
    expect(AppScope.of(tester.element(find.byType(Scaffold).first)).view, AppView.distillation);
  });

  testWidgets('Panel 1 shows Distillation Configuration below Consultation', (tester) async {
    await pumpApp(tester);
    Finder inBar(Finder f) => find.descendant(of: find.byType(ActivityBar), matching: f);
    final consultation = tester.getCenter(inBar(find.byIcon(Icons.forum_outlined)));
    final distillation = tester.getCenter(inBar(find.byKey(const ValueKey('distillation-icon'))));
    expect(distillation.dx, consultation.dx);
    expect(distillation.dy, greaterThan(consultation.dy));
  });

  testWidgets('the view lists every section, and Panel 3 edits the selected one', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.byKey(const Key('inventory-distillation-settings')));
    await tester.pumpAndSettle();
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    expect(state.view, AppView.distillation);
    for (final s in DistillationSection.values) {
      expect(find.byKey(ValueKey('distillation-row-${s.name}')), findsOneWidget);
    }
    expect(find.byKey(const Key('distillation-row-assembled')), findsOneWidget);
    // Each row says what its number means.
    expect(
      tester.widget<Tooltip>(find.byKey(const ValueKey('distillation-number-taskDirective'))).message,
      'Configuration section 3 of 9',
    );
    // The whole row is the tooltip's target, its name and state included.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('distillation-number-taskDirective')),
        matching: find.text('Task Directive'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('distillation-version-label')), findsOneWidget);
    expect(find.textContaining('Version 1.1 · Latest'), findsOneWidget);

    // Save is enabled only by a change.
    IconButton save() => tester.widget<IconButton>(find.byKey(const Key('distillation-save')));
    expect(save().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('distillation-row-taskDirective')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('distillation-editor-taskDirective')), findsOneWidget);
    expect(
      tester.widget<Tooltip>(find.byKey(const Key('distillation-editor-number'))).message,
      'Configuration section 3 of 9',
    );
    await tester.enterText(find.byKey(const Key('distillation-section-text')), 'Distill in one paragraph.');
    await tester.pump(const Duration(milliseconds: 500));
    expect(save().onPressed, isNotNull);
    expect(find.byKey(const ValueKey('distillation-unsaved-taskDirective')), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Version 1.2 · Latest'), findsOneWidget);
    expect(
      state.distillationConfig.latest.content.texts[DistillationSection.taskDirective],
      'Distill in one paragraph.',
    );

    // Reset brings the default back, as an unsaved change.
    await tester.tap(find.byKey(const Key('distillation-reset-section')));
    await tester.pumpAndSettle();
    expect(state.unsavedDistillationSections, {DistillationSection.taskDirective});

    // The assembled prompt shows what the model is sent.
    await tester.tap(find.byKey(const Key('distillation-row-assembled')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-system-message')), findsOneWidget);
  });

  testWidgets('the runtime section edits the sampling, and an older version is read-only', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    state.openDistillationConfiguration(section: DistillationSection.runtime);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-temperature')), findsOneWidget);
    expect(find.byKey(const Key('distillation-budget')), findsOneWidget);
    state.editDistillation((c) => c.temperature = 0.5);
    await state.saveDistillation();
    state.openDistillationConfiguration(version: '1.0', section: DistillationSection.persona);
    await tester.pumpAndSettle();
    expect(find.textContaining('Read-only'), findsWidgets);
    expect(find.byKey(const Key('distillation-restore')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('distillation-section-text'))).readOnly, isTrue);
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
    await tester.tapAt(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-version-dropdown')), findsOneWidget);
    expect(find.byKey(const Key('distilled-response')), findsOneWidget);
  });
}

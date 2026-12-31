// Any model can be the Distillation Model (D67): picked for each turn from
// the healthy models in the Model Inventory, recorded in the turn, with one
// Distillation Configuration, every version kept (D69), edited in its own
// view (D70).

import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/activity_bar.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/widgets/common.dart' show SolidTriangle;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;
import 'workbench_test.dart' show openView, pumpApp;

/// A file another Alembra user exported: [content] saved as their Custom 1
/// and exported as [name].
String sharedFile(DistillationContent content, String name) {
  final other = DistillationConfiguration();
  return other.exportFile(
    other.save(content),
    name: name,
    sharedByName: 'Pat Lee',
    sharedByEmail: 'pat@example.com',
    at: DateTime(2026, 12, 30, 12),
  );
}

DistillationContent withTask(String task) => DistillationContent(texts: {DistillationSection.taskDirective: task});

Future<AppState> healthyState() async {
  final state = await loadedState();
  await state.checkAllHealth();
  return state;
}

void main() {
  test('a custom version exports to a file another user imports as their next custom version (D108)', () {
    final mine = DistillationConfiguration();
    mine.save(DistillationContent(texts: {DistillationSection.taskDirective: 'Distill in one paragraph.'}));
    mine.save(DistillationContent(texts: {DistillationSection.taskDirective: 'Distill in two paragraphs.'}));
    final file = mine.exportFile(mine.version('C2')!);
    expect(file, contains('"format": "alembra.distillation-configuration"'));
    expect(file, contains('"standard": "1.2"'));
    expect(mine.exportFile(mine.version('C2')!, name: 'team-brief'), contains('"exportedAs": "team-brief"'));
    expect(['abc', 'Team-Brief-2', '---'].every(isDistillationExportName), isTrue);
    expect(['ab', 'a b', 'a_b', 'a.b', 'ünï', ''].any(isDistillationExportName), isFalse);
    expect(distillationNameFrom('Custom 1'), 'Custom-1');
    expect(distillationNameFrom(' team_brief v2! '), 'team-brief-v2');
    expect(distillationNameFrom(null), '');

    final theirs = DistillationConfiguration();
    theirs.save(DistillationContent(texts: {DistillationSection.taskDirective: 'Their own.'}));
    final read = theirs.readImport(file);
    expect(read.exportedAs, 'Custom 2');
    expect(read.existing, isNull);
    // A file exported before who shared it was recorded has neither.
    expect((read.sharedByName, read.sharedByEmail, read.sharedAt), (null, null, null));
    final shared = theirs.readImport(sharedFile(withTask('Mine.'), 'mine'));
    expect((shared.sharedByName, shared.sharedByEmail), ('Pat Lee', 'pat@example.com'));
    expect(shared.sharedAt, DateTime(2026, 12, 30, 12).toUtc());
    final r = theirs.importFile(file, name: 'brief-two');
    expect(r.version.label, 'Custom 2 · brief-two');
    expect(theirs.customNameTaken('Brief-Two'), isTrue);
    expect(DistillationConfiguration.fromJson(theirs.toJson()).version('C2')!.name, 'brief-two');
    expect(r.added, isTrue);
    expect(r.version.id, 'C2');
    expect(r.version.basedOn, '1.2');
    expect(r.version.fingerprint, mine.version('C2')!.fingerprint);
    expect(theirs.current.id, '1.2', reason: 'new turns keep their version');
    // Importing it again finds the version already there.
    final again = theirs.importFile(file);
    expect((again.added, again.version.id), (false, 'C2'));
    expect(theirs.customs, hasLength(2));

    DistillationImportProblem? problemWith(String f) {
      try {
        theirs.readImport(f);
        return null;
      } on DistillationImportException catch (e) {
        return e.problem;
      }
    }

    expect(problemWith('{"format": "something else"}'), DistillationImportProblem.notAConfiguration);
    expect(problemWith('[1, 2]'), DistillationImportProblem.notAConfiguration);
    expect(problemWith('not json'), DistillationImportProblem.malformedJson);
    expect(problemWith(file.substring(0, file.length ~/ 2)), DistillationImportProblem.malformedJson);
    expect(
      problemWith(file.replaceFirst('"formatVersion": 1', '"formatVersion": 2')),
      DistillationImportProblem.newerFormat,
    );
    // Only files exactly as Alembra exported them: an edit, or no fingerprint, is refused.
    expect(
      problemWith(file.replaceFirst('Distill in two paragraphs.', 'Distill in three paragraphs.')),
      DistillationImportProblem.edited,
    );
    expect(
      problemWith(file.replaceFirst(RegExp(r'"fingerprint": "[0-9a-f]+",'), '')),
      DistillationImportProblem.edited,
    );
    expect(
      problemWith(file.replaceFirst('"temperature": 0.2', '"temperature": 0.9')),
      DistillationImportProblem.edited,
    );
    // An exported version whose content cannot work is refused by its section's check.
    expect(
      () => theirs.readImport(sharedFile(DistillationContent(maxOutputTokens: 10), 'tiny')),
      throwsA(
        isA<DistillationImportException>()
            .having((e) => e.problem, 'problem', DistillationImportProblem.failedCheck)
            .having((e) => e.message, 'message', startsWith('Section C9, Runtime Parameters & Safeguards:')),
      ),
    );
  });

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
    expect(first.summaryTemplateVersion, '1.2');
    expect(first.summaryTemplateFingerprint, DistillationContent().fingerprint);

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

  test('standard versions come with the app; Save makes the next custom version from the one shown (D106)', () async {
    final state = await healthyState();
    final config = state.distillationConfig;
    expect(config.standards.map((v) => v.id), ['1.0', '1.1', '1.2']);
    expect(config.customs, isEmpty);
    expect(config.followsLatestStandard, isTrue);
    expect(config.current.id, '1.2');
    expect(config.current.label, 'Standard 1.2');
    expect(await state.saveDistillation(), isNotNull, reason: 'nothing to save');

    state.editDistillation((c) => c.texts[DistillationSection.persona] = 'You distill briefly.');
    expect(state.unsavedDistillationSections, {DistillationSection.persona});
    expect(await state.saveDistillation(), isNull);
    expect(state.distillationShownVersion.describedAs, 'Custom 1 · from Standard 1.2');
    expect(config.current.id, '1.2', reason: 'the default is picked separately');
    expect(config.followsLatestStandard, isTrue);
    expect(state.unsavedDistillationSections, isEmpty);

    // A second save, from Custom 1, which is shown: never a standard number.
    state.editDistillation((c) => c.temperature = 0.4);
    expect(await state.saveDistillation(), isNull);
    expect(config.versions.map((v) => v.id), ['1.0', '1.1', '1.2', 'C1', 'C2']);
    expect(state.distillationShownVersion.describedAs, 'Custom 2 · from Custom 1');
    expect(config.standardOf(state.distillationShownVersion)!.id, '1.2');

    // Any version, standard or custom, can be edited: here Standard 1.0.
    state.viewDistillationVersion('1.0');
    state.editDistillation((c) => c.name = 'Old style');
    expect(await state.saveDistillation(), isNull);
    expect(state.distillationShownVersion.describedAs, 'Custom 3 · from Standard 1.0');

    await state.useDistillationVersion('C2');
    expect(config.current.id, 'C2');
    // Every version is kept as it was.
    expect(config.version('1.2')!.content.temperature, 0.2);
    expect(config.version('C1')!.content.texts[DistillationSection.persona], 'You distill briefly.');

    // Back to Standard (latest).
    await state.useDistillationVersion(null);
    expect(config.followsLatestStandard, isTrue);
    expect(config.current.id, '1.2');
  });

  test('an edit back to the latest version leaves no draft; Discard forgets one', () async {
    final state = await healthyState();
    final before = state.distillationConfig.current.content.temperature;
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
    expect(state.distillationConfig.customs, isEmpty);
  });

  test(
    'any version can be used for new turns; an older standard is pinned until Standard (latest) is chosen',
    () async {
      final state = await healthyState();
      await state.useDistillationVersion('1.0');
      expect(state.distillationConfig.current.id, '1.0');
      expect(state.distillationConfig.newerStandard!.id, '1.2');
      // Editing it and saving makes a custom version from it.
      state.editDistillation((c) => c.name = 'Brief');
      await state.saveDistillation();
      expect(state.distillationShownVersion.describedAs, 'Custom 1 · from Standard 1.0');
      await state.useDistillationVersion('C1');
      expect(state.distillationConfig.newerStandard!.id, '1.2');
      await state.useDistillationVersion('1.2');
      expect(state.distillationConfig.followsLatestStandard, isTrue);
      expect(state.distillationConfig.newerStandard, isNull);
    },
  );

  test('a turn can be distilled with another version, and records its id and fingerprint', () async {
    final state = await healthyState();
    state.editDistillation((c) => c.name = 'Brief');
    await state.saveDistillation();
    await state.useDistillationVersion('C1');
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    await waitForStreams(state);
    expect(turn.summaryTemplateVersion, 'C1');
    expect(turn.summaryTemplateFingerprint, state.distillationConfig.version('C1')!.fingerprint);
    expect(state.distillationVersionPickedFor(turn), isNull);
    expect(state.distillationVersionCaveat(turn), isNull);
    state.setDistillationVersion(turn, '1.0');
    await waitForStreams(state);
    expect(turn.summaryTemplateVersion, '1.0');
    expect(turn.summaryTemplateFingerprint, DistillationContent.v1().fingerprint);
    expect(state.distillationVersionPickedFor(turn), '1.0');
  });

  test('a version this device does not have, or has with other content, is named as such (D106)', () async {
    final state = await healthyState();
    state.newConversation();
    state.sendPrompt('Compare these');
    final turn = state.selectedTurn!;
    await waitForStreams(state);
    turn.summaryTemplateVersion = '1.9';
    expect(state.distillationVersionCaveat(turn), contains('Standard 1.9 (needs a newer Alembra)'));
    turn.summaryTemplateVersion = 'C7';
    expect(state.distillationVersionCaveat(turn), contains('Custom 7 (not on this device)'));
    turn
      ..summaryTemplateVersion = '1.2'
      ..summaryTemplateFingerprint = 'deadbeef';
    expect(state.distillationVersionCaveat(turn), contains('differs'));
  });

  test('the fingerprint is stable, and changes with the content', () {
    expect(DistillationContent().fingerprint, DistillationContent().fingerprint);
    expect(DistillationContent().fingerprint, matches(RegExp(r'^[0-9a-f]{8}$')));
    expect(DistillationContent(temperature: 0.3).fingerprint, isNot(DistillationContent().fingerprint));
    expect(DistillationContent.v1_1().fingerprint, isNot(DistillationContent().fingerprint));
  });

  test('custom versions, the version in use and the draft are saved with the app config; standard ones are not', () {
    final distillation = DistillationConfiguration()
      ..save(DistillationContent(name: 'Brief', temperature: 0.3), at: DateTime(2026, 12, 27))
      ..use('C1');
    distillation
      ..draft = DistillationContent(name: 'Draft')
      ..draftOf = '1.0';
    final doc = distillation.toJson();
    expect((doc['customs']! as List).length, 1);
    expect(doc.containsKey('versions'), isFalse);
    final config = AppConfig(distillationModelId: 'claude', distillation: distillation);
    final back = appConfigFromDoc(appConfigToDoc(config));
    expect(back.distillationModelId, 'claude');
    expect(back.distillation.versions.map((v) => v.id), ['1.0', '1.1', '1.2', 'C1']);
    expect(back.distillation.current.id, 'C1');
    expect(back.distillation.current.basedOn, '1.2');
    expect(back.distillation.current.content.name, 'Brief');
    expect(back.distillation.current.content.temperature, 0.3);
    expect(back.distillation.current.content.sameAs(distillation.current.content), isTrue);
    expect(back.distillation.draft!.name, 'Draft');
    expect(back.distillation.editing.id, '1.0', reason: 'the draft keeps the version it edits');
    // A config saved before D67 gets the defaults.
    final old = appConfigToDoc(AppConfig())
      ..remove('distillation')
      ..remove('distillationModelId');
    final defaults = appConfigFromDoc(old);
    expect(defaults.distillationModelId, isNull);
    expect(defaults.distillation.current.id, '1.2');
  });

  test('1.1 asks for a complete Distilled Response; 1.0 is kept as it was (D95)', () {
    final c = DistillationConfiguration();
    final v1 = c.version('1.0')!.content;
    final v11 = c.version('1.1')!.content;
    expect(v11.sameAs(DistillationContent.v1_1()), isTrue);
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
  });

  test('1.2 lists every contribution and checks the list before the answer; 1.1 is kept as it was (D105)', () {
    final c = DistillationConfiguration();
    expect(c.versions.map((v) => v.id), ['1.0', '1.1', '1.2']);
    final v11 = c.version('1.1')!.content;
    final v12 = c.current.content;
    expect(v12.sameAs(DistillationContent()), isTrue);
    expect(v12.sameAs(v11), isFalse);
    final changed = {
      for (final s in DistillationSection.values)
        if (!v12.sameSection(v11, s)) s,
    };
    expect(changed, {
      DistillationSection.taskDirective,
      DistillationSection.synthesis,
      DistillationSection.outputContract,
    });
    expect(v12.texts[DistillationSection.taskDirective], contains('Check the inventory before writing the answer'));
    expect(v11.texts[DistillationSection.taskDirective], isNot(contains('Check the inventory')));
    expect(v12.texts[DistillationSection.synthesis], contains('A one-sentence Distilled Response is wrong'));
    expect(v12.texts[DistillationSection.outputContract], contains('one bullet per item'));
    expect(
      v12.texts[DistillationSection.outputContract],
      contains('never a single sentence when a response says more'),
    );
    expect(v11.texts[DistillationSection.outputContract], isNot(contains('one bullet per item')));
    for (final content in [c.version('1.0')!.content, v11, v12]) {
      for (final s in DistillationSection.values) {
        expect(content.problemIn(s), isNull, reason: '$s');
      }
    }
  });

  test('settings saved before D106 keep their versions: standard ones by content, the rest as custom versions', () {
    Map<String, Object?> saved(List<DistillationContent> contents, {DistillationContent? draft}) => {
      'versions': [
        for (final (i, c) in contents.indexed)
          {'major': 1, 'minor': i, 'savedAt': DateTime(2026, 12, 26).toIso8601String(), 'content': c.toJson()},
      ],
      'draft': draft?.toJson(),
    };
    final onStandard = DistillationConfiguration.fromJson(
      saved([DistillationContent.v1(), DistillationContent.v1_1()]),
    );
    expect(onStandard.customs, isEmpty);
    expect(onStandard.followsLatestStandard, isTrue);
    expect(onStandard.current.id, '1.2');

    final edited = DistillationConfiguration.fromJson(
      saved([DistillationContent.v1(), DistillationContent.v1_1(), DistillationContent(name: 'Mine')]),
    );
    expect(edited.versions.map((v) => v.id), ['1.0', '1.1', '1.2', 'C1']);
    expect(edited.current.describedAs, 'Custom 1 · from Standard 1.1');
    expect(edited.current.content.name, 'Mine');

    // A draft of an old standard version is dropped: it edited what new turns no longer use.
    final draft = DistillationConfiguration.fromJson(
      saved([DistillationContent.v1()], draft: DistillationContent(name: 'Half done')),
    );
    expect(draft.draft, isNull);

    // Loading again changes nothing.
    final again = DistillationConfiguration.fromJson(edited.toJson());
    expect(again.versions.map((v) => v.id), ['1.0', '1.1', '1.2', 'C1']);
    expect(again.current.id, 'C1');
  });

  test('settings saved before D69 become a custom version', () {
    final legacy = DistillationConfiguration.fromJson({'instructions': 'Distill.', 'temperature': 0.1, 'version': 4});
    expect(legacy.customs.single.id, 'C1');
    expect(legacy.current.content.temperature, 0.1);
    expect(legacy.current.content.texts[DistillationSection.taskDirective], 'Distill.');
    // Unchanged settings are simply Standard (latest).
    expect(DistillationConfiguration.fromJson({'instructions': '', 'version': 1}).customs, isEmpty);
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
    expect(find.textContaining('· default'), findsNothing, reason: 'the default is named only at the top');
    expect(find.byKey(const Key('distillation-kind-standard')), findsOneWidget);
    // Line 2 says where the version comes from, and nothing more.
    String origin() => tester.widget<Text>(find.byKey(const Key('distillation-version-origin'))).data!;
    expect(origin(), 'Comes with Alembra');
    expect(tester.widget<Text>(find.byKey(const Key('distillation-version-label'))).data, 'Standard 1.2');
    Finder inDefaultPicker(String text) =>
        find.descendant(of: find.byKey(const Key('distillation-default-picker')), matching: find.text(text));
    expect(inDefaultPicker('Standard (latest) · 1.2'), findsOneWidget);

    // A standard version says it is read-only; Save shows only with a change.
    expect(
      find.text('Standard configurations are read-only.\nEdit the configuration to create a new configuration.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('distillation-save')), findsNothing);
    expect(find.byKey(const Key('distillation-save-button')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('distillation-row-taskDirective')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('distillation-editor-taskDirective')), findsOneWidget);
    expect(
      tester.widget<Tooltip>(find.byKey(const Key('distillation-editor-number'))).message,
      'Configuration section 3 of 9',
    );
    await tester.enterText(find.byKey(const Key('distillation-section-text')), 'Distill in one paragraph.');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('distillation-save-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('distillation-unsaved-taskDirective')), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-save-button')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('distillation-version-label'))).data, 'Custom 1');
    expect(find.byKey(const Key('distillation-kind-custom')), findsOneWidget);
    expect(origin(), 'From Standard 1.2');
    expect(
      tester.widget<Text>(find.byKey(const Key('distillation-version-saved'))).data,
      startsWith('Saved '),
      reason: 'the saved date has its own row, under where it comes from',
    );

    // A custom version can be renamed; names are unique.
    await tester.tap(find.byKey(const Key('distillation-version-rename')));
    await tester.pumpAndSettle();
    expect(find.text('Rename Custom 1'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'team-brief');
    await tester.pump();
    expect(find.text('Shown as Custom 1 · team-brief'), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-name-confirm')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('distillation-version-label'))).data, 'Custom 1 · team-brief');
    expect((await state.services.config.load()).distillation.customs.single.name, 'team-brief', reason: 'saved');
    expect(inDefaultPicker('Standard (latest) · 1.2'), findsOneWidget, reason: 'Save leaves the default');
    expect(find.text('Save keeps your edits as the next custom version.'), findsOneWidget);
    expect(
      state.distillationShownVersion.content.texts[DistillationSection.taskDirective],
      'Distill in one paragraph.',
    );

    // Reset brings the default back, as an unsaved change.
    await tester.tap(find.byKey(const Key('distillation-reset-section')));
    await tester.pumpAndSettle();
    expect(state.unsavedDistillationSections, {DistillationSection.taskDirective});

    // The assembled prompt shows what the model is sent.
    await tester.scrollUntilVisible(
      find.byKey(const Key('distillation-row-assembled')),
      100,
      scrollable: find
          .ancestor(of: find.byKey(const ValueKey('distillation-row-taskDirective')), matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('distillation-row-assembled')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-system-message')), findsOneWidget);
  });

  testWidgets('labeled Save and Discard buttons sit below the unsaved-changes line', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.byKey(const Key('inventory-distillation-settings')));
    await tester.pumpAndSettle();
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    expect(find.byKey(const Key('distillation-save-button')), findsNothing);
    expect(find.byKey(const Key('distillation-discard-button')), findsNothing);

    Future<void> edit() async {
      await tester.tap(find.byKey(const ValueKey('distillation-row-taskDirective')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('distillation-section-text')), 'Distill in one paragraph.');
      await tester.pump(const Duration(milliseconds: 500));
    }

    await edit();
    expect(find.text('Save as Custom 1'), findsOneWidget);
    // Discard asks first; Keep editing keeps the change.
    await tester.tap(find.byKey(const Key('distillation-discard-button')));
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(state.unsavedDistillationSections, isNotEmpty);
    await tester.tap(find.byKey(const Key('distillation-discard-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('distillation-discard-confirm')));
    await tester.pumpAndSettle();
    expect(state.unsavedDistillationSections, isEmpty);
    expect(find.byKey(const Key('distillation-save-button')), findsNothing);

    await edit();
    await tester.tap(find.byKey(const Key('distillation-save-button')));
    await tester.pumpAndSettle();
    expect(state.distillationShownVersion.id, 'C1');
    expect(state.unsavedDistillationSections, isEmpty);
  });

  testWidgets('Export is enabled only for a custom version; Import is always enabled (D108)', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.byKey(const Key('inventory-distillation-settings')));
    await tester.pumpAndSettle();
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    TextButton button(String key) => tester.widget<TextButton>(find.byKey(Key(key)));
    expect(find.text('Import'), findsOneWidget);
    expect(find.text('Export'), findsOneWidget);
    expect(button('distillation-export').onPressed, isNull);
    expect(button('distillation-import').onPressed, isNotNull);

    state.distillationConfig.draft = DistillationContent(
      texts: {DistillationSection.taskDirective: 'Distill in one paragraph.'},
    );
    await state.saveDistillation();
    await tester.pumpAndSettle();
    expect(button('distillation-export').onPressed, isNotNull);

    final saver = textFileSaver;
    final picker = configurationFilePicker;
    addTearDown(() {
      textFileSaver = saver;
      configurationFilePicker = picker;
    });
    String? saved;
    textFileSaver = (name, text) async {
      expect(name, 'alembra-distillation-config_team-brief.json');
      saved = text;
      return name;
    };
    await tester.tap(find.byKey(const Key('distillation-export')));
    await tester.pumpAndSettle();
    // The dialog asks for the name: letters, digits and dashes, at least 3.
    FilledButton confirm() => tester.widget<FilledButton>(find.byKey(const Key('distillation-name-confirm')));
    expect(tester.widget<TextField>(find.byKey(const Key('distillation-name-field'))).controller!.text, 'custom-1');
    for (final bad in ['ab', 'team brief', 'team_brief', 'tëam']) {
      await tester.enterText(find.byKey(const Key('distillation-name-field')), bad);
      await tester.pump();
      expect(confirm().onPressed, isNull, reason: bad);
    }
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'team-brief');
    await tester.pump();
    expect(find.text('Downloads alembra-distillation-config_team-brief.json'), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-name-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Exported Custom 1 to alembra-distillation-config_team-brief.json.'), findsOneWidget);
    expect(saved, contains('"exportedAs": "team-brief"'));

    // Someone else's edit of it comes back, named in a dialog that starts
    // from the name it was exported as.
    configurationFilePicker = () async =>
        (name: 'shared.json', text: sharedFile(withTask('Distill in a table.'), 'team-brief'));
    Future<void> import() async {
      await tester.tap(find.byKey(const Key('distillation-import')));
      await tester.pumpAndSettle();
    }

    await import();
    expect(find.byKey(const Key('distillation-import-dialog')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('distillation-name-field'))).controller!.text, 'team-brief');
    // Who shared it, from the file.
    expect(find.text('shared.json'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('distillation-import-shared-by'))).data,
      'Shared by Pat Lee (pat@example.com) · 30Dec2026',
    );
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'x');
    await tester.pump();
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'team-brief');
    await tester.pump();
    expect(find.text('Adds Custom 2 · team-brief'), findsOneWidget);
    await tester.tap(find.byKey(const Key('distillation-name-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Imported as Custom 2 · team-brief · from Standard 1.2.'), findsOneWidget);
    // It is selected in the Version drop-down; new turns keep their version.
    expect(state.distillationShownVersion.id, 'C2');
    expect(
      find.descendant(
        of: find.byKey(const Key('distillation-version-picker')),
        matching: find.text('Custom 2 · team-brief · from Standard 1.2'),
      ),
      findsOneWidget,
    );
    expect(state.distillationConfig.current.id, '1.2');

    // A name already used turns the field red, and Import stays disabled.
    configurationFilePicker = () async =>
        (name: 'shared.json', text: sharedFile(withTask('Distill as a list.'), 'team-brief'));
    await import();
    expect(find.text('A custom version is already named team-brief.'), findsOneWidget);
    expect(confirm().onPressed, isNull);
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'TEAM-BRIEF');
    await tester.pump();
    expect(confirm().onPressed, isNull, reason: 'names are compared ignoring case');
    await tester.enterText(find.byKey(const Key('distillation-name-field')), 'team-list');
    await tester.pump();
    await tester.tap(find.byKey(const Key('distillation-name-confirm')));
    await tester.pumpAndSettle();
    expect(state.distillationShownVersion.label, 'Custom 3 · team-list');

    // The same content again is not imported twice: a dialog says which
    // version has it, and can open that version.
    state.viewDistillationVersion('1.2');
    await import();
    expect(find.byKey(const Key('distillation-import-dialog')), findsNothing);
    expect(find.byKey(const Key('distillation-import-problem')), findsOneWidget);
    expect(find.text('You already have this configuration'), findsOneWidget);
    // The warning glyph keeps its own size, though the dialog stretches its icon slot.
    final glyph = find.descendant(
      of: find.byKey(const Key('distillation-import-problem')),
      matching: find.byType(SolidTriangle),
    );
    expect(tester.getSize(find.descendant(of: glyph, matching: find.byType(CustomPaint))), const Size.square(80));
    expect(find.text('shared.json'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('distillation-import-message'))).data,
      startsWith('The contents of this file are identical to your Custom 3 · team-list · from Standard 1.2'),
    );
    await tester.tap(find.byKey(const Key('distillation-import-open')));
    await tester.pumpAndSettle();
    expect(state.distillationShownVersion.id, 'C3');

    // A file edited after export is refused, in a dialog too.
    configurationFilePicker = () async =>
        (name: 'edited.json', text: saved!.replaceFirst('Distill in one paragraph.', 'Distill in a table.'));
    await import();
    expect(find.text('This file was changed after it was exported'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // A damaged file says so.
    configurationFilePicker = () async => (name: 'cut-off.json', text: saved!.substring(0, 40));
    await import();
    expect(find.text('This file is damaged'), findsOneWidget);
    expect(find.text('cut-off.json'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('distillation-import-problem')), findsNothing);
  });

  testWidgets('the default for new turns is picked at the top of Panel 2, apart from what is edited', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    state.openDistillationConfiguration();
    await tester.pumpAndSettle();
    Future<void> pick(String item) async {
      await tester.tap(find.byKey(const Key('distillation-default-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('distillation-default-$item')).last);
      await tester.pumpAndSettle();
    }

    await pick('1.0');
    expect((state.distillationConfig.pinned, state.distillationConfig.current.id), ('1.0', '1.0'));
    expect(state.distillationShownVersion.id, '1.0', reason: 'the version block shows the new default');

    // Unsaved changes stay with the version they edit when the default changes.
    state.editDistillation((c) => c.temperature = 0.5);
    await tester.pumpAndSettle();
    await pick('latest');
    expect(state.distillationConfig.followsLatestStandard, isTrue);
    expect(state.unsavedDistillationSections, isNotEmpty);
    expect(state.distillationShownVersion.id, '1.0');
  });

  testWidgets('any version can be edited; opening another with unsaved changes asks first', (tester) async {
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
    expect(find.textContaining('Read-only'), findsNothing);
    expect(tester.widget<TextField>(find.byKey(const Key('distillation-section-text'))).readOnly, isFalse);
    await tester.enterText(find.byKey(const Key('distillation-section-text')), 'You distill tersely.');
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.unsavedDistillationSections, {DistillationSection.persona});

    Future<void> open(String id) async {
      await tester.tap(find.byKey(const Key('distillation-version-picker')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('distillation-version-$id')).last);
      await tester.pumpAndSettle();
    }

    await open('C1');
    expect(find.text('Open Custom 1?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(state.distillationShownVersion.id, '1.0');
    await open('C1');
    await tester.tap(find.byKey(const Key('distillation-version-confirm')));
    await tester.pumpAndSettle();
    expect(state.distillationShownVersion.id, 'C1');
    expect(state.unsavedDistillationSections, isEmpty);
  });

  testWidgets('the Distillation glyph right of the Configuration picker opens the version the turn used', (
    tester,
  ) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(Scaffold).first));
    state.selectedTurn!.summaryTemplateVersion = '1.1';
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    final glyph = find.byKey(const Key('open-distillation-settings'));
    expect(
      tester.getCenter(glyph).dx,
      greaterThan(tester.getCenter(find.byKey(const Key('distillation-version-dropdown'))).dx),
    );
    expect(tester.widget<IconButton>(glyph).tooltip, 'Open Standard 1.1 in the Distillation Configuration');
    await tester.tap(glyph);
    await tester.pumpAndSettle();
    expect(state.view, AppView.distillation);
    expect(state.viewedDistillationVersion, '1.1');
    expect(find.textContaining('Standard 1.1'), findsWidgets);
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

  test('a custom version can be renamed to a name no other custom version has', () {
    final c = DistillationConfiguration();
    final a = c.save(DistillationContent());
    final b = c.save(DistillationContent()..twoPass = true);
    expect(c.renameCustom(a.id, 'team-brief'), isTrue);
    expect(a.label, 'Custom ${a.number} · team-brief');
    expect(c.renameCustom(b.id, 'Team-Brief'), isFalse, reason: 'names are unique, ignoring case');
    expect(b.name, isNull);
    expect(c.renameCustom(a.id, 'team-brief'), isTrue, reason: 'keeping its own name is fine');
    expect(c.renameCustom('1.2', 'standard-x'), isFalse, reason: 'standard versions keep their names');
    expect(c.renameCustom(b.id, 'x'), isFalse, reason: 'at least three letters, numbers or dashes');
    final back = DistillationVersion.fromJson(a.toJson());
    expect(back.name, 'team-brief');
  });
}

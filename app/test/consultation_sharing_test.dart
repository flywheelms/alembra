import 'dart:convert';

import 'package:alembra/data/consultation_json.dart';
import 'package:alembra/data/consultation_share.dart';
import 'package:alembra/domain/fingerprint.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/consultation_sharing.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/widgets/consultation_import_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

Future<AppState> pumpThen(WidgetTester tester) async {
  await pumpApp(tester);
  return appStateOf(tester);
}

void main() {
  Future<void> open(WidgetTester tester, String button) async {
    await pumpApp(tester);
    final id = appStateOf(tester).shownConversation!.id;
    await tester.tap(find.byKey(Key(button == 'share-consultation' ? 'share-$id' : button)));
    await tester.pumpAndSettle();
  }

  group('Import', () {
    /// Shares the app's own consultation, then imports that file.
    Future<Conversation> importShared(WidgetTester tester, {ShareOptions? options, String? text}) async {
      await pumpApp(tester);
      final c = appStateOf(tester).shownConversation!;
      final file =
          text ??
          consultationShareFile(
            c,
            options ?? ShareOptions(turnIds: {for (final t in c.turns) t.id}),
            sharedByName: 'Pat Lee',
            sharedByEmail: 'pat@example.com',
            at: DateTime(2026, 12, 30),
          );
      final picker = consultationFilePicker;
      consultationFilePicker = () async => (name: 'alembra-consultation_shared.json', text: file);
      addTearDown(() => consultationFilePicker = picker);
      await tester.tap(find.byKey(const Key('import-consultation')));
      await tester.pumpAndSettle();
      return c;
    }

    String text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

    testWidgets('reads the file: who shared it, what it holds, its name to change, everything included', (
      tester,
    ) async {
      final c = await importShared(tester);
      expect(find.byKey(const Key('import-dialog')), findsOneWidget);
      expect(text(tester, 'import-file'), 'alembra-consultation_shared.json');
      expect(text(tester, 'import-shared-by'), 'Shared by Pat Lee (pat@example.com) · 30Dec2026');
      expect(text(tester, 'import-holds'), startsWith('${c.turns.length} turn'));
      // Its own name is taken here (it is the same consultation), so the next free one.
      expect(tester.widget<TextField>(find.byKey(const Key('import-name'))).controller!.text, '${c.displayTitle}-2');
      expect(
        tester.widget<Text>(find.byKey(const Key('import-name-taken'))).data,
        'You already have a consultation named "${c.displayTitle}". Consultation names are unique, so it needs '
        'another name; "${c.displayTitle}-2" is suggested.',
      );
      for (final k in ['responses', 'distillations', 'refinements', 'tags']) {
        final box = tester.widget<CheckboxListTile>(find.byKey(Key('import-include-$k')));
        if (box.onChanged != null) expect(box.value, isTrue, reason: '$k is included by default');
      }

      // A name another consultation has is refused, ignoring case.
      await tester.enterText(find.byKey(const Key('import-name')), c.displayTitle.toUpperCase());
      await tester.pump();
      expect(find.text('A consultation is already named ${c.displayTitle.toUpperCase()}.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('import-confirm'))).onPressed, isNull);

      // A name is needed.
      await tester.enterText(find.byKey(const Key('import-name')), '  ');
      await tester.pump();
      expect(find.text('Give the consultation a name.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('import-confirm'))).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('import-name')), 'From Pat');
      await tester.pump();

      // The names are in the file, so it can be made blind.
      expect(text(tester, 'import-model-names-detail'), startsWith('The consultation shows the models by name'));
      await tester.ensureVisible(find.text('Make blind'));
      await tester.tap(find.text('Make blind'));
      await tester.pumpAndSettle();
      expect(text(tester, 'import-model-names-detail'), contains('Blind contribution - A'));

      await tester.ensureVisible(find.byKey(const Key('import-include-tags')));
      if (c.tags.isNotEmpty) await tester.tap(find.byKey(const Key('import-include-tags')));
      await tester.pumpAndSettle();
      final state = appStateOf(tester);
      final before = state.conversations.length;
      await tester.tap(find.byKey(const Key('import-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-dialog')), findsNothing);
      expect(
        find.text('Imported "From Pat" from Pat Lee, with ${c.turns.length} turn${c.turns.length == 1 ? '' : 's'}.'),
        findsOneWidget,
      );

      // It is the user's own now, selected, with new ids, blind and untagged.
      expect(state.conversations, hasLength(before + 1));
      final imported = state.selectedConversation!;
      expect(imported.title, 'From Pat');
      expect(imported.id, isNot(c.id));
      expect(imported.importedFrom?.name, 'Pat Lee');
      expect(imported.blindMode, isTrue);
      expect(imported.tags, isEmpty);
      expect(imported.turns.map((t) => t.prompt), c.turns.map((t) => t.prompt));
      expect(imported.turns.map((t) => t.id).toSet().intersection(c.turns.map((t) => t.id).toSet()), isEmpty);
      for (final r in imported.turns.expand((t) => t.responses)) {
        expect(r.modelId, startsWith('Blind contribution - '));
      }
      // Its Preference Pairs train the user's models (D80).
      for (final t in imported.turns.where((t) => t.refinement != null || t.summary.isNotEmpty)) {
        expect(state.pairsOf(t), isNotEmpty);
      }
      // And it is stored, to sync to every device.
      expect((await state.services.knowledgeCloud.loadConsultation(imported.id))?.importedFrom?.name, 'Pat Lee');
    });

    testWidgets('a file shared blind cannot be made blind again, and says the real names are not in it', (
      tester,
    ) async {
      await importShared(tester, options: null);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      final c = appStateOf(tester).shownConversation!;
      final blind = consultationShareFile(
        c,
        ShareOptions(turnIds: {for (final t in c.turns) t.id}, blind: true),
        sharedByName: 'Pat Lee',
        sharedByEmail: 'pat@example.com',
        at: DateTime(2026, 12, 30),
      );
      consultationFilePicker = () async => (name: 'blind.json', text: blind);
      await tester.tap(find.byKey(const Key('import-consultation')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('import-model-names')), findsNothing);
      expect(text(tester, 'import-model-names-detail'), startsWith('This file was shared blind'));
      expect(text(tester, 'import-model-names-detail'), contains('Blind contribution - A'));
    });

    testWidgets('a damaged, edited, foreign or too large file is refused in a dialog that says why', (tester) async {
      final c = await importShared(tester, text: '{"format": "alembra.consultation", "consul');
      expect(find.byKey(const Key('consultation-import-problem')), findsOneWidget);
      expect(find.text('This file is damaged'), findsOneWidget);
      expect(text(tester, 'consultation-import-file'), 'alembra-consultation_shared.json');

      Future<void> again(String file) async {
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        consultationFilePicker = () async => (name: 'x.json', text: file);
        await tester.tap(find.byKey(const Key('import-consultation')));
        await tester.pumpAndSettle();
      }

      final good = consultationShareFile(
        c,
        ShareOptions(turnIds: {for (final t in c.turns) t.id}),
        sharedByName: 'Pat',
        sharedByEmail: '',
        at: DateTime(2026, 12, 30),
      );
      await again(good.replaceFirst(c.turns.first.prompt, '${c.turns.first.prompt} (edited)'));
      expect(find.text('This file was changed after it was shared'), findsOneWidget);
      await again('{"format": "alembra.distillation-configuration"}');
      expect(find.text('This is not a shared consultation'), findsOneWidget);
      await again(good.replaceFirst('"formatVersion": 1', '"formatVersion": 9'));
      expect(find.text('This file needs a newer Alembra'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      consultationFilePicker = () async => throw const FormatException('big.json is too large.');
      await tester.tap(find.byKey(const Key('import-consultation')));
      await tester.pumpAndSettle();
      expect(find.text('This file can\'t be imported'), findsOneWidget);
      expect(find.byKey(const Key('import-dialog')), findsNothing);
    });

    testWidgets('consultation names are unique: the next free one is name-2, name-3…', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.shownConversation!;
      final name = c.displayTitle;
      expect(state.consultationNameTaken(name.toUpperCase()), isTrue);
      expect(state.consultationNameTaken(name, except: c.id), isFalse);
      expect(state.consultationNameTaken('  '), isFalse);
      expect(state.uniqueConsultationName('Nobody has this'), 'Nobody has this');
      expect(state.uniqueConsultationName(name), '$name-2');
      state.newConversation();
      expect(state.describeConsultation('$name-2'), isTrue);
      expect(state.uniqueConsultationName(name), '$name-3');

      // Renaming to a taken name is refused.
      expect(state.describeConsultation(name), isFalse);
      expect(state.selectedConversation!.title, '$name-2');
    });

    testWidgets('the title field refuses a name another consultation has', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final other = state.conversations.firstWhere((x) => x.id != state.shownConversation!.id && x.title.isNotEmpty);
      final mine = state.shownConversation!.title;
      await tester.tap(find.byKey(const Key('edit-consultation-title')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('consultation-title-field')), other.title);
      await tester.pump();
      expect(find.text('A consultation is already named ${other.title}.'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('consultation-title-field')), findsOneWidget, reason: 'Enter keeps it open');
      expect(state.shownConversation!.title, mine);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(state.shownConversation!.title, mine);
    });

    test('leaves out what the importer did not choose', () {
      final t =
          Turn(
              id: 'a',
              prompt: 'Q',
              createdAt: DateTime.utc(2026, 12, 1),
              responses: [
                ModelResponse(modelId: 'm', blindLabel: 'A')
                  ..text = 'R'
                  ..status = ResponseStatus.done,
              ],
            )
            ..summary = 'S'
            ..summaryStatus = ResponseStatus.done;
      t.refinementVersions.add(Refinement(text: 'F', savedAt: DateTime.utc(2026, 12, 2)));
      final shared = readConsultationShare(
        consultationShareFile(
          Conversation(id: 'c', title: 'One', turns: [t], tags: ['x']),
          const ShareOptions(turnIds: {'a'}),
          sharedByName: 'Pat',
          sharedByEmail: 'p@e.com',
          at: DateTime.utc(2026, 12, 30),
        ),
      );
      var n = 0;
      Conversation import({bool responses = true, bool distillations = true, bool refinements = true}) =>
          importedConsultation(
            shared,
            name: ' Mine ',
            responses: responses,
            distillations: distillations,
            refinements: refinements,
            tags: false,
            newId: (p) => '$p${n++}',
            at: DateTime.utc(2026, 12, 31),
          );
      final all = import();
      expect(all.title, 'Mine');
      expect(all.tags, isEmpty);
      expect(all.activeSince, DateTime.utc(2026, 12, 31));
      expect(all.turns.single.summary, 'S');
      expect(all.turns.single.refinement?.text, 'F');
      expect(all.importedFrom?.sharedAt, DateTime.utc(2026, 12, 30));

      final noDistillation = import(distillations: false).turns.single;
      expect(noDistillation.summary, isEmpty);
      expect(noDistillation.summaryStatus, ResponseStatus.waiting, reason: 'it offers Distill now');
      final bare = import(responses: false, distillations: false, refinements: false).turns.single;
      expect(bare.responses, isEmpty);
      expect(bare.summaryStatus, ResponseStatus.done, reason: 'nothing to distill');
      expect(bare.refinement, isNull);
    });

    test('reads back what was shared, with the sharer\'s turn numbers', () {
      final t = [
        for (final id in ['a', 'b', 'c'])
          Turn(id: id, prompt: 'Q $id', createdAt: DateTime.utc(2026, 12, 1), responses: []),
      ];
      final c = Conversation(id: 'c', title: 'Three', turns: t, tags: ['x']);
      final s = readConsultationShare(
        consultationShareFile(
          c,
          const ShareOptions(turnIds: {'a', 'c'}),
          sharedByName: 'Pat',
          sharedByEmail: 'p@e.com',
          at: DateTime.utc(2026, 12, 30),
        ),
      );
      expect(s.turns.map((t) => t.id), ['a', 'c']);
      expect(s.turnNumbers, [1, 3]);
      expect(s.sharedByName, 'Pat');
      expect(s.tags, ['x']);
      expect(s.blind, isFalse);
    });
  });

  testWidgets('Share, right of a consultation\'s Pin in Panel 2, opens the Share dialog (D99)', (tester) async {
    final id = (await pumpThen(tester)).shownConversation!.id;
    final c = appStateOf(tester).shownConversation!;
    final pin = find.byKey(Key(c.pinnedOrder == null ? 'pin-$id' : 'unpin-$id'));
    final share = find.byKey(Key('share-$id'));
    expect(tester.getCenter(share).dx, greaterThan(tester.getCenter(pin).dx));
    expect((tester.getCenter(share).dy - tester.getCenter(pin).dy).abs(), lessThan(2));
    expect(find.byKey(const Key('share-consultation')), findsNothing);
    await tester.tap(share);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('share-summary')), matching: find.text(c.displayTitle)),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-dialog')), findsNothing);
  });

  testWidgets('Share picks the turns, what to include and how to send; the preview sends nothing', (tester) async {
    await open(tester, 'share-consultation');
    final c = appStateOf(tester).shownConversation!;
    String text(String key) => tester.widget<Text>(find.byKey(Key(key))).data!;
    final n = c.turns.length;
    expect(text('share-turn-count'), '$n of $n');
    expect(text('share-file'), startsWith('${shareFileName(c)} · about '));

    // Unchoosing every turn disables Share and says why.
    await tester.tap(find.byKey(const Key('share-turns-all')));
    await tester.pumpAndSettle();
    expect(text('share-turn-count'), '0 of $n');
    expect(text('share-turns-detail'), 'Choose at least one turn to share.');
    expect(tester.widget<FilledButton>(find.byKey(const Key('share-confirm'))).onPressed, isNull);

    // One turn: the counts follow it.
    await tester.tap(find.byKey(Key('share-turn-${c.turns.first.id}')));
    await tester.pumpAndSettle();
    expect(text('share-turn-count'), '1 of $n');
    if (n > 1) expect(text('share-turns-detail'), startsWith('Only the chosen turns are shared'));

    // Model names are blind by default; Download saves only the chosen turn.
    expect(text('share-model-names-detail'), startsWith('The file names each model Blind contribution - A'));
    final saved = <String, String>{};
    final saver = textFileSaver;
    textFileSaver = (name, text) async {
      saved[name] = text;
      return name;
    };
    addTearDown(() => textFileSaver = saver);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.byKey(const Key('share-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-dialog')), findsNothing);
    final j = jsonDecode(saved[shareFileName(c)]!) as Map<String, Object?>;
    expect(j['turnNumbers'], [1]);
    expect((j['included']! as Map)['modelNames'], 'blind');
    expect(((j['consultation']! as Map)['turns']! as List).single, containsPair('id', c.turns.first.id));
    expect(find.textContaining(n == 1 ? 'with its turn.' : 'with turn 1.'), findsOneWidget);
  });

  testWidgets('Show names puts the model names in the file', (tester) async {
    await open(tester, 'share-consultation');
    final c = appStateOf(tester).shownConversation!;
    String? saved;
    final saver = textFileSaver;
    textFileSaver = (name, text) async {
      saved = text;
      return name;
    };
    addTearDown(() => textFileSaver = saver);
    await tester.ensureVisible(find.text('Show names'));
    await tester.tap(find.text('Show names'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('share-model-names-detail'))).data,
      'The recipient sees which model wrote each response.',
    );
    expect(find.byKey(const Key('share-method-email')), findsNothing, reason: 'Download only (D113)');
    await tester.tap(find.byKey(const Key('share-confirm')));
    await tester.pumpAndSettle();
    final j = jsonDecode(saved!) as Map<String, Object?>;
    expect((j['included']! as Map)['modelNames'], 'shown');
    expect(
      find.textContaining(c.turns.length == 1 ? 'with its turn.' : 'with all ${c.turns.length} turns.'),
      findsOneWidget,
    );
  });

  testWidgets('a file that cannot be saved says so and keeps the dialog', (tester) async {
    await open(tester, 'share-consultation');
    final saver = textFileSaver;
    textFileSaver = (name, text) async => null;
    addTearDown(() => textFileSaver = saver);
    await tester.tap(find.byKey(const Key('share-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    expect(find.textContaining('could not save'), findsOneWidget);
  });

  group('the shared file', () {
    Conversation sample() {
      final t1 =
          Turn(
              id: 't1',
              prompt: 'First?',
              createdAt: DateTime.utc(2026, 12, 1),
              responses: [
                ModelResponse(modelId: 'gemma3:12b', blindLabel: 'A')
                  ..text = 'One'
                  ..status = ResponseStatus.done
                  ..errorDetail = 'gemma3:12b ran out of memory'
                  ..provenance = const ResponseProvenance(
                    modelName: 'Google Gemma 3 12B',
                    provider: 'Ollama',
                    llmType: LlmType.onDevice,
                    governance: Governance.trainingEligible,
                    temperature: 0.7,
                    contextWindow: 8192,
                    providerModelId: 'gemma3:12b',
                    quantization: 'Q4_K_M',
                  ),
              ],
            )
            ..summary = 'Distilled one'
            ..summaryModelId = 'mistral-small';
      Contribution from(String id, ContributionSource source, String? label) => Contribution(
        id: id,
        source: source,
        modelId: source == ContributionSource.summary ? 'mistral-small' : 'gemma3:12b',
        blindLabel: label,
        text: 'x',
        start: 0,
        end: 1,
        addedAt: DateTime.utc(2026, 12, 3),
        order: 0,
        insertedAt: 0,
      );
      t1.refinementVersions.addAll([
        Refinement(text: 'Old', savedAt: DateTime.utc(2026, 12, 2)),
        Refinement(
          text: 'New',
          savedAt: DateTime.utc(2026, 12, 3),
          version: 2,
          contributions: [from('k1', ContributionSource.response, 'A'), from('k2', ContributionSource.summary, null)],
        ),
      ]);
      final t2 = Turn(id: 't2', prompt: 'Second?', createdAt: DateTime.utc(2026, 12, 4), responses: []);
      return Conversation(id: 'c1', title: 'Glaciers', turns: [t1, t2], tags: ['ice'], pinnedOrder: 2.5);
    }

    Map<String, Object?> share(ShareOptions o) =>
        jsonDecode(
              consultationShareFile(
                sample(),
                o,
                sharedByName: 'Pat',
                sharedByEmail: 'pat@example.com',
                at: DateTime.utc(2026, 12, 30),
              ),
            )
            as Map<String, Object?>;

    test('holds what was chosen, who shared it and when, and a fingerprint of the consultation', () {
      final j = share(const ShareOptions(turnIds: {'t1', 't2'}));
      expect(j['format'], consultationShareFormat);
      expect(j['formatVersion'], 1);
      expect(j['sharedBy'], {'name': 'Pat', 'email': 'pat@example.com'});
      expect(j['sharedAt'], '2026-12-30T00:00:00.000Z');
      expect(j['turnNumbers'], [1, 2]);
      final c = j['consultation']! as Map<String, Object?>;
      expect(j['fingerprint'], consultationShareFingerprint(c));
      expect(c['tags'], ['ice']);
      expect(c.containsKey('pinnedOrder'), isFalse, reason: 'the sharer\'s list state stays with them');
      final t1 = (c['turns']! as List).first as Map;
      expect((t1['refinementVersions'] as List).single, containsPair('text', 'New'));
      expect((t1['summary'] as Map)['text'], 'Distilled one');
      // It reads back as a consultation.
      expect(conversationFromJson(c).turns.map((t) => t.id), ['t1', 't2']);
    });

    test('leaves out what was not chosen', () {
      final j = share(
        const ShareOptions(
          turnIds: {'t2'},
          responses: false,
          distillations: false,
          refinements: false,
          tags: false,
          blind: true,
        ),
      );
      expect(j['turnNumbers'], [2]);
      final c = j['consultation']! as Map<String, Object?>;
      expect(c['tags'], isEmpty);
      expect(c['blindMode'], isTrue);
      final t = (c['turns']! as List).single as Map;
      expect(t['id'], 't2');
      final one =
          (share(
                    const ShareOptions(turnIds: {'t1'}, responses: false, distillations: false, refinements: false),
                  )['consultation']!
                  as Map)['turns']
              as List;
      final t1 = one.single as Map;
      expect(t1['responses'], isEmpty);
      expect(t1.containsKey('summary'), isFalse);
      expect(t1['refinementVersions'], isEmpty);
    });

    test('blind, it names every model Blind contribution - A and never the real one (D114)', () {
      final j = share(const ShareOptions(turnIds: {'t1'}, blind: true));
      final file = jsonEncode(j);
      for (final real in ['gemma', 'Gemma', 'Ollama', 'Q4_K_M', 'mistral']) {
        expect(file, isNot(contains(real)), reason: real);
      }
      final t = ((j['consultation']! as Map)['turns'] as List).single as Map;
      final r = (t['responses'] as List).single as Map;
      expect(r['modelId'], 'Blind contribution - A');
      expect(r['errorDetail'], isNull);
      expect(r['provenance'], containsPair('modelName', 'Blind contribution - A'));
      expect(r['provenance'], containsPair('governance', 'trainingEligible'), reason: 'governance decides training');
      expect((t['summary'] as Map)['modelId'], blindDistillationModel);
      final k = ((t['refinementVersions'] as List).single as Map)['contributions'] as List;
      expect([for (final c in k) (c as Map)['modelId']], ['Blind contribution - A', blindDistillationModel]);
      // Shown, the names stay.
      expect(jsonEncode(share(const ShareOptions(turnIds: {'t1'}))), contains('Google Gemma 3 12B'));
    });

    test('carries every Refinement version when asked', () {
      final c = share(const ShareOptions(turnIds: {'t1'}, earlierVersions: true))['consultation']! as Map;
      expect(((c['turns'] as List).single as Map)['refinementVersions'], hasLength(2));
    });
  });

  test('fingerprints read whole-number decimals the same on the desktop and the web', () {
    expect(
      canonicalJson({
        'a': 1.0,
        'b': [2.0, 0.5],
        'c': 3,
      }),
      '{"a":1,"b":[2,0.5],"c":3}',
    );
    expect(fnv1a(canonicalJson({'topP': 1.0})), fnv1a(canonicalJson({'topP': 1})));
  });

  test('the shared file is named after the consultation', () {
    Conversation named(String title) => Conversation(id: 'x', title: title, turns: []);
    expect(shareFileName(named('Q3 pricing: what now?')), 'alembra-consultation_q3-pricing-what-now.json');
    expect(shareFileName(named('a' * 60)).length, 'alembra-consultation_.json'.length + 40);
  });

  testWidgets('Import uses the custom consultation import icon, and Share the three-node share icon', (tester) async {
    await pumpApp(tester);
    expect(
      find.descendant(of: find.byKey(const Key('import-consultation')), matching: find.byType(ConsultationImportIcon)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(Key('share-${appStateOf(tester).shownConversation!.id}')),
        matching: find.byIcon(Icons.share_outlined),
      ),
      findsOneWidget,
    );
  });
}

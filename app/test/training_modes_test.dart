import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, openView, pumpApp;

void main() {
  testWidgets('Knowledge Cloud models show whether they are training, and how', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    // Continuous: infinity glyph; periodic: repeating calendar; not training: nothing.
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-alembra-personal'))).icon, Icons.all_inclusive);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-gemma-12b'))).icon, Icons.event_repeat);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-team-llm'))).icon, Icons.event_repeat);
    expect(find.byTooltip('Training: Periodic · Weekly on Sunday at 3:00 AM'), findsOneWidget);
    for (final id in ['qwen-coder', 'llama-8b', 'claude', 'gemini', 'openai-gpt']) {
      expect(find.byKey(ValueKey('training-$id')), findsNothing, reason: id);
    }
  });

  testWidgets('a Knowledge Cloud model can be set to train continuously or periodically', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    await openView(tester, 'Model Inventory');
    await tester.tap(find.text('Qwen3 Coder 30B').first);
    await tester.pumpAndSettle();

    final mode = find.byKey(const Key('training-mode'));
    await tester.ensureVisible(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: mode, matching: find.text('Periodic')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trained periodically: Daily at 2:00 AM'), findsOneWidget);
    expect(find.byKey(const ValueKey('training-qwen-coder')), findsOneWidget);

    await tester.tap(find.descendant(of: mode, matching: find.text('Continuous')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trained periodically'), findsNothing);
    await tester.tap(find.byKey(const Key('open-training-pipeline')));
    await tester.pumpAndSettle();
    expect(appStateOf(tester).view, AppView.training);
    expect(appStateOf(tester).selectedPipeline?.id, 'qwen-coder');
    final qwen = appStateOf(tester).modelById('qwen-coder')!;
    expect(qwen.trainingMode, TrainingMode.continuous);
    expect(appStateOf(tester).trainingModels, contains(qwen));
  });

  testWidgets('a Frontier Model is never trained', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('training-mode')), findsNothing);
    expect(find.textContaining('Frontier Models are not trained'), findsOneWidget);
    final state = appStateOf(tester);
    final claude = state.modelById('claude')!;
    state.setTrainingMode(claude, TrainingMode.continuous);
    expect(claude.trainingMode, TrainingMode.off);
    expect(claude.isTraining, isFalse);
  });

  testWidgets('the training status item lists every model being trained', (tester) async {
    await pumpApp(tester);
    expect(find.text('3 models training'), findsOneWidget);
    await tester.tap(find.text('3 models training'));
    await tester.pumpAndSettle();
    for (final id in ['alembra-personal', 'gemma-12b', 'team-llm']) {
      expect(find.byKey(ValueKey('training-model-$id')), findsOneWidget, reason: id);
    }
  });

  test(
    'a Training Pipeline is saved: type, schedule, tags and last run; a document without one reads as not training',
    () async {
      final db = seededMockFirestore();
      final first = AppState(fastServices(firestore: db));
      await first.load();
      final weekly = RecurrenceRule(
        start: DateTime(2027, 1, 4, 1, 30),
        interval: 2,
        unit: RepeatUnit.week,
        weekdays: {DateTime.monday, DateTime.thursday},
        end: RepeatEnd.afterCount,
        count: 6,
      );
      final m = first.modelById('llama-8b')!;
      first.setTrainingMode(m, TrainingMode.periodic, schedule: weekly);
      first.setTrainingTags(m, ['Spain', ' geography ']);
      first.updateModel(
        m,
        (x) => x.lastTrainingRun = TrainingRun(
          at: DateTime(2027, 1, 4, 1, 30),
          oldestTurnAt: DateTime(2026, 12, 1),
          newestTurnAt: DateTime(2027, 1, 3),
        ),
      );
      first.updateModel(m, (x) => x.trainedPairKeys = {'k2', 'k1'});

      final second = AppState(fastServices(firestore: db));
      await second.load();
      final llama = second.modelById('llama-8b')!;
      expect(llama.trainingMode, TrainingMode.periodic);
      expect(llama.trainingSchedule.label, 'Every 2 weeks on Monday, Thursday at 1:30 AM, 6 times');
      expect(llama.trainingTags, ['geography', 'spain']);
      expect(llama.lastTrainingRun?.oldestTurnAt, DateTime(2026, 12, 1));
      expect(llama.lastTrainingRun?.newestTurnAt, DateTime(2027, 1, 3));
      expect(llama.trainedPairKeys, {'k1', 'k2'});

      final old = rosterModelToDoc(llama, order: 0)
        ..remove(RosterFields.trainingMode)
        ..remove(RosterFields.trainingSchedule)
        ..remove(RosterFields.trainingTags)
        ..remove(RosterFields.lastTrainingRun)
        ..remove(RosterFields.trainedPairs);
      final read = rosterModelFromDoc('old', old);
      expect(read.trainingMode, TrainingMode.off);
      expect(read.trainingSchedule.label, 'Daily at 2:00 AM');
      expect(read.trainingTags, isEmpty);
      expect(read.lastTrainingRun, isNull);
      expect(read.trainedPairKeys, isEmpty);
      expect(rosterModelFromDoc('odd', {...old, RosterFields.trainingMode: 'batch'}).trainingMode, TrainingMode.off);
    },
  );
}

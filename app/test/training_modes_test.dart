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
    // Continuous: infinity glyph; batch: repeating calendar; not training: nothing.
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-alembra-personal'))).icon, Icons.all_inclusive);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-gemma-12b'))).icon, Icons.event_repeat);
    expect(tester.widget<Icon>(find.byKey(const ValueKey('training-team-llm'))).icon, Icons.event_repeat);
    expect(find.byTooltip('Training: Batch · Weekly'), findsOneWidget);
    for (final id in ['qwen-coder', 'llama-8b', 'claude', 'gemini', 'openai-gpt']) {
      expect(find.byKey(ValueKey('training-$id')), findsNothing, reason: id);
    }
  });

  testWidgets('a Knowledge Cloud model can be set to train continuously or in batches', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    await openView(tester, 'Model Inventory');
    await tester.tap(find.text('Qwen3 Coder 30B').first);
    await tester.pumpAndSettle();

    final mode = find.byKey(const Key('training-mode'));
    await tester.ensureVisible(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: mode, matching: find.text('Batch')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('batch-schedule')), findsOneWidget);
    expect(find.byKey(const ValueKey('training-qwen-coder')), findsOneWidget);

    await tester.tap(find.descendant(of: mode, matching: find.text('Continuous')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('batch-schedule')), findsNothing);
    final qwen = appStateOf(tester).modelById('qwen-coder')!;
    expect(qwen.trainingMode, TrainingMode.continuous);
    expect(appStateOf(tester).trainingModels, contains(qwen));
  });

  testWidgets('a Frontier SaaS model is never trained', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Inventory');
    await tester.tap(find.text('Claude'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('training-mode')), findsNothing);
    expect(find.textContaining('Frontier SaaS models are not trained'), findsOneWidget);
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

  test('training modes are saved, and older documents default to not training', () async {
    final db = seededMockFirestore();
    final first = AppState(fastServices(firestore: db));
    await first.load();
    first.setTrainingMode(first.modelById('llama-8b')!, TrainingMode.batch, schedule: BatchSchedule.whenEnoughData);

    final second = AppState(fastServices(firestore: db));
    await second.load();
    final llama = second.modelById('llama-8b')!;
    expect(llama.trainingMode, TrainingMode.batch);
    expect(llama.batchSchedule, BatchSchedule.whenEnoughData);

    final old = rosterModelToDoc(llama, order: 0)
      ..remove(RosterFields.trainingMode)
      ..remove(RosterFields.batchSchedule);
    final read = rosterModelFromDoc('old', old);
    expect(read.trainingMode, TrainingMode.off);
    expect(read.batchSchedule, BatchSchedule.nightly);
  });
}

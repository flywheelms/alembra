import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, openView, pumpApp;

void main() {
  testWidgets('Panel 2 lists the trained models by location, without Frontier Models, with their training glyph', (
    tester,
  ) async {
    await pumpApp(tester);
    await openView(tester, 'Training Pipelines');
    for (final t in AppState.pipelineLocations) {
      expect(find.byKey(ValueKey('pipeline-location-${t.name}')), findsOneWidget, reason: t.name);
    }
    expect(find.byKey(const ValueKey('pipeline-location-frontierSaas')), findsNothing);
    for (final (id, icon) in [
      ('alembra-personal', Icons.all_inclusive),
      ('gemma-12b', Icons.event_repeat),
      ('team-llm', Icons.event_repeat),
    ]) {
      final tile = find.byKey(ValueKey('pipeline-$id'));
      expect(tile, findsOneWidget, reason: id);
      final glyph = find.descendant(of: tile, matching: find.byKey(ValueKey('training-$id')));
      expect(tester.widget<Icon>(glyph).icon, icon, reason: id);
      // The glyph is right of the name.
      final name = appStateOf(tester).modelById(id)!.name;
      expect(
        tester.getTopLeft(glyph).dx,
        greaterThan(tester.getTopLeft(find.descendant(of: tile, matching: find.text(name))).dx),
      );
    }
    for (final id in ['claude', 'qwen-coder']) {
      expect(find.byKey(ValueKey('pipeline-$id')), findsNothing, reason: id);
    }
  });

  testWidgets('Panel 3 shows the target model, its type, schedule, data and last run', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    await openView(tester, 'Training Pipelines');
    final state = appStateOf(tester);

    // Continuous: no schedule.
    await tester.tap(find.byKey(const ValueKey('pipeline-alembra-personal')));
    await tester.pumpAndSettle();
    for (final s in ['Target model', 'Type of training', 'Data', 'Last training run']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Personal Knowledge Cloud'), findsWidgets);
    expect(find.text('Schedule'), findsNothing);
    expect(find.text('Dec 27, 2026, 2:00 AM'), findsOneWidget);
    expect(find.text('Dec 20, 2026, 9:14 AM'), findsOneWidget);
    expect(find.text('Dec 26, 2026, 6:42 PM'), findsOneWidget);

    // Periodic: its schedule, and when it runs next.
    await tester.tap(find.byKey(const ValueKey('pipeline-team-llm')));
    await tester.pumpAndSettle();
    expect(find.text('Schedule'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('schedule-label'))).data, 'Weekly on Sunday at 3:00 AM');
    expect(find.text('Never trained'), findsOneWidget);
    expect(find.text('Next run'), findsOneWidget);

    // A preset from the drop-down.
    await tester.tap(find.byKey(const Key('schedule-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily').last);
    await tester.pumpAndSettle();
    final team = state.modelById('team-llm')!;
    expect(team.trainingSchedule.label, 'Daily at 3:00 AM');

    // Custom…: Google Calendar's Custom recurrence dialog.
    await tester.tap(find.byKey(const Key('schedule-repeat')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('schedule-custom')).last);
    await tester.pumpAndSettle();
    expect(find.text('Custom recurrence'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('custom-interval')), '2');
    await tester.tap(find.byKey(const Key('custom-unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom-unit-week')).last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('custom-day-${DateTime.wednesday}')));
    await tester.tap(find.byKey(const Key('custom-end-after')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-count')), '4');
    await tester.pump();
    await tester.tap(find.byKey(const Key('custom-done')));
    await tester.pumpAndSettle();
    expect(team.trainingSchedule.label, 'Every 2 weeks on Sunday, Wednesday at 3:00 AM, 4 times');
    // The custom rule is listed in the drop-down, as in Google Calendar.
    expect(find.text('Every 2 weeks on Sunday, Wednesday, 4 times'), findsOneWidget);

    // Continuous hides the schedule.
    await tester.tap(find.descendant(of: find.byKey(const Key('pipeline-type')), matching: find.text('Continuous')));
    await tester.pumpAndSettle();
    expect(team.trainingMode, TrainingMode.continuous);
    expect(find.text('Schedule'), findsNothing);
  });

  testWidgets('data tags: All, or tags chosen from those the data carries', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    final state = appStateOf(tester);
    final c = state.conversations.firstWhere((c) => c.turns.isNotEmpty);
    state.addConsultationTag(c.id, 'geography');
    state.addConsultationTag(c.id, 'capitals');
    await openView(tester, 'Training Pipelines');
    await tester.tap(find.byKey(const ValueKey('pipeline-gemma-12b')));
    await tester.pumpAndSettle();
    final gemma = state.modelById('gemma-12b')!;
    expect(find.textContaining('All data:'), findsOneWidget);

    for (final tag in ['geography', 'capitals']) {
      await tester.tap(find.byKey(const Key('pipeline-tags')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('pipeline-tag-$tag')).last);
      await tester.pumpAndSettle();
    }
    expect(gemma.trainingTags, ['capitals', 'geography']);
    expect(find.byKey(const ValueKey('pipeline-chosen-tag-capitals')), findsOneWidget);
    expect(find.textContaining('Consultations tagged with any of these'), findsOneWidget);

    // A chosen tag is no longer offered, and its chip removes it.
    await tester.tap(find.byKey(const Key('pipeline-tags')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pipeline-tag-capitals')), findsNothing);
    await tester.tap(find.text('All').last);
    await tester.pumpAndSettle();
    expect(gemma.trainingTags, isEmpty);
  });

  test('a run trains only on its tags\' approved turns, and records their span', () async {
    final state = AppState(fastServices());
    await state.load();
    final gemma = state.modelById('gemma-12b')!;
    final withTurns = state.conversations.where((c) => c.turns.isNotEmpty).toList();
    expect(withTurns.length, greaterThan(1));
    // Approve a pair on every turn that has one.
    for (final p in [...state.pairs]) {
      state.setPairStatus(p, PairStatus.approved);
    }
    final all = state.pipelineTurns(gemma);
    expect(all, isNotEmpty);

    final tagged = withTurns.firstWhere((c) => c.turns.any(all.contains));
    state.addConsultationTag(tagged.id, 'chosen');
    state.setTrainingTags(gemma, ['chosen']);
    final turns = state.pipelineTurns(gemma);
    expect(turns, isNotEmpty);
    expect(turns.every(tagged.turns.contains), isTrue);

    state.trainNow(gemma);
    expect(state.trainingModelId, gemma.id);
    for (var i = 0; i < 500 && state.training; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final times = [for (final t in turns) t.createdAt]..sort();
    final run = gemma.lastTrainingRun!;
    expect(run.oldestTurnAt, times.first);
    expect(run.newestTurnAt, times.last);
    expect(state.checkpoints.first.baseModel, gemma.name);

    // A model that is not trained has no pipeline to run.
    final qwen = state.modelById('qwen-coder')!;
    state.trainNow(qwen);
    expect(state.training, isFalse);
  });
}

import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/connection_health.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show pumpApp;
import 'package:alembra/domain/consultation.dart';

/// Loads the app state and waits for the startup connection checks.
Future<AppState> checkedState() async {
  final state = AppState(fastServices());
  await state.load();
  await settleHealth(state);
  return state;
}

Future<void> settleHealth(AppState state) async {
  for (var i = 0; i < 200 && state.roster.any((m) => m.health == HealthStatus.checking); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

AppState stateOf(WidgetTester tester) => AppScope.of(tester.element(find.byType(Workbench)));

Future<void> consult(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('composer')), 'Is everyone there?');
  await tester.pump(); // Consult enables once the prompt is long enough
  await tester.tap(find.byKey(const Key('send')));
  await tester.pumpAndSettle();
}

void main() {
  group('dialog text', () {
    test('names one, two, or more unreachable models', () {
      expect(
        unreachableConsultMessage(['ABC']),
        'The ABC model is unreachable. Remove from the Active Roster and continue?',
      );
      expect(
        unreachableConsultMessage(['ABC', 'XYZ']),
        'The ABC and XYZ models are unreachable. Remove from the Active Roster and continue?',
      );
      expect(
        unreachableConsultMessage(['ABC', 'XYZ', 'DEF']),
        'The ABC, XYZ, and DEF models are unreachable. Remove from the Active Roster and continue?',
      );
      expect(noModelsReachableMessage, 'No models are reachable. Consultation is not available.');
      expect(
        unreachableActivateMessage('ABC'),
        'The ABC model is unreachable and cannot be added to the Active Roster at this time.',
      );
    });
  });

  group('connection checks', () {
    test('run on startup', () async {
      final state = await checkedState();
      final gpt = state.modelById('openai-gpt')!;
      expect(gpt.health, HealthStatus.unreachable);
      expect(gpt.healthCheckedAt, isNotNull);
      expect(state.modelById('gemma-12b')!.health, HealthStatus.healthy);
      expect(state.unreachableInConsultRoster, [gpt]);
    });

    test('run when a model is added to the Model Roster', () async {
      final state = await checkedState();
      state.addModel('Mistral Large', LlmType.frontierSaas, 'Mistral via LiteLLM');
      final added = state.roster.last;
      expect(added.health, HealthStatus.checking);
      await settleHealth(state);
      expect(added.health, HealthStatus.healthy);
    });

    test('run when a model is added to the Active Roster; an unreachable one is refused', () async {
      final state = await checkedState();
      state.toggleActive('openai-gpt'); // off
      expect(await state.activateIfReachable('openai-gpt'), isFalse);
      expect(state.modelById('openai-gpt')!.active, isFalse);

      // Gemini is in the Model Roster but not selected.
      expect(await state.activateIfReachable('gemini'), isTrue);
      expect(state.modelById('gemini')!.active, isTrue);
      // Gemma is not in the bar, so it cannot be selected there.
      expect(await state.activateIfReachable('gemma-12b'), isFalse);
      expect(state.modelById('gemma-12b')!.active, isFalse);
    });

    test('run on every prompt for the models it goes to', () async {
      final state = await checkedState();
      final before = state.modelById('claude')!.healthCheckedAt!;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final unreachable = await state.checkConsultRoster();
      expect(unreachable.map((m) => m.id), ['openai-gpt']);
      expect(state.modelById('claude')!.healthCheckedAt!.isAfter(before), isTrue);
      // Gemma is not in the Active Roster, so it is not checked.
      expect(state.modelById('gemma-12b')!.healthCheckedAt!.isAfter(before), isFalse);
    });

    test('a failed response makes no Preference Pair', () async {
      final state = await checkedState();
      state.newConversation();
      state.sendPrompt('Hello');
      final turn = state.selectedTurn!;
      while (state.isStreaming) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      turn.responses[1].status = ResponseStatus.error;
      expect(state.saveRefinement('${turn.responses[0].text} (edited)'), isNull);
      final pairs = state.pairs.where((p) => p.turnId == turn.id);
      // Every training-eligible response but the failed one (D122).
      expect(pairs, hasLength(turn.responses.where((r) => r.status == ResponseStatus.done && pairable(r)).length));
      expect(pairs.map((p) => p.rejectedModelId), isNot(contains(turn.responses[1].modelId)));
    });
  });

  group('Consult', () {
    testWidgets('asks to remove an unreachable model; Cancel sends nothing', (tester) async {
      await pumpApp(tester);
      final turns = stateOf(tester).selectedConversation!.turns.length;
      await consult(tester);
      expect(find.text('The GPT model is unreachable. Remove from the Active Roster and continue?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(stateOf(tester).selectedConversation!.turns, hasLength(turns));
      expect(stateOf(tester).modelById('openai-gpt')!.active, isTrue);
    });

    testWidgets('Continue removes the unreachable model and consults the rest', (tester) async {
      await pumpApp(tester);
      await consult(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      final state = stateOf(tester);
      expect(state.modelById('openai-gpt')!.active, isFalse);
      expect(state.selectedTurn!.prompt, 'Is everyone there?');
      expect(state.selectedTurn!.responses.map((r) => r.modelId), isNot(contains('openai-gpt')));
    });

    String composerHint(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(const Key('composer'))).decoration!.hintText!;
    FilledButton consultButton(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const Key('send')));
    String consultTooltip(WidgetTester tester) => tester
        .widget<Tooltip>(find.ancestor(of: find.byKey(const Key('send')), matching: find.byType(Tooltip)).first)
        .message!;

    testWidgets('is disabled, and says why, while no selected model is healthy', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      state.deactivate(state.activeRoster.where((m) => m.id != 'openai-gpt').toList());
      await tester.pumpAndSettle();
      expect(state.modelById('openai-gpt')!.health, HealthStatus.unreachable);
      expect(consultButton(tester).onPressed, isNull);
      expect(consultTooltip(tester), 'None of the models selected in the Model Roster is healthy yet.');
      expect(state.validatePrompt('Is everyone there?'), isNotNull, reason: 'Ctrl+Enter is refused too');
    });

    testWidgets('is disabled while no model is selected in the Model Roster', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      state.deactivate(List.of(state.activeRoster));
      await tester.pumpAndSettle();
      expect(consultButton(tester).onPressed, isNull);
      expect(consultTooltip(tester), 'Select at least one model in the Model Roster to consult.');
      expect(composerHint(tester), 'Select at least one model in the Model Roster to consult.');
    });

    testWidgets('with no healthy model at all, the hint says none is available', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      for (final m in state.roster) {
        m.health = HealthStatus.unreachable;
      }
      state.selectSection(state.section); // rebuild
      await tester.pumpAndSettle();
      expect(state.distillationModel, isNull);
      const none = 'No healthy models are available to consult or distill. Check the Model Library.';
      expect(composerHint(tester), none);
      expect(consultTooltip(tester), none);
      expect(consultButton(tester).onPressed, isNull);
    });

    testWidgets('once Consult can be used, the hint says who the prompt goes to', (tester) async {
      await pumpApp(tester);
      expect(composerHint(tester), startsWith('Consult with your Active Roster'));
    });

    testWidgets('is enabled with a healthy selected model, which can also distill', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      expect(state.consultRoster.any((m) => m.health == HealthStatus.healthy), isTrue);
      expect(state.distillationModel, isNotNull);
      expect(state.consultBlocker, isNull);
      await tester.enterText(find.byKey(const Key('composer')), 'Is everyone there?');
      await tester.pump();
      expect(consultButton(tester).onPressed, isNotNull);
    });

    testWidgets('stays disabled until the prompt has ${AppState.minPromptLength} characters', (tester) async {
      await pumpApp(tester);
      final composer = find.byKey(const Key('composer'));
      expect(consultButton(tester).onPressed, isNull);
      expect(consultTooltip(tester), 'Type at least 3 characters.');
      await tester.enterText(composer, '  Hi  ');
      await tester.pump();
      expect(consultButton(tester).onPressed, isNull, reason: 'spaces at either end do not count');
      await tester.enterText(composer, 'Hi?');
      await tester.pump();
      expect(consultButton(tester).onPressed, isNotNull);
      expect(consultTooltip(tester), contains('Send to the Active Roster'));
      await tester.enterText(composer, 'Hi');
      await tester.pump();
      expect(consultButton(tester).onPressed, isNull, reason: 'deleting back below it disables Consult again');
      expect(stateOf(tester).validatePrompt('Hi'), 'Type at least 3 characters.', reason: 'Ctrl+Enter too');
    });
  });

  group('Active Roster chips', () {
    testWidgets('an unreachable model cannot be added, and a dialog says why', (tester) async {
      await pumpApp(tester);
      final chip = find.ancestor(of: find.text('GPT'), matching: find.byType(FilterChip));
      await tester.ensureVisible(chip); // GPT is past the edge of the scrolling row
      await tester.pumpAndSettle();
      await tester.tap(chip); // remove
      await tester.pumpAndSettle();
      expect(stateOf(tester).modelById('openai-gpt')!.active, isFalse);
      await tester.tap(chip); // try to add back
      await tester.pumpAndSettle();
      expect(
        find.text('The GPT model is unreachable and cannot be added to the Active Roster at this time.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();
      expect(stateOf(tester).modelById('openai-gpt')!.active, isFalse);
    });

    testWidgets('an unreachable model has an error badge; reachable ones do not', (tester) async {
      await pumpApp(tester);
      expect(find.byKey(const ValueKey('unreachable-badge-openai-gpt')), findsOneWidget);
      expect(tester.widget<Icon>(find.byKey(const ValueKey('unreachable-badge-openai-gpt'))).icon, Icons.square);
      expect(find.byKey(const ValueKey('unreachable-badge-claude')), findsNothing);
      expect(find.textContaining('Consult with your Active Roster (3 of 4 reachable)'), findsOneWidget);
    });
  });

  testWidgets('the status bar counts unreachable models and opens the Model Library', (tester) async {
    await pumpApp(tester);
    expect(find.text('1 model unreachable'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unreachable-status')));
    await tester.pumpAndSettle();
    // The item's details dialog lists the unreachable model, and opens the Model Library.
    expect(find.byKey(const ValueKey('status-item-unreachable')), findsOneWidget);
    expect(find.byKey(const ValueKey('unreachable-openai-gpt')), findsOneWidget);
    await tester.tap(find.byKey(const Key('unreachable-open-library')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-item-unreachable')), findsNothing);
    expect(find.text('MODEL LIBRARY'), findsOneWidget);
    // Unreachable and offline entries say so instead of naming the provider.
    expect(find.text('Unreachable · just now'), findsNWidgets(2)); // GPT, Acme Shared LLM
    expect(find.text('Offline · just now'), findsOneWidget); // Llama 4 8B
    expect(find.text('OpenAI via LiteLLM'), findsNothing);

    // Status is monochrome: online a solid circle, unreachable a solid
    // square, offline an empty circle, none with a color of its own (D40).
    Finder tile(String name) => find.ancestor(of: find.text(name), matching: find.byType(ListTile)).first;
    Icon healthIcon(String name) => tester.widget<Icon>(
      find.descendant(of: tile(name), matching: find.byWidgetPredicate((w) => w is Icon && w.size == 18)),
    );
    expect(healthIcon('Claude').icon, Icons.circle);
    expect(healthIcon('Llama 4 8B').icon, Icons.circle_outlined);
    final square = find.descendant(of: tile('GPT'), matching: find.byKey(const ValueKey('health-unreachable')));
    expect(tester.widget<Icon>(square).icon, Icons.square);
    expect(tester.widget<Icon>(square).color, isNull);
    for (final name in ['Claude', 'Gemma 3 12B', 'Llama 4 8B']) {
      expect(healthIcon(name).color, isNull, reason: name);
    }
  });

  group('Model Roster (two levels)', () {
    test('the sample data covers every combination', () async {
      final state = await checkedState();
      (HealthStatus, bool, bool) of(String id) {
        final m = state.modelById(id)!;
        return (m.health, m.inRosterBar, m.active);
      }

      const online = HealthStatus.healthy, unreachable = HealthStatus.unreachable;
      expect(of('claude'), (online, true, true)); // online, in the bar, selected
      expect(of('gemini'), (online, true, false)); // online, in the bar, not selected
      expect(of('openai-gpt'), (unreachable, true, true)); // unreachable, selected
      expect(of('team-llm'), (unreachable, true, false)); // unreachable, not selected
      expect(of('gemma-12b'), (online, false, false)); // online, not in the bar
      expect(of('llama-8b'), (HealthStatus.offline, false, false)); // offline: cannot be checked
    });

    test('only a reachable model can be checked into the bar', () async {
      final state = await checkedState();
      expect(await state.addToBarIfReachable('gemma-12b'), isTrue);
      expect(state.modelById('gemma-12b')!.inRosterBar, isTrue);
      expect(state.modelById('gemma-12b')!.active, isFalse, reason: 'checked, but not selected in the bar');

      state.removeFromBar('openai-gpt');
      expect(await state.addToBarIfReachable('openai-gpt'), isFalse);
      expect(await state.addToBarIfReachable('llama-8b'), isFalse);
      expect(state.rosterBar.map((m) => m.id), isNot(contains('llama-8b')));
    });

    test('unchecking leaves the bar and the Active Roster', () async {
      final state = await checkedState();
      state.removeFromBar('claude');
      expect(state.modelById('claude')!.inRosterBar, isFalse);
      expect(state.modelById('claude')!.active, isFalse);
      expect(state.consultRoster.map((m) => m.id), isNot(contains('claude')));
    });

    test('a model that goes offline leaves the bar; an unreachable one stays', () async {
      final state = await checkedState();
      final llama = state.modelById('llama-8b')!
        ..inRosterBar = true
        ..active = true;
      await state.checkHealth(llama);
      expect((llama.inRosterBar, llama.active), (false, false));
      final gpt = state.modelById('openai-gpt')!;
      await state.checkHealth(gpt);
      expect((gpt.inRosterBar, gpt.active), (true, true));
    });

    testWidgets('the bar shows only models checked in the Model Library', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      Finder chip(String name) => find.ancestor(of: find.text(name), matching: find.byType(FilterChip));
      for (final m in state.roster) {
        expect(chip(m.name), m.inRosterBar ? findsOneWidget : findsNothing, reason: m.name);
      }
      expect(tester.widget<FilterChip>(chip('Gemini')).selected, isFalse);
      expect(find.byKey(const ValueKey('unreachable-badge-team-llm')), findsOneWidget);
    });

    testWidgets('checking in the panel: offline is disabled, unreachable is refused, reachable joins the bar', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(find.byKey(const Key('unreachable-status'))); // its details dialog
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('unreachable-open-library')));
      await tester.pumpAndSettle();
      Checkbox box(String id) => tester.widget<Checkbox>(find.byKey(ValueKey('roster-check-$id')));

      expect(box('llama-8b').onChanged, isNull);
      expect(box('llama-8b').value, isFalse);

      await tester.tap(find.byKey(const ValueKey('roster-check-openai-gpt'))); // uncheck
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('roster-check-openai-gpt'))); // check again
      await tester.pumpAndSettle();
      expect(
        find.text('The GPT model is unreachable and cannot be added to the Model Roster at this time.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();
      expect(box('openai-gpt').value, isFalse);

      await tester.tap(find.byKey(const ValueKey('roster-check-gemma-12b')));
      await tester.pumpAndSettle();
      expect(box('gemma-12b').value, isTrue);
      expect(stateOf(tester).rosterBar.map((m) => m.id), contains('gemma-12b'));
    });
  });
}

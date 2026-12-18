import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/connection_health.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show pumpApp;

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
      state.addModel('Mistral Large', LlmType.frontier, 'Mistral via LiteLLM');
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

      expect(await state.activateIfReachable('gemma-12b'), isTrue);
      expect(state.modelById('gemma-12b')!.active, isTrue);
      expect(state.modelById('gemma-12b')!.healthCheckedAt, isNotNull);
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

    test('an error response is never a Winner and makes no Preference Pair', () async {
      final state = await checkedState();
      state.newConversation();
      state.sendPrompt('Hello');
      final turn = state.selectedTurn!;
      while (state.isStreaming) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      turn.responses[1].status = ResponseStatus.error;
      state.toggleWinner(1);
      expect(turn.responses[1].winner, isFalse);
      state.toggleWinner(0);
      final pairs = state.pairs.where((p) => p.turnId == turn.id);
      expect(pairs, hasLength(turn.responses.length - 2));
      expect(pairs.map((p) => p.loserModelId), isNot(contains(turn.responses[1].modelId)));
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

    testWidgets('says consultation is not available when no model is reachable', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      state.deactivate(state.activeRoster.where((m) => m.id != 'openai-gpt').toList());
      await tester.pumpAndSettle();
      final turns = state.selectedConversation!.turns.length;
      await consult(tester);
      expect(find.text('No models are reachable. Consultation is not available.'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'OK'));
      await tester.pumpAndSettle();
      expect(state.selectedConversation!.turns, hasLength(turns));
      expect(state.modelById('openai-gpt')!.active, isTrue);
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
      expect(find.byKey(const ValueKey('unreachable-badge-claude')), findsNothing);
      expect(find.textContaining('Ask your Active Roster (4 of 5 reachable)'), findsOneWidget);
    });
  });

  testWidgets('the status bar counts unreachable models and opens the Model Roster', (tester) async {
    await pumpApp(tester);
    expect(find.text('1 model unreachable'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unreachable-status')));
    await tester.pumpAndSettle();
    expect(find.text('MODEL ROSTER'), findsOneWidget);
    // The roster entry says it is unreachable instead of naming the provider.
    expect(find.text('Unreachable · just now'), findsOneWidget);
    expect(find.text('OpenAI via LiteLLM'), findsNothing);

    // Status is monochrome: a shape per state and no color of its own.
    Icon healthIcon(String name) => tester.widget<Icon>(
      find.descendant(
        of: find.ancestor(of: find.text(name), matching: find.byType(ListTile)).first,
        matching: find.byWidgetPredicate((w) => w is Icon && w.size == 18),
      ),
    );
    expect(healthIcon('GPT').icon, Icons.error);
    expect(healthIcon('Claude').icon, Icons.check_circle_outline);
    for (final name in ['GPT', 'Claude', 'Gemma 3 12B']) {
      expect(healthIcon(name).color, isNull, reason: name);
    }
  });
}

// The arrow keys in Panel 2's Consultations list, as in VS Code's tree
// views: Up and Down move the keyboard focus through the rows shown (a turn
// opens in Panel 3; a consultation leaves Panel 3 as it is, and Down onto an
// expanded one goes on to its first turn), Left
// collapses the focused row's consultation, Right expands it, and Enter or
// Space opens the focused row.

import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  /// The first consultation in Active, which has at least two turns.
  Future<(AppState, Conversation)> setUp(WidgetTester tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    state.showCollaborationTab(CollaborationTab.active);
    await tester.pumpAndSettle();
    final c = state.consultationsIn(CollaborationTab.active).first;
    while (c.turns.length < 2) {
      c.turns.add(
        Turn(
          id: 'extra${c.turns.length}',
          prompt: 'Extra ${c.turns.length}',
          createdAt: DateTime(2026, 12, 30),
          responses: [],
        ),
      );
    }
    state.selectTurn(c.id, c.turns.first.id);
    await tester.pumpAndSettle();
    return (state, c);
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Finder turnRow(Turn t) => find.widgetWithText(ListTile, t.prompt);

  testWidgets('Down and Up move the focus; a turn opens in Panel 3, a consultation leaves it as it is', (tester) async {
    final (state, c) = await setUp(tester);
    // A click on a row puts the keyboard focus there.
    await tester.tap(turnRow(c.turns.first));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.selectedTurnId, c.turns[1].id);

    // Up: the first turn opens; Up again: the consultation's row, and Panel 3
    // keeps the first turn; at the first row it stays.
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(state.selectedTurnId, c.turns.first.id);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(state.selectedTurnId, c.turns.first.id);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.selectedTurnId, c.turns.first.id);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.selectedTurnId, c.turns[1].id);

    // Enter on the consultation's row opens it at its last turn.
    state.selectTurn(c.id, c.turns.first.id);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.arrowUp);
    await press(tester, LogicalKeyboardKey.enter);
    expect(state.selectedTurnId, c.turns.last.id);
  });

  testWidgets('Left collapses the focused row\'s consultation and Right expands it', (tester) async {
    final (_, c) = await setUp(tester);
    await tester.tap(turnRow(c.turns.first));
    await tester.pumpAndSettle();
    expect(turnRow(c.turns.first), findsOneWidget);

    // From a turn row, Left collapses its consultation and focuses its row.
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(turnRow(c.turns.first), findsNothing);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(turnRow(c.turns.first), findsOneWidget);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(turnRow(c.turns.first), findsNothing);
  });

  testWidgets('Down onto an expanded consultation goes on to its first turn; Up reaches its row', (tester) async {
    final (state, c) = await setUp(tester);
    final next = state.consultationsIn(CollaborationTab.active)[1];
    if (next.turns.isEmpty) {
      next.turns.add(Turn(id: 'next0', prompt: 'Next question', createdAt: DateTime(2026, 12, 30), responses: []));
    }
    await tester.pumpAndSettle();
    await tester.tap(turnRow(c.turns.last));
    await tester.pumpAndSettle();

    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.selectedConversationId, next.id);
    expect(state.selectedTurnId, next.turns.first.id);
    // Up: the consultation's row, and Panel 3 keeps the turn; Left collapses it.
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(state.selectedTurnId, next.turns.first.id);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(turnRow(next.turns.first), findsNothing);
  });

  testWidgets('Focus Panel 2 lands on the list, so the arrow keys work at once', (tester) async {
    final (state, c) = await setUp(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    // The focus starts on the selected turn.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.selectedTurnId, c.turns[1].id);
  });

  testWidgets(
    'in the Distillation Configuration, Down and Up move through C1–C9 and Assembled prompt, and Panel 3 follows',
    (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.openDistillationConfiguration(section: DistillationSection.profile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('distillation-row-profile')));
      await tester.pumpAndSettle();

      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(state.distillationSection, DistillationSection.persona);
      expect(find.byKey(const ValueKey('distillation-editor-persona')), findsOneWidget);
      // Up at C1 stays.
      await press(tester, LogicalKeyboardKey.arrowUp);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(state.distillationSection, DistillationSection.profile);
      expect(state.assembledPromptOpen, isFalse);

      // Down past C9 opens the assembled prompt, and stays there.
      for (var i = 0; i < DistillationSection.values.length + 1; i++) {
        await press(tester, LogicalKeyboardKey.arrowDown);
      }
      expect(state.assembledPromptOpen, isTrue);
      expect(find.byKey(const Key('distillation-system-message')), findsOneWidget);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect((state.assembledPromptOpen, state.distillationSection), (false, DistillationSection.runtime));
    },
  );

  testWidgets('opening the Distillation Configuration from the keyboard puts the focus on its rows', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.view, AppView.distillation);
    final from = state.distillationSection.index;
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(state.distillationSection.index, from + 1);
  });
}

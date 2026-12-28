import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) => tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
  );

  bool blindModeSwitch(WidgetTester tester) =>
      tester.widget<SwitchListTile>(find.byKey(const Key('blind-mode-default'))).value;

  testWidgets('open Settings shows a change saved elsewhere, such as on another device', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await openSettings(tester);
    await scrollTo(tester, find.byKey(const Key('blind-mode-default')));
    expect(blindModeSwitch(tester), isFalse);

    // As when another device's change arrives through Firestore (D75).
    await state.saveConfig(state.config.copy()..blindModeDefault = true);
    await tester.pump();
    expect(blindModeSwitch(tester), isTrue);
  });

  testWidgets('a field being edited keeps the edit, and Save keeps changes made elsewhere', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await openSettings(tester);
    final budget = find.byKey(const Key('cloud-budget'));
    await scrollTo(tester, budget);
    await tester.enterText(budget, '20');
    await tester.pump();

    await state.saveConfig(
      state.config.copy()
        ..cloudBudget = 99
        ..blindModeDefault = true
        ..skipTrashOnDelete = true,
    );
    await tester.pump();
    expect(find.widgetWithText(TextField, '20'), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(state.config.cloudBudget, 20);
    expect(state.config.blindModeDefault, isTrue);
    expect(state.config.skipTrashOnDelete, isTrue);
  });
}

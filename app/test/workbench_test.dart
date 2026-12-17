import 'package:alembra/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1600, 1000)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AlembraApp(services: fastServices()));
  await tester.pumpAndSettle();
}

Future<void> openView(WidgetTester tester, String tooltipPrefix) async {
  await tester.tap(find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith(tooltipPrefix)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('workbench shows all four panels', (tester) async {
    await pumpApp(tester);
    expect(find.text('PROMPT HISTORY'), findsOneWidget);
    expect(find.text('Active Roster'), findsOneWidget);
    expect(find.byKey(const Key('composer')), findsOneWidget);
    expect(find.textContaining('Gateway:'), findsOneWidget);
  });

  testWidgets('every Panel 1 view renders', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Roster');
    expect(find.text('MODEL ROSTER'), findsOneWidget);
    expect(find.text('BYOM Governance'), findsOneWidget);
    await openView(tester, 'Dataset');
    expect(find.text('TRAINING DATA REVIEW'), findsOneWidget);
    await openView(tester, 'Training');
    expect(find.text('OVERNIGHT DISTILLATION'), findsOneWidget);
    await openView(tester, 'Long-Term Memory');
    expect(find.text('BASE MODEL RE-HYDRATION'.toLowerCase()), findsNothing);
    expect(find.text('Base Model Re-Hydration'), findsOneWidget);
  });

  testWidgets('consulting the roster streams responses into tabs', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('New conversation'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer')), 'How do I test this?');
    await tester.tap(find.byKey(const Key('send')));
    await tester.pump();
    expect(find.text('Waiting for first token…'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Waiting for first token…'), findsNothing);
    expect(find.textContaining('Mark Winner'), findsOneWidget);

    await tester.tap(find.textContaining('Mark Winner'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Winner'), findsOneWidget);
  });

  testWidgets('Split-Grid View shows every response at once', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Split-Grid View'));
    await tester.pumpAndSettle();
    final turnResponses = 2; // the preselected mock turn has 3 responses, 1 already a Winner
    expect(find.widgetWithText(OutlinedButton, 'Winner'), findsNWidgets(turnResponses));
  });

  testWidgets('Settings modal switches to AlembraTeam and Panel 1 updates', (tester) async {
    await pumpApp(tester);
    expect(find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('Training')), findsOneWidget);
    await openView(tester, 'Settings');
    expect(find.text('SETTINGS'), findsOneWidget);
    await tester.tap(find.text('AlembraTeam').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('Training')), findsNothing);
    expect(find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('Account')), findsOneWidget);
  });

  testWidgets('command palette opens with Ctrl+Shift+P and runs a command', (tester) async {
    await pumpApp(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('Type a command'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'Model Roster');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('MODEL ROSTER'), findsOneWidget);
  });

  testWidgets('narrow windows show Panel 2 as an overlay', (tester) async {
    await pumpApp(tester, size: const Size(700, 900));
    expect(find.text('PROMPT HISTORY'), findsOneWidget);
    await tester.tapAt(const Offset(650, 450));
    await tester.pumpAndSettle();
    expect(find.text('PROMPT HISTORY'), findsNothing);
  });
}

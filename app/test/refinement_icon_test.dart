import 'package:alembra/ui/widgets/refinement_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  testWidgets('the Refinement tab is stateless: the same amber drop, saved or not', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    Finder inRail(String key) =>
        find.descendant(of: find.byKey(const ValueKey('section-refinement')), matching: find.byKey(ValueKey(key)));

    // The sample's first turn has a saved Refinement, its second none.
    for (final turn in ['t1', 't2']) {
      state.selectTurn('c1', turn);
      await tester.pumpAndSettle();
      expect(inRail('refinement-icon-saved'), findsOneWidget, reason: turn);
    }
  });

  testWidgets('Panel 2 marks refined turns with the filled drop', (tester) async {
    await pumpApp(tester);
    // Two of the sample's turns have a Refinement, each marked in the tree.
    final marks = find.descendant(
      of: find.byWidgetPredicate((w) => w is Tooltip && w.message == 'Refinement saved'),
      matching: find.byType(RefinementIcon),
    );
    expect(marks, findsNWidgets(2));
  });
}

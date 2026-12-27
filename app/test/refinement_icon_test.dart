import 'package:alembra/ui/widgets/refinement_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  testWidgets('the Refinement tab shows the drop: an outline until a Refinement is saved, then filled', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    Finder inRail(String key) =>
        find.descendant(of: find.byKey(const ValueKey('section-refinement')), matching: find.byKey(ValueKey(key)));

    // The sample's first turn has a saved Refinement.
    state.selectTurn('c1', 't1');
    await tester.pumpAndSettle();
    expect(inRail('refinement-icon-saved'), findsOneWidget);

    // Its second turn has none.
    state.selectTurn('c1', 't2');
    await tester.pumpAndSettle();
    expect(inRail('refinement-icon'), findsOneWidget);
    expect(inRail('refinement-icon-saved'), findsNothing);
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

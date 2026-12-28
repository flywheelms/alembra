import 'package:alembra/ui/widgets/consultation_import_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show pumpApp;

void main() {
  Future<void> open(WidgetTester tester, String button) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(Key(button)));
    await tester.pumpAndSettle();
  }

  testWidgets('Import in the Panel 2 header explains the planned feature', (tester) async {
    await open(tester, 'import-consultation');
    expect(find.byKey(const Key('import-dialog')), findsOneWidget);
    expect(find.byKey(const Key('not-yet-implemented')), findsOneWidget);
    expect(find.textContaining('Not yet implemented'), findsOneWidget);
    expect(find.text('Q46'), findsOneWidget);
    expect(find.text('When you would use it'), findsOneWidget);
    expect(find.text('It is yours now'), findsOneWidget);

    await tester.tap(find.byKey(const Key('planned-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-dialog')), findsNothing);
  });

  testWidgets('Share in the Panel 3 header explains the planned feature', (tester) async {
    await open(tester, 'share-consultation');
    expect(find.byKey(const Key('share-dialog')), findsOneWidget);
    expect(find.textContaining('Not yet implemented'), findsOneWidget);
    expect(find.text('What travels with it'), findsOneWidget);
    expect(find.text('What the recipient can do'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share-dialog')), findsNothing);
  });

  testWidgets('the use cases are written out, with bold lead-ins', (tester) async {
    await open(tester, 'share-consultation');
    final texts = tester.widgetList<RichText>(find.byType(RichText)).map((t) => t.text.toPlainText()).join('\n');
    expect(texts, contains('Share knowledge you have distilled.'));
    expect(texts, contains('Pass the ball on a hard problem.'));
    expect(texts, contains('Ask for a second opinion.'));
    expect(texts, isNot(contains('**')));
  });
  testWidgets('Import uses the custom consultation import icon, and Share the three-node share icon', (tester) async {
    await pumpApp(tester);
    expect(
      find.descendant(of: find.byKey(const Key('import-consultation')), matching: find.byType(ConsultationImportIcon)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('share-consultation')), matching: find.byIcon(Icons.share_outlined)),
      findsOneWidget,
    );
  });
}

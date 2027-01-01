import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show openView, pumpApp;

/// The core workflow's help dialogs (Discoverability review, F.3): each ?
/// opens its dialog, which Close dismisses.
void main() {
  Future<void> openAndClose(WidgetTester tester, String key, String title) async {
    final button = find.byKey(Key(key));
    expect(button, findsOneWidget, reason: key);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.byKey(Key('$key-close')));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
  }

  testWidgets('the Consultation header, the Distillation tab and the Refinement tab each have help', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await openAndClose(tester, 'consultation-help', 'How a consultation works');
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'distillation-tab-help', 'How the Distillation works');
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'refinement-help', 'How the Refinement works');
  });

  testWidgets('the Model Library and the Distillation Configuration have help in their headers', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await openView(tester, 'Model Library');
    await openAndClose(tester, 'model-library-help', 'How the Model Library works');
    await openView(tester, 'Distillation Configuration');
    await openAndClose(tester, 'distillation-configuration-help', 'How the Distillation Configuration works');
  });

  testWidgets('Blind Mode has help in Settings', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('blind-mode-help')),
      200,
      scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
    );
    await openAndClose(tester, 'blind-mode-help', 'How Blind Mode works');
  });
}

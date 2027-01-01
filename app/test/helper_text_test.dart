import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

/// Helper text on settings and fields that had none (Discoverability review, F.2).
void main() {
  testWidgets('the Blind Mode default in Settings says what it does', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('blind-mode-default')),
      200,
      scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
    );
    final tile = tester.widget<SwitchListTile>(find.byKey(const Key('blind-mode-default')));
    expect((tile.subtitle! as Text).data, contains('Model names stay hidden until you reveal them'));
  });

  testWidgets("a Memory Source's switch says whether it is included, in its tooltip", (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    state.setView(AppView.memory);
    await tester.pumpAndSettle();
    final source = state.memorySources.first;
    Tooltip tip() => tester.widget<Tooltip>(
      find.ancestor(of: find.byKey(Key('memory-source-switch-${source.id}')), matching: find.byType(Tooltip)).first,
    );
    expect(tip().message, startsWith(source.enabled ? 'Included' : 'Left out'));
    await tester.tap(find.byKey(Key('memory-source-switch-${source.id}')));
    await tester.pumpAndSettle();
    expect(tip().message, startsWith(source.enabled ? 'Included' : 'Left out'));
  });
}

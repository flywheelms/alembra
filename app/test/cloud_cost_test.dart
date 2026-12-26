import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/ui/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

/// The text of the status bar's cloud cost item.
Text _barText(WidgetTester tester) =>
    tester.widget<Text>(find.descendant(of: find.byKey(const Key('cloud-cost-status')), matching: find.byType(Text)));

void main() {
  test('the sample cost is the month so far at a steady pace', () async {
    final start = await MockCloudCostService(now: () => DateTime(2026, 12, 1)).monthToDate();
    final half = await const MockCloudCostService(now: testNow).monthToDate();
    final later = await MockCloudCostService(now: () => DateTime(2026, 12, 31)).monthToDate();
    expect(start!.monthToDate, 0);
    expect(half!.monthToDate, 30.48);
    expect(later!.monthToDate, greaterThan(half.monthToDate));
  });

  test('the cloud budget is saved with the settings, and is optional', () {
    expect(appConfigFromDoc(appConfigToDoc(AppConfig(cloudBudget: 80))).cloudBudget, 80);
    final doc = appConfigToDoc(AppConfig())..remove('cloudBudget');
    expect(appConfigFromDoc(doc).cloudBudget, isNull);
    // A whole number read back from storage is still a budget.
    expect(appConfigFromDoc({...appConfigToDoc(AppConfig()), 'cloudBudget': 50}).cloudBudget, 50.0);
  });

  test('a cost exceeds a budget only when it is more than the budget', () {
    final cost = CloudCost(monthToDate: 80, asOf: testNow());
    expect(cost.exceeds(null), isFalse);
    expect(cost.exceeds(80), isFalse);
    expect(cost.exceeds(79.99), isTrue);
    expect(formatDollars(30.5), r'$30.50');
  });

  testWidgets('the status bar shows the month so far, and turns red over the budget', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    // The sample Model Inventory has a Personal Knowledge Cloud model.
    expect(state.hasPersonalKnowledgeCloud, isTrue);
    expect(find.text(r'Cloud $30.48 this month'), findsOneWidget);
    expect(_barText(tester).style?.color, isNot(AlembraColors.overBudget));

    await state.saveConfig(state.config.copy()..cloudBudget = 80);
    await tester.pump();
    expect(find.text(r'Cloud $30.48 / $80.00'), findsOneWidget);
    expect(state.overCloudBudget, isFalse);

    await state.saveConfig(state.config.copy()..cloudBudget = 25);
    await tester.pump();
    expect(state.overCloudBudget, isTrue);
    expect(_barText(tester).style?.color, AlembraColors.overBudget);

    // Its details show by how much, in red.
    await tester.ensureVisible(find.byKey(const Key('cloud-cost-status')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cloud-cost-status')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-item-cloud-cost')), findsOneWidget);
    expect(find.text(r'$5.48 (122% of budget)'), findsOneWidget);
    final month = tester.widget<SelectableText>(
      find.descendant(of: find.byKey(const Key('cloud-cost-month')), matching: find.byType(SelectableText)),
    );
    expect(month.style?.color, AlembraColors.overBudget);
  });

  testWidgets('the cost is hidden without a Personal Knowledge Cloud', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    for (final m in state.roster.where((m) => m.llmType == LlmType.personalKnowledgeCloud).toList()) {
      state.roster.remove(m);
    }
    await state.refreshCloudCost();
    await tester.pump();
    expect(state.cloudCost, isNull);
    expect(find.byKey(const Key('cloud-cost-status')), findsNothing);
  });

  testWidgets('the cloud budget is set in Settings, against this month so far', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('cloud-budget'));
    await tester.scrollUntilVisible(
      field,
      200,
      scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
    );
    await tester.enterText(field, 'lots');
    await tester.pump();
    expect(find.text('Enter an amount in dollars, such as 80'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('settings-save'))).onPressed, isNull);

    await tester.enterText(field, '20');
    await tester.pump();
    final summary = tester.widget<Text>(find.byKey(const Key('cloud-cost-in-settings')));
    expect(summary.textSpan!.toPlainText(), r'This month so far: $30.48 of $20.00, over budget');

    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(state.config.cloudBudget, 20);
    expect(state.overCloudBudget, isTrue);

    // Emptied, there is no budget.
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      field,
      200,
      scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
    );
    await tester.enterText(field, '');
    await tester.pump();
    await tester.tap(find.byKey(const Key('settings-save')));
    await tester.pumpAndSettle();
    expect(state.config.cloudBudget, isNull);
  });

  testWidgets('Offline Lock keeps the last cost without asking again', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    final before = state.cloudCost;
    state.toggleOfflineLock();
    state.cloudCost = null;
    await state.refreshCloudCost();
    expect(state.cloudCost, isNull);
    state
      ..toggleOfflineLock()
      ..cloudCost = before;
  });
}

import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/ui/activity_bar.dart';
import 'package:alembra/ui/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show pumpApp;

void main() {
  test('each LLM_type has the Roster Palette colors of docs/BrandGuidelines.md', () {
    expect(LlmType.values.map((t) => t.label), [
      'Frontier Models',
      'Personal Knowledge Cloud',
      'On Device Knowledge Cloud',
      'Shared Knowledge Cloud',
    ]);

    expect(LlmType.frontierSaas.fillColor, const Color(0xFFDE3F4C));
    expect(LlmType.personalKnowledgeCloud.fillColor, const Color(0xFF7C3AED));
    expect(LlmType.onDevice.fillColor, const Color(0xFF1FCB95));
    expect(LlmType.sharedKnowledgeCloud.fillColor, const Color(0xFF2F62F0));

    expect(LlmType.frontierSaas.outlineColor, const Color(0xFFDE3F4C));
    expect(LlmType.personalKnowledgeCloud.outlineColor, const Color(0xFF9B6BFF));
    expect(LlmType.onDevice.outlineColor, const Color(0xFF1FCB95));
    expect(LlmType.sharedKnowledgeCloud.outlineColor, const Color(0xFF4B7BF5));

    // Ink on Local Emerald for contrast; white on the other fills.
    expect(LlmType.onDevice.selectedForegroundColor, AlembraColors.ink);
    for (final t in [LlmType.frontierSaas, LlmType.personalKnowledgeCloud, LlmType.sharedKnowledgeCloud]) {
      expect(t.selectedForegroundColor, AlembraColors.paper);
    }

    // Memory Amber stays reserved for saved Refinements, retained memory, and primary actions.
    expect(LlmType.values.map((t) => t.fillColor), isNot(contains(AlembraColors.memory)));
  });

  test('the sample roster has every LLM_type', () {
    final types = {for (final m in mockRoster()) m.id: m.llmType};
    expect(types['qwen-coder'], LlmType.onDevice);
    expect(types['gemma-12b'], LlmType.onDevice);
    expect(types['alembra-personal'], LlmType.personalKnowledgeCloud);
    expect(types['claude'], LlmType.frontierSaas);
    expect(types['team-llm'], LlmType.sharedKnowledgeCloud);
  });

  chipStyleTests();

  testWidgets('Model Inventory section headers are drawn in their LLM_type color', (tester) async {
    await pumpApp(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(ActivityBar),
        matching: find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('Model Inventory')),
      ),
    );
    await tester.pumpAndSettle();
    for (final type in LlmType.values) {
      final ruleFinder = find.byKey(ValueKey('roster-header-rule-${type.name}'));
      final rule = tester.widget<DecoratedBox>(ruleFinder);
      expect((rule.decoration as BoxDecoration).color, type.outlineColor);
      final header = find.ancestor(of: ruleFinder, matching: find.byType(Column)).first;
      final label = tester.widget<Text>(find.descendant(of: header, matching: find.text(type.label)));
      expect(label.style!.color, AlembraColors.offWhite);
      expect(label.style!.fontWeight, FontWeight.w700);
    }
    // Health dots line up under the section header's label.
    final claude = find.ancestor(of: find.text('Claude'), matching: find.byType(ListTile)).first;
    final dot = find.descendant(of: claude, matching: find.byIcon(Icons.circle));
    final frontier = find.descendant(
      of: find
          .ancestor(of: find.byKey(const ValueKey('roster-header-rule-frontierSaas')), matching: find.byType(Column))
          .first,
      matching: find.text('Frontier Models'),
    );
    expect(tester.getTopLeft(dot).dx, moreOrLessEquals(tester.getTopLeft(frontier).dx, epsilon: 1));

    // The Roster column: one label, centered over the checkboxes, and the
    // section rules stop before it.
    final rosterLabel = find.byKey(const Key('roster-column-label'));
    expect(rosterLabel, findsOneWidget);
    expect(tester.widget<Text>(rosterLabel).data, 'Roster');
    for (final id in ['claude', 'gemma-12b', 'llama-8b', 'team-llm']) {
      expect(
        tester.getCenter(find.byKey(ValueKey('roster-check-$id'))).dx,
        moreOrLessEquals(tester.getCenter(rosterLabel).dx, epsilon: 1),
        reason: id,
      );
    }
    for (final type in LlmType.values) {
      expect(
        tester.getTopRight(find.byKey(ValueKey('roster-header-rule-${type.name}'))).dx,
        lessThan(tester.getTopLeft(rosterLabel).dx),
        reason: type.name,
      );
    }
  });
}

FilterChip _chip(WidgetTester tester, String name) =>
    tester.widget<FilterChip>(find.ancestor(of: find.text(name), matching: find.byType(FilterChip)));

void chipStyleTests() {
  testWidgets('Active Roster chips: solid fill when selected, 1.5 px outline when not', (tester) async {
    await pumpApp(tester);

    // Selected Frontier: solid Frontier Coral with white text and icon.
    final claude = _chip(tester, 'Claude');
    expect(claude.selected, isTrue);
    expect(claude.selectedColor, AlembraColors.frontier);
    expect(claude.labelStyle!.color, AlembraColors.paper);
    expect((claude.avatar! as Icon).icon, Icons.cloud_outlined);

    // Selected On Device Knowledge Cloud: Ink foreground on Local Emerald.
    final qwen = _chip(tester, 'Qwen3 Coder 30B');
    expect(qwen.selectedColor, AlembraColors.local);
    expect(qwen.labelStyle!.color, AlembraColors.ink);

    // Unselected Shared Knowledge Cloud: Team Cobalt outline tint, off-white label.
    final team = _chip(tester, 'Acme Shared LLM 2026.12');
    expect(team.selected, isFalse);
    expect(team.side, const BorderSide(color: AlembraColors.teamOutline, width: 1.5));
    expect(team.labelStyle!.color, AlembraColors.offWhite);
    expect((team.avatar! as Icon).color, AlembraColors.teamOutline);

    // Personal Knowledge Cloud starts selected in Personal Violet; toggling it off shows the outline tint.
    expect(_chip(tester, 'Alembra Personal v7').selectedColor, AlembraColors.personal);
    expect(_chip(tester, 'Alembra Personal v7').selected, isTrue);
    await tester.tap(find.byWidget(_chip(tester, 'Alembra Personal v7')));
    await tester.pumpAndSettle();
    final personal = _chip(tester, 'Alembra Personal v7');
    expect(personal.selected, isFalse);
    expect(personal.side!.color, AlembraColors.personalOutline);
  });
}

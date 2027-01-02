import 'package:alembra/app.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/state/edit_history.dart';
import 'package:alembra/ui/activity_bar.dart';
import 'package:alembra/ui/brand.dart';
import 'package:alembra/ui/keyboard_shortcuts.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/settings_dialog.dart';
import 'package:alembra/ui/views/consultation_view.dart';
import 'package:alembra/ui/widgets/markdown_highlight.dart';
import 'package:alembra/ui/widgets/markdown_view.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/openrouter_catalog.dart';
import 'package:alembra/data/repositories.dart';

import 'test_helpers.dart';
import 'package:alembra/domain/consultation.dart';

Future<void> pumpApp(WidgetTester tester, {Size size = const Size(1600, 1000), OpenRouterCatalog? openRouter}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AlembraApp(services: openRouter == null ? fastServices() : fastServices(openRouter: openRouter)),
  );
  await tester.pumpAndSettle();
}

AppState appStateOf(WidgetTester tester) => AppScope.of(tester.element(find.byType(Workbench)));

Future<void> openView(WidgetTester tester, String tooltipPrefix) async {
  await tester.tap(
    find.descendant(
      of: find.byType(ActivityBar),
      matching: find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith(tooltipPrefix)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('workbench shows all four panels', (tester) async {
    await pumpApp(tester);
    expect(find.text('CONSULTATIONS'), findsOneWidget);
    expect(find.text('Model Roster'), findsOneWidget);
    // The Model Roster glyph sits to the left of the Model Roster label.
    final row = find.ancestor(of: find.text('Model Roster'), matching: find.byType(Row)).first;
    expect(find.descendant(of: row, matching: find.byIcon(Icons.hub_outlined)), findsOneWidget);
    expect(
      tester.getTopLeft(find.descendant(of: row, matching: find.byIcon(Icons.hub_outlined))).dx,
      lessThan(tester.getTopLeft(find.text('Model Roster')).dx),
    );
    expect(find.byKey(const Key('composer')), findsOneWidget);
    expect(find.textContaining('Gateway:'), findsOneWidget);
  });

  testWidgets('the glyph and Model Roster label above the composer open the Model Library, as in Panel 1', (
    tester,
  ) async {
    for (final target in [find.byIcon(Icons.hub_outlined), find.text('Model Roster')]) {
      await tester.pumpWidget(const SizedBox()); // Start each click from a fresh app.
      await pumpApp(tester);
      await tester.tap(find.descendant(of: find.byKey(const Key('active-roster-link')), matching: target));
      await tester.pumpAndSettle();
      expect(find.text('MODEL LIBRARY'), findsOneWidget);
    }
  });

  testWidgets('every Panel 1 view renders', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Model Library');
    expect(find.text('MODEL LIBRARY'), findsOneWidget);
    expect(find.text('BYOM Governance'), findsOneWidget);
    await openView(tester, 'Dataset');
    expect(find.byKey(const Key('dataset-tags')), findsOneWidget);
    await openView(tester, 'Training Pipelines');
    expect(find.text('TRAINING PIPELINES'), findsOneWidget);
    // Long-Term Memory is left out until its implementation begins.
    expect(
      find.descendant(of: find.byType(ActivityBar), matching: find.byIcon(Icons.psychology_outlined)),
      findsNothing,
    );
  });

  testWidgets('the active view\'s glyph in Panel 1 is highlighted in Memory Amber', (tester) async {
    await pumpApp(tester);
    Color? glyphColor(IconData icon) =>
        tester.widget<Icon>(find.descendant(of: find.byType(ActivityBar), matching: find.byIcon(icon))).color;
    expect(glyphColor(Icons.forum_outlined), AlembraColors.memory);
    expect(glyphColor(Icons.hub_outlined), isNot(AlembraColors.memory));
    await openView(tester, 'Model Library');
    expect(glyphColor(Icons.hub_outlined), AlembraColors.memory);
    expect(glyphColor(Icons.forum_outlined), isNot(AlembraColors.memory));
  });

  testWidgets('Panel 3\'s heading is its description, or "New consultation", with a pencil right after it', (
    tester,
  ) async {
    await pumpApp(tester);
    appStateOf(tester).newConversation();
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('consultation-title-field'));
    final placeholder = find.byKey(const Key('consultation-title-placeholder'));
    final pencil = find.byKey(const Key('consultation-title-pencil'));
    expect(field, findsNothing);
    expect(find.text('NEW CONSULTATION'), findsOneWidget);
    expect(find.byKey(const Key('edit-consultation-title')), findsNothing);
    // The pencil sits right after the text, as it does after a description.
    expect(tester.getTopLeft(pencil).dx - tester.getTopRight(placeholder).dx, lessThan(16));

    await tester.tap(pencil);
    await tester.pumpAndSettle();
    expect(field, findsOneWidget);
    expect(find.descendant(of: field, matching: find.text('New consultation')), findsOneWidget); // the hint
    await tester.enterText(field, 'Pricing research');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('PRICING RESEARCH'), findsOneWidget);
    expect(find.text('Pricing research'), findsOneWidget); // in Consultations

    // The pencil edits it; Escape leaves it as it was.
    await tester.tap(find.byKey(const Key('edit-consultation-title')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'Pricing research');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('PRICING RESEARCH'), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit-consultation-title')));
    await tester.pumpAndSettle();
    await tester.enterText(field, 'Pricing research, Q1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('PRICING RESEARCH, Q1'), findsOneWidget);
    expect(appStateOf(tester).selectedConversation!.title, 'Pricing research, Q1');
  });

  testWidgets('consulting the roster streams responses into tabs', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('New conversation (Ctrl+N)'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer')), 'How do I test this?');
    await tester.pump(); // Consult enables once the prompt is long enough
    await tester.tap(find.byKey(const Key('send')));
    // The sample GPT is active but unreachable: Consult asks before sending.
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pump();
    expect(find.text('Waiting for first token…'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.text('Waiting for first token…'), findsNothing);
    // Completed responses show the solid-circle status glyph, not a check mark.
    expect(find.byKey(const ValueKey('response-done')), findsWidgets);
    expect(find.byIcon(Icons.check_circle_outline), findsNothing);
    // No answer is marked best (D46).
    expect(find.textContaining('Winner'), findsNothing);
  });

  testWidgets('Split-Grid View shows every response at once', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip(r'Split-Grid View (Ctrl+\)'));
    await tester.pumpAndSettle();
    final turnResponses = appStateOf(tester).selectedTurn!.responses.length;
    expect(find.byKey(const ValueKey('grid-cell-0')), findsOneWidget);
    expect(find.byKey(ValueKey('grid-cell-${turnResponses - 1}')), findsOneWidget);
    expect(find.byKey(ValueKey('grid-cell-$turnResponses')), findsNothing);
  });

  testWidgets('vertical tabs on the right: Models, then Distillation, then Refinement (D38)', (tester) async {
    await pumpApp(tester);
    final models = tester.getTopLeft(find.byKey(const ValueKey('section-models')));
    final summary = tester.getTopLeft(find.byKey(const ValueKey('section-summary')));
    final refinement = tester.getTopLeft(find.byKey(const ValueKey('section-refinement')));
    expect(summary.dy, greaterThan(models.dy));
    expect(refinement.dy, greaterThan(summary.dy));
    expect(summary.dx, models.dx);
    // The rail sits to the right of the responses.
    expect(models.dx, greaterThan(tester.getTopLeft(find.byKey(const ValueKey('send'))).dx));

    // Models shows only the Model tabs.
    expect(find.byKey(const ValueKey('summary-body')), findsNothing);
    expect(find.byKey(const ValueKey('refinement-body')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('summary-body')), findsOneWidget);
    expect(find.byKey(const Key('distilled-response')), findsOneWidget);
    // The tab holds only the Distilled Response, never the audit (D95).
    expect(find.text('How this was distilled'), findsNothing);
    expect(
      tester.widget<MarkdownView>(find.byKey(const Key('distilled-response'))).data,
      isNot(contains('Audit of Each Response')),
    );
    expect(find.byKey(const ValueKey('response-done')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('summary-body')), findsNothing);
    expect(find.byKey(const ValueKey('response-done')), findsWidgets);
  });

  testWidgets('the vertical tabs scroll, rather than overflow, in a short window', (tester) async {
    await pumpApp(tester, size: const Size(1280, 720));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('refinement-body')), findsOneWidget);
  });

  group('Panel 2: Active, Pinned and Archived', () {
    Finder inPanel2(Finder f) => find.descendant(of: find.byType(ConversationTree), matching: f);

    testWidgets('three vertical tabs, and no turn count on a consultation', (tester) async {
      await pumpApp(tester);
      final active = tester.getTopLeft(find.byKey(const ValueKey('collaboration-tab-active')));
      final pinned = tester.getTopLeft(find.byKey(const ValueKey('collaboration-tab-pinned')));
      final archived = tester.getTopLeft(find.byKey(const ValueKey('collaboration-tab-archived')));
      expect(pinned.dy, greaterThan(active.dy));
      expect(archived.dy, greaterThan(pinned.dy));
      expect(pinned.dx, active.dx);
      final c = appStateOf(tester).conversations.first;
      final row = find.byKey(ValueKey('consultation-row-${c.id}'));
      expect(find.descendant(of: row, matching: find.text('${c.turns.length}')), findsNothing);
      // Active shows pin, then delete, then archive.
      final pin = tester.getCenter(find.byKey(ValueKey('pin-${c.id}')));
      final delete = tester.getCenter(find.byKey(ValueKey('delete-${c.id}')));
      final archive = tester.getCenter(find.byKey(ValueKey('archive-${c.id}')));
      expect(delete.dx, greaterThan(pin.dx));
      expect(archive.dx, greaterThan(delete.dx));
    });

    testWidgets('counts are singular for one: one response, one model', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final keep = state.consultRoster.firstWhere((m) => m.health != HealthStatus.unreachable);
      for (final m in List.of(state.consultRoster)) {
        if (m.id != keep.id) state.toggleActive(m.id);
      }
      await tester.pumpAndSettle();
      expect(state.consultRoster.map((m) => m.id), [keep.id]);
      expect(find.textContaining('Consult with your Active Roster (1 model)…'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('composer')), 'One question');
      await tester.pump(); // Consult enables once the prompt is long enough
      await tester.tap(find.byTooltip('Send to the Active Roster (Ctrl+Enter)'));
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'^1 response · ')), findsOneWidget);
    });

    testWidgets('Blind Mode belongs to each consultation, and new ones start from the default', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.newConversation();
      final first = state.selectedConversation!;
      expect(state.blindMode, isFalse);
      state.toggleBlindMode();
      expect(first.blindMode, isTrue);

      state.newConversation();
      final second = state.selectedConversation!;
      expect(state.blindMode, isFalse, reason: 'turning it on in one reveals nothing in another');
      state.selectConversation(first.id);
      expect(state.blindMode, isTrue);

      await state.saveConfig(state.config.copy()..blindModeDefault = true);
      state.newConversation();
      expect(state.blindMode, isTrue, reason: 'On for every new consultation');
      expect(second.blindMode, isFalse, reason: 'the default changes no consultation already made');
      await tester.pumpAndSettle();
    });

    testWidgets('a consultation with no turns cannot be pinned or archived', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.newConversation();
      await tester.pumpAndSettle();
      final c = state.selectedConversation!;
      expect(c.turns, isEmpty);
      expect(find.byKey(ValueKey('consultation-row-${c.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('pin-${c.id}')), findsNothing);
      expect(find.byKey(ValueKey('archive-${c.id}')), findsNothing);
      // It can be deleted: there is nothing to keep.
      expect(find.byKey(ValueKey('delete-${c.id}')), findsOneWidget);
      // Nor through the state, from a shortcut or the command palette later.
      state.togglePin(c.id);
      state.archiveConsultation(c.id);
      expect(c.pinnedOrder, isNull);
      expect(c.isArchived, isFalse);
    });

    testWidgets('an empty Active list names the key for a new consultation', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      for (final c in state.consultationsIn(CollaborationTab.active).toList()) {
        state.deleteConsultation(c.id);
      }
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('collaboration-empty'))).data,
        'No consultations yet. Start one with the button above or Ctrl+N.',
      );
    });

    testWidgets('pin and unpin: Pinned lists what is pinned', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.conversations[1];
      await tester.tap(find.byKey(const ValueKey('collaboration-tab-pinned')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('collaboration-empty')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('collaboration-tab-active')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('pin-${c.id}')));
      await tester.pumpAndSettle();
      // A consultation is on one tab only: pinning moves it from Active to Pinned.
      expect(inPanel2(find.byKey(ValueKey('consultation-row-${c.id}'))), findsNothing);
      expect(state.consultationsIn(CollaborationTab.active).map((c) => c.id), isNot(contains(c.id)));
      await tester.tap(find.byKey(const ValueKey('collaboration-tab-pinned')));
      await tester.pumpAndSettle();
      expect(inPanel2(find.byKey(ValueKey('consultation-row-${c.id}'))), findsOneWidget);
      expect(state.consultationsIn(CollaborationTab.pinned).map((c) => c.id), [c.id]);

      await tester.tap(find.byKey(ValueKey('unpin-${c.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('collaboration-empty')), findsOneWidget);
      expect((await state.services.knowledgeCloud.loadConsultation(c.id))!.pinnedOrder, isNull);
      // Unpinned, it is back on Active.
      expect(state.consultationsIn(CollaborationTab.active).map((c) => c.id), contains(c.id));
    });

    testWidgets('archive, restore, and delete permanently after a confirmation', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.conversations.first;
      final turnIds = {for (final t in c.turns) t.id};
      await tester.tap(find.byKey(ValueKey('pin-${c.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('collaboration-tab-pinned')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('archive-${c.id}')));
      await tester.pumpAndSettle();
      // It leaves Pinned, and is on Archived only.
      expect(inPanel2(find.byKey(ValueKey('consultation-row-${c.id}'))), findsNothing);
      expect(state.consultationsIn(CollaborationTab.pinned), isEmpty);
      expect((await state.services.knowledgeCloud.loadConsultation(c.id))!.isArchived, isTrue);

      await tester.tap(find.byKey(const ValueKey('collaboration-tab-archived')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('restore-${c.id}')), findsOneWidget);
      expect(find.byKey(ValueKey('pin-${c.id}')), findsNothing);
      // An archived consultation cannot be continued.
      state.selectConversation(c.id);
      expect(state.sendPrompt('More?'), contains('Restore it to continue'));

      await tester.tap(find.byKey(ValueKey('restore-${c.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('collaboration-empty')), findsOneWidget);
      expect(state.consultationsIn(CollaborationTab.active).map((c) => c.id), contains(c.id));

      state.archiveConsultation(c.id);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('delete-${c.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.conversations.any((x) => x.id == c.id), isTrue);

      await tester.tap(find.byKey(ValueKey('delete-${c.id}')));
      await tester.pumpAndSettle();
      expect(find.textContaining('cannot be undone'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delete-consultation-data')));
      await tester.pumpAndSettle();
      expect(find.text('Delete with its data'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-delete-consultation')));
      await tester.pumpAndSettle();
      expect(state.conversations.any((x) => x.id == c.id), isFalse);
      expect(state.pairs.any((p) => turnIds.contains(p.turnId)), isFalse);
      expect(await state.services.knowledgeCloud.loadConsultation(c.id), isNull);
    });

    testWidgets('deleting from the lists keeps the data, after a confirmation', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      final c = state.conversations.firstWhere((c) => c.turns.any((t) => t.refinement != null));
      final turnIds = {for (final t in c.turns) t.id};
      final pairsBefore = state.pairs.where((p) => turnIds.contains(p.turnId)).length;
      expect(pairsBefore, greaterThan(0));
      await tester.tap(find.byKey(ValueKey('delete-${c.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('delete-consultation-dialog')), findsOneWidget);
      expect(find.textContaining('still counts as training data'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-delete-consultation')));
      await tester.pumpAndSettle();
      // Gone from every list, here and after a reload; its data and pairs stay.
      expect(inPanel2(find.byKey(ValueKey('consultation-row-${c.id}'))), findsNothing);
      expect(state.conversations.any((x) => x.id == c.id), isFalse);
      expect(state.pairs.where((p) => turnIds.contains(p.turnId)), hasLength(pairsBefore));
      final kept = await state.services.knowledgeCloud.loadConsultation(c.id);
      expect(kept!.isRemoved, isTrue);
    });

    testWidgets('a new conversation shows the Active tab', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.showCollaborationTab(CollaborationTab.archived);
      await tester.pumpAndSettle();
      state.newConversation();
      await tester.pumpAndSettle();
      expect(state.collaborationTab, CollaborationTab.active);
    });
  });

  testWidgets('a new prompt opens on the Models tab', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer')), 'Another question?');
    await tester.pump(); // Consult enables once the prompt is long enough
    await tester.tap(find.byKey(const Key('send')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(appStateOf(tester).section, ConsultationSection.models);
    expect(find.byKey(const ValueKey('refinement-body')), findsNothing);
  });

  testWidgets('a Refinement becomes training material once it is saved, and can start from the Distillation', (
    tester,
  ) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final turn = state.selectedTurn!;
    expect(turn.refinement, isNull); // the preselected sample turn has no Refinement
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const ValueKey('save-refinement')));

    // The editor starts empty: nothing to save yet.
    expect(save().onPressed, isNull);
    expect(find.textContaining('The Refinement is empty'), findsOneWidget);

    // The Distillation as it is cannot be saved: it must be refined first.
    await tester.enterText(
      find.byKey(const ValueKey('refinement-editor')),
      TurnDistillationParts.parse(turn.summary).distilledResponse,
    );
    await tester.pump();
    expect(save().onPressed, isNull);
    expect(find.textContaining('Distillation as it is'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('refinement-editor')), 'My own, better answer.');
    await tester.pump();
    expect(save().onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('save-refinement')));
    await tester.pumpAndSettle();
    expect(turn.refinement!.text, 'My own, better answer.');
    expect(state.pairs.where((p) => p.turnId == turn.id), hasLength(turn.responses.where(pairable).length));
    expect(find.textContaining('Saved: training material'), findsOneWidget);
  });

  testWidgets('unsaved Refinement text survives a visit to a response or the Distillation, and Save clears it', (
    tester,
  ) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final turn = state.selectedTurn!;
    final editor = find.byKey(const ValueKey('refinement-editor'));
    String text() => tester.widget<TextField>(editor).controller!.text;
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.enterText(editor, 'Refinement test...');
    await tester.pump();

    for (final away in ['section-models', 'section-summary']) {
      await tester.tap(find.byKey(ValueKey(away)));
      await tester.pumpAndSettle();
      expect(editor, findsNothing);
      await tester.tap(find.byKey(const ValueKey('section-refinement')));
      await tester.pumpAndSettle();
      expect(text(), 'Refinement test...', reason: 'kept after visiting $away');
    }
    expect(find.textContaining('Unsaved changes'), findsOneWidget);

    await tester.enterText(editor, 'My own, better answer.');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save-refinement')));
    await tester.pumpAndSettle();
    expect(state.refinementDrafts.containsKey(turn.id), isFalse, reason: 'saved: nothing unsaved is left');
    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    expect(text(), 'My own, better answer.');
    expect(find.textContaining('Saved: training material'), findsOneWidget);
  });

  testWidgets('Ctrl+Z and Ctrl+Shift+Z still work after leaving the Refinement tab and coming back', (tester) async {
    var now = DateTime(2026, 12, 31, 9);
    EditHistory.clock = () => now;
    addTearDown(() => EditHistory.clock = DateTime.now);
    await pumpApp(tester);
    final editor = find.byKey(const ValueKey('refinement-editor'));
    String text() => tester.widget<TextField>(editor).controller!.text;
    Future<void> type(String t) async {
      now = now.add(const Duration(seconds: 2));
      await tester.enterText(editor, t);
      await tester.pump();
    }

    Future<void> press(LogicalKeyboardKey key, {bool shift = false}) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pump();
    }

    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await type('First draft.');
    await type('First draft. Second thought.');
    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    expect(text(), 'First draft. Second thought.');

    await press(LogicalKeyboardKey.keyZ);
    expect(text(), 'First draft.', reason: 'undo reaches edits made before leaving the tab');
    await press(LogicalKeyboardKey.keyZ);
    expect(text(), '');
    await press(LogicalKeyboardKey.keyZ, shift: true);
    expect(text(), 'First draft.');
    await press(LogicalKeyboardKey.keyY);
    expect(text(), 'First draft. Second thought.', reason: 'Ctrl+Y redoes too');
  });

  testWidgets('arriving at the Refinement tab, by mouse or shortcut, focuses Write at the last cursor place', (
    tester,
  ) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final editor = find.byKey(const ValueKey('refinement-editor'));
    TextField field() => tester.widget<TextField>(editor);
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    expect(field().focusNode!.hasFocus, isTrue, reason: 'focused on arrival, even empty');
    await tester.enterText(editor, 'Refinement test...');
    await tester.pump();
    field().controller!.selection = const TextSelection.collapsed(offset: 4);
    await tester.pump();

    // By mouse.
    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    expect(field().focusNode!.hasFocus, isTrue);
    expect(field().controller!.selection, const TextSelection.collapsed(offset: 4));

    // By shortcut, which selects the section.
    state.selectSection(ConsultationSection.summary);
    await tester.pumpAndSettle();
    state.selectSection(ConsultationSection.refinement);
    await tester.pumpAndSettle();
    expect(field().focusNode!.hasFocus, isTrue);
    expect(field().controller!.selection, const TextSelection.collapsed(offset: 4));
  });

  testWidgets('Copy the current or a Distillation, at the cursor (D96)', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final button = find.byKey(const ValueKey('copy-into-refinement'));
    final picker = find.byKey(const ValueKey('copy-source'));
    final editor = find.byKey(const ValueKey('refinement-editor'));
    TextEditingController controller() => tester.widget<TextField>(editor).controller!;
    bool enabled() => tester.widget<TextButton>(button).onPressed != null;
    // Pumps briefly, not to settle: settling would let the streams finish.
    Future<void> openRefinement() async {
      await tester.tap(find.byKey(const ValueKey('section-refinement')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    Future<void> finish() async {
      for (var i = 0; i < 200 && (state.isStreaming || state.selectedTurn!.summaryStatus != ResponseStatus.done); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    // Turn 1, before its Distillation is complete: the button is greyed out.
    state.newConversation();
    state.sendPrompt('First question about caching');
    await tester.pump();
    await openRefinement();
    final first = state.selectedTurn!;
    expect(first.summaryStatus, isNot(ResponseStatus.done));
    expect(button, findsOneWidget);
    expect(enabled(), isFalse);
    expect(find.text('Copy the current Distillation'), findsOneWidget);
    expect(find.text('Start from'), findsNothing);

    // Once it is complete, it copies this turn's Distillation in at the cursor.
    await finish();
    expect(enabled(), isTrue);
    expect(picker, findsNothing);
    final distilled1 = TurnDistillationParts.parse(first.summary).distilledResponse;
    await tester.enterText(editor, 'Top\n\nBottom');
    controller().selection = const TextSelection.collapsed(offset: 4); // after "Top\n"
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(controller().text, 'Top\n$distilled1\nBottom');
    expect(controller().selection.baseOffset, 4 + distilled1.length);

    // Turn 2, before its Distillation: it can copy only the first turn's.
    state.sendPrompt('Second question about queues');
    await tester.pump();
    await openRefinement();
    final second = state.selectedTurn!;
    expect(state.distillationsFor(second), [first]);
    expect(enabled(), isTrue);
    expect(find.text('Copy Refinement'), findsOneWidget);
    expect(picker, findsOneWidget);
    expect(tester.widget<DropdownButton<String>>(picker).value, first.id, reason: 'the current is not complete yet');

    // Once it is complete: Current is added and picked.
    await finish();
    expect(state.distillationsFor(second), [second, first]);
    expect(picker, findsOneWidget);
    expect(tester.widget<DropdownButton<String>>(picker).value, second.id);
    expect(find.textContaining('Current Turn - Second question'), findsWidgets);
    expect(find.text('Copy Refinement'), findsOneWidget);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Turn 1 Distillation - First question').last);
    await tester.pumpAndSettle();
    await tester.enterText(editor, '');
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(controller().text, distilled1);
  });

  testWidgets('Copy an earlier turn\'s Refinement, in place of its Distillation, at the cursor (D98)', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final button = find.byKey(const ValueKey('copy-into-refinement'));
    final picker = find.byKey(const ValueKey('copy-source'));
    final editor = find.byKey(const ValueKey('refinement-editor'));
    TextEditingController controller() => tester.widget<TextField>(editor).controller!;
    Future<void> send(String prompt) async {
      state.sendPrompt(prompt);
      for (var i = 0; i < 200 && (state.isStreaming || state.selectedTurn!.summaryStatus != ResponseStatus.done); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('section-refinement')));
      await tester.pumpAndSettle();
    }

    List<String> choices() => [
      for (final item in tester.widget<DropdownButton<String>>(picker).items!) (item.child as Text).data!,
    ];

    state.newConversation();
    await send('First question about caching');
    expect(picker, findsNothing, reason: 'only the current Distillation to copy');
    state.saveRefinement('Refined answer one.');
    await tester.pumpAndSettle();

    await send('Second question about queues');
    expect(find.text('Copy Refinement'), findsOneWidget);
    expect(choices(), ['Current Turn - Second question about queues', 'Turn 1 - First question about caching']);
    expect(
      tester.widget<DropdownButton<String>>(picker).value,
      state.selectedTurn!.id,
      reason: 'starts on the current',
    );
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn 1 - First question about caching').last);
    await tester.pumpAndSettle();
    await tester.enterText(editor, 'Top\n\nBottom');
    controller().selection = const TextSelection.collapsed(offset: 4);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(controller().text, 'Top\nRefined answer one.\nBottom');
  });

  testWidgets('pasting into the Refinement carries on a list, by Ctrl+V or the context menu, and undoes in one step', (
    tester,
  ) async {
    var clipboard = 'Alpha\nBeta';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      if (call.method == 'Clipboard.hasStrings') return {'value': true};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpApp(tester);
    final editor = find.byKey(const ValueKey('refinement-editor'));
    TextEditingController controller() => tester.widget<TextField>(editor).controller!;
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.enterText(editor, 'Steps:\n\n1. First\n2. ');
    controller().selection = TextSelection.collapsed(offset: controller().text.length);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(controller().text, 'Steps:\n\n1. First\n2. Alpha\n3. Beta');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
    expect(controller().text, 'Steps:\n\n1. First\n2. ', reason: 'one step to take back');

    // A list pasted after a paragraph starts on a line of its own, from the
    // context menu's Paste too.
    clipboard = '- One\n- Two';
    await tester.enterText(editor, 'Intro');
    controller().selection = const TextSelection.collapsed(offset: 5);
    await tester.pump();
    await tester.tapAt(tester.getCenter(editor), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paste').last);
    await tester.pumpAndSettle();
    expect(controller().text, 'Intro\n\n- One\n- Two');
  });

  testWidgets('hovering the empty space in Panel 2 or 3\'s header shows the shortcut that focuses it', (tester) async {
    await pumpApp(tester);
    for (final (n, keys) in [(2, 'Ctrl+2'), (3, 'Ctrl+3')]) {
      final hint = find.byKey(ValueKey('panel-$n-header-hint'));
      expect(hint, findsOneWidget);
      expect(tester.widget<Tooltip>(hint).message, 'Focus Panel $n ($keys)');
    }
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    // The middle of Panel 3's header is empty.
    await gesture.moveTo(tester.getCenter(find.byKey(const ValueKey('panel-3-header-hint'))));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Focus Panel 3 (Ctrl+3)'), findsOneWidget);
    // Its buttons keep their own tooltip.
    await gesture.moveTo(tester.getCenter(find.byKey(const Key('delete-selected-turn'))));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Focus Panel 3 (Ctrl+3)'), findsNothing);
    await gesture.moveTo(const Offset(1, 999));
    await tester.pumpAndSettle();
  });

  test('the token line: what was written, then the context window, read plus written', () {
    expect(
      tokenDetails(1267, window: 32768, promptTokens: 3264),
      'Wrote 1,267 tokens · Context window 32,768 tokens: read 3,264 + wrote 1,267 = 4,531 used (14%)',
    );
    expect(tokenDetails(410, window: 128000), 'Wrote 410 tokens · Context window 128,000 tokens');
    expect(tokenDetails(410, promptTokens: 3000), 'Wrote 410 tokens');
  });

  testWidgets('finished answers and the Distillation show their context window after the tokens', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final turn = state.selectedTurn!;
    final r = turn.responses.firstWhere((r) => r.status == ResponseStatus.done);
    final window = r.provenance?.contextWindow ?? state.modelById(r.modelId)!.contextWindow;
    r
      ..tokens = 400
      ..promptTokens = 1000;
    turn
      ..summaryTokens = 300
      ..summaryPromptTokens = 2000
      ..summaryContextWindow = 8192;
    state.selectResponse(turn.responses.indexOf(r));
    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    final used = (1400 * 100 / window).round();
    expect(find.textContaining('Wrote 400 tokens · Context window '), findsWidgets);
    expect(find.textContaining(': read 1,000 + wrote 400 = 1,400 used ($used%)'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.descendant(of: find.byKey(const Key('distillation-details')), matching: find.byType(Text)))
          .data,
      'Wrote 300 tokens · Context window 8,192 tokens: read 2,000 + wrote 300 = 2,300 used (28%)',
    );
  });

  testWidgets('the Refinement is a Markdown editor: toolbar, Split and Preview, links open outside (D103)', (
    tester,
  ) async {
    final opened = <String>[];
    final before = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => urlOpener = before);
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    final editor = find.byKey(const ValueKey('refinement-editor'));
    TextEditingController controller() => tester.widget<TextField>(editor).controller!;

    // Bold wraps the selection.
    await tester.enterText(editor, 'Madrid is the capital');
    controller().selection = const TextSelection(baseOffset: 0, extentOffset: 6);
    await tester.tap(find.byKey(const ValueKey('md-bold')));
    await tester.pumpAndSettle();
    expect(controller().text, '**Madrid** is the capital');

    // A link from the dialog, at the end.
    controller().selection = TextSelection.collapsed(offset: controller().text.length);
    await tester.tap(find.byKey(const ValueKey('md-link')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('link-url')), 'javascript:alert(1)');
    await tester.pump();
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('link-insert'))).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('link-url')), 'en.wikipedia.org/wiki/Madrid');
    await tester.enterText(find.byKey(const ValueKey('link-label')), 'Wikipedia');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('link-insert')));
    await tester.pumpAndSettle();
    expect(controller().text, '**Madrid** is the capital[Wikipedia](https://en.wikipedia.org/wiki/Madrid)');

    // Split, the default, shows the source beside its preview (D107); Write
    // shows only the source, styled; Preview shows only the preview.
    final preview = find.byKey(const ValueKey('refinement-preview'));
    expect(preview, findsOneWidget);
    expect(controller(), isA<MarkdownEditingController>());
    await tester.tap(find.text('Write'));
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(preview, findsNothing);
    await tester.tap(find.text('Split'));
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(preview, findsOneWidget);
    expect(tester.getCenter(preview).dx, greaterThan(tester.getCenter(editor).dx));
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(editor, findsNothing);
    expect(find.descendant(of: preview, matching: find.byType(MarkdownView)), findsOneWidget);
    final md = tester.widget<MarkdownView>(find.descendant(of: preview, matching: find.byType(MarkdownView)));
    expect(md.data, contains('[Wikipedia](https://en.wikipedia.org/wiki/Madrid)'));
    await openMarkdownLink('https://en.wikipedia.org/wiki/Madrid');
    await openMarkdownLink('javascript:alert(1)');
    expect(opened, ['https://en.wikipedia.org/wiki/Madrid']);

    // A toolbar button in Preview goes back to Split.
    await tester.tap(find.byKey(const ValueKey('md-italic')));
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(preview, findsOneWidget);
  });

  testWidgets('Roster answers and the Distilled Response are shown as Markdown (D103)', (tester) async {
    await pumpApp(tester);
    final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
    final r = state.selectedTurn!.responses.firstWhere((r) => r.status == ResponseStatus.done);
    r.text = '## Heading\n\n**Bold** and a [link](https://example.com).';
    state.selectResponse(state.selectedTurn!.responses.indexOf(r));
    await tester.tap(find.byKey(const ValueKey('section-models')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('response-markdown')), findsWidgets);
    expect(find.textContaining('**Bold**'), findsNothing, reason: 'rendered, not raw');
    expect(find.textContaining('Heading', findRichText: true), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byKey(const Key('distilled-response'))), isA<MarkdownView>());
  });

  testWidgets('Ctrl+Z takes back a copied-in Distillation, like any edit (D96)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    try {
      await pumpApp(tester);
      final state = AppScope.of(tester.element(find.byType(ConsultationDetail)));
      expect(state.selectedTurn!.summaryStatus, ResponseStatus.done);
      await tester.tap(find.byKey(const ValueKey('section-refinement')));
      await tester.pumpAndSettle();
      final editor = find.byKey(const ValueKey('refinement-editor'));
      TextEditingController controller() => tester.widget<TextField>(editor).controller!;
      await tester.tap(editor);
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(editor, 'Typed');
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('copy-into-refinement')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(controller().text, startsWith('Typed'));
      expect(controller().text.length, greaterThan('Typed'.length));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump(const Duration(seconds: 1));
      expect(controller().text, 'Typed');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Split-Grid View shows only the models; choosing it from Distillation returns to Models', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(r'Split-Grid View (Ctrl+\)'));
    await tester.pumpAndSettle();
    expect(appStateOf(tester).section, ConsultationSection.models);
    expect(find.byKey(const ValueKey('summary-body')), findsNothing);
    expect(find.byKey(const ValueKey('refinement-body')), findsNothing);
  });

  testWidgets('Alembra is the first status bar item', (tester) async {
    await pumpApp(tester);
    final alembra = tester.getTopLeft(find.byKey(const Key('alembra-status')));
    final gateway = tester.getTopLeft(find.textContaining('Gateway:'));
    expect(
      find.descendant(of: find.byKey(const Key('alembra-status')), matching: find.text('Alembra')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byKey(const Key('alembra-status')), matching: find.byIcon(Icons.arrow_drop_down)),
      findsNothing,
    );
    expect(alembra.dx, lessThan(gateway.dx));
  });

  testWidgets('clicking Alembra opens details of every status bar item', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const Key('alembra-status')));
    await tester.pumpAndSettle();

    final dialog = find.byKey(const Key('status-details-dialog'));
    expect(dialog, findsOneWidget);
    for (final id in [
      'gateway',
      'sync',
      'gpu',
      'downloads',
      'training',
      'unreachable',
      'offline-lock',
      'blind-mode',
      'cost',
      'zoom',
      'chord',
      'cloud-cost',
      'pairs',
    ]) {
      expect(find.descendant(of: dialog, matching: find.byKey(ValueKey('status-detail-$id'))), findsOneWidget);
    }
    // Zoom is at 100%, so its item is hidden in the bar but still explained.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('status-detail-zoom')),
        matching: find.textContaining('Not shown now'),
      ),
      findsOneWidget,
    );

    // Every row opens its item's details dialog, over the summary.
    expect(find.descendant(of: dialog, matching: find.byIcon(Icons.chevron_right)), findsNWidgets(13));
    await tester.ensureVisible(find.byKey(const ValueKey('status-detail-blind-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('status-detail-blind-mode')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-item-blind-mode')), findsOneWidget);
    await tester.tap(find.byKey(const Key('blind-mode-switch')));
    await tester.pumpAndSettle();
    expect(appStateOf(tester).blindMode, isTrue);
    await tester.tap(find.byTooltip('Close').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-item-blind-mode')), findsNothing);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
  });

  testWidgets('clicking a status bar item opens its details dialog instead of acting at once', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await tester.tap(find.text('Offline Lock off'));
    await tester.pumpAndSettle();
    expect(state.offlineLock, isFalse);
    expect(find.byKey(const ValueKey('status-item-offline-lock')), findsOneWidget);
    await tester.tap(find.byKey(const Key('offline-lock-switch')));
    await tester.pumpAndSettle();
    expect(state.offlineLock, isTrue);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('Gateway: '));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('status-item-gateway')), findsOneWidget);
    expect(find.text('Local Model Gateway: ${state.localModelGatewayUrl}'), findsWidgets);
    expect(find.textContaining('Planned, not used yet'), findsOneWidget);
    (state.services.onDevice as MockOnDeviceService).localModelGatewayState = LocalModelGatewayState.stopped;
    await tester.tap(find.byKey(const Key('gateway-check')));
    await tester.pumpAndSettle();
    expect(find.text('Local Model Gateway: not reachable'), findsWidgets);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.textContaining('approved pairs'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('approved pairs'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pairs-open')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.dataset);
    expect(find.byKey(const ValueKey('status-item-pairs')), findsNothing);
  });

  testWidgets('Settings belong to Alembra', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Settings');
    expect(find.text('ALEMBRA SETTINGS'), findsOneWidget);
    expect(find.text('AlembraTeam'), findsNothing);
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
    await tester.enterText(find.byKey(const Key('palette-input')), 'Model Library');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('MODEL LIBRARY'), findsOneWidget);
  });

  testWidgets('narrow windows show Panel 2 as an overlay', (tester) async {
    await pumpApp(tester, size: const Size(700, 900));
    expect(find.text('CONSULTATIONS'), findsOneWidget);
    await tester.tapAt(const Offset(650, 450));
    await tester.pumpAndSettle();
    expect(find.text('CONSULTATIONS'), findsNothing);
  });

  group('keyboard shortcuts', () {
    Future<void> press(
      WidgetTester tester,
      LogicalKeyboardKey key, {
      bool control = false,
      bool shift = false,
      bool alt = false,
    }) async {
      if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      if (alt) await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      if (alt) await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    AppState stateOf(WidgetTester tester) => AppScope.of(tester.element(find.byType(Workbench)));

    testWidgets('Settings lists every shortcut with a description', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      await press(tester, LogicalKeyboardKey.comma, control: true);
      expect(find.text('ALEMBRA SETTINGS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('open-shortcuts')),
        200,
        scrollable: find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-shortcuts')));
      await tester.pumpAndSettle();
      final dialog = find.byKey(const Key('shortcuts-dialog'));
      // In the order the list shows them: by category.
      for (final s in [for (final c in ShortcutCategory.values) ...AppShortcut.values.where((s) => s.category == c)]) {
        await tester.scrollUntilVisible(
          find.descendant(of: dialog, matching: find.text(s.description)),
          100,
          scrollable: find
              .descendant(of: find.byKey(const Key('shortcuts-list')), matching: find.byType(Scrollable))
              .first,
        );
        expect(find.descendant(of: dialog, matching: find.text(s.action)), findsOneWidget);
      }
    });

    testWidgets('Ctrl+K Ctrl+S chord opens the shortcuts list', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyK, control: true);
      expect(find.textContaining('Waiting for second key of chord'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyS, control: true);
      expect(find.byKey(const Key('shortcuts-dialog')), findsOneWidget);
      expect(find.textContaining('Waiting for second key of chord'), findsNothing);
    });

    testWidgets('Ctrl+S alone does nothing', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyS, control: true);
      expect(find.byKey(const Key('shortcuts-dialog')), findsNothing);
    });

    testWidgets('each Panel 1 view has Ctrl+Shift and its letter', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyM, control: true, shift: true);
      expect(find.text('MODEL LIBRARY'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      expect(find.text('CONSULTATIONS'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyD, control: true, shift: true);
      expect(find.byKey(const Key('dataset-tags')), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyT, control: true, shift: true);
      expect(find.text('TRAINING PIPELINES'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyA, control: true, shift: true);
      expect(AppScope.of(tester.element(find.byType(ActivityBar))).view, AppView.account);
      await press(tester, LogicalKeyboardKey.keyS, control: true, shift: true);
      expect(find.byType(SettingsDialog), findsOneWidget);
    });

    testWidgets('the second letter is the backup key for Consultation and Training', (tester) async {
      // Chrome keeps Ctrl+Shift+C and Ctrl+Shift+T, so the browser needs these.
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyR, control: true, shift: true);
      expect(find.text('TRAINING PIPELINES'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyO, control: true, shift: true);
      expect(find.text('CONSULTATIONS'), findsOneWidget);
    });

    testWidgets('VS Code\'s view keys still work', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyX, control: true, shift: true);
      expect(find.text('MODEL LIBRARY'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.keyE, control: true, shift: true);
      expect(find.text('CONSULTATIONS'), findsOneWidget);
    });

    testWidgets('Ctrl+P goes to a conversation', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyP, control: true);
      expect(find.text('Go to conversation by title'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('palette-input')), 'DPO');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('EXPLAIN DPO TO AN EXECUTIVE'), findsOneWidget);
    });

    testWidgets('Ctrl+\\ toggles Split-Grid', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.backslash, control: true);
      expect(find.byKey(const ValueKey('grid-cell-0')), findsOneWidget);
      await press(tester, LogicalKeyboardKey.backslash, control: true);
      expect(find.byKey(const ValueKey('grid-cell-0')), findsNothing);
    });

    testWidgets('vertical-tab keys act on the panel with focus', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      // Pinned, so Panel 3 still shows it when Panel 2 shows Pinned.
      state.togglePin(state.selectedConversationId!);
      await tester.pumpAndSettle();
      // The app opens with focus in Panel 2: Active, Pinned, Archived.
      await press(tester, LogicalKeyboardKey.pageDown, control: true);
      expect(state.collaborationTab, CollaborationTab.pinned);
      await press(tester, LogicalKeyboardKey.digit3, control: true, alt: true);
      expect(state.collaborationTab, CollaborationTab.archived);
      await press(tester, LogicalKeyboardKey.pageUp, control: true);
      expect(state.collaborationTab, CollaborationTab.pinned);
      expect(state.section, ConsultationSection.models);
      // Panel 3 once it has focus: Models, Distillation, Refinement.
      await press(tester, LogicalKeyboardKey.digit3, control: true);
      await press(tester, LogicalKeyboardKey.pageDown, control: true);
      expect(state.section, ConsultationSection.summary);
      await press(tester, LogicalKeyboardKey.digit3, control: true, alt: true);
      expect(state.section, ConsultationSection.refinement);
      await press(tester, LogicalKeyboardKey.digit1, control: true, alt: true);
      expect(state.section, ConsultationSection.models);
      expect(state.collaborationTab, CollaborationTab.pinned);
      // Ctrl+2 brings focus back to Panel 2.
      await press(tester, LogicalKeyboardKey.digit2, control: true);
      await press(tester, LogicalKeyboardKey.pageDown, control: true);
      expect(state.collaborationTab, CollaborationTab.archived);
    });

    testWidgets('a Panel 1 shortcut focuses its Panel 2: Ctrl+Shift+C then Ctrl+Alt+2 shows Pinned', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      // Pinned, so Panel 3 still shows it when Panel 2 shows Pinned.
      state.togglePin(state.selectedConversationId!);
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.keyM, control: true, shift: true);
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      await press(tester, LogicalKeyboardKey.digit2, control: true, alt: true);
      expect(state.collaborationTab, CollaborationTab.pinned);
      expect(state.section, ConsultationSection.models);
      // Ctrl+3 moves focus to Panel 3, whose tabs the keys then switch.
      await press(tester, LogicalKeyboardKey.digit3, control: true);
      await press(tester, LogicalKeyboardKey.digit2, control: true, alt: true);
      expect(state.section, ConsultationSection.summary);
      expect(state.collaborationTab, CollaborationTab.pinned);
    });

    testWidgets('a click in a panel gives it focus, so the vertical-tab keys act there', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      // Ctrl+Shift+C from another view leaves focus in Panel 2.
      await press(tester, LogicalKeyboardKey.keyM, control: true, shift: true);
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      // A click on Panel 3's Distillation tab moves focus to Panel 3.
      await tester.tap(find.byKey(const ValueKey('section-summary')));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.pageDown, control: true);
      expect(state.section, ConsultationSection.refinement);
      expect(state.collaborationTab, CollaborationTab.active);
      // A click on Panel 2's Pinned tab moves focus back to Panel 2.
      await tester.tap(find.byKey(const ValueKey('collaboration-tab-pinned')));
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.pageDown, control: true);
      expect(state.collaborationTab, CollaborationTab.archived);
      expect(state.section, ConsultationSection.refinement);
    });

    testWidgets('digit shortcuts also work on the numeric keypad', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      // Pinned, so Panel 3 still shows it when Panel 2 shows Pinned.
      state.togglePin(state.selectedConversationId!);
      await tester.pumpAndSettle();
      await press(tester, LogicalKeyboardKey.numpad2, control: true, alt: true);
      expect(state.collaborationTab, CollaborationTab.pinned);
      await press(tester, LogicalKeyboardKey.numpad3, control: true);
      await press(tester, LogicalKeyboardKey.numpad2, control: true, alt: true);
      expect(state.section, ConsultationSection.summary);
      await press(tester, LogicalKeyboardKey.numpad2, alt: true);
      expect(state.activeResponseIndex, 1);
      // Ctrl+NumPad0 is Reset zoom.
      await state.zoomBy(2);
      await press(tester, LogicalKeyboardKey.numpad0, control: true);
      expect(state.config.zoomLevel, 0);
    });

    testWidgets('on Windows, Alt with keypad digits still types a character', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpApp(tester);
        final state = stateOf(tester);
        await press(tester, LogicalKeyboardKey.digit3, control: true);
        await press(tester, LogicalKeyboardKey.numpad2, alt: true);
        expect(state.activeResponseIndex, 0);
        await press(tester, LogicalKeyboardKey.numpad2, control: true, alt: true);
        expect(state.section, ConsultationSection.summary);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('pressing the shown view\'s Panel 1 key again toggles Panel 2, like a click', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      bool panel2Focused() => find
          .ancestor(
            of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget),
            matching: find.byType(ConversationTree),
          )
          .evaluate()
          .isNotEmpty;
      expect(state.view, AppView.consultation);
      expect(state.sidePanelVisible, isTrue);
      // Consultations is shown: its key hides Panel 2, and focus goes to Panel 3.
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      expect(state.sidePanelVisible, isFalse);
      expect(tester.widget<TextField>(find.byKey(const Key('composer'))).focusNode?.hasFocus, isTrue);
      // Again: Panel 2 is back, with focus.
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      expect(state.sidePanelVisible, isTrue);
      expect(panel2Focused(), isTrue);
      // And again.
      await press(tester, LogicalKeyboardKey.keyC, control: true, shift: true);
      expect(state.sidePanelVisible, isFalse);
      // Another view's key always shows that view with Panel 2.
      await press(tester, LogicalKeyboardKey.keyM, control: true, shift: true);
      expect(state.view, AppView.roster);
      expect(state.sidePanelVisible, isTrue);
    });

    testWidgets('vertical tabs show their key on a second line', (tester) async {
      await pumpApp(tester);
      expect(find.byTooltip('The consultations you pinned\nCtrl+Alt+2'), findsOneWidget);
      expect(find.byTooltip('The Distillation Model\'s analysis of the responses\nCtrl+Alt+2'), findsOneWidget);
    });

    testWidgets('on Windows, AltGr (Ctrl with the right Alt) still types instead of switching tabs', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await pumpApp(tester);
        final state = stateOf(tester);
        await press(tester, LogicalKeyboardKey.digit3, control: true);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altRight);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(state.section, ConsultationSection.models);
        await press(tester, LogicalKeyboardKey.digit2, control: true, alt: true);
        expect(state.section, ConsultationSection.summary);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a key the user changes takes effect and shows in hints', (tester) async {
      await pumpApp(tester);
      final state = stateOf(tester);
      await state.setKeymap(state.keymap.withKeys(AppShortcut.newConversation, ['ctrl+alt+n']));
      await tester.pumpAndSettle();
      expect(find.byTooltip('New conversation (Ctrl+Alt+N)'), findsOneWidget);
      final before = state.conversations.length;
      await press(tester, LogicalKeyboardKey.keyN, control: true);
      expect(state.conversations.length, before);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(state.conversations.length, before + 1);
    });

    testWidgets('the key recorder changes a shortcut', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      await press(tester, LogicalKeyboardKey.keyK, control: true);
      await press(tester, LogicalKeyboardKey.keyS, control: true);
      await tester.tap(find.byKey(const Key('shortcut-menu-quickOpen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change keybinding…'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-recorder')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.textContaining('Also used by'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-recorder')), findsNothing);
      final state = stateOf(tester);
      expect(state.keymap.label(AppShortcut.quickOpen), 'Ctrl+E');
      expect(state.config.keybindings, {
        'quickOpen': ['ctrl+e'],
      });

      await tester.tap(find.byKey(const Key('reset-all-keybindings')));
      await tester.pumpAndSettle();
      expect(state.config.keybindings, isEmpty);
    });

    testWidgets('the recorder refuses a plain letter', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      await press(tester, LogicalKeyboardKey.keyK, control: true);
      await press(tester, LogicalKeyboardKey.keyS, control: true);
      await tester.tap(find.byKey(const Key('shortcut-menu-quickOpen')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change keybinding…'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.pumpAndSettle();
      expect(find.textContaining('so the shortcut does not take over typing'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-recorder')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-recorder')), findsNothing);
      expect(stateOf(tester).keymap.isCustomized(AppShortcut.quickOpen), isFalse);
    });

    testWidgets('imports a pasted VS Code keybindings.json', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      await press(tester, LogicalKeyboardKey.keyK, control: true);
      await press(tester, LogicalKeyboardKey.keyS, control: true);
      await tester.tap(find.byKey(const Key('import-keybindings')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('import-text')),
        '[{"key": "ctrl+alt+p", "command": "workbench.action.showCommands"}, {"key": "ctrl+d", "command": "x.y"}]',
      );
      await tester.tap(find.byKey(const Key('import-submit')));
      await tester.pumpAndSettle();
      expect(
        find.text('Imported 1 keybinding(s). Skipped 1 VS Code command(s) Alembra does not have.'),
        findsOneWidget,
      );
      expect(stateOf(tester).keymap.label(AppShortcut.commandPalette), 'Ctrl+Shift+P or F1 or Ctrl+Alt+P');
    });

    testWidgets('Settings Save keeps shortcut changes made while it was open', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.comma, control: true);
      final state = stateOf(tester);
      await state.setKeymap(state.keymap.withKeys(AppShortcut.quickOpen, ['ctrl+e']));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(state.keymap.label(AppShortcut.quickOpen), 'Ctrl+E');
    });

    testWidgets('the command palette lists every shortcut action with its key', (tester) async {
      await pumpApp(tester, size: const Size(1600, 2400));
      await press(tester, LogicalKeyboardKey.f1);
      for (final s in AppShortcut.values) {
        if (s == AppShortcut.commandPalette || s.handledByComposer || s.indexed) continue;
        await tester.enterText(find.byKey(const Key('palette-input')), s.action.toLowerCase());
        await tester.pumpAndSettle();
        expect(find.textContaining(s.action), findsWidgets, reason: s.name);
      }
      await tester.enterText(find.byKey(const Key('palette-input')), 'zoom in');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zoom-indicator')), findsOneWidget);
    });

    testWidgets('zoom keys scale the window and the status bar resets it', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.equal, control: true);
      await press(tester, LogicalKeyboardKey.equal, control: true);
      expect(find.text('Zoom 120%'), findsOneWidget);
      expect(stateOf(tester).config.zoomLevel, 2);
      await press(tester, LogicalKeyboardKey.minus, control: true);
      expect(find.text('Zoom 110%'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('zoom-indicator')));
      await tester.tap(find.byKey(const Key('zoom-indicator')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('status-item-zoom')), findsOneWidget);
      await tester.tap(find.byKey(const Key('zoom-reset')));
      await tester.pumpAndSettle();
      expect(stateOf(tester).config.zoomLevel, 0);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zoom-indicator')), findsNothing);
      await press(tester, LogicalKeyboardKey.minus, control: true);
      await press(tester, LogicalKeyboardKey.numpad0, control: true);
      expect(stateOf(tester).config.zoomLevel, 0);
    });

    testWidgets('F11 asks the window to go full screen', (tester) async {
      await pumpApp(tester);
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('alembra/window'), (c) async {
        calls.add(c.method);
        return true;
      });
      addTearDown(
        () =>
            tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('alembra/window'), null),
      );
      await press(tester, LogicalKeyboardKey.f11);
      expect(calls, ['toggleFullScreen']);
    });

    testWidgets('Ctrl+Q asks the desktop app to quit', (tester) async {
      await pumpApp(tester);
      // The test binding cancels every exit request, so the app stays open.
      await press(tester, LogicalKeyboardKey.keyQ, control: true);
      expect(tester.takeException(), isNull);
      expect(find.text('Alembra'), findsWidgets);
    });

    testWidgets('Ctrl+3 focuses the composer and Ctrl+2 focuses Panel 2', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.digit3, control: true);
      final composer = tester.widget<TextField>(find.byKey(const Key('composer')));
      expect(composer.focusNode?.hasFocus, isTrue);
      await press(tester, LogicalKeyboardKey.digit2, control: true);
      expect(composer.focusNode?.hasFocus, isFalse);
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(find.ancestor(of: find.byWidget(focused.widget), matching: find.byType(ConversationTree)), findsOneWidget);
      // The keypad works too, and VS Code's Ctrl+1 and Ctrl+0 are not defaults.
      await press(tester, LogicalKeyboardKey.numpad3, control: true);
      expect(composer.focusNode?.hasFocus, isTrue);
      await press(tester, LogicalKeyboardKey.numpad2, control: true);
      expect(composer.focusNode?.hasFocus, isFalse);
      await press(tester, LogicalKeyboardKey.digit1, control: true);
      expect(composer.focusNode?.hasFocus, isFalse);
      await press(tester, LogicalKeyboardKey.digit3, control: true);
      await press(tester, LogicalKeyboardKey.digit0, control: true);
      expect(composer.focusNode?.hasFocus, isTrue);
    });

    testWidgets('Ctrl+Shift+F searches prompts and responses', (tester) async {
      await pumpApp(tester);
      await press(tester, LogicalKeyboardKey.keyF, control: true, shift: true);
      expect(find.text('Search prompts and responses'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('palette-input')), 'non-technical');
      await tester.pumpAndSettle();
      expect(find.textContaining('Explain DPO to an executive ·'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('EXPLAIN DPO TO AN EXECUTIVE'), findsOneWidget);
    });

    testWidgets('Ctrl+Tab switches to the previous conversation on release', (tester) async {
      await pumpApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(find.text('Recent conversations'), findsOneWidget);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('Recent conversations'), findsNothing);
      expect(find.text('QUARTERLY STRATEGY MEMO OUTLINE'), findsOneWidget);

      // Ctrl+Tab again goes back: the most recent is now the first conversation.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.text('STRUCTURING THE FLUTTER DATA LAYER'), findsOneWidget);
    });

    testWidgets('tooltips show the current key', (tester) async {
      await pumpApp(tester);
      // Panel 1 shows the key on a second line.
      expect(find.byTooltip('Settings\nCtrl+Shift+S'), findsOneWidget);
      expect(find.byTooltip('Model Library · Release 27.1\nCtrl+Shift+M'), findsOneWidget);
      expect(find.byTooltip('Roster Consultation · Release 27.1\nCtrl+Shift+C'), findsOneWidget);
      expect(find.byTooltip('Dataset · Release 27.1\nCtrl+Shift+D'), findsOneWidget);
      expect(find.byTooltip('Training Pipelines · Release 27.2\nCtrl+Shift+T'), findsOneWidget);
      expect(find.byTooltip('Account · Release 27.2\nCtrl+Shift+A'), findsOneWidget);
      // In a browser, where Chrome keeps Ctrl+Shift+C and Ctrl+Shift+T, Panel 1
      // shows the backup keys.
      appStateOf(tester).simulateWeb = true;
      appStateOf(tester).selectSection(appStateOf(tester).section); // rebuild
      await tester.pump();
      expect(find.byTooltip('Roster Consultation · Release 27.1\nCtrl+Shift+O'), findsOneWidget);
      expect(find.byTooltip('Training Pipelines · Release 27.2\nCtrl+Shift+R'), findsOneWidget);
      appStateOf(tester).simulateWeb = false;
      appStateOf(tester).selectSection(appStateOf(tester).section);
      await tester.pump();
      // Elsewhere the key follows the text, as in VS Code: the glyph beside
      // the Model Roster label.
      expect(find.byTooltip('Model Library (Ctrl+Shift+M)'), findsOneWidget);
      expect(find.byTooltip('Response 1 (Alt+1)'), findsOneWidget);
      // Consult says its key once there is a prompt to send.
      await tester.enterText(find.byKey(const Key('composer')), 'A question');
      await tester.pump();
      expect(find.byTooltip('Send to the Active Roster (Ctrl+Enter)'), findsOneWidget);
    });
  });
}

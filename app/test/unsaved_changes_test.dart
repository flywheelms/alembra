// Closing the app lists what is not saved, each a link to it (D118).

import 'dart:ui' show AppExitResponse;

import 'package:alembra/app.dart';
import 'package:alembra/domain/distillation.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/unsaved_changes_dialog.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Future<AppState> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AlembraApp(services: fastServices()));
  await tester.pumpAndSettle();
  return AppScope.of(tester.element(find.byType(Workbench)));
}

void main() {
  final dialog = find.byKey(const Key('unsaved-changes'));

  testWidgets('with nothing unsaved, the app closes without asking', (tester) async {
    await _open(tester);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(dialog, findsNothing);
  });

  testWidgets('closing lists each unsaved change by area; a link goes to it and keeps the app open', (tester) async {
    final state = await _open(tester);
    final turn = state.selectedTurn!;

    // A Refinement typed and not saved.
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('refinement-editor')), 'My better answer.');
    await tester.pump();
    // A prompt typed and not sent.
    await tester.enterText(find.byKey(const Key('composer')), 'What about Lisbon?');
    await tester.pump();
    // A Distillation Configuration change, and a model name that cannot be used.
    state.editDistillation((c) => c.texts[DistillationSection.taskDirective] = 'Distill in one paragraph.');
    final model = state.roster.first;
    state.unsavedModelNames[model.id] = '';
    // Leave the Consultation view: nothing typed is lost.
    state.setView(AppView.dataset);
    await tester.pumpAndSettle();

    final exit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(find.text('4 unsaved changes'), findsOneWidget);
    for (final area in ['modelInventory', 'consultations', 'distillationConfiguration']) {
      expect(find.byKey(ValueKey('unsaved-area-$area')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey('unsaved-area-datasets')), findsNothing, reason: 'only areas with changes');
    expect(find.text('My better answer.'), findsOneWidget);
    expect(find.text('What about Lisbon?'), findsOneWidget);
    expect(find.text('C3 Task Directive'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('unsaved-keep-working'))).autofocus,
      isTrue,
      reason: 'Enter keeps the app open',
    );

    // The help dialog explains what is saved and what is not.
    await tester.tap(find.byKey(const Key('unsaved-changes-help')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unsaved-changes-help-dialog')), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Following a link keeps the app open and goes to the change.
    await tester.tap(find.byKey(ValueKey('unsaved-refinement-${turn.id}')));
    await tester.pumpAndSettle();
    expect(await exit, AppExitResponse.cancel);
    expect(dialog, findsNothing);
    expect(state.view, AppView.consultation);
    expect(state.selectedTurn, turn);
    expect(
      tester.widget<TextField>(find.byKey(const ValueKey('refinement-editor'))).controller!.text,
      'My better answer.',
    );
    expect(tester.widget<TextField>(find.byKey(const Key('composer'))).controller!.text, 'What about Lisbon?');

    // Discard All & Exit discards every change, then closes.
    final again = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    expect(find.text('Discard All & Exit'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unsaved-discard-all')));
    await tester.pumpAndSettle();
    expect(await again, AppExitResponse.exit);
    expect(state.unsavedChanges, isEmpty);
    expect(state.distillationConfig.draft, isNull);
    expect((await state.services.config.load()).distillation.draft, isNull, reason: 'gone from this device too');
  });

  testWidgets('on the web, Discard All empties the editors and keeps the tab', (tester) async {
    final state = await _open(tester);
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('refinement-editor')), 'My better answer.');
    await tester.enterText(find.byKey(const Key('composer')), 'What about Lisbon?');
    await tester.pump();

    final context = tester.element(find.byType(Workbench));
    final shown = showUnsavedChangesDialog(context, state.unsavedChanges, leaving: UnsavedLeaving.stayed);
    await tester.pumpAndSettle();
    expect(find.text('Discard All'), findsOneWidget);
    await tester.tap(find.byKey(const Key('unsaved-discard-all')));
    await tester.pumpAndSettle();
    expect(await shown, isTrue);
    await state.discardAllUnsaved();
    await tester.pumpAndSettle();
    expect(state.unsavedChanges, isEmpty);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('refinement-editor'))).controller!.text, isEmpty);
    expect(tester.widget<TextField>(find.byKey(const Key('composer'))).controller!.text, isEmpty);
    expect(state.unsavedChanges, isEmpty, reason: 'emptying the editors leaves nothing unsaved');
  });

  testWidgets('each link opens its own place', (tester) async {
    final state = await _open(tester);
    state.editDistillation((c) => c.texts[DistillationSection.persona] = 'A careful editor.');
    final model = state.roster.last;
    state.unsavedModelNames[model.id] = '';

    var exit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('unsaved-distillation-draft')));
    await tester.pumpAndSettle();
    expect(await exit, AppExitResponse.cancel);
    expect(state.view, AppView.distillation);
    expect(state.distillationSection, DistillationSection.persona);

    exit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('unsaved-model-name-${model.id}')));
    await tester.pumpAndSettle();
    expect(await exit, AppExitResponse.cancel);
    expect(state.view, AppView.roster);
    expect(state.selectedModelId, model.id);

    // Keep working closes the list and the app stays open.
    exit = tester.binding.handleRequestAppExit();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unsaved-keep-working')));
    await tester.pumpAndSettle();
    expect(await exit, AppExitResponse.cancel);
  });

  test('a blank prompt is not an unsaved change', () {
    final state = AppState(fastServices());
    expect(state.unsavedChanges, isEmpty);
    state.composerDraft = '   ';
    expect(state.unsavedChanges, isEmpty, reason: 'blank is not a prompt');
  });
}

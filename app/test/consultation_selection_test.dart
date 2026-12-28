// Panel 3 shows a consultation only while Panel 2's tab lists it; otherwise it
// says no consultation is selected (docs/UX_Layout.md).

import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  final none = find.byKey(const Key('no-consultation'));
  final composer = find.byKey(const Key('composer'));

  testWidgets('it opens on a consultation the tab lists', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    expect(state.consultationsIn(state.collaborationTab), contains(state.selectedConversation));
    expect(state.shownConversation, state.selectedConversation);
    expect(none, findsNothing);
  });

  testWidgets('another tab that does not list it leaves Panel 3 blank, with no composer', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    final selected = state.selectedConversation!;
    state.showCollaborationTab(CollaborationTab.archived);
    await tester.pumpAndSettle();
    expect(none, findsOneWidget);
    expect(find.textContaining('No consultation selected.'), findsOneWidget);
    expect(composer, findsNothing, reason: 'nothing to send a prompt to');
    expect(find.text(selected.displayTitle), findsNothing);

    // Back on Active, it is shown again.
    state.showCollaborationTab(CollaborationTab.active);
    await tester.pumpAndSettle();
    expect(none, findsNothing);
    expect(composer, findsOneWidget);
  });

  testWidgets('pinning the selected one from Active leaves Panel 3 blank there', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    state.togglePin(state.selectedConversationId!);
    await tester.pumpAndSettle();
    expect(none, findsOneWidget);
    state.showCollaborationTab(CollaborationTab.pinned);
    await tester.pumpAndSettle();
    expect(none, findsNothing, reason: 'Pinned lists it');
  });

  testWidgets('New consultation from Pinned starts one there, pinned, and shows it', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    state.showCollaborationTab(CollaborationTab.pinned); // Pinned does not list the selected one
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-consultation')), findsOneWidget, reason: 'Pinned can start one');
    final before = state.conversations.length;
    final pinnedBefore = state.consultationsIn(CollaborationTab.pinned);
    await tester.tap(find.byKey(const Key('no-consultation-new')));
    await tester.pumpAndSettle();
    expect(state.conversations, hasLength(before + 1));
    final created = state.selectedConversation!;
    expect(state.collaborationTab, CollaborationTab.pinned);
    expect(state.consultationsIn(CollaborationTab.pinned), [...pinnedBefore, created], reason: 'at the end');
    expect(state.consultationsIn(CollaborationTab.active), isNot(contains(created)));
    expect(none, findsNothing);
    expect(composer, findsOneWidget);
  });

  testWidgets('New consultation from Active starts one in Active', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    await tester.tap(find.byKey(const Key('new-consultation')));
    await tester.pumpAndSettle();
    final created = state.selectedConversation!;
    expect(created.pinnedOrder, isNull);
    expect(state.collaborationTab, CollaborationTab.active);
    expect(state.consultationsIn(CollaborationTab.active), contains(created));
  });

  testWidgets('Archived offers no way to start a consultation', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    expect(find.byKey(const Key('new-consultation')), findsOneWidget, reason: 'Active can start one');
    state.showCollaborationTab(CollaborationTab.archived);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('new-consultation')), findsNothing);
    expect(find.byKey(const Key('no-consultation-new')), findsNothing);
    expect(find.text('No consultation selected.\nChoose one in the list.'), findsOneWidget);
    expect(state.canStartConsultation, isFalse);

    // Ctrl+N does nothing there either.
    final before = state.conversations.length;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.conversations, hasLength(before));
    expect(state.collaborationTab, CollaborationTab.archived);

    // Back on Active, Ctrl+N starts one.
    state.showCollaborationTab(CollaborationTab.active);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(state.conversations, hasLength(before + 1));
  });
}

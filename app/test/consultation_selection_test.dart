// Panel 3 shows a consultation only while Panel 2's tab lists it; otherwise it
// says no consultation is selected (docs/UX_Layout.md).

import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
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

  testWidgets('New consultation starts one, on Active, and shows it', (tester) async {
    await pumpApp(tester);
    final state = appStateOf(tester);
    state.showCollaborationTab(CollaborationTab.archived);
    await tester.pumpAndSettle();
    final before = state.conversations.length;
    await tester.tap(find.byKey(const Key('no-consultation-new')));
    await tester.pumpAndSettle();
    expect(state.conversations, hasLength(before + 1));
    expect(state.collaborationTab, CollaborationTab.active);
    expect(none, findsNothing);
    expect(composer, findsOneWidget);
  });
}

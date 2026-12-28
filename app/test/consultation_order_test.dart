// The order of Panel 2's tabs: Active and Archived by the last turn, newest
// first; Pinned in the order the user gives it, the only tab that can be
// reordered, kept across sessions and devices (docs/UX_Layout.md).

import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show waitForStreams;
import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

Future<AppState> stateOn(MockKnowledgeCloudService store) async {
  final state = AppState(fastServices(knowledgeCloud: store));
  await state.load();
  await state.checkAllHealth();
  return state;
}

/// Starts a consultation with one turn and returns its id.
Future<String> consult(AppState state, String prompt) async {
  state.newConversation();
  final id = state.selectedConversationId!;
  expect(state.sendPrompt(prompt), isNull);
  await waitForStreams(state);
  return id;
}

List<String> ids(AppState state, CollaborationTab tab) => [for (final c in state.consultationsIn(tab)) c.id];

void main() {
  test('Active lists by the last turn, newest first: a new turn moves one to the top', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final a = await consult(state, 'First question');
    final b = await consult(state, 'Second question');
    expect(ids(state, CollaborationTab.active).take(2), [b, a]);

    // Renaming is not a turn: the order stays.
    state.selectConversation(a);
    state.describeConsultation('Renamed');
    expect(ids(state, CollaborationTab.active).take(2), [b, a]);

    state.sendPrompt('A follow-up');
    await waitForStreams(state);
    expect(ids(state, CollaborationTab.active).take(2), [a, b]);
    final shown = state.consultationsIn(CollaborationTab.active);
    for (var i = 1; i < shown.length; i++) {
      expect(shown[i - 1].lastTurnAt.isBefore(shown[i].lastTurnAt), isFalse);
    }
  });

  test('Archived lists by the last turn, not by when each was archived', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final older = await consult(state, 'Older question');
    final newer = await consult(state, 'Newer question');
    state.archiveConsultation(newer);
    state.archiveConsultation(older); // archived last, but its turn is older
    final archived = ids(state, CollaborationTab.archived);
    expect(archived.indexOf(newer), lessThan(archived.indexOf(older)));
  });

  test('Pinned keeps the order the user gives it, in the next session too', () async {
    final store = MockKnowledgeCloudService();
    final state = await stateOn(store);
    final a = await consult(state, 'Pin me first');
    final b = await consult(state, 'Pin me second');
    final c = await consult(state, 'Pin me third');
    for (final id in [a, b, c]) {
      state.togglePin(id);
    }
    final before = ids(state, CollaborationTab.pinned);
    expect(before.sublist(before.length - 3), [a, b, c], reason: 'pinning adds at the end');

    // Move the last one to the top.
    state.reorderPinned(before.indexOf(c), 0);
    final after = ids(state, CollaborationTab.pinned);
    expect(after.first, c);
    expect(after.sublist(after.length - 2), [a, b]);
    // A new turn does not move a pinned consultation.
    state.selectConversation(a);
    state.sendPrompt('A follow-up');
    await waitForStreams(state);
    expect(ids(state, CollaborationTab.pinned), after);

    await Future<void>.delayed(Duration.zero);
    final next = await stateOn(store);
    expect(ids(next, CollaborationTab.pinned), after);
  });

  test('one started in Pinned stays in Pinned, in the next session too', () async {
    final store = MockKnowledgeCloudService();
    final state = await stateOn(store);
    state.setView(AppView.consultation);
    state.showCollaborationTab(CollaborationTab.pinned);
    state.newConversation();
    final id = state.selectedConversationId!;
    expect(state.sendPrompt('Pinned from the start'), isNull);
    await waitForStreams(state);
    expect(ids(state, CollaborationTab.pinned).last, id);
    expect(ids(state, CollaborationTab.active), isNot(contains(id)));

    await Future<void>.delayed(Duration.zero);
    final next = await stateOn(store);
    expect(ids(next, CollaborationTab.pinned).last, id);
    expect(ids(next, CollaborationTab.active), isNot(contains(id)));
  });

  test('Ctrl+N from another view starts one in Active', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    state.showCollaborationTab(CollaborationTab.pinned);
    state.setView(AppView.roster);
    state.newConversation();
    expect(state.selectedConversation!.pinnedOrder, isNull);
    expect(state.collaborationTab, CollaborationTab.active);
  });

  group('fractional order keys', () {
    test('a key between two neighbours, or past either end', () {
      expect(PinOrder.between(null, null), 0);
      expect(PinOrder.between(null, 2), 1);
      expect(PinOrder.between(2, null), 3);
      expect(PinOrder.between(1, 2), 1.5);
      expect(PinOrder.between(1, 1), isNull, reason: 'equal neighbours cannot be split');
      expect(PinOrder.between(1, 1 + 1e-16), isNull, reason: 'too close to tell apart');
      expect(PinOrder.after([]), 0);
      expect(PinOrder.after([0, 3.5, 2]), 4.5);
    });

    test('a move changes only the moved pin\'s key', () async {
      final store = MockKnowledgeCloudService();
      final state = await stateOn(store);
      // Three pins, then move the last between the first two.
      final a = await consult(state, 'One');
      final b = await consult(state, 'Two');
      final c = await consult(state, 'Three');
      for (final id in [a, b, c]) {
        state.togglePin(id);
      }
      final before = {for (final x in state.consultationsIn(CollaborationTab.pinned)) x.id: x.pinnedOrder};
      final order = ids(state, CollaborationTab.pinned);
      state.reorderPinned(order.indexOf(c), order.indexOf(a) + 1);
      final after = {for (final x in state.consultationsIn(CollaborationTab.pinned)) x.id: x.pinnedOrder};
      final changed = [
        for (final id in before.keys)
          if (before[id] != after[id]) id,
      ];
      expect(changed, [c]);
      expect(after[c]! > after[a]! && after[c]! < after[b]!, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect((await store.loadConsultation(c))!.pinnedOrder, after[c]);
    });

    test('keys too close to split are numbered afresh', () async {
      final state = await stateOn(MockKnowledgeCloudService());
      final a = await consult(state, 'One');
      final b = await consult(state, 'Two');
      final c = await consult(state, 'Three');
      for (final id in [a, b, c]) {
        state.togglePin(id);
      }
      // Two neighbours with the same key leave no room between them.
      final byId = {for (final x in state.conversations) x.id: x};
      byId[a]!.pinnedOrder = 100;
      byId[b]!.pinnedOrder = 100;
      byId[c]!.pinnedOrder = 101;
      final order = ids(state, CollaborationTab.pinned);
      state.reorderPinned(order.indexOf(c), order.indexOf(b));
      final keys = [for (final x in state.consultationsIn(CollaborationTab.pinned)) x.pinnedOrder!];
      expect(keys, [for (var i = 0; i < keys.length; i++) i.toDouble()]);
      expect(ids(state, CollaborationTab.pinned).indexOf(c), order.indexOf(b));
    });
  });

  test('a move to the same place, or out of range, changes nothing', () async {
    final state = await stateOn(MockKnowledgeCloudService());
    final before = ids(state, CollaborationTab.pinned);
    state.reorderPinned(0, 0);
    state.reorderPinned(99, 0);
    expect(ids(state, CollaborationTab.pinned), before);
  });

  group('Panel 2', () {
    Finder handles() => find.byWidgetPredicate((w) => w.key is ValueKey<String> && '${w.key}'.contains("'drag-"));

    testWidgets('only Pinned rows have a drag handle', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      expect(handles(), findsNothing, reason: 'Active follows the last turn');
      state.showCollaborationTab(CollaborationTab.archived);
      await tester.pumpAndSettle();
      expect(handles(), findsNothing);
      state.showCollaborationTab(CollaborationTab.pinned);
      await tester.pumpAndSettle();
      expect(handles(), findsNWidgets(state.consultationsIn(CollaborationTab.pinned).length));
    });

    testWidgets('dragging a pinned row by its handle reorders Pinned', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      // Two pinned consultations, collapsed so each row is one line.
      final active = state.consultationsIn(CollaborationTab.active).where(state.canPinOrArchive).take(2).toList();
      for (final c in active) {
        state.togglePin(c.id);
      }
      state.showCollaborationTab(CollaborationTab.pinned);
      await tester.pumpAndSettle();
      final before = ids(state, CollaborationTab.pinned);
      expect(before.length, greaterThanOrEqualTo(2));
      final last = before.last;

      final handle = find.byKey(Key('drag-$last'));
      final target = tester.getTopLeft(find.byKey(ValueKey('consultation-row-${before.first}')));
      final start = tester.getCenter(handle);
      final gesture = await tester.startGesture(start);
      await tester.pump(kPressTimeout);
      // Move in steps, as a mouse does, to above the first row.
      final distance = start.dy - target.dy + 10;
      for (var i = 1; i <= 10; i++) {
        await gesture.moveTo(start - Offset(0, distance * i / 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(ids(state, CollaborationTab.pinned).first, last);
    });
  });

  test('the order every consultation lists by is its last turn, or its creation', () {
    final c = Conversation(id: 'c', title: '', turns: [], createdAt: DateTime(2026, 12, 1));
    expect(c.lastTurnAt, DateTime(2026, 12, 1));
    c.turns.add(Turn(id: 't', prompt: 'Q', createdAt: DateTime(2026, 12, 5), responses: []));
    expect(c.lastTurnAt, DateTime(2026, 12, 5));
  });
}

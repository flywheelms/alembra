import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

/// Starts the app on [db], as a launch does, with [ollama] also in Ollama.
Future<AppState> _launch(MockFirestore db, {String? ollama}) async {
  final state = AppState(fastServices(firestore: db));
  if (ollama != null) {
    (state.services.onDevice as MockOnDeviceService).installed.add(
      InstalledModel(providerModelId: ollama, sizeBytes: 5400000000, modifiedAt: DateTime(2026, 12, 21)),
    );
  }
  await state.load();
  await state.checkDeviceReadiness();
  await state.refreshInstalled();
  return state;
}

void main() {
  test('a model added after a restart never takes a saved model\'s id', () async {
    final db = seededMockFirestore();
    final first = await _launch(db);
    final before = {for (final m in first.roster) m.id};
    expect(before.where((id) => id.startsWith('m1')), isNotEmpty, reason: 'the sync added models with new ids');

    // gemma2:9b is pulled outside Alembra, then the app starts again.
    final second = await _launch(db, ollama: 'gemma2:9b');
    final ids = [for (final m in second.roster) m.id];
    expect(ids.toSet().length, ids.length, reason: 'every id is used once');
    final gemma = second.roster.singleWhere((m) => m.providerModelId == 'gemma2:9b');
    expect(before, isNot(contains(gemma.id)));

    // Checking it in the Model Inventory checks it, and no other model.
    final inBar = {for (final m in second.roster) m.id: m.inRosterBar};
    expect(await second.addToBarIfReachable(gemma.id), isTrue);
    expect(gemma.inRosterBar, isTrue);
    for (final m in second.roster.where((m) => m != gemma)) {
      expect(m.inRosterBar, inBar[m.id], reason: m.name);
    }

    // Each keeps its own saved entry.
    final saved = await MockRosterRepository(firestore: db).loadRoster();
    expect(
      saved.map((m) => m.providerModelId),
      containsAll(['gemma2:9b', ...first.roster.map((m) => m.providerModelId).nonNulls]),
    );
  });

  test('a consultation started after a restart gets a new id', () async {
    final db = seededMockFirestore();
    final state = await _launch(db);
    final saved = {for (final c in state.conversations) c.id};
    state.newConversation();
    expect(saved, isNot(contains(state.selectedConversationId)));
  });
}

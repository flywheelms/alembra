import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

Future<AppState> loadedState(MockFirestore db) async {
  final state = AppState(fastServices(firestore: db));
  await state.load();
  return state;
}

void main() {
  test('every sample model round-trips through its Firestore document', () {
    for (final m in mockRoster()) {
      final doc = rosterModelToDoc(m, order: 0);
      expect(doc[RosterFields.llmType], m.llmType.name);
      final back = rosterModelFromDoc(m.id, doc);
      expect(rosterModelToDoc(back, order: 0), doc);
    }
  });

  test('LLM_type is stored under its canonical name and values', () {
    final db = seededMockFirestore();
    String type(String id) => db.get(FirestorePaths.rosterModel(mockUid, id))!['LLM_type']! as String;
    expect(type('claude'), 'frontierSaas');
    expect(type('alembra-personal'), 'personalKnowledgeCloud');
    expect(type('qwen-coder'), 'onDevice');
    expect(type('team-llm'), 'sharedKnowledgeCloud');
  });

  test('settings round-trip through their Firestore document', () {
    final config = AppConfig(
      isDataSteward: true,
      gatewayUrl: 'https://gateway.example',
      blindModeDefault: true,
      keybindings: {
        'sendPrompt': ['ctrl+enter'],
      },
      zoomLevel: -2,
      voiceInputSeconds: 30,
    );
    expect(appConfigToDoc(appConfigFromDoc(appConfigToDoc(config))), appConfigToDoc(config));
  });

  test('settings written before voice input read with the 10 second default', () {
    final doc = appConfigToDoc(AppConfig())..remove('voiceInputSeconds');
    expect(appConfigFromDoc(doc).voiceInputSeconds, 10);
  });

  test('settings have no product field, and one left by an older client is ignored', () {
    final doc = appConfigToDoc(AppConfig());
    expect(doc.containsKey('product'), isFalse);
    expect(appConfigToDoc(appConfigFromDoc({...doc, 'product': 'alembraPro'})), doc);
  });

  test('MockFirestore rejects data Firestore could not store and copies on read', () {
    final db = MockFirestore();
    expect(() => db.set('users/u/roster/x', {'when': DateTime(2026)}), throwsA(anything));
    expect(() => db.set('users/u/roster', {}), throwsArgumentError);
    db.set('users/u/roster/x', {'name': 'a'});
    db.get('users/u/roster/x')!['name'] = 'changed';
    expect(db.get('users/u/roster/x')!['name'], 'a');
    expect(db.list('users/u/roster').map((d) => d.$1), ['x']);
  });

  test('roster and settings changes are saved to Firestore and survive a reload', () async {
    final db = seededMockFirestore();
    final first = await loadedState(db);
    final order = first.roster.map((m) => m.id).toList();

    first.toggleActive('gemma-12b');
    first.updateModel(first.modelById('claude')!, (m) => m.temperature = 0.2);
    first.addModel('Mistral Large', LlmType.frontierSaas, 'Mistral via LiteLLM');
    await first.saveConfig(first.config.copy()..blindModeDefault = true);

    final second = await loadedState(db);
    expect(second.modelById('gemma-12b')!.active, isTrue);
    expect(second.modelById('claude')!.temperature, 0.2);
    expect(second.roster.map((m) => m.id), [...order, second.roster.last.id]);
    expect(second.roster.last.name, 'Mistral Large');
    expect(second.roster.last.llmType, LlmType.frontierSaas);
    expect(second.config.blindModeDefault, isTrue);
  });
}

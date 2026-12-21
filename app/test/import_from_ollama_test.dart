import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

MockOnDeviceService _mock(AppState s) => s.services.onDevice as MockOnDeviceService;

Future<void> _pumpFor(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

void main() {
  group('models already in Ollama', () {
    Future<AppState> ready() async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.refreshInstalled();
      return state;
    }

    test('lists only the models not in the Model Inventory for this device', () async {
      final state = await ready();
      expect(state.notInInventory.map((i) => i.providerModelId), ['phi4:14b']);
    });

    test('a model on another device does not count as in the inventory here', () async {
      final state = await ready();
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      _mock(state).installed.add(
        InstalledModel(providerModelId: laptop.providerModelId!, sizeBytes: 1, modifiedAt: DateTime(2026)),
      );
      await state.refreshInstalled();
      expect(state.notInInventory.map((i) => i.providerModelId), contains(laptop.providerModelId));
    });

    test('a Hugging Face model gets a readable name', () async {
      final state = await ready();
      _mock(state).installed.add(
        InstalledModel(
          providerModelId: 'hf.co/unsloth/phi-4-GGUF:Q6_K',
          sizeBytes: 12 * 1000000000,
          modifiedAt: DateTime(2026),
          quantization: 'Q6_K',
        ),
      );
      await state.refreshInstalled();
      final m = state.importInstalled(state.notInInventory.firstWhere((i) => i.providerModelId.startsWith('hf.co')));
      expect(m.name, 'Phi 4 (Q6_K)');
      expect(m.source, ModelSource.imported);
      expect(m.quantization, 'Q6_K');
      expect(m.fileSizeBytes, 12 * 1000000000);
      expect(m.deviceId, mockDeviceId);
    });

    test('a name already in the Model Inventory gets a number', () async {
      final state = await ready();
      state.addModel('phi4:14b', LlmType.frontierSaas, 'OpenAI');
      final m = state.importInstalled(state.notInInventory.single);
      expect(m.name, 'phi4:14b 2');
    });

    test('nothing can be listed while Ollama is down', () async {
      final state = await ready();
      _mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await state.checkDeviceReadiness();
      expect(state.installedHere, isNull);
      expect(state.notInInventory, isEmpty);
    });

    test('deleting one removes it from Ollama and from the list', () async {
      final state = await ready();
      expect(await state.deleteInstalled(state.notInInventory.single), isNull);
      expect(_mock(state).installed.map((i) => i.providerModelId), isNot(contains('phi4:14b')));
      expect(state.notInInventory, isEmpty);
    });

    test('a failed deletion says why and keeps it listed', () async {
      final state = await ready();
      final phi = state.notInInventory.single;
      _mock(state).localModelGatewayState = LocalModelGatewayState.stopped;
      expect(await state.deleteInstalled(phi), startsWith('The weights of phi4:14b could not be deleted'));
      _mock(state).localModelGatewayState = LocalModelGatewayState.running;
      await state.refreshInstalled();
      expect(state.notInInventory.map((i) => i.providerModelId), ['phi4:14b']);
    });

    test('a model being downloaded is not offered', () async {
      final state = await ready();
      state.pullModel('phi4:14b', name: 'Phi 4');
      expect(state.notInInventory, isEmpty);
      await state.cancelPull('Phi 4');
      expect(state.notInInventory, hasLength(1));
    });
  });

  testWidgets('the management page offers Add, which registers the model and offers the rosters', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester);
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-from-ollama')), findsOneWidget);
    expect(find.byKey(const ValueKey('importable-phi4:14b')), findsOneWidget);
    expect(find.textContaining('9.1 GB · Q4_K_M · 14.7B parameters'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('import-phi4:14b')));
    await _pumpFor(tester, 20);
    await tester.pumpAndSettle();
    final m = state.roster.singleWhere((m) => m.providerModelId == 'phi4:14b');
    expect(m.name, 'phi4:14b');
    expect(m.llmType, LlmType.onDevice);
    expect(m.source, ModelSource.imported);
    expect(m.quantization, 'Q4_K_M');
    expect(m.fileSizeBytes, 9100000000);
    expect(state.smokeTests[m.id]?.passed, isTrue);
    expect(find.byKey(const Key('install-offer')), findsOneWidget);

    // Back on the management page, nothing is left to import.
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('import-from-ollama')), findsNothing);

    // Removed from the Model Inventory, it is offered again.
    state.removeModel(m.id);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('importable-phi4:14b')), findsOneWidget);
  });

  testWidgets('the trash button deletes the model from this device after asking', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester);
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    final trash = find.byKey(const ValueKey('delete-installed-phi4:14b'));
    expect(trash, findsOneWidget);
    expect(
      tester.getCenter(trash).dx,
      greaterThan(tester.getCenter(find.byKey(const ValueKey('import-phi4:14b'))).dx),
      reason: 'to the right of Add',
    );

    // Cancel keeps it.
    await tester.tap(trash);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('delete-installed-dialog')), findsOneWidget);
    expect(find.textContaining('Frees 9.1 GB'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(_mock(state).installed.map((i) => i.providerModelId), contains('phi4:14b'));

    // Delete deletes it.
    await tester.tap(trash);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-installed')));
    await tester.pumpAndSettle();
    expect(_mock(state).installed.map((i) => i.providerModelId), isNot(contains('phi4:14b')));
    expect(find.text('Deleted phi4:14b from this device, freeing 9.1 GB.'), findsOneWidget);
    expect(find.byKey(const Key('import-from-ollama')), findsNothing);
    expect(state.roster.where((m) => m.providerModelId == 'phi4:14b'), isEmpty);
  });
}

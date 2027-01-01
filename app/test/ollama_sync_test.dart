import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

MockOnDeviceService _mock(AppState s) => s.services.onDevice as MockOnDeviceService;

const _qwenId = 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M';

void main() {
  group('the Model Library follows Ollama', () {
    Future<AppState> ready() async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.refreshInstalled();
      return state;
    }

    RosterModel? entryFor(AppState s, String id) =>
        s.roster.where((m) => m.providerModelId == id && !s.isOnOtherDevice(m)).firstOrNull;

    test('a model already in Ollama is added with what Ollama reports, without opening it', () async {
      final state = await ready();
      final selected = state.selectedModelId;
      final phi = entryFor(state, 'phi4:14b')!;
      expect(phi.name, 'phi4:14b');
      expect(phi.llmType, LlmType.onDevice);
      expect(phi.source, ModelSource.imported);
      expect(phi.quantization, 'Q4_K_M');
      expect(phi.fileSizeBytes, 9100000000);
      expect(phi.deviceId, mockDeviceId);
      expect(state.notInLibrary, isEmpty);
      expect(state.selectedModelId, selected);
      expect(state.installOffers, isEmpty);
      expect(state.smokeTests, isEmpty, reason: 'no model is loaded just to be added');
    });

    test('a model pulled outside Alembra shows up at the next scan, once', () async {
      final state = await ready();
      _mock(state).installed.add(
        InstalledModel(
          providerModelId: 'hf.co/unsloth/phi-4-GGUF:Q6_K',
          sizeBytes: 12 * 1000000000,
          modifiedAt: DateTime(2026),
          quantization: 'Q6_K',
        ),
      );
      await state.rescanOllama();
      await state.rescanOllama();
      final added = state.roster.where((m) => m.providerModelId == 'hf.co/unsloth/phi-4-GGUF:Q6_K');
      expect(added.map((m) => m.name), ['Phi 4 (Q6_K)']);
    });

    test('a name already in the Model Library gets a number', () async {
      final state = await ready();
      state.removeModel(entryFor(state, 'phi4:14b')!.id);
      state.addModel('phi4:14b', LlmType.frontierSaas, 'OpenAI');
      await state.rescanOllama();
      expect(entryFor(state, 'phi4:14b')!.name, 'phi4:14b 2');
    });

    test('a model on another device does not count as in the Model Library here', () async {
      final state = await ready();
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      _mock(state).installed.add(
        InstalledModel(providerModelId: laptop.providerModelId!, sizeBytes: 1, modifiedAt: DateTime(2026)),
      );
      await state.rescanOllama();
      expect(entryFor(state, laptop.providerModelId!), isNotNull);
      expect(state.modelById(laptop.id), isNotNull, reason: "the other device's entry stays");
    });

    group('a model with no device recorded', () {
      test('is claimed by the device whose Ollama has it, and saved', () async {
        final state = await ready();
        final phi = entryFor(state, 'phi4:14b')!
          ..deviceId = null
          ..deviceName = null;
        await state.rescanOllama();
        expect(phi.deviceId, mockDeviceId);
        expect(phi.deviceName, state.localModelGateway!.deviceName);
        final saved = (await state.services.roster.loadRoster()).firstWhere((m) => m.id == phi.id);
        expect(saved.deviceId, mockDeviceId, reason: 'so every other device sees whose it is');
        expect(state.roster.where((m) => m.providerModelId == 'phi4:14b'), hasLength(1), reason: 'not added again');
      });

      test('stays unrecorded on a device whose Ollama does not have it', () async {
        final state = await ready();
        final mistral = state.roster.firstWhere(state.isOnOtherDevice)
          ..deviceId = null
          ..deviceName = null;
        await state.rescanOllama();
        expect(mistral.deviceId, isNull, reason: 'the device that has it claims it');
      });

      test('two entries for the same weights: this device claims one', () async {
        final state = await ready();
        final phi = entryFor(state, 'phi4:14b')!
          ..deviceId = null
          ..deviceName = null;
        final twin = state.addModel('Phi twin', LlmType.onDevice, 'Ollama', providerModelId: 'phi4:14b', open: false)
          ..deviceId = null
          ..deviceName = null;
        await state.rescanOllama();
        expect([phi.deviceId, twin.deviceId], [mockDeviceId, null]);
      });

      test("once another device claimed it, this device's own copy gets its own entry", () async {
        final state = await ready();
        final phi = entryFor(state, 'phi4:14b')!
          ..deviceId = mockLaptopId
          ..deviceName = 'laptop';
        await state.rescanOllama();
        expect(state.isOnOtherDevice(phi), isTrue);
        final mine = entryFor(state, 'phi4:14b')!;
        expect(mine.id, isNot(phi.id));
        expect(mine.deviceId, mockDeviceId);
      });
    });

    test('a model being downloaded is not added twice', () async {
      final state = await ready();
      state.pullModel('gemma3:4b', name: 'Gemma 3 4B');
      _mock(
        state,
      ).installed.add(InstalledModel(providerModelId: 'gemma3:4b', sizeBytes: 1, modifiedAt: DateTime(2026)));
      await state.refreshInstalled();
      expect(state.roster.where((m) => m.providerModelId == 'gemma3:4b'), isEmpty);
      await state.cancelPull('Gemma 3 4B');
    });

    test('nothing is added while Ollama is down', () async {
      final state = await ready();
      _mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await state.checkDeviceReadiness();
      expect(state.installedHere, isNull);
      expect(state.notInLibrary, isEmpty);
      expect(state.roster.where(state.isMissingFromOllama), isEmpty, reason: 'unknown, not missing');
    });

    test('a model deleted outside Alembra stays, offline, until downloaded again', () async {
      final state = await ready();
      final qwen = state.modelById('qwen-coder')!..keepAlive = '-1';
      _mock(state).installed.removeWhere((i) => i.providerModelId == _qwenId);
      await state.rescanOllama();
      while (qwen.health == HealthStatus.checking) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(state.isMissingFromOllama(qwen), isTrue);
      expect(qwen.health, HealthStatus.offline);
      expect(qwen.inRosterBar, isFalse, reason: 'an offline model cannot be in the Model Roster');

      state.downloadAgain(qwen);
      expect(state.isMissingFromOllama(qwen), isFalse, reason: 'downloading');
      while (state.pulls.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      while (qwen.health == HealthStatus.checking) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(state.modelById('qwen-coder'), same(qwen));
      expect(qwen.keepAlive, '-1', reason: 'it keeps its settings');
      expect(state.isMissingFromOllama(qwen), isFalse);
      expect(qwen.health, HealthStatus.healthy);
      expect(state.roster.where((m) => m.providerModelId == _qwenId), hasLength(1));
    });
  });

  testWidgets('the management page has no Already in Ollama list: those models are in the Model Library', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester);
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    expect(find.text('Already in Ollama'), findsNothing);
    final phi = state.roster.singleWhere((m) => m.providerModelId == 'phi4:14b');
    expect(find.byKey(ValueKey('remove-${phi.id}')), findsOneWidget);
  });

  testWidgets('a model no longer in Ollama says so and offers Download again', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester)..setView(AppView.roster);
    await tester.pumpAndSettle();
    _mock(state).installed.removeWhere((i) => i.providerModelId == _qwenId);
    await state.rescanOllama();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('not-in-ollama-qwen-coder')), findsOneWidget);
    state.selectModel('qwen-coder');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('not-in-ollama')), findsOneWidget);
    expect(find.textContaining('Download again (18.6 GB)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('download-again')));
    for (var i = 0; i < 200 && state.pulls.isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('not-in-ollama')), findsNothing);
    expect(find.byKey(const ValueKey('not-in-ollama-qwen-coder')), findsNothing);
  });
}

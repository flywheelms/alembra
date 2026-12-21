import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

MockOnDeviceService _mock(AppState s) => s.services.onDevice as MockOnDeviceService;

const _qwenId = 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M';

bool _inOllama(AppState s, String id) => _mock(s).installed.any((i) => i.providerModelId == id);

void main() {
  group('removing an On Device model', () {
    Future<AppState> ready() async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.refreshInstalled();
      return state;
    }

    test('from Alembra only keeps the weights, so it can be imported again', () async {
      final state = await ready();
      state.toggleActive('qwen-coder');
      expect(await state.removeOnDeviceModel('qwen-coder', deleteWeights: false), isNull);
      expect(state.modelById('qwen-coder'), isNull);
      expect(state.activeRoster.map((m) => m.id), isNot(contains('qwen-coder')));
      expect(_inOllama(state, _qwenId), isTrue);
      expect(state.notInInventory.map((i) => i.providerModelId), contains(_qwenId));
    });

    test('deleting the weights removes them from Ollama', () async {
      final state = await ready();
      expect(await state.removeOnDeviceModel('qwen-coder', deleteWeights: true), isNull);
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isFalse);
      expect(state.notInInventory.map((i) => i.providerModelId), isNot(contains(_qwenId)));
    });

    test('weights another entry still uses are never deleted', () async {
      final state = await ready();
      final qwen = state.modelById('qwen-coder')!;
      final copy = state.addModel(
        'Qwen for reviews',
        LlmType.onDevice,
        'Ollama',
        providerModelId: _qwenId,
        fileSizeBytes: qwen.fileSizeBytes,
      );
      expect(state.whyWeightsStay(qwen), 'Qwen for reviews uses the same weights.');
      await state.removeOnDeviceModel('qwen-coder', deleteWeights: true);
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isTrue);
      // The last entry using them can delete them.
      expect(state.whyWeightsStay(copy), isNull);
    });

    test("a model on another device cannot delete that device's weights", () async {
      final state = await ready();
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      expect(state.whyWeightsStay(laptop), contains('delete them there'));
    });

    test('weights cannot be deleted while Ollama is down', () async {
      final state = await ready();
      _mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await state.checkDeviceReadiness();
      expect(state.whyWeightsStay(state.modelById('qwen-coder')!), startsWith('Ollama cannot be reached'));
      await state.removeOnDeviceModel('qwen-coder', deleteWeights: true);
      expect(_inOllama(state, _qwenId), isTrue);
    });
  });

  group('the remove dialog', () {
    Future<AppState> openRemove(WidgetTester tester, String id) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('remove-$id')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('remove-model-dialog')), findsOneWidget);
      return state;
    }

    testWidgets('offers both removals with the disk space each frees', (tester) async {
      await openRemove(tester, 'qwen-coder');
      expect(find.text('Remove from Alembra only'), findsOneWidget);
      expect(find.textContaining('Frees no disk space'), findsOneWidget);
      expect(find.text('Remove and delete the weights'), findsOneWidget);
      expect(find.textContaining('Frees 18.6 GB'), findsOneWidget);
      // Qwen is not being trained.
      expect(find.byKey(const Key('remove-training-warning')), findsNothing);
    });

    testWidgets('Remove and delete deletes the weights and says what it freed', (tester) async {
      final state = await openRemove(tester, 'qwen-coder');
      await tester.tap(find.byKey(const Key('remove-delete-weights')));
      await tester.pumpAndSettle();
      expect(find.text('Remove and delete'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-remove')));
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isFalse);
      expect(find.textContaining('deleted its weights, freeing 18.6 GB'), findsOneWidget);
    });

    testWidgets('Remove keeps the weights, and the model reappears under Already in Ollama', (tester) async {
      final state = await openRemove(tester, 'qwen-coder');
      await tester.tap(find.byKey(const Key('confirm-remove')));
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isTrue);
      expect(find.byKey(const ValueKey('importable-$_qwenId')), findsOneWidget);
    });

    testWidgets('warns first when the model is being trained', (tester) async {
      await openRemove(tester, 'gemma-12b');
      expect(find.byKey(const Key('remove-training-warning')), findsOneWidget);
      expect(find.textContaining('trained in batches (nightly)'), findsOneWidget);
    });

    testWidgets('a model on another device can only be removed from Alembra', (tester) async {
      final state = await openRemove(tester, 'mistral-small');
      final delete = tester.widget<RadioListTile<bool>>(find.byKey(const Key('remove-delete-weights')));
      expect(delete.enabled, isFalse);
      expect(find.textContaining('delete them there'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-remove')));
      await tester.pumpAndSettle();
      expect(state.modelById('mistral-small'), isNull);
    });
  });
}

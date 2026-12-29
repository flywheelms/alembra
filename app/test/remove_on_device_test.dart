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

    test('deletes its weights from Ollama, so the next scan does not add it again', () async {
      final state = await ready();
      state.toggleActive('qwen-coder');
      expect(state.removeDeletesWeights(state.modelById('qwen-coder')!), isTrue);
      expect(await state.removeOnDeviceModel('qwen-coder'), isNull);
      expect(state.modelById('qwen-coder'), isNull);
      expect(state.activeRoster.map((m) => m.id), isNot(contains('qwen-coder')));
      expect(_inOllama(state, _qwenId), isFalse);
      await state.rescanOllama();
      expect(state.roster.where((m) => m.providerModelId == _qwenId), isEmpty);
    });

    test('weights another entry still uses stay', () async {
      final state = await ready();
      final qwen = state.modelById('qwen-coder')!;
      final copy = state.addModel(
        'Qwen for reviews',
        LlmType.onDevice,
        'Ollama',
        providerModelId: _qwenId,
        fileSizeBytes: qwen.fileSizeBytes,
      );
      expect(state.removeDeletesWeights(qwen), isFalse);
      await state.removeOnDeviceModel('qwen-coder');
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isTrue);
      // The last entry using them deletes them.
      expect(state.removeDeletesWeights(copy), isTrue);
    });

    test("a model on another device removes only its entry, never that device's weights", () async {
      final state = await ready();
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      expect(state.removeDeletesWeights(laptop), isFalse);
      expect(await state.removeOnDeviceModel(laptop.id), isNull);
      expect(state.modelById(laptop.id), isNull);
    });

    test('cannot be done while Ollama is down, since its weights must go with it', () async {
      final state = await ready();
      _mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await state.checkDeviceReadiness();
      expect(state.whyCannotRemove(state.modelById('qwen-coder')!), startsWith('Its weights must be deleted'));
      expect(await state.removeOnDeviceModel('qwen-coder'), startsWith('Its weights must be deleted'));
      expect(state.modelById('qwen-coder'), isNotNull);
      expect(_inOllama(state, _qwenId), isTrue);
    });

    test('a model no longer in Ollama removes only its entry', () async {
      final state = await ready();
      _mock(state).installed.removeWhere((i) => i.providerModelId == _qwenId);
      await state.rescanOllama();
      final qwen = state.modelById('qwen-coder')!;
      expect(state.isMissingFromOllama(qwen), isTrue);
      expect(state.removeDeletesWeights(qwen), isFalse);
      expect(await state.removeOnDeviceModel('qwen-coder'), isNull);
      expect(state.modelById('qwen-coder'), isNull);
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

    testWidgets('says it deletes the weights and how much space that frees', (tester) async {
      await openRemove(tester, 'qwen-coder');
      expect(find.textContaining('Frees 18.6 GB by deleting its weights'), findsOneWidget);
      expect(find.text('Remove and delete'), findsOneWidget);
      expect(find.text('Remove from Alembra only'), findsNothing);
      // Qwen is not being trained.
      expect(find.byKey(const Key('remove-training-warning')), findsNothing);
    });

    testWidgets('Remove and delete deletes the weights and says what it freed', (tester) async {
      final state = await openRemove(tester, 'qwen-coder');
      await tester.tap(find.byKey(const Key('confirm-remove')));
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder'), isNull);
      expect(_inOllama(state, _qwenId), isFalse);
      expect(find.textContaining('deleted its weights, freeing 18.6 GB'), findsOneWidget);
    });

    testWidgets('Cancel keeps the model and its weights', (tester) async {
      final state = await openRemove(tester, 'qwen-coder');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder'), isNotNull);
      expect(_inOllama(state, _qwenId), isTrue);
    });

    testWidgets('warns first when the model is being trained', (tester) async {
      await openRemove(tester, 'gemma-12b');
      expect(find.byKey(const Key('remove-training-warning')), findsOneWidget);
      expect(find.textContaining('trained periodically (Daily at 2:00 AM)'), findsOneWidget);
    });

    testWidgets("a model on another device is removed without touching that device's weights", (tester) async {
      final state = await openRemove(tester, 'mistral-small');
      expect(find.textContaining('Its weights stay on laptop'), findsOneWidget);
      expect(find.text('Remove'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-remove')));
      await tester.pumpAndSettle();
      expect(state.modelById('mistral-small'), isNull);
    });
  });
}

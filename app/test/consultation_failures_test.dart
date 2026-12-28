import 'package:alembra/data/mock/mock_on_device.dart';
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

ModelResponse _qwenResponse(AppState s) => s.selectedTurn!.responses.firstWhere((r) => r.modelId == 'qwen-coder');

void main() {
  group('a failed response', () {
    Future<AppState> consult(ResponseFailure? failure) async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkAllHealth(); // Consult needs a healthy model
      await state.checkDeviceReadiness();
      state.simulateOnDeviceFailure(failure);
      expect(state.sendPrompt('Explain the repository pattern'), isNull);
      while (state.isStreaming) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      return state;
    }

    test('records why an On Device model failed, and the others still answer', () async {
      final state = await consult(ResponseFailure.outOfMemory);
      final qwen = _qwenResponse(state);
      expect(qwen.status, ResponseStatus.error);
      expect(qwen.failure, ResponseFailure.outOfMemory);
      expect(qwen.errorDetail, contains('more system memory'));
      final others = state.selectedTurn!.responses.where((r) => r != qwen);
      expect(others.every((r) => r.status != ResponseStatus.error || r.failure == null), isTrue);
      expect(others.any((r) => r.status == ResponseStatus.done), isTrue);
      // The Distillation Model still runs over what arrived.
      expect(state.selectedTurn!.summaryStatus, isNot(ResponseStatus.waiting));
    });

    test('timeouts and template errors are told apart', () async {
      expect(_qwenResponse(await consult(ResponseFailure.timeout)).failure, ResponseFailure.timeout);
      final template = _qwenResponse(await consult(ResponseFailure.template));
      expect(template.failure, ResponseFailure.template);
      // What streamed before the failure is kept.
      expect(template.text, isNotEmpty);
    });

    test('On Device models answer when no failure is simulated', () async {
      final state = await consult(null);
      expect(_qwenResponse(state).status, ResponseStatus.done);
    });

    test('a lower context window is one that fits the GPU', () async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkAllHealth(); // Consult needs a healthy model
      await state.checkDeviceReadiness();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final qwen = state.modelById('qwen-coder')!;
      state.setContextWindow(qwen, 128000);
      // 32768 tokens: 23.6 GB of 24 GB.
      expect(state.lowerContextWindowFor(qwen), 32768);
      state.setContextWindow(qwen, 4096);
      expect(state.lowerContextWindowFor(qwen), isNull);
    });

    test('the review build keeps the simulated failure', () async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkAllHealth(); // Consult needs a healthy model
      state.simulateOnDeviceFailure(ResponseFailure.timeout);
      expect(_mock(state).toJson()['onDeviceFailure'], 'timeout');
      _mock(state).resetToSample();
      expect(_mock(state).onDeviceFailure, isNull);
    });
  });

  group('the Model tab', () {
    Future<AppState> failIn(WidgetTester tester, ResponseFailure failure) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.simulateOnDeviceFailure(failure);
      state.setView(AppView.consultation);
      state.sendPrompt('Explain the repository pattern');
      await _pumpFor(tester, 400);
      await tester.pumpAndSettle();
      final index = state.selectedTurn!.responses.indexWhere((r) => r.modelId == 'qwen-coder');
      state.selectResponse(index);
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('out of memory: plain words, Lower the context window, Choose a smaller quantization', (tester) async {
      final state = await failIn(tester, ResponseFailure.outOfMemory);
      expect(find.byKey(const ValueKey('failure-outOfMemory')), findsOneWidget);
      expect(find.text('Not enough GPU memory'), findsOneWidget);
      expect(find.textContaining('needs about 23.6 GB at a context window of 32768 tokens'), findsOneWidget);
      expect(find.byKey(const Key('failure-detail')), findsOneWidget);

      await tester.tap(find.byKey(const Key('failure-lower-context')));
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder')!.contextWindow, 8192);

      await tester.tap(find.byKey(const Key('failure-smaller-quantization')));
      await _pumpFor(tester, 20);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-model-dialog')), findsOneWidget);
      expect(find.byKey(const ValueKey('quant-IQ4_XS')), findsOneWidget);
    });

    testWidgets('timeout: Run the Local Device Doctor', (tester) async {
      final state = await failIn(tester, ResponseFailure.timeout);
      expect(find.text('No answer in time'), findsOneWidget);
      await tester.tap(find.byKey(const Key('failure-doctor')));
      await tester.pumpAndSettle();
      expect(state.doctorOpen, isTrue);
    });

    testWidgets('template error: Run the smoke test', (tester) async {
      final state = await failIn(tester, ResponseFailure.template);
      expect(find.text('The answer did not stop cleanly'), findsOneWidget);
      await tester.tap(find.byKey(const Key('failure-smoke-test')));
      await _pumpFor(tester, 30);
      await tester.pumpAndSettle();
      expect(state.view, AppView.roster);
      expect(state.selectedModelId, 'qwen-coder');
      expect(state.smokeTests['qwen-coder'], isNotNull);
    });
  });
}

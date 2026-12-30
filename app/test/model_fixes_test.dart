// One-click fixes for failed models, Distillation Models whose context window
// can hold a Distillation, and On Device models started at the largest context
// window the GPU fits (D90).

import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

/// A state that knows this device's GPU and what Ollama reports of each model.
Future<AppState> deviceState() async {
  final state = AppState(fastServices());
  await state.load();
  await state.checkAllHealth();
  await state.checkDeviceReadiness();
  await Future<void>.delayed(const Duration(milliseconds: 5));
  return state;
}

Future<void> settle(AppState state) async {
  for (var i = 0; i < 500 && state.isStreaming; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

ModelResponse qwenOf(AppState s) => s.selectedTurn!.responses.firstWhere((r) => r.modelId == 'qwen-coder');

void main() {
  group('the Distillation Model picker', () {
    test('needs room for the instructions, the output budget and the responses', () async {
      final state = await deviceState();
      final needed = state.distillationContextNeeded;
      expect(needed, greaterThan(state.config.distillation.current.content.maxOutputTokens + 2048));
      expect(needed, greaterThan(8192));
      expect(needed, lessThan(32768));
    });

    test('leaves out a model whose context window cannot hold a Distillation', () async {
      final state = await deviceState();
      final personal = state.modelById('alembra-personal')!;
      expect(personal.contextWindow, 8192);
      expect(state.distillationCandidates, isNot(contains(personal)));
      state.setContextWindow(personal, 32768);
      expect(state.distillationCandidates, contains(personal));
    });

    test('keeps an On Device model whose window can grow on the GPU', () async {
      final state = await deviceState();
      final gemma = state.modelById('gemma-12b')!;
      expect(gemma.contextWindow, 8192);
      expect(state.reachableContextWindow(gemma), 32768);
      expect(state.distillationCandidates, contains(gemma));
    });

    test('picking an On Device model grows a window too small for the turn', () async {
      final state = await deviceState();
      state.newConversation();
      state.sendPrompt('Explain the repository pattern');
      await settle(state);
      final turn = state.selectedTurn!;
      final gemma = state.modelById('gemma-12b')!;
      state.setContextWindow(gemma, 4096);
      state.setDistillationModel(turn, gemma.id);
      expect(gemma.contextWindow, greaterThanOrEqualTo(state.distillationTokensFor(turn)));
      // The user's choice stays theirs: only grown as far as the turn needs.
      expect(gemma.contextWindowChosen, isTrue);
    });
  });

  group('the context window', () {
    test('starts at the largest the GPU fits when the model is put to work', () async {
      final state = await deviceState();
      final gemma = state.modelById('gemma-12b')!;
      if (gemma.active) state.toggleActive(gemma.id);
      state.toggleActive(gemma.id);
      // 128000 tokens needs about 26.7 GB of the 24 GB GPU; 32768 fits.
      expect(gemma.contextWindow, 32768);
      expect(gemma.contextWindowChosen, isFalse);
    });

    test('keeps a window the user chose, until they fit the GPU again', () async {
      final state = await deviceState();
      final gemma = state.modelById('gemma-12b')!;
      state.setContextWindow(gemma, 4096);
      expect(gemma.contextWindowChosen, isTrue);
      if (gemma.active) state.toggleActive(gemma.id);
      state.toggleActive(gemma.id);
      expect(gemma.contextWindow, 4096);
      state.useLargestContextWindow(gemma);
      expect(gemma.contextWindow, 32768);
      expect(gemma.contextWindowChosen, isFalse);
    });

    test('offers windows up to the longest context Ollama reports', () async {
      final state = await deviceState();
      final phi = state.addModel(
        'Phi 4',
        LlmType.onDevice,
        'Ollama',
        providerModelId: 'phi4:14b',
        fileSizeBytes: 9100000000,
        open: false,
      );
      expect(state.maxContextWindowOf(phi), 16384);
      expect(state.contextWindowOptionsFor(phi), [4096, 8192, 16384]);
      expect(state.largestContextWindowFor(phi), 16384);
    });

    test('is left alone for a model that does not run on this GPU', () async {
      final state = await deviceState();
      final claude = state.modelById('claude')!;
      expect(state.largestContextWindowFor(claude), isNull);
      state.fitContextWindow(claude);
      expect(claude.contextWindow, 200000);
    });
  });

  group('a failed response', () {
    test('Try again asks the model again and distills the turn again', () async {
      final state = await deviceState();
      state.simulateOnDeviceFailure(ResponseFailure.outOfMemory);
      state.sendPrompt('Explain the repository pattern');
      await settle(state);
      final turn = state.selectedTurn!;
      final qwen = qwenOf(state);
      expect(qwen.status, ResponseStatus.error);
      expect(state.canRetryResponse(qwen), isTrue);

      state.simulateOnDeviceFailure(null);
      state.retryResponse(turn, qwen);
      expect(qwen.failure, isNull);
      expect(turn.summaryStatus, isNot(ResponseStatus.error));
      await settle(state);
      expect(qwen.status, ResponseStatus.done);
      expect(qwen.text, isNotEmpty);
      expect(turn.summaryStatus, ResponseStatus.done);
    });

    test('Offline Lock keeps a network model from being tried again', () async {
      final state = await deviceState();
      state.sendPrompt('Explain the repository pattern');
      await settle(state);
      final response = state.selectedTurn!.responses.firstWhere(
        (r) => state.modelById(r.modelId)!.llmType != LlmType.onDevice,
      );
      response.status = ResponseStatus.error;
      expect(state.canRetryResponse(response), isTrue);
      state.toggleOfflineLock();
      expect(state.canRetryResponse(response), isFalse);
    });
  });

  group('a failed Distillation', () {
    test('with no healthy model, records that none can distill', () async {
      final state = await deviceState();
      state.sendPrompt('Explain the repository pattern');
      await settle(state);
      final turn = state.selectedTurn!..summaryStatus = ResponseStatus.error;
      for (final m in state.roster) {
        m.health = HealthStatus.unreachable;
      }
      state.retryDistillation(turn);
      expect(turn.summaryStatus, ResponseStatus.error);
      expect(turn.summaryFailure, DistillationFailure.noModel);
    });

    test('a larger context window for an On Device model when the GPU has room', () async {
      final state = await deviceState();
      state.sendPrompt('Explain the repository pattern');
      await settle(state);
      final turn = state.selectedTurn!;
      final qwen = state.modelById('qwen-coder')!;
      state.setContextWindow(qwen, 4096);
      expect(state.distillationContextWindowFor(qwen, turn), greaterThanOrEqualTo(state.distillationTokensFor(turn)));
      turn
        ..summaryModelId = qwen.id
        ..summaryStatus = ResponseStatus.error
        ..summaryFailure = DistillationFailure.overflow;
      state.enlargeContextWindowAndDistill(turn);
      expect(qwen.contextWindow, greaterThanOrEqualTo(state.distillationTokensFor(turn)));
      await settle(state);
      expect(turn.summaryStatus, ResponseStatus.done);
    });
  });

  group('the fixes on screen', () {
    testWidgets('a failed response offers Try again', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.simulateOnDeviceFailure(ResponseFailure.timeout);
      state.setView(AppView.consultation);
      state.sendPrompt('Explain the repository pattern');
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();
      state.selectResponse(state.selectedTurn!.responses.indexOf(qwenOf(state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('failure-retry')), findsOneWidget);
      state.simulateOnDeviceFailure(null);
      await tester.tap(find.byKey(const Key('failure-retry')));
      for (var i = 0; i < 400; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();
      expect(qwenOf(state).status, ResponseStatus.done);
      expect(find.byKey(const Key('failure-retry')), findsNothing);
    });

    testWidgets('a timed-out Distillation offers Try again and other models', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      await tester.tap(find.byKey(const ValueKey('section-summary')));
      await tester.pumpAndSettle();
      final turn = state.selectedTurn!;
      turn
        ..summaryStatus = ResponseStatus.error
        ..summaryFailure = DistillationFailure.timeout
        ..summaryError = 'It did not finish in time.';
      state.setView(AppView.consultation);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('distillation-fixes')), findsOneWidget);
      expect(find.byKey(const Key('distillation-fix-retry')), findsOneWidget);
      expect(find.byKey(const Key('distillation-fix-context')), findsNothing);
      final other = state.otherDistillationModelsFor(turn).first;
      expect(find.byKey(ValueKey('distillation-fix-model-${other.id}')), findsOneWidget);
      await tester.tap(find.byKey(const Key('distillation-fix-retry')));
      await tester.pump();
      expect(turn.summaryStatus, isNot(ResponseStatus.error));
      for (var i = 0; i < 400 && turn.summaryStatus != ResponseStatus.done; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();
      expect(turn.summaryStatus, ResponseStatus.done);
    });

    testWidgets('no model to distill opens Models', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1200));
      final state = appStateOf(tester);
      await tester.tap(find.byKey(const ValueKey('section-summary')));
      await tester.pumpAndSettle();
      state.selectedTurn!
        ..summaryStatus = ResponseStatus.error
        ..summaryFailure = DistillationFailure.noModel
        ..summaryError = 'No model can distill this turn.';
      state.setView(AppView.consultation);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('distillation-fix-models')));
      await tester.pumpAndSettle();
      expect(state.view, AppView.roster);
    });
  });
}

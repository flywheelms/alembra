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

void main() {
  group('validate', () {
    test('checks presence, streaming, a clean stop, a complete answer, metrics and capabilities', () async {
      final s = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
      final r = await s.validate('hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M');
      expect(r.present, isTrue);
      expect(r.streamed, isTrue);
      expect(r.cleanStop, isTrue);
      expect(r.complete, isTrue);
      expect(r.passed, isTrue);
      expect(r.loadTime, isNotNull);
      expect(r.timeToFirstToken, isNotNull);
      expect(r.tokensPerSecond, greaterThan(0));
      expect(r.residentVramGb, greaterThan(0));
      expect(r.capabilities, containsAll(['completion', 'tools']));
    });

    test('a model not in Ollama fails without running the prompt', () async {
      final s = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
      final r = await s.validate('nothing:1b');
      expect(r.present, isFalse);
      expect(r.passed, isFalse);
      expect(r.error, isNotNull);
    });

    test('an answer that does not stop fails the test', () async {
      final s = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1))..failSmokeTest = true;
      final r = await s.validate('llama4:8b');
      expect(r.present, isTrue);
      expect(r.cleanStop, isFalse);
      expect(r.complete, isFalse);
      expect(r.passed, isFalse);
      expect(r.error, contains('chat template'));
    });
  });

  group('Test connection', () {
    test('runs the smoke test on an On Device model', () async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      final qwen = state.modelById('qwen-coder')!;
      await state.testModel(qwen);
      expect(qwen.health, HealthStatus.healthy);
      expect(state.smokeTests[qwen.id]?.passed, isTrue);
      expect(state.smokeTesting, isEmpty);
    });

    test('does not run it for other categories or other devices', () async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.testModel(state.modelById('claude')!);
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      await state.testModel(laptop);
      expect(state.smokeTests, isEmpty);
    });
  });

  group('the detail pane', () {
    Future<AppState> openQwen(WidgetTester tester) async {
      await pumpApp(tester, size: const Size(1600, 2200));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.setView(AppView.roster);
      state.selectModel('qwen-coder');
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('shows results, marked with the time of the test', (tester) async {
      final state = await openQwen(tester);
      expect(find.textContaining('Not tested yet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('test-connection')));
      for (var i = 0; i < 200 && state.smokeTesting.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(find.text('Running a short test prompt…'), findsOneWidget);
      await _pumpFor(tester, 200);
      await tester.pumpAndSettle();

      expect(find.textContaining(RegExp(r'^Passed · tested just now \(\d\d:\d\d\)$')), findsOneWidget);
      for (final label in ['In Ollama', 'Streams its answer', 'Stops cleanly (chat template)', 'Complete answer']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      for (final label in ['Load time', 'Time to first token', 'Tokens per second', 'GPU memory in use']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      final caps = find.byKey(const Key('test-capabilities'));
      for (final c in ['Chat', 'Tools', 'Vision', 'Thinking']) {
        expect(
          find.descendant(of: caps, matching: find.text(c)),
          findsOneWidget,
          reason: c,
        );
      }
    });

    testWidgets('Test loads the model, tests it and leaves it loaded as its setting says', (tester) async {
      final state = await openQwen(tester);
      final qwen = state.modelById('qwen-coder')!;
      await state.setLoaded(qwen, load: false);
      qwen.keepAlive = '-1';
      await tester.pumpAndSettle();
      expect(state.loadedOf(qwen), isNull);

      await tester.tap(find.byKey(const Key('run-test')));
      for (var i = 0; i < 200 && state.smokeTesting.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      // The button waits while the test runs.
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('run-test'))).onPressed, isNull);
      await _pumpFor(tester, 200);
      await tester.pumpAndSettle();

      expect(state.smokeTests[qwen.id]?.passed, isTrue);
      final loaded = state.loadedOf(qwen);
      expect(loaded, isNotNull, reason: 'left loaded');
      expect(loaded!.expiresAt, isNull, reason: 'kept loaded, as Keep loaded when idle says');
      expect(find.text('Loaded · ${loaded.vramGb.toStringAsFixed(1)} GB'), findsOneWidget);
    });

    testWidgets('Test cannot run for a model on another device', (tester) async {
      final state = await openQwen(tester);
      state.selectModel(state.roster.firstWhere(state.isOnOtherDevice).id);
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(find.byKey(const Key('run-test'))).onPressed, isNull);
    });

    testWidgets('a failed test says why', (tester) async {
      final state = await openQwen(tester);
      _mock(state).failSmokeTest = true;
      await tester.tap(find.byKey(const Key('test-connection')));
      await _pumpFor(tester, 20);
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'^Failed · tested')), findsOneWidget);
      expect(find.byKey(const Key('test-error')), findsOneWidget);
      expect(find.textContaining('chat template may be wrong'), findsOneWidget);
    });
  });

  test('the simulator switches the smoke test and the review build keeps it', () async {
    final state = AppState(fastServices());
    await state.load();
    state.simulateSmokeTestFailure(true);
    expect(_mock(state).failSmokeTest, isTrue);
    expect(_mock(state).toJson()['failSmokeTest'], isTrue);
    _mock(state).resetToSample();
    expect(_mock(state).failSmokeTest, isFalse);
  });
}

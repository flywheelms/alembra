import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

MockOnDeviceService _mock(AppState s) => s.services.onDevice as MockOnDeviceService;

const _qwenId = 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M';
const _gemmaId = 'hf.co/bartowski/google_gemma-3-12b-it-GGUF:Q5_K_M';

Future<void> _pumpFor(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

void main() {
  group('loaded models', () {
    Future<AppState> ready() async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.refreshLoaded();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      return state;
    }

    test('Load now keeps it as long as Keep loaded when idle says (step B8)', () async {
      final state = await ready();
      final gemma = state.modelById('gemma-12b')!;
      gemma.keepAlive = '-1';
      await state.setLoaded(gemma, load: true);
      expect(state.loadedOf(gemma), isNotNull);
      expect(state.loadedOf(gemma)!.expiresAt, isNull, reason: 'kept loaded');

      await state.setLoaded(gemma, load: false);
      gemma.keepAlive = '30m';
      final before = DateTime.now();
      await state.setLoaded(gemma, load: true);
      final expires = state.loadedOf(gemma)!.expiresAt!;
      expect(expires.difference(before).inMinutes, inInclusiveRange(29, 30));

      // Unload after each answer would unload it at once: Ollama's default.
      await state.setLoaded(gemma, load: false);
      gemma.keepAlive = '0';
      await state.setLoaded(gemma, load: true);
      expect(state.loadedOf(gemma)!.expiresAt!.difference(DateTime.now()).inMinutes, inInclusiveRange(4, 5));
    });

    test("each On Device model's line shows its size on disk and the GPU memory it needs", () async {
      final state = await ready();
      final qwen = state.modelById('qwen-coder')!;
      final gpu = state.estimatedVramOf(qwen)!.toStringAsFixed(1);
      expect(state.onDeviceSizes(qwen), '18.6 GB · $gpu GB GPU memory');
      // Qwen is loaded in the sample Ollama: the management page says so.
      expect(state.onDeviceSizes(qwen, loaded: true), '18.6 GB · $gpu GB GPU memory · loaded · 19.8 GB');
      expect(state.onDeviceSizes(state.modelById('claude')!), isNull);
    });

    test('the GPU memory line says what is needed, what is loaded, and the GPU', () async {
      final state = await ready();
      expect(
        state.gpuMemorySummary,
        '${state.inventoryVramGb.toStringAsFixed(1)} GB needed by your On Device Knowledge Cloud models'
        ' · 19.8 GB loaded in Ollama now · 24.0 GB on this GPU',
      );

      // Nothing in the Model Inventory needs memory, though a model is loaded.
      for (final m in [...state.roster.where((m) => m.llmType == LlmType.onDevice)]) {
        state.removeModel(m.id);
      }
      expect(
        state.gpuMemorySummary,
        startsWith('0.0 GB needed by your On Device Knowledge Cloud models · 19.8 GB loaded'),
      );
    });

    test('the GPU memory line without a GPU, with shared memory, and before the hardware is known', () async {
      final state = await ready();
      final needed = '${state.inventoryVramGb.toStringAsFixed(1)} GB needed by your On Device Knowledge Cloud models';
      state.hardwareHere = const HardwareProfile(os: 'linux', arch: 'x86_64', cpuCores: 8, ramGb: 32, diskFreeGb: 100);
      expect(state.gpuMemorySummary, '$needed · 19.8 GB loaded in Ollama now · no GPU: models run in system memory');
      state.hardwareHere = const HardwareProfile(
        os: 'macos',
        arch: 'arm64',
        cpuCores: 12,
        ramGb: 32,
        diskFreeGb: 100,
        gpuName: 'Apple M4 Pro',
        unifiedMemory: true,
      );
      expect(state.gpuMemorySummary, '$needed · 19.8 GB loaded in Ollama now · 24.0 GB usable of shared memory');
      state.hardwareHere = null;
      state.loadedHere = null;
      expect(state.gpuMemorySummary, needed);
    });

    test('lists what Ollama has loaded and the GPU memory in use', () async {
      final state = await ready();
      expect(state.loadedHere!.map((l) => l.providerModelId), [_qwenId]);
      expect(state.residentVramGb, closeTo(19.8, 0.01));
      expect(state.gpuTotalGb, 24);
      expect(state.loadedOf(state.modelById('qwen-coder')!), isNotNull);
      expect(state.loadedOf(state.modelById('gemma-12b')!), isNull);
    });

    test('Load now and Unload now', () async {
      final state = await ready();
      final gemma = state.modelById('gemma-12b')!;
      await state.setLoaded(gemma, load: true);
      expect(state.loadedOf(gemma), isNotNull);
      expect(state.residentVramGb, greaterThan(19.8));
      await state.setLoaded(gemma, load: false);
      expect(state.loadedOf(gemma), isNull);
      expect(state.loadingModels, isEmpty);
    });

    test('nothing is listed while Ollama is down', () async {
      final state = await ready();
      _mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await state.checkDeviceReadiness();
      expect(state.loadedHere, isNull);
    });

    test('models that need more GPU memory together than the GPU has take turns', () async {
      final state = await ready();
      // Qwen alone (23.6 GB at 32k tokens) fits a 24 GB GPU.
      expect(state.onDeviceModelsTakeTurns, isFalse);
      state.toggleActive('gemma-12b');
      expect(state.consultRosterVramGb, greaterThan(24));
      expect(state.onDeviceModelsTakeTurns, isTrue);
      // A shorter context window for Qwen is not enough: 21.2 + 11.0 GB.
      state.setContextWindow(state.modelById('qwen-coder')!, 8192);
      expect(state.onDeviceModelsTakeTurns, isTrue);
      state.toggleActive('gemma-12b');
      expect(state.onDeviceModelsTakeTurns, isFalse);
    });
  });

  group('the UI', () {
    Future<AppState> start(WidgetTester tester) async {
      await pumpApp(tester, size: const Size(1600, 1800));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('the status bar shows resident GPU memory out of the total', (tester) async {
      await start(tester);
      expect(find.text('GPU 19.8 / 24 GB'), findsOneWidget);
    });

    testWidgets('the GPU dialog lists what is loaded, each with Unload', (tester) async {
      final state = await start(tester);
      await tester.tap(find.byKey(const Key('gpu-status')));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('loaded-$_qwenId'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('Qwen3 Coder 30B')), findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.textContaining(RegExp(r'^19\.8 GB · unloads in \d min if idle$'))),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('unload-$_qwenId')));
      await tester.pumpAndSettle();
      expect(state.loadedHere, isEmpty);
      expect(find.text('No model is loaded.'), findsOneWidget);
    });

    testWidgets('the detail pane loads and unloads the model', (tester) async {
      final state = await start(tester);
      state.setView(AppView.roster);
      state.selectModel('gemma-12b');
      await tester.pumpAndSettle();
      expect(find.text('Not loaded'), findsOneWidget);
      await tester.tap(find.byKey(const Key('load-now')));
      await _pumpFor(tester, 10);
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp(r'^Loaded · \d+\.\d GB$')), findsOneWidget);
      expect(state.loadedHere!.map((l) => l.providerModelId), contains(_gemmaId));
      // Loaded on request, it unloads after Ollama's idle time.
      expect(state.loadedHere!.firstWhere((l) => l.providerModelId == _gemmaId).expiresAt, isNotNull);
      await tester.tap(find.byKey(const Key('unload-now')));
      await tester.pumpAndSettle();
      expect(find.text('Not loaded'), findsOneWidget);
    });

    testWidgets('the composer warns when the models must take turns on the GPU', (tester) async {
      final state = await start(tester);
      state.setView(AppView.consultation);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gpu-turns-warning')), findsNothing);
      state.toggleActive('gemma-12b');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gpu-turns-warning')), findsOneWidget);
      expect(find.text(onDeviceTakeTurnsMessage), findsOneWidget);
    });
  });

  testWidgets('both model lists show the size and GPU memory of On Device models', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester)..setView(AppView.roster);
    await tester.pumpAndSettle();
    final gemma = state.modelById('gemma-12b')!;
    final sizes = state.onDeviceSizes(gemma)!;
    expect(sizes, startsWith('8.4 GB · '));
    expect(find.text(sizes), findsOneWidget, reason: 'the Model Inventory');
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    expect(find.text('Ollama · Q5_K_M · $sizes'), findsOneWidget, reason: 'the management page');
  });
}

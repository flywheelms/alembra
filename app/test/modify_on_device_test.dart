import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

const _gb = 1000000000;

const _gpu24 = HardwareProfile(
  os: 'linux',
  arch: 'x86_64',
  cpuCores: 16,
  ramGb: 64,
  diskFreeGb: 500,
  gpuName: 'GPU',
  vramTotalGb: 24,
);

void main() {
  group('estimated GPU memory and the context window', () {
    test('the heuristic is unchanged up to 8192 tokens and grows beyond', () {
      expect(estimatedVramGb(10 * _gb), closeTo(12, 0.001));
      expect(estimatedVramGb(10 * _gb, contextWindow: 4096), closeTo(12, 0.001));
      expect(estimatedVramGb(10 * _gb, contextWindow: 32768), closeTo(18, 0.001));
    });

    test("a known KV cache per token counts the model's own cache", () {
      // Buffers: 10% of 18 GB; KV: 100 kB × 32768 tokens.
      expect(
        estimatedVramGb(18 * _gb, contextWindow: 32768, kvBytesPerToken: 100000),
        closeTo(18 + 1.8 + 3.2768, 0.001),
      );
      // Buffers are at least 1.5 GB.
      expect(estimatedVramGb(4 * _gb, contextWindow: 0, kvBytesPerToken: 100000), closeTo(5.5, 0.001));
      expect(fitFor(18 * _gb, _gpu24, contextWindow: 32768, kvBytesPerToken: 100000), FitStatus.tight);
      expect(fitFor(18 * _gb, _gpu24, contextWindow: 131072, kvBytesPerToken: 100000), FitStatus.tooLarge);
    });

    test('changing the context window updates the saved estimate', () async {
      final state = AppState(fastServices());
      await state.load();
      await state.checkDeviceReadiness();
      await state.refreshInstalled();
      final qwen = state.modelById('qwen-coder')!;
      expect(state.kvBytesPerTokenOf(qwen), 98304);
      state.setContextWindow(qwen, 128000);
      expect(qwen.contextWindow, 128000);
      expect(qwen.vramGb, closeTo(18.557 + 1.856 + 98304 * 128000 / _gb, 0.1));
      state.setContextWindow(qwen, 8192);
      expect(qwen.vramGb, closeTo(21.2, 0.1));
    });
  });

  group('renaming', () {
    test('a name must be new and not empty', () async {
      final state = AppState(fastServices());
      await state.load();
      final qwen = state.modelById('qwen-coder')!;
      expect(state.modelNameError(qwen, ' '), 'Give the model a name.');
      expect(state.modelNameError(qwen, state.modelById('gemma-12b')?.name ?? 'Claude'), isNotNull);
      expect(state.modelNameError(qwen, qwen.name), isNull);
      expect(state.renameModel(qwen, '  Coder  '), isTrue);
      expect(qwen.name, 'Coder');
      expect(state.renameModel(qwen, 'Claude'), isFalse);
      expect(qwen.name, 'Coder');
    });

    test('the new name is saved', () async {
      final services = fastServices();
      final state = AppState(services);
      await state.load();
      state.renameModel(state.modelById('qwen-coder')!, 'Coder');
      final saved = await services.roster.loadRoster();
      expect(saved.firstWhere((m) => m.id == 'qwen-coder').name, 'Coder');
    });
  });

  group('the detail pane of an On Device model', () {
    Future<AppState> openQwen(WidgetTester tester) async {
      await pumpApp(tester, size: const Size(1600, 1600));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.setView(AppView.roster);
      state.selectModel('qwen-coder');
      await tester.pumpAndSettle();
      return state;
    }

    testWidgets('shows where it came from, its file, license and device', (tester) async {
      await openQwen(tester);
      expect(find.text('On Device'), findsOneWidget);
      expect(find.text('Hugging Face'), findsOneWidget);
      expect(find.text('hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M'), findsOneWidget);
      expect(find.text('Q4_K_M'), findsOneWidget);
      expect(find.text('18.6 GB'), findsOneWidget);
      expect(find.text('Apache 2.0'), findsOneWidget);
      expect(find.text('$mockDeviceName (this device)'), findsOneWidget);
    });

    testWidgets('renames it as it is typed, refusing names in use', (tester) async {
      final state = await openQwen(tester);
      final qwen = state.modelById('qwen-coder')!;
      await tester.enterText(find.byKey(const Key('model-name')), 'Coder');
      await tester.pumpAndSettle();
      expect(qwen.name, 'Coder');
      expect(find.text('Coder'), findsWidgets);
      await tester.enterText(find.byKey(const Key('model-name')), 'Claude');
      await tester.pumpAndSettle();
      expect(find.text('Another model is already named Claude.'), findsOneWidget);
      expect(qwen.name, 'Coder');
    });

    testWidgets('sets how long Ollama keeps it loaded', (tester) async {
      final state = await openQwen(tester);
      await tester.ensureVisible(find.byKey(const Key('keep-alive')));
      await tester.tap(find.byKey(const Key('keep-alive')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep loaded').last);
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder')!.keepAlive, '-1');
    });

    testWidgets('the estimate and fit badge follow the context window', (tester) async {
      final state = await openQwen(tester);
      final estimate = find.byKey(const Key('vram-estimate'));
      await tester.ensureVisible(estimate);
      // 32768 tokens: about 23.6 GB of 24 GB.
      expect(find.descendant(of: estimate, matching: find.textContaining('About 23.6 GB')), findsOneWidget);
      expect(find.descendant(of: estimate, matching: find.byKey(const ValueKey('fit-tight'))), findsOneWidget);

      await tester.tap(find.text('32768'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('128000').last);
      await tester.pumpAndSettle();
      expect(state.modelById('qwen-coder')!.contextWindow, 128000);
      expect(find.descendant(of: estimate, matching: find.byKey(const ValueKey('fit-tooLarge'))), findsOneWidget);
      expect(find.descendant(of: estimate, matching: find.textContaining('About 33.0 GB')), findsOneWidget);
    });

    testWidgets('other categories have no On Device section', (tester) async {
      final state = await openQwen(tester);
      state.selectModel(state.roster.firstWhere((m) => m.llmType == LlmType.frontierSaas).id);
      await tester.pumpAndSettle();
      expect(find.text('On Device'), findsNothing);
      expect(find.byKey(const Key('model-name')), findsNothing);
    });
  });
}

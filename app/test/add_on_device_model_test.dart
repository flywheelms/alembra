import 'package:alembra/app.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

/// A repository with as many quantizations as real ones list, such as
/// unsloth's two dozen, smallest first (step B8).
class _ManyQuantizations extends MockOnDeviceService {
  _ManyQuantizations() : super(stepInterval: const Duration(milliseconds: 1));

  static const quants = [
    'UD-IQ2_XXS', 'UD-IQ2_M', 'UD-IQ3_XXS', 'Q3_K_S', 'Q2_K', 'Q2_K_L', 'UD-Q2_K_XL', 'IQ4_XS', 'Q4_0', 'IQ4_NL', //
    'Q3_K_M', 'UD-Q3_K_XL', 'Q4_1', 'Q4_K_S', 'Q4_K_M', 'UD-Q4_K_XL', 'Q5_K_S', 'Q5_K_M', 'UD-Q5_K_XL', 'Q6_K', //
    'UD-Q6_K_XL', 'Q8_0', 'UD-Q8_K_XL', 'F16',
  ];

  @override
  Future<List<GgufFile>> files(String repoId) async => [
    for (final (i, q) in quants.indexed)
      GgufFile(fileName: 'm-$q.gguf', quantization: q, sizeBytes: (i + 1) * 100 * 1000 * 1000),
  ];
}

/// A machine with a small GPU, so some recommended models are too large.
class _SmallGpu extends MockOnDeviceService {
  _SmallGpu(this.vramGb) : super(stepInterval: const Duration(milliseconds: 1));

  final double vramGb;

  @override
  Future<HardwareProfile> hardwareProfile() async => _gpu(vramGb);
}

/// Starts the app with [device] in place of the usual mock.
Future<AppState> _pumpWith(WidgetTester tester, MockOnDeviceService device) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final base = fastServices();
  await tester.pumpWidget(
    AlembraApp(
      services: Services(
        gateway: base.gateway,
        onDevice: device,
        launcher: MockLocalModelGatewayLauncher(device, stepInterval: const Duration(milliseconds: 1)),
        roster: base.roster,
        consultations: base.consultations,
        preferences: base.preferences,
        training: base.training,
        memory: base.memory,
        stewardship: base.stewardship,
        config: base.config,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return appStateOf(tester);
}

const _gb = 1000000000;

HardwareProfile _gpu(double? vram, {bool unified = false, double ram = 64}) => HardwareProfile(
  os: unified ? 'macos' : 'linux',
  arch: unified ? 'arm64' : 'x86_64',
  cpuCores: 16,
  ramGb: ram,
  diskFreeGb: 500,
  gpuName: vram == null && !unified ? null : 'GPU',
  vramTotalGb: vram,
  unifiedMemory: unified,
);

void main() {
  group('fit', () {
    test('estimated VRAM adds the larger of 20% or 1.5 GB to the file', () {
      expect(estimatedVramGb(5 * _gb), closeTo(6.5, 0.001));
      expect(estimatedVramGb(20 * _gb), closeTo(24, 0.001));
    });

    test('fits below 85% of GPU memory, tight up to 100%, too large above', () {
      final hw = _gpu(24);
      // 15 GB file → 18 GB estimate → 75%.
      expect(fitFor(15 * _gb, hw), FitStatus.fits);
      // 17 GB → 20.4 GB → exactly 85%.
      expect(fitFor(17 * _gb, hw), FitStatus.tight);
      // 20 GB → 24 GB → exactly 100%.
      expect(fitFor(20 * _gb, hw), FitStatus.tight);
      expect(fitFor(21 * _gb, hw), FitStatus.tooLarge);
    });

    test('no GPU means the CPU', () {
      expect(fitFor(4 * _gb, _gpu(null)), FitStatus.noGpu);
      expect(fitFor(4 * _gb, _gpu(0)), FitStatus.noGpu);
    });

    test('unified memory counts three quarters of RAM', () {
      final mac = _gpu(null, unified: true, ram: 32);
      expect(usableGpuMemoryGb(mac), 24);
      expect(fitFor(15 * _gb, mac), FitStatus.fits);
      expect(fitFor(21 * _gb, mac), FitStatus.tooLarge);
    });

    test('the Hugging Face repository an Ollama name was pulled from', () {
      expect(hfRepoOf('hf.co/unsloth/phi-4-GGUF:Q4_K_M'), 'unsloth/phi-4-gguf');
      expect(hfRepoOf('huggingface.co/bartowski/google_gemma-3-12b-it-GGUF'), 'bartowski/google_gemma-3-12b-it-gguf');
      expect(hfRepoOf('gemma3:12b'), isNull);
      expect(hfRepoOf(null), isNull);
    });

    test('names read like model names', () {
      expect(repoDisplayName('bartowski/google_gemma-3-12b-it-GGUF'), 'Google Gemma 3 12B It');
      expect(repoDisplayName('bartowski/Llama-3.3-70B-Instruct-GGUF'), 'Llama 3.3 70B Instruct');
      expect(licenseLabel('apache-2.0'), 'Apache 2.0');
    });
  });

  group('the Add model dialog', () {
    Future<AppState> openDialog(WidgetTester tester, {bool offline = false}) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      if (offline) state.toggleOfflineLock();
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-model-dialog')), findsOneWidget);
      return state;
    }

    testWidgets('has three tabs, and Recommended skips models already in the Model Inventory', (tester) async {
      await openDialog(tester);
      for (final k in ['tab-recommended', 'tab-search', 'tab-ollama']) {
        expect(find.byKey(Key(k)), findsOneWidget);
      }
      expect(find.byKey(const Key('hf-unsloth/phi-4-GGUF')), findsOneWidget);
      expect(find.byKey(const Key('hf-bartowski/Meta-Llama-3.1-8B-Instruct-GGUF')), findsOneWidget);
      // Qwen3 Coder and Gemma 3 (at Q5_K_M) are in the sample inventory on this device.
      for (final repo in ['unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF', 'bartowski/google_gemma-3-12b-it-GGUF']) {
        expect(find.byKey(Key('hf-$repo')), findsNothing, reason: repo);
      }
      // Mistral Small is on the sample laptop, so it is still offered here.
      expect(find.byKey(const Key('hf-unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF')), findsOneWidget);
      expect(find.text('Not shown: 2 already in your Model Inventory.'), findsOneWidget);
    });

    testWidgets('Recommended hides models too large for the GPU', (tester) async {
      final state = await _pumpWith(tester, _SmallGpu(8));
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      // Llama 3.1 8B fits 8 GB; Phi 4 (14.7B) and Mistral Small (24B) do not.
      expect(find.byKey(const Key('hf-bartowski/Meta-Llama-3.1-8B-Instruct-GGUF')), findsOneWidget);
      expect(find.byKey(const Key('hf-unsloth/phi-4-GGUF')), findsNothing);
      expect(find.byKey(const ValueKey('fit-tooLarge')), findsNothing);
      expect(find.text('Not shown: 2 already in your Model Inventory, 2 too large for this GPU.'), findsOneWidget);
    });

    testWidgets('Recommended says so when nothing is left', (tester) async {
      final state = await _pumpWith(tester, _SmallGpu(2));
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('recommended-empty')), findsOneWidget);
      expect(find.byKey(const Key('hf-unsloth/phi-4-GGUF')), findsNothing);
    });

    testWidgets('search finds Hugging Face repos', (tester) async {
      await openDialog(tester);
      await tester.tap(find.byKey(const Key('tab-search')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('hf-search')), 'llama');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hf-bartowski/Llama-3.3-70B-Instruct-GGUF')), findsOneWidget);
      expect(find.byKey(const Key('hf-unsloth/phi-4-GGUF')), findsNothing);
    });

    testWidgets('a long list of quantizations shows the one chosen', (tester) async {
      final state = await _pumpWith(tester, _ManyQuantizations());
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hf-unsloth/phi-4-GGUF')));
      await tester.pumpAndSettle();

      final chosen = find.byKey(const ValueKey('quant-Q4_K_M'));
      expect(tester.widget<ListTile>(chosen).selected, isTrue);
      // Scrolled into view within the list, above the name and Download.
      final list = tester.getRect(find.ancestor(of: chosen, matching: find.byType(SingleChildScrollView)).first);
      final row = tester.getRect(chosen);
      expect(row.top, greaterThanOrEqualTo(list.top));
      expect(row.bottom, lessThanOrEqualTo(list.bottom));
      expect(find.text('Phi 4 (Q4_K_M)'), findsOneWidget);
    });

    testWidgets('split files cannot be chosen yet', (tester) async {
      await openDialog(tester);
      await tester.tap(find.byKey(const Key('tab-search')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('hf-search')), 'llama');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hf-bartowski/Llama-3.3-70B-Instruct-GGUF')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('split-Q8_0')), findsOneWidget);
      expect(find.text('Not supported yet'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('quant-Q8_0')));
      await tester.pumpAndSettle();
      // Q4_K_M stays the default; nothing split becomes selected.
      expect(find.byKey(const ValueKey('fit-tooLarge')), findsWidgets);
      await tester.tap(find.byKey(const Key('hf-back')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('hf-search')), findsOneWidget);
    });

    testWidgets('Download and add pulls the file into the Model Inventory', (tester) async {
      final state = await openDialog(tester);
      await tester.tap(find.byKey(const Key('hf-unsloth/phi-4-GGUF')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quant-Q4_K_M')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download-and-add')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add-model-dialog')), findsNothing);
      final m = state.roster.where((m) => m.name == 'Phi 4 (Q4_K_M)').single;
      expect(m.llmType, LlmType.onDevice);
      expect(m.source, ModelSource.huggingFace);
      expect(m.providerModelId, 'hf.co/unsloth/phi-4-GGUF:Q4_K_M');
      expect(m.quantization, 'Q4_K_M');
      expect(m.license, 'mit');
      expect(m.deviceId, state.localModelGateway?.deviceId);
    });

    testWidgets('Offline Lock replaces every tab with a banner', (tester) async {
      final state = await openDialog(tester, offline: true);
      expect(state.offlineLock, isTrue);
      for (final k in ['tab-recommended', 'tab-search', 'tab-ollama']) {
        await tester.tap(find.byKey(Key(k)));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('offline-lock-banner')), findsOneWidget, reason: k);
      }
      expect(find.byKey(const Key('pull-on-device')), findsNothing);
    });

    testWidgets('Offline Lock refuses Ollama library pulls too', (tester) async {
      final state = await openDialog(tester);
      state.toggleOfflineLock();
      await tester.pumpAndSettle();
      final before = state.roster.length;
      state.pullModel('llama3.2:3b');
      await tester.pumpAndSettle();
      expect(state.pulls, isEmpty);
      expect(state.roster.length, before);
    });
  });
}

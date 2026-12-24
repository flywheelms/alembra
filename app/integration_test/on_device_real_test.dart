// Step B8: the On Device flow in the real app, against a real Local Model
// Gateway and a real Ollama, on Linux desktop and in Chrome. It downloads
// models into that Ollama (about 5.5 GB) and deletes some of them, so point
// it at an Ollama you can spare, such as a scratch instance:
//
//   OLLAMA_HOST=127.0.0.1:11520 OLLAMA_MODELS=/somewhere/models ollama serve
//   OLLAMA_HOST=127.0.0.1:11520 ollama pull gemma3:270m     # "pulled outside Alembra"
//   alembra-gateway --device --port 4120 --ollama-url http://127.0.0.1:11520
//
//   flutter test integration_test/on_device_real_test.dart -d linux \
//     --dart-define=ALEMBRA_LMG_URL=http://127.0.0.1:4120
//   flutter drive -d chrome --driver=test_driver/integration_test.dart \
//     --target=integration_test/on_device_real_test.dart --dart-define=ALEMBRA_LMG_URL=...
//
// Skipped without ALEMBRA_LMG_URL. Lines starting `B8 |` are the results.

import 'package:alembra/app.dart';
import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/data/local_model_gateway/launcher.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const url = String.fromEnvironment('ALEMBRA_LMG_URL');

/// The models each install path uses: small ones that pass the smoke test,
/// and a Recommended one large enough to cancel partway.
const ollamaTag = 'qwen3:0.6b';
const hfQuery = 'gemma-3-270m-it';
const hfRepo = 'unsloth/gemma-3-270m-it-GGUF';
const recommendedRepo = 'bartowski/Meta-Llama-3.1-8B-Instruct-GGUF';
const importTag = 'gemma3:270m';

final _started = DateTime.now();

void report(String key, Object? value) {
  // ignore: avoid_print
  print('B8 | ${kIsWeb ? 'web' : 'desktop'} | $key | $value');
}

void step(String name) {
  // ignore: avoid_print
  print('B8 step +${DateTime.now().difference(_started).inSeconds}s: $name');
}

Services realServices(String gatewayUrl, MockFirestore firestore) => Services(
  gateway: MockGatewayClient(tokenInterval: const Duration(milliseconds: 5)),
  onDevice: HttpOnDeviceService(baseUrl: gatewayUrl),
  launcher: const UnbundledLocalModelGatewayLauncher(),
  roster: MockRosterRepository(firestore: firestore),
  knowledgeCloud: MockKnowledgeCloudService(),
  training: MockTrainingService(stepInterval: const Duration(milliseconds: 1)),
  memory: MockMemoryService(),
  stewardship: MockStewardshipRepository(),
  config: MockConfigRepository(firestore: firestore),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final skip = url.isEmpty ? 'Set ALEMBRA_LMG_URL to a Local Model Gateway over an Ollama you can spare' : null;

  Future<AppState> launch(WidgetTester tester, String gatewayUrl) async {
    tester.view.physicalSize = const Size(1600, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final firestore = seededMockFirestore();
    final services = realServices(gatewayUrl, firestore);
    await services.config.save((await services.config.load())..localModelGatewayUrl = gatewayUrl);
    await tester.pumpWidget(AlembraApp(services: services));
    await until(tester, () => find.byType(Workbench).evaluate().isNotEmpty, 'the workbench');
    return AppScope.of(tester.element(find.byType(Workbench)));
  }

  testWidgets('a first run with no Local Model Gateway says how to get one', (tester) async {
    final state = await launch(tester, 'http://127.0.0.1:9');
    state.openDoctor();
    await state.runDoctor();
    await frames(tester);
    final check = state.doctorChecks.first;
    expect(check.id, DoctorCheckIds.localModelGateway);
    expect(check.status, CheckStatus.fail);
    expect(state.doctorChecks.skip(1).every((c) => c.status == CheckStatus.skipped), isTrue);
    expect(state.deviceBlocker?.id, DoctorCheckIds.localModelGateway);
    // The web app cannot start programs: it shows how to install it. So does a
    // desktop build without a bundled one, as this test is.
    expect(find.byKey(const Key('fix-install-local-model-gateway')), findsOneWidget);
    expect(find.text('curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh'), findsOneWidget);
    report('first run', '${check.measured} · ${check.remediationId}');
  }, skip: skip != null);

  testWidgets(
    'Doctor, install from each tab, cancel, a model pulled outside Alembra, modify, smoke test, load, remove, '
    'a model deleted outside Alembra, and an offline consultation',
    (tester) async {
      final state = await launch(tester, url);

      // ── The Doctor ───────────────────────────────────────────────────────
      step('Doctor');
      state.openDoctor();
      await state.runDoctor();
      await frames(tester);
      for (final c in state.doctorChecks) {
        report('doctor ${c.id}', '${c.status.name} · ${c.measured}');
      }
      expect(state.doctorChecks.map((c) => c.id), [DoctorCheckIds.localModelGateway, ...DoctorCheckIds.all]);
      expect(state.doctorChecks.first.status, CheckStatus.pass);
      expect(state.doctorChecks.firstWhere((c) => c.id == DoctorCheckIds.ollama).status, isNot(CheckStatus.fail));
      expect(state.deviceBlocker, isNull);
      await until(tester, () => state.hardwareHere != null && state.installedHere != null, 'hardware and models');
      report('hardware', '${state.hardwareHere!.gpuName} · ${state.hardwareHere!.vramTotalGb} GB');
      expect(state.installedHere!.map((m) => m.providerModelId), contains(importTag));

      state.manageCategory(LlmType.onDevice);
      await frames(tester);

      // ── Ollama library tab ──────────────────────────────────────────────
      step('Ollama library: $ollamaTag');
      await openAddModel(tester, state, 'tab-ollama');
      await tester.enterText(find.byKey(const Key('ollama-tag')), ollamaTag);
      await tap(tester, const Key('pull-on-device'));
      final qwen = await installed(tester, state, ollamaTag, 'Ollama library');

      // ── Hugging Face search ─────────────────────────────────────────────
      step('Hugging Face: $hfRepo');
      await openAddModel(tester, state, 'tab-search');
      await tester.enterText(find.byKey(const Key('hf-search')), hfQuery);
      await until(tester, () => find.byKey(const ValueKey('hf-$hfRepo')).evaluate().isNotEmpty, 'search results');
      report('hf search results', find.byWidgetPredicate((w) => '${w.key}'.contains("'hf-")).evaluate().length);
      await tap(tester, const ValueKey('hf-$hfRepo'));
      await until(tester, () => find.byKey(const ValueKey('quant-Q4_K_M')).evaluate().isNotEmpty, 'quantizations');
      await tap(tester, const ValueKey('quant-Q4_K_M'));
      await tap(tester, const Key('download-and-add'));
      final gemma = await installed(tester, state, 'hf.co/$hfRepo:Q4_K_M', 'Hugging Face');

      // ── Recommended, cancelled partway, then resumed ────────────────────
      step('Recommended: $recommendedRepo, cancelled');
      Future<String> startRecommended() async {
        await openAddModel(tester, state, 'tab-recommended');
        await until(tester, () => find.byKey(const ValueKey('hf-$recommendedRepo')).evaluate().isNotEmpty, 'list');
        await tap(tester, const ValueKey('hf-$recommendedRepo'));
        await until(tester, () => find.byKey(const ValueKey('quant-Q4_K_M')).evaluate().isNotEmpty, 'quants');
        await tap(tester, const ValueKey('quant-Q4_K_M'));
        await tap(tester, const Key('download-and-add'));
        await until(tester, () => state.pulls.isNotEmpty, 'the download to start');
        return state.pulls.keys.single;
      }

      var label = await startRecommended();
      await until(
        tester,
        () => (state.pulls[label]?.completedBytes ?? 0) > 200 * 1000 * 1000,
        '200 MB downloaded',
        timeout: const Duration(minutes: 5),
      );
      final atCancel = state.pulls[label]!.completedBytes;
      await tap(tester, ValueKey('cancel-download-$label'));
      await tap(tester, const Key('cancel-download'));
      await until(tester, () => state.pulls.isEmpty, 'the download to stop');
      await state.refreshInstalled();
      expect(state.installedHere!.map((m) => m.providerModelId), isNot(contains('hf.co/$recommendedRepo:Q4_K_M')));
      report('cancelled at', '${(atCancel / 1e6).round()} MB');

      step('Recommended: resumed');
      label = await startRecommended();
      final resumedFrom = await firstProgress(tester, state, label);
      report('resumed from', '${(resumedFrom / 1e6).round()} MB');
      expect(resumedFrom, greaterThan(atCancel ~/ 2), reason: 'the download resumes, not restarts');
      final llama = await installed(
        tester,
        state,
        'hf.co/$recommendedRepo:Q4_K_M',
        'Recommended',
        timeout: const Duration(minutes: 25),
      );

      // ── A model pulled outside Alembra is added on its own ──────────────
      step('Pulled outside Alembra: $importTag');
      state.manageCategory(LlmType.onDevice);
      await state.rescanOllama();
      await frames(tester);
      expect(find.text('Already in Ollama'), findsNothing);
      final imported = state.roster.firstWhere((m) => m.providerModelId == importTag);
      expect(imported.source, ModelSource.imported);
      expect(imported.deviceId, state.localModelGateway!.deviceId);
      report('imported', '${imported.name} · ${imported.fileSizeBytes} bytes · ${imported.quantization}');

      // ── Modify ──────────────────────────────────────────────────────────
      step('Modify');
      state.setView(AppView.roster);
      state.selectModel(qwen.id);
      await frames(tester);
      await tester.enterText(find.byKey(const Key('model-name')), 'Qwen tiny');
      await frames(tester);
      expect(qwen.name, 'Qwen tiny');
      await tap(tester, const Key('keep-alive'));
      await tester.tap(find.text('Keep loaded').last);
      await frames(tester);
      expect(qwen.keepAlive, '-1');

      // ── Smoke test (Test connection) ────────────────────────────────────
      step('Smoke test');
      state.smokeTests.remove(qwen.id);
      await tap(tester, const Key('test-connection'));
      await until(tester, () => state.smokeTests.containsKey(qwen.id), 'the smoke test');
      final result = state.smokeTests[qwen.id]!;
      report(
        'smoke test ${qwen.providerModelId}',
        'passed ${result.passed} · load ${result.loadTime?.inMilliseconds} ms · first token '
            '${result.timeToFirstToken?.inMilliseconds} ms · ${result.tokensPerSecond} tok/s · '
            '${result.residentVramGb} GB · ${result.capabilities.join(', ')}',
      );
      expect(result.passed, isTrue);

      // ── Load and unload ─────────────────────────────────────────────────
      step('Load and unload');
      await state.refreshLoaded();
      if (state.loadedHere!.any((l) => l.providerModelId == qwen.providerModelId)) {
        await tap(tester, const Key('unload-now'));
        await until(tester, () => !(state.loadedOf(qwen) != null), 'unloaded after the smoke test');
      }
      await tap(tester, const Key('load-now'));
      await until(tester, () => (state.loadedOf(qwen) != null), 'loaded');
      final loaded = state.loadedHere!.firstWhere((l) => l.providerModelId == qwen.providerModelId);
      report('loaded', '${loaded.vramGb} GB · expires ${loaded.expiresAt ?? 'never (kept loaded)'}');
      // Keep loaded when idle, set above, is what Load now asks Ollama for.
      expect(loaded.expiresAt, isNull);
      await tap(tester, const Key('unload-now'));
      await until(tester, () => !(state.loadedOf(qwen) != null), 'unloaded');

      // ── Remove, which deletes the weights ───────────────────────────────
      step('Remove');
      state.manageCategory(LlmType.onDevice);
      await frames(tester);
      await tap(tester, ValueKey('remove-${qwen.id}'));
      expect(find.text('Remove and delete'), findsOneWidget);
      await tap(tester, const Key('confirm-remove'));
      await until(tester, () => state.modelById(qwen.id) == null, 'removed with its weights');
      await state.rescanOllama();
      expect(state.installedHere!.map((m) => m.providerModelId), isNot(contains(ollamaTag)));
      expect(state.roster.where((m) => m.providerModelId == ollamaTag), isEmpty, reason: 'not added again');

      // ── Deleted outside Alembra: kept, offline, until downloaded again ──
      step('Deleted outside Alembra');
      await HttpOnDeviceService(baseUrl: url).remove(gemma.providerModelId!);
      await state.rescanOllama();
      await frames(tester);
      expect(state.isMissingFromOllama(gemma), isTrue);
      await until(tester, () => gemma.health == HealthStatus.offline, 'it to go offline');
      state.setView(AppView.roster);
      state.selectModel(gemma.id);
      await frames(tester);
      await tap(tester, const Key('download-again'));
      await until(tester, () => state.pulls.isEmpty && !state.isMissingFromOllama(gemma), 'downloaded again');
      report('downloaded again', gemma.name);

      state.manageCategory(LlmType.onDevice);
      await frames(tester);
      await tap(tester, ValueKey('remove-${gemma.id}'));
      await tap(tester, const Key('confirm-remove'));
      await until(tester, () => state.modelById(gemma.id) == null, 'removed with its weights');
      await state.rescanOllama();
      expect(state.installedHere!.map((m) => m.providerModelId), isNot(contains('hf.co/$hfRepo:Q4_K_M')));

      // ── A local-only Roster Consultation under Offline Lock ─────────────
      step('Offline consultation');
      if (!llama.active) await state.activateIfReachable(llama.id);
      if (!imported.active) {
        await state.addToBarIfReachable(imported.id);
        await state.activateIfReachable(imported.id);
      }
      for (final m in state.activeRoster.where((m) => m.llmType != LlmType.onDevice).toList()) {
        state.toggleActive(m.id);
      }
      state.toggleOfflineLock();
      await frames(tester);
      expect(state.offlineLock, isTrue);
      // The Local Model Gateway now refuses everything that leaves the machine.
      await expectLater(state.services.onDevice.search('llama'), throwsA(isA<OfflineLockedException>()));
      await expectLater(state.services.onDevice.pull(ollamaTag).drain<void>(), throwsA(isA<OfflineLockedException>()));
      expect(state.consultRoster.map((m) => m.id), containsAll([llama.id, imported.id]));
      expect(state.consultRoster.every((m) => m.llmType == LlmType.onDevice), isTrue);

      state.setView(AppView.consultation);
      state.newConversation();
      expect(state.sendPrompt('What is a GGUF file?'), isNull);
      await until(tester, () => !state.isStreaming, 'the consultation');
      final turn = state.selectedTurn!;
      expect(turn.responses.every((r) => r.status == ResponseStatus.done), isTrue);
      report('consultation', '${turn.responses.length} On Device responses, Offline Lock on');
      await frames(tester);
      expect(tester.takeException(), isNull);

      state.toggleOfflineLock();
      await frames(tester);
      step('done');
    },
    skip: skip != null,
    timeout: const Timeout(Duration(minutes: 45)),
  );
}

// ── Helpers ──────────────────────────────────────────────────────────────────

/// Pumps frames in real time: downloads and spinners never settle.
Future<void> frames(WidgetTester tester, {int count = 6}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

Future<void> until(
  WidgetTester tester,
  bool Function() done,
  String what, {
  Duration timeout = const Duration(minutes: 3),
}) async {
  final end = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(end)) fail('Timed out after ${timeout.inSeconds} s waiting for $what');
    await tester.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(const Duration(milliseconds: 150));
  }
  await frames(tester, count: 2);
}

Future<void> tap(WidgetTester tester, Key key) async {
  final finder = find.byKey(key).first;
  await until(tester, () => find.byKey(key).evaluate().isNotEmpty, '$key');
  await tester.ensureVisible(finder);
  await frames(tester, count: 2);
  await tester.tap(finder);
  await frames(tester);
}

/// Opens Add model from the On Device management page. Adding a model opens
/// its details, so the page is opened again each time.
Future<void> openAddModel(WidgetTester tester, AppState state, String tab) async {
  state.manageCategory(LlmType.onDevice);
  await frames(tester);
  await tap(tester, const Key('add-on-device'));
  await tap(tester, Key(tab));
}

/// The first progress report of the download [label], in bytes.
Future<int> firstProgress(WidgetTester tester, AppState state, String label) async {
  await until(tester, () => (state.pulls[label]?.completedBytes ?? 0) > 0, 'progress');
  return state.pulls[label]!.completedBytes;
}

/// Waits for the download of [providerModelId] to finish and its smoke test
/// to pass, then takes up the offer to add it to the Model Roster.
Future<RosterModel> installed(
  WidgetTester tester,
  AppState state,
  String providerModelId,
  String path, {
  Duration timeout = const Duration(minutes: 5),
}) async {
  final start = DateTime.now();
  await until(
    tester,
    () => state.pulls.isEmpty && state.roster.any((m) => m.providerModelId == providerModelId),
    'the download of $providerModelId',
    timeout: timeout,
  );
  final m = state.roster.firstWhere((m) => m.providerModelId == providerModelId);
  await until(tester, () => state.smokeTests.containsKey(m.id), 'its smoke test');
  final test = state.smokeTests[m.id]!;
  report(
    'installed from $path',
    '${m.name} · ${((m.fileSizeBytes ?? 0) / 1e9).toStringAsFixed(2)} GB in '
        '${DateTime.now().difference(start).inSeconds} s · smoke test passed ${test.passed}'
        '${test.error == null ? '' : ' (${test.error})'}',
  );
  expect(test.passed, isTrue, reason: 'the smoke test of $providerModelId');
  await tap(tester, const Key('offer-model-roster'));
  await until(tester, () => !state.installOffers.contains(m.id), 'the offer to be taken');
  expect(m.inRosterBar, isTrue);
  return m;
}

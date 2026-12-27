import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, openView, pumpApp;

MockOnDeviceService service() => MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));

void main() {
  group('MockOnDeviceService (the Local Model Gateway contract)', () {
    test('reports this device and its hardware', () async {
      final s = service();
      final info = await s.status();
      expect(info.deviceId, mockDeviceId);
      expect(info.deviceName, mockDeviceName);
      final hw = await s.hardwareProfile();
      expect(hw.gpuName, contains('4090'));
      expect(hw.gpuMemoryGb, 24);
      // The loaded Qwen model occupies part of the GPU.
      expect(hw.vramFreeGb, lessThan(hw.vramTotalGb!));
    });

    test('lists every model in Ollama, including one not in the Model Inventory', () async {
      final ids = [for (final m in await service().listInstalled()) m.providerModelId];
      expect(ids, contains('llama4:8b'));
      expect(ids, contains('phi4:14b'));
      final inventory = {for (final m in mockRoster()) m.providerModelId};
      expect(ids.where((id) => !inventory.contains(id)), ['phi4:14b']);
    });

    test('runs every Doctor check, and one again after a fix', () async {
      final s = service();
      final checks = await s.runDoctor();
      expect([for (final c in checks) c.id], DoctorCheckIds.all);
      expect(checks.firstWhere((c) => c.id == DoctorCheckIds.ollama).status, CheckStatus.pass);
      s.checkStatus[DoctorCheckIds.ollama] = CheckStatus.fail;
      final failed = await s.recheck(DoctorCheckIds.ollama);
      expect(failed.status, CheckStatus.fail);
      expect(failed.remediationId, 'startOllama');
    });

    test('recommends curated models and searches GGUF repositories by downloads', () async {
      final s = service();
      final recommended = await s.recommended();
      expect(recommended, hasLength(inInclusiveRange(4, 6)));
      expect(recommended.every((m) => m.specialty != null), isTrue);
      final hits = await s.search('qwen3 coder');
      expect(hits.first.repoId, 'unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF');
      expect(hits.last.author, 'codefan42');
      expect(await s.search('no such model'), isEmpty);
    });

    test('lists quantizations with sizes and flags split files', () async {
      final s = service();
      final small = await s.files('bartowski/Meta-Llama-3.1-8B-Instruct-GGUF');
      expect([for (final f in small) f.quantization], containsAll(['Q4_K_M', 'Q8_0']));
      expect(small.any((f) => f.split), isFalse);
      final big = await s.files('bartowski/Llama-3.3-70B-Instruct-GGUF');
      final q8 = big.firstWhere((f) => f.quantization == 'Q8_0');
      expect(q8.split, isTrue);
      expect(q8.fileName, endsWith('-00001-of-00002.gguf'));
      expect(big.firstWhere((f) => f.quantization == 'Q4_K_M').split, isFalse);
    });

    test('Offline Lock blocks Hugging Face but not installed models', () async {
      final s = service();
      await s.setOfflineLock(true);
      expect(s.search('qwen'), throwsA(isA<OfflineLockedException>()));
      expect(s.recommended(), throwsA(isA<OfflineLockedException>()));
      expect(s.pull('hf.co/unsloth/phi-4-GGUF:Q4_K_M').first, throwsA(isA<OfflineLockedException>()));
      expect((await s.runDoctor()).firstWhere((c) => c.id == DoctorCheckIds.huggingFace).status, CheckStatus.skipped);
      expect((await s.validate('llama4:8b')).passed, isTrue);
    });

    test('a pull reports progress, then installs the model', () async {
      final s = service();
      const id = 'hf.co/unsloth/phi-4-GGUF:Q4_K_M';
      final progress = await s.pull(id).toList();
      expect(progress.first.phase, PullPhase.starting);
      expect(progress.last.phase, PullPhase.done);
      final fractions = [for (final p in progress) p.fraction];
      expect(fractions, orderedEquals([...fractions]..sort()));
      final installed = (await s.listInstalled()).firstWhere((m) => m.providerModelId == id);
      expect(installed.quantization, 'Q4_K_M');
      expect(installed.sizeBytes, progress.last.totalBytes);
    });

    test('cancelling a pull leaves the model uninstalled', () async {
      final s = service();
      const id = 'gemma3:4b';
      final sub = s.pull(id).listen(null);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await sub.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect((await s.listInstalled()).any((m) => m.providerModelId == id), isFalse);
    });

    test('validates, loads, unloads and removes models', () async {
      final s = service();
      final result = await s.validate('hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M');
      expect(result.passed, isTrue);
      expect(result.capabilities, contains('tools'));
      expect(result.tokensPerSecond, greaterThan(0));
      expect((await s.validate('not-installed:1b')).present, isFalse);

      await s.load('phi4:14b');
      expect([for (final m in await s.loaded()) m.providerModelId], contains('phi4:14b'));
      await s.unload('phi4:14b');
      expect([for (final m in await s.loaded()) m.providerModelId], isNot(contains('phi4:14b')));
      expect(s.load('not-installed:1b'), throwsStateError);

      await s.remove('phi4:14b');
      expect((await s.listInstalled()).any((m) => m.providerModelId == 'phi4:14b'), isFalse);
    });
  });

  group('Local Model Gateway availability and fixes', () {
    test('every request fails while the Local Model Gateway is stopped or blocked', () async {
      final s = service()..localModelGatewayState = LocalModelGatewayState.stopped;
      expect(s.status(), throwsA(isA<LocalModelGatewayUnreachableException>()));
      expect(s.listInstalled(), throwsA(isA<LocalModelGatewayUnreachableException>()));
      expect(s.pull('gemma3:4b').first, throwsA(isA<LocalModelGatewayUnreachableException>()));
      s.localModelGatewayState = LocalModelGatewayState.localNetworkDenied;
      expect(
        s.status(),
        throwsA(isA<LocalModelGatewayUnreachableException>().having((e) => e.localNetworkDenied, 'denied', isTrue)),
      );
    });

    test('the launcher starts it', () async {
      final s = service()..localModelGatewayState = LocalModelGatewayState.stopped;
      final launcher = MockLocalModelGatewayLauncher(s, stepInterval: Duration.zero);
      expect(launcher.canStart, isTrue);
      await launcher.start();
      expect((await s.status()).deviceId, mockDeviceId);
    });

    test('starts Ollama, keeps a valid token, and reports the public key', () async {
      final s = service()..simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      await s.startOllama();
      expect((await s.recheck(DoctorCheckIds.ollama)).status, CheckStatus.pass);
      expect(await s.setHfToken('short'), isFalse);
      expect((await s.recheck(DoctorCheckIds.hfToken)).status, CheckStatus.fail);
      expect(await s.setHfToken('hf_abcdefghijklmnopqrstu'), isTrue);
      expect((await s.recheck(DoctorCheckIds.hfToken)).status, CheckStatus.pass);
      expect(await s.setHfToken(''), isFalse);
      expect((await s.recheck(DoctorCheckIds.hfToken)).status, CheckStatus.skipped);
      expect(await s.ollamaPublicKey(), mockOllamaPublicKey);
      s.simulateCheck(DoctorCheckIds.hfSshKey, CheckStatus.skipped);
      expect(await s.ollamaPublicKey(), isNull);
    });
  });

  group('AppState and the Local Model Gateway', () {
    test('knows this device, and records it on a pulled model', () async {
      final state = AppState(fastServices());
      await state.load();
      expect(state.localModelGateway?.deviceId, mockDeviceId);
      state.pullModel('gemma3:4b');
      while (state.pulls.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final m = state.roster.firstWhere((m) => m.name == 'gemma3:4b');
      expect(m.source, ModelSource.ollamaLibrary);
      expect(m.providerModelId, 'gemma3:4b');
      expect(m.deviceId, mockDeviceId);
      expect(m.deviceName, mockDeviceName);
      expect(m.fileSizeBytes, greaterThan(0));
      expect(m.keepAlive, '5m');
    });

    test('a download that fails stays in the list with why, until it is tried again or dismissed', () async {
      final services = fastServices();
      final mock = services.onDevice as MockOnDeviceService;
      final state = AppState(services);
      await state.load();
      mock.failPullsWith = 'http: no Location header in response';
      state.pullModel('hf.co/unsloth/Some-Model-GGUF:Q4_K_M', name: 'Some Model');
      while (state.pulls.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final failure = state.failedPulls['Some Model']!;
      expect(failure.providerModelId, 'hf.co/unsloth/Some-Model-GGUF:Q4_K_M');
      expect(failure.message, contains('ollama/ollama#20912'));
      expect(state.roster.where((m) => m.name == 'Some Model'), isEmpty);

      // Trying again, once Ollama is fixed, finishes it and adds the model.
      mock.failPullsWith = null;
      state.retryPull('Some Model');
      expect(state.failedPulls, isEmpty);
      while (state.pulls.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(state.roster.where((m) => m.name == 'Some Model'), hasLength(1));

      // When the Local Model Gateway could not finish it either, both reasons show.
      expect(
        explainPullFailure(
          'http: no Location header in response (finishing it from Hugging Face failed too: '
          'Hugging Face answered 401.)',
        ),
        allOf(contains('ollama/ollama#20912'), contains('could not finish it either: Hugging Face answered 401.')),
      );

      // Another failure, dismissed.
      mock.failPullsWith = 'pull model manifest: file does not exist';
      state.pullModel('gemma3:4b');
      while (state.pulls.isNotEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(state.failedPulls['gemma3:4b']!.message, 'pull model manifest: file does not exist');
      state.dismissFailedPull('gemma3:4b');
      expect(state.failedPulls, isEmpty);
    });

    testWidgets('a failed download shows why, with Try again and Dismiss', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      (state.services.onDevice as MockOnDeviceService).failPullsWith = 'http: no Location header in response';
      state.pullModel('gemma3:4b');
      await tester.pumpAndSettle();
      await openView(tester, 'Model Inventory');
      expect(find.byKey(const ValueKey('failed-download-gemma3:4b')), findsOneWidget);
      expect(find.textContaining('ollama/ollama#20912'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dismiss-download-gemma3:4b')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('failed-download-gemma3:4b')), findsNothing);
    });

    test('Offline Lock is passed on to the Local Model Gateway', () async {
      final services = fastServices();
      final state = AppState(services);
      await state.load();
      state.toggleOfflineLock();
      await Future<void>.delayed(Duration.zero);
      expect((services.onDevice as MockOnDeviceService).offlineLock, isTrue);
      state.toggleOfflineLock();
      await Future<void>.delayed(Duration.zero);
      expect((services.onDevice as MockOnDeviceService).offlineLock, isFalse);
    });
  });

  testWidgets('Settings saves the Local Model Gateway URL', (tester) async {
    await pumpApp(tester);
    await openView(tester, 'Settings');
    final field = find.byKey(const Key('local-model-gateway-url'));
    await tester.ensureVisible(field);
    await tester.pumpAndSettle();
    expect(find.descendant(of: field, matching: find.text('http://127.0.0.1:4001')), findsOneWidget);
    await tester.enterText(field, 'http://127.0.0.1:4100');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(appStateOf(tester).config.localModelGatewayUrl, 'http://127.0.0.1:4100');
  });
}

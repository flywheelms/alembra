// The real OnDeviceService against a running Local Model Gateway (step B6).
// Skipped unless a URL is given, on the VM or in Chrome:
//
//   flutter test test/local_model_gateway_live_test.dart --dart-define=ALEMBRA_LMG_URL=http://127.0.0.1:4001
//   flutter test --platform chrome test/local_model_gateway_live_test.dart --dart-define=ALEMBRA_LMG_URL=...
//
// ALEMBRA_LMG_PULL names a small model to pull and cancel; it downloads part
// of it into the Ollama the Local Model Gateway uses. ALEMBRA_LMG_VALIDATE
// names an installed model large enough to take seconds to load, for the
// smoke test: an answer slower than the connect timeout.

import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/domain/on_device.dart';
import 'package:flutter_test/flutter_test.dart';

const url = String.fromEnvironment('ALEMBRA_LMG_URL');
const pullModel = String.fromEnvironment('ALEMBRA_LMG_PULL');
const validateModel = String.fromEnvironment('ALEMBRA_LMG_VALIDATE');

void main() {
  final skip = url.isEmpty ? 'Set ALEMBRA_LMG_URL to run against a Local Model Gateway' : null;
  late HttpOnDeviceService service;

  setUp(() => service = HttpOnDeviceService(baseUrl: url));
  tearDown(() => service.setOfflineLock(false));

  test('answers at the URL, and nothing answers elsewhere', () async {
    expect(await HttpOnDeviceService.answers(url), isTrue);
    expect(await HttpOnDeviceService.answers('http://127.0.0.1:9'), isFalse);
    final info = await service.status();
    expect(info.deviceId, isNotEmpty);
    await expectLater(
      HttpOnDeviceService(baseUrl: 'http://127.0.0.1:9').status(),
      throwsA(isA<LocalModelGatewayUnreachableException>()),
    );
  }, skip: skip);

  test('the machine, its models and the Doctor', () async {
    final hw = await service.hardwareProfile();
    expect(hw.cpuCores, greaterThan(0));
    final installed = await service.listInstalled();
    final loaded = await service.loaded();
    final checks = await service.runDoctor();
    expect(checks.map((c) => c.id), DoctorCheckIds.all);
    expect((await service.recheck(DoctorCheckIds.os)).status, isNot(CheckStatus.skipped));
    expect(await service.ollamaPublicKey(), anyOf(isNull, startsWith('ssh-ed25519 ')));
    // ignore: avoid_print
    print('${hw.gpuName} · ${installed.length} models · ${loaded.length} loaded');
  }, skip: skip);

  test('Offline Lock refuses everything that leaves the machine', () async {
    await service.setOfflineLock(true);
    await expectLater(service.recommended(), throwsA(isA<OfflineLockedException>()));
    await expectLater(service.search('gemma'), throwsA(isA<OfflineLockedException>()));
    await expectLater(service.pull('gemma3:1b').drain<void>(), throwsA(isA<OfflineLockedException>()));
    await expectLater(service.setHfToken('hf_x'), throwsA(isA<OfflineLockedException>()));
    expect(await service.listInstalled(), isA<List<InstalledModel>>());
  }, skip: skip);

  test('a Hugging Face search and a repository\'s files', () async {
    final found = await service.search('qwen3 gguf', limit: 3);
    expect(found, isNotEmpty);
    final files = await service.files(found.first.repoId);
    expect(files.every((f) => f.sizeBytes > 0), isTrue);
  }, skip: skip);

  test('a pull of a model that does not exist', () async {
    await expectLater(
      service.pull('alembra-no-such-model:1b').drain<void>(),
      throwsA(isA<LocalModelGatewayException>().having((e) => e.statusCode, 'status', 404)),
    );
  }, skip: skip);

  test(
    'a pull streams progress and stops when cancelled',
    () async {
      final seen = <PullProgress>[];
      await for (final p in service.pull(pullModel)) {
        seen.add(p);
        if (p.phase == PullPhase.downloading && p.completedBytes > 0) break;
      }
      expect(seen.last.totalBytes, greaterThan(0));
      // The Local Model Gateway still answers, and the model is not installed.
      final installed = await service.listInstalled();
      expect(installed.map((m) => m.providerModelId), isNot(contains(pullModel)));
    },
    skip: skip ?? (pullModel.isEmpty ? 'Set ALEMBRA_LMG_PULL to pull and cancel a model' : null),
  );

  test(
    'an answer slower than the connect timeout is not cut off (step B8)',
    () async {
      await service.unload(validateModel);
      final started = DateTime.now();
      final result = await service.validate(validateModel);
      final took = DateTime.now().difference(started);
      // ignore: avoid_print
      print('validate $validateModel: ${took.inMilliseconds} ms, load ${result.loadTime?.inMilliseconds} ms');
      expect(result.present, isTrue);
      expect(result.error, isNull);
      expect(took, greaterThan(localModelGatewayConnectTimeout), reason: 'otherwise this proves nothing');
    },
    skip: skip ?? (validateModel.isEmpty ? 'Set ALEMBRA_LMG_VALIDATE to a model that takes seconds to load' : null),
  );
}

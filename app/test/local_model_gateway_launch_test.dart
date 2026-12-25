// The desktop app's own Local Model Gateway (step B7): started with the app
// unless one answers, on the port it reports, stopped with the app; and the
// Doctor's warning when the client and the Local Model Gateway are out of step.

import 'dart:io';

import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/data/local_model_gateway/launcher_io.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/version.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

class FakeLauncher implements LocalModelGatewayLauncher {
  FakeLauncher(this.mock, {this.url, this.error});

  final MockOnDeviceService mock;
  final String? url;
  final Object? error;
  var starts = 0;
  var stops = 0;

  @override
  bool get canStart => true;

  @override
  bool get startsWithApp => true;

  @override
  Future<String?> start() async {
    starts++;
    if (error case final e?) throw e;
    mock.localModelGatewayState = LocalModelGatewayState.running;
    return url;
  }

  @override
  Future<void> stop() async => stops++;
}

/// A Local Model Gateway of another release than this client.
class OlderGateway extends MockOnDeviceService {
  OlderGateway({this.version = '0.0.9', this.api = localModelGatewayApi})
    : super(stepInterval: const Duration(milliseconds: 1));

  final String version;
  final int api;

  @override
  Future<LocalModelGatewayInfo> status() async {
    final info = await super.status();
    return LocalModelGatewayInfo(version: version, api: api, deviceId: info.deviceId, deviceName: info.deviceName);
  }
}

/// Another program on the Local Model Gateway's port: it answers, but not
/// as a Local Model Gateway.
class SomethingElse extends MockOnDeviceService {
  SomethingElse() : super(stepInterval: const Duration(milliseconds: 1));

  bool gatewayStarted = false;

  @override
  Future<LocalModelGatewayInfo> status() async {
    if (gatewayStarted) return super.status();
    throw const LocalModelGatewayException('Not Found', statusCode: 404);
  }
}

class StartsSomethingElse extends FakeLauncher {
  StartsSomethingElse(SomethingElse super.mock, {super.url});

  @override
  Future<String?> start() async {
    (mock as SomethingElse).gatewayStarted = true;
    return super.start();
  }
}

/// [appVersion] null stands for a build from source, which does not know its version.
Services withDevice(
  MockOnDeviceService onDevice,
  LocalModelGatewayLauncher launcher, {
  String? appVersion = alembraVersion,
}) {
  final s = fastServices();
  return Services(
    gateway: s.gateway,
    onDevice: onDevice,
    launcher: launcher,
    roster: s.roster,
    knowledgeCloud: s.knowledgeCloud,
    training: s.training,
    memory: s.memory,
    stewardship: s.stewardship,
    config: s.config,
    auth: s.auth,
    appVersion: appVersion,
  );
}

MockOnDeviceService stopped() =>
    MockOnDeviceService(stepInterval: const Duration(milliseconds: 1))
      ..localModelGatewayState = LocalModelGatewayState.stopped;

DoctorCheck gatewayCheck(AppState s) => s.doctorChecks.firstWhere((c) => c.id == DoctorCheckIds.localModelGateway);

void main() {
  group('one version number', () {
    test('compares releases, not builds', () {
      expect(releaseOf('v0.2.0'), '0.2.0');
      expect(releaseOf('0.2.0-5-g1a2b3c4'), '0.2.0');
      expect(releaseOf('0.2.0+3'), '0.2.0');
      expect(sameRelease('0.2.0-5-g1a2b3c4', '0.2.0'), isTrue);
      expect(sameRelease('0.2.0', '0.3.0'), isFalse);
    });

    test('the Doctor warns when the Local Model Gateway is of another release, and keeps checking', () async {
      final state = AppState(withDevice(OlderGateway(), const _NoLauncher()));
      await state.load();
      await state.runDoctor();
      final check = gatewayCheck(state);
      expect(check.status, CheckStatus.warn);
      expect(check.message, contains('version 0.0.9 and Alembra is $alembraVersion'));
      expect(check.remediationId, Remediations.installLocalModelGateway);
      // A warning, not a blocker: the other checks run and models work.
      expect(state.doctorChecks.firstWhere((c) => c.id == DoctorCheckIds.ollama).status, CheckStatus.pass);
      expect(state.deviceBlocker, isNull);
      expect(state.localModelGatewayMismatch, isNull);
    });

    test('a build from source does not know its version, so it does not compare releases', () async {
      final state = AppState(withDevice(OlderGateway(), const _NoLauncher(), appVersion: null));
      await state.load();
      await state.runDoctor();
      expect(gatewayCheck(state).status, CheckStatus.pass);
    });

    test('a Local Model Gateway older than the interface the client needs is a blocker', () async {
      // A Local Model Gateway from before step C2 reports no interface at all.
      final mock = OlderGateway(version: '0.1.0-176-g4eafca4', api: 0)
        ..localModelGatewayState = LocalModelGatewayState.stopped;
      final state = AppState(withDevice(mock, FakeLauncher(mock, url: 'http://127.0.0.1:4002'), appVersion: null));
      await state.load();
      await state.runDoctor();
      final check = gatewayCheck(state);
      expect(check.status, CheckStatus.fail);
      expect(check.measured, startsWith('Out of date: 0.1.0-176-g4eafca4'));
      expect(check.message, contains('older than this copy of Alembra needs'));
      expect(check.remediationId, Remediations.updateLocalModelGateway);
      expect(state.deviceBlocker?.id, DoctorCheckIds.localModelGateway);
      final m = state.localModelGatewayMismatch!;
      expect(m.gatewayOutOfDate, isTrue);
      expect(m.startedByApp, isTrue);
      expect(m.builtFromSource, isTrue);
      expect(m.url, 'http://127.0.0.1:4002');
    });

    test('a Local Model Gateway newer than the client warns that Alembra needs updating', () async {
      final state = AppState(
        withDevice(OlderGateway(version: '0.9.0', api: localModelGatewayApi + 1), const _NoLauncher()),
      );
      await state.load();
      await state.runDoctor();
      final check = gatewayCheck(state);
      expect(check.status, CheckStatus.warn);
      expect(check.message, contains('Update Alembra'));
      expect(state.deviceBlocker, isNull);
      final m = state.localModelGatewayMismatch!;
      expect(m.gatewayOutOfDate, isFalse);
      expect(m.startedByApp, isFalse);
      expect(m.builtFromSource, isFalse);
    });

    test('reads the interface the Local Model Gateway reports, and none as 0', () async {
      for (final (body, api) in [('', 0), (',"api":1', 1)]) {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((r) {
          r.response.headers.contentType = ContentType.json;
          r.response
            ..write('{"version":"0.1.0","deviceId":"d","deviceName":"n"$body}')
            ..close();
        });
        try {
          final info = await HttpOnDeviceService(baseUrl: 'http://127.0.0.1:${server.port}').status();
          expect(info.api, api);
        } finally {
          await server.close(force: true);
        }
      }
    });
  });

  group('started with the app', () {
    test('starts it when none answers, and uses the URL it reports', () async {
      final mock = stopped();
      final launcher = FakeLauncher(mock, url: 'http://127.0.0.1:4002');
      final state = AppState(withDevice(mock, launcher));
      await state.load();
      expect(launcher.starts, 1);
      expect(state.localModelGatewayUrl, 'http://127.0.0.1:4002');
      expect(state.config.localModelGatewayUrl, AppConfig.defaultLocalModelGatewayUrl, reason: 'Settings unchanged');
      await state.runDoctor();
      expect(gatewayCheck(state).status, CheckStatus.pass);
      expect(gatewayCheck(state).measured, endsWith('http://127.0.0.1:4002'));

      // Loading again (Reset sample data) does not start a second one.
      await state.load();
      expect(launcher.starts, 1);

      await state.stopLocalModelGateway();
      expect(launcher.stops, 1);
    });

    test('a URL chosen in Settings wins over the port it got', () async {
      final mock = stopped();
      final state = AppState(withDevice(mock, FakeLauncher(mock, url: 'http://127.0.0.1:4002')));
      await state.load();
      await state.saveConfig(state.config.copy()..localModelGatewayUrl = 'http://127.0.0.1:4500');
      expect(state.localModelGatewayUrl, 'http://127.0.0.1:4500');
    });

    test('starts it on another port when another program has 4001', () async {
      final mock = SomethingElse();
      final launcher = StartsSomethingElse(mock, url: 'http://127.0.0.1:41234');
      final state = AppState(withDevice(mock, launcher));
      await state.load();
      expect(launcher.starts, 1);
      expect(state.localModelGatewayUrl, 'http://127.0.0.1:41234');
    });

    test('the Doctor says when another program answers at the URL', () async {
      final state = AppState(withDevice(SomethingElse(), const _NoLauncher()));
      await state.load();
      await state.runDoctor();
      expect(gatewayCheck(state).status, CheckStatus.fail);
      expect(gatewayCheck(state).measured, startsWith('Something else answers at'));
      expect(gatewayCheck(state).remediationId, Remediations.setLocalModelGatewayUrl);
    });

    test('does not start one when one already answers', () async {
      final mock = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
      final launcher = FakeLauncher(mock);
      await AppState(withDevice(mock, launcher)).load();
      expect(launcher.starts, 0);
    });

    test('says why it could not be started, and can be started from the Doctor', () async {
      final mock = stopped();
      final failing = FakeLauncher(mock, error: StateError('The Local Model Gateway stopped (exit code 1)'));
      final state = AppState(withDevice(mock, failing))..simulateWeb = false;
      await state.load();
      await state.runDoctor();
      expect(gatewayCheck(state).status, CheckStatus.fail);
      expect(gatewayCheck(state).message, contains('could not be started: Bad state: The Local Model Gateway stopped'));
      expect(state.deviceBlocker?.id, DoctorCheckIds.localModelGateway);
    });
  });

  group('BundledLocalModelGatewayLauncher', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('lmg'));
    tearDown(() => dir.deleteSync(recursive: true));

    File script(String body) {
      final f = File('${dir.path}/gateway')..writeAsStringSync('#!/bin/sh\n$body\n');
      Process.runSync('chmod', ['+x', f.path]);
      return f;
    }

    test('starts it, reads the URL it reports, and stops it', () async {
      // Stands in for the Local Model Gateway: answers GET /api/v1/device.
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        r.response.headers.contentType = ContentType.json;
        r.response
          ..write('{"version":"$alembraVersion","deviceId":"d","deviceName":"n"}')
          ..close();
      });
      final url = 'http://127.0.0.1:${server.port}';
      final exe = script('echo "\$@" > "${dir.path}/args"\necho "$listeningPrefix$url"\nexec sleep 30');
      final launcher = BundledLocalModelGatewayLauncher(exe.path, logFile: File('${dir.path}/log/lmg.log'));
      try {
        expect(await launcher.start(), url);
        expect(launcher.url, url);
        expect(
          File('${dir.path}/args').readAsStringSync().trim(),
          '--device --port 4001 --port-fallback --parent-pid $pid',
        );
        // Started again while it runs: the same one.
        expect(await launcher.start(), url);
        await launcher.stop();
        expect(launcher.url, isNull);
        expect(File('${dir.path}/log/lmg.log').readAsStringSync(), contains(listeningPrefix));
      } finally {
        await launcher.stop();
        await server.close(force: true);
      }
    }, skip: Platform.isWindows ? 'Uses a shell script' : null);

    test('reports why it stopped before it listened', () async {
      final exe = script('echo "Address already in use" >&2\nexit 3');
      final launcher = BundledLocalModelGatewayLauncher(exe.path);
      await expectLater(
        launcher.start(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            allOf(contains('exit code 3'), contains('Address already in use')),
          ),
        ),
      );
      expect(launcher.url, isNull);
    }, skip: Platform.isWindows ? 'Uses a shell script' : null);

    test('is found only when the build bundles it', () {
      // The test runner is not a bundle with lib/alembra-local-model-gateway.
      expect(
        bundledLocalModelGatewayLauncher(),
        Platform.environment['ALEMBRA_LOCAL_MODEL_GATEWAY'] == null ? isNull : isNotNull,
      );
    });
  });

  group('where each desktop build keeps it', () {
    test('beside the program in lib/ on Linux and Windows, in Contents/Resources on macOS', () {
      expect(
        bundledLocalModelGatewayPath('/opt/alembra/alembra', os: 'linux'),
        '/opt/alembra/lib/alembra-local-model-gateway/alembra-local-model-gateway',
      );
      expect(
        bundledLocalModelGatewayPath(r'C:\Program Files\Alembra\alembra.exe', os: 'windows'),
        r'C:\Program Files\Alembra\lib\alembra-local-model-gateway\alembra-local-model-gateway.exe',
      );
      expect(
        bundledLocalModelGatewayPath('/Applications/Alembra.app/Contents/MacOS/Alembra', os: 'macos'),
        '/Applications/Alembra.app/Contents/Resources/alembra-local-model-gateway/alembra-local-model-gateway',
      );
    });

    test('its log sits beside the app’s own on each system', () {
      expect(
        localModelGatewayLogFile({'HOME': '/home/a'}, os: 'linux')!.path,
        '/home/a/.local/state/alembra/local-model-gateway.log',
      );
      expect(
        localModelGatewayLogFile({'HOME': '/home/a', 'XDG_STATE_HOME': '/s'}, os: 'linux')!.path,
        '/s/alembra/local-model-gateway.log',
      );
      expect(
        localModelGatewayLogFile({'HOME': '/Users/a'}, os: 'macos')!.path,
        '/Users/a/Library/Logs/Alembra/local-model-gateway.log',
      );
      expect(
        localModelGatewayLogFile({'LOCALAPPDATA': r'C:\Users\a\AppData\Local'}, os: 'windows')!.path,
        r'C:\Users\a\AppData\Local\Alembra\logs\local-model-gateway.log',
      );
      expect(localModelGatewayLogFile({}, os: 'windows'), isNull);
    });
  });
}

class _NoLauncher implements LocalModelGatewayLauncher {
  const _NoLauncher();

  @override
  bool get canStart => false;

  @override
  bool get startsWithApp => false;

  @override
  Future<String?> start() async => null;

  @override
  Future<void> stop() async {}
}

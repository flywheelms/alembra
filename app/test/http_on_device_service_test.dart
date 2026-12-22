// The real OnDeviceService over HTTP (step B6), against a fake dio adapter
// that plays the Local Model Gateway's answers.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/data/local_model_gateway/sse.dart';
import 'package:alembra/domain/on_device.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Handler = FutureOr<ResponseBody> Function(RequestOptions options, String? body, Future<void>? cancel);

class FakeAdapter implements HttpClientAdapter {
  final routes = <String, Handler>{};
  final requests = <RequestOptions>[];

  void on(String method, String path, Handler handler) => routes['$method $path'] = handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final body = requestStream == null ? null : utf8.decode(await requestStream.expand((c) => c).toList());
    final handler = routes['${options.method} ${options.uri.path}'];
    if (handler == null) {
      throw DioException.connectionError(requestOptions: options, reason: 'Connection refused');
    }
    return handler(options, body, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(Object? value, {int status = 200}) => ResponseBody.fromString(
  jsonEncode(value),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

ResponseBody noContent() => ResponseBody.fromString('', 204);

String sse(String event, Object data) => 'event: $event\ndata: ${jsonEncode(data)}\n\n';

ResponseBody events(Stream<String> chunks) => ResponseBody(
  chunks.map((c) => Uint8List.fromList(utf8.encode(c))),
  200,
  headers: {
    Headers.contentTypeHeader: ['text/event-stream'],
  },
);

void main() {
  late FakeAdapter adapter;
  late HttpOnDeviceService service;
  var denied = false;

  setUp(() {
    adapter = FakeAdapter();
    denied = false;
    service = HttpOnDeviceService(
      baseUrl: 'http://127.0.0.1:4001/',
      adapter: adapter,
      localNetworkDenied: () async => denied,
    );
  });

  test('reads the Local Model Gateway and the machine', () async {
    adapter.on('GET', '/api/v1/device', (_, _, _) => json({'version': '0.1.0', 'deviceId': 'd1', 'deviceName': 'ws'}));
    adapter.on(
      'GET',
      '/api/v1/device/hardware',
      (_, _, _) => json({
        'os': 'linux',
        'arch': 'x86_64',
        'cpuCores': 24,
        'ramGb': 65.7,
        'diskFreeGb': 812,
        'gpuName': 'NVIDIA GeForce RTX 5090 Laptop GPU',
        'vramTotalGb': 23.9,
        'vramFreeGb': 22.1,
        'unifiedMemory': false,
      }),
    );
    final info = await service.status();
    expect((info.version, info.deviceId, info.deviceName), ('0.1.0', 'd1', 'ws'));
    final hw = await service.hardwareProfile();
    expect(hw.cpuCores, 24);
    expect(hw.diskFreeGb, 812.0);
    expect(hw.gpuMemoryGb, 23.9);
    // The trailing slash in Settings is not doubled.
    expect(adapter.requests.first.uri.toString(), 'http://127.0.0.1:4001/api/v1/device');
  });

  test('parses models, checks, the catalog and loaded models', () async {
    adapter.on(
      'GET',
      '/api/v1/device/models',
      (_, _, _) => json([
        {
          'providerModelId': 'gemma3:12b',
          'sizeBytes': 8149190253,
          'modifiedAt': '2026-12-02T10:00:00Z',
          'quantization': 'Q4_K_M',
          'parameterSize': '12.2B',
          'family': 'gemma3',
          'kvBytesPerToken': 401408,
        },
      ]),
    );
    adapter.on(
      'GET',
      '/api/v1/device/doctor',
      (_, _, _) => json([
        {
          'id': 'ollama',
          'label': 'Ollama',
          'status': 'warn',
          'measured': '0.32.1',
          'message': 'A newer release is available.',
          'remediationId': null,
          'updateVersion': '0.40.25',
        },
      ]),
    );
    adapter.on(
      'GET',
      '/api/v1/hf/search',
      (o, _, _) => json([
        {
          'repoId': 'unsloth/gemma-3-12b-it-GGUF',
          'downloads': 412000,
          'lastModified': '2026-11-01T00:00:00.000Z',
          'license': 'gemma',
          'specialty': null,
        },
      ]),
    );
    adapter.on(
      'GET',
      '/api/v1/device/ps',
      (_, _, _) => json([
        {'providerModelId': 'gemma3:12b', 'vramGb': 9.4, 'expiresAt': null},
      ]),
    );

    final m = (await service.listInstalled()).single;
    expect(m.providerModelId, 'gemma3:12b');
    expect(m.modifiedAt.toUtc(), DateTime.utc(2026, 12, 2, 10));
    expect(m.kvBytesPerToken, 401408);

    final check = (await service.runDoctor()).single;
    expect(check.status, CheckStatus.warn);
    expect(check.updateVersion, '0.40.25');

    final hf = (await service.search('gemma 3', limit: 5)).single;
    expect(hf.license, 'gemma');
    expect(adapter.requests.last.uri.queryParameters, {'q': 'gemma 3', 'limit': '5'});

    expect((await service.loaded()).single.expiresAt, isNull);
  });

  test('reads the smoke test durations from milliseconds, and sends keepAlive', () async {
    final bodies = <String?>[];
    adapter.on('POST', '/api/v1/device/models/hf.co/unsloth/Qwen3-GGUF%3AQ4_K_M/validate', (_, body, _) {
      bodies.add(body);
      return json({
        'checkedAt': '2026-12-20T09:00:00Z',
        'present': true,
        'streamed': true,
        'cleanStop': true,
        'complete': true,
        'loadTimeMs': 2410.5,
        'timeToFirstTokenMs': 87,
        'tokensPerSecond': 142.3,
        'residentVramGb': 18.9,
        'capabilities': ['completion', 'thinking'],
        'error': null,
      });
    });
    final r = await service.validate('hf.co/unsloth/Qwen3-GGUF:Q4_K_M');
    expect(r.passed, isTrue);
    expect(r.loadTime, const Duration(microseconds: 2410500));
    expect(r.timeToFirstToken, const Duration(milliseconds: 87));
    expect(r.capabilities, {'completion', 'thinking'});
    expect(bodies.single, anyOf(isNull, isEmpty));

    await service.validate('hf.co/unsloth/Qwen3-GGUF:Q4_K_M', keepAlive: '30m');
    expect(jsonDecode(bodies.last!), {'keepAlive': '30m'});
  });

  test('an unreachable Local Model Gateway, and one the browser blocks', () async {
    await expectLater(
      service.status(),
      throwsA(isA<LocalModelGatewayUnreachableException>().having((e) => e.localNetworkDenied, 'denied', isFalse)),
    );
    denied = true;
    await expectLater(
      service.status(),
      throwsA(isA<LocalModelGatewayUnreachableException>().having((e) => e.localNetworkDenied, 'denied', isTrue)),
    );
  });

  test('Offline Lock refusals, and the Local Model Gateway\'s own explanations', () async {
    adapter.on(
      'GET',
      '/api/v1/hf/recommended',
      (_, _, _) => json({'detail': 'Offline Lock is on, so nothing leaves this computer.'}, status: 403),
    );
    adapter.on(
      'POST',
      '/api/v1/device/ollama/start',
      (_, _, _) => json({'detail': 'Ollama runs as a system service: start it with systemctl.'}, status: 409),
    );
    await expectLater(
      service.recommended(),
      throwsA(isA<OfflineLockedException>().having((e) => e.what, 'what', 'Hugging Face')),
    );
    await expectLater(
      service.startOllama(),
      throwsA(
        isA<LocalModelGatewayException>()
            .having((e) => e.statusCode, 'status', 409)
            .having((e) => '$e', 'message', 'Ollama runs as a system service: start it with systemctl.'),
      ),
    );
  });

  test('the token is sent once and only acceptance comes back', () async {
    String? sent;
    adapter.on('PUT', '/api/v1/device/hf-token', (_, body, _) {
      sent = body;
      return json({'accepted': true});
    });
    expect(await service.setHfToken('hf_abc'), isTrue);
    expect(jsonDecode(sent!), {'token': 'hf_abc'});
  });

  test('no Ollama key is null; other routes send what they should', () async {
    adapter.on('GET', '/api/v1/device/ollama/public-key', (_, _, _) => json({'detail': 'none'}, status: 404));
    expect(await service.ollamaPublicKey(), isNull);
    adapter.on('GET', '/api/v1/device/ollama/public-key', (_, _, _) => json({'publicKey': 'ssh-ed25519 AAAA'}));
    expect(await service.ollamaPublicKey(), 'ssh-ed25519 AAAA');

    String? lock;
    adapter.on('PUT', '/api/v1/device/offline-lock', (_, body, _) {
      lock = body;
      return noContent();
    });
    await service.setOfflineLock(true);
    expect(jsonDecode(lock!), {'on': true});

    adapter.on('DELETE', '/api/v1/device/models/gemma3%3A12b', (_, _, _) => noContent());
    await service.remove('gemma3:12b');

    final loads = <String?>[];
    adapter.on('POST', '/api/v1/device/models/gemma3%3A12b/load', (_, body, _) {
      loads.add(body);
      return noContent();
    });
    await service.load('gemma3:12b', keepAlive: '-1');
    await service.load('gemma3:12b');
    expect(jsonDecode(loads.first!), {'keepAlive': '-1'});
    expect(loads.last, anyOf(isNull, isEmpty));
  });

  test('a pull streams its progress', () async {
    adapter.on(
      'POST',
      '/api/v1/device/models/pull',
      (_, body, _) => events(
        Stream.fromIterable([
          sse('progress', {'phase': 'starting', 'completedBytes': 0, 'totalBytes': 0}),
          // An event split across chunks.
          sse('progress', {'phase': 'downloading', 'completedBytes': 50, 'totalBytes': 100}).substring(0, 20),
          sse('progress', {'phase': 'downloading', 'completedBytes': 50, 'totalBytes': 100}).substring(20),
          sse('progress', {'phase': 'done', 'completedBytes': 100, 'totalBytes': 100}),
        ]),
      ),
    );
    final phases = await service.pull('gemma3:1b').map((p) => (p.phase, p.fraction)).toList();
    expect(phases, [(PullPhase.starting, 0.0), (PullPhase.downloading, 0.5), (PullPhase.done, 1.0)]);
    expect(adapter.requests.single.headers['Accept'], 'text/event-stream');
  });

  test('a pull that fails, before and after it starts', () async {
    adapter.on(
      'POST',
      '/api/v1/device/models/pull',
      (_, _, _) => events(
        Stream.fromIterable([
          sse('progress', {'phase': 'downloading', 'completedBytes': 1, 'totalBytes': 9}),
          sse('error', {'message': 'The download stopped: connection reset.'}),
        ]),
      ),
    );
    final seen = <Object>[];
    await service.pull('gemma3:1b').handleError(seen.add).drain<void>();
    expect(seen.single, isA<LocalModelGatewayException>().having((e) => e.message, 'message', contains('reset')));

    adapter.on(
      'POST',
      '/api/v1/device/models/pull',
      (_, _, _) => json({'detail': 'Offline Lock is on, so nothing can be downloaded.'}, status: 403),
    );
    await expectLater(service.pull('gemma3:1b').drain<void>(), throwsA(isA<OfflineLockedException>()));

    adapter.on(
      'POST',
      '/api/v1/device/models/pull',
      (_, _, _) => json({'detail': 'No model named nope.'}, status: 404),
    );
    await expectLater(
      service.pull('nope').drain<void>(),
      throwsA(isA<LocalModelGatewayException>().having((e) => e.statusCode, 'status', 404)),
    );
  });

  test('cancelling a pull aborts the request', () async {
    final chunks = StreamController<String>();
    final aborted = Completer<void>();
    adapter.on('POST', '/api/v1/device/models/pull', (_, _, cancel) {
      cancel?.then((_) => aborted.complete());
      return events(chunks.stream);
    });
    final first = Completer<PullProgress>();
    final sub = service.pull('gemma3:1b').listen(first.complete);
    chunks.add(sse('progress', {'phase': 'downloading', 'completedBytes': 1, 'totalBytes': 9}));
    expect((await first.future).completedBytes, 1);
    await sub.cancel();
    await aborted.future.timeout(const Duration(seconds: 1));
    expect(chunks.hasListener, isFalse);
  });

  test('an Ollama update streams its steps, and its failures are update failures', () async {
    adapter.on(
      'POST',
      '/api/v1/device/ollama/update',
      (_, _, _) => events(
        Stream.fromIterable([
          for (final phase in ['downloading', 'stopping', 'installing'])
            sse('progress', {'phase': phase, 'completedBytes': 0, 'totalBytes': 0}),
          sse('error', {'message': 'The password prompt was dismissed; Ollama is back on 0.32.1.'}),
        ]),
      ),
    );
    final phases = <OllamaUpdatePhase>[];
    Object? error;
    await service.updateOllama().handleError((Object e) => error = e).forEach((p) => phases.add(p.phase));
    expect(phases, [OllamaUpdatePhase.downloading, OllamaUpdatePhase.stopping, OllamaUpdatePhase.installing]);
    expect(error, isA<OllamaUpdateException>().having((e) => e.message, 'message', contains('dismissed')));

    adapter.on(
      'POST',
      '/api/v1/device/ollama/update',
      (_, _, _) => json({'detail': 'An update is already running.'}, status: 409),
    );
    await expectLater(
      service.updateOllama().drain<void>(),
      throwsA(isA<OllamaUpdateException>().having((e) => e.message, 'message', 'An update is already running.')),
    );
  });

  test('the URL follows Settings', () async {
    adapter.on('GET', '/api/v1/device', (_, _, _) => json({'version': '1', 'deviceId': 'd', 'deviceName': 'n'}));
    service.baseUrl = 'http://localhost:4100';
    await service.status();
    expect(adapter.requests.single.uri.toString(), 'http://localhost:4100/api/v1/device');
  });

  group('parseSse', () {
    Future<List<SseEvent>> parse(List<String> chunks) =>
        parseSse(Stream.fromIterable(chunks.map(utf8.encode))).toList();

    test('fields, joined data lines, comments and CRLF', () async {
      final e = await parse([': keep-alive\r\n', 'event: progress\r\ndata: a\r\n', 'data: b\r\n\r\n', 'data: x\n\n']);
      expect(e.map((e) => (e.event, e.data)), [('progress', 'a\nb'), ('message', 'x')]);
    });

    test('a multi-byte character split across chunks', () async {
      final bytes = utf8.encode('data: café\n\n');
      final e = await parseSse(Stream.fromIterable([bytes.sublist(0, 9), bytes.sublist(9)])).toList();
      expect(e.single.data, 'café');
    });
  });
}

/// The real [OnDeviceService]: the Local Model Gateway's HTTP API (step B6;
/// gateway/README.md). The same code runs on web and desktop; only the
/// adapter under dio differs ([streamingAdapter]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../domain/models.dart';
import '../repositories.dart';
import 'platform.dart';
import 'sse.dart';

/// How long the Local Model Gateway has to accept a connection. It runs on
/// this machine, so a short wait is enough to tell that it is not running.
const localModelGatewayConnectTimeout = Duration(seconds: 3);

class HttpOnDeviceService implements OnDeviceService, LocalModelGatewayEndpoint {
  HttpOnDeviceService({
    required String baseUrl,
    HttpClientAdapter? adapter,
    Future<bool> Function()? localNetworkDenied,
  }) : _localNetworkDenied = localNetworkDenied ?? _platformLocalNetworkDenied,
       _dio = Dio(BaseOptions(connectTimeout: localModelGatewayConnectTimeout)) {
    _dio.httpClientAdapter = adapter ?? streamingAdapter();
    this.baseUrl = baseUrl;
  }

  final Dio _dio;
  final Future<bool> Function() _localNetworkDenied;

  static Future<bool> _platformLocalNetworkDenied() => localNetworkDenied();

  @override
  String get baseUrl => _dio.options.baseUrl;

  @override
  set baseUrl(String url) => _dio.options.baseUrl = url.replaceFirst(RegExp(r'/+$'), '');

  /// Answers whether a Local Model Gateway answers at [baseUrl], within
  /// [timeout]. Used at startup to choose this service over the sample one.
  static Future<bool> answers(String baseUrl, {Duration timeout = const Duration(milliseconds: 1500)}) async {
    if (baseUrl.isEmpty) return false;
    final dio = Dio(BaseOptions(connectTimeout: timeout, receiveTimeout: timeout))
      ..httpClientAdapter = streamingAdapter();
    try {
      final r = await dio.get<Map<String, dynamic>>('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}/api/v1/device');
      return r.data?['deviceId'] is String;
    } catch (_) {
      return false;
    } finally {
      dio.close(force: true);
    }
  }

  // ── Requests ─────────────────────────────────────────────────────────────

  static String _model(String providerModelId) => providerModelId.split('/').map(Uri.encodeComponent).join('/');

  Future<T?> _request<T>(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
    String? what,
    Map<String, Object?>? headers,
  }) async {
    try {
      final r = await _dio.request<T>(
        path,
        data: data,
        queryParameters: query,
        options: Options(method: method, headers: headers),
      );
      return r.data;
    } catch (e) {
      throw await _mapError(e, what);
    }
  }

  Future<Map<String, dynamic>> _object(
    String method,
    String path, {
    Object? data,
    String? what,
    Map<String, Object?>? headers,
  }) async =>
      (await _request<Map<String, dynamic>>(method, path, data: data, what: what, headers: headers)) ?? const {};

  Future<List<Map<String, dynamic>>> _list(String path, {Map<String, dynamic>? query, String? what}) async =>
      ((await _request<List<dynamic>>('GET', path, query: query, what: what)) ?? const []).cast<Map<String, dynamic>>();

  /// The domain exception for a failed request: unreachable, refused by
  /// Offline Lock, or the Local Model Gateway's own explanation.
  Future<Exception> _mapError(Object e, String? what) async {
    if (e is! DioException) {
      return e is Exception ? e : LocalModelGatewayException('$e');
    }
    final response = e.response;
    if (response == null) {
      return switch (e.type) {
        DioExceptionType.connectionError || DioExceptionType.connectionTimeout || DioExceptionType.unknown =>
          LocalModelGatewayUnreachableException(localNetworkDenied: await _localNetworkDenied()),
        _ => LocalModelGatewayException(e.message ?? '$e'),
      };
    }
    final status = response.statusCode ?? 0;
    final detail = await _detail(response.data) ?? response.statusMessage ?? 'HTTP $status';
    if (status == 403 && detail.contains('Offline Lock')) return OfflineLockedException(what ?? 'this request');
    return LocalModelGatewayException(detail, statusCode: status);
  }

  /// FastAPI's `{"detail": …}`, from a parsed body or a streamed one.
  static Future<String?> _detail(Object? data) async {
    Object? body = data;
    if (data is ResponseBody) {
      final text = await utf8.decodeStream(data.stream);
      try {
        body = jsonDecode(text);
      } on FormatException {
        return text.isEmpty ? null : text;
      }
    }
    if (body is Map && body['detail'] != null) {
      final detail = body['detail'];
      // Validation errors are a list of {msg: …}.
      if (detail is List) return detail.map((d) => d is Map ? d['msg'] : d).join('; ');
      return '$detail';
    }
    return body is String && body.isNotEmpty ? body : null;
  }

  /// A POST answered with server-sent events: `progress` events parsed by
  /// [parse], and an `error` event thrown as [failure]; [asFailure] turns an
  /// HTTP refusal into the same kind of failure. Cancelling the
  /// subscription aborts the request, which cancels the work on the Local
  /// Model Gateway (a pull, or the download step of an update).
  Stream<T> _events<T>(
    String path, {
    Object? data,
    required T Function(Map<String, dynamic>) parse,
    required Exception Function(String message) failure,
    Exception Function(LocalModelGatewayException refusal)? asFailure,
    required String what,
  }) => _sse<T>(
    path,
    data: data,
    onEvent: (event, body, out) {
      switch (event) {
        case 'progress':
          out.add(parse(body));
        case 'error':
          out.addError(failure('${body['message'] ?? 'It did not finish.'}'));
      }
    },
    // The Local Model Gateway's refusal of the whole request, such as an
    // update already running, reads as the stream's own failure.
    onFailure: (error) => error is LocalModelGatewayException ? (asFailure?.call(error) ?? error) : error,
    what: what,
  );

  /// A POST answered with server-sent events, each carrying JSON, handed to
  /// [onEvent]. A failed request, or a connection lost mid-stream, is mapped
  /// as [_mapError] does, then by [onFailure]. [onEnd] runs when the stream
  /// ends normally, before it closes. Cancelling the subscription aborts the
  /// request.
  Stream<T> _sse<T>(
    String path, {
    Object? data,
    required void Function(String event, Map<String, dynamic> body, StreamController<T> out) onEvent,
    required Exception Function(Exception error) onFailure,
    void Function(StreamController<T> out)? onEnd,
    required String what,
  }) {
    final cancel = CancelToken();
    StreamSubscription<SseEvent>? events;
    var cancelled = false;
    late final StreamController<T> out;
    out = StreamController<T>(
      onListen: () async {
        try {
          final r = await _dio.post<ResponseBody>(
            path,
            data: data,
            cancelToken: cancel,
            options: Options(responseType: ResponseType.stream, headers: {'Accept': 'text/event-stream'}),
          );
          if (cancelled) return;
          events = parseSse(r.data!.stream).listen(
            (e) => onEvent(e.event, jsonDecode(e.data) as Map<String, dynamic>, out),
            onError: (Object e) async {
              if (!cancelled) out.addError(onFailure(await _mapError(e, what)));
            },
            onDone: () {
              if (!out.isClosed) onEnd?.call(out);
              out.close();
            },
            cancelOnError: false,
          );
        } catch (e) {
          if (cancelled) return;
          out.addError(onFailure(await _mapError(e, what)));
          await out.close();
        }
      },
      onCancel: () {
        cancelled = true;
        cancel.cancel();
        unawaited(events?.cancel());
      },
    );
    return out.stream;
  }

  /// [providerModelId]'s answer to [messages] (Consultation C2):
  /// `POST /api/v1/device/models/{name}/chat`. The Local Model Gateway sends
  /// the model's settings to Ollama. Every failure is a
  /// [CompletionException]; the reasoning of a thinking model is not shown
  /// yet, and is dropped. Cancelling the subscription closes the connection,
  /// which stops the model.
  Stream<CompletionEvent> chat(
    String providerModelId,
    List<ChatMessage> messages, {
    String? systemPrompt,
    double? temperature,
    int? contextWindow,
    String? keepAlive,
    double? topP,
    int? maxTokens,
  }) => _chat('/api/v1/device/models/${_model(providerModelId)}/chat', {
    'messages': _messages(messages),
    'systemPrompt': ?systemPrompt,
    'temperature': ?temperature,
    'contextWindow': ?contextWindow,
    'keepAlive': ?keepAlive,
    // Older Local Model Gateways ignore these (D70).
    'topP': ?topP,
    'maxTokens': ?maxTokens,
  });

  static List<Map<String, Object>> _messages(List<ChatMessage> messages) => [
    for (final m in messages)
      {
        'role': m.role.name,
        'content': m.content,
        // Older Local Model Gateways ignore images (D92).
        if (m.images.isNotEmpty) 'images': m.images,
      },
  ];

  /// An answer streamed from [path]: `token`, `usage` and `error` events; a
  /// hosted model's first `route` event is not part of the answer.
  Stream<CompletionEvent> _chat(String path, Map<String, Object?> data) {
    var finished = false;
    return _sse<CompletionEvent>(
      path,
      data: data,
      onEvent: (event, body, out) {
        switch (event) {
          case 'token':
            out.add(CompletionText(body['text'] as String? ?? ''));
          case 'usage':
            finished = true;
            final ms = body['totalMs'] as int?;
            out.add(
              CompletionUsage(
                promptTokens: body['promptTokens'] as int?,
                tokens: body['tokens'] as int?,
                tokensPerSecond: (body['tokensPerSecond'] as num?)?.toDouble(),
                duration: ms == null ? null : Duration(milliseconds: ms),
                cost: (body['cost'] as num?)?.toDouble(),
              ),
            );
          case 'error':
            finished = true;
            final failure = ResponseFailure.values.asNameMap()[body['failure']] ?? ResponseFailure.other;
            out.addError(CompletionException(failure, '${body['message'] ?? 'The answer failed.'}'));
        }
      },
      onEnd: (out) {
        if (!finished) {
          out.addError(
            const CompletionException(
              ResponseFailure.other,
              'The answer was cut off: the Local Model Gateway stopped.',
            ),
          );
        }
      },
      onFailure: (error) => error is CompletionException
          ? error
          : CompletionException(ResponseFailure.other, switch (error) {
              LocalModelGatewayException(:final message) => message,
              _ => '$error.',
            }),
      what: 'answering',
    );
  }

  // ── OnDeviceService ──────────────────────────────────────────────────────

  @override
  Future<LocalModelGatewayInfo> status() async {
    final j = await _object('GET', '/api/v1/device');
    return LocalModelGatewayInfo(
      version: j['version'] as String,
      deviceId: j['deviceId'] as String,
      deviceName: j['deviceName'] as String,
      api: (j['api'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  Future<HardwareProfile> hardwareProfile() async => hardwareFromJson(await _object('GET', '/api/v1/device/hardware'));

  @override
  Future<List<InstalledModel>> listInstalled() async =>
      (await _list('/api/v1/device/models')).map(installedFromJson).toList();

  @override
  Future<List<DoctorCheck>> runDoctor() async => (await _list('/api/v1/device/doctor')).map(checkFromJson).toList();

  @override
  Future<DoctorCheck> recheck(String checkId) async =>
      checkFromJson(await _object('POST', '/api/v1/device/doctor/${Uri.encodeComponent(checkId)}'));

  @override
  Future<List<HfModel>> recommended() async =>
      (await _list('/api/v1/hf/recommended', what: 'Hugging Face')).map(hfModelFromJson).toList();

  @override
  Future<List<HfModel>> search(String query, {int limit = 20}) async => (await _list(
    '/api/v1/hf/search',
    query: {'q': query, 'limit': limit},
    what: 'Hugging Face search',
  )).map(hfModelFromJson).toList();

  @override
  Future<List<GgufFile>> files(String repoId) async =>
      (await _list('/api/v1/hf/models/${_model(repoId)}/files', what: 'Hugging Face')).map(ggufFromJson).toList();

  @override
  Stream<PullProgress> pull(String providerModelId) => _events(
    '/api/v1/device/models/pull',
    data: {'model': providerModelId},
    parse: pullProgressFromJson,
    failure: LocalModelGatewayException.new,
    what: 'Downloads',
  );

  @override
  Future<void> remove(String providerModelId) =>
      _request<void>('DELETE', '/api/v1/device/models/${_model(providerModelId)}');

  @override
  Future<ValidationResult> validate(String providerModelId, {String? keepAlive}) async => validationFromJson(
    await _object(
      'POST',
      '/api/v1/device/models/${_model(providerModelId)}/validate',
      data: keepAlive == null ? null : {'keepAlive': keepAlive},
    ),
  );

  @override
  Future<List<LoadedModel>> loaded() async => (await _list('/api/v1/device/ps')).map(loadedFromJson).toList();

  @override
  Future<void> load(String providerModelId, {String? keepAlive}) => _request<void>(
    'POST',
    '/api/v1/device/models/${_model(providerModelId)}/load',
    data: keepAlive == null ? null : {'keepAlive': keepAlive},
  );

  @override
  Future<void> unload(String providerModelId) =>
      _request<void>('POST', '/api/v1/device/models/${_model(providerModelId)}/unload');

  @override
  Future<(String, int)> documentText(List<int> bytes) async {
    final j = await _object(
      'POST',
      '/api/v1/device/documents/text',
      data: Stream.fromIterable([bytes]),
      what: 'reading a PDF',
      headers: {Headers.contentTypeHeader: 'application/pdf', Headers.contentLengthHeader: bytes.length},
    );
    return (j['text'] as String? ?? '', (j['pages'] as num?)?.toInt() ?? 0);
  }

  @override
  Future<void> startOllama() => _request<void>('POST', '/api/v1/device/ollama/start');

  @override
  Stream<OllamaUpdateProgress> updateOllama() => _events(
    '/api/v1/device/ollama/update',
    parse: updateProgressFromJson,
    failure: OllamaUpdateException.new,
    asFailure: (e) => OllamaUpdateException(e.message),
    what: 'Updating Ollama',
  );

  @override
  Future<bool> setHfToken(String token) async {
    final j = await _object(
      'PUT',
      '/api/v1/device/hf-token',
      data: {'token': token},
      what: 'Validating the token with Hugging Face',
    );
    return j['accepted'] == true;
  }

  @override
  Future<List<ProviderKey>> providerKeys() async {
    final j = await _object('GET', '/api/v1/device/providers');
    return [
      for (final p in (j['providers'] as List? ?? const []).cast<Map<String, dynamic>>())
        ProviderKey(
          id: p['id'] as String,
          label: p['label'] as String? ?? p['id'] as String,
          keyUrl: p['keyUrl'] as String? ?? '',
          status: p['status'] as String?,
          checkedAt: switch (p['checkedAt']) {
            final num t => DateTime.fromMillisecondsSinceEpoch((t * 1000).round()),
            _ => null,
          },
        ),
    ];
  }

  @override
  Future<bool> setProviderKey(String provider, String key) async {
    final j = await _object(
      'PUT',
      '/api/v1/device/providers/${Uri.encodeComponent(provider)}/key',
      data: {'key': key},
      what: 'Checking the key with its provider',
    );
    return j['accepted'] == true;
  }

  @override
  Future<({String url, String state})> connectOpenRouter() async {
    final j = await _object('POST', '/api/v1/device/providers/openrouter/connect', what: 'Connecting OpenRouter');
    return (url: j['url'] as String, state: j['state'] as String);
  }

  @override
  Future<OpenRouterConnectProgress> openRouterConnectProgress(String state) async {
    final j =
        await _request<Map<String, dynamic>>(
          'GET',
          '/api/v1/device/providers/openrouter/connect',
          query: {'state': state},
        ) ??
        const {};
    return OpenRouterConnectProgress(j['status'] as String? ?? 'unknown', j['message'] as String?);
  }

  @override
  Future<HostedRoute> hostedRoute(String openRouterId) async => hostedRouteFromJson(
    await _request<Map<String, dynamic>>('GET', '/api/v1/device/hosted/route', query: {'model': openRouterId}) ??
        const {},
  );

  @override
  Stream<CompletionEvent> hostedChat(
    String openRouterId,
    List<ChatMessage> messages, {
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
  }) => _chat('/api/v1/device/hosted/chat', {
    'model': openRouterId,
    'messages': _messages(messages),
    'systemPrompt': ?systemPrompt,
    'temperature': ?temperature,
    'topP': ?topP,
    'maxTokens': ?maxTokens,
  });

  @override
  Future<String?> ollamaPublicKey() async {
    try {
      return (await _object('GET', '/api/v1/device/ollama/public-key'))['publicKey'] as String?;
    } on LocalModelGatewayException catch (e) {
      if (e.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<void> setOfflineLock(bool on) => _request<void>('PUT', '/api/v1/device/offline-lock', data: {'on': on});
}

// ── JSON ───────────────────────────────────────────────────────────────────
// The Local Model Gateway's JSON uses the domain types' field names.

DateTime? _time(Object? s) => s is String ? DateTime.tryParse(s)?.toLocal() : null;

double? _double(Object? n) => (n as num?)?.toDouble();

Duration? _ms(Object? n) => n is num ? Duration(microseconds: (n * 1000).round()) : null;

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

HardwareProfile hardwareFromJson(Map<String, dynamic> j) => HardwareProfile(
  os: j['os'] as String,
  arch: j['arch'] as String,
  cpuCores: (j['cpuCores'] as num).toInt(),
  ramGb: _double(j['ramGb'])!,
  diskFreeGb: _double(j['diskFreeGb'])!,
  gpuName: j['gpuName'] as String?,
  vramTotalGb: _double(j['vramTotalGb']),
  vramFreeGb: _double(j['vramFreeGb']),
  unifiedMemory: j['unifiedMemory'] == true,
);

InstalledModel installedFromJson(Map<String, dynamic> j) => InstalledModel(
  providerModelId: j['providerModelId'] as String,
  sizeBytes: (j['sizeBytes'] as num).toInt(),
  modifiedAt: _time(j['modifiedAt']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  quantization: j['quantization'] as String?,
  parameterSize: j['parameterSize'] as String?,
  family: j['family'] as String?,
  kvBytesPerToken: (j['kvBytesPerToken'] as num?)?.toInt(),
  maxContextWindow: (j['maxContextWindow'] as num?)?.toInt(),
  capabilities: {...(j['capabilities'] as List? ?? const []).cast<String>()},
);

DoctorCheck checkFromJson(Map<String, dynamic> j) => DoctorCheck(
  id: j['id'] as String,
  label: j['label'] as String? ?? DoctorCheckIds.label(j['id'] as String),
  status: _enum(CheckStatus.values, j['status'], CheckStatus.fail),
  measured: j['measured'] as String? ?? '',
  message: j['message'] as String? ?? '',
  remediationId: j['remediationId'] as String?,
  updateVersion: j['updateVersion'] as String?,
);

HfModel hfModelFromJson(Map<String, dynamic> j) => HfModel(
  repoId: j['repoId'] as String,
  downloads: (j['downloads'] as num? ?? 0).toInt(),
  lastModified: _time(j['lastModified']) ?? DateTime.fromMillisecondsSinceEpoch(0),
  license: j['license'] as String? ?? 'other',
  specialty: j['specialty'] as String?,
);

GgufFile ggufFromJson(Map<String, dynamic> j) => GgufFile(
  fileName: j['fileName'] as String,
  quantization: j['quantization'] as String,
  sizeBytes: (j['sizeBytes'] as num).toInt(),
  split: j['split'] == true,
);

PullProgress pullProgressFromJson(Map<String, dynamic> j) => PullProgress(
  phase: _enum(PullPhase.values, j['phase'], PullPhase.downloading),
  completedBytes: (j['completedBytes'] as num? ?? 0).toInt(),
  totalBytes: (j['totalBytes'] as num? ?? 0).toInt(),
);

OllamaUpdateProgress updateProgressFromJson(Map<String, dynamic> j) => OllamaUpdateProgress(
  phase: _enum(OllamaUpdatePhase.values, j['phase'], OllamaUpdatePhase.downloading),
  completedBytes: (j['completedBytes'] as num? ?? 0).toInt(),
  totalBytes: (j['totalBytes'] as num? ?? 0).toInt(),
);

/// The Local Model Gateway reports durations in milliseconds.
ValidationResult validationFromJson(Map<String, dynamic> j) => ValidationResult(
  checkedAt: _time(j['checkedAt']) ?? DateTime.now(),
  present: j['present'] == true,
  streamed: j['streamed'] == true,
  cleanStop: j['cleanStop'] == true,
  complete: j['complete'] == true,
  loadTime: _ms(j['loadTimeMs']),
  timeToFirstToken: _ms(j['timeToFirstTokenMs']),
  tokensPerSecond: _double(j['tokensPerSecond']),
  residentVramGb: _double(j['residentVramGb']),
  capabilities: {...(j['capabilities'] as List? ?? const []).cast<String>()},
  error: j['error'] as String?,
);

LoadedModel loadedFromJson(Map<String, dynamic> j) => LoadedModel(
  providerModelId: j['providerModelId'] as String,
  vramGb: _double(j['vramGb']) ?? 0,
  expiresAt: _time(j['expiresAt']),
);

/// A `GET /api/v1/device/hosted/route` answer.
HostedRoute hostedRouteFromJson(Map<String, dynamic> j) => HostedRoute(
  kind: HostedRouteKind.values.asNameMap()[j['route']] ?? HostedRouteKind.none,
  provider: j['provider'] as String?,
  model: j['model'] as String?,
  note: j['note'] as String?,
  reason: j['reason'] as String?,
);

/// The real [OnDeviceService]: the Local Model Gateway's HTTP API (step B6;
/// gateway/README.md). The same code runs on web and desktop; only the
/// adapter under dio differs ([streamingAdapter]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../domain/on_device.dart';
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

  Future<T?> _request<T>(String method, String path, {Object? data, Map<String, dynamic>? query, String? what}) async {
    try {
      final r = await _dio.request<T>(
        path,
        data: data,
        queryParameters: query,
        options: Options(method: method),
      );
      return r.data;
    } catch (e) {
      throw await _mapError(e, what);
    }
  }

  Future<Map<String, dynamic>> _object(String method, String path, {Object? data, String? what}) async =>
      (await _request<Map<String, dynamic>>(method, path, data: data, what: what)) ?? const {};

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
            (e) {
              final body = jsonDecode(e.data) as Map<String, dynamic>;
              switch (e.event) {
                case 'progress':
                  out.add(parse(body));
                case 'error':
                  out.addError(failure('${body['message'] ?? 'It did not finish.'}'));
              }
            },
            onError: (Object e) async {
              if (!cancelled) out.addError(await _mapError(e, what));
            },
            onDone: out.close,
            cancelOnError: false,
          );
        } catch (e) {
          if (cancelled) return;
          final error = await _mapError(e, what);
          // The Local Model Gateway's refusal of the whole request, such as
          // an update already running, reads as the stream's own failure.
          out.addError(error is LocalModelGatewayException ? (asFailure?.call(error) ?? error) : error);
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

  // ── OnDeviceService ──────────────────────────────────────────────────────

  @override
  Future<LocalModelGatewayInfo> status() async {
    final j = await _object('GET', '/api/v1/device');
    return LocalModelGatewayInfo(
      version: j['version'] as String,
      deviceId: j['deviceId'] as String,
      deviceName: j['deviceName'] as String,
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

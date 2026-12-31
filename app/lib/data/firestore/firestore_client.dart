/// Firestore in the user's own Google Cloud project, through its REST API
/// with the user's Google access token (D75, docs/FirestoreSchema.md). The
/// same calls work on web and desktop. Only configuration is kept here:
/// settings and the Model Inventory. Consultations stay in Google Drive.
library;

import 'dart:math';

import 'package:dio/dio.dart';

import '../auth/auth_service.dart';

/// Why Firestore could not be used.
sealed class FirestoreException implements Exception {
  const FirestoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// No access token, or one without the `datastore` scope: the user allows
/// access again from a click. [expired] when the token ran out or was
/// refused (the web's hourly re-authorization), not a missing scope.
class FirestoreAccessNeeded extends FirestoreException {
  const FirestoreAccessNeeded([super.message = 'Allow Alembra to use Firestore in your Google Cloud project.'])
    : expired = false;

  const FirestoreAccessNeeded.expired() : expired = true, super('Google asks for the sign-in to be re-authorized.');

  final bool expired;
}

/// The project has no Firestore database, or its Firestore API is off, or the
/// user cannot reach it: Initial Setup's "Turn on Firestore" step fixes it.
class FirestoreNotSetUp extends FirestoreException {
  const FirestoreNotSetUp(super.message);
}

/// Firestore cannot be reached: no network.
class FirestoreUnreachable extends FirestoreException {
  const FirestoreUnreachable() : super('Firestore cannot be reached. Check the network.');
}

/// Firestore refused, or answered with something Alembra could not use.
class FirestoreFailure extends FirestoreException {
  const FirestoreFailure(super.message, {this.status});

  final int? status;
}

class FirestoreClient {
  FirestoreClient({
    required this.auth,
    required this.projectId,
    Dio? http,
    this.retries = 3,
    this.retryDelay = const Duration(milliseconds: 500),
    Future<void> Function(Duration)? sleep,
  }) : _http = http ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 20))),
       _sleep = sleep ?? Future<void>.delayed;

  static const api = 'https://firestore.googleapis.com/v1';

  final AuthService auth;

  /// The user's Google Cloud project, such as `alembra`.
  final String projectId;
  final Dio _http;
  final int retries;
  final Duration retryDelay;
  final Future<void> Function(Duration) _sleep;

  String get _documents => '$api/projects/$projectId/databases/(default)/documents';

  /// The document at [path] (`users/<id>/settings/app`), or null if there is none.
  Future<Map<String, Object?>?> get(String path) async {
    final body = await _send('GET', '$_documents/$path', missingIsNull: true);
    return body == null ? null : decodeFields(body['fields'] as Map?);
  }

  /// Every document directly in the collection at [path], as (id, data).
  Future<List<(String, Map<String, Object?>)>> list(String path) async {
    final result = <(String, Map<String, Object?>)>[];
    String? page;
    do {
      final body = await _send(
        'GET',
        '$_documents/$path',
        query: {'pageSize': '300', 'pageToken': ?page},
        missingIsNull: true,
      );
      if (body == null) break;
      for (final doc in (body['documents'] as List?) ?? const []) {
        final d = doc as Map;
        result.add(((d['name'] as String).split('/').last, decodeFields(d['fields'] as Map?)));
      }
      page = body['nextPageToken'] as String?;
    } while (page != null);
    return result;
  }

  /// Creates or replaces the document at [path].
  Future<void> set(String path, Map<String, Object?> data) =>
      _send('PATCH', '$_documents/$path', data: {'fields': encodeFields(data)});

  /// Deletes the document at [path]; one that is already gone is fine.
  Future<void> delete(String path) => _send('DELETE', '$_documents/$path', missingIsNull: true);

  Future<Map<String, dynamic>?> _send(
    String method,
    String url, {
    Map<String, String>? query,
    Object? data,
    bool missingIsNull = false,
  }) async {
    var renewed = false;
    var attempt = 0;
    while (true) {
      final token = await _token();
      try {
        final response = await _http.request<Map<String, dynamic>>(
          url,
          queryParameters: query,
          data: data,
          options: Options(
            method: method,
            contentType: data == null ? null : 'application/json',
            responseType: ResponseType.json,
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        return response.data ?? const {};
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (status == null) {
          if (e.type == DioExceptionType.cancel) rethrow;
          throw const FirestoreUnreachable();
        }
        if (status == 401 && !renewed) {
          renewed = true;
          auth.dropAccessToken();
          continue;
        }
        final error = (e.response?.data is Map ? (e.response!.data as Map)['error'] : null) as Map?;
        final message = error?['message'] as String? ?? '';
        final reasons = {
          for (final d in (error?['details'] as List?) ?? const [])
            if (d is Map && d['reason'] is String) d['reason'] as String,
        };
        if (reasons.contains('ACCESS_TOKEN_SCOPE_INSUFFICIENT')) throw const FirestoreAccessNeeded();
        if (status == 401) throw const FirestoreAccessNeeded.expired();
        if (reasons.contains('SERVICE_DISABLED')) {
          throw FirestoreNotSetUp(
            'The Cloud Firestore API is off in the project $projectId. Turn it on, then try again.',
          );
        }
        if (status == 404 && message.contains('does not exist')) {
          throw FirestoreNotSetUp('The project $projectId has no Firestore database yet. Create it, then try again.');
        }
        if (status == 403) {
          throw FirestoreNotSetUp(
            'Google refused access to Firestore in the project $projectId. Check the project ID, '
            'and that you own the project or have access to it. With a work account, your organization\'s '
            'policies may not allow it: ask your Google Workspace or Google Cloud administrator.',
          );
        }
        if (status == 404 && missingIsNull) return null;
        if ((status == 429 || status >= 500) && attempt < retries) {
          await _sleep(retryDelay * pow(2, attempt).toInt());
          attempt++;
          continue;
        }
        throw FirestoreFailure('Firestore answered $status${message.isEmpty ? '' : ': $message'}', status: status);
      }
    }
  }

  Future<String> _token() async {
    final String? token;
    try {
      token = await auth.accessToken();
    } on SignInException {
      throw const FirestoreUnreachable();
    }
    if (token == null) throw const FirestoreAccessNeeded.expired();
    return token;
  }
}

// ── Firestore's typed values ─────────────────────────────────────────────────

/// JSON-like data as Firestore's `fields` map.
Map<String, Object?> encodeFields(Map<String, Object?> data) => {
  for (final e in data.entries) e.key: encodeValue(e.value),
};

Map<String, Object?> encodeValue(Object? v) => switch (v) {
  null => {'nullValue': null},
  bool b => {'booleanValue': b},
  int i => {'integerValue': '$i'},
  double d => {'doubleValue': d},
  String s => {'stringValue': s},
  List l => {
    'arrayValue': {'values': l.map(encodeValue).toList()},
  },
  Map m => {
    'mapValue': {'fields': encodeFields(m.cast<String, Object?>())},
  },
  _ => throw ArgumentError('Firestore cannot store ${v.runtimeType}'),
};

/// Firestore's `fields` map as JSON-like data.
Map<String, Object?> decodeFields(Map? fields) => {
  for (final e in (fields ?? const {}).entries) e.key as String: decodeValue(e.value as Map),
};

Object? decodeValue(Map v) {
  if (v.containsKey('nullValue')) return null;
  if (v['booleanValue'] case final bool b) return b;
  if (v['integerValue'] case final Object i) return int.parse('$i');
  if (v['doubleValue'] case final num d) return d.toDouble();
  if (v['stringValue'] case final String s) return s;
  if (v['arrayValue'] case final Map a) {
    return [for (final x in (a['values'] as List?) ?? const []) decodeValue(x as Map)];
  }
  if (v['mapValue'] case final Map m) return decodeFields(m['fields'] as Map?);
  return null;
}

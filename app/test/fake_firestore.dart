// A FakeFirestore: the small part of Firestore's REST API that Alembra uses,
// played by a dio adapter. CI never calls Google.

import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/firestore/firestore_client.dart';
import 'package:dio/dio.dart';

class FakeFirestore implements HttpClientAdapter {
  FakeFirestore({this.project = 'alembra'});

  final String project;

  /// Documents by path below `documents/`, decoded.
  final Map<String, Map<String, Object?>> docs = {};
  final List<RequestOptions> requests = [];

  String token = 'ya29.good';

  /// Answers every call with this error, until set back to null: a status,
  /// Google's status name and an ErrorInfo reason.
  ({int code, String message, String? reason})? error;

  /// Every call fails as if offline.
  bool offline = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancel) async {
    requests.add(options);
    final raw = requestStream == null ? <int>[] : await requestStream.expand((c) => c).toList();
    if (offline) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    if (options.headers['Authorization'] != 'Bearer $token') return _error(401, 'unauthenticated');
    if (error case final e?) {
      return _json({
        'error': {
          'code': e.code,
          'message': e.message,
          'details': [
            if (e.reason != null) {'@type': 'type.googleapis.com/google.rpc.ErrorInfo', 'reason': e.reason},
          ],
        },
      }, e.code);
    }
    final prefix = '/v1/projects/$project/databases/(default)/documents/';
    final path = Uri.decodeComponent(options.uri.path);
    if (!path.startsWith(prefix)) return _error(404, 'The database (default) does not exist for project other');
    final rel = path.substring(prefix.length);
    final isCollection = rel.split('/').length.isOdd;
    switch (options.method) {
      case 'GET' when isCollection:
        return _json({
          'documents': [
            for (final e in docs.entries)
              if (e.key.startsWith('$rel/') && !e.key.substring(rel.length + 1).contains('/'))
                {'name': 'projects/$project/databases/(default)/documents/${e.key}', 'fields': encodeFields(e.value)},
          ],
        });
      case 'GET':
        final doc = docs[rel];
        if (doc == null) return _error(404, 'Document "$rel" not found.');
        return _json({'name': rel, 'fields': encodeFields(doc)});
      case 'PATCH':
        final body = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        docs[rel] = decodeFields(body['fields'] as Map?);
        return _json({'name': rel});
      case 'DELETE':
        docs.remove(rel);
        return _json({});
    }
    return _error(400, 'unsupported');
  }

  static ResponseBody _error(int code, String message) => _json({
    'error': {'code': code, 'message': message},
  }, code);

  static ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );

  @override
  void close({bool force = false}) {}
}

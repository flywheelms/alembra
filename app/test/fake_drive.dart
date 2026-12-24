// A FakeDrive: the small part of Google Drive's REST API that Alembra uses,
// played by a dio adapter (docs/GoogleDrive.md, Testing). CI never calls
// Google.

import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/drive/drive_client.dart';
import 'package:dio/dio.dart';

class FakeFile {
  FakeFile({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.createdTime,
    this.parents = const ['root'],
    this.appProperties = const {},
    this.content,
  });

  final String id;
  String name;
  final String mimeType;
  final DateTime createdTime;
  List<String> parents;
  final Map<String, String> appProperties;
  final String? content;
  bool trashed = false;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'mimeType': mimeType,
    'createdTime': createdTime.toUtc().toIso8601String(),
    'webViewLink': 'https://drive.google.com/drive/folders/$id',
    'parents': parents,
    'appProperties': appProperties,
  };
}

class FakeDrive implements HttpClientAdapter {
  final Map<String, FakeFile> files = {};
  final List<RequestOptions> requests = [];

  /// Failures to answer with, in order, before answering normally: a status
  /// and Drive's reason, or null for a connection that cannot be made.
  final List<(int, String?)?> failures = [];

  /// The access token Drive accepts.
  String token = 'ya29.good';

  /// Runs before each list, as another device acting at the same moment.
  void Function()? beforeList;

  var _ids = 0;
  var _clock = DateTime.utc(2026, 12, 24, 10);

  /// Adds a file as if another device or the user had made it.
  FakeFile add({
    required String name,
    String mimeType = DriveClient.folderMimeType,
    List<String> parents = const ['root'],
    Map<String, String> appProperties = const {},
    String? id,
    DateTime? createdTime,
  }) {
    final file = FakeFile(
      id: id ?? 'f${++_ids}',
      name: name,
      mimeType: mimeType,
      createdTime: createdTime ?? (_clock = _clock.add(const Duration(seconds: 1))),
      parents: parents,
      appProperties: appProperties,
    );
    return files[file.id] = file;
  }

  Iterable<FakeFile> get live => files.values.where((f) => !f.trashed);

  Iterable<FakeFile> roots() => live.where((f) => f.appProperties['alembraRoot'] == '1');

  Iterable<FakeFile> childrenOf(String id) => live.where((f) => f.parents.contains(id));

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancel) async {
    requests.add(options);
    final raw = requestStream == null ? <int>[] : await requestStream.expand((c) => c).toList();
    if (failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (failure == null) throw DioException.connectionError(requestOptions: options, reason: 'offline');
      return _json({
        'error': {
          'code': failure.$1,
          'errors': [
            {'reason': failure.$2},
          ],
        },
      }, failure.$1);
    }
    if (options.headers['Authorization'] != 'Bearer $token') {
      return _json({
        'error': {'code': 401},
      }, 401);
    }
    final path = options.uri.path;
    final q = options.uri.queryParameters;
    switch ((options.method, path)) {
      case ('GET', '/drive/v3/files'):
        beforeList?.call();
        return _json({'files': _query(q['q']!).map((f) => f.toJson()).toList()});
      case ('POST', '/drive/v3/files'):
        final body = jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        return _json(_create(body, null).toJson());
      case ('POST', '/upload/drive/v3/files'):
        final text = utf8.decode(raw);
        final parts = text.split(RegExp(r'--alembra-[0-9a-f]+(--)?\r?\n?')).where((p) => p.trim().isNotEmpty).toList();
        final metadata = jsonDecode(parts[0].split('\r\n\r\n')[1].trim()) as Map<String, dynamic>;
        final content = parts[1].split('\r\n\r\n')[1].trim();
        return _json(_create(metadata, content).toJson());
      case ('PATCH', _) when path.startsWith('/drive/v3/files/'):
        final file = files[path.split('/').last]!;
        final body = raw.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(raw)) as Map<String, dynamic>;
        if (body['trashed'] == true) file.trashed = true;
        if (q['addParents'] case final to?) {
          file.parents = [...file.parents.where((p) => p != q['removeParents']), to];
        }
        return _json({'id': file.id});
    }
    return _json({
      'error': {'code': 404},
    }, 404);
  }

  FakeFile _create(Map<String, dynamic> body, String? content) {
    final file = FakeFile(
      id: 'f${++_ids}',
      name: body['name'] as String,
      mimeType: body['mimeType'] as String,
      createdTime: _clock = _clock.add(const Duration(seconds: 1)),
      parents: [...?(body['parents'] as List?)?.cast<String>()].ifEmpty(['root']),
      appProperties: {...?(body['appProperties'] as Map?)?.cast<String, String>()},
      content: content,
    );
    return files[file.id] = file;
  }

  /// The queries Alembra sends: by `appProperties`, by MIME type, and by parent.
  Iterable<FakeFile> _query(String q) {
    Iterable<FakeFile> result = q.contains('trashed = false') ? live : files.values;
    final tag = RegExp(r"appProperties has \{ key='(\w+)' and value='([^']*)' \}").firstMatch(q);
    if (tag != null) result = result.where((f) => f.appProperties[tag[1]] == tag[2]);
    final mime = RegExp(r"mimeType = '([^']+)'").firstMatch(q);
    if (mime != null) result = result.where((f) => f.mimeType == mime[1]);
    final parent = RegExp(r"'([^']+)' in parents").firstMatch(q);
    if (parent != null) result = result.where((f) => f.parents.contains(parent[1]));
    return result.toList()..sort((a, b) => a.createdTime.compareTo(b.createdTime));
  }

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

extension on List<String> {
  List<String> ifEmpty(List<String> other) => isEmpty ? other : this;
}

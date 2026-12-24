/// The small part of Google Drive's REST API (v3) that Alembra uses, called
/// directly from the app on web and desktop (D50; docs/GoogleDrive.md). Drive
/// answers browsers through CORS, so no server sits in between.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../auth/auth_service.dart';

/// A file or folder in Drive, with the fields Alembra asks for.
class DriveFile {
  const DriveFile({
    required this.id,
    required this.name,
    this.mimeType,
    this.createdTime,
    this.webViewLink,
    this.parents = const [],
    this.appProperties = const {},
  });

  factory DriveFile.fromJson(Map<String, dynamic> json) => DriveFile(
    id: json['id'] as String,
    name: json['name'] as String? ?? '',
    mimeType: json['mimeType'] as String?,
    createdTime: DateTime.tryParse(json['createdTime'] as String? ?? ''),
    webViewLink: json['webViewLink'] as String?,
    parents: [...?(json['parents'] as List?)?.cast<String>()],
    appProperties: {...?(json['appProperties'] as Map?)?.cast<String, String>()},
  );

  final String id;
  final String name;
  final String? mimeType;
  final DateTime? createdTime;

  /// Opens the file in Drive's own web page.
  final String? webViewLink;
  final List<String> parents;

  /// Alembra's tags on the file. Files are found by these, never by name or
  /// path, so the user can rename or move them (docs/GoogleDrive.md).
  final Map<String, String> appProperties;

  bool get isFolder => mimeType == DriveClient.folderMimeType;
}

/// Why Drive could not be used.
sealed class DriveException implements Exception {
  const DriveException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// No access token without the user: on the web after an hour or a reload,
/// or when the user removed Alembra's access in their Google account.
class DriveAccessNeeded extends DriveException {
  const DriveAccessNeeded() : super('Sign in again to keep saving to Google Drive.');
}

/// Drive cannot be reached: no network.
class DriveUnreachable extends DriveException {
  const DriveUnreachable() : super('Google Drive cannot be reached. Check the network.');
}

/// Drive refused, or answered with something Alembra could not use.
class DriveFailure extends DriveException {
  const DriveFailure(super.message, {this.status, this.reason});

  final int? status;

  /// Drive's reason, such as `storageQuotaExceeded`.
  final String? reason;
}

class DriveClient {
  DriveClient({
    required this.auth,
    Dio? http,
    this.retries = 3,
    this.retryDelay = const Duration(milliseconds: 500),
    Future<void> Function(Duration)? sleep,
  }) : _http = http ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 20))),
       _sleep = sleep ?? Future<void>.delayed;

  static const api = 'https://www.googleapis.com/drive/v3';
  static const upload = 'https://www.googleapis.com/upload/drive/v3/files';
  static const folderMimeType = 'application/vnd.google-apps.folder';
  static const _fields = 'id,name,mimeType,createdTime,webViewLink,parents,appProperties';

  final AuthService auth;
  final Dio _http;

  /// How often a rate limit (403 `rateLimitExceeded`, 429) or a server error
  /// (5xx) is tried again, with backoff, before it fails.
  final int retries;
  final Duration retryDelay;
  final Future<void> Function(Duration) _sleep;

  /// Files matching Drive's query language [q] (never in the Trash), oldest
  /// first. Every page is read.
  Future<List<DriveFile>> list(String q) async {
    final files = <DriveFile>[];
    String? page;
    do {
      final body = await _send(
        'GET',
        '$api/files',
        query: {
          'q': '($q) and trashed = false',
          'spaces': 'drive',
          'orderBy': 'createdTime',
          'pageSize': '1000',
          'fields': 'nextPageToken,files($_fields)',
          'pageToken': ?page,
        },
      );
      files.addAll([for (final f in body['files'] as List) DriveFile.fromJson(f as Map<String, dynamic>)]);
      page = body['nextPageToken'] as String?;
    } while (page != null);
    return files;
  }

  /// Creates a folder; in My Drive's top level without [parent].
  Future<DriveFile> createFolder(
    String name, {
    String? parent,
    Map<String, String> appProperties = const {},
    String? description,
  }) async => DriveFile.fromJson(
    await _send(
      'POST',
      '$api/files',
      query: {'fields': _fields},
      data: {
        'name': name,
        'mimeType': folderMimeType,
        'parents': ?(parent == null ? null : [parent]),
        'appProperties': appProperties,
        'description': ?description,
      },
    ),
  );

  /// Uploads [json] as a new JSON file in [parent].
  Future<DriveFile> createJson(
    String name,
    Object json, {
    required String parent,
    Map<String, String> appProperties = const {},
  }) async {
    // Random bytes, not one large int: on the web ints above 2^32 lose bits.
    final rng = Random.secure();
    final boundary =
        'alembra-${[for (var i = 0; i < 12; i++) rng.nextInt(256).toRadixString(16).padLeft(2, '0')].join()}';
    final metadata = jsonEncode({
      'name': name,
      'mimeType': 'application/json',
      'parents': [parent],
      'appProperties': appProperties,
    });
    final body =
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$metadata\r\n'
        '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${jsonEncode(json)}\r\n'
        '--$boundary--';
    return DriveFile.fromJson(
      await _send(
        'POST',
        upload,
        query: {'uploadType': 'multipart', 'fields': _fields},
        data: utf8.encode(body),
        contentType: 'multipart/related; boundary=$boundary',
      ),
    );
  }

  /// Moves [id] from [from] into [to].
  Future<void> move(String id, {required String from, required String to}) =>
      _send('PATCH', '$api/files/$id', query: {'addParents': to, 'removeParents': from, 'fields': 'id'}, data: {});

  /// Puts [id] in the Trash.
  Future<void> trash(String id) => _send('PATCH', '$api/files/$id', query: {'fields': 'id'}, data: {'trashed': true});

  /// One call to Drive, with an access token from [auth]. A token Google
  /// refuses (401) is dropped and renewed once.
  Future<Map<String, dynamic>> _send(
    String method,
    String url, {
    Map<String, String>? query,
    Object? data,
    String contentType = 'application/json',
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
            contentType: data == null ? null : contentType,
            responseType: ResponseType.json,
            headers: {'Authorization': 'Bearer $token'},
          ),
        );
        return response.data ?? const {};
      } on DioException catch (e) {
        final status = e.response?.statusCode;
        if (status == null) {
          if (e.type == DioExceptionType.cancel) rethrow;
          throw const DriveUnreachable();
        }
        if (status == 401 && !renewed) {
          renewed = true;
          auth.dropAccessToken();
          continue;
        }
        if (status == 401) throw const DriveAccessNeeded();
        final reason = _reason(e.response?.data);
        final retryable =
            status == 429 ||
            status >= 500 ||
            (status == 403 && (reason == 'rateLimitExceeded' || reason == 'userRateLimitExceeded'));
        if (retryable && attempt < retries) {
          await _sleep(retryDelay * pow(2, attempt).toInt());
          attempt++;
          continue;
        }
        throw DriveFailure(_message(status, reason), status: status, reason: reason);
      }
    }
  }

  Future<String> _token() async {
    final String? token;
    try {
      token = await auth.accessToken();
    } on SignInException {
      throw const DriveUnreachable();
    }
    if (token == null) throw const DriveAccessNeeded();
    return token;
  }

  static String? _reason(Object? body) {
    if (body is! Map) return null;
    final errors = (body['error'] as Map?)?['errors'] as List?;
    return (errors?.firstOrNull as Map?)?['reason'] as String?;
  }

  static String _message(int status, String? reason) => switch (reason) {
    'storageQuotaExceeded' => 'Your Google Drive is full.',
    'rateLimitExceeded' || 'userRateLimitExceeded' => 'Google Drive is busy. Try again in a minute.',
    _ when status == 403 => 'Google Drive refused access ($status${reason == null ? '' : ', $reason'}).',
    _ => 'Google Drive answered $status${reason == null ? '' : ' ($reason)'}.',
  };
}

// The check of a client pasted in Initial Setup, against a fake Google token
// endpoint.

import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/auth/google_client_checker.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with [status] and [body], and records the form sent.
class FakeTokenEndpoint implements HttpClientAdapter {
  FakeTokenEndpoint(this.status, this.body, {this.fail = false});

  final int status;
  final Map<String, Object?> body;
  final bool fail;
  final sent = <String, String>{};
  Uri? url;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancel) async {
    url = options.uri;
    final raw = requestStream == null ? <int>[] : await requestStream.expand((c) => c).toList();
    sent.addAll(Uri.splitQueryString(utf8.decode(raw)));
    if (fail) throw DioException.connectionError(requestOptions: options, reason: 'offline');
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<(ClientCheck, FakeTokenEndpoint)> check(
  int status,
  Map<String, Object?> body, {
  String? secret = 'GOCSPX-secret',
  bool fail = false,
}) async {
  final google = FakeTokenEndpoint(status, body, fail: fail);
  final checker = GoogleClientChecker(http: Dio()..httpClientAdapter = google);
  return (await checker.check(id: '123-abc.apps.googleusercontent.com', secret: secret), google);
}

void main() {
  test('a known client with its secret: Google only refuses the made-up code', () async {
    final (result, google) = await check(400, {'error': 'invalid_grant', 'error_description': 'Malformed auth code.'});
    expect(result, ClientCheck.ok);
    expect(google.url.toString(), GoogleClientChecker.tokenUrl);
    expect(google.sent['client_id'], '123-abc.apps.googleusercontent.com');
    expect(google.sent['client_secret'], 'GOCSPX-secret');
    expect(google.sent['code'], GoogleClientChecker.checkCode);
  });

  test('an unknown client ID', () async {
    final (result, _) = await check(401, {
      'error': 'invalid_client',
      'error_description': 'The OAuth client was not found.',
    });
    expect(result, ClientCheck.unknownClient);
  });

  test('a known Desktop client with the wrong secret', () async {
    final (result, _) = await check(401, {'error': 'invalid_client', 'error_description': 'Unauthorized'});
    expect(result, ClientCheck.wrongSecret);
  });

  test('a Web client is checked by its ID alone, and sends no secret', () async {
    final (known, google) = await check(400, {
      'error': 'invalid_request',
      'error_description': 'client_secret is missing.',
    }, secret: null);
    expect(known, ClientCheck.ok);
    expect(google.sent.containsKey('client_secret'), isFalse);
    final (unknown, _) = await check(401, {
      'error': 'invalid_client',
      'error_description': 'The OAuth client was not found.',
    }, secret: null);
    expect(unknown, ClientCheck.unknownClient);
  });

  test('offline, the client is unchecked', () async {
    final (result, _) = await check(0, {}, fail: true);
    expect(result, ClientCheck.unreachable);
  });

  group('form', () {
    test('a secret pasted as the ID, and an ID pasted as the secret', () {
      expect(checkClientId('GOCSPX-abc'), contains('client secret'));
      expect(checkClientSecret('123-abc.apps.googleusercontent.com'), contains('client ID'));
      expect(checkClientSecret('GOCSPX-ab cd'), contains('no spaces'));
      expect(checkClientSecret(' GOCSPX-abcd\n'), isNull);
    });

    test('the downloaded JSON file gives the client', () {
      expect(
        parseClientJson('{"installed":{"client_id":"123-abc.apps.googleusercontent.com","client_secret":"GOCSPX-s"}}'),
        const GoogleOAuthConfig(desktopClientId: '123-abc.apps.googleusercontent.com', desktopClientSecret: 'GOCSPX-s'),
      );
      expect(
        parseClientJson('{"web":{"client_id":"123-web.apps.googleusercontent.com"}}'),
        const GoogleOAuthConfig(webClientId: '123-web.apps.googleusercontent.com'),
      );
      expect(parseClientJson('123-abc.apps.googleusercontent.com'), isNull);
      expect(parseClientJson('{not json'), isNull);
      expect(parseClientJson('{"other":{}}'), isNull);
    });
  });
}

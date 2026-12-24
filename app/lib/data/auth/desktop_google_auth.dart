/// Google sign-in on the desktop (Linux, Windows, macOS): the system browser,
/// a loopback redirect and PKCE, as Google's flow for installed apps
/// requires (docs/GoogleDrive.md, Desktop).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import 'auth_service.dart';
import 'google_oauth.dart';

/// Where the desktop keeps its Google refresh token: the operating system's
/// credential store in the app ([SecureSecretStore]), a map in tests. Never
/// shared preferences, Drive or a log.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// A [SecretStore] in memory, for tests.
class MemorySecretStore implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class DesktopGoogleAuth implements AuthService {
  DesktopGoogleAuth({
    required this.config,
    required this.remembered,
    required this.secrets,
    required this.openBrowser,
    Dio? http,
    this.timeout = const Duration(minutes: 5),
    DateTime Function()? now,
  }) : _http = http ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
       _now = now ?? DateTime.now;

  final GoogleOAuthConfig config;
  final RememberedAccount remembered;
  final SecretStore secrets;

  /// Opens a URL in the system browser; false when it could not.
  final Future<bool> Function(String url) openBrowser;

  /// How long to wait for the user to finish in the browser.
  final Duration timeout;

  final Dio _http;
  final DateTime Function() _now;

  /// The key of the refresh token in [secrets].
  static const refreshTokenKey = 'alembra.google.refreshToken';

  String? _accessToken;
  DateTime? _expiresAt;
  Completer<String>? _waiting;

  @override
  bool get available => config.desktopClientId.isNotEmpty;

  @override
  Future<GoogleAccount?> restore() => remembered.read();

  @override
  Future<GoogleAccount> signIn() async {
    if (_waiting != null) throw const SignInException('Signing in is already under way in your browser.');
    final verifier = _random(48);
    final state = _random(24);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = 'http://127.0.0.1:${server.port}';
    final waiting = _waiting = Completer<String>();
    server.listen((request) => _answer(request, state, waiting));
    try {
      final url = Uri.parse(GoogleEndpoints.authorize).replace(
        queryParameters: {
          'client_id': config.desktopClientId,
          'redirect_uri': redirect,
          'response_type': 'code',
          'scope': GoogleScopes.all.join(' '),
          'code_challenge': _challenge(verifier),
          'code_challenge_method': 'S256',
          'state': state,
          // A refresh token on every sign-in, not only the first.
          'access_type': 'offline',
          'prompt': 'select_account consent',
        },
      );
      if (!await openBrowser(url.toString())) {
        throw const SignInException('Alembra could not open your web browser to sign in.');
      }
      final code = await waiting.future.timeout(
        timeout,
        onTimeout: () => throw const SignInException('Signing in timed out. Try again.', cancelled: true),
      );
      return await _exchange(code, verifier, redirect);
    } finally {
      _waiting = null;
      await server.close(force: true);
    }
  }

  @override
  void cancelSignIn() {
    final waiting = _waiting;
    if (waiting != null && !waiting.isCompleted) {
      waiting.completeError(const SignInException('Signing in was cancelled.', cancelled: true));
    }
  }

  /// Answers the browser's redirect, and hands its code to [signIn].
  Future<void> _answer(HttpRequest request, String state, Completer<String> waiting) async {
    final query = request.uri.queryParameters;
    final response = request.response;
    if (request.uri.path != '/' || (query['code'] == null && query['error'] == null)) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    // The browser gets its page before [signIn] goes on and closes the server.
    final String page;
    final void Function() finish;
    if (query['state'] != state) {
      page = 'This sign-in did not come from this copy of Alembra. Return to Alembra and try again.';
      finish = () => waiting.completeError(const SignInException('The sign-in did not match. Try again.'));
    } else if (query['error'] case final error?) {
      final declined = error == 'access_denied';
      page = declined ? 'Signing in was cancelled. You can close this tab.' : 'Google could not sign you in.';
      finish = () => waiting.completeError(
        SignInException(declined ? 'Signing in was cancelled.' : 'Google: $error', cancelled: declined),
      );
    } else {
      page = 'You are signed in to Alembra. You can close this tab and return to the app.';
      finish = () => waiting.complete(query['code']);
    }
    response.headers.contentType = ContentType.html;
    response.write(
      '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Alembra</title></head>'
      '<body style="font-family: sans-serif; background: #121212; color: #eee; padding: 3em">'
      '<h1>Alembra</h1><p>${const HtmlEscape().convert(page)}</p></body></html>',
    );
    try {
      await response.close();
    } on Object {
      // The browser went away; the sign-in goes on without its page.
    }
    if (!waiting.isCompleted) finish();
  }

  Future<GoogleAccount> _exchange(String code, String verifier, String redirect) async {
    final Map<String, dynamic> body;
    try {
      body = await _token({
        'grant_type': 'authorization_code',
        'code': code,
        'code_verifier': verifier,
        'redirect_uri': redirect,
      });
    } on DioException catch (e) {
      throw googleFailure(e);
    }
    requireDriveAccess(body['scope'] as String?);
    final idToken = body['id_token'];
    final refreshToken = body['refresh_token'];
    if (idToken is! String) throw const SignInException('Google did not say which account signed in.');
    final account = accountFromIdToken(idToken);
    if (refreshToken is String) await secrets.write(refreshTokenKey, refreshToken);
    _keep(body);
    await remembered.write(account);
    return account;
  }

  /// Throws [SignInException] when Google cannot be reached, so writes wait
  /// in the outbox instead of asking the user to sign in again.
  @override
  Future<String?> accessToken({bool interactive = false}) async {
    final token = _accessToken;
    if (token != null && _expiresAt!.isAfter(_now().add(const Duration(minutes: 1)))) return token;
    final refreshToken = await secrets.read(refreshTokenKey);
    if (refreshToken == null) return interactive ? _signInForToken() : null;
    try {
      _keep(await _token({'grant_type': 'refresh_token', 'refresh_token': refreshToken}));
      return _accessToken;
    } on DioException catch (e) {
      // Revoked, expired, or the user removed Alembra's access.
      if (e.response?.statusCode == 400 || e.response?.statusCode == 401) {
        await secrets.delete(refreshTokenKey);
        _accessToken = null;
        return interactive ? _signInForToken() : null;
      }
      throw googleFailure(e);
    }
  }

  Future<String?> _signInForToken() async {
    await signIn();
    return _accessToken;
  }

  @override
  void dropAccessToken() {
    _accessToken = null;
    _expiresAt = null;
  }

  @override
  Future<void> signOut() async {
    final refreshToken = await secrets.read(refreshTokenKey);
    await secrets.delete(refreshTokenKey);
    await remembered.write(null);
    _accessToken = null;
    _expiresAt = null;
    if (refreshToken == null) return;
    try {
      await _http.post<void>(
        GoogleEndpoints.revoke,
        data: {'token': refreshToken},
        options: Options(contentType: Headers.formUrlEncodedContentType, receiveTimeout: const Duration(seconds: 10)),
      );
    } on DioException {
      // Offline: the token is already gone from this device.
    }
  }

  Future<Map<String, dynamic>> _token(Map<String, String> grant) async {
    final response = await _http.post<Map<String, dynamic>>(
      GoogleEndpoints.token,
      data: {'client_id': config.desktopClientId, 'client_secret': config.desktopClientSecret, ...grant},
      options: Options(contentType: Headers.formUrlEncodedContentType, responseType: ResponseType.json),
    );
    return response.data!;
  }

  void _keep(Map<String, dynamic> body) {
    _accessToken = body['access_token'] as String;
    _expiresAt = _now().add(Duration(seconds: (body['expires_in'] as num?)?.toInt() ?? 3600));
  }

  static final _rng = Random.secure();

  static String _random(int bytes) =>
      base64Url.encode(List<int>.generate(bytes, (_) => _rng.nextInt(256))).replaceAll('=', '');

  static String _challenge(String verifier) =>
      base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');
}

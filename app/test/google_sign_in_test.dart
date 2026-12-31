// Google sign-in (Consultation C3, D49): the desktop's loopback flow with
// PKCE, against a real loopback server and a fake Google; the web's flow,
// against a fake Google Identity Services plugin; and where each keeps what.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/auth/desktop_google_auth.dart';
import 'package:alembra/data/auth/google_oauth.dart';
import 'package:alembra/data/auth/prefs_account_store.dart';
import 'package:alembra/data/auth/web_google_auth.dart';
import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Answers Google's endpoints from [routes], by URL without the query, and
/// records every request.
class GoogleAdapter implements HttpClientAdapter {
  GoogleAdapter(this.routes);

  /// A JSON body for each URL, or a function of the request giving one; a
  /// [DioException] thrown there is the failure.
  final Map<String, Object Function(RequestOptions options, Map<String, String> form)> routes;
  final List<(RequestOptions, Map<String, String>)> requests = [];

  int status = 200;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancel) async {
    final raw = requestStream == null ? '' : utf8.decode(await requestStream.expand((c) => c).toList());
    final form = raw.isEmpty ? <String, String>{} : Uri.splitQueryString(raw);
    requests.add((options, form));
    final url = options.uri.replace(query: '').toString().replaceAll('?', '');
    final route = routes[url];
    if (route == null) return ResponseBody.fromString('{}', 404, headers: _json);
    final answer = route(options, form);
    if (answer is (int, Object)) return ResponseBody.fromString(jsonEncode(answer.$2), answer.$1, headers: _json);
    return ResponseBody.fromString(jsonEncode(answer), 200, headers: _json);
  }

  static const _json = {
    Headers.contentTypeHeader: ['application/json'],
  };

  @override
  void close({bool force = false}) {}
}

/// An ID token as Google's token endpoint sends it; only its claims are read.
String idToken(Map<String, Object?> claims) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'RS256'})}.${part(claims)}.c2lnbmF0dXJl';
}

const ada = GoogleAccount(id: '1234567890', email: 'ada@example.com', name: 'Ada Lovelace', pictureUrl: 'https://p/a');
const config = GoogleOAuthConfig(
  webClientId: 'web.apps.googleusercontent.com',
  desktopClientId: 'desktop.apps.googleusercontent.com',
  desktopClientSecret: 'not-a-secret',
);
const allScopes =
    'openid https://www.googleapis.com/auth/userinfo.email '
    'https://www.googleapis.com/auth/userinfo.profile https://www.googleapis.com/auth/drive.file '
    'https://www.googleapis.com/auth/datastore';

Map<String, Object?> tokens({String scope = allScopes, bool refresh = true, String access = 'ya29.first'}) => {
  'access_token': access,
  'expires_in': 3599,
  'scope': scope,
  'token_type': 'Bearer',
  'id_token': idToken({'sub': ada.id, 'email': ada.email, 'name': ada.name, 'picture': ada.pictureUrl}),
  if (refresh) 'refresh_token': '1//refresh',
};

/// Plays the user in the browser: reads the sign-in URL Alembra opened, then
/// sends the browser back to its loopback address with [reply]'s query.
class Browser {
  Browser({this.reply});

  /// The query the browser comes back with, given the sign-in URL's; null
  /// leaves the browser open, as a user who never finishes.
  Map<String, String>? Function(Map<String, String> query)? reply;
  Uri? opened;
  String? page;
  int? pageStatus;
  var opens = true;

  Future<bool> open(String url) async {
    opened = Uri.parse(url);
    final query = reply?.call(opened!.queryParameters);
    if (query != null) {
      unawaited(() async {
        final redirect = Uri.parse(opened!.queryParameters['redirect_uri']!);
        final client = HttpClient();
        // A browser also asks for an icon.
        final icon = await client.getUrl(redirect.replace(path: '/favicon.ico'));
        await (await icon.close()).drain<void>();
        final request = await client.getUrl(redirect.replace(queryParameters: query));
        final response = await request.close();
        pageStatus = response.statusCode;
        page = await response.transform(utf8.decoder).join();
        client.close();
      }());
    }
    return opens;
  }
}

Map<String, String> approve(Map<String, String> q) => {'code': '4/code', 'state': q['state']!, 'scope': allScopes};

void main() {
  group('Desktop: the system browser, a loopback redirect and PKCE', () {
    late GoogleAdapter google;
    late MemorySecretStore secrets;
    late MemoryAccountStore store;
    late Browser browser;
    var now = DateTime(2026, 12, 24, 9);

    DesktopGoogleAuth auth({Duration timeout = const Duration(seconds: 5)}) => DesktopGoogleAuth(
      config: config,
      remembered: RememberedAccount(store),
      secrets: secrets,
      openBrowser: browser.open,
      http: Dio()..httpClientAdapter = google,
      timeout: timeout,
      now: () => now,
    );

    setUp(() {
      now = DateTime(2026, 12, 24, 9);
      secrets = MemorySecretStore();
      store = MemoryAccountStore();
      browser = Browser(reply: approve);
      google = GoogleAdapter({
        GoogleEndpoints.token: (_, form) =>
            form['grant_type'] == 'refresh_token' ? tokens(refresh: false, access: 'ya29.renewed') : tokens(),
        GoogleEndpoints.revoke: (_, _) => {},
      });
    });

    test('signs in, keeps the refresh token in the credential store and only the identity on the device', () async {
      final account = await auth().signIn();

      expect(account, ada);
      final url = browser.opened!;
      expect(url.toString(), startsWith(GoogleEndpoints.authorize));
      final q = url.queryParameters;
      expect(q['client_id'], config.desktopClientId);
      expect(q['redirect_uri'], matches(RegExp(r'^http://127\.0\.0\.1:\d+$')));
      expect(q['response_type'], 'code');
      expect(q['scope']!.split(' '), containsAll(['openid', 'email', 'profile', GoogleScopes.driveFile]));
      expect(q['code_challenge_method'], 'S256');
      expect(q['access_type'], 'offline');

      // The code is exchanged with the verifier whose hash the browser carried.
      final (request, form) = google.requests.single;
      expect(request.uri.toString(), GoogleEndpoints.token);
      expect(form['grant_type'], 'authorization_code');
      expect(form['code'], '4/code');
      expect(form['redirect_uri'], q['redirect_uri']);
      expect(form['client_id'], config.desktopClientId);
      final challenge = base64Url.encode(sha256.convert(ascii.encode(form['code_verifier']!)).bytes);
      expect(challenge.replaceAll('=', ''), q['code_challenge']);

      expect(secrets.values, {DesktopGoogleAuth.refreshTokenKey: '1//refresh'});
      expect(store.json, isNot(contains('ya29')));
      expect(store.json, isNot(contains('refresh')));
      expect(await auth().restore(), ada);
      await pumpEventQueue();
      expect(browser.pageStatus, 200);
      expect(browser.page, contains('You are signed in to Alembra'));
    });

    test('refuses a sign-in that left Drive or Firestore unchecked, and keeps nothing: both are needed', () async {
      for (final scope in [
        'openid email profile ${GoogleScopes.datastore}',
        'openid email profile ${GoogleScopes.driveFile}',
      ]) {
        google.routes[GoogleEndpoints.token] = (_, _) => tokens(scope: scope);
        await expectLater(
          auth().signIn(),
          throwsA(isA<SignInException>().having((e) => e.message, 'message', accessNotAllowed)),
        );
        expect(secrets.values, isEmpty);
        expect(store.json, isNull);
      }
    });

    test('access_denied is said, not hidden: it may be the user, or a Workspace policy', () async {
      browser.reply = (q) => {'error': 'access_denied', 'state': q['state']!};
      await expectLater(
        auth().signIn(),
        throwsA(
          isA<SignInException>()
              .having((e) => e.cancelled, 'cancelled', false)
              .having((e) => e.message, 'message', accessDenied)
              .having((e) => e.mayBeBlocked, 'mayBeBlocked', true),
        ),
      );
      expect(google.requests, isEmpty);
      await pumpEventQueue();
      expect(browser.page, contains('Return to Alembra to see why'));
    });

    test('a Workspace administrator\'s block says so', () async {
      browser.reply = (q) => {'error': 'admin_policy_enforced', 'state': q['state']!};
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', adminBlocked)),
      );
    });

    test('a redirect with another state is refused', () async {
      browser.reply = (q) => {'code': '4/code', 'state': 'forged'};
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.cancelled, 'cancelled', false)),
      );
      expect(google.requests, isEmpty);
    });

    test('Cancel on the sign-in screen stops waiting for the browser', () async {
      browser.reply = null;
      final desktop = auth();
      final signIn = desktop.signIn();
      await pumpEventQueue();
      desktop.cancelSignIn();
      await expectLater(
        signIn,
        throwsA(
          isA<SignInException>()
              .having((e) => e.cancelled, 'cancelled', true)
              .having((e) => e.mayBeBlocked, 'mayBeBlocked', true),
        ),
      );
    });

    test('gives up after the timeout, and when no browser opens', () async {
      browser.reply = null;
      await expectLater(
        auth(timeout: const Duration(milliseconds: 50)).signIn(),
        throwsA(
          isA<SignInException>()
              .having((e) => e.message, 'message', contains('timed out'))
              .having((e) => e.cancelled, 'cancelled', false)
              .having((e) => e.mayBeBlocked, 'mayBeBlocked', true),
        ),
      );
      browser.opens = false;
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', contains('web browser'))),
      );
    });

    test('Google unreachable is said so', () async {
      google.routes[GoogleEndpoints.token] = (o, _) =>
          throw DioException.connectionError(requestOptions: o, reason: 'no network');
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', contains('cannot be reached'))),
      );
    });

    test('access tokens are reused, then renewed with the refresh token', () async {
      final desktop = auth();
      await desktop.signIn();
      expect(await desktop.accessToken(), 'ya29.first');
      expect(google.requests, hasLength(1));

      now = now.add(const Duration(minutes: 59, seconds: 30));
      expect(await desktop.accessToken(), 'ya29.renewed');
      final (_, form) = google.requests.last;
      expect(form, containsPair('grant_type', 'refresh_token'));
      expect(form, containsPair('refresh_token', '1//refresh'));
      expect(secrets.values[DesktopGoogleAuth.refreshTokenKey], '1//refresh');
    });

    test('after a restart, the refresh token in the credential store gives an access token', () async {
      await auth().signIn();
      expect(await auth().accessToken(), 'ya29.renewed');
    });

    test('a revoked refresh token means signing in again; offline means waiting', () async {
      final desktop = auth();
      await desktop.signIn();
      now = now.add(const Duration(hours: 2));
      google.routes[GoogleEndpoints.token] = (o, _) => (400, {'error': 'invalid_grant'});
      expect(await desktop.accessToken(), isNull);
      expect(secrets.values, isEmpty);

      await auth().signIn().catchError((Object _) => ada);
      google.routes[GoogleEndpoints.token] = (o, _) =>
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
      secrets.values[DesktopGoogleAuth.refreshTokenKey] = '1//refresh';
      await expectLater(auth().accessToken(), throwsA(isA<SignInException>()));
      expect(secrets.values, isNotEmpty);
    });

    test('signing out forgets the account and revokes the token, even offline', () async {
      final desktop = auth();
      await desktop.signIn();
      await desktop.signOut();
      expect(secrets.values, isEmpty);
      expect(store.json, isNull);
      expect(await desktop.accessToken(), isNull);
      final (revoke, form) = google.requests.last;
      expect(revoke.uri.toString(), GoogleEndpoints.revoke);
      expect(form['token'], '1//refresh');

      await desktop.signIn();
      google.routes[GoogleEndpoints.revoke] = (o, _) =>
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
      await desktop.signOut();
      expect(secrets.values, isEmpty);
      expect(store.json, isNull);
    });

    test('without a Desktop client the build has no sign-in', () {
      final none = DesktopGoogleAuth(
        config: const GoogleOAuthConfig(),
        remembered: RememberedAccount(store),
        secrets: secrets,
        openBrowser: browser.open,
      );
      expect(none.available, isFalse);
      expect(auth().available, isTrue);
    });
  });

  group('Web: Google Identity Services', () {
    late FakeGis gis;
    late GoogleAdapter google;
    late MemoryAccountStore store;
    var now = DateTime(2026, 12, 24, 9);

    WebGoogleAuth auth() => WebGoogleAuth(
      config: config,
      remembered: RememberedAccount(store),
      platform: gis,
      http: Dio()..httpClientAdapter = google,
      now: () => now,
    );

    setUp(() {
      now = DateTime(2026, 12, 24, 9);
      gis = FakeGis();
      store = MemoryAccountStore();
      google = GoogleAdapter({
        GoogleEndpoints.tokenInfo: (o, _) => {
          'scope': allScopes,
          'expires_in': '3599',
          'sub': o.queryParameters['access_token'] == 'ya29.other' ? '999' : ada.id,
        },
        GoogleEndpoints.userInfo: (o, _) => o.headers['Authorization'] == 'Bearer ya29.other'
            ? {'sub': '999', 'email': 'grace@example.com'}
            : {'sub': ada.id, 'email': ada.email, 'name': ada.name, 'picture': ada.pictureUrl},
      });
    });

    test('one click asks for every scope, and reads the account with the token', () async {
      final web = auth();
      expect(await web.signIn(), ada);
      expect(gis.clientId, config.webClientId);
      final request = gis.requests.single;
      expect(request.scopes, GoogleScopes.all);
      expect(request.promptIfUnauthorized, isTrue);
      expect(google.requests.first.$1.queryParameters['access_token'], 'ya29.web');
      expect(google.requests.last.$1.headers['Authorization'], 'Bearer ya29.web');
      expect(await web.accessToken(), 'ya29.web');
      expect(store.json, isNot(contains('ya29')));
      expect(await auth().restore(), ada);
    });

    test('refuses a sign-in that left Drive or Firestore unchecked', () async {
      for (final scope in [
        'openid email profile ${GoogleScopes.datastore}',
        'openid email profile ${GoogleScopes.driveFile}',
      ]) {
        google.routes[GoogleEndpoints.tokenInfo] = (_, _) => {'scope': scope, 'expires_in': '3599'};
        await expectLater(
          auth().signIn(),
          throwsA(isA<SignInException>().having((e) => e.message, 'message', accessNotAllowed)),
        );
        expect(store.json, isNull);
      }
    });

    test('closing Google’s window is a cancel that may hide a block; other failures are said plainly', () async {
      gis.error = const GoogleSignInException(code: GoogleSignInExceptionCode.canceled);
      await expectLater(
        auth().signIn(),
        throwsA(
          isA<SignInException>()
              .having((e) => e.cancelled, 'cancelled', true)
              .having((e) => e.mayBeBlocked, 'mayBeBlocked', true),
        ),
      );
      gis.error = const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'popup_failed',
      );
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', contains('popup_failed'))),
      );
      gis.error = const GoogleSignInException(code: GoogleSignInExceptionCode.uiUnavailable);
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', contains('Allow pop-ups'))),
      );
      gis.error = const GoogleSignInException(
        code: GoogleSignInExceptionCode.unknownError,
        description: 'Access blocked',
        details: 'code: admin_policy_enforced',
      );
      await expectLater(
        auth().signIn(),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', adminBlocked)),
      );
    });

    test('no refresh token in the browser: an expired token needs a click, as the same account', () async {
      final web = auth();
      await web.signIn();
      now = now.add(const Duration(hours: 1));
      expect(await web.accessToken(), isNull);

      gis.token = 'ya29.again';
      expect(await web.accessToken(interactive: true), 'ya29.again');
      expect(gis.requests.last.email, ada.email);

      now = now.add(const Duration(hours: 1));
      gis.token = 'ya29.other';
      await expectLater(
        web.accessToken(interactive: true),
        throwsA(isA<SignInException>().having((e) => e.message, 'message', contains('grace@example.com'))),
      );
      expect(await web.accessToken(), isNull);
    });

    test('after a reload the account is remembered, and a token needs a click', () async {
      await auth().signIn();
      final reloaded = auth();
      expect(await reloaded.restore(), ada);
      expect(await reloaded.accessToken(), isNull);
      expect(gis.initCount, 1, reason: 'Google’s script loads only when a token is asked for');
    });

    test('signing out forgets the account and disconnects', () async {
      final web = auth();
      await web.signIn();
      await web.signOut();
      expect(store.json, isNull);
      expect(gis.cleared, ['ya29.web']);
      expect(gis.disconnected, isTrue);
      expect(await web.accessToken(), isNull);
    });
  });

  test('no Google token is written to shared preferences', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final secrets = MemorySecretStore();
    final google = GoogleAdapter({GoogleEndpoints.token: (_, _) => tokens()});
    final desktop = DesktopGoogleAuth(
      config: config,
      remembered: RememberedAccount(await PrefsAccountStore.open()),
      secrets: secrets,
      openBrowser: Browser(reply: approve).open,
      http: Dio()..httpClientAdapter = google,
    );
    await desktop.signIn();
    await desktop.accessToken();

    final saved = await SharedPreferencesAsyncPlatform.instance!.getPreferences(
      const GetPreferencesParameters(filter: PreferencesFilters()),
      const SharedPreferencesOptions(),
    );
    expect(saved.keys, [PrefsAccountStore.key]);
    final text = jsonEncode(saved);
    for (final token in ['ya29.first', '1//refresh', 'eyJ', 'not-a-secret']) {
      expect(text, isNot(contains(token)));
    }
    expect(jsonDecode(saved[PrefsAccountStore.key]! as String), ada.toJson());
    expect(secrets.values.keys, [DesktopGoogleAuth.refreshTokenKey]);
  });
}

/// Google Identity Services in the browser, faked.
class FakeGis extends GoogleSignInPlatform {
  String? clientId;
  int initCount = 0;
  String token = 'ya29.web';
  GoogleSignInException? error;
  final List<AuthorizationRequestDetails> requests = [];
  final List<String> cleared = [];
  bool disconnected = false;

  @override
  Future<void> init(InitParameters params) async {
    initCount++;
    clientId = params.clientId;
  }

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async {
    requests.add(params.request);
    if (error case final e?) throw e;
    return ClientAuthorizationTokenData(accessToken: token);
  }

  @override
  Future<void> clearAuthorizationToken(ClearAuthorizationTokenParams params) async => cleared.add(params.accessToken);

  @override
  Future<void> disconnect(DisconnectParams params) async => disconnected = true;

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  Future<AuthenticationResults?>? attemptLightweightAuthentication(AttemptLightweightAuthenticationParameters p) =>
      null;

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) => throw UnimplementedError();

  @override
  bool authorizationRequiresUserInteraction() => true;

  @override
  Future<ServerAuthorizationTokenData?> serverAuthorizationTokensForScopes(
    ServerAuthorizationTokensForScopesParameters params,
  ) async => null;

  @override
  bool supportsAuthenticate() => false;
}

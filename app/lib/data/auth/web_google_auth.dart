/// Google sign-in on the web: Google Identity Services, through the
/// `google_sign_in_web` plugin (docs/GoogleDrive.md, Web).
///
/// One click on **Sign in with Google** opens Google's window, which asks
/// for the account and for every scope at once. The access token it gives
/// reads the account from Google's userinfo endpoint. No refresh token is
/// ever kept in the browser: access tokens last about an hour, and the
/// browser plugin renews one only from a click, so when one runs out the app
/// asks the user to sign in again to keep saving.
library;

import 'package:dio/dio.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

import 'auth_service.dart';
import 'google_oauth.dart';

class WebGoogleAuth implements AuthService {
  WebGoogleAuth({required this.config, required this.remembered, this._platform, Dio? http, DateTime Function()? now})
    : _http = http ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15))),
      _now = now ?? DateTime.now;

  final GoogleOAuthConfig config;
  final RememberedAccount remembered;
  final GoogleSignInPlatform? _platform;
  final Dio _http;
  final DateTime Function() _now;

  GoogleSignInPlatform get _plugin => _platform ?? GoogleSignInPlatform.instance;
  Future<void>? _initialized;
  GoogleAccount? _account;
  String? _accessToken;
  DateTime? _expiresAt;

  @override
  bool get available => config.webClientId.isNotEmpty;

  /// Loads Google's script once, when it is first needed.
  Future<void> _init() => _initialized ??= _plugin.init(InitParameters(clientId: config.webClientId));

  @override
  Future<GoogleAccount?> restore() async => _account = await remembered.read();

  @override
  Future<GoogleAccount> signIn() async {
    // Signed in already (allowing access again), Google offers that account.
    final token = await _authorize(hint: _account);
    final account = await _identify(token);
    _account = account;
    await remembered.write(account);
    return account;
  }

  @override
  void cancelSignIn() {
    // Google's window is the browser's; closing it ends the sign-in.
  }

  /// Asks Google for a token for every scope, from a click.
  Future<String> _authorize({required GoogleAccount? hint}) async {
    await _init();
    final ClientAuthorizationTokenData? data;
    try {
      data = await _plugin.clientAuthorizationTokensForScopes(
        ClientAuthorizationTokensForScopesParameters(
          request: AuthorizationRequestDetails(
            scopes: GoogleScopes.all,
            userId: hint?.email,
            email: hint?.email,
            promptIfUnauthorized: true,
          ),
        ),
      );
    } on GoogleSignInException catch (e) {
      throw webSignInError(e);
    }
    if (data == null) throw const SignInException('Signing in was cancelled.', cancelled: true);
    return data.accessToken;
  }

  /// Checks that [token] grants `drive.file`, and reads its account.
  Future<GoogleAccount> _identify(String token) async {
    try {
      final info = await _http.get<Map<String, dynamic>>(
        GoogleEndpoints.tokenInfo,
        queryParameters: {'access_token': token},
      );
      requireAccess(info.data!['scope'] as String?);
      final user = await _http.get<Map<String, dynamic>>(
        GoogleEndpoints.userInfo,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      _accessToken = token;
      final seconds = int.tryParse('${info.data!['expires_in']}') ?? 3600;
      _expiresAt = _now().add(Duration(seconds: seconds));
      return accountFromClaims(user.data!);
    } on DioException catch (e) {
      throw googleFailure(e);
    }
  }

  @override
  Future<String?> accessToken({bool interactive = false}) async {
    final token = _accessToken;
    if (token != null && _expiresAt!.isAfter(_now().add(const Duration(minutes: 1)))) return token;
    if (!interactive) return null;
    final account = _account;
    final renewed = await _authorize(hint: account);
    final signedIn = await _identify(renewed);
    if (account != null && signedIn.id != account.id) {
      _accessToken = null;
      throw SignInException('That is ${signedIn.email}. Sign in again as ${account.email}, or sign out first.');
    }
    return _accessToken;
  }

  @override
  void dropAccessToken() {
    _accessToken = null;
    _expiresAt = null;
  }

  @override
  Future<void> signOut() async {
    final token = _accessToken;
    _account = null;
    _accessToken = null;
    _expiresAt = null;
    await remembered.write(null);
    if (_initialized == null) return;
    try {
      if (token != null) await _plugin.clearAuthorizationToken(ClearAuthorizationTokenParams(accessToken: token));
      await _plugin.disconnect(const DisconnectParams());
    } on Object {
      // Offline: nothing is kept in the browser any more.
    }
  }
}

/// What a failed web sign-in means. Google shows its "Access blocked" page in
/// its own window and reports only that the window closed, so a closed window
/// may be a block too. Google's error codes come in [GoogleSignInException]'s
/// details as `code: <error>`.
SignInException webSignInError(GoogleSignInException e) {
  if (e.code == GoogleSignInExceptionCode.canceled) {
    return const SignInException('Signing in was cancelled.', cancelled: true, mayBeBlocked: true);
  }
  if (e.code == GoogleSignInExceptionCode.uiUnavailable) {
    return const SignInException(
      "Your browser blocked Google's sign-in window. Allow pop-ups for this site, then try again.",
    );
  }
  if (RegExp(r'code: (\w+)').firstMatch(e.details?.toString() ?? '')?.group(1) case final code?) {
    return googleSignInError(code, description: e.description);
  }
  return SignInException('Google could not sign you in: ${e.description ?? e.code.name}.', mayBeBlocked: true);
}

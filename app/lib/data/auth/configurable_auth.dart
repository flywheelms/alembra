/// Google sign-in whose OAuth clients can be set while the app runs, from
/// Initial Setup, when the build has none of its own.
library;

import 'auth_service.dart';

class ConfigurableAuth implements AuthService, OAuthSetup {
  ConfigurableAuth._(this._build, this._store, this._create, GoogleOAuthConfig saved)
    : _config = _build.or(saved),
      _inner = _create(_build.or(saved));

  /// The build's clients, or else the ones kept in [store].
  static Future<ConfigurableAuth> open({
    required GoogleOAuthConfig build,
    required OAuthClientStore store,
    required AuthService Function(GoogleOAuthConfig) create,
  }) async => ConfigurableAuth._(build, store, create, await store.read());

  final GoogleOAuthConfig _build;
  final OAuthClientStore _store;

  /// The platform's sign-in for a config: [UnavailableAuth] when the config
  /// lacks this platform's client.
  final AuthService Function(GoogleOAuthConfig) _create;

  GoogleOAuthConfig _config;
  AuthService _inner;

  @override
  GoogleOAuthConfig get config => _config;

  @override
  Future<void> save(GoogleOAuthConfig clients) async {
    final trimmed = GoogleOAuthConfig(
      webClientId: clients.webClientId.trim(),
      desktopClientId: clients.desktopClientId.trim(),
      desktopClientSecret: clients.desktopClientSecret.trim(),
    );
    await _store.write(trimmed);
    _use(_build.or(trimmed));
  }

  @override
  Future<void> clear() async {
    await _store.write(const GoogleOAuthConfig());
    _use(_build);
  }

  void _use(GoogleOAuthConfig config) {
    if (config == _config) return;
    _inner.cancelSignIn();
    _config = config;
    _inner = _create(config);
  }

  @override
  bool get available => _inner.available;

  @override
  Future<GoogleAccount?> restore() => _inner.restore();

  @override
  Future<GoogleAccount> signIn() => _inner.signIn();

  @override
  void cancelSignIn() => _inner.cancelSignIn();

  @override
  Future<String?> accessToken({bool interactive = false}) => _inner.accessToken(interactive: interactive);

  @override
  void dropAccessToken() => _inner.dropAccessToken();

  @override
  Future<void> signOut() => _inner.signOut();
}

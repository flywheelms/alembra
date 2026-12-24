import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// Keeps the signed-in account's identity in shared preferences: the
/// browser's local storage on web, an app data file on desktop. Never a
/// token.
class PrefsAccountStore implements AccountStore {
  PrefsAccountStore._(this._prefs);

  static const key = 'alembra.account';

  final SharedPreferencesWithCache _prefs;

  static Future<PrefsAccountStore> open() async => PrefsAccountStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {key})),
  );

  @override
  Future<String?> read() async => _prefs.getString(key);

  @override
  Future<void> write(String? json) => json == null ? _prefs.remove(key) : _prefs.setString(key, json);
}

/// Keeps OAuth clients entered in Initial Setup: the ids in shared
/// preferences, and a Desktop client's secret in [secrets], the operating
/// system's credential store (none on the web, whose clients have no secret).
class PrefsOAuthClientStore implements OAuthClientStore {
  PrefsOAuthClientStore._(this._prefs, this._secrets);

  static const webKey = 'alembra.oauth.webClientId';
  static const desktopKey = 'alembra.oauth.desktopClientId';
  static const secretKey = 'alembra.oauth.desktopClientSecret';

  final SharedPreferencesWithCache _prefs;
  final SecretStore? _secrets;

  static Future<PrefsOAuthClientStore> open({SecretStore? secrets}) async => PrefsOAuthClientStore._(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {webKey, desktopKey}),
    ),
    secrets,
  );

  @override
  Future<GoogleOAuthConfig> read() async => GoogleOAuthConfig(
    webClientId: _prefs.getString(webKey) ?? '',
    desktopClientId: _prefs.getString(desktopKey) ?? '',
    desktopClientSecret: await _secrets?.read(secretKey) ?? '',
  );

  @override
  Future<void> write(GoogleOAuthConfig clients) async {
    Future<void> put(String key, String value) => value.isEmpty ? _prefs.remove(key) : _prefs.setString(key, value);
    await put(webKey, clients.webClientId);
    await put(desktopKey, clients.desktopClientId);
    final secrets = _secrets;
    if (secrets == null) return;
    clients.desktopClientSecret.isEmpty
        ? await secrets.delete(secretKey)
        : await secrets.write(secretKey, clients.desktopClientSecret);
  }
}

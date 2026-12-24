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

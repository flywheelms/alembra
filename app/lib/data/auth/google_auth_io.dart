import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../platform/open_url.dart';
import 'auth_service.dart';
import 'desktop_google_auth.dart';
import 'prefs_account_store.dart';

/// The desktop's sign-in, or [UnavailableAuth] when the build has no Desktop
/// client.
AuthService createGoogleAuth(GoogleOAuthConfig config, RememberedAccount remembered) {
  final auth = DesktopGoogleAuth(
    config: config,
    remembered: remembered,
    secrets: SecureSecretStore(),
    openBrowser: openUrl,
  );
  return auth.available ? auth : const UnavailableAuth();
}

/// The operating system's credential store: libsecret on Linux, Windows
/// Credential Manager, and the macOS Keychain.
class SecureSecretStore implements SecretStore {
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Where Initial Setup keeps the clients it is given: the secret in the
/// credential store.
Future<OAuthClientStore> openOAuthClientStore() => PrefsOAuthClientStore.open(secrets: SecureSecretStore());

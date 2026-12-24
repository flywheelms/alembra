import 'auth_service.dart';
import 'prefs_account_store.dart';
import 'web_google_auth.dart';

/// The browser's sign-in, or [UnavailableAuth] when the build has no Web
/// client.
AuthService createGoogleAuth(GoogleOAuthConfig config, RememberedAccount remembered) {
  final auth = WebGoogleAuth(config: config, remembered: remembered);
  return auth.available ? auth : const UnavailableAuth();
}

/// Where Initial Setup keeps the Web client it is given.
Future<OAuthClientStore> openOAuthClientStore() => PrefsOAuthClientStore.open();

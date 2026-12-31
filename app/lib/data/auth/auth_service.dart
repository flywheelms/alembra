/// Google sign-in, the only account Alembra needs (D49, docs/GoogleDrive.md).
///
/// The app keeps the signed-in account's identity on the device, so it opens
/// with no network and under Offline Lock once the user has signed in. Tokens
/// never leave the sign-in service: the browser keeps only short-lived access
/// tokens, and the desktop keeps its refresh token in the operating system's
/// credential store.
library;

import 'dart:async';
import 'dart:convert';

/// Who is signed in: the Google account's id, name, email address and
/// picture. Kept on the device; never a token.
class GoogleAccount {
  const GoogleAccount({required this.id, required this.email, this.name, this.pictureUrl});

  /// Google's stable user id (`sub`). Each account has its own local copy,
  /// keyed by it, so switching accounts never mixes data.
  final String id;
  final String email;
  final String? name;
  final String? pictureUrl;

  /// The name to show: the account's name, or its email address.
  String get displayName => (name == null || name!.isEmpty) ? email : name!;

  Map<String, Object?> toJson() => {'id': id, 'email': email, 'name': name, 'pictureUrl': pictureUrl};

  factory GoogleAccount.fromJson(Map<String, Object?> json) => GoogleAccount(
    id: json['id']! as String,
    email: json['email']! as String,
    name: json['name'] as String?,
    pictureUrl: json['pictureUrl'] as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is GoogleAccount &&
      other.id == id &&
      other.email == email &&
      other.name == name &&
      other.pictureUrl == pictureUrl;

  @override
  int get hashCode => Object.hash(id, email, name, pictureUrl);

  @override
  String toString() => 'GoogleAccount($email)';
}

/// The scopes Alembra asks for. `drive.file` reaches only the files Alembra
/// creates, so Google treats it as a low-risk scope (docs/GoogleDrive.md).
/// `datastore` reaches Firestore in the user's own Google Cloud project, for
/// their settings and Model Inventory (D75); signing in works without it.
abstract final class GoogleScopes {
  static const driveFile = 'https://www.googleapis.com/auth/drive.file';
  static const datastore = 'https://www.googleapis.com/auth/datastore';
  static const identity = ['openid', 'email', 'profile'];
  static const all = [...identity, driveFile, datastore];
}

/// The OAuth clients Alembra signs in with: given to the build with
/// `--dart-define`, or entered in Initial Setup ([OAuthSetup]). Without them
/// the app opens on Initial Setup.
class GoogleOAuthConfig {
  const GoogleOAuthConfig({this.webClientId = '', this.desktopClientId = '', this.desktopClientSecret = ''});

  /// From `ALEMBRA_GOOGLE_WEB_CLIENT_ID`, `ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID`
  /// and `ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET`.
  const GoogleOAuthConfig.fromEnvironment()
    : webClientId = const String.fromEnvironment('ALEMBRA_GOOGLE_WEB_CLIENT_ID'),
      desktopClientId = const String.fromEnvironment('ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID'),
      desktopClientSecret = const String.fromEnvironment('ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET');

  final String webClientId;
  final String desktopClientId;

  /// Google's Desktop clients have a "secret" that Google says is not treated
  /// as one, since every copy of the app carries it; PKCE protects the flow.
  final String desktopClientSecret;

  /// This config, with [other]'s values where this one has none: the build's
  /// clients win over ones entered in Initial Setup.
  GoogleOAuthConfig or(GoogleOAuthConfig other) => GoogleOAuthConfig(
    webClientId: webClientId.isNotEmpty ? webClientId : other.webClientId,
    desktopClientId: desktopClientId.isNotEmpty ? desktopClientId : other.desktopClientId,
    desktopClientSecret: desktopClientId.isNotEmpty ? desktopClientSecret : other.desktopClientSecret,
  );

  @override
  bool operator ==(Object other) =>
      other is GoogleOAuthConfig &&
      other.webClientId == webClientId &&
      other.desktopClientId == desktopClientId &&
      other.desktopClientSecret == desktopClientSecret;

  @override
  int get hashCode => Object.hash(webClientId, desktopClientId, desktopClientSecret);
}

/// Why a client entered in Initial Setup cannot be used; null when it can.
String? checkClientId(String id) {
  final trimmed = id.trim();
  if (trimmed.isEmpty) return 'Paste the client ID.';
  if (trimmed.startsWith('GOCSPX-')) return 'This is the client secret. Paste the client ID here.';
  if (!RegExp(r'^[0-9]+-[0-9a-z]+\.apps\.googleusercontent\.com$').hasMatch(trimmed)) {
    return 'A client ID looks like 1234567890-abc123.apps.googleusercontent.com.';
  }
  return null;
}

/// Why a Desktop client's secret cannot be used; null when it can.
String? checkClientSecret(String secret) {
  final trimmed = secret.trim();
  if (trimmed.isEmpty) return 'Paste the client secret.';
  if (trimmed.endsWith('.apps.googleusercontent.com')) return 'This is the client ID. Paste the client secret here.';
  if (trimmed.contains(RegExp(r'\s'))) return 'A client secret has no spaces. Copy it again.';
  return null;
}

/// The client in the JSON file the console downloads for a client
/// (**Download JSON**), when the user pastes the whole file; null when
/// [text] is not such a file.
GoogleOAuthConfig? parseClientJson(String text) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('{')) return null;
  try {
    final json = jsonDecode(trimmed);
    if (json is! Map) return null;
    if (json['installed'] case {'client_id': final String id} && final client) {
      return GoogleOAuthConfig(desktopClientId: id, desktopClientSecret: '${client['client_secret'] ?? ''}');
    }
    if (json['web'] case {'client_id': final String id}) return GoogleOAuthConfig(webClientId: id);
  } on FormatException {
    return null;
  }
  return null;
}

/// What Google says of a client pasted in Initial Setup.
enum ClientCheck {
  /// Google knows the client (and accepts the Desktop client's secret).
  ok,

  /// Google knows no client with this ID: mistyped, or created so recently
  /// that Google does not know it yet.
  unknownClient,

  /// Google knows the client but refuses the secret.
  wrongSecret,

  /// Google could not be reached, so the client is unchecked.
  unreachable,
}

/// Asks Google whether a client pasted in Initial Setup exists, before it is
/// kept, to catch copying mistakes.
abstract interface class OAuthClientChecker {
  /// Checks a Web client's [id], or a Desktop client's [id] and [secret].
  Future<ClientCheck> check({required String id, String? secret});
}

/// Checks nothing: for tests and builds that never sign in.
class NoClientCheck implements OAuthClientChecker {
  const NoClientCheck();

  @override
  Future<ClientCheck> check({required String id, String? secret}) async => ClientCheck.ok;
}

/// Initial Setup: the OAuth client a build needs to sign in with Google, when
/// it was built without one (`--dart-define`). The user creates it in their
/// own Google Cloud project and pastes it into the app, which keeps it on the
/// device.
abstract interface class OAuthSetup {
  /// The clients in use: the build's, or else the ones entered here.
  GoogleOAuthConfig get config;

  /// Keeps [clients] on this device and signs in with them from now on.
  Future<void> save(GoogleOAuthConfig clients);

  /// Forgets the clients entered here.
  Future<void> clear();
}

/// Where clients entered in Initial Setup are kept: shared preferences for
/// the ids, and the operating system's credential store for a Desktop
/// client's secret, in the app; memory in tests.
abstract interface class OAuthClientStore {
  Future<GoogleOAuthConfig> read();
  Future<void> write(GoogleOAuthConfig clients);
}

/// An [OAuthClientStore] in memory, for tests.
class MemoryOAuthClientStore implements OAuthClientStore {
  MemoryOAuthClientStore([this.clients = const GoogleOAuthConfig()]);

  GoogleOAuthConfig clients;

  @override
  Future<GoogleOAuthConfig> read() async => clients;

  @override
  Future<void> write(GoogleOAuthConfig clients) async => this.clients = clients;
}

/// Why signing in did not finish.
class SignInException implements Exception {
  const SignInException(this.message, {this.cancelled = false, this.mayBeBlocked = false});

  final String message;

  /// The user closed the window or declined, which is not an error to show.
  final bool cancelled;

  /// The sign-in may have failed because the account's Google Workspace
  /// administrator does not allow Alembra: the sign-in screen offers help on
  /// what to ask them. Google often shows its "Access blocked" page without
  /// telling the app, so a closed window, Cancel or a timeout may be one too.
  final bool mayBeBlocked;

  @override
  String toString() => message;
}

/// Signs the user in with Google, remembers who is signed in, and gives the
/// Drive store its access tokens (step C4).
abstract interface class AuthService {
  /// Whether this build can sign in with Google. Without its OAuth clients
  /// ([GoogleOAuthConfig]) the app opens without an account.
  bool get available;

  /// The account remembered on this device, or null. Needs no network, so
  /// the app opens offline once the user has signed in.
  Future<GoogleAccount?> restore();

  /// Signs in, asking for [GoogleScopes.all]: the system browser on the
  /// desktop, Google's window on the web (only from a click). Throws
  /// [SignInException].
  Future<GoogleAccount> signIn();

  /// Stops a [signIn] that is waiting for the user, which then throws a
  /// cancelled [SignInException].
  void cancelSignIn();

  /// A `drive.file` access token, renewed without asking the user where
  /// Google allows it. With [interactive], it may show Google's consent
  /// window (on the web, only from a click). Null when the user must sign in
  /// again to keep saving.
  Future<String?> accessToken({bool interactive = false});

  /// Forgets the access token in hand, as when Google refuses it (401): the
  /// next [accessToken] renews it, or returns null when that needs a click.
  void dropAccessToken();

  /// Forgets the account and its tokens on this device, and asks Google to
  /// revoke them when it can be reached.
  Future<void> signOut();
}

/// Where a remembered account is kept: shared preferences in the app, a map
/// in tests. Only [GoogleAccount.toJson] is ever written here.
abstract interface class AccountStore {
  Future<String?> read();
  Future<void> write(String? json);
}

/// Keeps the remembered account in an [AccountStore].
class RememberedAccount {
  RememberedAccount(this._store);

  final AccountStore _store;

  Future<GoogleAccount?> read() async {
    final json = await _store.read();
    if (json == null) return null;
    try {
      return GoogleAccount.fromJson((jsonDecode(json) as Map).cast<String, Object?>());
    } on Object {
      return null;
    }
  }

  Future<void> write(GoogleAccount? account) => _store.write(account == null ? null : jsonEncode(account.toJson()));
}

/// An [AccountStore] in memory, for tests.
class MemoryAccountStore implements AccountStore {
  MemoryAccountStore([this.json]);

  String? json;

  @override
  Future<String?> read() async => json;

  @override
  Future<void> write(String? json) async => this.json = json;
}

/// A build with no Google OAuth clients: no sign-in, and no account.
class UnavailableAuth implements AuthService {
  const UnavailableAuth();

  @override
  bool get available => false;

  @override
  Future<GoogleAccount?> restore() async => null;

  @override
  Future<GoogleAccount> signIn() async => throw const SignInException('Google sign-in is not set up in this build.');

  @override
  void cancelSignIn() {}

  @override
  Future<String?> accessToken({bool interactive = false}) async => null;

  @override
  void dropAccessToken() {}

  @override
  Future<void> signOut() async {}
}

/// Where the desktop keeps its secrets (the Google refresh token, and a
/// Desktop client's secret entered in Initial Setup): the operating system's
/// credential store in the app, a map in tests. Never shared preferences,
/// Drive or a log.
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

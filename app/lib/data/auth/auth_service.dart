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
abstract final class GoogleScopes {
  static const driveFile = 'https://www.googleapis.com/auth/drive.file';
  static const identity = ['openid', 'email', 'profile'];
  static const all = [...identity, driveFile];
}

/// Alembra's OAuth clients in its Google Cloud project, given to the build
/// with `--dart-define`. A build without them has no Google sign-in: a
/// developer's build, and the checks on pull requests.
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
}

/// Why signing in did not finish.
class SignInException implements Exception {
  const SignInException(this.message, {this.cancelled = false});

  final String message;

  /// The user closed the window or declined, which is not an error to show.
  final bool cancelled;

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

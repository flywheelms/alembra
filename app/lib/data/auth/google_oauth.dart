/// What the web and desktop sign-ins share: Google's endpoints, the checks on
/// what the user granted, and reading the account from Google's answers.
library;

import 'dart:convert';

import 'package:dio/dio.dart';

import 'auth_service.dart';

abstract final class GoogleEndpoints {
  static const authorize = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const token = 'https://oauth2.googleapis.com/token';
  static const revoke = 'https://oauth2.googleapis.com/revoke';
  static const tokenInfo = 'https://oauth2.googleapis.com/tokeninfo';
  static const userInfo = 'https://openidconnect.googleapis.com/v1/userinfo';
}

/// Shown when the user signed in but left a permission unticked on Google's
/// consent screen, which Google lets them do. Alembra needs both.
const accessNotAllowed =
    'Alembra needs both permissions Google asks for: its own folder in your Google Drive, and its database '
    'in Firestore. Sign in again and allow both.';

/// Throws [SignInException] unless [scope] (Google's space-separated list of
/// what the user granted) includes both `drive.file` and `datastore`.
void requireAccess(String? scope) {
  final granted = (scope ?? '').split(' ');
  if (!granted.contains(GoogleScopes.driveFile) || !granted.contains(GoogleScopes.datastore)) {
    throw const SignInException(accessNotAllowed);
  }
}

/// Said when the account's Google Workspace administrator blocks Alembra.
const adminBlocked =
    'Your Google Workspace administrator does not allow Alembra for this account. Ask them to allow it, '
    'or sign in with another Google account.';

/// Said when Google declined without saying why: the user may have cancelled,
/// or a policy refused.
const accessDenied =
    'Google did not give Alembra access. If you did not cancel, your Google Workspace administrator may not '
    'allow Alembra, or this copy of Alembra is still being tested and does not include your account.';

/// Plain words for an OAuth error [code] Google sent back, from the desktop's
/// redirect or the web's token response.
SignInException googleSignInError(String code, {String? description}) => switch (code) {
  'admin_policy_enforced' => const SignInException(adminBlocked, mayBeBlocked: true),
  'access_denied' => const SignInException(accessDenied, mayBeBlocked: true),
  'org_internal' => const SignInException(
    'This copy of Alembra accepts only accounts from the organization that set it up. Sign in with one of '
    'its accounts.',
    mayBeBlocked: true,
  ),
  'disallowed_useragent' => const SignInException(
    'Google does not allow signing in from this browser. Open Alembra in Chrome, Edge, Firefox or Safari.',
  ),
  'invalid_client' || 'unauthorized_client' || 'redirect_uri_mismatch' => SignInException(
    "This copy of Alembra's Google sign-in is not set up correctly ($code). Check its OAuth clients in "
    'Initial Setup.',
  ),
  _ => SignInException(
    'Google could not sign you in (${description?.trim().isNotEmpty ?? false ? description!.trim() : code}).',
    mayBeBlocked: true,
  ),
};

/// The account in an ID token's claims. The token came straight from
/// Google's token endpoint over TLS, so its signature needs no check (OpenID
/// Connect Core, 3.1.3.7).
GoogleAccount accountFromIdToken(String idToken) {
  final parts = idToken.split('.');
  if (parts.length != 3) throw const SignInException('Google sent a sign-in that Alembra could not read.');
  final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map<String, dynamic>;
  return accountFromClaims(claims);
}

/// The account in OpenID Connect claims: an ID token's, or the userinfo
/// endpoint's.
GoogleAccount accountFromClaims(Map<String, dynamic> claims) {
  final id = claims['sub'];
  final email = claims['email'];
  if (id is! String || email is! String) {
    throw const SignInException('Google did not say which account signed in.');
  }
  return GoogleAccount(id: id, email: email, name: claims['name'] as String?, pictureUrl: claims['picture'] as String?);
}

/// A message for a failed call to Google: whether it could be reached.
SignInException googleFailure(DioException e) => switch (e.type) {
  DioExceptionType.connectionError ||
  DioExceptionType.connectionTimeout ||
  DioExceptionType.receiveTimeout ||
  DioExceptionType.sendTimeout => const SignInException('Google cannot be reached. Check the network and try again.'),
  _ => SignInException('Google refused the sign-in (${e.response?.statusCode ?? 'no answer'}).'),
};

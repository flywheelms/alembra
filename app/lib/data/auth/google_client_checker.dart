/// Checks a pasted OAuth client with Google's token endpoint, which answers
/// browsers too (it allows any origin), so the check is the same on the web
/// and the desktop.
library;

import 'package:dio/dio.dart';

import 'auth_service.dart';

/// Sends Google a sign-in code that cannot exist. Google checks the client
/// before the code: `invalid_client` means the client ID is unknown, or the
/// secret is wrong; any other error (`invalid_grant`, `invalid_request`)
/// means Google knows the client. No one is signed in, and nothing but the
/// client ID and secret is sent.
class GoogleClientChecker implements OAuthClientChecker {
  GoogleClientChecker({Dio? http})
    : _http =
          http ??
          Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 8)));

  static const tokenUrl = 'https://oauth2.googleapis.com/token';

  /// The code sent, which Google never issued.
  static const checkCode = 'alembra-client-check';

  final Dio _http;

  @override
  Future<ClientCheck> check({required String id, String? secret}) async {
    try {
      final response = await _http.post<Object?>(
        tokenUrl,
        data: {
          'client_id': id,
          'client_secret': ?secret,
          'grant_type': 'authorization_code',
          'code': checkCode,
          'redirect_uri': 'http://127.0.0.1',
        },
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          responseType: ResponseType.json,
          validateStatus: (_) => true,
        ),
      );
      final body = response.data;
      final error = body is Map ? body['error'] : null;
      if (error != 'invalid_client') return ClientCheck.ok;
      final description = '${(body as Map)['error_description'] ?? ''}'.toLowerCase();
      if (description.contains('not found') || secret == null) return ClientCheck.unknownClient;
      return ClientCheck.wrongSecret;
    } on DioException {
      return ClientCheck.unreachable;
    }
  }
}

/// Opening links from the UI.
library;

import '../platform/open_url.dart' as platform;

/// Opens a link in the user's default app (web page, mailto:, sms:). Tests
/// replace it.
Future<bool> Function(String url) urlOpener = platform.openUrl;

/// Alembra's privacy policy and terms of service on alembra.org, which
/// Google's consent screen also links to (Initial Setup, step 3d).
const privacyUrl = 'https://alembra.org/privacy.html';
const termsUrl = 'https://alembra.org/terms.html';

/// Where the user sees and removes the apps that can use their Google
/// account, Alembra among them; the privacy policy points there too.
const googleConnectionsUrl = 'https://myaccount.google.com/connections';

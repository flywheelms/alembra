/// Opening links from the UI.
library;

import '../platform/open_url.dart' as platform;

/// Opens a link in the user's default app (web page, mailto:, sms:). Tests
/// replace it.
Future<bool> Function(String url) urlOpener = platform.openUrl;

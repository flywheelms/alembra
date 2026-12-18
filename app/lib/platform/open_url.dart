/// Opens links (web pages, mailto:, sms:) in the user's default apps.
library;

export 'open_url_io.dart' if (dart.library.js_interop) 'open_url_web.dart';

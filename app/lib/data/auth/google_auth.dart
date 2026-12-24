/// The Google sign-in for the platform the app runs on.
library;

export 'google_auth_io.dart' if (dart.library.js_interop) 'google_auth_web.dart';

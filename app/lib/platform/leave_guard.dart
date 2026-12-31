/// Asking before the web page is left with unsaved changes (D118).
library;

export 'leave_guard_io.dart' if (dart.library.js_interop) 'leave_guard_web.dart';

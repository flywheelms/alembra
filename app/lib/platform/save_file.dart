/// Saves a text file the user exported: a download in the browser, a file in
/// the Downloads folder on the desktop.
library;

export 'save_file_io.dart' if (dart.library.js_interop) 'save_file_web.dart';

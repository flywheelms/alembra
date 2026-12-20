/// Window controls that differ between desktop and web (F11 full screen, Ctrl+Q quit).
library;

export 'window_mode_io.dart' if (dart.library.js_interop) 'window_mode_web.dart';

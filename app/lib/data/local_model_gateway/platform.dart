/// What reaching the Local Model Gateway needs from each platform: on desktop
/// dart:io's client, in a browser the Fetch API, which streams a response as
/// it arrives (XMLHttpRequest, dio's browser default, does not).
library;

export 'platform_io.dart' if (dart.library.js_interop) 'platform_web.dart';

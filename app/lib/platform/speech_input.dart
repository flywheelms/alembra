/// Voice input for the prompt composer (D39): the browser's speech recognition
/// on the web, a simulation in the desktop preview.
library;

export 'speech_types.dart';
export 'speech_input_io.dart' if (dart.library.js_interop) 'speech_input_web.dart';

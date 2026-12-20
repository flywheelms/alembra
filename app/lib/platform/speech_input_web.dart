import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'speech_types.dart';

JSFunction? get _constructor =>
    globalContext.getProperty<JSFunction?>('SpeechRecognition'.toJS) ??
    globalContext.getProperty<JSFunction?>('webkitSpeechRecognition'.toJS);

/// True when the browser offers speech recognition (Chrome, Edge, Safari).
bool get speechAvailable => _constructor != null;

/// Browsers may send the audio to their speech service, so Offline Lock
/// blocks voice input on the web.
const bool speechUsesCloud = true;

/// True when the words are simulated rather than recognized.
const bool speechSimulated = false;

/// Starts the browser's speech recognition (the Web Speech API). [onResult]
/// receives the phrase being heard, then the final phrase; [onEnd] runs when
/// the browser ends the session itself, with an error code if it failed.
SpeechSession startSpeech({required SpeechResultCallback onResult, required void Function(String? error) onEnd}) {
  final recognition = _constructor!.callAsConstructor<JSObject>();
  recognition.setProperty('continuous'.toJS, true.toJS);
  recognition.setProperty('interimResults'.toJS, true.toJS);
  final session = _WebSession(recognition);
  String? error;
  recognition.setProperty(
    'onresult'.toJS,
    ((JSObject event) {
      if (session.stopped) return;
      final from = event.getProperty<JSNumber>('resultIndex'.toJS).toDartInt;
      final results = event.getProperty<JSObject>('results'.toJS);
      final count = results.getProperty<JSNumber>('length'.toJS).toDartInt;
      final interim = StringBuffer();
      for (var i = from; i < count; i++) {
        final result = results.getProperty<JSObject>('$i'.toJS);
        final transcript = result.getProperty<JSObject>('0'.toJS).getProperty<JSString>('transcript'.toJS).toDart;
        if (result.getProperty<JSBoolean>('isFinal'.toJS).toDart) {
          onResult(transcript, true);
        } else {
          interim.write(transcript);
        }
      }
      if (interim.isNotEmpty) onResult(interim.toString(), false);
    }).toJS,
  );
  recognition.setProperty(
    'onerror'.toJS,
    ((JSObject event) => error = event.getProperty<JSString?>('error'.toJS)?.toDart).toJS,
  );
  recognition.setProperty(
    'onend'.toJS,
    (() {
      if (!session.stopped) onEnd(error);
    }).toJS,
  );
  recognition.callMethod<JSAny?>('start'.toJS);
  return session;
}

class _WebSession implements SpeechSession {
  _WebSession(this._recognition);

  final JSObject _recognition;
  bool stopped = false;

  @override
  void stop() {
    if (stopped) return;
    stopped = true;
    _recognition.callMethod<JSAny?>('stop'.toJS);
  }
}

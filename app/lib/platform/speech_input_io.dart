import 'dart:async';

import 'speech_types.dart';

/// The desktop preview has no speech engine yet (Q44), so voice input is
/// simulated: it "hears" a sample prompt a word at a time.
const bool speechAvailable = true;

/// True when recognition sends audio off the device, so Offline Lock blocks it.
const bool speechUsesCloud = false;

/// True when the words are simulated rather than recognized.
const bool speechSimulated = true;

const _phrases = [
  'Which of these approaches would be easiest for a small team to maintain?',
  'Summarize the main risks and how to reduce each one.',
  'Give me three options and recommend one.',
];
var _next = 0;

/// Starts listening. [onResult] receives the phrase so far, then the final
/// phrase; [onEnd] runs if the session ends on its own (never, here).
SpeechSession startSpeech({required SpeechResultCallback onResult, required void Function(String? error) onEnd}) =>
    _SimulatedSession(_phrases[_next++ % _phrases.length], onResult);

class _SimulatedSession implements SpeechSession {
  _SimulatedSession(String phrase, SpeechResultCallback onResult) {
    final words = phrase.split(' ');
    var heard = 0;
    _timer = Timer.periodic(const Duration(milliseconds: 300), (t) {
      heard++;
      final done = heard >= words.length;
      onResult(words.take(heard).join(' '), done);
      if (done) t.cancel();
    });
  }

  late final Timer _timer;

  @override
  void stop() => _timer.cancel();
}

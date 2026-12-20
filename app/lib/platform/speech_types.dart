/// Shared types for voice input (D39).
library;

/// Receives recognized speech: [text] is the current phrase, and [isFinal] is
/// true once the recognizer will not change it again.
typedef SpeechResultCallback = void Function(String text, bool isFinal);

/// A running speech recognition session.
abstract interface class SpeechSession {
  /// Stops listening. No more results arrive.
  void stop();
}

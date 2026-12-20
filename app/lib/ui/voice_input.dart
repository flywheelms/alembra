import 'dart:async';

import 'package:flutter/widgets.dart';

import '../platform/speech_input.dart';

/// Dictation into a text field (D39). Recognized words go in at the cursor,
/// and the user can keep editing while voice input is on: a phrase still being
/// recognized is replaced as it changes, unless the user has edited it, in
/// which case the next words go in at the cursor instead. Voice input turns off
/// after [start]'s time limit, or when [stop] is called (for example by Consult).
class VoiceInput extends ChangeNotifier {
  VoiceInput(this.text);

  final TextEditingController text;

  static const _tick = Duration(milliseconds: 100);

  SpeechSession? _session;
  Timer? _ticker;
  Duration _limit = Duration.zero;
  Duration _elapsed = Duration.zero;

  /// The phrase still being recognized as last heard, the text it put into
  /// [text], and where that text sits.
  String? _heard;
  String? _pending;
  int _pendingStart = 0;

  /// The start of the phrase the user has already edited: those words are
  /// theirs, so only words heard after them are added.
  String _owned = '';

  bool get active => _session != null;

  /// The share of the time limit left, from 1 down to 0.
  double get remaining =>
      _limit == Duration.zero ? 0 : 1 - (_elapsed.inMilliseconds / _limit.inMilliseconds).clamp(0.0, 1.0);

  /// Seconds left before voice input turns off.
  int get secondsLeft => ((_limit - _elapsed).inMilliseconds / 1000).ceil();

  /// Starts listening for [limit]. [onError] receives a message if the
  /// recognizer stops on its own because of an error.
  void start(Duration limit, {void Function(String message)? onError}) {
    if (active) return;
    _limit = limit;
    _elapsed = Duration.zero;
    _resetPhrase();
    _session = startSpeech(
      onResult: apply,
      onEnd: (error) {
        _finish();
        if (error != null && error != 'no-speech' && error != 'aborted') onError?.call(_describe(error));
      },
    );
    _ticker = Timer.periodic(_tick, (_) {
      _elapsed += _tick;
      if (_elapsed >= _limit) {
        stop();
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  /// Turns voice input off. Words already recognized stay in the text.
  void stop() {
    _session?.stop();
    _finish();
  }

  void _finish() {
    if (_session == null) return;
    _session = null;
    _ticker?.cancel();
    _ticker = null;
    _resetPhrase();
    notifyListeners();
  }

  static String _describe(String error) => switch (error) {
    'not-allowed' || 'service-not-allowed' => 'Voice input needs permission to use the microphone.',
    'audio-capture' => 'No microphone was found.',
    'network' => 'Voice input could not reach the browser\'s speech service.',
    _ => 'Voice input stopped: $error.',
  };

  void _resetPhrase() {
    _heard = null;
    _pending = null;
    _owned = '';
  }

  /// Where the pending text is now: where it was put, or the nearest place it
  /// moved to when the user typed before it; null once the user has edited it.
  int? _findPending(String current) {
    final pending = _pending;
    if (pending == null || pending.isEmpty) return null;
    bool at(int i) => i >= 0 && i + pending.length <= current.length && current.startsWith(pending, i);
    if (at(_pendingStart)) return _pendingStart;
    int? best;
    for (var i = current.indexOf(pending); i >= 0; i = current.indexOf(pending, i + 1)) {
      if (best == null || (i - _pendingStart).abs() < (best - _pendingStart).abs()) best = i;
    }
    return best;
  }

  /// Puts recognized [phrase] into the text. Exposed for tests.
  @visibleForTesting
  void apply(String phrase, bool isFinal) {
    if (!active) return;
    final value = text.value;
    final current = value.text;
    int start;
    int end;
    final found = _findPending(current);
    if (found != null) {
      start = found;
      end = found + _pending!.length;
    } else {
      // The user edited the phrase being recognized (or there is none yet):
      // keep their edit, and add only words heard after it, at the cursor.
      if (_pending != null && _pending!.isNotEmpty) _owned = _heard ?? '';
      final selection = value.selection;
      start = selection.isValid ? selection.start : current.length;
      end = selection.isValid ? selection.end : current.length;
    }
    final words = _owned.isNotEmpty && phrase.startsWith(_owned) ? phrase.substring(_owned.length) : phrase;
    var insert = words.trim();
    if (insert.isNotEmpty && start > 0 && current[start - 1].trim().isNotEmpty) insert = ' $insert';
    final delta = insert.length - (end - start);
    // A cursor before the replaced text stays; one inside or after it moves
    // with it. A cursor where new words are inserted ends up after them.
    int moved(int offset) => offset < start || (offset == start && end > start)
        ? offset
        : (offset >= end ? offset + delta : start + insert.length);
    final selection = value.selection.isValid
        ? TextSelection(
            baseOffset: moved(value.selection.baseOffset),
            extentOffset: moved(value.selection.extentOffset),
          )
        : TextSelection.collapsed(offset: start + insert.length);
    text.value = TextEditingValue(text: current.replaceRange(start, end, insert), selection: selection);
    if (isFinal) {
      _resetPhrase();
    } else {
      _heard = phrase;
      _pending = insert;
      _pendingStart = start;
    }
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

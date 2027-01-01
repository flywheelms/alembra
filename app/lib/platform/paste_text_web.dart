import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Calls [take] with the text of each paste while [active], in place of the
/// browser pasting it: the browser's paste event, which carries the
/// clipboard without asking for permission. Returns a function that stops
/// listening.
void Function() listenForPastedText(bool Function() active, void Function(String text) take) {
  final options = web.AddEventListenerOptions(capture: true);
  final listener = ((web.ClipboardEvent e) {
    final text = e.clipboardData?.getData('text/plain') ?? '';
    if (text.isEmpty || !active()) return;
    e.preventDefault();
    take(text);
  }).toJS;
  web.document.addEventListener('paste', listener, options);
  return () => web.document.removeEventListener('paste', listener, web.EventListenerOptions(capture: true));
}

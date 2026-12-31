import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// While [hasUnsaved] says so, closing or reloading the tab makes the browser
/// ask first. A page cannot show its own dialog then, only the browser's, so
/// when the user chooses to stay, [stayed] runs right after, to list what is
/// unsaved. If the user leaves, the page is gone and it never runs. Returns a
/// function that stops guarding.
void Function() guardLeaving({required bool Function() hasUnsaved, required void Function() stayed}) {
  void onBeforeUnload(web.Event event) {
    if (!hasUnsaved()) return;
    event.preventDefault();
    (event as web.BeforeUnloadEvent).returnValue = '';
    // Timers wait while the browser asks, so this runs only once the user
    // has chosen to stay.
    Timer(const Duration(milliseconds: 300), stayed);
  }

  final listener = onBeforeUnload.toJS;
  web.window.addEventListener('beforeunload', listener);
  return () => web.window.removeEventListener('beforeunload', listener);
}

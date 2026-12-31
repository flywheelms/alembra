import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// While [hasUnsaved] says so, closing or reloading the tab makes the browser
/// ask first. A page cannot show its own dialog then, only the browser's, and
/// it is not told which the user chose, so [stayed] runs once the user is
/// clearly still here: at their next click or key, or after a pause, unless
/// the page is being left. Returns a function that stops guarding.
void Function() guardLeaving({required bool Function() hasUnsaved, required void Function() stayed}) {
  Timer? pending;

  void show() {
    if (pending == null) return;
    pending!.cancel();
    pending = null;
    stayed();
  }

  void onBeforeUnload(web.Event event) {
    if (!hasUnsaved()) return;
    event.preventDefault();
    (event as web.BeforeUnloadEvent).returnValue = '';
    // Timers wait while the browser asks. Leaving a page can take a while
    // (a reload waits for the server), so the pause is long enough not to
    // show the list on the way out; a click or key shows it at once.
    pending?.cancel();
    pending = Timer(const Duration(milliseconds: 2500), show);
  }

  void onPageHide(web.Event _) {
    pending?.cancel();
    pending = null;
  }

  void onInteraction(web.Event _) => show();

  final beforeUnload = onBeforeUnload.toJS;
  final pageHide = onPageHide.toJS;
  final interaction = onInteraction.toJS;
  web.window.addEventListener('beforeunload', beforeUnload);
  web.window.addEventListener('pagehide', pageHide);
  for (final type in const ['pointerdown', 'keydown']) {
    web.window.addEventListener(type, interaction, true.toJS);
  }
  return () {
    pending?.cancel();
    web.window.removeEventListener('beforeunload', beforeUnload);
    web.window.removeEventListener('pagehide', pageHide);
    for (final type in const ['pointerdown', 'keydown']) {
      web.window.removeEventListener(type, interaction, true.toJS);
    }
  };
}

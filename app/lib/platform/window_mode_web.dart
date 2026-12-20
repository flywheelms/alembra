import 'dart:js_interop';

@JS('document')
external _Document get _document;

extension type _Document._(JSObject _) implements JSObject {
  external JSObject? get fullscreenElement;
  external _Element get documentElement;
  external JSPromise<JSAny?> exitFullscreen();
}

extension type _Element._(JSObject _) implements JSObject {
  external JSPromise<JSAny?> requestFullscreen();
}

/// Enters or leaves browser full screen (the Fullscreen API).
Future<void> toggleFullScreen() async {
  try {
    if (_document.fullscreenElement == null) {
      await _document.documentElement.requestFullscreen().toDart;
    } else {
      await _document.exitFullscreen().toDart;
    }
  } catch (_) {
    // The browser refused, for example without a user gesture.
  }
}

/// Does nothing: a web page cannot close its own browser tab. The user closes
/// the tab instead (Ctrl+W), so Quit is listed as desktop only.
Future<void> quitApp() async {}

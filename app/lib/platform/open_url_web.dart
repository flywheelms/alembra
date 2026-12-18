import 'dart:js_interop';

@JS('window.open')
external JSObject? _open(String url, String target, String features);

@JS('window.location')
external _Location get _location;

extension type _Location._(JSObject _) implements JSObject {
  external set href(String value);
}

/// Opens web pages in a new tab, and mailto:/sms: links in the user's mail or
/// messaging app.
Future<bool> openUrl(String url) async {
  try {
    if (url.startsWith('http')) {
      _open(url, '_blank', 'noopener');
    } else {
      _location.href = url;
    }
    return true;
  } catch (_) {
    return false;
  }
}

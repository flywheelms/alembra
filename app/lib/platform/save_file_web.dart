import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Downloads [text] as [name], where the browser saves downloads. Returns
/// [name], or null when the browser refused.
Future<String?> saveTextFile(String name, String text) async {
  try {
    final blob = web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: 'application/x-ndjson'));
    final url = web.URL.createObjectURL(blob);
    final a = web.HTMLAnchorElement()
      ..href = url
      ..download = name;
    web.document.body!.append(a);
    a.click();
    a.remove();
    web.URL.revokeObjectURL(url);
    return name;
  } catch (_) {
    return null;
  }
}

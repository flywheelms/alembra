import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// The web reads pasted images from the paste event instead
/// ([listenForPastedImages]), which needs no permission.
Future<Uint8List?> clipboardImage() async => null;

/// Calls [take] with the images of each paste while [active] (D94): the
/// browser's paste event, which carries the clipboard without asking for
/// permission. A paste that holds text is left to paste the text. Returns
/// a function that stops listening.
void Function() listenForPastedImages(bool Function() active, void Function(List<Uint8List> images) take) {
  final options = web.AddEventListenerOptions(capture: true);
  final listener = ((web.ClipboardEvent e) {
    final data = e.clipboardData;
    if (data == null || !active() || data.getData('text/plain').isNotEmpty) return;
    final files = data.files;
    final images = [
      for (var i = 0; i < files.length; i++)
        if (files.item(i) case final f? when f.type.startsWith('image/')) f,
    ];
    if (images.isEmpty) return;
    e.preventDefault();
    () async {
      take([for (final f in images) (await f.arrayBuffer().toDart).toDart.asUint8List()]);
    }();
  }).toJS;
  web.document.addEventListener('paste', listener, options);
  return () => web.document.removeEventListener('paste', listener, web.EventListenerOptions(capture: true));
}

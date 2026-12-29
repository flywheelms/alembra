import 'package:web/web.dart' as web;

/// Inserts [text] at the cursor of the focused text field through the
/// browser's own editing command (D96), so the browser's undo history, which
/// undoes typing on the web, records it and Ctrl+Z takes it back. False when
/// no text field has focus or the browser refuses.
bool insertTextNatively(String text) {
  final tag = web.document.activeElement?.tagName.toLowerCase();
  if (tag != 'textarea' && tag != 'input') return false;
  try {
    return web.document.execCommand('insertText', false, text);
  } catch (_) {
    return false;
  }
}

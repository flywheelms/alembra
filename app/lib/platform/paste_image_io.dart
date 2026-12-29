import 'dart:typed_data';

import 'package:pasteboard/pasteboard.dart';

/// The image on the system clipboard, if any (D94): PNG on Linux and macOS,
/// BMP on Windows. Null when it holds none or cannot be read.
Future<Uint8List?> clipboardImage() async {
  try {
    return await Pasteboard.image;
  } catch (_) {
    return null;
  }
}

/// On the web, images arrive with the browser's paste event; the desktop
/// reads the clipboard when the paste shortcut is pressed instead
/// ([clipboardImage]), so there is nothing to listen for.
void Function() listenForPastedImages(bool Function() active, void Function(List<Uint8List> images) take) => () {};

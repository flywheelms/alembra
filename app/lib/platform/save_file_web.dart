import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'save_folder.dart';

extension type _PickerOptions._(JSObject _) implements JSObject {
  external factory _PickerOptions({String id, String mode});
}

extension on web.Window {
  external JSPromise<web.FileSystemDirectoryHandle> showDirectoryPicker(_PickerOptions options);
}

/// Whether this browser lets a page save into a folder the user picks:
/// Chrome and Edge do; Firefox and Safari do not.
bool get canPickSaveFolder => web.window.has('showDirectoryPicker');

/// Null: the browser saves downloads where its own settings say.
Future<SaveFolder?> defaultSaveFolder() async => null;

/// Asks for a folder, and for leave to write in it. Null when the user
/// cancels. [from] is for the desktop: the browser reopens its picker in the
/// folder last picked.
Future<SaveFolder?> pickSaveFolder({SaveFolder? from}) async {
  try {
    final handle = await web.window
        .showDirectoryPicker(_PickerOptions(id: 'alembra-download', mode: 'readwrite'))
        .toDart;
    return SaveFolder(handle.name, handle);
  } catch (e) {
    if ('$e'.contains('AbortError')) return null;
    rethrow;
  }
}

/// Saves [bytes] as [name], of type [mime]: into [folder], adding ` (2)`,
/// ` (3)`… rather than replacing a file already there, or as a download when
/// [folder] is null. Returns the name used, or null when the browser refused.
Future<String?> saveBytesFile(String name, Uint8List bytes, {required String mime, SaveFolder? folder}) async {
  try {
    if (folder == null) return _download(name, bytes, mime);
    final dir = folder.handle as web.FileSystemDirectoryHandle;
    var n = 1;
    while (await _exists(dir, numberedName(name, n))) {
      n++;
    }
    final to = numberedName(name, n);
    final file = await dir.getFileHandle(to, web.FileSystemGetFileOptions(create: true)).toDart;
    final out = await file.createWritable().toDart;
    await out.write(bytes.toJS).toDart;
    await out.close().toDart;
    return to;
  } catch (_) {
    return null;
  }
}

/// Whether [dir] holds [name], as a file or a folder.
Future<bool> _exists(web.FileSystemDirectoryHandle dir, String name) async {
  try {
    await dir.getFileHandle(name).toDart;
    return true;
  } catch (e) {
    if ('$e'.contains('NotFoundError')) return false;
    if ('$e'.contains('TypeMismatchError')) return true;
    rethrow;
  }
}

String _download(String name, Uint8List bytes, String mime) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
  return name;
}

/// Downloads [text] as [name], where the browser saves downloads. Returns
/// [name], or null when the browser refused.
Future<String?> saveTextFile(String name, String text) =>
    saveBytesFile(name, utf8.encode(text), mime: 'application/x-ndjson');

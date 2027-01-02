@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:alembra/platform/save_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

/// Saving in a real browser, which `flutter test --platform chrome` runs. The
/// browser's private folder stands in for the one the user would pick.
void main() {
  test('saves into the folder picked, never replacing a file', () async {
    final root = await web.window.navigator.storage.getDirectory().toDart;
    final dir = await root.getDirectoryHandle('picked', web.FileSystemGetDirectoryOptions(create: true)).toDart;
    _pickerGives(() => _resolve(dir));
    final folder = (await pickSaveFolder())!;
    expect(folder.label, 'picked');

    Future<String?> save(List<int> b) =>
        saveBytesFile('Mine.pdf', Uint8List.fromList(b), mime: 'application/pdf', folder: folder);
    expect(await save([1, 2]), 'Mine.pdf');
    expect(await save([3]), 'Mine (2).pdf');
    final file = await (await dir.getFileHandle('Mine.pdf').toDart).getFile().toDart;
    expect((await file.arrayBuffer().toDart).toDart.asUint8List(), [1, 2]);
    await root.removeEntry('picked', web.FileSystemRemoveOptions(recursive: true)).toDart;
  });

  test('closing the browser\'s folder picker gives null', () async {
    _pickerGives(() => _reject(web.DOMException('closed', 'AbortError')));
    expect(await pickSaveFolder(), isNull);
  });
}

@JS('Promise.reject')
external JSPromise<JSAny?> _reject(JSAny reason);

@JS('Promise.resolve')
external JSPromise<JSAny?> _resolve(JSAny value);

/// Puts [picker] in place of the browser's own folder dialog.
void _pickerGives(JSPromise<JSAny?> Function() picker) =>
    web.window.setProperty('showDirectoryPicker'.toJS, picker.toJS);

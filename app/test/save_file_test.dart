import 'dart:io';
import 'dart:typed_data';

import 'package:alembra/platform/save_file.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saves into the folder chosen, never replacing a file', () async {
    final dir = await Directory.systemTemp.createTemp('alembra_save');
    addTearDown(() => dir.delete(recursive: true));
    final folder = SaveFolder(dir.path, dir.path);
    Future<String?> save(int b) =>
        saveBytesFile('My v1.2 notes.md', Uint8List.fromList([b]), mime: 't', folder: folder);
    final sep = Platform.pathSeparator;
    expect(await save(1), '${dir.path}${sep}My v1.2 notes.md');
    expect(await save(2), '${dir.path}${sep}My v1.2 notes (2).md');
    expect(await save(3), '${dir.path}${sep}My v1.2 notes (3).md');
    expect(File('${dir.path}${sep}My v1.2 notes.md').readAsBytesSync(), [1]);
  });

  test('a folder that is gone gives null', () async {
    final gone = SaveFolder('gone', '${Directory.systemTemp.path}/alembra-not-there-${DateTime.now().microsecond}');
    expect(await saveBytesFile('a.md', Uint8List(0), mime: 't', folder: gone), isNull);
  });
}

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';

import 'save_folder.dart';

/// The desktop's own dialog always picks folders.
bool get canPickSaveFolder => true;

/// The user's Downloads folder; their home folder when there is none.
Future<SaveFolder?> defaultSaveFolder() async {
  String? path;
  try {
    path = (await getDownloadsDirectory())?.path;
  } on Exception {
    // No Downloads folder is known: use the home folder.
  }
  path ??= Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.';
  return SaveFolder(path, path);
}

/// Asks for a folder, starting in [from]. Null when the user cancels.
Future<SaveFolder?> pickSaveFolder({SaveFolder? from}) async {
  final path = await getDirectoryPath(initialDirectory: from?.handle as String?, confirmButtonText: 'Choose');
  return path == null ? null : SaveFolder(path, path);
}

/// Writes [bytes] to [name] in [folder], the Downloads folder when null,
/// adding ` (2)`, ` (3)`… rather than replacing a file already there. Returns
/// the file's path, or null when it could not be written. [mime] is for the
/// web.
Future<String?> saveBytesFile(String name, Uint8List bytes, {required String mime, SaveFolder? folder}) async {
  try {
    final dir = (folder ?? await defaultSaveFolder())!.handle as String;
    final prefix = dir.endsWith(Platform.pathSeparator) ? dir : '$dir${Platform.pathSeparator}';
    var n = 1;
    while (await FileSystemEntity.type('$prefix${numberedName(name, n)}') != FileSystemEntityType.notFound) {
      n++;
    }
    final file = File('$prefix${numberedName(name, n)}');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } on Exception {
    return null;
  }
}

/// Writes [text] to [name] in the Downloads folder, as [saveBytesFile] does.
Future<String?> saveTextFile(String name, String text) =>
    saveBytesFile(name, utf8.encode(text), mime: 'application/x-ndjson');

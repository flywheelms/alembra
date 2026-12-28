import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Writes [text] to [name] in the user's Downloads folder (their home folder
/// when there is none), adding ` (2)`, ` (3)`… rather than replacing a file
/// already there. Returns the file's path, or null when it could not be
/// written.
Future<String?> saveTextFile(String name, String text) async {
  try {
    final dir =
        await getDownloadsDirectory() ??
        Directory(Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'] ?? '.');
    final dot = name.lastIndexOf('.');
    final (stem, ext) = dot < 0 ? (name, '') : (name.substring(0, dot), name.substring(dot));
    var file = File('${dir.path}${Platform.pathSeparator}$name');
    for (var n = 2; await file.exists(); n++) {
      file = File('${dir.path}${Platform.pathSeparator}$stem ($n)$ext');
    }
    await file.writeAsString(text, flush: true);
    return file.path;
  } on Exception {
    return null;
  }
}

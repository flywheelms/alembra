import 'dart:math';

import 'package:file_selector/file_selector.dart';

/// Lets the user pick files to add to a turn (D91), with the system's open
/// dialog on the desktop and the browser's on the web. Returns what
/// [readFiles] reads of them; empty when the user cancels.
Future<List<(String, List<int>)>> pickFiles({required int limit}) async => readFiles(await openFiles(), limit: limit);

/// Each of [files]' name and bytes, reading at most [limit] + 1 bytes of each,
/// so a file too large to add is never read whole. For picked and dropped
/// files alike.
Future<List<(String, List<int>)>> readFiles(List<XFile> files, {required int limit}) async => [
  for (final f in files)
    (
      f.name,
      await f.openRead(0, min(await f.length(), limit + 1)).fold<List<int>>([], (all, part) => all..addAll(part)),
    ),
];

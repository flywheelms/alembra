import 'package:file_selector/file_selector.dart';

/// Lets the user pick files to add to a turn (D91), with the system's open
/// dialog on the desktop and the browser's on the web. Returns each file's
/// name and bytes, reading at most [limit] + 1 bytes of each, so a file too
/// large to add is never read whole. Empty when the user cancels.
Future<List<(String, List<int>)>> pickFiles({required int limit}) async {
  final files = await openFiles();
  return [
    for (final f in files)
      (f.name, await f.openRead(0, limit + 1).fold<List<int>>([], (all, part) => all..addAll(part))),
  ];
}

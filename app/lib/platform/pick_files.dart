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

/// Lets the user pick one text file with one of [extensions], such as a
/// shared configuration (D108), and reads its name and text. Null when the
/// user cancels. Throws a [FormatException] for a file larger than [limit]
/// bytes.
Future<({String name, String text})?> pickTextFile({
  required String label,
  required List<String> extensions,
  int limit = 1 << 20,
  String tooLarge = 'is too large to be a configuration: a configuration is well under 1 MB.',
}) async {
  final f = await openFile(
    acceptedTypeGroups: [
      XTypeGroup(label: label, extensions: extensions, uniformTypeIdentifiers: const ['public.json']),
    ],
  );
  if (f == null) return null;
  if (await f.length() > limit) {
    throw FormatException('${f.name} $tooLarge');
  }
  return (name: f.name, text: await f.readAsString());
}

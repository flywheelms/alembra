/// The `Alembra` folder at the top of the user's Drive (G1): found by its
/// tag, created when it does not exist, and kept to one when two devices
/// create it at once (docs/GoogleDrive.md, The root folder).
library;

import 'drive_client.dart';

/// The root folder's tags, and the file that says what it is.
abstract final class AlembraRoot {
  static const name = 'Alembra';
  static const tag = 'alembraRoot';
  static const description =
      'Alembra keeps your consultations, Refinements and training data here. '
      'You can rename or move this folder; deleting it deletes your Alembra data.';

  /// `alembra.json`: the folder's format version, and when and by what it
  /// was created.
  static const manifest = 'alembra.json';
  static const schemaVersion = 1;
}

class DriveRoot {
  DriveRoot(this.drive, {required this.createdBy, DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DriveClient drive;

  /// What made the folder, written to `alembra.json`, such as
  /// `{"app": "Alembra 0.1.3", "platform": "linux"}`.
  final Map<String, String> createdBy;
  final DateTime Function() _now;

  static final _query =
      "mimeType = '${DriveClient.folderMimeType}' and appProperties has { key='${AlembraRoot.tag}' and value='1' }";

  /// The `Alembra` folder, wherever the user moved it and whatever they
  /// renamed it: the one that exists, or a new one in My Drive's top level.
  ///
  /// Two new devices can each create one at the same moment. After creating
  /// one, a device looks again; the oldest wins, with the smaller id breaking
  /// a tie, and the device whose folder lost moves its files into the winner
  /// and puts its folder in the Trash.
  Future<DriveFile> ensure() async {
    final found = await drive.list(_query);
    if (found.isNotEmpty) return _winner(found);

    final created = await drive.createFolder(
      AlembraRoot.name,
      appProperties: const {AlembraRoot.tag: '1'},
      description: AlembraRoot.description,
    );
    await drive.createJson(
      AlembraRoot.manifest,
      {
        'format': 'alembra',
        'schemaVersion': AlembraRoot.schemaVersion,
        'createdAt': _now().toUtc().toIso8601String(),
        'createdBy': createdBy,
      },
      parent: created.id,
      appProperties: const {'kind': 'manifest'},
    );

    final again = await drive.list(_query);
    final winner = _winner([...again.where((f) => f.id != created.id), created]);
    if (winner.id == created.id) return created;
    for (final child in await drive.list("'${created.id}' in parents")) {
      // The winner has its own manifest.
      if (child.name == AlembraRoot.manifest) continue;
      await drive.move(child.id, from: created.id, to: winner.id);
    }
    await drive.trash(created.id);
    return winner;
  }

  static DriveFile _winner(List<DriveFile> roots) => roots.reduce((a, b) {
    final at = a.createdTime, bt = b.createdTime;
    if (at != null && bt != null && at != bt) return at.isBefore(bt) ? a : b;
    return a.id.compareTo(b.id) <= 0 ? a : b;
  });
}

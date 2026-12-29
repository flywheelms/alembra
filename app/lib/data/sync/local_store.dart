/// The device's local copy and outbox (G4, docs/GoogleDrive.md, Writing):
/// every record this device holds, the records waiting to be uploaded, and
/// where the changes feed was last read. One Dart database on both
/// platforms: IndexedDB on web, a file in the app's data folder on desktop.
/// It can always be rebuilt from Drive.
library;

import 'package:sembast/sembast.dart';

import 'sync_record.dart';

/// A record waiting to be uploaded, with the Drive file id reserved for it.
class OutboxEntry {
  const OutboxEntry({required this.key, required this.recordId, this.fileId});

  /// Its place in the outbox: entries upload in this order.
  final int key;
  final String recordId;
  final String? fileId;
}

class LocalStore {
  LocalStore._(this._db);

  static Future<LocalStore> open(DatabaseFactory factory, String path) async =>
      LocalStore._(await factory.openDatabase(path));

  final Database _db;
  final _records = StoreRef<String, Map<String, Object?>>('records');
  final _outbox = intMapStoreFactory.store('outbox');
  final _meta = StoreRef<String, Object?>('meta');

  /// Drive file ids already read or written, so they are not downloaded again.
  final _files = StoreRef<String, String>('files');

  Future<List<SyncRecord>> records() async => [
    for (final r in await _records.find(_db)) SyncRecord.fromJson(r.value.cast<String, Object?>()),
  ];

  Future<bool> hasRecord(String recordId) async => await _records.record(recordId).exists(_db);

  /// Adds records from Drive. Ones already held change nothing.
  Future<List<SyncRecord>> addRecords(Iterable<SyncRecord> records) => _db.transaction((tx) async {
    final added = <SyncRecord>[];
    for (final r in records) {
      final ref = _records.record(r.recordId);
      if (await ref.exists(tx)) continue;
      await ref.put(tx, r.toJson());
      added.add(r);
    }
    return added;
  });

  /// Keeps a change made on this device and queues it for upload, at once
  /// and together.
  Future<void> enqueue(Iterable<SyncRecord> records) => _db.transaction((tx) async {
    for (final r in records) {
      await _records.record(r.recordId).put(tx, r.toJson());
      await _outbox.add(tx, {'recordId': r.recordId});
    }
  });

  Future<List<OutboxEntry>> outbox() async => [
    for (final e in await _outbox.find(_db, finder: Finder(sortOrders: [SortOrder(Field.key)])))
      OutboxEntry(key: e.key, recordId: e.value['recordId']! as String, fileId: e.value['fileId'] as String?),
  ];

  Future<int> pendingCount() => _outbox.count(_db);

  Future<SyncRecord?> record(String recordId) async {
    final value = await _records.record(recordId).get(_db);
    return value == null ? null : SyncRecord.fromJson(value.cast<String, Object?>());
  }

  /// Keeps the file id reserved for an outbox entry, so a retry uses the same one.
  Future<void> reserve(int key, String fileId) => _outbox.record(key).update(_db, {'fileId': fileId});

  /// The entry is in Drive: it leaves the outbox.
  Future<void> uploaded(int key, String fileId, String recordId) => _db.transaction((tx) async {
    await _outbox.record(key).delete(tx);
    await _files.record(fileId).put(tx, recordId);
  });

  Future<bool> knowsFile(String fileId) async => await _files.record(fileId).exists(_db);

  Future<void> knowFiles(Map<String, String> files) => _db.transaction((tx) async {
    for (final e in files.entries) {
      await _files.record(e.key).put(tx, e.value);
    }
  });

  /// The Drive files known to hold [recordIds].
  Future<List<String>> filesOf(Set<String> recordIds) async => [
    for (final f in await _files.find(_db))
      if (recordIds.contains(f.value)) f.key,
  ];

  /// Erases [recordIds] from this device, with any of them still waiting in
  /// the outbox, then compacts the database so their content is not left
  /// behind: on desktop the file is rewritten without them, and on the web
  /// the database's history is purged (D73).
  Future<void> erase(Set<String> recordIds) async {
    if (recordIds.isEmpty) return;
    await _db.transaction((tx) async {
      for (final id in recordIds) {
        await _records.record(id).delete(tx);
      }
      for (final e in await _outbox.find(tx)) {
        if (recordIds.contains(e.value['recordId'])) await _outbox.record(e.key).delete(tx);
      }
    });
    await _db.compact();
  }

  Future<T?> meta<T>(String key) async => await _meta.record(key).get(_db) as T?;

  Future<void> setMeta(String key, Object? value) async =>
      value == null ? await _meta.record(key).delete(_db) : await _meta.record(key).put(_db, value);

  Future<void> close() => _db.close();
}

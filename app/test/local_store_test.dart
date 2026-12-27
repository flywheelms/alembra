// The device's local copy (G4): erasing a deleted consultation's records
// leaves none of their content in the database file on desktop (D73).

import 'dart:io';

import 'package:alembra/data/sync/local_store.dart';
import 'package:alembra/data/sync/sync_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';

SyncRecord record(String id, String consultationId, String text) => SyncRecord(
  recordId: id,
  kind: RecordKind.turnAppended,
  consultationId: consultationId,
  replica: 'r1',
  at: DateTime.utc(2026, 12, 27),
  body: {
    'turn': {'id': '$consultationId-t1', 'prompt': text},
  },
);

void main() {
  test('erased records leave no trace in the desktop database file, and leave the outbox', () async {
    final dir = await Directory.systemTemp.createTemp('alembra-local-store');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/account-test.db';
    final store = await LocalStore.open(databaseFactoryIo, path);
    await store.enqueue([record('1', 'c1', 'Confidential trial results'), record('2', 'c2', 'Lunch menu')]);
    expect(await File(path).readAsString(), contains('Confidential trial results'));

    await store.erase({'1'});
    expect((await store.records()).map((r) => r.recordId), ['2']);
    expect((await store.outbox()).map((e) => e.recordId), ['2']);
    final file = await File(path).readAsString();
    expect(file, isNot(contains('Confidential trial results')));
    expect(file, contains('Lunch menu'));
    await store.close();

    // Still erased after the app opens again.
    final reopened = await LocalStore.open(databaseFactoryIo, path);
    expect((await reopened.records()).map((r) => r.recordId), ['2']);
    await reopened.close();
  });
}

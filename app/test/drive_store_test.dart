// The Drive store and sync (Consultation C4): two or three simulated devices
// over one FakeDrive, each with its own clock (some skewed), its own local
// copy and its own offline switch (docs/GoogleDrive.md, Testing).

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:alembra/data/consultation_json.dart';
import 'package:alembra/data/drive/drive_client.dart';
import 'package:alembra/data/mock/mock_knowledge_cloud.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/data/sync/drive_knowledge_cloud.dart';
import 'package:alembra/data/sync/fold.dart';
import 'package:alembra/data/sync/hlc.dart';
import 'package:alembra/data/sync/local_store.dart';
import 'package:alembra/data/sync/sync_record.dart';
import 'package:alembra/domain/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

import 'fake_drive.dart';
import 'google_drive_test.dart' show TokenAuth;
import 'eligible.dart';

/// The time every device's clock reads, plus its own skew. Each reading
/// moves it on a millisecond, so records are never stamped alike by accident.
var _time = DateTime.utc(2026, 12, 24, 12);
DateTime _tick() => _time = _time.add(const Duration(milliseconds: 1));

class Device {
  Device(this.drive, this.name, {Duration skew = Duration.zero, int seed = 1}) : link = DeviceLink(drive) {
    service = DriveKnowledgeCloudService(
      openStore: (account) => LocalStore.open(databaseFactoryMemory, '$name/$account'),
      deleteStore: (account) => databaseFactoryMemory.deleteDatabase('$name/$account'),
      deviceName: name,
      fallback: MockKnowledgeCloudService(seeded: false),
      pollInterval: const Duration(hours: 1),
      now: () => _tick().add(skew),
      random: Random(seed),
    );
  }

  final FakeDrive drive;
  final String name;
  final DeviceLink link;
  late final DriveKnowledgeCloudService service;

  DriveClient get client => DriveClient(auth: TokenAuth(), http: Dio()..httpClientAdapter = link, sleep: (_) async {});

  Future<void> start() async {
    await service.openFor('acct');
    service.connect(client, 'root');
    await service.sync();
  }

  set offline(bool value) => link.offline = value;

  Future<Conversation> consultation(String id) async => (await service.loadConsultation(id))!;

  /// The whole state, as text, to compare devices.
  Future<String> snapshot() async {
    final page = await service.listConsultations(limit: 1000);
    final archived = await service.listConsultations(tab: ConsultationTab.archived, limit: 1000);
    final ids = [...page.items, ...archived.items].map((h) => h.id).toList()..sort();
    return jsonEncode({
      'consultations': [for (final id in ids) conversationToJson(await consultation(id))],
      'pairs': [for (final p in await service.listPairs()) pairToJson(p)],
    });
  }
}

ModelResponse done(String model, String text) => ModelResponse(modelId: model, blindLabel: model.toUpperCase())
  ..provenance = eligible(model)
  ..text = text
  ..status = ResponseStatus.done;

Turn turn(String id, String prompt) => Turn(id: id, prompt: prompt, createdAt: _time, responses: []);

Conversation newConsultation(String id) => Conversation(id: id, title: '', turns: [], createdAt: _time);

void main() {
  late FakeDrive drive;
  late Device a, b;

  setUp(() async {
    drive = FakeDrive();
    drive.add(name: 'Alembra', id: 'root', appProperties: {'alembraRoot': '1'});
    a = Device(drive, 'Linux desktop', seed: 1);
    b = Device(drive, 'Chrome on Linux', seed: 2);
  });

  tearDown(() async {
    await a.service.close();
    await b.service.close();
    await databaseFactoryMemory.deleteDatabase('Linux desktop/account-acct');
    await databaseFactoryMemory.deleteDatabase('Chrome on Linux/account-acct');
  });

  /// One consultation with a turn, two answers, a Distillation and a Refinement.
  Future<void> consult(Device d, String id) async {
    final s = d.service;
    await s.createConsultation(newConsultation(id));
    await s.renameConsultation(id, 'Pricing');
    await s.appendTurn(id, turn('$id-t1', 'What should we charge?'));
    await s.recordResponse(id, '$id-t1', done('a', 'Ten dollars.'));
    await s.recordResponse(id, '$id-t1', done('b', 'Twelve dollars.'));
    await s.recordSummary(
      id,
      turn('$id-t1', '')
        ..summary = 'They differ on price.'
        ..summaryStatus = ResponseStatus.done,
    );
    await s.saveRefinement(id, '$id-t1', Refinement(text: 'Eleven dollars.', savedAt: _time));
  }

  group('writing and reading', () {
    test('a change on one device reaches another, with its Preference Pairs', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      expect(a.service.syncStatus.value.pending, 0);
      expect(drive.contents('record'), hasLength(7));

      await b.start();
      final c = await b.consultation('c1');
      expect(c.title, 'Pricing');
      expect(c.turns.single.responses.map((r) => r.text), ['Ten dollars.', 'Twelve dollars.']);
      expect(c.turns.single.summary, 'They differ on price.');
      expect(c.turns.single.refinement!.text, 'Eleven dollars.');
      expect((await b.service.listPairs()).map((p) => p.id), unorderedEquals(['c1-t1~a', 'c1-t1~b']));
      expect(await b.snapshot(), await a.snapshot());
    });

    test('a consultation removed from the lists on one device is removed on another, its data kept', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.setPinOrder('c1', 0);
      await a.service.remove('c1');
      await a.service.sync();

      await b.start();
      // Only the removed tab, which the Dataset view reads, lists it.
      for (final tab in ConsultationTab.values) {
        final ids = (await b.service.listConsultations(tab: tab)).items.map((h) => h.id);
        expect(ids, tab == ConsultationTab.removed ? contains('c1') : isNot(contains('c1')), reason: tab.name);
      }
      final c = await b.consultation('c1');
      expect(c.isRemoved, isTrue);
      expect(c.pinnedOrder, isNull);
      expect(c.turns.single.refinement!.text, 'Eleven dollars.');
      expect((await b.service.listPairs()).map((p) => p.id), unorderedEquals(['c1-t1~a', 'c1-t1~b']));
      expect(await b.snapshot(), await a.snapshot());
    });

    test("a consultation deleted with its data goes to Drive's Trash, and its tombstone stays", () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      final folder = drive.live.singleWhere((f) => f.appProperties['folder'] == 'consultation:c1');
      await a.service.delete('c1');
      await a.service.sync();
      expect(folder.trashed, isTrue, reason: 'recoverable from the Trash for 30 days');
      expect(folder.deleted, isFalse);
      expect(
        drive.live.where((f) => f.appProperties['consultationId'] == 'c1' && f.parents.contains(folder.id)),
        isEmpty,
      );
      expect(drive.contents('record').where((r) => r['kind'] == 'consultation.deleted'), hasLength(1));

      await b.start();
      expect(await b.service.loadConsultation('c1'), isNull);
    });

    test('with Skip the Trash, a consultation deleted with its data is deleted from Drive at once', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      final folder = drive.live.singleWhere((f) => f.appProperties['folder'] == 'consultation:c1');
      await a.service.delete('c1', skipTrash: true);
      await a.service.sync();
      expect(folder.deleted, isTrue);
      expect(drive.contents('record').single['kind'], 'consultation.deleted');

      await b.start();
      expect(await b.service.loadConsultation('c1'), isNull);
    });

    test("deleted with its data, it is erased from every device's local copy, leaving only the tombstone", () async {
      await a.start();
      await consult(a, 'c1');
      await consult(a, 'c2');
      await a.service.updatePair(
        (await a.service.listPairs()).firstWhere((p) => p.turnId == 'c1-t1')..status = PairStatus.approved,
      );
      await a.service.sync();
      await b.start();
      expect(await b.service.loadConsultation('c1'), isNotNull);

      await a.service.delete('c1');
      Future<List<SyncRecord>> held(Device d) async =>
          (await LocalStore.open(databaseFactoryMemory, '${d.name}/account-acct')).records();
      bool aboutC1(SyncRecord r) => r.consultationId == 'c1' || '${r.body['pairId']}'.startsWith('c1-');
      // At once on this device, before any upload.
      expect((await held(a)).where(aboutC1).map((r) => r.kind), ['consultation.deleted']);
      await a.service.sync();
      await b.service.sync();
      expect((await held(b)).where(aboutC1).map((r) => r.kind), ['consultation.deleted']);
      expect(await b.service.loadConsultation('c1'), isNull);
      expect((await b.consultation('c2')).turns.single.refinement!.text, 'Eleven dollars.', reason: 'others stay');
      expect((await b.service.listPairs()).map((p) => p.turnId).toSet(), {'c2-t1'});
    });

    test(
      "a deleted turn is erased from every device's local copy and from Drive, leaving only its removal (D97)",
      () async {
        await a.start();
        await consult(a, 'c1');
        await a.service.appendTurn('c1', turn('c1-t2', 'And next year?'));
        await a.service.recordResponse('c1', 'c1-t2', done('a', 'Fifteen dollars.'));
        await a.service.updatePair(
          (await a.service.listPairs()).firstWhere((p) => p.turnId == 'c1-t1')..status = PairStatus.approved,
        );
        await a.service.sync();
        await b.start();
        expect((await b.consultation('c1')).turns.map((t) => t.id), ['c1-t1', 'c1-t2']);
        bool aboutT1(Map<String, dynamic> r) => '${r['body']}'.contains('c1-t1') && r['kind'] != RecordKind.turnRemoved;
        expect(drive.contents('record').where(aboutT1), isNotEmpty);

        await a.service.removeTurn('c1', 'c1-t1');
        Future<List<SyncRecord>> held(Device d) async =>
            (await LocalStore.open(databaseFactoryMemory, '${d.name}/account-acct')).records();
        bool aboutTurn(SyncRecord r) =>
            r.body['turnId'] == 'c1-t1' ||
            (r.body['turn'] as Map?)?['id'] == 'c1-t1' ||
            '${r.body['pairId']}'.startsWith('c1-t1~');
        // At once on this device, before any upload.
        expect((await held(a)).where(aboutTurn).map((r) => r.kind), [RecordKind.turnRemoved]);
        await a.service.sync();
        expect(drive.contents('record').where(aboutT1), isEmpty, reason: 'its files are deleted from Drive');
        expect(drive.files.values.where((f) => f.deleted), isNotEmpty);
        await b.service.sync();
        expect((await held(b)).where(aboutTurn).map((r) => r.kind), [RecordKind.turnRemoved]);
        expect((await b.consultation('c1')).turns.map((t) => t.id), ['c1-t2'], reason: 'the other turn stays');
        expect(await b.service.listPairs(), isEmpty);
        expect(await b.snapshot(), await a.snapshot());

        // A device signing in later never sees it.
        final c = Device(drive, 'Laptop', seed: 3);
        await c.start();
        expect((await c.consultation('c1')).turns.map((t) => t.id), ['c1-t2']);
        expect((await held(c)).where(aboutTurn).map((r) => r.kind), [RecordKind.turnRemoved]);
        await c.service.close();
        await databaseFactoryMemory.deleteDatabase('Laptop/account-acct');
      },
    );

    test('unsent changes to a consultation deleted with its data leave the outbox, and are never uploaded', () async {
      await a.start();
      a.offline = true;
      await consult(a, 'c1');
      expect(a.service.syncStatus.value.pending, 7);
      await a.service.delete('c1');
      expect(a.service.syncStatus.value.pending, 1, reason: 'only the tombstone waits');
      a.offline = false;
      await a.service.sync();
      expect(drive.contents('record').map((r) => r['kind']), ['consultation.deleted']);
    });

    test("wiping erases this device's local copy; signing in again rebuilds it from Drive", () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      await a.service.wipe();
      expect(a.service.isOpen, isFalse);
      final left = await LocalStore.open(databaseFactoryMemory, '${a.name}/account-acct');
      expect(await left.records(), isEmpty);
      expect(await left.meta<String>('pageToken'), isNull);
      await left.close();

      await a.start();
      expect((await a.consultation('c1')).turns.single.refinement!.text, 'Eleven dollars.');
    });

    test("each consultation's Blind Mode reaches the other device, and only that consultation's", () async {
      await a.start();
      await a.service.createConsultation(newConsultation('c1')..blindMode = true);
      await a.service.createConsultation(newConsultation('c2'));
      await a.service.setBlindMode('c2', true);
      await a.service.setBlindMode('c2', false);
      await a.service.sync();

      await b.start();
      expect((await b.consultation('c1')).blindMode, isTrue, reason: 'created in Blind Mode');
      expect((await b.consultation('c2')).blindMode, isFalse, reason: 'the latest change wins');
      expect(await b.snapshot(), await a.snapshot());
    });

    test('an imported consultation reaches the other device whole, marked with who shared it (D80)', () async {
      await a.start();
      final t = turn('i-t1', 'What should we charge?')
        ..responses.addAll([done('a', 'Ten dollars.'), done('b', 'Twelve dollars.')])
        ..summary = 'They differ on price.'
        ..summaryStatus = ResponseStatus.done;
      t.refinementVersions.add(Refinement(text: 'Eleven dollars.', savedAt: _time));
      final c = newConsultation('i')
        ..importedFrom = ImportSource(name: 'Pat Lee', email: 'pat@example.com', sharedAt: _time);
      await a.service.createConsultation(c);
      await a.service.appendTurn('i', t);
      await a.service.sync();

      await b.start();
      final there = await b.consultation('i');
      expect(there.importedFrom?.name, 'Pat Lee');
      expect(there.importedFrom?.email, 'pat@example.com');
      expect(there.turns.single.summary, 'They differ on price.');
      expect(there.turns.single.refinement!.text, 'Eleven dollars.');
      expect((await b.service.listPairs()).map((p) => p.id), unorderedEquals(['i-t1~a', 'i-t1~b']));
      expect(await b.snapshot(), await a.snapshot());
    });

    test('records are filed by consultation, with readable names and tags', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      final records = drive.live.where((f) => f.appProperties['kind'] == 'record').toList();
      final folder = drive.live.singleWhere((f) => f.appProperties['folder'] == 'consultation:c1');
      expect(records.every((f) => f.parents.contains(folder.id)), isTrue);
      expect(records.every((f) => f.appProperties['consultationId'] == 'c1'), isTrue);
      expect(records.first.name, matches(RegExp(r'^2026-12-24T12-00-00Z_consultation-created_\w{6}-0000\.json$')));
    });

    test('changes made later arrive through the changes feed, and the views hear of them', () async {
      await a.start();
      await b.start();
      var heard = 0;
      final sub = b.service.remoteChanges.listen((_) => heard++);
      await consult(a, 'c1');
      await a.service.sync();
      await b.service.sync();
      await Future<void>.delayed(Duration.zero);
      expect((await b.consultation('c1')).turns.single.refinement!.text, 'Eleven dollars.');
      expect(heard, 1);
      await sub.cancel();
    });

    test('offline, changes wait in the outbox, then drain in order', () async {
      await a.start();
      a.offline = true;
      await consult(a, 'c1');
      await a.service.sync();
      expect(a.service.syncStatus.value.pending, 7);
      expect(a.service.syncStatus.value.error, contains('cannot be reached'));
      // Still readable on this device.
      expect((await a.consultation('c1')).turns.single.refinement!.text, 'Eleven dollars.');

      a.offline = false;
      await a.service.sync();
      expect(a.service.syncStatus.value.pending, 0);
      expect(a.service.syncStatus.value.error, isNull);
      final uploaded = [for (final f in drive.contents('record')) f['recordId'] as String];
      expect(uploaded, [...uploaded]..sort(), reason: 'uploaded in record order');
    });

    test('under Offline Lock no Drive call is made until it is lifted', () async {
      await a.start();
      final before = drive.requests.length;
      a.service.paused = true;
      await consult(a, 'c1');
      await a.service.sync();
      expect(drive.requests.length, before);
      a.service.paused = false;
      await a.service.sync();
      expect(a.service.syncStatus.value.pending, 0);
    });

    test('an upload sent again after a lost answer is never stored twice', () async {
      await a.start();
      final lossy = _LoseFirstUploadAnswer(drive);
      a.service.connect(
        DriveClient(auth: TokenAuth(), http: Dio()..httpClientAdapter = lossy, sleep: (_) async {}),
        'root',
      );
      await a.service.createConsultation(newConsultation('c1'));
      await a.service.sync(); // Drive stored it, but the answer was lost.
      expect(a.service.syncStatus.value.pending, 1);
      await a.service.sync(); // Sent again with the same reserved id: refused, and counted as done.
      expect(a.service.syncStatus.value.pending, 0);
      expect(drive.contents('record'), hasLength(1));
    });

    test('restarting keeps the outbox: it uploads after the app opens again', () async {
      await a.start();
      a.offline = true;
      await consult(a, 'c1');
      await a.service.close();
      a.offline = false;
      await a.start();
      expect(a.service.syncStatus.value.pending, 0);
      expect(drive.contents('record'), hasLength(7));
    });

    test('each account has its own local copy', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.openFor('other');
      expect((await a.service.listConsultations()).items, isEmpty);
      await a.service.openFor('acct');
      expect((await a.service.listConsultations()).items.single.id, 'c1');
    });

    test('a file the user broke is skipped, and the rest still loads', () async {
      await a.start();
      await consult(a, 'c1');
      await a.service.sync();
      drive.add(
        name: 'broken.json',
        mimeType: 'application/json',
        appProperties: {'kind': 'record', 'recordId': '9999999999999-0000-zzzzzz'},
      );
      await b.start();
      expect((await b.consultation('c1')).turns, hasLength(1));
    });
  });

  group('when two devices change the same thing', () {
    Future<void> bothStartWith(String id) async {
      await a.start();
      await b.start();
      await a.service.createConsultation(newConsultation(id));
      await a.service.sync();
      await b.service.sync();
    }

    Future<void> exchange() async {
      a.offline = b.offline = false;
      await a.service.sync();
      await b.service.sync();
      await a.service.sync();
    }

    test('both send a prompt: both turns are kept, in the same order everywhere', () async {
      await bothStartWith('c1');
      a.offline = b.offline = true;
      await a.service.appendTurn('c1', turn('ta', 'From A'));
      await b.service.appendTurn('c1', turn('tb', 'From B'));
      await exchange();
      final onA = (await a.consultation('c1')).turns.map((t) => t.id).toList();
      expect(onA, hasLength(2));
      expect((await b.consultation('c1')).turns.map((t) => t.id), onA);
      expect(await b.snapshot(), await a.snapshot());
    });

    test('a stopped turn leaves every device, even when its append arrives after the removal', () async {
      await bothStartWith('c1');
      await a.service.appendTurn('c1', turn('t1', 'Kept'));
      await a.service.appendTurn('c1', turn('t2', 'Stopped'));
      await exchange();
      expect((await b.consultation('c1')).turns.map((t) => t.id), ['t1', 't2']);
      await b.service.removeTurn('c1', 't2');
      await b.service.recordResponse('c1', 't2', done('a', 'Late answer'));
      await exchange();
      expect((await a.consultation('c1')).turns.map((t) => t.id), ['t1']);
      expect(await b.snapshot(), await a.snapshot());

      // The fold drops a turn removed before its append is read.
      SyncRecord rec(String id, String kind, Map<String, Object?> body) =>
          SyncRecord(recordId: id, kind: kind, consultationId: 'c9', replica: 'r', at: _time, body: body);
      final state = fold([
        rec('1', RecordKind.turnRemoved, {'turnId': 'x'}),
        rec('2', RecordKind.turnAppended, {'turn': turnToJson(turn('x', 'Q'))}),
      ]);
      expect(state.consultations['c9']?.turns ?? const [], isEmpty);
    });

    test('the Pinned order one device gives reaches the other', () async {
      await bothStartWith('c1');
      for (final (i, id) in ['p1', 'p2', 'p3'].indexed) {
        await a.service.createConsultation(newConsultation(id));
        await a.service.appendTurn(id, turn('$id-t', 'Q'));
        await a.service.setPinOrder(id, i.toDouble());
      }
      await a.service.setPinOrder('p3', -1); // moved to the top
      await exchange();
      final page = await b.service.listConsultations(tab: ConsultationTab.pinned);
      expect(page.items.map((h) => h.id), ['p3', 'p1', 'p2']);
      expect(await b.snapshot(), await a.snapshot());
    });

    test('two devices reorder pins offline: both moves are kept, other pins stay put', () async {
      await bothStartWith('c1');
      for (final (i, id) in ['p1', 'p2', 'p3', 'p4'].indexed) {
        await a.service.createConsultation(newConsultation(id));
        await a.service.appendTurn(id, turn('$id-t', 'Q'));
        await a.service.setPinOrder(id, i.toDouble());
      }
      await exchange();
      a.offline = b.offline = true;
      await a.service.setPinOrder('p4', -1); // A moves p4 to the top
      await b.service.setPinOrder('p1', 2.5); // B moves p1 between p3 and p4
      await exchange();
      final onA = (await a.service.listConsultations(tab: ConsultationTab.pinned)).items.map((h) => h.id);
      expect(onA, ['p4', 'p2', 'p3', 'p1']);
      expect((await b.service.listConsultations(tab: ConsultationTab.pinned)).items.map((h) => h.id), onA);
      expect(await b.snapshot(), await a.snapshot());
    });

    test('tags added on two devices are both kept; a removal reaches the other', () async {
      await bothStartWith('c1');
      a.offline = b.offline = true;
      await a.service.setTag('c1', 'arctic', true);
      await b.service.setTag('c1', 'policy', true);
      await exchange();
      expect((await a.consultation('c1')).tags, ['arctic', 'policy']);
      expect((await b.consultation('c1')).tags, ['arctic', 'policy']);
      await b.service.setTag('c1', 'arctic', false);
      await exchange();
      expect((await a.consultation('c1')).tags, ['policy']);
      expect(await b.snapshot(), await a.snapshot());
    });

    test('both save a Refinement: both are versions, and the later one is current', () async {
      await bothStartWith('c1');
      await a.service.appendTurn('c1', turn('t1', 'Q'));
      await exchange();
      a.offline = b.offline = true;
      await a.service.saveRefinement('c1', 't1', Refinement(text: 'From A', savedAt: _time));
      await b.service.saveRefinement('c1', 't1', Refinement(text: 'From B', savedAt: _time));
      await exchange();
      final t = (await a.consultation('c1')).turns.single;
      expect(t.refinementVersions.map((r) => r.text), ['From A', 'From B']);
      expect(t.refinementVersions.map((r) => r.version), [1, 2]);
      expect(await b.snapshot(), await a.snapshot());
    });

    test('both rename: the latest wins, even when a device clock runs an hour fast', () async {
      final fast = Device(drive, 'Fast laptop', skew: const Duration(hours: 1), seed: 3);
      addTearDown(() async {
        await fast.service.close();
        await databaseFactoryMemory.deleteDatabase('Fast laptop/account-acct');
      });
      await a.start();
      await fast.start();
      await a.service.createConsultation(newConsultation('c1'));
      await a.service.sync();
      await fast.service.sync();
      await fast.service.renameConsultation('c1', 'From the fast clock');
      await fast.service.sync();
      await a.service.sync();
      // A has seen the fast clock's change, so its own later change sorts after it.
      await a.service.renameConsultation('c1', 'From A, afterwards');
      await a.service.sync();
      await fast.service.sync();
      expect((await fast.consultation('c1')).title, 'From A, afterwards');
      expect((await a.consultation('c1')).title, 'From A, afterwards');
    });

    test('archived on one device while another, offline, continues it: nothing is lost', () async {
      await bothStartWith('c1');
      b.offline = true;
      await a.service.archive('c1');
      await b.service.appendTurn('c1', turn('tb', 'Offline turn'));
      await exchange();
      final c = await a.consultation('c1');
      expect(c.isArchived, isTrue);
      expect(c.turns.single.id, 'tb');
      expect(await b.snapshot(), await a.snapshot());
    });

    test('deleted on one device while another holds changes to it: the tombstone wins', () async {
      await bothStartWith('c1');
      await a.service.archive('c1');
      await exchange();
      b.offline = true;
      await a.service.delete('c1');
      await b.service.renameConsultation('c1', 'Late change');
      await exchange();
      expect(await a.service.loadConsultation('c1'), isNull);
      expect(await b.service.loadConsultation('c1'), isNull);
      expect(drive.live.any((f) => f.appProperties['folder'] == 'tombstones'), isTrue);
    });

    test('deleted at once on one device while another holds changes to it: they are dropped, not sent', () async {
      await bothStartWith('c1');
      b.offline = true;
      await a.service.delete('c1', skipTrash: true);
      await a.service.sync();
      await b.service.renameConsultation('c1', 'Late change');
      await exchange();
      expect(await b.service.loadConsultation('c1'), isNull);
      expect(b.service.syncStatus.value.pending, 0);
      expect(b.service.syncStatus.value.error, isNull);
      expect(drive.live.where((f) => f.appProperties['folder'] == 'consultation:c1'), isEmpty);
      expect(drive.contents('record').where((r) => r['consultationId'] == 'c1').map((r) => r['kind']), [
        'consultation.deleted',
      ]);
    });

    test('two devices review the same Preference Pair: the latest review wins', () async {
      await a.start();
      await b.start();
      await consult(a, 'c1');
      await exchange();
      final pair = (await a.service.listPairs()).first;
      await a.service.updatePair(pair..status = PairStatus.approved);
      await a.service.sync();
      await b.service.sync();
      final onB = (await b.service.listPairs()).firstWhere((p) => p.id == pair.id);
      await b.service.updatePair(onB..status = PairStatus.excluded);
      await exchange();
      expect((await a.service.listPairs()).firstWhere((p) => p.id == pair.id).status, PairStatus.excluded);
    });

    test('a new Refinement keeps a review when the pair\'s content is unchanged, on every device', () async {
      await a.start();
      await b.start();
      await consult(a, 'c1');
      await exchange();
      final pair = (await a.service.listPairs()).first;
      await a.service.updatePair(pair..status = PairStatus.approved);
      // Saved again with the same text: the same content, so still approved.
      await a.service.saveRefinement(
        'c1',
        pair.turnId!,
        Refinement(text: pair.chosen, savedAt: _time.add(const Duration(hours: 1))),
      );
      await exchange();
      for (final d in [a, b]) {
        expect(
          (await d.service.listPairs()).firstWhere((p) => p.id == pair.id).status,
          PairStatus.approved,
          reason: d.name,
        );
      }
      // Edited: new content, so pending again.
      await a.service.saveRefinement(
        'c1',
        pair.turnId!,
        Refinement(text: '${pair.chosen} edited', savedAt: _time.add(const Duration(hours: 2))),
      );
      await exchange();
      for (final d in [a, b]) {
        expect(
          (await d.service.listPairs()).firstWhere((p) => p.id == pair.id).status,
          PairStatus.pending,
          reason: d.name,
        );
      }
    });
  });

  group('the fold', () {
    test('the same records in any order, with duplicates, give the same state', () async {
      await a.start();
      await b.start();
      await consult(a, 'c1');
      await a.service.sync();
      await b.service.sync();
      await b.service.appendTurn('c1', turn('t2', 'And then?'));
      await b.service.recordResponse('c1', 't2', done('a', 'Then this.'));
      await b.service.saveRefinement('c1', 't2', Refinement(text: 'Mine', savedAt: _time));
      final pair = (await b.service.listPairs()).first;
      await b.service.updatePair(pair..status = PairStatus.approved);
      await a.service.deleteRefinement('c1', 'c1-t1');
      await a.service.archive('c1');
      await a.service.sync();
      await b.service.sync();

      final records = [for (final j in drive.contents('record')) SyncRecord.fromJson(j.cast<String, Object?>())];
      String state(Iterable<SyncRecord> rs) {
        final f = fold(rs);
        return jsonEncode({
          'c': [for (final c in f.consultations.values) conversationToJson(c)],
          'p': [for (final p in f.pairs) pairToJson(p)],
        });
      }

      final expected = state(records);
      final rng = Random(7);
      for (var i = 0; i < 25; i++) {
        final shuffled = [...records, ...records.take(rng.nextInt(records.length))]..shuffle(rng);
        expect(state(shuffled), expected);
      }
    });

    test('a record from a newer Alembra is kept but not folded', () {
      final r = SyncRecord(
        recordId: '1766577600000-0000-abcdef',
        kind: RecordKind.consultationCreated,
        consultationId: 'c9',
        replica: 'abcdef',
        at: DateTime.utc(2026, 12, 24),
        body: const {},
        schemaVersion: recordSchemaVersion + 1,
      );
      final f = fold([r]);
      expect(f.consultations, isEmpty);
      expect(f.newer, 1);
    });
  });

  group('hybrid logical clocks', () {
    test('ids sort in causal order, and a clock behind a remote one moves past it', () {
      final clock = HlcClock('aaaaaa', now: () => DateTime.utc(2026, 12, 24));
      final first = clock.next();
      final second = clock.next();
      expect(second.compareTo(first), greaterThan(0));
      expect(second.counter, 1);
      final remote = Hlc(DateTime.utc(2026, 12, 25).millisecondsSinceEpoch, 3, 'bbbbbb');
      clock.observe(remote);
      expect(clock.next().compareTo(remote), greaterThan(0));
      expect(Hlc.parse(first.toString()), first);
    });
  });

  test('the sync status starts idle before an account is open', () {
    final s = DriveKnowledgeCloudService(
      openStore: (_) => throw StateError('not opened'),
      deleteStore: (_) async {},
      deviceName: 'x',
      fallback: MockKnowledgeCloudService(seeded: false),
    );
    expect(s.syncStatus.value, isA<SyncStatus>());
    expect(s.isOpen, isFalse);
  });
}

/// Passes requests to Drive, but loses the answer to the first upload, as a
/// timeout after Drive stored the file would.
class _LoseFirstUploadAnswer implements HttpClientAdapter {
  _LoseFirstUploadAnswer(this.drive);

  final FakeDrive drive;
  var _lost = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancel) async {
    final answer = await drive.fetch(options, requestStream, cancel);
    if (!_lost && options.uri.path.startsWith('/upload/')) {
      _lost = true;
      throw DioException.connectionTimeout(timeout: const Duration(seconds: 20), requestOptions: options);
    }
    return answer;
  }

  @override
  void close({bool force = false}) {}
}

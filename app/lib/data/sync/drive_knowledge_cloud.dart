/// The Preference Store in the user's Google Drive (Consultation C4, D50,
/// G1 to G5; docs/GoogleDrive.md). Every change is applied to the device's
/// local copy at once and queued in the outbox; the outbox uploads records
/// in order, and the changes feed brings in other devices' records. The
/// state is folded from the records, the same way on every device.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../domain/models.dart';
import '../consultation_json.dart';
import '../drive/drive_client.dart';
import '../knowledge_queries.dart';
import '../repositories.dart';
import 'fold.dart';
import 'hlc.dart';
import 'local_store.dart';
import 'sync_record.dart';

/// Opens the local copy named for one Google account.
typedef OpenLocalStore = Future<LocalStore> Function(String name);

/// Erases the local copy named for one Google account.
typedef DeleteLocalStore = Future<void> Function(String name);

class DriveKnowledgeCloudService implements KnowledgeCloudService, SampleData {
  DriveKnowledgeCloudService({
    required this.openStore,
    required this.deleteStore,
    required this.deviceName,
    required this.fallback,
    this.pollInterval = const Duration(seconds: 15),
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  final OpenLocalStore openStore;
  final DeleteLocalStore deleteStore;

  /// This device's name in records, such as `Chrome on Linux`.
  final String deviceName;

  /// Answers while no account is open: the non-functional UX review's
  /// sample data. Never synced.
  final KnowledgeCloudService fallback;

  /// How often the changes feed is read while connected.
  final Duration pollInterval;
  final DateTime Function() _now;
  final Random _random;

  LocalStore? _store;
  String? _account;
  late HlcClock _clock;
  late String _replica;
  final List<SyncRecord> _records = [];
  FoldedState _state = fold(const []);

  DriveClient? _drive;
  String? _rootId;
  Timer? _poll;
  Future<void>? _running;
  bool _again = false;

  final _remote = StreamController<void>.broadcast();
  final _status = ValueNotifier(const SyncStatus());

  @override
  Stream<void> get remoteChanges => _remote.stream;

  @override
  ValueListenable<SyncStatus> get syncStatus => _status;

  /// Whether an account's local copy is open.
  bool get isOpen => _store != null;

  /// This replica's id, once open.
  String get replica => _replica;

  // ── Lifecycle ────────────────────────────────────────────────────────────

  /// Opens the local copy of [accountId] (each account has its own, so
  /// switching accounts never mixes data), or closes it when null.
  Future<void> openFor(String? accountId) async {
    if (accountId == _account && (accountId == null) == (_store == null)) return;
    await close();
    if (accountId == null) return;
    final store = await openStore('account-$accountId');
    var replica = await store.meta<String>('replica');
    if (replica == null) {
      replica = newReplicaId(_random);
      await store.setMeta('replica', replica);
    }
    _replica = replica;
    _clock = HlcClock(replica, now: _now);
    _records
      ..clear()
      ..addAll(await store.records());
    for (final r in _records) {
      if (Hlc.tryParse(r.recordId) case final hlc?) _clock.observe(hlc);
    }
    _store = store;
    _account = accountId;
    _state = fold(_records);
    await _eraseDeleted(); // In case the app stopped before it could.
    _status.value = SyncStatus(pending: await store.pendingCount());
  }

  /// Closes the local copy and erases it from the device (signing out with
  /// **Erase this device's copy when signing out**, D74). Changes still in
  /// the outbox are lost; it can be rebuilt from Drive by signing in again.
  Future<void> wipe() async {
    final account = _account;
    await close();
    if (account != null) await deleteStore('account-$account');
  }

  /// Closes the local copy (signing out). It stays on the device.
  Future<void> close() async {
    disconnect();
    await _running;
    await _store?.close();
    _store = null;
    _account = null;
    _records.clear();
    _state = fold(const []);
    _status.value = const SyncStatus();
  }

  /// Starts syncing with the `Alembra` folder [rootId]: now, then every
  /// [pollInterval].
  void connect(DriveClient drive, String rootId) {
    if (_store == null) return;
    _drive = drive;
    _rootId = rootId;
    _status.value = _status.value.copyWith(connected: true);
    _poll?.cancel();
    _poll = Timer.periodic(pollInterval, (_) => unawaited(sync()));
    unawaited(sync());
  }

  void disconnect() {
    _poll?.cancel();
    _poll = null;
    _drive = null;
    _rootId = null;
    if (_store != null) _status.value = _status.value.copyWith(connected: false);
  }

  /// Waits under Offline Lock: no Drive call is made until it is lifted.
  set paused(bool value) {
    if (value == _status.value.paused) return;
    _status.value = _status.value.copyWith(paused: value);
    if (!value) unawaited(sync());
  }

  /// Reads the changes feed, then uploads the outbox: reading first, a
  /// change to a consultation deleted on another device is dropped rather
  /// than sent into a new folder (D72). Called on a timer,
  /// after every change, on focus and when Offline Lock is lifted. Calls
  /// made while one runs make it run once more.
  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _syncLoop().whenComplete(() => _running = null);
  }

  Future<void> _syncLoop() async {
    do {
      _again = false;
      final drive = _drive, root = _rootId, store = _store;
      if (drive == null || root == null || store == null || _status.value.paused) return;
      _status.value = _status.value.copyWith(syncing: true);
      try {
        await _pull(drive, store);
        await _push(drive, root, store);
        await _eraseFiles(drive, store);
        _status.value = _status.value.copyWith(
          syncing: false,
          lastSynced: _now(),
          error: () => null,
          firstSync: () => null,
          pending: await store.pendingCount(),
        );
      } on DriveException catch (e) {
        _status.value = _status.value.copyWith(syncing: false, error: () => e.message, firstSync: () => null);
        return;
      }
    } while (_again);
  }

  // ── Writing ──────────────────────────────────────────────────────────────

  static const _bodyKey = 'kind';
  static const _recordKind = 'record';

  Future<void> _push(DriveClient drive, String root, LocalStore store) async {
    var entries = await store.outbox();
    final missing = entries.where((e) => e.fileId == null).toList();
    if (missing.isNotEmpty) {
      final ids = await drive.generateIds(min(missing.length, 1000));
      for (var i = 0; i < ids.length; i++) {
        await store.reserve(missing[i].key, ids[i]);
      }
      entries = await store.outbox();
    }
    for (final e in entries) {
      final fileId = e.fileId;
      if (fileId == null) break; // More than 1000 waiting: the rest go next time.
      final record = await store.record(e.recordId);
      if (record != null && !_orphaned(record)) {
        try {
          await _upload(drive, root, store, record, fileId);
        } on DriveFailure catch (f) {
          final cid = record.consultationId;
          if (f.status != 404 || cid == null) rethrow;
          // Its folder is gone: deleted on another device. Learn of the
          // tombstone, then send it into a new folder only if it is not deleted.
          await store.setMeta('folder:consultation:$cid', null);
          await _pull(drive, store);
          if (!_orphaned(record)) await _upload(drive, root, store, record, fileId);
        }
        if (record.kind == RecordKind.consultationDeleted) await _discardFolder(drive, store, record);
      }
      await store.uploaded(e.key, fileId, e.recordId);
      // Erased while it was being sent: its file goes too.
      if (record != null && !await store.hasRecord(e.recordId)) await _doomFiles(store, [fileId]);
      _status.value = _status.value.copyWith(pending: max(0, _status.value.pending - 1));
    }
  }

  /// A change to a consultation deleted since: it is never shown, so it is
  /// not sent.
  bool _orphaned(SyncRecord r) =>
      r.kind != RecordKind.consultationDeleted && r.consultationId != null && _state.deleted.contains(r.consultationId);

  Future<void> _upload(DriveClient drive, String root, LocalStore store, SyncRecord record, String fileId) async {
    try {
      await drive.createJson(
        record.fileName,
        record.toJson(),
        parent: await _folderFor(drive, root, store, record),
        id: fileId,
        appProperties: {
          _bodyKey: _recordKind,
          'recordId': record.recordId,
          'schemaVersion': '${record.schemaVersion}',
          'consultationId': ?record.consultationId,
        },
      );
    } on DriveFailure catch (f) {
      // Sent again after a timeout: Drive already has it.
      if (!f.alreadyExists) rethrow;
    }
  }

  /// The folder a record goes in: `consultations/<id>/`, or `tombstones/`.
  Future<String> _folderFor(DriveClient drive, String root, LocalStore store, SyncRecord r) async {
    if (r.kind == RecordKind.consultationDeleted) return _folder(drive, store, 'tombstones', 'tombstones', root);
    final cid = r.consultationId;
    if (cid == null) return _folder(drive, store, 'config', 'config', root);
    final parent = await _folder(drive, store, 'consultations', 'consultations', root);
    return _folder(drive, store, 'consultation:$cid', cid, parent);
  }

  /// Notes Drive files to delete at the next sync. The note outlasts a
  /// restart; the files stay known, so they are not downloaded again.
  Future<void> _doomFiles(LocalStore store, List<String> fileIds) async {
    if (fileIds.isEmpty) return;
    final waiting = [...?(await store.meta<List<Object?>>('eraseFiles'))?.cast<String>()];
    await store.setMeta('eraseFiles', {...waiting, ...fileIds}.toList());
  }

  /// Deletes for good the Drive files of erased records (D97). One already
  /// gone, deleted by another device or by the user, is skipped.
  Future<void> _eraseFiles(DriveClient drive, LocalStore store) async {
    final waiting = (await store.meta<List<Object?>>('eraseFiles'))?.cast<String>() ?? const <String>[];
    if (waiting.isEmpty) return;
    for (final id in waiting) {
      try {
        await drive.delete(id);
      } on DriveFailure {
        // Already gone.
      }
    }
    final left = [...?(await store.meta<List<Object?>>('eraseFiles'))?.cast<String>()]..removeWhere(waiting.contains);
    await store.setMeta('eraseFiles', left.isEmpty ? null : left);
  }

  /// Once its tombstone is in Drive, a deleted consultation's folder goes to
  /// Drive's Trash, where it can be recovered for 30 days, or is deleted for
  /// good when the tombstone says to skip the Trash (D72). Two devices may
  /// each have made one; every one goes. The tombstone stays, so other
  /// devices drop the consultation too.
  Future<void> _discardFolder(DriveClient drive, LocalStore store, SyncRecord tombstone) async {
    final cid = tombstone.consultationId;
    if (cid == null) return;
    final key = 'consultation:$cid';
    final skipTrash = tombstone.body['skipTrash'] == true;
    for (final folder in await drive.list("appProperties has { key='folder' and value='$key' }")) {
      try {
        await (skipTrash ? drive.delete(folder.id) : drive.trash(folder.id));
      } on DriveFailure {
        // Already gone: another device or the user removed it.
      }
    }
    await store.setMeta('folder:$key', null);
  }

  /// A folder found by its `folder` tag, or created. Two devices creating
  /// one at once make two; records are found by their own tags, so either works.
  Future<String> _folder(DriveClient drive, LocalStore store, String key, String name, String parent) async {
    final cached = await store.meta<String>('folder:$key');
    if (cached != null) return cached;
    final found = await drive.list("appProperties has { key='folder' and value='$key' }");
    final id = found.isNotEmpty
        ? found.first.id
        : (await drive.createFolder(name, parent: parent, appProperties: {'folder': key})).id;
    await store.setMeta('folder:$key', id);
    return id;
  }

  // ── Reading ──────────────────────────────────────────────────────────────

  Future<void> _pull(DriveClient drive, LocalStore store) async {
    var token = await store.meta<String>('pageToken');
    if (token == null) {
      // A new device: save the page token first, so changes made during the
      // first download are caught by the changes feed afterwards.
      final start = await drive.startPageToken();
      final files = [
        ...await drive.list("appProperties has { key='$_bodyKey' and value='$_recordKind' }"),
        ...await drive.list("appProperties has { key='$_bodyKey' and value='bundle' }"),
      ];
      await _download(drive, store, files, firstSync: true);
      await store.setMeta('pageToken', start);
      token = start;
    }
    final (changes, next) = await drive.changes(token);
    await _download(drive, store, [
      for (final c in changes)
        if (!c.removed && c.file != null) c.file!,
    ]);
    await store.setMeta('pageToken', next);
  }

  Future<void> _download(DriveClient drive, LocalStore store, List<DriveFile> files, {bool firstSync = false}) async {
    final wanted = <DriveFile>[];
    for (final f in files) {
      final kind = f.appProperties[_bodyKey];
      if (kind != _recordKind && kind != 'bundle') continue;
      if (await store.knowsFile(f.id)) continue;
      if (f.appProperties['recordId'] case final id? when await store.hasRecord(id)) {
        await store.knowFiles({f.id: id});
        continue;
      }
      wanted.add(f);
    }
    if (wanted.isEmpty) return;
    final added = <SyncRecord>[];
    for (var i = 0; i < wanted.length; i++) {
      if (firstSync) _status.value = _status.value.copyWith(firstSync: () => (i, wanted.length));
      final f = wanted[i];
      final List<SyncRecord> records;
      try {
        final json = await drive.download(f.id);
        records = f.appProperties[_bodyKey] == 'bundle'
            ? [for (final r in json['records'] as List) SyncRecord.fromJson((r as Map).cast<String, Object?>())]
            : [SyncRecord.fromJson(json)];
      } on DriveFailure {
        continue; // Deleted since it was listed: a bundle holds it.
      } on Object catch (e) {
        if (e is DriveException) rethrow;
        // A file the user changed or broke: skipped, and the rest still loads.
        await store.knowFiles({f.id: 'unreadable'});
        continue;
      }
      added.addAll(await store.addRecords(records));
      await store.knowFiles({f.id: f.appProperties['recordId'] ?? 'bundle'});
    }
    if (added.isEmpty) return;
    for (final r in added) {
      if (Hlc.tryParse(r.recordId) case final hlc?) _clock.observe(hlc);
    }
    _records.addAll(added);
    _state = fold(_records);
    await _eraseDeleted();
    _remote.add(null);
  }

  // ── Changes made here ────────────────────────────────────────────────────

  Future<void> _write(String? consultationId, List<(String, Map<String, Object?>)> changes) async {
    final store = _store!;
    final records = [
      for (final (kind, body) in changes)
        SyncRecord(
          recordId: _clock.next().toString(),
          kind: kind,
          consultationId: consultationId,
          replica: _replica,
          device: deviceName,
          at: _now(),
          body: body,
        ),
    ];
    await store.enqueue(records);
    _records.addAll(records);
    _state = fold(_records);
    final erased = await _eraseDeleted();
    _status.value = _status.value.copyWith(pending: max(0, _status.value.pending + records.length - erased));
    unawaited(sync());
  }

  /// Erases from this device everything of a consultation deleted with its
  /// data, here or on another device: its records, including Preference
  /// Pair reviews, and any still waiting to be uploaded. Only its tombstone
  /// is kept, which holds no content, so a record arriving later is dropped
  /// too (D73).
  ///
  /// A deleted turn goes the same way (D97): its prompt, responses,
  /// Distillation, Refinements and pair reviews are erased here, and the
  /// Drive files that held them are deleted at the next sync. Only its
  /// `turn.removed` record is kept, which holds no content. Returns how many
  /// outbox entries went with them.
  Future<int> _eraseDeleted() async {
    final deleted = _state.deleted;
    final removedTurns = {
      for (final r in _records)
        if (r.kind == RecordKind.turnRemoved)
          if (r.body['turnId'] case final String id) id,
    };
    if (deleted.isEmpty && removedTurns.isEmpty) return 0;
    final turnIds = {
      ...removedTurns,
      for (final r in _records)
        if (r.kind == RecordKind.turnAppended && deleted.contains(r.consultationId))
          if ((r.body['turn'] as Map?)?['id'] case final String id) id,
    };
    bool doomed(SyncRecord r) {
      if (r.kind == RecordKind.consultationDeleted || r.kind == RecordKind.turnRemoved) return false;
      if (deleted.contains(r.consultationId)) return true;
      final turnId = switch (r.kind) {
        RecordKind.turnAppended => (r.body['turn'] as Map?)?['id'],
        RecordKind.pairReviewed || RecordKind.pairDeleted => '${r.body['pairId']}'.split('~').first,
        _ => r.body['turnId'],
      };
      return turnId is String && turnIds.contains(turnId);
    }

    final ids = {
      for (final r in _records)
        if (doomed(r)) r.recordId,
    };
    if (ids.isEmpty) return 0;
    final store = _store!;
    final before = await store.pendingCount();
    // A deleted consultation's folder goes as a whole; a deleted turn's
    // records are files of their own, deleted one by one.
    final turnRecords = {
      for (final r in _records)
        if (ids.contains(r.recordId) && !deleted.contains(r.consultationId)) r.recordId,
    };
    if (turnRecords.isNotEmpty) await _doomFiles(store, await store.filesOf(turnRecords));
    await store.erase(ids);
    _records.removeWhere((r) => ids.contains(r.recordId));
    _state = fold(_records);
    for (final cid in deleted) {
      await store.setMeta('folder:consultation:$cid', null);
    }
    return before - await store.pendingCount();
  }

  (String, Map<String, Object?>) _set(String field, Object? value) => (
    RecordKind.consultationSet,
    {'field': field, 'value': value is DateTime ? value.toUtc().toIso8601String() : value},
  );

  Conversation _consultation(String id) => _state.consultations[id] ?? (throw StateError('No consultation $id.'));

  static Conversation _copy(Conversation c) => conversationFromJson(conversationToJson(c));

  // ── KnowledgeCloudService ────────────────────────────────────────────────

  @override
  Future<void> reset() async {
    // Only the sample data resets; the user's own data never does.
    if (isOpen) return;
    if (fallback case final SampleData sample) await sample.reset();
  }

  @override
  Future<KnowledgeCloudInfo> info() async {
    if (!isOpen) return fallback.info();
    final all = _state.consultations.values;
    return KnowledgeCloudInfo(
      kind: KnowledgeCloudKind.onDevice,
      sample: false,
      deviceName: deviceName,
      location: 'Google Drive, in the Alembra folder',
      storageBytes: utf8.encode(jsonEncode([for (final r in _records) r.toJson()])).length,
      consultations: all.length,
      turns: all.fold(0, (n, c) => n + c.turns.length),
      refinements: all.fold(0, (n, c) => n + c.turns.where((t) => t.refinement != null).length),
      pairs: _state.pairs.length,
    );
  }

  @override
  Future<ConsultationPage> listConsultations({
    ConsultationTab tab = ConsultationTab.history,
    String? cursor,
    int limit = 50,
  }) async => isOpen
      ? consultationPage(_state.consultations.values, tab, cursor, limit)
      : fallback.listConsultations(tab: tab, cursor: cursor, limit: limit);

  @override
  Future<Conversation?> loadConsultation(String id) async {
    if (!isOpen) return fallback.loadConsultation(id);
    final c = _state.consultations[id];
    return c == null ? null : _copy(c);
  }

  @override
  Future<void> createConsultation(Conversation c) async {
    if (!isOpen) return fallback.createConsultation(c);
    if (_state.consultations.containsKey(c.id) || _state.deleted.contains(c.id)) return;
    await _write(c.id, [
      (
        RecordKind.consultationCreated,
        {
          'createdAt': c.createdAt.toUtc().toIso8601String(),
          if (c.importedFrom case final from?) 'importedFrom': from.toJson(),
        },
      ),
      if (c.title.isNotEmpty) _set('title', c.title),
      if (c.activeSince != null) _set('activeSince', c.activeSince),
      if (c.pinnedOrder != null) _set('pinnedOrder', c.pinnedOrder),
      if (c.archivedAt != null) _set('archivedAt', c.archivedAt),
      if (c.blindMode) _set('blindMode', true),
      for (final t in c.tags) (RecordKind.consultationTagged, {'tag': t, 'on': true}),
    ]);
  }

  @override
  Future<void> renameConsultation(String id, String title) async {
    if (!isOpen) return fallback.renameConsultation(id, title);
    _consultation(id);
    await _write(id, [_set('title', title)]);
  }

  @override
  Future<void> setActive(String id, bool active) async {
    if (!isOpen) return fallback.setActive(id, active);
    final c = _consultation(id);
    if (c.isArchived) throw StateError('An archived consultation cannot be opened; restore it first.');
    final value = active ? (c.activeSince ?? _now()) : null;
    if (value == c.activeSince) return;
    await _write(id, [_set('activeSince', value)]);
  }

  @override
  Future<void> setPinOrder(String id, double? order) async {
    if (!isOpen) return fallback.setPinOrder(id, order);
    final c = _consultation(id);
    if (order != null && c.isArchived) throw StateError('An archived consultation cannot be pinned; restore it first.');
    if (order == c.pinnedOrder) return;
    await _write(id, [_set('pinnedOrder', order)]);
  }

  @override
  Future<void> setTag(String id, String tag, bool on) async {
    if (!isOpen) return fallback.setTag(id, tag, on);
    if (_consultation(id).tags.contains(tag) == on) return;
    await _write(id, [
      (RecordKind.consultationTagged, {'tag': tag, 'on': on}),
    ]);
  }

  @override
  Future<void> setBlindMode(String id, bool on) async {
    if (!isOpen) return fallback.setBlindMode(id, on);
    if (_consultation(id).blindMode == on) return;
    await _write(id, [_set('blindMode', on)]);
  }

  @override
  Future<void> archive(String id) async {
    if (!isOpen) return fallback.archive(id);
    final c = _consultation(id);
    await _write(id, [
      if (c.archivedAt == null) _set('archivedAt', _now()),
      if (c.activeSince != null) _set('activeSince', null),
      if (c.pinnedOrder != null) _set('pinnedOrder', null),
    ]);
  }

  @override
  Future<void> restore(String id) async {
    if (!isOpen) return fallback.restore(id);
    if (_consultation(id).archivedAt == null) return;
    await _write(id, [_set('archivedAt', null)]);
  }

  @override
  Future<void> remove(String id) async {
    if (!isOpen) return fallback.remove(id);
    final c = _consultation(id);
    await _write(id, [
      if (c.removedAt == null) _set('removedAt', _now()),
      if (c.activeSince != null) _set('activeSince', null),
      if (c.pinnedOrder != null) _set('pinnedOrder', null),
    ]);
  }

  @override
  Future<void> delete(String id, {bool skipTrash = false}) async {
    if (!isOpen) return fallback.delete(id, skipTrash: skipTrash);
    _consultation(id);
    await _write(id, [
      (RecordKind.consultationDeleted, {if (skipTrash) 'skipTrash': true}),
    ]);
  }

  @override
  Future<void> appendTurn(String consultationId, Turn turn) async {
    if (!isOpen) return fallback.appendTurn(consultationId, turn);
    final c = _consultation(consultationId);
    if (c.isArchived) throw StateError('An archived consultation cannot be continued; restore it first.');
    if (c.turns.any((t) => t.id == turn.id)) return;
    await _write(consultationId, [
      (RecordKind.turnAppended, {'turn': turnToJson(turn)}),
    ]);
  }

  @override
  Future<void> removeTurn(String consultationId, String turnId) async {
    if (!isOpen) return fallback.removeTurn(consultationId, turnId);
    await _write(consultationId, [
      (RecordKind.turnRemoved, {'turnId': turnId}),
    ]);
  }

  @override
  Future<void> recordResponse(String consultationId, String turnId, ModelResponse response) async {
    if (!isOpen) return fallback.recordResponse(consultationId, turnId, response);
    await _write(consultationId, [
      (RecordKind.responseRecorded, {'turnId': turnId, 'response': responseToJson(response)}),
    ]);
  }

  @override
  Future<void> recordSummary(String consultationId, Turn turn) async {
    if (!isOpen) return fallback.recordSummary(consultationId, turn);
    await _write(consultationId, [
      (
        RecordKind.summaryRecorded,
        {
          'turnId': turn.id,
          'summary': {
            'text': turn.summary,
            'status': turn.summaryStatus.name,
            'modelId': turn.summaryModelId,
            'templateVersion': turn.summaryTemplateVersion,
            'templateFingerprint': ?turn.summaryTemplateFingerprint,
            'governance': turn.summaryGovernance.name,
            'tokens': ?turn.summaryTokens,
            'promptTokens': ?turn.summaryPromptTokens,
            'contextWindow': ?turn.summaryContextWindow,
            'outOfDate': turn.summaryOutOfDate,
          },
        },
      ),
    ]);
  }

  @override
  Future<void> saveRefinement(String consultationId, String turnId, Refinement refinement) async {
    if (!isOpen) return fallback.saveRefinement(consultationId, turnId, refinement);
    await _write(consultationId, [
      (RecordKind.refinementSaved, {'turnId': turnId, 'refinement': refinementToJson(refinement)}),
    ]);
  }

  @override
  Future<void> deleteRefinement(String consultationId, String turnId) async {
    if (!isOpen) return fallback.deleteRefinement(consultationId, turnId);
    await _write(consultationId, [
      (RecordKind.refinementDeleted, {'turnId': turnId}),
    ]);
  }

  @override
  Future<List<SearchHit>> search(String query, {bool includeArchived = false}) async => isOpen
      ? searchConsultations(_state.consultations.values, query, includeArchived: includeArchived)
      : fallback.search(query, includeArchived: includeArchived);

  @override
  Future<String> exportConsultations({bool includeArchived = true, bool includeSample = false}) async => isOpen
      ? exportConsultationsJsonl(
          _state.consultations.values,
          includeArchived: includeArchived,
          includeSample: includeSample,
        )
      : fallback.exportConsultations(includeArchived: includeArchived, includeSample: includeSample);

  @override
  Future<List<PreferencePair>> listPairs() async {
    if (!isOpen) return fallback.listPairs();
    final pairs = [for (final p in _state.pairs) pairFromJson(pairToJson(p))];
    pairs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return pairs;
  }

  /// The consultation a turn belongs to, for records about its pairs.
  String? _consultationOfTurn(String? turnId) =>
      _state.consultations.values.where((c) => c.turns.any((t) => t.id == turnId)).map((c) => c.id).firstOrNull;

  @override
  Future<void> updatePair(PreferencePair pair) async {
    if (!isOpen) return fallback.updatePair(pair);
    if (!_state.pairs.any((p) => p.id == pair.id)) return;
    await _write(_consultationOfTurn(pair.turnId), [
      (
        RecordKind.pairReviewed,
        {'pairId': pair.id, 'status': pair.status.name, 'tags': pair.tags, 'key': pair.trainingKey},
      ),
    ]);
  }

  @override
  Future<void> deletePair(String id) async {
    if (!isOpen) return fallback.deletePair(id);
    final pair = _state.pairs.where((p) => p.id == id).firstOrNull;
    if (pair == null) return;
    await _write(_consultationOfTurn(pair.turnId), [
      (RecordKind.pairDeleted, {'pairId': id}),
    ]);
  }

  @override
  Future<String> exportPairs({PairStatus? status, bool includeSample = false}) async => isOpen
      ? exportPairsJsonl(await listPairs(), status: status, includeSample: includeSample)
      : fallback.exportPairs(status: status, includeSample: includeSample);
}

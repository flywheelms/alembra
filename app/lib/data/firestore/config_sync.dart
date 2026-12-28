/// Keeps the device's settings and Model Inventory in step with Firestore in
/// the user's own Google Cloud project, so they follow the user to every
/// device (D75, docs/FirestoreSchema.md).
///
/// The device keeps its own copy (the [MockFirestore] the repositories read
/// and write, saved in shared preferences), so settings work offline and
/// under Offline Lock. Each document is compared three ways: this device's
/// copy, the version last synced, and Firestore's. A change made here is
/// sent; a change made elsewhere is applied here; when both changed, the
/// other device's wins, so every device ends up the same.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../firestore_schema.dart';
import '../mock/mock_firestore.dart';
import '../mock/review_store.dart';
import 'firestore_client.dart';

/// Where configuration stands with Firestore.
enum FirestoreState {
  /// No project ID yet: Initial Setup's "Turn on Firestore" step.
  notConfigured,
  connecting,
  ready,

  /// Sign-in must be renewed with the `datastore` scope, from a click.
  accessNeeded,

  /// The project has no database, its API is off, or the user cannot reach it.
  notSetUp,
  offline,
  offlineLock,
  failed,
}

@immutable
class FirestoreStatus {
  const FirestoreStatus(this.state, {this.message, this.lastSynced, this.tokenExpired = false});

  final FirestoreState state;

  /// With [FirestoreState.accessNeeded]: the token ran out or was refused,
  /// so the sign-in needs re-authorizing, rather than a scope missing.
  final bool tokenExpired;
  final String? message;
  final DateTime? lastSynced;
}

/// Settings that belong to one device and never leave it.
const deviceOnlySettings = {'gatewayUrl', 'localModelGatewayUrl', 'zoomLevel', 'wipeLocalCopyOnSignOut'};

/// A Model Inventory entry's fields that belong to one device: whether it is
/// in this device's Model Roster, and active there. Only a model this device
/// can reach can be in it, so another device's roster never replaces it.
const deviceOnlyRosterFields = {RosterFields.inRosterBar, RosterFields.active};

class ConfigSync {
  ConfigSync({
    required this.local,
    required this.store,
    required this.resetLocal,
    this.pollInterval = const Duration(seconds: 30),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// The device's copy, at the stand-in's paths (`users/mock-user/...`).
  final MockFirestore local;

  /// Keeps what was last synced, per account.
  final ReviewStore store;

  /// Puts the device's copy back to a new user's: before syncing an account
  /// for the first time when the copy holds another account's, and when
  /// signing out erases it.
  final void Function() resetLocal;

  final Duration pollInterval;
  final DateTime Function() _now;

  FirestoreClient? _client;
  String? _account;
  Timer? _poll;
  Future<void>? _running;
  bool _again = false;
  bool _applying = false;
  bool _paused = false;

  final _remoteChanges = StreamController<void>.broadcast();
  final status = ValueNotifier(const FirestoreStatus(FirestoreState.notConfigured));

  /// Fires when another device's change was applied here.
  Stream<void> get remoteChanges => _remoteChanges.stream;

  /// Starts syncing [account]'s configuration through [client]: now, after
  /// every change here, and every [pollInterval].
  void connect(FirestoreClient client, String account) {
    disconnect();
    _client = client;
    _account = account;
    local.addListener(_onLocalChange);
    _poll = Timer.periodic(pollInterval, (_) => unawaited(sync()));
    status.value = const FirestoreStatus(FirestoreState.connecting);
    unawaited(sync());
  }

  void disconnect({FirestoreState state = FirestoreState.notConfigured}) {
    _poll?.cancel();
    _poll = null;
    local.removeListener(_onLocalChange);
    _client = null;
    _account = null;
    status.value = FirestoreStatus(state);
  }

  /// Waits under Offline Lock: no Firestore call is made until it is lifted.
  set paused(bool value) {
    if (value == _paused) return;
    _paused = value;
    if (value) {
      status.value = FirestoreStatus(FirestoreState.offlineLock, lastSynced: status.value.lastSynced);
    } else if (_client != null) {
      unawaited(sync());
    }
  }

  /// Signing out with **Erase this device's copy when signing out** (D74):
  /// forgets [account]'s synced versions and puts the device's copy back to
  /// a new user's.
  Future<void> forget(String account) async {
    final all = _synced();
    all.remove(account);
    await store.write(ReviewStoreKeys.firestoreSynced, jsonEncode(all));
    await store.write(ReviewStoreKeys.firestoreOwner, '');
    _apply(_reset);
  }

  /// [resetLocal], keeping this device's own settings: its Gateway URLs,
  /// zoom and Erase this device's copy are not the account's.
  void _reset() {
    final mine = local.get(_localPath(_settings)) ?? const {};
    resetLocal();
    final settings = local.get(_localPath(_settings));
    if (settings == null) return;
    local.set(_localPath(_settings), {
      ...settings,
      for (final key in deviceOnlySettings)
        if (mine.containsKey(key)) key: mine[key],
    });
  }

  void _onLocalChange() {
    if (!_applying) unawaited(sync());
  }

  /// Sends this device's changes and applies others'. Calls made while one
  /// runs make it run once more.
  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      final client = _client, account = _account;
      if (client == null || account == null || _paused) return;
      try {
        await _syncOnce(client, account);
        status.value = FirestoreStatus(FirestoreState.ready, lastSynced: _now());
      } on FirestoreException catch (e) {
        final state = switch (e) {
          FirestoreAccessNeeded() => FirestoreState.accessNeeded,
          FirestoreNotSetUp() => FirestoreState.notSetUp,
          FirestoreUnreachable() => FirestoreState.offline,
          FirestoreFailure() => FirestoreState.failed,
        };
        status.value = FirestoreStatus(
          state,
          message: e.message,
          lastSynced: status.value.lastSynced,
          tokenExpired: e is FirestoreAccessNeeded && e.expired,
        );
        return;
      }
    } while (_again);
  }

  Future<void> _syncOnce(FirestoreClient client, String account) async {
    final remote = await _remoteDocs(client, account);
    if (_account != account) return; // Signed out meanwhile.
    final all = _synced();
    var synced = all[account];
    if (synced == null) {
      // The first sync of this account on this device.
      if (all.isNotEmpty && store.read(ReviewStoreKeys.firestoreOwner) != account) {
        // The copy holds another account's configuration: never send it.
        _apply(_reset);
      }
      if (remote.isEmpty) {
        synced = {};
      } else {
        // Firestore has this account's configuration: it replaces the copy.
        synced = Map.of(remote);
        _apply(() => _replaceLocal(remote));
        _remoteChanges.add(null);
      }
    }
    final mine = _localDocs();
    final next = <String, Map<String, Object?>>{};
    var changedHere = false;
    for (final path in {...mine.keys, ...remote.keys, ...synced.keys}) {
      final l = mine[path], r = remote[path], s = synced[path];
      if (_same(l, s)) {
        // Unchanged here: take Firestore's.
        if (!_same(r, l)) {
          changedHere = true;
          _apply(
            () => r == null ? local.delete(_localPath(path)) : local.set(_localPath(path), _withDeviceFields(path, r)),
          );
        }
        if (r != null) next[path] = r;
      } else if (_same(r, s)) {
        // Changed here only: send it.
        if (l == null) {
          await client.delete(_remotePath(account, path));
        } else {
          await client.set(_remotePath(account, path), l);
          next[path] = l;
        }
      } else {
        // Changed on both: the other device's change wins.
        changedHere = true;
        _apply(
          () => r == null ? local.delete(_localPath(path)) : local.set(_localPath(path), _withDeviceFields(path, r)),
        );
        if (r != null) next[path] = r;
      }
    }
    all[account] = next;
    await store.write(ReviewStoreKeys.firestoreSynced, jsonEncode(all));
    await store.write(ReviewStoreKeys.firestoreOwner, account);
    if (changedHere) _remoteChanges.add(null);
  }

  // ── Paths: `settings/app` and `roster/<id>`, relative to the user ─────────

  static final _settings = FirestorePaths.settings(mockUid).substring('users/$mockUid/'.length);
  static final _roster = FirestorePaths.roster(mockUid).substring('users/$mockUid/'.length);

  String _localPath(String path) => 'users/$mockUid/$path';
  String _remotePath(String account, String path) => 'users/$account/$path';

  /// This device's synced documents, without its device-only settings.
  Map<String, Map<String, Object?>> _localDocs() => {
    if (local.get(_localPath(_settings)) case final s?) _settings: _withoutDeviceFields(_settings, s),
    for (final (id, doc) in local.list(_localPath(_roster))) '$_roster/$id': _withoutDeviceFields(_roster, doc),
  };

  Future<Map<String, Map<String, Object?>>> _remoteDocs(FirestoreClient client, String account) async => {
    if (await client.get(_remotePath(account, _settings)) case final s?) _settings: _withoutDeviceFields(_settings, s),
    for (final (id, doc) in await client.list(_remotePath(account, _roster)))
      '$_roster/$id': _withoutDeviceFields(_roster, doc),
  };

  void _replaceLocal(Map<String, Map<String, Object?>> remote) {
    for (final (id, _) in local.list(_localPath(_roster))) {
      if (!remote.containsKey('$_roster/$id')) local.delete(_localPath('$_roster/$id'));
    }
    for (final e in remote.entries) {
      local.set(_localPath(e.key), _withDeviceFields(e.key, e.value));
    }
  }

  /// The fields of the document at [path] that stay on this device.
  static Set<String> _deviceFields(String path) => path == _settings
      ? deviceOnlySettings
      : path.startsWith(_roster)
      ? deviceOnlyRosterFields
      : const {};

  static Map<String, Object?> _withoutDeviceFields(String path, Map<String, Object?> doc) {
    final device = _deviceFields(path);
    return {
      for (final e in doc.entries)
        if (!device.contains(e.key)) e.key: e.value,
    };
  }

  /// [doc] from Firestore, with this device's own fields kept. A model new
  /// to this device starts outside its Model Roster.
  Map<String, Object?> _withDeviceFields(String path, Map<String, Object?> doc) {
    final mine = local.get(_localPath(path)) ?? const {};
    final roster = path != _settings;
    return {
      ...doc,
      for (final key in _deviceFields(path))
        if (mine.containsKey(key)) key: mine[key] else if (roster) key: false,
    };
  }

  void _apply(void Function() change) {
    _applying = true;
    try {
      change();
    } finally {
      _applying = false;
    }
  }

  Map<String, Map<String, Map<String, Object?>>> _synced() {
    final raw = store.read(ReviewStoreKeys.firestoreSynced);
    if (raw == null) return {};
    try {
      return {
        for (final a in (jsonDecode(raw) as Map).entries)
          a.key as String: {
            for (final d in (a.value as Map).entries) d.key as String: (d.value as Map).cast<String, Object?>(),
          },
      };
    } catch (_) {
      return {};
    }
  }

  static bool _same(Map<String, Object?>? a, Map<String, Object?>? b) =>
      (a == null && b == null) || (a != null && b != null && _canonical(a) == _canonical(b));

  static String _canonical(Object? v) => jsonEncode(_sorted(v));

  static Object? _sorted(Object? v) => switch (v) {
    Map m => {for (final k in (m.keys.map((k) => '$k').toList()..sort())) k: _sorted(m[k])},
    List l => l.map(_sorted).toList(),
    _ => v,
  };
}

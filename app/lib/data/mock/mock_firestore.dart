/// An in-memory stand-in for Firestore, for the UX review build.
library;

import 'dart:collection';
import 'dart:convert';

import '../../domain/models.dart';
import '../firestore_schema.dart';
import 'mock_data.dart';

/// Documents keyed by path (`collection/doc/collection/doc`). Like Firestore,
/// it stores only JSON-like data: every read and write is a deep copy through
/// JSON, so a value Firestore could not store fails here too.
class MockFirestore {
  MockFirestore([Map<String, Map<String, Object?>> seed = const {}]) {
    seed.forEach(set);
  }

  final _docs = SplayTreeMap<String, Map<String, Object?>>();

  /// Called after every change, so the review build can save it.
  void Function()? onChanged;

  final _listeners = <void Function()>[];

  /// Also called after every change: the sync with the user's Firestore (D75).
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    onChanged?.call();
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  /// Every document, by path.
  Map<String, Map<String, Object?>> get documents => {for (final e in _docs.entries) e.key: _copy(e.value)};

  /// Replaces every document with [docs].
  void replaceAll(Map<String, Map<String, Object?>> docs) {
    _docs.clear();
    docs.forEach((path, data) => _docs[path] = _copy(data));
    _changed();
  }

  /// The document at [path], or null if there is none.
  Map<String, Object?>? get(String path) => _docs.containsKey(path) ? _copy(_docs[path]!) : null;

  /// Creates or replaces the document at [path].
  void set(String path, Map<String, Object?> data) {
    if (path.split('/').length.isOdd) throw ArgumentError.value(path, 'path', 'not a document path');
    _docs[path] = _copy(data);
    _changed();
  }

  /// Deletes the document at [path], if there is one.
  void delete(String path) {
    if (_docs.remove(path) != null) _changed();
  }

  /// The documents directly inside the collection at [path], as (id, data).
  List<(String, Map<String, Object?>)> list(String path) => [
    for (final e in _docs.entries)
      if (e.key.startsWith('$path/') && !e.key.substring(path.length + 1).contains('/'))
        (e.key.substring(path.length + 1), _copy(e.value)),
  ];

  static Map<String, Object?> _copy(Map<String, Object?> data) =>
      (jsonDecode(jsonEncode(data)) as Map).cast<String, Object?>();
}

/// The signed-in user of the UX review build.
const mockUid = 'mock-user';

/// A store holding the sample configuration: the Model Library and default settings.
MockFirestore seededMockFirestore() => MockFirestore(sampleFirestoreDocuments());

/// The sample configuration's documents, by path.
Map<String, Map<String, Object?>> sampleFirestoreDocuments() {
  final roster = mockRoster();
  return {
    // A user who has used Alembra before: Getting started is not shown.
    FirestorePaths.settings(mockUid): appConfigToDoc(AppConfig(gettingStartedDismissed: true)),
    for (final (i, m) in roster.indexed) FirestorePaths.rosterModel(mockUid, m.id): rosterModelToDoc(m, order: i),
  };
}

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

  /// Every document, by path.
  Map<String, Map<String, Object?>> get documents => {for (final e in _docs.entries) e.key: _copy(e.value)};

  /// Replaces every document with [docs].
  void replaceAll(Map<String, Map<String, Object?>> docs) {
    _docs.clear();
    docs.forEach((path, data) => _docs[path] = _copy(data));
    onChanged?.call();
  }

  /// The document at [path], or null if there is none.
  Map<String, Object?>? get(String path) => _docs.containsKey(path) ? _copy(_docs[path]!) : null;

  /// Creates or replaces the document at [path].
  void set(String path, Map<String, Object?> data) {
    if (path.split('/').length.isOdd) throw ArgumentError.value(path, 'path', 'not a document path');
    _docs[path] = _copy(data);
    onChanged?.call();
  }

  /// Deletes the document at [path], if there is one.
  void delete(String path) {
    _docs.remove(path);
    onChanged?.call();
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

/// A store holding the sample configuration: the Model Inventory and default settings.
MockFirestore seededMockFirestore() => MockFirestore(sampleFirestoreDocuments());

/// The sample configuration's documents, by path.
Map<String, Map<String, Object?>> sampleFirestoreDocuments() {
  final roster = mockRoster();
  return {
    FirestorePaths.settings(mockUid): appConfigToDoc(AppConfig()),
    for (final (i, m) in roster.indexed) FirestorePaths.rosterModel(mockUid, m.id): rosterModelToDoc(m, order: i),
  };
}

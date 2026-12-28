/// Where the device keeps the Google Cloud project whose Firestore holds the
/// user's configuration (D75): shared preferences, with the OAuth client ids.
/// A project ID is not a secret; it never goes to Drive or a log.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

abstract interface class FirestoreProjectStore {
  /// The project ID, or empty when none was entered.
  String read();
  Future<void> write(String projectId);
}

class PrefsFirestoreProjectStore implements FirestoreProjectStore {
  PrefsFirestoreProjectStore._(this._prefs);

  static const key = 'alembra.firestore.projectId';

  final SharedPreferencesWithCache _prefs;

  static Future<PrefsFirestoreProjectStore> open() async => PrefsFirestoreProjectStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {key})),
  );

  @override
  String read() => _prefs.getString(key) ?? '';

  @override
  Future<void> write(String projectId) => projectId.isEmpty ? _prefs.remove(key) : _prefs.setString(key, projectId);
}

/// In memory, for tests and the public preview.
class MemoryFirestoreProjectStore implements FirestoreProjectStore {
  MemoryFirestoreProjectStore([this.projectId = '']);

  String projectId;

  @override
  String read() => projectId;

  @override
  Future<void> write(String projectId) async => this.projectId = projectId;
}

/// Why [id] cannot be a Google Cloud project ID; null when it can: 6 to 30
/// lowercase letters, digits and hyphens, starting with a letter.
String? checkProjectId(String id) {
  final trimmed = id.trim();
  if (trimmed.isEmpty) return 'Paste the project ID.';
  if (!RegExp(r'^[a-z][a-z0-9-]{4,28}[a-z0-9]$').hasMatch(trimmed)) {
    return 'A project ID has 6 to 30 lowercase letters, digits and hyphens, such as alembra-12345. '
        'It is shown on the Google Cloud console\'s home page.';
  }
  return null;
}

/// The project ID in the JSON file the console downloads for an OAuth client
/// (**Download JSON**), when the user pastes the whole file; null otherwise.
String? projectIdFromClientJson(String text) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('{')) return null;
  try {
    final json = jsonDecode(trimmed);
    if (json is! Map) return null;
    for (final kind in ['installed', 'web']) {
      if (json[kind] case {'project_id': final String id} when checkProjectId(id) == null) return id;
    }
  } on FormatException {
    return null;
  }
  return null;
}

import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the UX review build's sample state between launches: in the
/// browser's local storage on web, and in an app data file on desktop.
abstract interface class ReviewStore {
  String? read(String key);
  Future<void> write(String key, String value);

  /// Forgets everything, so the next launch starts from the sample data.
  Future<void> clear();
}

/// What the review build keeps.
abstract final class ReviewStoreKeys {
  /// The sample Firestore: settings and the Model Inventory.
  static const firestore = 'alembra.review.firestore';

  /// The sample Local Model Gateway: Ollama's models and version, and each
  /// Doctor check's state.
  static const localModelGateway = 'alembra.review.localModelGateway';

  /// Per Google account, the settings and Model Inventory as last synced
  /// with the user's Firestore, to tell this device's changes from another's (D75).
  static const firestoreSynced = 'alembra.firestore.synced';

  /// The Google account whose configuration the device's copy holds.
  static const firestoreOwner = 'alembra.firestore.owner';

  static const all = {firestore, localModelGateway, firestoreSynced, firestoreOwner};
}

/// The review build's store.
class PrefsReviewStore implements ReviewStore {
  PrefsReviewStore._(this._prefs);

  final SharedPreferencesWithCache _prefs;

  static Future<PrefsReviewStore> open() async => PrefsReviewStore._(
    await SharedPreferencesWithCache.create(
      cacheOptions: const SharedPreferencesWithCacheOptions(allowList: ReviewStoreKeys.all),
    ),
  );

  @override
  String? read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);

  @override
  Future<void> clear() => _prefs.clear();
}

/// Keeps nothing past the process; for tests.
class MemoryReviewStore implements ReviewStore {
  final Map<String, String> values = {};

  @override
  String? read(String key) => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> clear() async => values.clear();
}

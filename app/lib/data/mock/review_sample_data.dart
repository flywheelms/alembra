import 'dart:async';
import 'dart:convert';

import '../repositories.dart';
import 'mock_firestore.dart';
import 'mock_on_device.dart';
import 'review_store.dart';

/// The review build's sample Firestore and Local Model Gateway, saved in a
/// [ReviewStore] after every change and restored at the next launch, as the
/// real Firestore and the real machine would keep them.
class ReviewSampleData implements SampleData {
  ReviewSampleData._(this.store, this.firestore, this.onDevice);

  final ReviewStore store;
  final MockFirestore firestore;
  final MockOnDeviceService onDevice;

  /// Restores what [store] kept, or starts from the sample data, then saves
  /// every change.
  factory ReviewSampleData.open(ReviewStore store, {MockOnDeviceService? onDevice}) {
    final firestore = MockFirestore(_savedFirestore(store) ?? sampleFirestoreDocuments());
    final device = onDevice ?? MockOnDeviceService();
    if (_decode(store.read(ReviewStoreKeys.localModelGateway)) case final saved?) device.restore(saved);
    final data = ReviewSampleData._(store, firestore, device);
    firestore.onChanged = data._saveFirestore;
    device.onChanged = data._saveLocalModelGateway;
    return data;
  }

  void _saveFirestore() => unawaited(store.write(ReviewStoreKeys.firestore, jsonEncode(firestore.documents)));

  void _saveLocalModelGateway() =>
      unawaited(store.write(ReviewStoreKeys.localModelGateway, jsonEncode(onDevice.toJson())));

  @override
  Future<void> reset() async {
    await store.clear();
    firestore.replaceAll(sampleFirestoreDocuments());
    onDevice.resetToSample();
  }

  static Map<String, Map<String, Object?>>? _savedFirestore(ReviewStore store) {
    final saved = _decode(store.read(ReviewStoreKeys.firestore));
    if (saved == null) return null;
    try {
      return {for (final e in saved.entries) e.key: (e.value! as Map).cast<String, Object?>()};
    } catch (_) {
      return null;
    }
  }

  /// A saved JSON object, or null when there is none or it cannot be read.
  static Map<String, Object?>? _decode(String? json) {
    if (json == null) return null;
    try {
      return (jsonDecode(json) as Map).cast<String, Object?>();
    } catch (_) {
      return null;
    }
  }
}

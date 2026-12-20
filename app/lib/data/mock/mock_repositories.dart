/// Mock implementations of the repository interfaces, for the UX review build.
library;

import 'dart:convert';
import 'dart:math';

import '../../domain/models.dart';
import '../firestore_schema.dart';
import '../repositories.dart';
import 'mock_data.dart';
import 'mock_firestore.dart';

/// Simulates token streaming from the Gateway.
class MockGatewayClient implements GatewayClient {
  MockGatewayClient({this.tokenInterval = const Duration(milliseconds: 35), Random? random})
    : _random = random ?? Random(7);

  final Duration tokenInterval;
  final Random _random;

  @override
  Stream<String> streamCompletion(RosterModel model, String prompt) async* {
    final text = mockResponseFor(model, prompt);
    final words = text.split(' ');
    // Simulated time-to-first-token differs per model.
    await Future<void>.delayed(tokenInterval * (2 + _random.nextInt(6)));
    for (var i = 0; i < words.length; i++) {
      yield i == 0 ? words[i] : ' ${words[i]}';
      await Future<void>.delayed(tokenInterval);
    }
  }

  @override
  Stream<String> streamConsultation(String prompt, Map<String, String> responses) async* {
    final words = mockConsultationFor(prompt, responses).split(' ');
    await Future<void>.delayed(tokenInterval * 3);
    for (var i = 0; i < words.length; i++) {
      yield i == 0 ? words[i] : ' ${words[i]}';
      await Future<void>.delayed(tokenInterval ~/ 2);
    }
  }

  @override
  Future<HealthStatus> checkHealth(RosterModel model) async {
    await Future<void>.delayed(tokenInterval * 20);
    return mockHealth[model.id] ?? HealthStatus.healthy;
  }

  @override
  Stream<double> pullLocalModel(String name) async* {
    for (var p = 0; p <= 20; p++) {
      yield p / 20;
      await Future<void>.delayed(tokenInterval * 4);
    }
  }
}

/// The Model Inventory, stored as Firestore documents (one per model).
class MockRosterRepository implements RosterRepository {
  MockRosterRepository({MockFirestore? firestore, this.uid = mockUid}) : firestore = firestore ?? seededMockFirestore();

  final MockFirestore firestore;
  final String uid;

  @override
  Future<List<RosterModel>> loadRoster() async {
    final docs = firestore.list(FirestorePaths.roster(uid))
      ..sort((a, b) => (a.$2[RosterFields.order]! as int).compareTo(b.$2[RosterFields.order]! as int));
    // Health is not stored: it starts unknown, and the app checks it on startup.
    return [for (final (id, doc) in docs) rosterModelFromDoc(id, doc)];
  }

  @override
  Future<void> saveModel(RosterModel model) async {
    final path = FirestorePaths.rosterModel(uid, model.id);
    final order =
        firestore.get(path)?[RosterFields.order] as int? ??
        firestore.list(FirestorePaths.roster(uid)).fold<int>(-1, (n, d) {
              final o = d.$2[RosterFields.order]! as int;
              return o > n ? o : n;
            }) +
            1;
    firestore.set(path, rosterModelToDoc(model, order: order));
  }

  @override
  Future<void> deleteModel(String id) async => firestore.delete(FirestorePaths.rosterModel(uid, id));
}

class MockConsultationRepository implements ConsultationRepository {
  @override
  Future<List<Conversation>> loadConversations() async => mockConversations();

  @override
  Future<void> saveConversation(Conversation conversation) async {}
}

class MockPreferenceRepository implements PreferenceRepository {
  @override
  Future<List<PreferencePair>> loadPairs() async => mockPairs();

  @override
  Future<void> savePairs(List<PreferencePair> pairs) async {}

  @override
  Future<String> exportJsonl(List<PreferencePair> pairs) async =>
      pairs.map((p) => jsonEncode({'prompt': p.prompt, 'chosen': p.winner, 'rejected': p.loser})).join('\n');
}

class MockTrainingService implements TrainingService {
  MockTrainingService({this.stepInterval = const Duration(milliseconds: 120)});

  final Duration stepInterval;

  @override
  Future<List<Checkpoint>> loadCheckpoints() async => mockCheckpoints();

  @override
  Stream<double> train() async* {
    final random = Random(3);
    var loss = 2.4;
    for (var step = 0; step < 60; step++) {
      loss = max(0.35, loss * 0.955 + (random.nextDouble() - 0.5) * 0.06);
      yield loss;
      await Future<void>.delayed(stepInterval);
    }
  }
}

class MockMemoryService implements MemoryService {
  @override
  Future<List<MemorySource>> loadSources() async => mockMemorySources();

  @override
  Future<List<BaseModelRelease>> loadBaseModelFeed() async => mockBaseModelFeed();
}

class MockStewardshipRepository implements StewardshipRepository {
  @override
  Future<List<StewardItem>> loadQueue() async => mockStewardQueue();
}

/// App-wide settings, stored as one Firestore document per user.
class MockConfigRepository implements ConfigRepository {
  MockConfigRepository({MockFirestore? firestore, this.uid = mockUid}) : firestore = firestore ?? seededMockFirestore();

  final MockFirestore firestore;
  final String uid;

  @override
  Future<AppConfig> load() async {
    final doc = firestore.get(FirestorePaths.settings(uid));
    return doc == null ? AppConfig() : appConfigFromDoc(doc);
  }

  @override
  Future<void> save(AppConfig config) async => firestore.set(FirestorePaths.settings(uid), appConfigToDoc(config));
}

/// Mock implementations of the repository interfaces, for the UX review build.
library;

import 'dart:math';

import '../../domain/models.dart';
import '../firestore_schema.dart';
import '../repositories.dart';
import 'mock_data.dart';
import 'mock_firestore.dart';

/// Simulates token streaming from the Gateway.
class MockGatewayClient implements GatewayClient {
  MockGatewayClient({this.tokenInterval = const Duration(milliseconds: 35), Random? random, this.onDeviceFailure})
    : _random = random ?? Random(7);

  final Duration tokenInterval;
  final Random _random;

  /// How On Device models' answers fail, as the Doctor's simulator sets it
  /// (step A11); null when they answer.
  final ResponseFailure? Function()? onDeviceFailure;

  /// Every answer from the mock Gateway is sample text (Consultation K10).
  @override
  bool isSample(RosterModel model) => true;

  /// The messages each model was sent, in order, for tests to check.
  final List<List<ChatMessage>> requests = [];

  /// The Distillation requests, in order, for tests to check.
  final List<DistillationRequest> distillationRequests = [];

  @override
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages) async* {
    requests.add(messages);
    final text = mockResponseFor(model, messages.last.content);
    final words = text.split(' ');
    final failure = model.llmType == LlmType.onDevice ? onDeviceFailure?.call() : null;
    // Simulated time-to-first-token differs per model.
    await Future<void>.delayed(tokenInterval * (2 + _random.nextInt(6)));
    switch (failure) {
      case ResponseFailure.outOfMemory:
        throw CompletionException(
          failure!,
          'model requires more system memory (${(model.vramGb ?? 0) + 6} GiB) than is available',
        );
      case ResponseFailure.timeout:
        await Future<void>.delayed(tokenInterval * 10);
        throw CompletionException(failure!, 'timed out waiting for llama runner to start');
      case ResponseFailure.template:
        // The answer runs on past its end, repeating the template's markers.
        for (var i = 0; i < words.length; i++) {
          yield CompletionText(i == 0 ? words[i] : ' ${words[i]}');
          await Future<void>.delayed(tokenInterval);
        }
        yield const CompletionText(' <|im_end|> <|im_start|>assistant');
        throw CompletionException(failure!, 'the answer did not stop at the end of the reply');
      case ResponseFailure.other:
        throw CompletionException(failure!, 'unexpected error from Ollama');
      case null:
        break;
    }
    for (var i = 0; i < words.length; i++) {
      yield CompletionText(i == 0 ? words[i] : ' ${words[i]}');
      await Future<void>.delayed(tokenInterval);
    }
  }

  @override
  Stream<CompletionEvent> streamDistillation(RosterModel model, DistillationRequest request) async* {
    distillationRequests.add(request);
    final words = mockSummaryFor(request.prompt, request.responses).split(' ');
    await Future<void>.delayed(tokenInterval * 3);
    for (var i = 0; i < words.length; i++) {
      yield CompletionText(i == 0 ? words[i] : ' ${words[i]}');
      await Future<void>.delayed(tokenInterval ~/ 2);
    }
  }

  @override
  Future<HealthStatus> checkHealth(RosterModel model) async {
    await Future<void>.delayed(tokenInterval * 20);
    return mockHealth[model.id] ?? HealthStatus.healthy;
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

/// Sample Google Cloud cost until Personal Knowledge Clouds exist (27.2): the
/// month so far at a steady [monthlyPace], so it rises while the app is open.
class MockCloudCostService implements CloudCostService {
  const MockCloudCostService({this.monthlyPace = 63, this.now = DateTime.now});

  /// The month's cost at its end, in US dollars: PersonalGCP.md's estimate for
  /// about 2 hours a day on one NVIDIA L4.
  final double monthlyPace;
  final DateTime Function() now;

  @override
  Future<CloudCost?> monthToDate() async {
    final t = now();
    final start = DateTime(t.year, t.month);
    final end = DateTime(t.year, t.month + 1);
    final share = t.difference(start).inSeconds / end.difference(start).inSeconds;
    return CloudCost(monthToDate: (monthlyPace * share * 100).roundToDouble() / 100, asOf: t);
  }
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

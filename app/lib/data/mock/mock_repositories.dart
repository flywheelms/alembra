/// Mock implementations of the repository interfaces, for the UX review build.
library;

import 'dart:math';

import '../../domain/models.dart';
import 'package:dio/dio.dart';

import '../firestore_schema.dart';
import '../openrouter_catalog.dart';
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

/// The Model Library, stored as Firestore documents (one per model).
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

/// A few entries of OpenRouter's catalog as of January 2027, for tests and
/// the public preview. It records each query, and applies [category] and
/// [sort] roughly as OpenRouter does.
class MockOpenRouterCatalog implements OpenRouterCatalog {
  MockOpenRouterCatalog({this.fail = false});

  /// Fails, as when OpenRouter cannot be reached.
  final bool fail;

  /// The queries asked, as `category|sort`.
  final queries = <String>[];

  static OpenRouterModel _m(
    String id,
    String name,
    int created, {
    bool openWeight = false,
    double price = 0.000004,
    int context = 1000000,
    List<String> input = const ['text'],
    List<String> output = const ['text'],
    List<String> parameters = const ['temperature', 'max_tokens'],
    List<String> endpoints = const [OpenRouterModel.chatEndpoint],
    String description = '',
  }) => OpenRouterModel(
    id: id,
    name: name,
    created: DateTime.fromMillisecondsSinceEpoch(created * 1000, isUtc: true),
    contextLength: context,
    promptPrice: price,
    completionPrice: price * 5,
    openWeight: openWeight,
    inputModalities: input,
    outputModalities: output,
    supportedParameters: parameters,
    endpoints: endpoints,
    description: description,
  );

  static final sample = [
    _m('~anthropic/claude-opus-latest', 'Anthropic: Claude Opus (latest)', 1797877360),
    _m('anthropic/claude-sonnet-5.6', 'Anthropic: Claude Sonnet 5.6', 1797877358),
    _m('anthropic/claude-opus-5.6', 'Anthropic: Claude Opus 5.6', 1797877359),
    _m('anthropic/claude-opus-5.6:batch', 'Anthropic: Claude Opus 5.6 (batch)', 1797877359),
    _m('google/gemini-helium', 'Google: Gemini Helium', 1797612338),
    _m('google/gemini-nano-banana-3', 'Google: Nano Banana 3', 1796749366, output: const ['image', 'text']),
    _m('openai/gpt-6.3-astra', 'OpenAI: GPT-6.3 Astra', 1796996550),
    _m('meta/muse-ember-1.1', 'Meta: Muse Ember 1.1', 1796741635),
    _m('mistralai/pixtral-large-2502', 'Mistral: Pixtral Large 2502', 1795135865),
    _m(
      'deepseek/deepseek-v4.1-flash-1214',
      'DeepSeek: DeepSeek V4.1 Flash 1214',
      1797250980,
      openWeight: true,
      price: 0.0000002,
      parameters: const ['temperature', 'tools', 'structured_outputs', 'reasoning'],
      description: 'A fast reasoning model for agents and code.',
    ),
    _m(
      'qwen/qwen4-coder',
      'Qwen: Qwen4 Coder',
      1796350868,
      openWeight: true,
      price: 0.0000003,
      context: 262144,
      parameters: const ['temperature', 'tools'],
      description: 'Agentic coding.',
    ),
    _m(
      'qwen/qwen4-coder:free',
      'Qwen: Qwen4 Coder (free)',
      1796350868,
      openWeight: true,
      price: 0,
      context: 262144,
      parameters: const ['temperature', 'tools'],
    ),
    _m(
      'google/gemma-4-27b',
      'Google: Gemma 4 27B',
      1795000000,
      openWeight: true,
      price: 0.0000001,
      context: 131072,
      input: const ['text', 'image'],
    ),
    _m(
      'meta-llama/llama-3.1-8b-instruct',
      'Meta: Llama 3.1 8B Instruct',
      1721692800,
      openWeight: true,
      price: 0.00000002,
      context: 131072,
    ),
    _m(
      'baai/bge-m3',
      'BAAI: bge-m3',
      1790000000,
      openWeight: true,
      price: 0.00000001,
      context: 8192,
      output: const ['embeddings'],
      parameters: const [],
      endpoints: const ['/api/v1/embeddings'],
    ),
  ];

  @override
  Future<List<OpenRouterModel>> models({String? category, String? sort}) async {
    queries.add('${category ?? ''}|${sort ?? ''}');
    if (fail) throw DioException(requestOptions: RequestOptions(path: HttpOpenRouterCatalog.url));
    var list = [...sample];
    if (sort == 'pricing-low-to-high') list.sort((a, b) => (a.promptPrice ?? 0).compareTo(b.promptPrice ?? 0));
    // A shortlist: here, the coding models.
    if (category != null) {
      list = [
        for (final m in list)
          if (m.id.contains('coder') || m.id.startsWith('deepseek')) m,
      ];
    }
    return list;
  }
}

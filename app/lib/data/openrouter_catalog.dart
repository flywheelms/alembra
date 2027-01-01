import 'package:dio/dio.dart';

/// A model in OpenRouter's public catalog (`GET /api/v1/models`): its ID,
/// such as `anthropic/claude-opus-5.6`, and what the catalog says about it.
class OpenRouterModel {
  const OpenRouterModel({
    required this.id,
    required this.name,
    required this.created,
    this.contextLength,
    this.promptPrice,
    this.completionPrice,
    this.openWeight = false,
    this.inputModalities = const ['text'],
    this.outputModalities = const ['text'],
    this.supportedParameters = const [],
    this.endpoints = const ['/api/v1/chat/completions'],
    this.description = '',
  });

  /// The ID, `<provider>/<model>`.
  final String id;

  /// The catalog's name, such as `Anthropic: Claude Opus 5.6`.
  final String name;

  /// When it was added to the catalog.
  final DateTime created;
  final int? contextLength;

  /// US dollars per token, in and out.
  final double? promptPrice;
  final double? completionPrice;

  /// Its weights are published (`is_open_weight`).
  final bool openWeight;

  /// What it reads and what it writes: text, image, audio, file, video;
  /// embeddings, rerank, decisions, speech, transcription.
  final List<String> inputModalities;
  final List<String> outputModalities;

  /// The request parameters it supports, such as `tools` and `reasoning`.
  final List<String> supportedParameters;

  /// The API routes that reach it, such as `/api/v1/chat/completions`.
  final List<String> endpoints;
  final String description;

  /// It answers in text only, not images or audio.
  bool get textOnly => outputModalities.length == 1 && outputModalities.single == 'text';

  /// Alembra can consult it: it answers chat requests with text.
  bool get chat => endpoints.contains(chatEndpoint) && outputModalities.contains('text');

  static const chatEndpoint = '/api/v1/chat/completions';

  /// Its maker, as the catalog's name gives it, such as `DeepSeek`.
  String get maker {
    final i = name.indexOf(': ');
    return i < 0 ? providerSlug : name.substring(0, i);
  }

  /// The tier its ID names, such as `free` for `…:free`, or null.
  String? get variant => isVariant ? id.substring(id.indexOf(':') + 1) : null;

  /// A router alias, such as `~anthropic/claude-opus-latest`, rather than a
  /// model of its own.
  bool get isAlias => id.startsWith('~');

  /// The provider part of the ID, such as `anthropic`.
  String get providerSlug => id.split('/').first;

  /// The name without its provider, such as `Claude Opus 5.6`.
  String get shortName {
    final i = name.indexOf(': ');
    return i < 0 ? name : name.substring(i + 2);
  }

  /// A variant of another model, such as `…:batch` or `…:free`.
  bool get isVariant => id.contains(':');

  static OpenRouterModel fromJson(Map<String, dynamic> j) {
    double? price(String key) => double.tryParse('${(j['pricing'] as Map?)?[key] ?? ''}');
    List<String> strings(Object? v, List<String> or) => v is List ? [for (final e in v) '$e'] : or;
    final arch = j['architecture'] as Map?;
    return OpenRouterModel(
      id: j['id'] as String,
      name: (j['name'] as String?) ?? j['id'] as String,
      created: DateTime.fromMillisecondsSinceEpoch(((j['created'] as num?) ?? 0).toInt() * 1000, isUtc: true),
      contextLength: (j['context_length'] as num?)?.toInt(),
      promptPrice: price('prompt'),
      completionPrice: price('completion'),
      openWeight: j['is_open_weight'] == true,
      inputModalities: strings(arch?['input_modalities'], const ['text']),
      outputModalities: strings(arch?['output_modalities'], const ['text']),
      supportedParameters: strings(j['supported_parameters'], const []),
      endpoints: strings(j['endpoints'], const [chatEndpoint]),
      description: (j['description'] as String?) ?? '',
    );
  }
}

/// Parses the catalog's response, skipping entries it cannot read.
List<OpenRouterModel> parseOpenRouterModels(Object? body) {
  final data = body is Map ? body['data'] : null;
  if (data is! List) throw const FormatException('OpenRouter returned no model list');
  return [
    for (final e in data)
      if (e is Map<String, dynamic> && e['id'] is String) OpenRouterModel.fromJson(e),
  ];
}

/// The chat models of [provider] (an ID prefix, such as `anthropic`) that
/// answer in text, newest first, without variants; open-weight or not.
List<OpenRouterModel> openRouterModelsOf(List<OpenRouterModel> all, String provider, {required bool openWeight}) => [
  for (final m in all)
    if (m.providerSlug == provider && !m.isVariant && m.textOnly && m.openWeight == openWeight) m,
]..sort((a, b) => b.created.compareTo(a.created));

/// OpenRouter's use-case categories. With one, the catalog returns only the
/// top 20 models in it by the past week's token usage.
const openRouterCategories = {
  'programming': 'Programming',
  'roleplay': 'Roleplay',
  'marketing': 'Marketing',
  'marketing/seo': 'Marketing: SEO',
  'technology': 'Technology',
  'science': 'Science',
  'translation': 'Translation',
  'legal': 'Legal',
  'finance': 'Finance',
  'health': 'Health',
  'trivia': 'Trivia',
  'academia': 'Academia',
};

/// The catalog's server-side orders.
const openRouterSorts = {
  'newest': 'Newest',
  'most-popular': 'Most popular',
  'top-weekly': 'Top this week',
  'pricing-low-to-high': 'Price: low to high',
  'pricing-high-to-low': 'Price: high to low',
  'context-high-to-low': 'Context: largest first',
  'throughput-high-to-low': 'Throughput: fastest first',
  'latency-low-to-high': 'Latency: lowest first',
  'intelligence-high-to-low': 'Benchmark: intelligence',
  'coding-high-to-low': 'Benchmark: coding',
  'agentic-high-to-low': 'Benchmark: agentic',
  'coding-agent-high-to-low': 'Benchmark: coding agent',
  'multilingual-high-to-low': 'Benchmark: multilingual',
  'finance-and-accounting-high-to-low': 'Benchmark: finance and accounting',
  'legal-high-to-low': 'Benchmark: legal',
  'healthcare-and-medical-high-to-low': 'Benchmark: healthcare and medical',
  'engineering-high-to-low': 'Benchmark: engineering',
  'economics-high-to-low': 'Benchmark: economics',
  'strategy-and-ops-high-to-low': 'Benchmark: strategy and operations',
  'cyber-high-to-low': 'Benchmark: cybersecurity',
  'decision-high-to-low': 'Benchmark: decisions',
  'openness-high-to-low': 'Openness',
};

/// OpenRouter's public model catalog: no key, no user data sent. Every
/// modality is asked for; [category] and [sort] are applied by OpenRouter.
abstract interface class OpenRouterCatalog {
  Future<List<OpenRouterModel>> models({String? category, String? sort});
}

/// No catalog: every fetch fails, so models are entered by hand.
class UnavailableOpenRouterCatalog implements OpenRouterCatalog {
  const UnavailableOpenRouterCatalog();

  @override
  Future<List<OpenRouterModel>> models({String? category, String? sort}) async =>
      throw StateError('No OpenRouter catalog');
}

/// The catalog from openrouter.ai, fetched once per session for each
/// category and order; a failed fetch is tried again on the next call. OpenRouter allows any origin, so the
/// browser fetches it as the desktop app does.
class HttpOpenRouterCatalog implements OpenRouterCatalog {
  HttpOpenRouterCatalog({Dio? http})
    : _http =
          http ??
          Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20)));

  static const url = 'https://openrouter.ai/api/v1/models';

  final Dio _http;
  final _fetched = <String, Future<List<OpenRouterModel>>>{};

  /// The query for [category] and [sort], every modality included.
  static Map<String, String> query({String? category, String? sort}) => {
    'output_modalities': 'all',
    'category': ?category,
    'sort': ?sort,
  };

  @override
  Future<List<OpenRouterModel>> models({String? category, String? sort}) {
    final q = query(category: category, sort: sort);
    final key = Uri(queryParameters: q).query;
    final pending = _fetched[key];
    if (pending != null) return pending;
    final fetched = _fetched[key] = _fetch(q);
    fetched.catchError((Object _) {
      if (identical(_fetched[key], fetched)) _fetched.remove(key);
      return const <OpenRouterModel>[];
    });
    return fetched;
  }

  Future<List<OpenRouterModel>> _fetch(Map<String, String> q) async =>
      parseOpenRouterModels((await _http.get<Object?>(url, queryParameters: q)).data);
}

/// The filters OpenRouter leaves to the client: what a model reads and
/// writes, the parameters and route it supports, its context, price, maker
/// and tier, and words in its name, ID or description.
class OpenRouterFilter {
  const OpenRouterFilter({
    this.text = '',
    this.openWeight = true,
    this.inputs = const {},
    this.output = 'text',
    this.parameters = const {},
    this.endpoint = OpenRouterModel.chatEndpoint,
    this.minContext,
    this.maxPrice,
    this.maker,
    this.variants = const {},
  });

  final String text;

  /// Open-weight models only, or none of them.
  final bool openWeight;

  /// Modalities it must read besides text, such as `image`.
  final Set<String> inputs;

  /// The modality it must write, or null for any.
  final String? output;

  /// Parameters it must support, such as `tools`.
  final Set<String> parameters;

  /// The route it must be reached by, or null for any.
  final String? endpoint;

  /// The least context, in tokens.
  final int? minContext;

  /// The most it may cost per million input tokens, in US dollars; 0 for
  /// free models only.
  final double? maxPrice;

  /// Its maker, as [OpenRouterModel.maker] gives it.
  final String? maker;

  /// The tiers listed besides the models themselves, such as `free`.
  final Set<String> variants;

  bool matches(OpenRouterModel m) {
    if (m.isAlias || m.openWeight != openWeight) return false;
    if (m.variant case final v? when !variants.contains(v)) return false;
    if (!inputs.every(m.inputModalities.contains)) return false;
    if (output case final o? when !m.outputModalities.contains(o)) return false;
    if (!parameters.every(m.supportedParameters.contains)) return false;
    if (endpoint case final e? when !m.endpoints.contains(e)) return false;
    if (minContext case final c? when (m.contextLength ?? 0) < c) return false;
    if (maxPrice case final p?) {
      final perMillion = (m.promptPrice ?? double.infinity) * 1000000;
      if (p == 0 ? (perMillion != 0 || (m.completionPrice ?? 1) != 0) : perMillion > p) return false;
    }
    if (maker case final k? when m.maker != k) return false;
    final words = text.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final haystack = '${m.name} ${m.id} ${m.description}'.toLowerCase();
    return words.every(haystack.contains);
  }

  OpenRouterFilter copyWith({
    String? text,
    Set<String>? inputs,
    String? Function()? output,
    Set<String>? parameters,
    String? Function()? endpoint,
    int? Function()? minContext,
    double? Function()? maxPrice,
    String? Function()? maker,
    Set<String>? variants,
  }) => OpenRouterFilter(
    text: text ?? this.text,
    openWeight: openWeight,
    inputs: inputs ?? this.inputs,
    output: output == null ? this.output : output(),
    parameters: parameters ?? this.parameters,
    endpoint: endpoint == null ? this.endpoint : endpoint(),
    minContext: minContext == null ? this.minContext : minContext(),
    maxPrice: maxPrice == null ? this.maxPrice : maxPrice(),
    maker: maker == null ? this.maker : maker(),
    variants: variants ?? this.variants,
  );
}

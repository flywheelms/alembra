import 'package:alembra/data/openrouter_catalog.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with [respond]'s result, counting the calls.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final ResponseBody Function() respond;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<List<int>>? requestStream, Future<void>? cancel) async {
    calls++;
    return respond();
  }

  @override
  void close({bool force = false}) {}
}

const _body = '''
{"data": [
  {"id": "anthropic/claude-opus-5.6", "name": "Anthropic: Claude Opus 5.6", "created": 1797877359,
   "context_length": 1000000, "is_open_weight": false,
   "architecture": {"output_modalities": ["text"]}, "pricing": {"prompt": "0.000004", "completion": "0.00002"}},
  {"id": "anthropic/claude-opus-5.6:batch", "name": "Anthropic: Claude Opus 5.6 (batch)", "created": 1797877359},
  {"id": "anthropic/claude-sonnet-5.6", "name": "Anthropic: Claude Sonnet 5.6", "created": 1797877358},
  {"id": "google/gemini-nano-banana-3", "name": "Google: Nano Banana 3", "created": 1796749366,
   "architecture": {"output_modalities": ["image", "text"]}},
  {"id": "google/gemma-4", "name": "Google: Gemma 4", "created": 1796000000, "is_open_weight": true},
  {"name": "no id"}
]}''';

void main() {
  test('parses the catalog and picks a provider\'s frontier text models, newest first', () async {
    final adapter = _Adapter(
      () => ResponseBody.fromString(
        _body,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    final catalog = HttpOpenRouterCatalog(http: Dio()..httpClientAdapter = adapter);
    final all = await catalog.models();
    expect(all, hasLength(5));
    final opus = all.first;
    expect(opus.shortName, 'Claude Opus 5.6');
    expect(opus.providerSlug, 'anthropic');
    expect(opus.contextLength, 1000000);
    expect(opus.promptPrice, 0.000004);
    expect(opus.created, DateTime.fromMillisecondsSinceEpoch(1797877359000, isUtc: true));
    expect(openRouterModelsOf(all, 'anthropic', openWeight: false).map((m) => m.id), [
      'anthropic/claude-opus-5.6',
      'anthropic/claude-sonnet-5.6',
    ]);
    expect(openRouterModelsOf(all, 'google', openWeight: false), isEmpty);
    expect(openRouterModelsOf(all, 'google', openWeight: true).single.id, 'google/gemma-4');
    // Fetched once per session.
    await catalog.models();
    expect(adapter.calls, 1);
  });

  test('a failed fetch is tried again on the next call', () async {
    var up = false;
    final adapter = _Adapter(
      () => up
          ? ResponseBody.fromString(
              _body,
              200,
              headers: {
                Headers.contentTypeHeader: ['application/json'],
              },
            )
          : ResponseBody.fromString('down', 503),
    );
    final catalog = HttpOpenRouterCatalog(http: Dio()..httpClientAdapter = adapter);
    await expectLater(catalog.models(), throwsA(isA<DioException>()));
    up = true;
    expect(await catalog.models(), hasLength(5));
    expect(adapter.calls, 2);
  });

  test('a response without a model list is an error', () {
    expect(() => parseOpenRouterModels({'error': 'x'}), throwsFormatException);
  });

  test('asks for every modality, with the use case and order', () {
    expect(HttpOpenRouterCatalog.query(), {'output_modalities': 'all'});
    expect(HttpOpenRouterCatalog.query(category: 'programming', sort: 'newest'), {
      'output_modalities': 'all',
      'category': 'programming',
      'sort': 'newest',
    });
  });

  group('OpenRouterFilter', () {
    OpenRouterModel m(
      String id, {
      bool openWeight = true,
      double price = 0.000001,
      List<String> input = const ['text'],
      List<String> output = const ['text'],
      List<String> parameters = const [],
      int context = 131072,
    }) => OpenRouterModel(
      id: id,
      name: 'Maker: ${id.split('/').last}',
      created: DateTime.utc(2026),
      contextLength: context,
      promptPrice: price,
      completionPrice: price,
      openWeight: openWeight,
      inputModalities: input,
      outputModalities: output,
      supportedParameters: parameters,
    );

    test('keeps open-weight chat models, without tiers or aliases, by default', () {
      const f = OpenRouterFilter();
      expect(f.matches(m('a/b')), isTrue);
      expect(f.matches(m('a/b', openWeight: false)), isFalse);
      expect(f.matches(m('a/b:free')), isFalse);
      expect(f.matches(m('~a/b-latest')), isFalse);
      expect(f.matches(m('a/b', output: ['embeddings'])), isFalse);
      expect(const OpenRouterFilter(variants: {'free'}).matches(m('a/b:free')), isTrue);
    });

    test('filters by words, modalities, parameters, context, price and maker', () {
      expect(const OpenRouterFilter(text: 'MAKER b').matches(m('a/b')), isTrue);
      expect(const OpenRouterFilter(text: 'zzz').matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(inputs: {'image'}).matches(m('a/b', input: ['text', 'image'])), isTrue);
      expect(const OpenRouterFilter(inputs: {'image'}).matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(parameters: {'tools'}).matches(m('a/b', parameters: ['tools'])), isTrue);
      expect(const OpenRouterFilter(parameters: {'tools'}).matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(minContext: 262144).matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(maxPrice: 2).matches(m('a/b')), isTrue);
      expect(const OpenRouterFilter(maxPrice: 0.5).matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(maxPrice: 0).matches(m('a/b', price: 0)), isTrue);
      expect(const OpenRouterFilter(maxPrice: 0).matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(maker: 'Maker').matches(m('a/b')), isTrue);
      expect(const OpenRouterFilter(maker: 'Other').matches(m('a/b')), isFalse);
      expect(const OpenRouterFilter(output: null, endpoint: null).matches(m('a/b', output: ['embeddings'])), isTrue);
    });
  });
}

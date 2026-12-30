// Real On Device answers (Consultation C2): the Local Model Gateway's chat
// route over HTTP, against a fake dio adapter, and the routing of each model
// category.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/local_model_gateway/http_gateway_client.dart';
import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays the chat route's answer, and records the request.
class ChatAdapter implements HttpClientAdapter {
  ChatAdapter(this.answer);

  /// The response body, as chunks; null refuses the connection.
  Stream<String> Function()? answer;
  RequestOptions? request;
  Map<String, dynamic>? body;
  var cancelled = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    if (requestStream != null) {
      body = jsonDecode(utf8.decode(await requestStream.expand((c) => c).toList())) as Map<String, dynamic>;
    }
    unawaited(cancelFuture?.then((_) => cancelled = true));
    final play = answer;
    if (play == null) throw DioException.connectionError(requestOptions: options, reason: 'Connection refused');
    return ResponseBody(
      play().map((c) => Uint8List.fromList(utf8.encode(c))),
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String sse(String event, Object data) => 'event: $event\ndata: ${jsonEncode(data)}\n\n';

const usage = {
  'doneReason': 'stop',
  'promptTokens': 42,
  'tokens': 6,
  'loadMs': 8185,
  'promptMs': 41,
  'evalMs': 60,
  'totalMs': 9000,
  'tokensPerSecond': 100.0,
};

RosterModel onDevice({String? providerModelId = 'hf.co/unsloth/phi-4-GGUF:Q4_K_M', String systemPrompt = ''}) =>
    RosterModel(
      id: 'phi',
      name: 'Phi 4',
      provider: 'Ollama',
      llmType: LlmType.onDevice,
      providerModelId: providerModelId,
      systemPrompt: systemPrompt,
      temperature: 0.2,
      contextWindow: 16384,
      keepAlive: '30m',
    );

RosterModel frontier() =>
    RosterModel(id: 'claude', name: 'Claude', provider: 'Anthropic via LiteLLM', llmType: LlmType.frontierSaas);

const conversation = [
  ChatMessage(ChatRole.user, 'Capital of France?'),
  ChatMessage(ChatRole.assistant, 'Paris.'),
  ChatMessage(ChatRole.user, 'And of Italy?'),
];

/// The text of a Distillation stream.
Future<String> _text(Stream<CompletionEvent> events) async => [
  await for (final e in events)
    if (e is CompletionText) e.text,
].join();

void main() {
  late ChatAdapter adapter;
  late HttpGatewayClient client;

  setUp(() {
    adapter = ChatAdapter(
      () => Stream.fromIterable([
        sse('token', {'text': 'Rome'}),
        sse('usage', usage),
      ]),
    );
    client = HttpGatewayClient(
      localModelGateway: HttpOnDeviceService(
        baseUrl: 'http://127.0.0.1:4001/',
        adapter: adapter,
        localNetworkDenied: () async => false,
      ),
      fallback: MockGatewayClient(tokenInterval: Duration.zero),
    );
  });

  test("an On Device model's answer streams from the Local Model Gateway, then its usage", () async {
    final events = await client.streamCompletion(onDevice(systemPrompt: 'Be brief.'), conversation).toList();
    expect(events.first, const CompletionText('Rome'));
    final u = events.last as CompletionUsage;
    expect((u.promptTokens, u.tokens, u.tokensPerSecond, u.duration), (42, 6, 100.0, const Duration(seconds: 9)));

    // The Ollama name keeps its slashes as path segments.
    expect(adapter.request!.uri.path, '/api/v1/device/models/hf.co/unsloth/phi-4-GGUF%3AQ4_K_M/chat');
    expect(adapter.request!.method, 'POST');
    expect(adapter.body, {
      'messages': [
        {'role': 'user', 'content': 'Capital of France?'},
        {'role': 'assistant', 'content': 'Paris.'},
        {'role': 'user', 'content': 'And of Italy?'},
      ],
      'systemPrompt': 'Be brief.\n\n$markdownInstruction',
      'temperature': 0.2,
      'contextWindow': 16384,
      'keepAlive': '30m',
    });
  });

  DistillationRequest request(DistillationContent content) => DistillationRequest.assemble(
    content,
    turnDate: DateTime(2026, 12, 26),
    prompt: 'Capital?',
    responses: {'A': 'Rome', 'B': 'Roma'},
    order: ['A', 'B'],
  );

  test(
    'an On Device Distillation Model distills through the Local Model Gateway, with the configuration (D67)',
    () async {
      final content = DistillationContent(temperature: 0.1, topP: 0.8, maxOutputTokens: 4096);
      final r = request(content);
      final text = await _text(client.streamDistillation(onDevice(systemPrompt: 'Be brief.'), r));
      expect(text, 'Rome');
      expect(adapter.request!.uri.path, '/api/v1/device/models/hf.co/unsloth/phi-4-GGUF%3AQ4_K_M/chat');
      expect(adapter.body, {
        'messages': [
          {'role': 'user', 'content': r.userMessage},
        ],
        // The configuration replaces the model's own system prompt and sampling.
        'systemPrompt': content.systemMessage(),
        'temperature': 0.1,
        'topP': 0.8,
        'maxTokens': 4096,
        'contextWindow': 16384,
        'keepAlive': '30m',
      });
      // The responses are blind and isolated as untrusted input (C7).
      expect(r.userMessage, contains('<untrusted_response id="Response A"'));
      expect(r.userMessage, isNot(contains('phi-4')));
    },
  );

  test('a Distillation Model that can see gets the turn\'s images with the request (D93)', () async {
    final r = DistillationRequest.assemble(
      DistillationContent(),
      turnDate: DateTime(2026, 12, 29),
      prompt: '<image name="dot.png"/>\n\nWhat is this?',
      responses: {'A': 'A dot'},
      images: ['iVBORw0KGgo='],
    );
    await _text(client.streamDistillation(onDevice(), r));
    expect((adapter.body!['messages'] as List).single, {
      'role': 'user',
      'content': r.userMessage,
      'images': ['iVBORw0KGgo='],
    });
    expect(r.estimatedInputTokens, greaterThan(DistillationRequest.imageTokens));
  });

  test('any other Distillation Model distills in the sample Gateway', () async {
    final text = await _text(client.streamDistillation(frontier(), request(DistillationContent())));
    expect(text, contains('Response A'));
    expect(adapter.request, isNull);
  });

  test('a Roster model is always asked for Markdown, even with no system prompt of its own (D103)', () async {
    await client.streamCompletion(onDevice(), conversation).toList();
    expect(adapter.body!['systemPrompt'], markdownInstruction);
  });

  for (final (name, failure) in [
    ('outOfMemory', ResponseFailure.outOfMemory),
    ('timeout', ResponseFailure.timeout),
    ('template', ResponseFailure.template),
    ('other', ResponseFailure.other),
    ('something new', ResponseFailure.other),
  ]) {
    test('an error event "$name" fails the answer with $failure, after the text before it', () async {
      adapter.answer = () => Stream.fromIterable([
        sse('token', {'text': 'Ro'}),
        sse('error', {'failure': name, 'message': 'Ollama said no'}),
      ]);
      final texts = <String>[];
      Object? error;
      try {
        await for (final e in client.streamCompletion(onDevice(), conversation)) {
          texts.add((e as CompletionText).text);
        }
      } catch (e) {
        error = e;
      }
      expect(texts, ['Ro']);
      expect(error, isA<CompletionException>().having((e) => e.failure, 'failure', failure));
      expect('$error', 'Ollama said no');
    });
  }

  test('thinking is dropped for now', () async {
    adapter.answer = () => Stream.fromIterable([
      sse('thinking', {'text': 'Hmm.'}),
      sse('token', {'text': 'Rome'}),
      sse('usage', usage),
    ]);
    final events = await client.streamCompletion(onDevice(), conversation).toList();
    expect(events.whereType<CompletionText>().map((e) => e.text), ['Rome']);
  });

  test('a stream that ends without usage or an error was cut off', () async {
    adapter.answer = () => Stream.fromIterable([
      sse('token', {'text': 'Ro'}),
    ]);
    expect(
      client.streamCompletion(onDevice(), conversation).toList(),
      throwsA(isA<CompletionException>().having((e) => e.message, 'message', contains('cut off'))),
    );
  });

  test('an unreachable Local Model Gateway fails the answer', () async {
    adapter.answer = null;
    expect(
      client.streamCompletion(onDevice(), conversation).toList(),
      throwsA(
        isA<CompletionException>()
            .having((e) => e.failure, 'failure', ResponseFailure.other)
            .having((e) => e.message, 'message', contains('not reachable')),
      ),
    );
  });

  test('cancelling the subscription closes the connection, which stops the model', () async {
    final body = StreamController<String>();
    adapter.answer = () => body.stream;
    final first = Completer<void>();
    final sub = client.streamCompletion(onDevice(), conversation).listen((_) => first.complete());
    body.add(sse('token', {'text': 'Ro'}));
    await first.future;
    await sub.cancel();
    await pumpEventQueue();
    expect(adapter.cancelled, isTrue);
    await body.close();
  });

  group('Routing', () {
    test('On Device models are real; other categories, and models without an Ollama name, are sample', () {
      expect(client.isSample(onDevice()), isFalse);
      expect(client.isSample(frontier()), isTrue);
      expect(client.isSample(onDevice(providerModelId: null)), isTrue);
    });

    test('other categories answer from the sample Gateway, without calling the Local Model Gateway', () async {
      final events = await client.streamCompletion(frontier(), conversation).toList();
      expect(events, isNotEmpty);
      expect(events.every((e) => e is CompletionText), isTrue);
      expect(adapter.request, isNull);
    });
  });
}

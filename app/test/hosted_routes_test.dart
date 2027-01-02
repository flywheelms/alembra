// Hosted models reached per model (D124): a frontier model directly with its
// provider's key, everything else through OpenRouter.

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:alembra/data/local_model_gateway/http_gateway_client.dart';
import 'package:alembra/data/local_model_gateway/http_on_device_service.dart';
import 'package:alembra/data/mock/mock_repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/settings_dialog.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, openView, pumpApp;

/// Answers each Local Model Gateway route from [routes], by path, and records
/// the requests.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.routes);

  final Map<String, String Function(RequestOptions)> routes;
  final requests = <RequestOptions>[];
  final bodies = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    requests.add(o);
    if (body != null) {
      bodies.add(jsonDecode(utf8.decode(await body.expand((c) => c).toList())) as Map<String, dynamic>);
    }
    final answer = routes[o.uri.path]!(o);
    final sse = o.uri.path.endsWith('/chat');
    return ResponseBody.fromString(
      answer,
      200,
      headers: {
        Headers.contentTypeHeader: [sse ? 'text/event-stream' : 'application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _sse(String event, Object data) => 'event: $event\ndata: ${jsonEncode(data)}\n\n';

RosterModel _claude() => RosterModel(
  id: 'm1',
  name: 'Claude Opus 5.6',
  provider: 'Anthropic',
  llmType: LlmType.frontierSaas,
  providerModelId: 'anthropic/claude-opus-5.6',
  temperature: 0.3,
);

void main() {
  group('over HTTP', () {
    late _Adapter adapter;
    late HttpOnDeviceService service;

    setUp(() {
      adapter = _Adapter({
        '/api/v1/device/providers': (_) => jsonEncode({
          'providers': [
            {'id': 'openrouter', 'label': 'OpenRouter', 'keyUrl': 'https://openrouter.ai/settings/keys'},
            {'id': 'anthropic', 'label': 'Anthropic', 'keyUrl': 'k', 'status': 'set', 'checkedAt': 1798800000.5},
          ],
        }),
        '/api/v1/device/providers/anthropic/key': (_) => jsonEncode({'accepted': true}),
        '/api/v1/device/providers/openrouter/connect': (o) => o.method == 'POST'
            ? jsonEncode({'url': 'https://openrouter.ai/auth?state=s1', 'state': 's1'})
            : jsonEncode({'status': o.uri.queryParameters['state'] == 's1' ? 'connected' : 'unknown', 'message': null}),
        '/api/v1/device/hosted/route': (o) => jsonEncode(
          o.uri.queryParameters['model'] == 'anthropic/claude-opus-5.6'
              ? {'route': 'direct', 'provider': 'anthropic', 'model': 'claude-opus-5-6'}
              : {'route': 'none', 'provider': null, 'model': null, 'reason': 'Connect OpenRouter to reach this model.'},
        ),
        '/api/v1/device/hosted/chat': (_) =>
            _sse('route', {'route': 'direct', 'provider': 'anthropic', 'model': 'claude-opus-5-6'}) +
            _sse('token', {'text': 'Paris'}) +
            _sse('usage', {'promptTokens': 9, 'tokens': 1, 'totalMs': 800, 'cost': 0.00012}),
      });
      service = HttpOnDeviceService(
        baseUrl: 'http://127.0.0.1:4001/',
        adapter: adapter,
        localNetworkDenied: () async => false,
      );
    });

    test('reads key statuses, never a key, and sends a key to be checked', () async {
      final keys = await service.providerKeys();
      expect(keys.map((k) => (k.id, k.isSet)), [('openrouter', false), ('anthropic', true)]);
      expect(keys.last.checkedAt, DateTime.fromMillisecondsSinceEpoch(1798800000500));
      expect(await service.setProviderKey('anthropic', 'sk-ant-x'), isTrue);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.bodies.last, {'key': 'sk-ant-x'});
    });

    test('connecting OpenRouter returns where to approve it, then how it is going', () async {
      final connection = await service.connectOpenRouter();
      expect(connection, (url: 'https://openrouter.ai/auth?state=s1', state: 's1'));
      expect(adapter.requests.last.method, 'POST');
      final progress = await service.openRouterConnectProgress('s1');
      expect(adapter.requests.last.uri.queryParameters, {'state': 's1'});
      expect(progress.connected, isTrue);
      expect((await service.openRouterConnectProgress('other')).status, 'unknown');
    });

    test("a hosted model's answer streams through the Local Model Gateway, and its route gives its health", () async {
      final client = HttpGatewayClient(localModelGateway: service, fallback: MockGatewayClient());
      final model = _claude()..systemPrompt = 'Be brief.';
      expect(client.isSample(model), isFalse);
      final events = await client.streamCompletion(model, const [
        ChatMessage(ChatRole.user, 'Capital of France?'),
      ]).toList();
      expect(events.first, const CompletionText('Paris'));
      expect((events.last as CompletionUsage).promptTokens, 9);
      expect((events.last as CompletionUsage).cost, 0.00012);
      expect(adapter.requests.last.uri.path, '/api/v1/device/hosted/chat');
      expect(adapter.bodies.last['model'], 'anthropic/claude-opus-5.6');
      expect(adapter.bodies.last['temperature'], 0.3);
      expect(adapter.bodies.last['messages'], [
        {'role': 'user', 'content': 'Capital of France?'},
      ]);

      expect(await client.checkHealth(model), HealthStatus.healthy);
      final unreachable = RosterModel(
        id: 'm2',
        name: 'Qwen',
        provider: 'Qwen',
        llmType: LlmType.frontierSaas,
        providerModelId: 'qwen/qwen4-coder',
      );
      expect(await client.checkHealth(unreachable), HealthStatus.unreachable);
      // A sample model without an OpenRouter ID still answers from the sample Gateway.
      final sample = RosterModel(id: 'claude', name: 'Claude', provider: 'Anthropic', llmType: LlmType.frontierSaas);
      expect(client.isSample(sample), isTrue);
    });
  });

  group('in the app', () {
    Future<void> openAdd(WidgetTester tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      await openView(tester, 'Model Library');
      await tester.tap(find.byKey(const ValueKey('manage-frontierSaas')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-frontier')));
      await tester.pumpAndSettle();
    }

    String routeText(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('frontier-route'))).data!;

    testWidgets('the dialog says how the chosen model is reached as keys are added', (tester) async {
      await openAdd(tester);
      final state = appStateOf(tester);
      expect(routeText(tester), 'Add your Anthropic key to use your Anthropic credits, or connect OpenRouter.');

      unawaited(state.setProviderKey('openrouter', 'sk-or-good-key'));
      await tester.pumpAndSettle();
      unawaited(state.hostedRouteFor('anthropic/claude-opus-5.6'));
      await tester.pumpAndSettle();
      expect(routeText(tester), startsWith('Through OpenRouter. Add your Anthropic key to reach it directly'));
      expect(find.byKey(const Key('frontier-get-key')), findsOneWidget);

      unawaited(state.setProviderKey('anthropic', 'sk-ant-good-key'));
      await tester.pumpAndSettle();
      unawaited(state.hostedRouteFor('anthropic/claude-opus-5.6'));
      await tester.pumpAndSettle();
      expect(routeText(tester), 'Directly, with your Anthropic key, so your Anthropic credits pay for its answers.');
      expect(find.byKey(const Key('frontier-get-key')), findsNothing);

      // Meta's models have no direct route.
      await tester.tap(find.byKey(const ValueKey('frontier-preset-Muse')));
      await tester.pumpAndSettle();
      expect(routeText(tester), 'Through OpenRouter, with your OpenRouter key.');

      // Added, its details say how it is reached.
      await tester.tap(find.byKey(const ValueKey('frontier-preset-Claude')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-frontier-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Maker'), findsOneWidget);
      expect(find.text('Directly, with your Anthropic key'), findsOneWidget);
      expect(state.roster.last.provider, 'Anthropic');
    });

    testWidgets('Settings checks, keeps and removes hosted model keys', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      unawaited(showSettingsDialog(tester.element(find.byType(Scaffold).first)));
      await tester.pumpAndSettle();
      final scrollable = find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('provider-key-row-mistral')),
        200,
        scrollable: scrollable,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('provider-key-row-anthropic')),
        -200,
        scrollable: scrollable,
      );
      String status(String id) => tester.widget<Text>(find.byKey(ValueKey('provider-key-status-$id'))).data!;
      expect(status('anthropic'), 'Not set');

      await tester.enterText(find.byKey(const ValueKey('provider-key-anthropic')), 'sk-ant-good-key');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('provider-key-save-anthropic')));
      await tester.pumpAndSettle();
      expect(status('anthropic'), 'Set');
      expect(state.providerKey('anthropic')!.isSet, isTrue);
      expect(find.textContaining('Accepted by Anthropic'), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const ValueKey('provider-key-anthropic'))).controller!.text, isEmpty);

      // A refused key does not replace it.
      await tester.enterText(find.byKey(const ValueKey('provider-key-anthropic')), 'sk-ant-bad-key');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('provider-key-save-anthropic')));
      await tester.pumpAndSettle();
      expect(find.text('Anthropic refused this key. Check it and try again.'), findsOneWidget);
      expect(status('anthropic'), 'Set');

      await tester.tap(find.byKey(const ValueKey('provider-key-remove-anthropic')));
      await tester.pumpAndSettle();
      expect(status('anthropic'), 'Not set');
    });

    testWidgets('Settings connects OpenRouter with OAuth, with nothing to paste', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      final mock = state.services.onDevice as MockOnDeviceService;
      final opened = <String>[];
      final previous = urlOpener;
      urlOpener = (url) async {
        opened.add(url);
        return true;
      };
      addTearDown(() => urlOpener = previous);
      unawaited(showSettingsDialog(tester.element(find.byType(Scaffold).first)));
      await tester.pumpAndSettle();
      final scrollable = find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.byKey(const Key('openrouter-connect')), 200, scrollable: scrollable);
      String status() => tester.widget<Text>(find.byKey(const ValueKey('provider-key-status-openrouter'))).data!;
      expect(status(), 'Not set');

      // Cancelled while waiting: nothing changes.
      mock.openRouterConnectOutcome = 'waiting';
      await tester.ensureVisible(find.byKey(const Key('openrouter-connect')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openrouter-connect')));
      await tester.pump();
      await tester.pump();
      expect(opened, ['https://openrouter.ai/docs/guides/overview/auth/oauth']);
      expect(find.byKey(const Key('openrouter-connecting')), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      expect(find.byKey(const Key('openrouter-connecting')), findsOneWidget);
      await tester.tap(find.byKey(const Key('openrouter-connect-reopen')));
      expect(opened, hasLength(2));
      await tester.tap(find.byKey(const Key('openrouter-connect-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('openrouter-connecting')), findsNothing);
      expect(status(), 'Not set');

      // Not approved.
      mock.openRouterConnectOutcome = 'failed';
      await tester.ensureVisible(find.byKey(const Key('openrouter-connect')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openrouter-connect')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('OpenRouter was not approved, so no key was made.'), findsOneWidget);
      expect(status(), 'Not set');

      // Approved: the key reaches the Local Model Gateway, never this app.
      mock.openRouterConnectOutcome = 'connected';
      await tester.ensureVisible(find.byKey(const Key('openrouter-connect')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openrouter-connect')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('provider-key-message-openrouter')), findsOneWidget);
      expect(find.textContaining('Connected. OpenRouter made a key named Alembra'), findsOneWidget);
      expect(status(), startsWith('Set'));
      expect(state.providerKey('openrouter')!.isSet, isTrue);
      expect(find.text('Connect OpenRouter again'), findsOneWidget);
    });
  });
}

import 'package:alembra/app.dart';
import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_data.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/review_sample_data.dart';
import 'package:alembra/data/mock/review_store.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

MockOnDeviceService _device() => MockOnDeviceService(stepInterval: Duration.zero);

/// A launch of the review build over [store].
ReviewSampleData _launch(ReviewStore store) => ReviewSampleData.open(store, onDevice: _device());

void main() {
  group('the review build keeps its sample data between launches', () {
    test('a first launch starts from the sample data', () {
      final sample = _launch(MemoryReviewStore());
      expect(sample.firestore.documents, sampleFirestoreDocuments());
      expect(sample.onDevice.ollamaInstalled, MockOnDeviceService.ollamaOlder);
      expect(sample.onDevice.checkStatus[DoctorCheckIds.hfToken], CheckStatus.skipped);
    });

    test('settings and the Model Library', () async {
      final store = MemoryReviewStore();
      final first = _launch(store);
      final settings = FirestorePaths.settings(mockUid);
      first.firestore.set(settings, {...first.firestore.get(settings)!, 'zoomLevel': 3});
      expect(first.firestore.get(FirestorePaths.rosterModel(mockUid, 'openai-gpt')), isNotNull);
      first.firestore.delete(FirestorePaths.rosterModel(mockUid, 'openai-gpt'));
      final next = _launch(store);
      expect(next.firestore.get(settings)!['zoomLevel'], 3);
      expect(next.firestore.get(FirestorePaths.rosterModel(mockUid, 'openai-gpt')), isNull);
    });

    test('a set token, but never the token itself', () async {
      final store = MemoryReviewStore();
      expect(await _launch(store).onDevice.setHfToken('hf_abcdefghijklmnopqrstu'), isTrue);
      expect(_launch(store).onDevice.checkStatus[DoctorCheckIds.hfToken], CheckStatus.pass);
      expect(store.values.values.join(), isNot(contains('hf_abc')));
    });

    test("Ollama's version after an update, and its models after a pull or a removal", () async {
      final store = MemoryReviewStore();
      final first = _launch(store);
      await first.onDevice.updateOllama().drain<void>();
      await first.onDevice.pull('gemma3:4b').drain<void>();
      await first.onDevice.remove('phi4:14b');
      final next = _launch(store).onDevice;
      expect(next.ollamaInstalled, MockOnDeviceService.ollamaLatest);
      expect(next.ollamaUpdateAvailable, isFalse);
      final ids = [for (final m in await next.listInstalled()) m.providerModelId];
      expect(ids, contains('gemma3:4b'));
      expect(ids, isNot(contains('phi4:14b')));
    });

    test('simulated results', () {
      final store = MemoryReviewStore();
      _launch(store).onDevice
        ..simulateCheck(DoctorCheckIds.gpu, CheckStatus.warn)
        ..localModelGatewayState = LocalModelGatewayState.stopped;
      final next = _launch(store).onDevice;
      expect(next.simulatedStatus(DoctorCheckIds.gpu), CheckStatus.warn);
      expect(next.localModelGatewayState, LocalModelGatewayState.stopped);
    });

    test('unreadable saved data falls back to the sample data', () {
      final store = MemoryReviewStore()
        ..values[ReviewStoreKeys.firestore] = 'not json'
        ..values[ReviewStoreKeys.localModelGateway] = '[1, 2]';
      final sample = _launch(store);
      expect(sample.firestore.documents, sampleFirestoreDocuments());
      expect(sample.onDevice.ollamaInstalled, MockOnDeviceService.ollamaOlder);
    });

    test('reset forgets every change', () async {
      final store = MemoryReviewStore();
      final sample = _launch(store);
      await sample.onDevice.setHfToken('hf_abcdefghijklmnopqrstu');
      await sample.onDevice.updateOllama().drain<void>();
      sample.firestore.delete(FirestorePaths.rosterModel(mockUid, 'openai-gpt'));
      await sample.reset();
      expect(sample.firestore.documents, sampleFirestoreDocuments());
      expect(sample.onDevice.ollamaInstalled, MockOnDeviceService.ollamaOlder);
      expect(sample.onDevice.checkStatus[DoctorCheckIds.hfToken], CheckStatus.skipped);
      final next = _launch(store);
      expect(next.firestore.documents, sampleFirestoreDocuments());
      expect(next.onDevice.ollamaInstalled, MockOnDeviceService.ollamaOlder);
    });
  });

  group('Reset sample data', () {
    Future<AppState> pump(WidgetTester tester, ReviewStore? store) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AlembraApp(services: fastServices(store: store)));
      await tester.pumpAndSettle();
      return AppScope.of(tester.element(find.byType(Workbench)));
    }

    Future<void> openPalette(WidgetTester tester, String query) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('palette-input')), query);
      await tester.pumpAndSettle();
    }

    testWidgets('is a command that confirms, then starts again from the sample data', (tester) async {
      final store = MemoryReviewStore();
      final state = await pump(tester, store);
      expect(state.modelById('openai-gpt'), isNotNull);
      state.removeModel('openai-gpt');
      await tester.pumpAndSettle();
      expect(state.modelById('openai-gpt'), isNull);
      await openPalette(tester, 'reset sample');
      await tester.tap(find.text('Reset sample data'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('confirm-reset-sample-data')), findsOneWidget);
      await tester.tap(find.byKey(const Key('reset-sample-data')));
      // The sample Local Model Gateway's checks take a few timer ticks.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
      expect(state.modelById('openai-gpt'), isNotNull);
      expect(find.text('Sample data reset.'), findsOneWidget);
    });

    testWidgets('is not offered with real services', (tester) async {
      await pump(tester, null);
      await openPalette(tester, 'reset sample');
      expect(find.text('Reset sample data'), findsNothing);
    });
  });

  group('in the real app', () {
    List<RosterModel> onDeviceModels(ReviewSampleData sample) => [
      for (final (id, doc) in sample.firestore.list(FirestorePaths.roster(mockUid))) rosterModelFromDoc(id, doc),
    ].where((m) => m.llmType == LlmType.onDevice).toList();
    final samples = mockRoster().where((m) => m.llmType == LlmType.onDevice).length;
    final openRouter = sampleOpenRouterModelIds.length;
    bool anyOpenRouter(ReviewSampleData sample) => sample.firestore
        .list(FirestorePaths.roster(mockUid))
        .any((e) => e.$2[RosterFields.llmType] == LlmType.frontierSaas.name);

    final real = RosterModel(
      id: 'qwen3-real',
      name: 'Qwen3 0.6B',
      provider: 'Ollama',
      llmType: LlmType.onDevice,
      providerModelId: 'qwen3:0.6b',
      deviceId: 'a real device',
      deviceName: 'Stealth',
    );

    test(
      'the sample On Device and OpenRouter Models are removed; the rest of the Model Library and models added here stay',
      () {
        final store = MemoryReviewStore();
        final sample = _launch(store);
        expect(onDeviceModels(sample), hasLength(samples));
        sample.firestore.set(FirestorePaths.rosterModel(mockUid, real.id), rosterModelToDoc(real, order: 99));
        final before = sample.firestore.list(FirestorePaths.roster(mockUid)).length;
        sample.useRealData();
        expect([for (final m in onDeviceModels(sample)) m.id], [real.id]);
        expect(sample.firestore.list(FirestorePaths.roster(mockUid)), hasLength(before - samples - openRouter));
        expect(openRouter, greaterThan(0));
        expect(anyOpenRouter(sample), isFalse);
        expect(sample.firestore.get(FirestorePaths.rosterModel(mockUid, 'team-llm')), isNotNull);
        expect([for (final m in onDeviceModels(_launch(store))) m.id], [real.id], reason: 'saved for the next launch');
      },
    );

    test('Reset sample data does not bring them back', () async {
      final sample = _launch(MemoryReviewStore())..useRealData();
      await sample.reset();
      expect(onDeviceModels(sample), isEmpty);
      expect(anyOpenRouter(sample), isFalse);
      expect(sample.firestore.get(FirestorePaths.rosterModel(mockUid, 'team-llm')), isNotNull);
    });

    test('without it, the sample build keeps them', () async {
      final sample = _launch(MemoryReviewStore());
      await sample.reset();
      expect(onDeviceModels(sample), hasLength(samples));
      expect(anyOpenRouter(sample), isTrue);
    });
  });
}

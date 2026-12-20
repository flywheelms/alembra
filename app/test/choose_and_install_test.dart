import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/mock/review_store.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

const _gb = 1000000000;

HardwareProfile _disk(double freeGb) => HardwareProfile(
  os: 'linux',
  arch: 'x86_64',
  cpuCores: 8,
  ramGb: 32,
  diskFreeGb: freeGb,
  gpuName: 'GPU',
  vramTotalGb: 24,
);

MockOnDeviceService _mock(AppState s) => s.services.onDevice as MockOnDeviceService;

/// Pumps in small steps, since the mock's timers do not settle on their own.
Future<void> _pumpFor(WidgetTester tester, int ms) async {
  for (var i = 0; i < ms; i++) {
    await tester.pump(const Duration(milliseconds: 1));
  }
}

void main() {
  group('pre-flight and progress', () {
    test('a download needs its size plus 10% of free disk', () {
      expect(diskNeededGb(10 * _gb), closeTo(11, 0.001));
      expect(enoughDiskFor(10 * _gb, _disk(11)), isTrue);
      expect(enoughDiskFor(10 * _gb, _disk(10.9)), isFalse);
    });

    test('speed and time left are measured from the first report', () {
      final job = PullJob(label: 'x', providerModelId: 'x');
      final t0 = DateTime(2026);
      // A resumed download starts at 4 GB; that part does not count as speed.
      job.report(const PullProgress(phase: PullPhase.downloading, completedBytes: 4 * _gb, totalBytes: 10 * _gb), t0);
      expect(job.bytesPerSecond, isNull);
      expect(job.eta, isNull);
      job.report(
        const PullProgress(phase: PullPhase.downloading, completedBytes: 5 * _gb, totalBytes: 10 * _gb),
        t0.add(const Duration(seconds: 10)),
      );
      expect(job.bytesPerSecond, 100e6);
      expect(job.eta, const Duration(seconds: 50));
      expect(job.fraction, 0.5);
      expect(formatPullDetails(job), '50% · 5.0 GB of 10.0 GB · 100 MB/s · 50 s left');
    });

    test('time left reads in seconds, minutes or hours', () {
      expect(formatEta(const Duration(seconds: 42)), '42 s left');
      expect(formatEta(const Duration(seconds: 61)), '2 min left');
      expect(formatEta(const Duration(minutes: 65)), '1 h 5 min left');
      expect(formatSpeed(1.5e9), '1.5 GB/s');
    });

    test('a cancelled pull resumes where it stopped', () async {
      final s = MockOnDeviceService(stepInterval: const Duration(milliseconds: 1));
      const id = 'hf.co/unsloth/phi-4-GGUF:Q4_K_M';
      final first = <PullProgress>[];
      final sub = s.pull(id).listen(first.add);
      while (first.where((p) => p.phase == PullPhase.downloading).length < 5) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      await sub.cancel();
      final kept = s.partialDownloads[id]!;
      expect(kept, greaterThan(0));
      final second = await s.pull(id).toList();
      final firstDownload = second.firstWhere((p) => p.phase == PullPhase.downloading);
      expect(firstDownload.completedBytes, greaterThan(kept));
      expect(second.last.phase, PullPhase.done);
      expect(s.partialDownloads, isEmpty);
    });
  });

  group('choose and install', () {
    Future<AppState> openPhi(WidgetTester tester, {void Function(AppState)? before}) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      before?.call(state);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hf-unsloth/phi-4-GGUF')));
      await tester.pumpAndSettle();
      return state;
    }

    FilledButton download(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byKey(const Key('download-and-add')));

    String name(WidgetTester tester) =>
        tester.widget<TextField>(find.byKey(const Key('install-name'))).controller!.text;

    testWidgets('Q4_K_M is chosen by default, with a generated name', (tester) async {
      await openPhi(tester);
      final q4 = tester.widget<ListTile>(find.byKey(const ValueKey('quant-Q4_K_M')));
      expect(q4.selected, isTrue);
      expect(name(tester), 'Phi 4 (Q4_K_M)');
      expect(download(tester).onPressed, isNotNull);
      expect(find.byKey(const Key('preflight-disk')), findsNothing);
    });

    testWidgets('the generated name follows the quantization until it is edited', (tester) async {
      await openPhi(tester);
      await tester.tap(find.byKey(const ValueKey('quant-Q8_0')));
      await tester.pumpAndSettle();
      expect(name(tester), 'Phi 4 (Q8_0)');
      await tester.enterText(find.byKey(const Key('install-name')), 'My Phi');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('quant-Q4_K_M')));
      await tester.pumpAndSettle();
      expect(name(tester), 'My Phi');
      await tester.tap(find.byKey(const Key('install-name-reset')));
      await tester.pumpAndSettle();
      expect(name(tester), 'Phi 4 (Q4_K_M)');
    });

    testWidgets('a name already in the Model Inventory is refused', (tester) async {
      final state = await openPhi(tester);
      await tester.enterText(find.byKey(const Key('install-name')), state.roster.first.name);
      await tester.pumpAndSettle();
      expect(find.textContaining('is already in the Model Inventory'), findsOneWidget);
      expect(download(tester).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('install-name')), '  ');
      await tester.pumpAndSettle();
      expect(find.text('Give the model a name.'), findsOneWidget);
      expect(download(tester).onPressed, isNull);
    });

    testWidgets('too little disk space blocks the download', (tester) async {
      await openPhi(tester, before: (s) => _mock(s).simulateCheck(DoctorCheckIds.disk, CheckStatus.fail));
      expect(find.byKey(const Key('preflight-disk')), findsOneWidget);
      expect(find.textContaining('Not enough disk space'), findsOneWidget);
      expect(download(tester).onPressed, isNull);
    });

    testWidgets('Too large warns but still downloads', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-on-device')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tab-search')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('hf-search')), 'llama');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('hf-bartowski/Llama-3.3-70B-Instruct-GGUF')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('preflight-too-large')), findsOneWidget);
      expect(download(tester).onPressed, isNotNull);
    });

    testWidgets('downloads show progress in Panel 2 and the status bar, and can be cancelled', (tester) async {
      final state = await openPhi(tester);
      await tester.tap(find.byKey(const Key('download-and-add')));
      await _pumpFor(tester, 20);
      expect(state.pulls.keys, ['Phi 4 (Q4_K_M)']);
      expect(find.byKey(const ValueKey('download-Phi 4 (Q4_K_M)')), findsWidgets);
      expect(find.textContaining(' GB of '), findsWidgets);
      expect(find.textContaining(RegExp(r'Downloading 1 model · \d+%')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cancel-download-Phi 4 (Q4_K_M)')).first);
      await tester.pump();
      expect(find.byKey(const Key('confirm-cancel-download')), findsOneWidget);
      expect(find.textContaining('resumes from there'), findsOneWidget);
      await tester.tap(find.byKey(const Key('cancel-download')));
      await tester.pumpAndSettle();
      expect(state.pulls, isEmpty);
      expect(find.byKey(const Key('downloads-status')), findsNothing);
      expect(state.roster.where((m) => m.name == 'Phi 4 (Q4_K_M)'), isEmpty);
      expect(_mock(state).partialDownloads['hf.co/unsloth/phi-4-GGUF:Q4_K_M'], greaterThan(0));
    });

    testWidgets('a finished download is registered, smoke tested, and offered to the rosters', (tester) async {
      final state = await openPhi(tester);
      await tester.enterText(find.byKey(const Key('install-name')), 'Phi for code');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download-and-add')));
      await _pumpFor(tester, 160);
      await tester.pumpAndSettle();

      final m = state.roster.singleWhere((m) => m.name == 'Phi for code');
      expect(m.providerModelId, 'hf.co/unsloth/phi-4-GGUF:Q4_K_M');
      expect(m.quantization, 'Q4_K_M');
      expect(m.source, ModelSource.huggingFace);
      expect(m.license, 'mit');
      final installed = (await _mock(state).listInstalled()).singleWhere((i) => i.providerModelId == m.providerModelId);
      expect(m.fileSizeBytes, installed.sizeBytes);
      expect(m.vramGb, closeTo(estimatedVramGb(installed.sizeBytes), 0.05));

      expect(state.smokeTests[m.id]?.passed, isTrue);
      expect(find.byKey(const Key('install-offer')), findsOneWidget);
      expect(find.textContaining('tokens/s'), findsOneWidget);
      expect(m.inRosterBar, isFalse);

      await tester.tap(find.byKey(const Key('offer-active-roster')));
      await _pumpFor(tester, 20);
      await tester.pumpAndSettle();
      expect(m.inRosterBar, isTrue);
      expect(m.active, isTrue);
      expect(state.installOffers, isEmpty);
      expect(find.byKey(const Key('install-offer')), findsNothing);
    });

    testWidgets('Add to the Model Roster leaves it out of the Active Roster', (tester) async {
      final state = await openPhi(tester);
      await tester.tap(find.byKey(const Key('download-and-add')));
      await _pumpFor(tester, 160);
      await tester.pumpAndSettle();
      final m = state.roster.singleWhere((m) => m.name == 'Phi 4 (Q4_K_M)');
      await tester.tap(find.byKey(const Key('offer-model-roster')));
      await _pumpFor(tester, 20);
      await tester.pumpAndSettle();
      expect(m.inRosterBar, isTrue);
      expect(m.active, isFalse);
    });
  });

  test('Reset sample data stops downloads and forgets offers', () async {
    final state = AppState(fastServices(store: MemoryReviewStore()));
    await state.load();
    state.pullModel('gemma3:4b');
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(state.pulls, isNotEmpty);
    await state.resetSampleData();
    expect(state.pulls, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(state.roster.where((m) => m.name == 'gemma3:4b'), isEmpty);
  });
}

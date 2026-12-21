import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  MockOnDeviceService mock(AppState s) => s.services.onDevice as MockOnDeviceService;
  Iterable<RosterModel> onDeviceHere(AppState s) =>
      s.roster.where((m) => m.llmType == LlmType.onDevice && !s.isOnOtherDevice(m));

  Future<AppState> pumpManaged(WidgetTester tester, {void Function(AppState)? before}) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    final state = appStateOf(tester);
    before?.call(state);
    state.checkDeviceReadiness();
    await tester.pumpAndSettle();
    state.manageCategory(LlmType.onDevice);
    await tester.pumpAndSettle();
    return state;
  }

  group('a ready device', () {
    testWidgets('can pull, and shows no blocker', (tester) async {
      final state = await pumpManaged(tester);
      expect(state.deviceBlocker, isNull);
      expect(find.byKey(const Key('manage-device-blocker')), findsNothing);
      expect(find.byKey(const Key('inventory-device-blocker')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const Key('add-on-device'))).onPressed, isNotNull);
      expect(state.modelById('qwen-coder')!.health, HealthStatus.healthy);
    });
  });

  group('Ollama not running', () {
    void ollamaDown(AppState s) => mock(s).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);

    testWidgets('disables pulling and names the problem on the management page', (tester) async {
      final state = await pumpManaged(tester, before: ollamaDown);
      expect(state.deviceBlocker?.id, DoctorCheckIds.ollama);
      final line = find.byKey(const Key('manage-device-blocker'));
      expect(find.descendant(of: line, matching: find.text('Ollama: Not running.')), findsOneWidget);
      expect(find.descendant(of: line, matching: find.byKey(const ValueKey('shape-fail'))), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const Key('add-on-device'))).onPressed, isNull);
    });

    testWidgets('takes this device\'s models offline, and says why in the Model Inventory', (tester) async {
      final state = await pumpManaged(tester, before: ollamaDown);
      expect(find.byKey(const Key('inventory-device-blocker')), findsOneWidget);
      for (final m in onDeviceHere(state)) {
        expect(m.health, HealthStatus.offline, reason: m.name);
        expect(m.inRosterBar, isFalse, reason: m.name);
      }
      // Other categories are unaffected.
      expect(state.modelById('claude')!.health, HealthStatus.healthy);
    });

    testWidgets('the line opens the Doctor at the Ollama check', (tester) async {
      final state = await pumpManaged(tester, before: ollamaDown);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('manage-device-blocker')),
          matching: find.byKey(const Key('blocker-open-doctor')),
        ),
      );
      await tester.pumpAndSettle();
      expect(state.doctorOpen, isTrue);
      expect(state.doctorFocus, DoctorCheckIds.ollama);
      final card = tester.widget<Card>(
        find.descendant(of: find.byKey(const ValueKey('check-ollama')), matching: find.byType(Card)),
      );
      expect((card.shape! as RoundedRectangleBorder).side.width, 2);
    });

    testWidgets('Start Ollama on the line starts it without opening the Doctor', (tester) async {
      final state = await pumpManaged(tester, before: ollamaDown);
      final start = find.descendant(
        of: find.byKey(const Key('manage-device-blocker')),
        matching: find.byKey(const Key('blocker-start-ollama')),
      );
      expect(start, findsOneWidget);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(state.doctorOpen, isFalse);
      expect(state.deviceBlocker, isNull);
      expect(find.byKey(const Key('manage-device-blocker')), findsNothing);
      expect(state.modelById('qwen-coder')!.health, HealthStatus.healthy);
      expect(tester.widget<FilledButton>(find.byKey(const Key('add-on-device'))).onPressed, isNotNull);
    });

    testWidgets('a stopped Local Model Gateway offers no Start Ollama on the line', (tester) async {
      await pumpManaged(tester, before: (s) => mock(s).localModelGatewayState = LocalModelGatewayState.stopped);
      expect(find.byKey(const Key('blocker-start-ollama')), findsNothing);
    });

    testWidgets('starting Ollama in the Doctor clears it and brings the models back', (tester) async {
      final state = await pumpManaged(tester, before: ollamaDown);
      state.openDoctor(focus: DoctorCheckIds.ollama);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('fix-start-ollama')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fix-start-ollama')));
      await tester.pumpAndSettle();
      expect(state.deviceBlocker, isNull);
      expect(state.modelById('qwen-coder')!.health, HealthStatus.healthy);
    });
  });

  testWidgets('an unreachable Local Model Gateway blocks pulling too', (tester) async {
    final state = await pumpManaged(
      tester,
      before: (s) => mock(s).localModelGatewayState = LocalModelGatewayState.stopped,
    );
    expect(state.deviceBlocker?.id, DoctorCheckIds.localModelGateway);
    expect(
      find.descendant(
        of: find.byKey(const Key('manage-device-blocker')),
        matching: find.textContaining('Local Model Gateway'),
      ),
      findsOneWidget,
    );
    expect(tester.widget<FilledButton>(find.byKey(const Key('add-on-device'))).onPressed, isNull);
    // Which device holds a model is unknown, so none is called "not on this device".
    expect(state.isOnOtherDevice(state.modelById('mistral-small')!), isFalse);
  });

  group('a model on another device (D42)', () {
    testWidgets('says where it is, is offline, and cannot join the Model Roster', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      state.setView(AppView.roster);
      await tester.pumpAndSettle();
      final m = state.modelById('mistral-small')!;
      expect(state.isOnOtherDevice(m), isTrue);
      expect(m.health, HealthStatus.offline);
      expect(find.text('Not on this device · laptop'), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byKey(const ValueKey('roster-check-mistral-small'))).onChanged, isNull);
    });

    testWidgets('Install here pulls it and adds an entry for this device', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      final laptop = state.modelById('mistral-small')!
        ..temperature = 0.3
        ..systemPrompt = 'Be brief.';
      state.selectModel('mistral-small');
      state.setView(AppView.roster);
      await tester.pumpAndSettle();
      expect(find.text('Not on this device'), findsWidgets);
      await tester.tap(find.byKey(const Key('install-here')));
      await tester.pumpAndSettle();

      final copies = state.roster.where((m) => m.name == laptop.name).toList();
      expect(copies, hasLength(2));
      final here = copies.firstWhere((m) => m.id != 'mistral-small');
      expect(here.deviceId, mockDeviceId);
      expect(here.deviceName, mockDeviceName);
      expect(here.providerModelId, laptop.providerModelId);
      expect(here.temperature, 0.3);
      expect(here.systemPrompt, 'Be brief.');
      expect(here.fileSizeBytes, greaterThan(0));
      expect(here.health, HealthStatus.healthy);
      expect(state.selectedModelId, here.id);
      // The laptop's entry stays.
      expect(state.isOnOtherDevice(state.modelById('mistral-small')!), isTrue);
      expect((await mock(state).listInstalled()).map((m) => m.providerModelId), contains(laptop.providerModelId));
    });

    testWidgets('Install here waits while this device is not ready', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      final state = appStateOf(tester);
      mock(state).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail);
      state.checkDeviceReadiness();
      await tester.pumpAndSettle();
      state.selectModel('mistral-small');
      state.setView(AppView.roster);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('install-here'))).onPressed, isNull);
      expect(find.byKey(const Key('blocker-open-doctor')), findsWidgets);
    });

    testWidgets('the management page\'s GPU total counts only this device', (tester) async {
      await pumpManaged(tester);
      // Qwen, Gemma and Llama, each at its context window; not the laptop's Mistral.
      final state = appStateOf(tester);
      final laptop = state.roster.firstWhere(state.isOnOtherDevice);
      final here = state.roster.where((m) => m.llmType == LlmType.onDevice && !state.isOnOtherDevice(m));
      expect(state.inventoryVramGb, closeTo(here.fold<double>(0, (t, m) => t + state.estimatedVramOf(m)!), 0.001));
      expect(here.map((m) => m.id), isNot(contains(laptop.id)));
      expect(
        find.textContaining(
          '${state.inventoryVramGb.toStringAsFixed(1)} GB would be used if all On Device Knowledge Cloud models',
        ),
        findsOneWidget,
      );
      expect(find.text('Not on this device · laptop'), findsNWidgets(2)); // inventory and management list
    });
  });
}

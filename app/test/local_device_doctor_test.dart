import 'package:alembra/data/mock/mock_on_device.dart';
import 'package:alembra/data/repositories.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show appStateOf, pumpApp;

void main() {
  late List<String> opened;
  String? clipboard;

  setUp(() {
    opened = [];
    clipboard = null;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
  });

  Future<AppState> openDoctor(WidgetTester tester, {bool web = false, void Function(AppState)? before}) async {
    await pumpApp(tester, size: const Size(1600, 2400));
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final state = appStateOf(tester);
    state.simulateWeb = web;
    before?.call(state);
    state.openDoctor();
    await tester.pumpAndSettle();
    return state;
  }

  Finder row(String id) => find.byKey(ValueKey('check-$id'));
  Finder inRow(String id, Finder f) => find.descendant(of: row(id), matching: f);
  Finder shape(String id, CheckStatus s) => inRow(id, find.byKey(ValueKey('shape-${s.name}')));
  MockOnDeviceService mock(AppState s) => s.services.onDevice as MockOnDeviceService;

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  group('opening the Local Device Doctor', () {
    testWidgets('from the On Device management page', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      state.manageCategory(LlmType.onDevice);
      await tester.pumpAndSettle();
      await tapKey(tester, 'open-doctor');
      expect(find.text('LOCAL DEVICE DOCTOR'), findsOneWidget);
      expect(state.doctorOpen, isTrue);
      expect(state.managedCategory, isNull);
    });

    testWidgets('from the GPU memory status dialog', (tester) async {
      await pumpApp(tester);
      await tester.tap(find.textContaining('GPU '));
      await tester.pumpAndSettle();
      await tapKey(tester, 'gpu-doctor');
      expect(find.text('LOCAL DEVICE DOCTOR'), findsOneWidget);
    });

    testWidgets('from the empty On Device section of the Model Inventory', (tester) async {
      await pumpApp(tester);
      final state = appStateOf(tester);
      for (final m in state.roster.where((m) => m.llmType == LlmType.onDevice).toList()) {
        state.removeModel(m.id);
      }
      state.setView(AppView.roster);
      await tester.pumpAndSettle();
      await tapKey(tester, 'empty-doctor');
      expect(find.text('LOCAL DEVICE DOCTOR'), findsOneWidget);
    });

    testWidgets('from the command palette', (tester) async {
      await pumpApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Local Device Doctor');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Model Inventory: Run Local Device Doctor'));
      await tester.pumpAndSettle();
      expect(find.text('LOCAL DEVICE DOCTOR'), findsOneWidget);
    });

    testWidgets('choosing a model or a category leaves it', (tester) async {
      final state = await openDoctor(tester);
      state.selectModel('claude');
      expect(state.doctorOpen, isFalse);
      state.openDoctor();
      state.manageCategory(LlmType.onDevice);
      expect(state.doctorOpen, isFalse);
      await tester.pumpAndSettle();
    });
  });

  testWidgets('a ready machine passes every check, Local Model Gateway first', (tester) async {
    final state = await openDoctor(tester);
    expect(state.doctorChecks.first.id, DoctorCheckIds.localModelGateway);
    expect([for (final c in state.doctorChecks.skip(1)) c.id], DoctorCheckIds.all);
    expect(find.text('Ready: every check passed.'), findsOneWidget);
    expect(shape(DoctorCheckIds.localModelGateway, CheckStatus.pass), findsOneWidget);
    expect(inRow(DoctorCheckIds.localModelGateway, find.textContaining('workstation')), findsOneWidget);
    // The optional token is not set: skipped, with an empty circle.
    expect(shape(DoctorCheckIds.hfToken, CheckStatus.skipped), findsOneWidget);
    expect(find.text('This machine: workstation'), findsOneWidget);
  });

  testWidgets('each status has its own shape, in the text color (D40)', (tester) async {
    final state = await openDoctor(tester);
    state.simulateCheck(DoctorCheckIds.gpu, CheckStatus.warn);
    state.simulateCheck(DoctorCheckIds.disk, CheckStatus.fail);
    await tester.pumpAndSettle();
    expect(shape(DoctorCheckIds.os, CheckStatus.pass), findsOneWidget);
    expect(shape(DoctorCheckIds.gpu, CheckStatus.warn), findsOneWidget);
    expect(shape(DoctorCheckIds.disk, CheckStatus.fail), findsOneWidget);
    expect(shape(DoctorCheckIds.hfToken, CheckStatus.skipped), findsOneWidget);
    expect(tester.widget<Icon>(shape(DoctorCheckIds.disk, CheckStatus.fail)).icon, Icons.square);
    expect(tester.widget<Icon>(shape(DoctorCheckIds.disk, CheckStatus.fail)).color, isNull);
    expect(tester.widget<SolidTriangle>(shape(DoctorCheckIds.gpu, CheckStatus.warn)).color, isNull);
    expect(find.text('1 problem to fix, and 1 warning.'), findsOneWidget);
  });

  group('the Local Model Gateway check', () {
    testWidgets('desktop: Start Local Model Gateway starts it and checks again', (tester) async {
      final state = await openDoctor(
        tester,
        before: (s) => s.doctorSimulator!.localModelGatewayState = LocalModelGatewayState.stopped,
      );
      expect(shape(DoctorCheckIds.localModelGateway, CheckStatus.fail), findsOneWidget);
      expect(
        inRow(DoctorCheckIds.localModelGateway, find.text('The Local Model Gateway is not running.')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('fix-install-local-model-gateway')), findsNothing);
      // Every other check waits for it.
      for (final id in DoctorCheckIds.all) {
        expect(shape(id, CheckStatus.skipped), findsOneWidget, reason: id);
        expect(inRow(id, find.text('Skipped: the Local Model Gateway is not reachable.')), findsOneWidget);
      }
      await tapKey(tester, 'fix-start-local-model-gateway');
      expect(shape(DoctorCheckIds.localModelGateway, CheckStatus.pass), findsOneWidget);
      expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
      expect(state.localModelGateway?.deviceId, mockDeviceId);
    });

    testWidgets('web: the browser cannot start it, so it shows how to install it', (tester) async {
      await openDoctor(
        tester,
        web: true,
        before: (s) => s.doctorSimulator!.localModelGatewayState = LocalModelGatewayState.stopped,
      );
      expect(find.byKey(const Key('fix-start-local-model-gateway')), findsNothing);
      expect(find.byKey(const Key('fix-install-local-model-gateway')), findsOneWidget);
      await tapKey(tester, 'link-https://alembra.org/local-model-gateway/');
      expect(opened, ['https://alembra.org/local-model-gateway/']);
      await tapKey(tester, 'copy-curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh');
      expect(clipboard, 'curl -fsSL https://alembra.org/local-model-gateway/install.sh | sh');
      await tapKey(tester, 'copy-irm https://alembra.org/local-model-gateway/install.ps1 | iex');
      expect(clipboard, 'irm https://alembra.org/local-model-gateway/install.ps1 | iex');
      expect(find.textContaining('not available yet'), findsNothing);
    });

    testWidgets('web: a refused local-network permission says how to allow it', (tester) async {
      await openDoctor(
        tester,
        web: true,
        before: (s) => s.doctorSimulator!.localModelGatewayState = LocalModelGatewayState.localNetworkDenied,
      );
      expect(inRow(DoctorCheckIds.localModelGateway, find.text('Blocked by the browser')), findsOneWidget);
      expect(find.byKey(const Key('fix-allow-local-network')), findsOneWidget);
    });

    testWidgets('re-checking it runs every check again', (tester) async {
      final state = await openDoctor(
        tester,
        web: true,
        before: (s) => s.doctorSimulator!.localModelGatewayState = LocalModelGatewayState.stopped,
      );
      state.doctorSimulator!.localModelGatewayState = LocalModelGatewayState.running;
      await tapKey(tester, 'recheck-${DoctorCheckIds.localModelGateway}');
      expect(find.text('Ready: every check passed.'), findsOneWidget);
    });

    testWidgets('with no URL set, it opens Settings', (tester) async {
      await openDoctor(tester, before: (s) => s.config.localModelGatewayUrl = '');
      expect(inRow(DoctorCheckIds.localModelGateway, find.text('No URL set')), findsOneWidget);
      await tapKey(tester, 'fix-open-settings');
      expect(find.text('ALEMBRA SETTINGS'), findsOneWidget);
    });
  });

  testWidgets('re-checking one row updates only that row', (tester) async {
    final state = await openDoctor(tester);
    // Change two checks without running the Doctor again.
    mock(state).simulateCheck(DoctorCheckIds.disk, CheckStatus.fail);
    mock(state).simulateCheck(DoctorCheckIds.gpu, CheckStatus.fail);
    await tapKey(tester, 'recheck-${DoctorCheckIds.disk}');
    expect(shape(DoctorCheckIds.disk, CheckStatus.fail), findsOneWidget);
    expect(shape(DoctorCheckIds.gpu, CheckStatus.pass), findsOneWidget);
  });

  testWidgets('Start Ollama starts it through the Local Model Gateway', (tester) async {
    final state = await openDoctor(
      tester,
      before: (s) => mock(s).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail),
    );
    expect(inRow(DoctorCheckIds.ollama, find.text('Not running')), findsOneWidget);
    // A system service needs a command the user runs; nothing runs silently.
    expect(find.byKey(const Key('copy-sudo systemctl start ollama')), findsOneWidget);
    await tapKey(tester, 'fix-start-ollama');
    expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
    expect(mock(state).checkStatus[DoctorCheckIds.ollama], CheckStatus.pass);
  });

  group('a newer Ollama', () {
    testWidgets('offers Update to Ollama and its release notes', (tester) async {
      await openDoctor(tester);
      expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
      expect(inRow(DoctorCheckIds.ollama, find.text('Ready. Ollama 0.13.1 is available.')), findsOneWidget);
      expect(inRow(DoctorCheckIds.ollama, find.text('Update to Ollama 0.13.1')), findsOneWidget);
      await tester.tap(find.text("What's new in 0.13.1"));
      await tester.pumpAndSettle();
      expect(opened, ['https://github.com/ollama/ollama/releases/tag/v0.13.1']);
    });

    testWidgets('updates only after the user confirms', (tester) async {
      final state = await openDoctor(tester);
      await tapKey(tester, 'update-ollama');
      expect(find.byKey(const Key('confirm-update-ollama')), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state.ollamaUpdate, isNull);
      expect(mock(state).ollamaInstalled, '0.12.3');
    });

    testWidgets('stops, downloads, installs and starts the new version', (tester) async {
      final state = await openDoctor(tester);
      await tapKey(tester, 'update-ollama');
      await tester.tap(find.byKey(const Key('confirm-update')));
      await tester.pump();
      final phases = <OllamaUpdatePhase>{};
      for (var i = 0; i < 200 && state.ollamaUpdate != null; i++) {
        phases.add(state.ollamaUpdate!.phase);
        if (state.ollamaUpdate!.phase == OllamaUpdatePhase.downloading) {
          expect(find.byKey(const Key('ollama-update-progress')), findsOneWidget);
          expect(find.textContaining('Downloading Ollama 0.13.1 · '), findsOneWidget);
        }
        await tester.pump(const Duration(milliseconds: 1));
      }
      await tester.pumpAndSettle();
      expect(
        phases,
        containsAll([
          OllamaUpdatePhase.stopping,
          OllamaUpdatePhase.downloading,
          OllamaUpdatePhase.installing,
          OllamaUpdatePhase.starting,
        ]),
      );
      expect(mock(state).ollamaInstalled, '0.13.1');
      expect(inRow(DoctorCheckIds.ollama, find.text('0.13.1 · running on 127.0.0.1:11434')), findsOneWidget);
      expect(inRow(DoctorCheckIds.ollama, find.text('Ready. Up to date.')), findsOneWidget);
      expect(find.byKey(const Key('fix-update-ollama')), findsNothing);
    });

    testWidgets('a stopped Ollama is started on the new version', (tester) async {
      final state = await openDoctor(
        tester,
        before: (s) => mock(s).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail),
      );
      await tapKey(tester, 'update-ollama');
      await tester.tap(find.byKey(const Key('confirm-update')));
      await tester.pumpAndSettle();
      expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
      expect(state.deviceBlocker, isNull);
    });

    testWidgets('a refused install keeps the old version running and offers the manual way', (tester) async {
      final state = await openDoctor(tester, before: (s) => mock(s).refuseOllamaUpdate = true);
      await tapKey(tester, 'update-ollama');
      await tester.tap(find.byKey(const Key('confirm-update')));
      await tester.pumpAndSettle();
      expect(mock(state).ollamaInstalled, '0.12.3');
      expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
      expect(find.byKey(const Key('ollama-update-error')), findsOneWidget);
      expect(find.textContaining('Permission to install was not given'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.byKey(const Key('copy-curl -fsSL https://ollama.com/install.sh | sh')), findsOneWidget);
    });

    testWidgets('waits for model downloads, since updating stops Ollama', (tester) async {
      final state = await openDoctor(tester);
      state.pulls['gemma3:4b'] = PullJob(label: 'gemma3:4b', providerModelId: 'gemma3:4b')
        ..phase = PullPhase.downloading;
      state.notifyListeners();
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(find.byKey(const Key('update-ollama'))).onPressed, isNull);
      expect(find.text('Wait for model downloads to finish: updating stops Ollama.'), findsOneWidget);
    });

    testWidgets('is offered even while Ollama is not running', (tester) async {
      await openDoctor(tester, before: (s) => mock(s).simulateCheck(DoctorCheckIds.ollama, CheckStatus.fail));
      expect(find.byKey(const Key('fix-start-ollama')), findsOneWidget);
      expect(find.byKey(const Key('update-ollama')), findsOneWidget);
    });

    testWidgets('is not offered when up to date', (tester) async {
      await openDoctor(tester, before: (s) => mock(s).ollamaUpdateAvailable = false);
      expect(inRow(DoctorCheckIds.ollama, find.text('Ready. Up to date.')), findsOneWidget);
      expect(find.byKey(const Key('fix-update-ollama')), findsNothing);
    });

    testWidgets('is not looked for under Offline Lock', (tester) async {
      final state = await openDoctor(tester);
      state.toggleOfflineLock();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fix-update-ollama')), findsNothing);
      expect(
        inRow(DoctorCheckIds.ollama, find.text('Ready. Not checked for updates: Offline Lock is on.')),
        findsOneWidget,
      );
    });

    testWidgets('the simulator switches it', (tester) async {
      final state = await openDoctor(tester);
      state.simulateOllamaUpdate(available: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fix-update-ollama')), findsNothing);
      state.simulateOllamaUpdate(available: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('fix-update-ollama')), findsOneWidget);
    });
  });

  testWidgets('warnings and problems offer commands and links, never silent fixes', (tester) async {
    await openDoctor(
      tester,
      before: (s) => s
        ..doctorSimulator!.simulateCheck(DoctorCheckIds.ollama, CheckStatus.warn)
        ..doctorSimulator!.simulateCheck(DoctorCheckIds.gpu, CheckStatus.fail)
        ..doctorSimulator!.simulateCheck(DoctorCheckIds.disk, CheckStatus.warn),
    );
    expect(find.byKey(const Key('copy-Environment="OLLAMA_HOST=127.0.0.1"')), findsOneWidget);
    expect(find.byKey(const Key('copy-sudo ubuntu-drivers install')), findsOneWidget);
    expect(find.byKey(const Key('copy-Environment="OLLAMA_MODELS=/data/ollama/models"')), findsOneWidget);
    await tapKey(tester, 'copy-sudo ubuntu-drivers install');
    expect(clipboard, 'sudo ubuntu-drivers install');
  });

  testWidgets('Offline Lock skips the Hugging Face Hub check', (tester) async {
    final state = await openDoctor(tester);
    expect(shape(DoctorCheckIds.huggingFace, CheckStatus.pass), findsOneWidget);
    state.toggleOfflineLock();
    await tester.pumpAndSettle();
    expect(shape(DoctorCheckIds.huggingFace, CheckStatus.skipped), findsOneWidget);
    expect(inRow(DoctorCheckIds.huggingFace, find.text('Offline Lock is on.')), findsOneWidget);
    // Local checks still run.
    expect(shape(DoctorCheckIds.ollama, CheckStatus.pass), findsOneWidget);
  });

  group('Hugging Face token', () {
    Future<void> enterToken(WidgetTester tester, String token) async {
      await tapKey(tester, 'fix-set-token');
      await tester.enterText(find.byKey(const Key('hf-token-field')), token);
      await tester.tap(find.byKey(const Key('hf-token-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('a rejected token says so and stays out of the app', (tester) async {
      await openDoctor(tester);
      await enterToken(tester, 'not-a-token');
      expect(find.text('Hugging Face rejected this token.'), findsOneWidget);
      expect(find.byKey(const Key('hf-token-dialog')), findsOneWidget);
    });

    testWidgets('a valid token is validated and kept by the Local Model Gateway', (tester) async {
      final state = await openDoctor(tester);
      await enterToken(tester, 'hf_abcdefghijklmnopqrstu');
      expect(find.byKey(const Key('hf-token-dialog')), findsNothing);
      expect(shape(DoctorCheckIds.hfToken, CheckStatus.pass), findsOneWidget);
      expect(find.text('Change token'), findsOneWidget);
      // The client keeps no copy: not in settings, not in the check.
      expect(state.config.toString(), isNot(contains('hf_abc')));
      expect(state.doctorChecks.any((c) => c.measured.contains('hf_abc')), isFalse);
    });

    testWidgets('Create a token explains the steps, opens Hugging Face, then sets the token', (tester) async {
      await openDoctor(tester);
      await tapKey(tester, 'fix-create-token');
      expect(find.byKey(const Key('create-token-guide')), findsOneWidget);
      expect(find.text('Choose Read as the token type, and name it Alembra.'), findsOneWidget);
      expect(opened, isEmpty);
      await tester.tap(find.byKey(const Key('guide-open-hf')));
      await tester.pumpAndSettle();
      expect(opened, ['https://huggingface.co/settings/tokens/new?tokenType=read']);
      // The guide stays open while the user is in the browser.
      expect(find.byKey(const Key('create-token-guide')), findsOneWidget);
      await tester.tap(find.byKey(const Key('guide-set-token')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('create-token-guide')), findsNothing);
      expect(find.byKey(const Key('hf-token-dialog')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('hf-token-field')), 'hf_abcdefghijklmnopqrstu');
      await tester.tap(find.byKey(const Key('hf-token-save')));
      await tester.pumpAndSettle();
      expect(shape(DoctorCheckIds.hfToken, CheckStatus.pass), findsOneWidget);
    });

    testWidgets('cancelling the guide sets nothing', (tester) async {
      await openDoctor(tester);
      await tapKey(tester, 'fix-create-token');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('create-token-guide')), findsNothing);
      expect(find.byKey(const Key('hf-token-dialog')), findsNothing);
    });

    testWidgets('under Offline Lock it cannot be validated', (tester) async {
      final state = await openDoctor(tester);
      state.toggleOfflineLock();
      await tester.pumpAndSettle();
      await enterToken(tester, 'hf_abcdefghijklmnopqrstu');
      expect(find.textContaining('Offline Lock is on, so the token cannot be validated'), findsOneWidget);
    });
  });

  testWidgets('Copy public key copies the Ollama key and links to Hugging Face', (tester) async {
    await openDoctor(tester);
    await tapKey(tester, 'fix-copy-key');
    expect(clipboard, mockOllamaPublicKey);
    await tapKey(tester, 'link-https://huggingface.co/settings/keys');
    expect(opened, ['https://huggingface.co/settings/keys']);
  });

  testWidgets('the simulator switches platform and results for review', (tester) async {
    final state = await openDoctor(tester);
    await tapKey(tester, 'doctor-simulate');
    expect(find.byKey(const Key('doctor-simulator')), findsOneWidget);
    await tester.tap(find.text('Stopped'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Web'));
    await tester.pumpAndSettle();
    expect(state.onWeb, isTrue);
    // A check shows what it is set to report, even while it cannot run.
    final ollama = find.byKey(ValueKey('sim-${DoctorCheckIds.ollama}'));
    expect(tester.widget<SegmentedButton<CheckStatus>>(ollama).selected, {CheckStatus.pass});
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('fix-install-local-model-gateway')), findsOneWidget);
  });
}

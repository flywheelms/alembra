import 'dart:convert';

import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, pumpApp;

const _phi = 'hf.co/unsloth/phi-4-GGUF:Q4_K_M';

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 5000 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
  expect(done(), isTrue);
}

/// Step A13: the whole On Device flow with Offline Lock on and only On
/// Device models active: add, install, consult, Refinement and the
/// captured record. It runs on the desktop VM and on Chrome
/// (`flutter test --platform chrome`), for web parity.
void main() {
  test('add, install, consult, Refinement and the captured record, offline', () async {
    final state = AppState(fastServices());
    await state.load();
    await state.checkDeviceReadiness();
    state.pullModel(_phi, name: 'Phi 4', source: ModelSource.huggingFace, quantization: 'Q4_K_M');
    await _until(() => state.pulls.isEmpty && state.roster.any((m) => m.name == 'Phi 4'));
    final phi = state.roster.firstWhere((m) => m.name == 'Phi 4');
    expect(phi.llmType, LlmType.onDevice);
    await _until(() => state.smokeTests.containsKey(phi.id));
    expect(state.smokeTests[phi.id]!.complete, isTrue);
    expect(await state.acceptInstallOffer(phi.id, active: true), isTrue);
    expect(phi.active, isTrue);

    for (final m in state.activeRoster.where((m) => m.llmType != LlmType.onDevice).toList()) {
      state.toggleActive(m.id);
    }
    state.toggleOfflineLock();
    expect(state.consultRoster.every((m) => m.llmType == LlmType.onDevice), isTrue);
    expect(state.consultRoster.map((m) => m.id), contains(phi.id));

    state.newConversation();
    expect(state.sendPrompt('Explain the repository pattern'), isNull);
    await _until(() => !state.isStreaming);

    final turn = state.selectedTurn!;
    expect(turn.responses.map((r) => r.modelId).toSet(), state.consultRoster.map((m) => m.id).toSet());
    expect(turn.responses.every((r) => r.status == ResponseStatus.done), isTrue);
    expect(turn.summaryStatus, ResponseStatus.done);

    // A Refinement built on Phi 4's response.
    final i = turn.responses.indexWhere((r) => r.modelId == phi.id);
    final base = turn.responses[i];
    final refined = '${base.text}\n\nRefined offline.';
    expect(state.saveRefinement(refined), isNull);

    // The captured record: a Preference Pair against every response.
    final pairs = state.pairs.where((p) => p.turnId == turn.id).toList();
    expect(pairs, hasLength(turn.responses.length));
    expect(pairs.every((p) => p.chosen == refined.trim()), isTrue);
    expect(pairs.where((p) => p.rejectedModelId == phi.id).single.rejected, base.text);
    expect(pairs.every((p) => state.modelById(p.rejectedModelId)!.llmType == LlmType.onDevice), isTrue);
    // The Knowledge Cloud derived the same pairs; they are on sample answers here.
    final jsonl = await state.services.knowledgeCloud.exportPairs(includeSample: true);
    final first = jsonDecode(jsonl.split('\n').first) as Map<String, dynamic>;
    expect(first['prompt'], 'Explain the repository pattern');
    expect(first['chosen'], refined.trim());

    // Still offline throughout.
    expect(state.offlineLock, isTrue);
  });

  testWidgets('the workbench shows the offline consultation and its Refinement', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1600));
    final state = appStateOf(tester);
    Future<void> pumpUntil(bool Function() done) async {
      for (var i = 0; i < 5000 && !done(); i++) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      expect(done(), isTrue);
    }

    state.checkDeviceReadiness();
    await pumpUntil(() => state.deviceBlocker == null);
    state.pullModel(_phi, name: 'Phi 4', source: ModelSource.huggingFace, quantization: 'Q4_K_M');
    await pumpUntil(() => state.pulls.isEmpty && state.roster.any((m) => m.name == 'Phi 4'));
    final phi = state.roster.firstWhere((m) => m.name == 'Phi 4');
    await pumpUntil(() => state.smokeTests.containsKey(phi.id));
    var accepted = false;
    state.acceptInstallOffer(phi.id, active: true).then((v) => accepted = v);
    await pumpUntil(() => accepted);
    for (final m in state.activeRoster.where((m) => m.llmType != LlmType.onDevice).toList()) {
      state.toggleActive(m.id);
    }
    state.toggleOfflineLock();
    state.newConversation();
    expect(state.sendPrompt('Explain the repository pattern'), isNull);
    await pumpUntil(() => !state.isStreaming);
    final turn = state.selectedTurn!;
    final i = turn.responses.indexWhere((r) => r.modelId == phi.id);
    expect(state.saveRefinement('${turn.responses[i].text} (refined)'), isNull);
    await pumpUntil(() => true);
    await tester.pumpAndSettle();

    expect(find.text('Explain the repository pattern'), findsWidgets);
    expect(find.textContaining('Offline'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

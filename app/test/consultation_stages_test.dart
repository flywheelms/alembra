// The colors of the Consultation panel's tab icons: white before a step
// starts, amber while it works, green once it is complete (docs/UX_Layout.md).

import 'package:alembra/domain/models.dart';
import 'package:alembra/ui/brand.dart';
import 'package:alembra/ui/consultation_stages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_state_test.dart' show loadedState, waitForStreams;

Turn turnWith(List<ResponseStatus> statuses, {ResponseStatus summary = ResponseStatus.waiting}) => Turn(
  id: 't',
  prompt: 'p',
  createdAt: DateTime(2026),
  responses: [for (final (i, s) in statuses.indexed) ModelResponse(modelId: 'm$i', blindLabel: 'ABCD'[i])..status = s],
)..summaryStatus = summary;

void main() {
  const w = ResponseStatus.waiting, s = ResponseStatus.streaming, d = ResponseStatus.done, e = ResponseStatus.error;

  test('a model tab: white while waiting, amber while writing, green when complete', () {
    expect(turnWith([w, s, d, e]).responses.map(responseStage), [
      ConsultationStage.idle,
      ConsultationStage.working,
      ConsultationStage.complete,
      ConsultationStage.failed,
    ]);
  });

  test('the Models tab: amber once the first model starts, green when none is still working', () {
    expect(modelsStage(turnWith([w, w])), ConsultationStage.idle);
    expect(modelsStage(turnWith([s, w])), ConsultationStage.working);
    expect(modelsStage(turnWith([d, w])), ConsultationStage.working, reason: 'one still to answer');
    expect(modelsStage(turnWith([d, d])), ConsultationStage.complete);
    expect(modelsStage(turnWith([d, e])), ConsultationStage.complete, reason: 'a failure is finished too');
    expect(modelsStage(turnWith([e, e])), ConsultationStage.failed);
  });

  test('the Distillation tab: amber once the Models tab is green, green when the Distillation is done', () {
    expect(distillationStage(turnWith([d, s])), ConsultationStage.idle);
    expect(distillationStage(turnWith([d, d])), ConsultationStage.working);
    expect(distillationStage(turnWith([d, d], summary: s)), ConsultationStage.working);
    expect(distillationStage(turnWith([d, d], summary: d)), ConsultationStage.complete);
    expect(distillationStage(turnWith([d, d], summary: e)), ConsultationStage.failed);
  });

  test('the colors: white, Memory Amber, green', () {
    const scheme = ColorScheme.dark();
    expect(ConsultationStage.idle.color(scheme), scheme.onSurface);
    expect(ConsultationStage.working.color(scheme), AlembraColors.memory);
    expect(ConsultationStage.complete.color(scheme), AlembraColors.local);
  });

  test('a real consultation goes white, amber, green, then the Distillation follows', () async {
    final state = await loadedState();
    state.newConversation();
    expect(state.sendPrompt('Hello roster'), isNull);
    final turn = state.selectedTurn!;
    expect(modelsStage(turn), isNot(ConsultationStage.complete));
    expect(distillationStage(turn), ConsultationStage.idle);
    await waitForStreams(state);
    for (var i = 0; i < 200 && turn.summaryStatus != ResponseStatus.done; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(turn.responses.map(responseStage), everyElement(ConsultationStage.complete));
    expect(modelsStage(turn), ConsultationStage.complete);
    expect(distillationStage(turn), ConsultationStage.complete);
  });

  test('an interrupted response, and an interrupted Distillation, show they failed', () {
    final r = ModelResponse(modelId: 'm', blindLabel: 'A')..status = ResponseStatus.streaming;
    expect(responseStage(r), ConsultationStage.working);
    expect(responseStage(r, interrupted: true), ConsultationStage.failed);
    final t = turnWith([ResponseStatus.done, ResponseStatus.streaming]);
    expect(modelsStage(t), ConsultationStage.working);
    expect(modelsStage(t, interrupted: (x) => x.status == ResponseStatus.streaming), ConsultationStage.complete);
    expect(
      distillationStage(turnWith([ResponseStatus.done, ResponseStatus.done]), stalled: true),
      ConsultationStage.failed,
    );
  });
}

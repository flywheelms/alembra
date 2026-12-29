/// How far a turn has got, shown by the color of the Consultation panel's tab
/// icons (docs/UX_Layout.md): white before a step starts, Memory Amber while
/// it works, green once it is complete. The Refinement has no stage: it is
/// the user's, and can always be edited.
library;

import 'package:flutter/material.dart';

import '../domain/models.dart';
import 'brand.dart';

enum ConsultationStage {
  /// Not started: white.
  idle,

  /// Working: Memory Amber.
  working,

  /// Complete: green.
  complete,

  /// Failed or interrupted: Alembra Red, with a square for a response.
  failed;

  Color color(ColorScheme scheme) => switch (this) {
    idle => scheme.onSurface,
    working => AlembraColors.memory,
    complete => AlembraColors.local,
    failed => AlembraColors.red,
  };
}

/// A model's response: white while it waits its turn, amber while the model
/// writes it, green once it is complete, and failed when it failed or was
/// [interrupted] (still waiting or streaming with nothing running it).
ConsultationStage responseStage(ModelResponse r, {bool interrupted = false}) => interrupted
    ? ConsultationStage.failed
    : switch (r.status) {
        ResponseStatus.waiting => ConsultationStage.idle,
        ResponseStatus.streaming => ConsultationStage.working,
        ResponseStatus.done => ConsultationStage.complete,
        ResponseStatus.error => ConsultationStage.failed,
      };

/// The Models tab: amber once the first model starts, green once no model is
/// still working and at least one answered. A failed response counts as
/// finished, as it does for the Distillation, which then analyzes the rest.
ConsultationStage modelsStage(Turn turn, {bool Function(ModelResponse)? interrupted}) {
  final stages = [for (final r in turn.responses) responseStage(r, interrupted: interrupted?.call(r) ?? false)];
  if (stages.isEmpty || stages.every((s) => s == ConsultationStage.idle)) return ConsultationStage.idle;
  final running = stages.any((s) => s == ConsultationStage.idle || s == ConsultationStage.working);
  if (running) return ConsultationStage.working;
  return stages.contains(ConsultationStage.complete) ? ConsultationStage.complete : ConsultationStage.failed;
}

/// The Distillation tab: amber once the Models tab is green, green once the
/// Distillation is complete. An interrupted Distillation ([stalled]: waiting
/// with nothing running, such as after a reload) shows it failed.
ConsultationStage distillationStage(Turn turn, {bool stalled = false, bool Function(ModelResponse)? interrupted}) {
  if (stalled) return ConsultationStage.failed;
  if (modelsStage(turn, interrupted: interrupted) != ConsultationStage.complete) return ConsultationStage.idle;
  return switch (turn.summaryStatus) {
    ResponseStatus.done => ConsultationStage.complete,
    ResponseStatus.error => ConsultationStage.failed,
    ResponseStatus.waiting || ResponseStatus.streaming => ConsultationStage.working,
  };
}

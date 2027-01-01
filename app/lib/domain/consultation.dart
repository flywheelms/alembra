/// Rules of a Roster Consultation that the client and the Knowledge Cloud
/// share, so both derive the same records from the same consultation.
library;

import 'models.dart';

/// The responses a turn's chosen side is paired against for DPO: every
/// response that finished (D47) from a model that was training-eligible when
/// it answered (D122). A RAG-only model's response is never in training data,
/// not even as the rejected side; nor is one whose governance was not
/// recorded. A failed or unfinished response never takes part. Empty when the
/// turn has no training material ([trainingChosen]).
List<ModelResponse> refinementRejected(Turn t) {
  if (trainingChosen(t) == null) return const [];
  return [
    for (final r in t.responses)
      if (r.status == ResponseStatus.done && pairable(r)) r,
  ];
}

/// Whether [r] may be the rejected side of a Preference Pair: its model was
/// training-eligible when it answered (D122).
bool pairable(ModelResponse r) => r.provenance?.governance == Governance.trainingEligible;

/// The id of the Preference Pair of [turnId] whose rejected side is
/// [rejectedModelId]'s response. Stable, so the client and the Knowledge Cloud
/// name the same pair the same way, and rebuilding a turn's pairs replaces
/// them rather than adding new ones.
String preferencePairId(String turnId, String rejectedModelId) => '$turnId~$rejectedModelId';

/// A turn's training material and where it came from (D81): its latest
/// saved Refinement or, without one, the Distilled Response of a finished,
/// up-to-date Distillation by a training-eligible model. A Distillation by a
/// RAG-only model, such as an OpenRouter Model, is never training material.
/// Null when the turn has neither.
(String, PairSource)? trainingChosen(Turn t) {
  if (t.refinement case final r?) return (r.text, PairSource.refinement);
  if (t.summaryStatus != ResponseStatus.done || t.summaryOutOfDate) return null;
  if (t.summaryGovernance != Governance.trainingEligible || t.summary.trim().isEmpty) return null;
  final distilled = TurnDistillationParts.parse(t.summary).distilledResponse.trim();
  return distilled.isEmpty ? null : (distilled, PairSource.distillation);
}

/// Rebuilt pairs keep their review when their content is unchanged (D87):
/// each pair of [rebuilt] whose [PreferencePair.trainingKey] matches a pair of
/// [previous] takes that pair's status and tags. A pair whose content changed,
/// such as one with an edited Refinement, starts pending.
List<PreferencePair> keepReviews(List<PreferencePair> rebuilt, Iterable<PreferencePair> previous) {
  final byKey = {for (final p in previous) p.trainingKey: p};
  for (final p in rebuilt) {
    if (byKey[p.trainingKey] case final old?) {
      p.status = old.status;
      p.tags
        ..clear()
        ..addAll(old.tags);
    }
  }
  return rebuilt;
}

/// The Preference Pairs of [t]: its training material ([trainingChosen]), the
/// chosen side, against every response that finished (D47, D81). None without
/// training material.
List<PreferencePair> preferencePairsFor(Turn t) {
  final chosen = trainingChosen(t);
  if (chosen == null) return const [];
  final (text, source) = chosen;
  return [
    for (final r in refinementRejected(t))
      PreferencePair(
        id: preferencePairId(t.id, r.modelId),
        turnId: t.id,
        prompt: t.fullPrompt,
        chosen: text,
        source: source,
        rejectedModelId: r.modelId,
        rejected: r.text,
        createdAt: t.refinement?.savedAt ?? t.createdAt,
        sample: r.sample,
        images: t.imageDataUris,
      ),
  ];
}

/// The messages [modelId] is sent for a new [prompt] in [c] (D51, Consultation
/// K7): one thread that every model shares. Each earlier turn gives its
/// prompt, then what it carries forward: the user's saved Refinement of that
/// turn, or, without one, its Distillation. A turn with neither (the Distillation
/// failed, or had not finished when the next prompt was sent) gives the
/// model's own answer instead; one the model did not answer either is left
/// out. With [before], only the turns before that one count, for a response
/// tried again. A model that [seesImages] gets each turn's images with its
/// prompt, and [images] with the new one (D92); others get only their names.
List<ChatMessage> chatHistoryFor(
  Conversation c,
  String modelId,
  String prompt, {
  Turn? before,
  List<String> images = const [],
  bool seesImages = false,
}) => [
  for (final t in before == null ? c.turns : c.turns.takeWhile((t) => t != before))
    if (carriedForward(t, modelId) case final answer?) ...[
      ChatMessage(ChatRole.user, t.fullPrompt, images: seesImages ? t.images : const []),
      ChatMessage(ChatRole.assistant, answer),
    ],
  ChatMessage(ChatRole.user, prompt, images: seesImages ? images : const []),
];

/// What [t] carries forward to the next turn, for [modelId] (D51): its saved
/// Refinement, else its finished Distillation, else the model's own finished
/// answer, else nothing.
String? carriedForward(Turn t, String modelId) {
  if (t.refinement case final r?) return r.text;
  if (t.summaryStatus == ResponseStatus.done && t.summary.trim().isNotEmpty) {
    return TurnDistillationParts.parse(t.summary).distilledResponse;
  }
  final own = t.responses.where((r) => r.modelId == modelId && r.status == ResponseStatus.done).firstOrNull;
  return own == null || own.text.isEmpty ? null : own.text;
}

/// Which tabs of Panel 2 a consultation is listed in (Consultation K8).
extension ConsultationTabs on Conversation {
  bool isIn(ConsultationTab tab) => switch (tab) {
    ConsultationTab.removed => isRemoved,
    _ when isRemoved => false,
    ConsultationTab.active => !isArchived && activeSince != null,
    ConsultationTab.pinned => !isArchived && pinnedOrder != null,
    ConsultationTab.history => !isArchived,
    ConsultationTab.archived => isArchived,
  };
}

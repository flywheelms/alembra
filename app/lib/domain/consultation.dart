/// Rules of a Roster Consultation that the client and the Knowledge Cloud
/// share, so both derive the same records from the same consultation.
library;

import 'models.dart';

/// The responses a saved Refinement is paired against for DPO: every response
/// that finished (D47). A failed or unfinished response never takes part.
/// Empty when the turn has no Refinement.
List<ModelResponse> refinementRejected(Turn t) {
  if (t.refinement == null) return const [];
  return [
    for (final r in t.responses)
      if (r.status == ResponseStatus.done) r,
  ];
}

/// The id of the Preference Pair of [turnId] whose rejected side is
/// [rejectedModelId]'s response. Stable, so the client and the Knowledge Cloud
/// name the same pair the same way, and rebuilding a turn's pairs replaces
/// them rather than adding new ones.
String preferencePairId(String turnId, String rejectedModelId) => '$turnId~$rejectedModelId';

/// The Preference Pairs of [t]: its latest saved Refinement, the chosen side,
/// against every response that finished (D47). None without a Refinement.
List<PreferencePair> preferencePairsFor(Turn t) {
  final refinement = t.refinement;
  if (refinement == null) return const [];
  return [
    for (final r in refinementRejected(t))
      PreferencePair(
        id: preferencePairId(t.id, r.modelId),
        turnId: t.id,
        prompt: t.prompt,
        chosen: refinement.text,
        rejectedModelId: r.modelId,
        rejected: r.text,
        createdAt: refinement.savedAt,
        sample: r.sample,
      ),
  ];
}

/// The messages [modelId] is sent for a new [prompt] in [c] (D51, Consultation
/// K7): one thread that every model shares. Each earlier turn gives its
/// prompt, then what it carries forward: the user's saved Refinement of that
/// turn, or, without one, its Distillation. A turn with neither (the Distillation
/// failed, or had not finished when the next prompt was sent) gives the
/// model's own answer instead; one the model did not answer either is left
/// out.
List<ChatMessage> chatHistoryFor(Conversation c, String modelId, String prompt) => [
  for (final t in c.turns)
    if (carriedForward(t, modelId) case final answer?) ...[
      ChatMessage(ChatRole.user, t.prompt),
      ChatMessage(ChatRole.assistant, answer),
    ],
  ChatMessage(ChatRole.user, prompt),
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
  bool isIn(ConsultationTab tab) =>
      !isRemoved &&
      switch (tab) {
        ConsultationTab.active => !isArchived && activeSince != null,
        ConsultationTab.pinned => !isArchived && pinnedOrder != null,
        ConsultationTab.history => !isArchived,
        ConsultationTab.archived => isArchived,
      };
}

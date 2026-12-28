/// Reading a Preference Store, the same way for every implementation of
/// KnowledgeCloudService: listing by tab, search and export.
library;

import 'dart:convert';

import '../domain/consultation.dart';
import '../domain/models.dart';
import 'consultation_json.dart';

/// One page of [all] in [tab]: Active and Archived by their last turn, newest
/// first; Pinned in the order the user gave them; History by last activity.
ConsultationPage consultationPage(Iterable<Conversation> all, ConsultationTab tab, String? cursor, int limit) {
  final list = [
    for (final c in all)
      if (c.isIn(tab)) c,
  ];
  int newest(DateTime? a, DateTime? b) => (b ?? DateTime(0)).compareTo(a ?? DateTime(0));
  list.sort(
    (a, b) => switch (tab) {
      ConsultationTab.active => Conversation.byLastTurn(a, b),
      ConsultationTab.pinned => Conversation.byPinOrder(a, b),
      ConsultationTab.history => newest(a.updatedAt, b.updatedAt),
      ConsultationTab.archived || ConsultationTab.removed => Conversation.byLastTurn(a, b),
    },
  );
  final start = (int.tryParse(cursor ?? '') ?? 0).clamp(0, list.length);
  final end = (start + limit).clamp(0, list.length);
  return ConsultationPage([
    for (final c in list.sublist(start, end)) ConsultationHeader.of(c),
  ], nextCursor: end < list.length ? '$end' : null);
}

/// Turns of [all] whose prompt, responses or Refinement contain [query].
List<SearchHit> searchConsultations(Iterable<Conversation> all, String query, {bool includeArchived = false}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  final hits = <SearchHit>[];
  for (final c in all) {
    if ((c.isArchived && !includeArchived) || c.isRemoved) continue;
    for (final t in c.turns) {
      final texts = [t.prompt, ...t.responses.map((r) => r.text), ?t.refinement?.text];
      final match = texts.where((x) => x.toLowerCase().contains(q)).firstOrNull;
      if (match != null) hits.add(SearchHit(consultationId: c.id, turnId: t.id, snippet: _snippet(match, q)));
    }
  }
  return hits;
}

String _snippet(String text, String q) {
  final at = text.toLowerCase().indexOf(q);
  final start = (at - 40).clamp(0, text.length);
  final end = (at + q.length + 40).clamp(0, text.length);
  return '${start > 0 ? '…' : ''}${text.substring(start, end)}${end < text.length ? '…' : ''}';
}

/// [all] as JSONL, one consultation per line. Works on copies.
String exportConsultationsJsonl(Iterable<Conversation> all, {bool includeArchived = true, bool includeSample = false}) {
  final lines = <String>[];
  for (final original in all) {
    if (original.isArchived && !includeArchived) continue;
    final c = conversationFromJson(conversationToJson(original));
    if (!includeSample) {
      for (final t in c.turns) {
        t.responses.removeWhere((r) => r.sample);
      }
    }
    lines.add(jsonEncode(conversationToJson(c)));
  }
  return lines.join('\n');
}

/// [pairs] as training JSONL, those with [status] only when given.
String exportPairsJsonl(Iterable<PreferencePair> pairs, {PairStatus? status, bool includeSample = false}) => pairs
    .where((p) => (status == null || p.status == status) && (includeSample || !p.sample))
    .map((p) => jsonEncode(pairToTrainingJson(p)))
    .join('\n');

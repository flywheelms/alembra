/// Building the state from records (docs/GoogleDrive.md, Building the
/// state). Every device folds the records it holds in the same way, so two
/// devices holding the same records always compute the same state, whatever
/// order the records arrived in.
library;

import '../../domain/consultation.dart';
import '../../domain/models.dart';
import '../consultation_json.dart';
import 'sync_record.dart';

/// What the records add up to.
class FoldedState {
  FoldedState({
    required this.consultations,
    required this.pairs,
    required this.deleted,
    required this.unreadable,
    required this.newer,
  });

  /// Every consultation not deleted, by id, with its turns in record order.
  final Map<String, Conversation> consultations;

  /// The Preference Pairs of every turn's latest Refinement (D47), with the
  /// pair reviews laid over them and deleted pairs left out.
  final List<PreferencePair> pairs;

  /// Consultations deleted permanently (their tombstones).
  final Set<String> deleted;

  /// Records that could not be read, such as a file the user changed by hand:
  /// skipped, and the rest still loads.
  final int unreadable;

  /// Records from a newer Alembra: kept, but not folded.
  final int newer;
}

FoldedState fold(Iterable<SyncRecord> input) {
  // 1. De-duplicated by record id, and taken in record-id order.
  final byId = <String, SyncRecord>{for (final r in input) r.recordId: r};
  final records = byId.values.toList()..sort((a, b) => a.recordId.compareTo(b.recordId));

  final deleted = {
    for (final r in records)
      if (r.kind == RecordKind.consultationDeleted && r.consultationId != null) r.consultationId!,
  };
  final consultations = <String, Conversation>{};
  final turns = <String, Turn>{};
  final removedTurns = <String>{};
  final lastResponse = <String, String>{};
  final lastSummary = <String, String>{};
  final lastRefinement = <String, String>{};
  final reviews = <String, SyncRecord>{};
  final pairDeletedAt = <String, String>{};
  final updated = <String, DateTime>{};
  var unreadable = 0;
  var newer = 0;

  Conversation consultation(String id, SyncRecord r) =>
      consultations.putIfAbsent(id, () => Conversation(id: id, title: '', turns: [], createdAt: r.at, updatedAt: r.at));

  void touch(String id, DateTime at) {
    final was = updated[id];
    if (was == null || at.isAfter(was)) updated[id] = at;
  }

  for (final r in records) {
    if (r.schemaVersion > recordSchemaVersion) {
      newer++;
      continue;
    }
    final cid = r.consultationId;
    if (cid != null && deleted.contains(cid)) continue;
    final body = r.body;
    try {
      switch (r.kind) {
        case RecordKind.consultationCreated:
          final created = DateTime.tryParse(body['createdAt'] as String? ?? '') ?? r.at;
          final c = consultations.putIfAbsent(
            cid!,
            () => Conversation(id: cid, title: '', turns: [], createdAt: created, updatedAt: created),
          );
          // An imported consultation records who shared it (D80).
          c.importedFrom ??= ImportSource.fromJson(body['importedFrom']);
        case RecordKind.consultationSet:
          final c = consultation(cid!, r);
          final value = body['value'];
          // 3. Fields take their latest value: later records overwrite.
          switch (body['field']) {
            case 'title':
              c.title = value as String? ?? '';
            case 'activeSince':
              c.activeSince = value == null ? null : DateTime.parse(value as String);
            case 'pinnedOrder':
              c.pinnedOrder = (value as num?)?.toDouble();
            case 'archivedAt':
              c.archivedAt = value == null ? null : DateTime.parse(value as String);
            case 'removedAt':
              c.removedAt = value == null ? null : DateTime.parse(value as String);
            case 'blindMode':
              c.blindMode = value as bool? ?? false;
          }
        case RecordKind.consultationTagged:
          final c = consultation(cid!, r);
          final tag = body['tag']! as String;
          // Later records overwrite: the latest wins, per tag.
          c.tags.remove(tag);
          if (body['on'] == true) {
            c.tags
              ..add(tag)
              ..sort();
          }
        case RecordKind.turnAppended:
          final t = turnFromJson((body['turn']! as Map).cast<String, Object?>());
          // 2. Sets are unions: a turn is kept once.
          if (turns.containsKey(t.id) || removedTurns.contains(t.id)) break;
          turns[t.id] = t;
          consultation(cid!, r).turns.add(t);
          touch(cid, r.at);
        case RecordKind.turnRemoved:
          final id = body['turnId']! as String;
          // A removed turn stays removed, even if its append arrives later.
          removedTurns.add(id);
          final t = turns.remove(id);
          if (t != null) consultation(cid!, r).turns.remove(t);
          touch(cid!, r.at);
        case RecordKind.responseRecorded:
          final t = turns[body['turnId']];
          if (t == null) break;
          final response = responseFromJson((body['response']! as Map).cast<String, Object?>());
          final i = t.responses.indexWhere((x) => x.modelId == response.modelId);
          i < 0 ? t.responses.add(response) : t.responses[i] = response;
          lastResponse[t.id] = r.recordId;
          touch(cid!, r.at);
        case RecordKind.summaryRecorded:
          final t = turns[body['turnId']];
          if (t == null) break;
          final s = (body['summary']! as Map).cast<String, Object?>();
          t
            ..summary = s['text'] as String? ?? ''
            ..summaryStatus =
                ResponseStatus.values.where((v) => v.name == s['status']).firstOrNull ?? ResponseStatus.done
            ..summaryModelId = s['modelId'] as String?
            ..summaryTemplateVersion = s['templateVersion'] as String?
            ..summaryTemplateFingerprint = s['templateFingerprint'] as String?
            ..summaryGovernance =
                Governance.values.where((v) => v.name == s['governance']).firstOrNull ?? Governance.ragOnly
            ..summaryOutOfDate = s['outOfDate'] as bool? ?? false
            ..summaryTokens = s['tokens'] as int?
            ..summaryPromptTokens = s['promptTokens'] as int?
            ..summaryContextWindow = s['contextWindow'] as int?;
          lastSummary[t.id] = r.recordId;
          touch(cid!, r.at);
        case RecordKind.refinementSaved:
          final t = turns[body['turnId']];
          if (t == null) break;
          final saved = refinementFromJson((body['refinement']! as Map).cast<String, Object?>());
          // 4. Version numbers come from the order of the versions.
          t.refinementVersions.add(
            Refinement(
              text: saved.text,
              savedAt: saved.savedAt,
              version: t.refinementVersions.length + 1,
              contributions: saved.contributions,
            ),
          );
          lastRefinement[t.id] = r.recordId;
          touch(cid!, r.at);
        case RecordKind.refinementDeleted:
          turns[body['turnId']]?.clearRefinement();
          touch(cid!, r.at);
        case RecordKind.pairReviewed:
          reviews[body['pairId']! as String] = r;
        case RecordKind.pairDeleted:
          pairDeletedAt[body['pairId']! as String] = r.recordId;
      }
    } on Object {
      // A record the user changed or broke by hand: skipped and reported.
      unreadable++;
    }
  }

  // 4. Derived values, recomputed and never stored.
  for (final t in turns.values) {
    final summary = lastSummary[t.id];
    final response = lastResponse[t.id];
    if (summary != null && response != null && response.compareTo(summary) > 0) t.summaryOutOfDate = true;
  }
  for (final c in consultations.values) {
    c.updatedAt = updated[c.id] ?? c.createdAt;
  }

  final pairs = <PreferencePair>[];
  for (final c in consultations.values) {
    for (final t in c.turns) {
      for (final p in preferencePairsFor(t)) {
        // The record that made the chosen side: the latest Refinement, or the
        // Distillation when the pair comes from it (D81).
        final madeBy = (p.source == PairSource.refinement ? lastRefinement[t.id] : lastSummary[t.id]) ?? '';
        final deletedAt = pairDeletedAt[p.id];
        if (deletedAt != null && madeBy.compareTo(deletedAt) < 0) continue;
        // A newer Refinement version or Distillation makes new pairs: an
        // older review no longer applies, unless it reviewed the same content
        // (its content key matches, D87).
        if (reviews[p.id] case final r? when r.recordId.compareTo(madeBy) > 0 || r.body['key'] == p.trainingKey) {
          final review = r.body;
          p.status = PairStatus.values.where((s) => s.name == review['status']).firstOrNull ?? p.status;
          p.tags
            ..clear()
            ..addAll([for (final tag in review['tags'] as List? ?? const []) tag as String]);
        }
        pairs.add(p);
      }
    }
  }

  return FoldedState(
    consultations: consultations,
    pairs: pairs,
    deleted: deleted,
    unreadable: unreadable,
    newer: newer,
  );
}

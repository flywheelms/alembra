import 'dart:convert';

import '../../domain/consultation.dart';
import '../../domain/models.dart';
import '../consultation_json.dart';
import '../repositories.dart';
import 'mock_data.dart';

/// The review build's Preference Store, kept in memory and seeded with the
/// sample consultations. It stores every record in the capture format
/// (`consultation_json.dart`), as the Local Model Gateway will, so every
/// save and load goes through the format. It is also the tests' Knowledge
/// Cloud. Nothing is kept between launches.
class MockKnowledgeCloudService implements KnowledgeCloudService, SampleData {
  MockKnowledgeCloudService({this.seeded = true}) {
    _seed();
  }

  /// Starts with the sample consultations; false starts empty.
  final bool seeded;

  /// Consultations by id, in the capture format.
  final Map<String, Map<String, Object?>> _consultations = {};

  /// Preference Pairs by id, in the capture format.
  final Map<String, Map<String, Object?>> _pairs = {};

  void _seed() {
    _consultations.clear();
    _pairs.clear();
    if (!seeded) return;
    for (final c in mockConversations()) {
      _consultations[c.id] = conversationToJson(c);
    }
    for (final p in mockPairs()) {
      _pairs[p.id] = pairToJson(p);
    }
  }

  /// Forgets every change, back to the sample consultations.
  @override
  Future<void> reset() async => _seed();

  Conversation _load(String id) {
    final doc = _consultations[id];
    if (doc == null) throw StateError('No consultation $id.');
    return conversationFromJson(doc);
  }

  void _store(Conversation c) => _consultations[c.id] = conversationToJson(c);

  /// Changes consultation [id] with [change], and stores the result.
  void _update(String id, void Function(Conversation c) change) {
    final c = _load(id);
    change(c);
    _store(c);
  }

  /// Changes turn [turnId] of consultation [id], and marks the consultation
  /// as active just now.
  void _updateTurn(String id, String turnId, void Function(Turn t) change) => _update(id, (c) {
    final t = c.turns.firstWhere((t) => t.id == turnId, orElse: () => throw StateError('No turn $turnId.'));
    change(t);
    c.updatedAt = DateTime.now();
    if (t.refinement != null || _pairsOf(turnId).isNotEmpty) _rebuildPairs(t);
  });

  Iterable<String> _pairsOf(String turnId) => _pairs.keys.where((k) => _pairs[k]!['turnId'] == turnId);

  void _rebuildPairs(Turn t) {
    _pairsOf(t.id).toList().forEach(_pairs.remove);
    for (final p in preferencePairsFor(t)) {
      _pairs[p.id] = pairToJson(p);
    }
  }

  @override
  Future<KnowledgeCloudInfo> info() async {
    final all = [for (final id in _consultations.keys) _load(id)];
    return KnowledgeCloudInfo(
      kind: KnowledgeCloudKind.onDevice,
      sample: true,
      location: 'In memory (sample data)',
      storageBytes: utf8.encode(jsonEncode([..._consultations.values, ..._pairs.values])).length,
      consultations: all.length,
      turns: all.fold(0, (n, c) => n + c.turns.length),
      refinements: all.fold(0, (n, c) => n + c.turns.where((t) => t.refinement != null).length),
      pairs: _pairs.length,
    );
  }

  @override
  Future<ConsultationPage> listConsultations({
    ConsultationTab tab = ConsultationTab.history,
    String? cursor,
    int limit = 50,
  }) async {
    final all = [
      for (final id in _consultations.keys)
        if (_load(id) case final c when c.isIn(tab)) c,
    ];
    int newest(DateTime? a, DateTime? b) => (b ?? DateTime(0)).compareTo(a ?? DateTime(0));
    all.sort(
      (a, b) => switch (tab) {
        ConsultationTab.active => newest(a.activeSince, b.activeSince),
        ConsultationTab.pinned => a.pinnedOrder!.compareTo(b.pinnedOrder!),
        ConsultationTab.history => newest(a.updatedAt, b.updatedAt),
        ConsultationTab.archived => newest(a.archivedAt, b.archivedAt),
      },
    );
    final start = int.tryParse(cursor ?? '') ?? 0;
    final end = (start + limit).clamp(0, all.length);
    return ConsultationPage([
      for (final c in all.sublist(start.clamp(0, all.length), end)) ConsultationHeader.of(c),
    ], nextCursor: end < all.length ? '$end' : null);
  }

  @override
  Future<Conversation?> loadConsultation(String id) async => _consultations.containsKey(id) ? _load(id) : null;

  @override
  Future<void> createConsultation(Conversation consultation) async {
    if (_consultations.containsKey(consultation.id)) return;
    _store(
      Conversation(
        id: consultation.id,
        title: consultation.title,
        turns: [],
        createdAt: consultation.createdAt,
        updatedAt: consultation.updatedAt,
        activeSince: consultation.activeSince,
        pinnedOrder: consultation.pinnedOrder,
        archivedAt: consultation.archivedAt,
      ),
    );
  }

  @override
  Future<void> renameConsultation(String id, String title) async => _update(id, (c) => c.title = title);

  @override
  Future<void> setActive(String id, bool active) async => _update(id, (c) {
    if (c.isArchived) throw StateError('An archived consultation cannot be opened; restore it first.');
    c.activeSince = active ? (c.activeSince ?? DateTime.now()) : null;
  });

  @override
  Future<void> setPinned(String id, bool pinned) async {
    final last = _consultations.keys.map(_load).map((c) => c.pinnedOrder ?? -1).fold(-1, (a, b) => a > b ? a : b);
    _update(id, (c) {
      if (c.isArchived) throw StateError('An archived consultation cannot be pinned; restore it first.');
      c.pinnedOrder = pinned ? (c.pinnedOrder ?? last + 1) : null;
    });
  }

  @override
  Future<void> reorderPins(List<String> ids) async {
    for (var i = 0; i < ids.length; i++) {
      _update(ids[i], (c) => c.pinnedOrder = i);
    }
  }

  @override
  Future<void> archive(String id) async => _update(id, (c) {
    c.archivedAt ??= DateTime.now();
    c.activeSince = null;
    c.pinnedOrder = null;
  });

  @override
  Future<void> restore(String id) async => _update(id, (c) => c.archivedAt = null);

  @override
  Future<void> delete(String id) async {
    final c = _load(id);
    if (!c.isArchived) throw StateError('Only an archived consultation can be deleted.');
    for (final t in c.turns) {
      _pairsOf(t.id).toList().forEach(_pairs.remove);
    }
    _consultations.remove(id);
  }

  @override
  Future<void> appendTurn(String consultationId, Turn turn) async => _update(consultationId, (c) {
    if (c.isArchived) throw StateError('An archived consultation cannot be continued; restore it first.');
    if (c.turns.any((t) => t.id == turn.id)) return;
    c.turns.add(turnFromJson(turnToJson(turn)));
    c.updatedAt = DateTime.now();
  });

  @override
  Future<void> recordResponse(String consultationId, String turnId, ModelResponse response) async =>
      _updateTurn(consultationId, turnId, (t) {
        final i = t.responses.indexWhere((r) => r.modelId == response.modelId);
        final copy = responseFromJson(responseToJson(response));
        i < 0 ? t.responses.add(copy) : t.responses[i] = copy;
      });

  @override
  Future<void> recordSummary(String consultationId, Turn turn) async => _updateTurn(consultationId, turn.id, (t) {
    t
      ..summary = turn.summary
      ..summaryStatus = turn.summaryStatus
      ..summaryModelId = turn.summaryModelId
      ..summaryTemplateVersion = turn.summaryTemplateVersion
      ..summaryOutOfDate = turn.summaryOutOfDate;
  });

  @override
  Future<void> saveRefinement(String consultationId, String turnId, Refinement refinement) async =>
      _updateTurn(consultationId, turnId, (t) {
        if (t.refinementVersions.any((r) => r.version == refinement.version)) return;
        t.refinementVersions.add(refinementFromJson(refinementToJson(refinement)));
      });

  @override
  Future<void> deleteRefinement(String consultationId, String turnId) async =>
      _updateTurn(consultationId, turnId, (t) => t.clearRefinement());

  @override
  Future<List<SearchHit>> search(String query, {bool includeArchived = false}) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <SearchHit>[];
    for (final id in _consultations.keys) {
      final c = _load(id);
      if (c.isArchived && !includeArchived) continue;
      for (final t in c.turns) {
        final texts = [t.prompt, ...t.responses.map((r) => r.text), ?t.refinement?.text];
        final match = texts.where((x) => x.toLowerCase().contains(q)).firstOrNull;
        if (match != null) hits.add(SearchHit(consultationId: c.id, turnId: t.id, snippet: _snippet(match, q)));
      }
    }
    return hits;
  }

  static String _snippet(String text, String q) {
    final at = text.toLowerCase().indexOf(q);
    final start = (at - 40).clamp(0, text.length);
    final end = (at + q.length + 40).clamp(0, text.length);
    return '${start > 0 ? '…' : ''}${text.substring(start, end)}${end < text.length ? '…' : ''}';
  }

  @override
  Future<String> exportConsultations({bool includeArchived = true, bool includeSample = false}) async {
    final lines = <String>[];
    for (final id in _consultations.keys) {
      final c = _load(id);
      if (c.isArchived && !includeArchived) continue;
      if (!includeSample) {
        for (final t in c.turns) {
          t.responses.removeWhere((r) => r.sample);
        }
      }
      lines.add(jsonEncode(conversationToJson(c)));
    }
    return lines.join('\n');
  }

  @override
  Future<List<PreferencePair>> listPairs() async {
    final pairs = [for (final doc in _pairs.values) pairFromJson(doc)];
    pairs.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return pairs;
  }

  @override
  Future<void> updatePair(PreferencePair pair) async {
    if (_pairs.containsKey(pair.id)) _pairs[pair.id] = pairToJson(pair);
  }

  @override
  Future<void> deletePair(String id) async => _pairs.remove(id);

  @override
  Future<String> exportPairs({PairStatus? status, bool includeSample = false}) async {
    final pairs = (await listPairs()).where(
      (p) => (status == null || p.status == status) && (includeSample || !p.sample),
    );
    return pairs.map((p) => jsonEncode(pairToTrainingJson(p))).join('\n');
  }
}

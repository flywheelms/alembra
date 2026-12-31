import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../domain/consultation.dart';
import '../../domain/models.dart';
import '../consultation_json.dart';
import '../knowledge_queries.dart';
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
    _rebuildPairs(t);
  });

  Iterable<String> _pairsOf(String turnId) => _pairs.keys.where((k) => _pairs[k]!['turnId'] == turnId);

  void _rebuildPairs(Turn t) {
    final previous = [for (final k in _pairsOf(t.id)) pairFromJson(_pairs[k]!)];
    _pairsOf(t.id).toList().forEach(_pairs.remove);
    for (final p in keepReviews(preferencePairsFor(t), previous)) {
      _pairs[p.id] = pairToJson(p);
    }
  }

  @override
  final Stream<void> remoteChanges = const Stream.empty();

  @override
  final ValueListenable<SyncStatus> syncStatus = ValueNotifier(const SyncStatus());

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
  }) async => consultationPage(_consultations.keys.map(_load), tab, cursor, limit);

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
        blindMode: consultation.blindMode,
        tags: [...consultation.tags],
        importedFrom: consultation.importedFrom,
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
  Future<void> setPinOrder(String id, double? order) async => _update(id, (c) {
    if (order != null && c.isArchived) throw StateError('An archived consultation cannot be pinned; restore it first.');
    c.pinnedOrder = order;
  });

  @override
  Future<void> setTag(String id, String tag, bool on) async => _update(id, (c) {
    c.tags.remove(tag);
    if (on) {
      c.tags
        ..add(tag)
        ..sort();
    }
  });

  @override
  Future<void> setBlindMode(String id, bool on) async => _update(id, (c) => c.blindMode = on);

  @override
  Future<void> archive(String id) async => _update(id, (c) {
    c.archivedAt ??= DateTime.now();
    c.activeSince = null;
    c.pinnedOrder = null;
  });

  @override
  Future<void> restore(String id) async => _update(id, (c) => c.archivedAt = null);

  @override
  Future<void> remove(String id) async => _update(id, (c) {
    c.removedAt ??= DateTime.now();
    c.activeSince = null;
    c.pinnedOrder = null;
  });

  @override
  Future<void> delete(String id, {bool skipTrash = false}) async {
    final c = _load(id);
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
    // An imported turn can arrive with its Distillation and Refinement.
    _rebuildPairs(c.turns.last);
  });

  @override
  Future<void> removeTurn(String consultationId, String turnId) async => _update(consultationId, (c) {
    _pairsOf(turnId).toList().forEach(_pairs.remove);
    c.turns.removeWhere((t) => t.id == turnId);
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
      ..summaryTemplateFingerprint = turn.summaryTemplateFingerprint
      ..summaryGovernance = turn.summaryGovernance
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
  Future<List<SearchHit>> search(String query, {bool includeArchived = false}) async =>
      searchConsultations(_consultations.keys.map(_load), query, includeArchived: includeArchived);

  @override
  Future<String> exportConsultations({bool includeArchived = true, bool includeSample = false}) async =>
      exportConsultationsJsonl(
        _consultations.keys.map(_load),
        includeArchived: includeArchived,
        includeSample: includeSample,
      );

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
  Future<String> exportPairs({PairStatus? status, bool includeSample = false}) async =>
      exportPairsJsonl(await listPairs(), status: status, includeSample: includeSample);
}

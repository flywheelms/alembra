/// The capture format of the Preference Store (Consultation K11): one JSON
/// document per consultation, holding one document per turn. The same format
/// is used by the client, the Knowledge Cloud's API and the JSONL export.
/// docs/PreferenceStore.md describes every field.
library;

import '../domain/models.dart';

/// The version of the format this client writes. Documents carry it, so a
/// later version can read them and migrate.
const consultationSchemaVersion = 1;

Map<String, Object?> conversationToJson(Conversation c) => {
  'schemaVersion': consultationSchemaVersion,
  'id': c.id,
  'title': c.title,
  'createdAt': _date(c.createdAt),
  'updatedAt': _date(c.updatedAt),
  'activeSince': _date(c.activeSince),
  'pinnedOrder': c.pinnedOrder,
  'archivedAt': _date(c.archivedAt),
  'removedAt': _date(c.removedAt),
  'blindMode': c.blindMode,
  'tags': c.tags,
  if (c.importedFrom case final from?)
    'importedFrom': {'name': from.name, 'email': from.email, 'sharedAt': _date(from.sharedAt)},
  'turns': [for (final t in c.turns) turnToJson(t)],
};

Conversation conversationFromJson(Map<String, Object?> j) {
  _checkVersion(j);
  return Conversation(
    id: j['id']! as String,
    title: j['title'] as String? ?? '',
    turns: [for (final t in j['turns'] as List? ?? const []) turnFromJson(_map(t))],
    createdAt: _parse(j['createdAt']),
    updatedAt: _parse(j['updatedAt']),
    activeSince: _parse(j['activeSince']),
    pinnedOrder: (j['pinnedOrder'] as num?)?.toDouble(),
    archivedAt: _parse(j['archivedAt']),
    removedAt: _parse(j['removedAt']),
    blindMode: j['blindMode'] as bool? ?? false,
    tags: [for (final t in j['tags'] as List? ?? const []) '$t'],
    importedFrom: switch (j['importedFrom']) {
      final Map<String, Object?> from => ImportSource(
        name: from['name'] as String? ?? '',
        email: from['email'] as String? ?? '',
        sharedAt: _parse(from['sharedAt']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      ),
      _ => null,
    },
  );
}

Map<String, Object?> turnToJson(Turn t) => {
  'schemaVersion': consultationSchemaVersion,
  'id': t.id,
  'prompt': t.prompt,
  'files': [
    for (final f in t.files)
      {
        'name': f.name,
        'kind': f.kind.name,
        'text': f.text,
        'image': ?f.image,
        'mimeType': ?f.mimeType,
        'pages': ?f.pages,
      },
  ],
  'createdAt': _date(t.createdAt),
  'responses': [for (final r in t.responses) responseToJson(r)],
  'summary': {
    'text': t.summary,
    'status': t.summaryStatus.name,
    'modelId': t.summaryModelId,
    'templateVersion': t.summaryTemplateVersion,
    'templateFingerprint': ?t.summaryTemplateFingerprint,
    'governance': t.summaryGovernance.name,
    'outOfDate': t.summaryOutOfDate,
    'tokens': ?t.summaryTokens,
    'promptTokens': ?t.summaryPromptTokens,
    'contextWindow': ?t.summaryContextWindow,
  },
  'refinementVersions': [for (final r in t.refinementVersions) refinementToJson(r)],
};

Turn turnFromJson(Map<String, Object?> j) {
  _checkVersion(j);
  final t = Turn(
    id: j['id']! as String,
    prompt: j['prompt']! as String,
    createdAt: _parse(j['createdAt'])!,
    responses: [for (final r in j['responses'] as List? ?? const []) responseFromJson(_map(r))],
    files: [
      for (final f in (j['files'] as List? ?? const []).map(_map))
        TurnFile(
          name: f['name']! as String,
          kind: _enum(TurnFileKind.values, f['kind'], TurnFileKind.text),
          text: f['text'] as String? ?? '',
          image: f['image'] as String?,
          mimeType: f['mimeType'] as String?,
          pages: f['pages'] as int?,
        ),
    ],
  );
  final summary = _map(j['summary'] ?? const <String, Object?>{});
  t
    ..summary = summary['text'] as String? ?? ''
    ..summaryStatus = _enum(ResponseStatus.values, summary['status'], ResponseStatus.waiting)
    ..summaryModelId = summary['modelId'] as String?
    ..summaryTemplateVersion = summary['templateVersion'] as String?
    ..summaryTemplateFingerprint = summary['templateFingerprint'] as String?
    ..summaryGovernance = _enum(Governance.values, summary['governance'], Governance.ragOnly)
    ..summaryOutOfDate = summary['outOfDate'] as bool? ?? false
    ..summaryTokens = summary['tokens'] as int?
    ..summaryPromptTokens = summary['promptTokens'] as int?
    ..summaryContextWindow = summary['contextWindow'] as int?;
  t.refinementVersions.addAll([
    for (final r in j['refinementVersions'] as List? ?? const []) refinementFromJson(_map(r)),
  ]);
  return t;
}

Map<String, Object?> responseToJson(ModelResponse r) => {
  'modelId': r.modelId,
  'blindLabel': r.blindLabel,
  'text': r.text,
  'status': r.status.name,
  'tokens': r.tokens,
  'latencyMs': r.latency?.inMilliseconds,
  'promptTokens': r.promptTokens,
  'tokensPerSecond': r.tokensPerSecond,
  'durationMs': r.duration?.inMilliseconds,
  'failure': r.failure?.name,
  'errorDetail': r.errorDetail,
  'sample': r.sample,
  'provenance': r.provenance == null ? null : provenanceToJson(r.provenance!),
};

ModelResponse responseFromJson(Map<String, Object?> j) {
  final latency = j['latencyMs'] as int?;
  final duration = j['durationMs'] as int?;
  final provenance = j['provenance'];
  return ModelResponse(modelId: j['modelId']! as String, blindLabel: j['blindLabel']! as String)
    ..text = j['text'] as String? ?? ''
    ..status = _enum(ResponseStatus.values, j['status'], ResponseStatus.waiting)
    ..tokens = j['tokens'] as int? ?? 0
    ..latency = latency == null ? null : Duration(milliseconds: latency)
    ..promptTokens = j['promptTokens'] as int?
    ..tokensPerSecond = (j['tokensPerSecond'] as num?)?.toDouble()
    ..duration = duration == null ? null : Duration(milliseconds: duration)
    ..failure = j['failure'] == null ? null : _enum(ResponseFailure.values, j['failure'], ResponseFailure.other)
    ..errorDetail = j['errorDetail'] as String?
    ..sample = j['sample'] as bool? ?? false
    ..provenance = provenance == null ? null : provenanceFromJson(_map(provenance));
}

Map<String, Object?> provenanceToJson(ResponseProvenance p) => {
  'modelName': p.modelName,
  'provider': p.provider,
  'llmType': p.llmType.name,
  'governance': p.governance.name,
  'temperature': p.temperature,
  'contextWindow': p.contextWindow,
  'providerModelId': p.providerModelId,
  'quantization': p.quantization,
};

ResponseProvenance provenanceFromJson(Map<String, Object?> j) => ResponseProvenance(
  modelName: j['modelName']! as String,
  provider: j['provider'] as String? ?? '',
  llmType: _enum(LlmType.values, j['llmType'], LlmType.frontierSaas),
  governance: _enum(Governance.values, j['governance'], Governance.ragOnly),
  temperature: (j['temperature'] as num? ?? 0).toDouble(),
  contextWindow: j['contextWindow'] as int? ?? 0,
  providerModelId: j['providerModelId'] as String?,
  quantization: j['quantization'] as String?,
);

Map<String, Object?> refinementToJson(Refinement r) => {
  'version': r.version,
  'text': r.text,
  'savedAt': _date(r.savedAt),
  'contributions': [for (final c in r.contributions) contributionToJson(c)],
};

Refinement refinementFromJson(Map<String, Object?> j) => Refinement(
  text: j['text']! as String,
  savedAt: _parse(j['savedAt'])!,
  version: j['version'] as int? ?? 1,
  contributions: [for (final c in j['contributions'] as List? ?? const []) contributionFromJson(_map(c))],
);

Map<String, Object?> contributionToJson(Contribution c) => {
  'id': c.id,
  'source': c.source.name,
  'modelId': c.modelId,
  'blindLabel': c.blindLabel,
  'text': c.text,
  'start': c.start,
  'end': c.end,
  'addedAt': _date(c.addedAt),
  'order': c.order,
  'insertedAt': c.insertedAt,
  'survivingChars': c.survivingChars,
};

Contribution contributionFromJson(Map<String, Object?> j) => Contribution(
  id: j['id']! as String,
  source: _enum(ContributionSource.values, j['source'], ContributionSource.response),
  modelId: j['modelId'] as String?,
  blindLabel: j['blindLabel'] as String?,
  text: j['text']! as String,
  start: j['start'] as int? ?? 0,
  end: j['end'] as int? ?? 0,
  addedAt: _parse(j['addedAt'])!,
  order: j['order'] as int? ?? 0,
  insertedAt: j['insertedAt'] as int? ?? 0,
  survivingChars: j['survivingChars'] as int?,
);

Map<String, Object?> pairToJson(PreferencePair p) => {
  'schemaVersion': consultationSchemaVersion,
  'id': p.id,
  'turnId': p.turnId,
  'prompt': p.prompt,
  'chosen': p.chosen,
  'source': p.source.name,
  'rejectedModelId': p.rejectedModelId,
  'rejected': p.rejected,
  'createdAt': _date(p.createdAt),
  'status': p.status.name,
  'tags': p.tags,
  'sample': p.sample,
  if (p.images.isNotEmpty) 'images': p.images,
};

PreferencePair pairFromJson(Map<String, Object?> j) {
  _checkVersion(j);
  return PreferencePair(
    id: j['id']! as String,
    turnId: j['turnId'] as String?,
    prompt: j['prompt']! as String,
    chosen: j['chosen']! as String,
    source: _enum(PairSource.values, j['source'], PairSource.refinement),
    rejectedModelId: j['rejectedModelId']! as String,
    rejected: j['rejected']! as String,
    createdAt: _parse(j['createdAt'])!,
    status: _enum(PairStatus.values, j['status'], PairStatus.pending),
    tags: [for (final t in j['tags'] as List? ?? const []) t as String],
    sample: j['sample'] as bool? ?? false,
    images: [for (final i in j['images'] as List? ?? const []) i as String],
  );
}

/// A Preference Pair as one line of the training JSONL: the common DPO
/// fields, `prompt`, `chosen` and `rejected`, and, for a turn with images,
/// `images`: data URIs in the order the prompt's `<image name="…"/>` markers
/// name them (D93), the column vision DPO trainers read.
Map<String, Object?> pairToTrainingJson(PreferencePair p) => {
  'prompt': p.prompt,
  'chosen': p.chosen,
  'rejected': p.rejected,
  if (p.images.isNotEmpty) 'images': p.images,
};

void _checkVersion(Map<String, Object?> j) {
  final v = j['schemaVersion'] as int? ?? 1;
  if (v > consultationSchemaVersion) {
    throw FormatException('This document uses format version $v; this Alembra reads up to $consultationSchemaVersion.');
  }
}

String? _date(DateTime? d) => d?.toUtc().toIso8601String();

DateTime? _parse(Object? s) => s == null ? null : DateTime.parse(s as String);

Map<String, Object?> _map(Object? o) => (o! as Map).cast<String, Object?>();

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

/// The file a shared consultation travels in (EP-016, D66, D111): one JSON
/// document, `alembra-consultation_<title>.json`, holding the consultation
/// in the capture format (consultation_json.dart) with only what the sharer
/// chose, who shared it and when, and a fingerprint of the consultation, so
/// Import can refuse a file edited after it was shared (as D110 does for
/// Distillation Configurations).
library;

import 'dart:convert';

import '../domain/fingerprint.dart';
import '../domain/models.dart';
import '../version.dart';
import 'consultation_json.dart';

/// What the file says it is.
const consultationShareFormat = 'alembra.consultation';

/// The version of the shared-file wrapper this client writes.
const consultationShareFormatVersion = 1;

/// What the sharer chose to send.
class ShareOptions {
  const ShareOptions({
    required this.turnIds,
    this.responses = true,
    this.distillations = true,
    this.refinements = true,
    this.earlierVersions = false,
    this.tags = true,
    this.blind = false,
  });

  /// The turns to share, by id. The rest are left out.
  final Set<String> turnIds;
  final bool responses;
  final bool distillations;

  /// Each chosen turn's latest Refinement, with its Contribution Record.
  final bool refinements;

  /// Also every earlier version of each Refinement.
  final bool earlierVersions;
  final bool tags;

  /// Every model's identity is replaced in the file by a synthesized name,
  /// such as `Blind contribution - A`, so the recipient cannot learn it;
  /// their Show names shows the synthesized names (D114).
  final bool blind;
}

/// The shared file for [c], with only what [options] chose, shared by
/// [sharedByName] ([sharedByEmail]) at [at].
String consultationShareFile(
  Conversation c,
  ShareOptions options, {
  required String sharedByName,
  required String sharedByEmail,
  required DateTime at,
}) {
  final numbers = <int>[];
  final turns = <Map<String, Object?>>[];
  for (final (i, t) in c.turns.indexed) {
    if (!options.turnIds.contains(t.id)) continue;
    numbers.add(i + 1);
    final j = turnToJson(t);
    if (!options.responses) j['responses'] = const [];
    if (!options.distillations) j.remove('summary');
    final versions = j['refinementVersions']! as List;
    j['refinementVersions'] = !options.refinements
        ? const []
        : options.earlierVersions
        ? versions
        : [?versions.lastOrNull];
    if (options.blind) _blind(j);
    turns.add(j);
  }
  final consultation = conversationToJson(c)
    // The sharer's own list state stays with them: the recipient's copy is
    // theirs to pin, archive and order (D80).
    ..remove('activeSince')
    ..remove('pinnedOrder')
    ..remove('archivedAt')
    ..remove('removedAt')
    ..['blindMode'] = options.blind
    ..['tags'] = options.tags ? c.tags : const <String>[]
    ..['turns'] = turns;
  return const JsonEncoder.withIndent('  ').convert({
    'format': consultationShareFormat,
    'formatVersion': consultationShareFormatVersion,
    'exportedBy': 'Alembra $alembraVersion',
    'sharedBy': {'name': sharedByName, 'email': sharedByEmail},
    'sharedAt': at.toUtc().toIso8601String(),
    // Each shared turn's number in the sharer's consultation, so a partial
    // share reads "turns 1, 2 and 4" on both sides.
    'turnNumbers': numbers,
    'included': {
      'responses': options.responses,
      'distillations': options.distillations,
      'refinements': options.refinements,
      'earlierRefinementVersions': options.refinements && options.earlierVersions,
      'tags': options.tags,
      'modelNames': options.blind ? 'blind' : 'shown',
    },
    'fingerprint': consultationShareFingerprint(consultation),
    'consultation': consultation,
  });
}

/// The fingerprint of a shared consultation's JSON: Import checks it against
/// the one recorded in the file. Not a signature (D110).
String consultationShareFingerprint(Map<String, Object?> consultation) => fnv1a(canonicalJson(consultation));

/// The synthesized name a response's model has in a blind shared file, from
/// the response's Blind Mode label: `Blind contribution - A`.
String blindContributionName(String label) => 'Blind contribution - $label';

/// What a blind shared file names the model that wrote a Distillation.
const blindDistillationModel = 'Blind Distillation Model';

/// Replaces every model identity in a turn's JSON with a synthesized one
/// (D114): each response's model id and provenance name become
/// `Blind contribution - <label>`, its provider and provider model id are
/// dropped, and so is an error detail, which can name the model. The
/// category and governance stay: governance decides what may train (D80).
/// Contributions follow their response, and the Distillation's model
/// becomes [blindDistillationModel].
void _blind(Map<String, Object?> turn) {
  final names = <String, String>{};
  for (final r in (turn['responses']! as List).cast<Map<String, Object?>>()) {
    final name = blindContributionName(r['blindLabel']! as String);
    names[r['modelId']! as String] = name;
    r['modelId'] = name;
    r['errorDetail'] = null;
    if (r['provenance'] case final Map<String, Object?> p) {
      p
        ..['modelName'] = name
        ..['provider'] = 'Blind'
        ..['providerModelId'] = null
        ..['quantization'] = null;
    }
  }
  for (final v in (turn['refinementVersions']! as List).cast<Map<String, Object?>>()) {
    for (final c in (v['contributions']! as List).cast<Map<String, Object?>>()) {
      if (c['modelId'] case final String id) {
        c['modelId'] = c['source'] == ContributionSource.summary.name
            ? blindDistillationModel
            : names[id] ?? (c['blindLabel'] is String ? blindContributionName(c['blindLabel']! as String) : null);
      }
    }
  }
  if (turn['summary'] case final Map<String, Object?> summary when summary['modelId'] != null) {
    summary['modelId'] = blindDistillationModel;
  }
}

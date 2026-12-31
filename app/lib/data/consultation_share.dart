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
    if (options.blind) blindTurnJson(j);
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
void blindTurnJson(Map<String, Object?> turn) {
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

/// Why a file cannot be imported as a consultation, with the title its
/// dialog shows.
enum ConsultationImportProblem {
  malformedJson('This file is damaged'),
  notAConsultation('This is not a shared consultation'),
  newerFormat('This file needs a newer Alembra'),
  edited('This file was changed after it was shared');

  const ConsultationImportProblem(this.title);

  final String title;
}

class ConsultationImportException extends FormatException {
  const ConsultationImportException(this.problem, String message) : super(message);

  final ConsultationImportProblem problem;
}

/// What a shared consultation file holds, read and checked by
/// [readConsultationShare].
class SharedConsultation {
  SharedConsultation({
    required this.consultation,
    required this.sharedByName,
    required this.sharedByEmail,
    required this.sharedAt,
    required this.turnNumbers,
    required this.blind,
  });

  final Conversation consultation;
  final String sharedByName;
  final String sharedByEmail;
  final DateTime? sharedAt;

  /// Each turn's number in the sharer's consultation.
  final List<int> turnNumbers;

  /// Shared blind: its models carry synthesized names only (D114).
  final bool blind;

  Iterable<Turn> get turns => consultation.turns;
  int get responses => turns.fold(0, (n, t) => n + t.responses.length);
  int get distillations => turns.where((t) => t.summary.trim().isNotEmpty).length;
  int get refinements => turns.where((t) => t.refinement != null).length;
  List<String> get tags => consultation.tags;

  /// The names of the models that answered, in the order they first answer:
  /// their provenance names, which are synthesized in a blind file.
  List<String> get modelNames => [
    ...{
      for (final t in turns)
        for (final r in t.responses) r.provenance?.modelName ?? r.modelId,
    },
  ];
}

/// Reads and checks a shared consultation file. Throws a
/// [ConsultationImportException] for a damaged file, one that is not a shared
/// consultation, one from a newer format, or one changed after it was shared
/// (its fingerprint no longer matches; D110).
SharedConsultation readConsultationShare(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const ConsultationImportException(
      ConsultationImportProblem.malformedJson,
      'It is not well-formed JSON: it may have been cut off while it was copied or downloaded. '
      'Ask for the file again.',
    );
  }
  if (decoded is! Map<String, Object?> ||
      decoded['format'] != consultationShareFormat ||
      decoded['consultation'] is! Map<String, Object?>) {
    throw const ConsultationImportException(
      ConsultationImportProblem.notAConsultation,
      'Alembra imports consultations shared from Alembra: files named alembra-consultation_….json.',
    );
  }
  final version = decoded['formatVersion'];
  if (version is int && version > consultationShareFormatVersion) {
    throw ConsultationImportException(
      ConsultationImportProblem.newerFormat,
      'It uses format version $version; this Alembra reads up to version $consultationShareFormatVersion. '
      'Update Alembra, then import it again.',
    );
  }
  final consultation = decoded['consultation']! as Map<String, Object?>;
  if (decoded['fingerprint'] != consultationShareFingerprint(consultation)) {
    throw const ConsultationImportException(
      ConsultationImportProblem.edited,
      'Its contents no longer match the fingerprint recorded when it was shared. Alembra imports only files '
      'exactly as Alembra shared them. Ask for the file to be shared again.',
    );
  }
  final Conversation c;
  try {
    c = conversationFromJson(consultation);
  } on Object {
    throw const ConsultationImportException(
      ConsultationImportProblem.notAConsultation,
      'Its consultation could not be read.',
    );
  }
  final by = decoded['sharedBy'];
  final included = decoded['included'];
  return SharedConsultation(
    consultation: c,
    sharedByName: by is Map ? '${by['name'] ?? ''}' : '',
    sharedByEmail: by is Map ? '${by['email'] ?? ''}' : '',
    sharedAt: DateTime.tryParse('${decoded['sharedAt']}'),
    turnNumbers: [
      for (final n in decoded['turnNumbers'] as List? ?? const [])
        if (n is int) n,
    ],
    blind: included is Map && included['modelNames'] == 'blind',
  );
}

/// [shared] as the importer's own consultation (D80, D115): named [name],
/// with only what they chose, its models blind when they chose it (D114),
/// marked as imported from its sharer, and with new ids from [newId], so it
/// never collides with a consultation already here. It opens in Active,
/// started [at]; its turns keep their own times.
///
/// A turn whose Distillation is left out has none: with responses, its
/// Distillation tab offers to distill them with the importer's own model.
Conversation importedConsultation(
  SharedConsultation shared, {
  required String name,
  bool responses = true,
  bool distillations = true,
  bool refinements = true,
  bool tags = true,
  bool blind = false,
  required String Function(String prefix) newId,
  required DateTime at,
}) {
  final source = shared.consultation;
  final turns = <Map<String, Object?>>[];
  for (final t in source.turns) {
    final j = turnToJson(t)..['id'] = newId('t');
    if (!responses) j['responses'] = const [];
    if (!distillations) {
      // Waiting, with responses, so the turn offers Distill now; with none,
      // there is nothing to distill.
      j['summary'] = {'text': '', 'status': (j['responses']! as List).isEmpty ? 'done' : 'waiting'};
    }
    if (!refinements) j['refinementVersions'] = const [];
    if (blind && !shared.blind) blindTurnJson(j);
    turns.add(j);
  }
  return conversationFromJson({
    ...conversationToJson(source),
    'id': newId('c'),
    'title': name.trim(),
    'createdAt': at.toUtc().toIso8601String(),
    'updatedAt': at.toUtc().toIso8601String(),
    'activeSince': at.toUtc().toIso8601String(),
    'pinnedOrder': null,
    'archivedAt': null,
    'removedAt': null,
    'blindMode': blind || shared.blind || source.blindMode,
    'tags': tags ? source.tags : const <String>[],
    'importedFrom': ImportSource(
      name: shared.sharedByName,
      email: shared.sharedByEmail,
      sharedAt: shared.sharedAt ?? at,
    ).toJson(),
    'turns': turns,
  });
}

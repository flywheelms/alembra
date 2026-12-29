/// Records (G2, docs/GoogleDrive.md, Records): every change is one small
/// record, written once and never edited. Its body uses the capture format
/// (`consultation_json.dart`); the record adds only the envelope.
library;

/// The version of the record envelope this client writes. A record with a
/// higher version is kept but not folded.
const recordSchemaVersion = 1;

/// The kinds of record, and what each body holds.
abstract final class RecordKind {
  /// `{createdAt}`: kept once.
  static const consultationCreated = 'consultation.created';

  /// `{tag, on}`: a tag added (`on`) or removed. The latest wins, per tag, so
  /// tags added on two devices are both kept.
  static const consultationTagged = 'consultation.tagged';

  /// `{field, value}`, one of [consultationFields]: the latest wins, per field.
  static const consultationSet = 'consultation.set';

  /// `{}`: the consultation is deleted permanently. Written to `tombstones/`.
  static const consultationDeleted = 'consultation.deleted';

  /// `{turn}`: the turn as sent, in the capture format.
  static const turnAppended = 'turn.appended';

  /// `{turnId}`: the turn was stopped before its Distillation finished, or
  /// deleted. It leaves the consultation, every record about it is erased
  /// along with its Drive file, and later records about it are dropped (D97).
  static const turnRemoved = 'turn.removed';

  /// `{turnId, response}`: a response's final state. Per turn and model, the
  /// latest is shown.
  static const responseRecorded = 'response.recorded';

  /// `{turnId, summary}`: the latest is shown.
  static const summaryRecorded = 'summary.recorded';

  /// `{turnId, refinement}`: kept as versions; the latest is current.
  static const refinementSaved = 'refinement.saved';

  /// `{turnId}`: hides every version older than itself.
  static const refinementDeleted = 'refinement.deleted';

  /// `{pairId, status, tags}`: the latest wins.
  static const pairReviewed = 'pair.reviewed';

  /// `{pairId}`: hides the pair, unless a newer Refinement version brings it back.
  static const pairDeleted = 'pair.deleted';

  static const consultationFields = {'title', 'activeSince', 'pinnedOrder', 'archivedAt', 'removedAt', 'blindMode'};
}

class SyncRecord {
  const SyncRecord({
    required this.recordId,
    required this.kind,
    required this.replica,
    required this.at,
    required this.body,
    this.consultationId,
    this.device,
    this.schemaVersion = recordSchemaVersion,
  });

  factory SyncRecord.fromJson(Map<String, Object?> j) => SyncRecord(
    schemaVersion: j['schemaVersion'] as int? ?? 1,
    recordId: j['recordId']! as String,
    kind: j['kind']! as String,
    consultationId: j['consultationId'] as String?,
    replica: j['replica'] as String? ?? '',
    device: j['device'] as String?,
    at: DateTime.parse(j['at']! as String),
    body: (j['body'] as Map?)?.cast<String, Object?>() ?? const {},
  );

  final int schemaVersion;

  /// A hybrid logical clock reading ([Hlc]): sorting record ids sorts the
  /// records in causal order.
  final String recordId;
  final String kind;
  final String? consultationId;

  /// The replica that made it, and the device's name, such as `Chrome on Linux`.
  final String replica;
  final String? device;

  /// When it was made, by that device's clock. For display only: the order
  /// comes from [recordId].
  final DateTime at;
  final Map<String, Object?> body;

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'recordId': recordId,
    'kind': kind,
    'consultationId': consultationId,
    'replica': replica,
    'device': device,
    'at': at.toUtc().toIso8601String(),
    'body': body,
  };

  /// A readable file name, such as `2026-12-23T10-15-02Z_refinement-saved_r7f3k2-0000.json`.
  String get fileName {
    final stamp = at.toUtc().toIso8601String().split('.').first.replaceAll(':', '-');
    final tail = recordId.split('-');
    return '${stamp}Z_${kind.replaceAll('.', '-')}_${tail.last}-${tail[1]}.json';
  }
}

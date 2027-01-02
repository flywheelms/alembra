/// The Firestore documents that hold Alembra's configuration data
/// (docs/FirestoreSchema.md). The mock store and the real Firestore adapter
/// both read and write these shapes, so UI sign-off on the mock also signs off
/// the data model.
library;

import '../domain/models.dart';

/// Document and collection paths. `uid` is the signed-in user's id.
abstract final class FirestorePaths {
  /// App-wide settings: one document per user.
  static String settings(String uid) => 'users/$uid/settings/app';

  /// The Model Library: one document per model, keyed by model id.
  static String roster(String uid) => 'users/$uid/roster';

  static String rosterModel(String uid, String modelId) => '${roster(uid)}/$modelId';
}

/// Field names. `LLM_type` keeps the spelling used across the product docs.
abstract final class RosterFields {
  static const name = 'name';
  static const provider = 'provider';
  static const llmType = 'LLM_type';
  static const governance = 'governance';
  static const temperature = 'temperature';
  static const contextWindow = 'contextWindow';
  static const contextWindowChosen = 'contextWindowChosen';
  static const systemPrompt = 'systemPrompt';
  static const quantization = 'quantization';
  static const vramGb = 'vramGb';
  static const inRosterBar = 'inRosterBar';
  static const active = 'active';
  static const costPer1kTokens = 'costPer1kTokens';
  static const trainingMode = 'trainingMode';
  static const trainingSchedule = 'trainingSchedule';
  static const trainingTags = 'trainingTags';
  static const lastTrainingRun = 'lastTrainingRun';
  static const trainedPairs = 'trainedPairs';

  // On Device Knowledge Cloud only; null for other categories.
  static const source = 'source';
  static const providerModelId = 'providerModelId';
  static const fileSizeBytes = 'fileSizeBytes';
  static const license = 'license';
  static const keepAlive = 'keepAlive';
  static const deviceId = 'deviceId';
  static const deviceName = 'deviceName';

  // OpenRouter Models only; false for other categories.
  static const openWeight = 'openWeight';
  static const promptPrice = 'promptPrice';
  static const completionPrice = 'completionPrice';

  /// Sort key: the roster is read with `orderBy('order')`.
  static const order = 'order';
}

/// A Model Library entry as a Firestore document. The id is the document id,
/// not a field. Connection health is runtime state and is not stored.
Map<String, Object?> rosterModelToDoc(RosterModel m, {required int order}) => {
  RosterFields.name: m.name,
  RosterFields.provider: m.provider,
  RosterFields.llmType: m.llmType.name,
  RosterFields.governance: m.governance.name,
  RosterFields.temperature: m.temperature,
  RosterFields.contextWindow: m.contextWindow,
  RosterFields.contextWindowChosen: m.contextWindowChosen,
  RosterFields.systemPrompt: m.systemPrompt,
  RosterFields.quantization: m.quantization,
  RosterFields.vramGb: m.vramGb,
  RosterFields.inRosterBar: m.inRosterBar,
  RosterFields.active: m.active,
  RosterFields.costPer1kTokens: m.costPer1kTokens,
  RosterFields.trainingMode: m.trainingMode.name,
  RosterFields.trainingSchedule: m.trainingSchedule.toJson(),
  RosterFields.trainingTags: [...m.trainingTags],
  RosterFields.lastTrainingRun: m.lastTrainingRun?.toJson(),
  RosterFields.trainedPairs: (m.trainedPairKeys.toList()..sort()),
  RosterFields.source: m.source?.name,
  RosterFields.providerModelId: m.providerModelId,
  RosterFields.fileSizeBytes: m.fileSizeBytes,
  RosterFields.license: m.license,
  RosterFields.keepAlive: m.keepAlive,
  RosterFields.deviceId: m.deviceId,
  RosterFields.deviceName: m.deviceName,
  RosterFields.openWeight: m.openWeight,
  RosterFields.promptPrice: m.promptPrice,
  RosterFields.completionPrice: m.completionPrice,
  RosterFields.order: order,
};

RosterModel rosterModelFromDoc(String id, Map<String, Object?> d) {
  final llmType = LlmType.values.byName(d[RosterFields.llmType]! as String);
  final onDevice = llmType == LlmType.onDevice;
  final source = d[RosterFields.source] as String?;
  return RosterModel(
    id: id,
    name: d[RosterFields.name]! as String,
    provider: d[RosterFields.provider]! as String,
    llmType: llmType,
    governance: Governance.values.byName(d[RosterFields.governance]! as String),
    temperature: (d[RosterFields.temperature]! as num).toDouble(),
    contextWindow: d[RosterFields.contextWindow]! as int,
    contextWindowChosen: d[RosterFields.contextWindowChosen] == true,
    systemPrompt: d[RosterFields.systemPrompt]! as String,
    quantization: d[RosterFields.quantization] as String?,
    vramGb: (d[RosterFields.vramGb] as num?)?.toDouble(),
    inRosterBar: d[RosterFields.inRosterBar]! as bool,
    active: d[RosterFields.active]! as bool,
    costPer1kTokens: (d[RosterFields.costPer1kTokens]! as num).toDouble(),
    health: HealthStatus.unknown,
    // A missing or unknown training mode reads as not training.
    trainingMode:
        TrainingMode.values.where((t) => t.name == d[RosterFields.trainingMode]).firstOrNull ?? TrainingMode.off,
    trainingSchedule: switch (d[RosterFields.trainingSchedule]) {
      final Map<String, Object?> j => RecurrenceRule.fromJson(j, now: DateTime.now()),
      final Map j => RecurrenceRule.fromJson(j.cast<String, Object?>(), now: DateTime.now()),
      _ => null,
    },
    trainingTags: [for (final t in (d[RosterFields.trainingTags] as List?) ?? const []) '$t'],
    lastTrainingRun: TrainingRun.fromJson(d[RosterFields.lastTrainingRun]),
    trainedPairKeys: {for (final k in (d[RosterFields.trainedPairs] as List?) ?? const []) '$k'},
    // On Device fields are missing in documents written before step A1: an On
    // Device model then reads as imported from Ollama, kept loaded for Ollama's
    // default time, on an unrecorded device (claimed by the first device whose
    // Ollama has it).
    // A name this build doesn't know, such as one since renamed, reads as a
    // missing one: safe defaults, no migration.
    source: ModelSource.values.asNameMap()[source] ?? (onDevice ? ModelSource.imported : null),
    providerModelId: d[RosterFields.providerModelId] as String?,
    fileSizeBytes: d[RosterFields.fileSizeBytes] as int?,
    license: d[RosterFields.license] as String?,
    keepAlive: d[RosterFields.keepAlive] as String?,
    deviceId: d[RosterFields.deviceId] as String?,
    deviceName: d[RosterFields.deviceName] as String?,
    // Missing in documents written before it was recorded: a frontier model.
    openWeight: llmType == LlmType.frontierSaas && d[RosterFields.openWeight] == true,
    promptPrice: (d[RosterFields.promptPrice] as num?)?.toDouble(),
    completionPrice: (d[RosterFields.completionPrice] as num?)?.toDouble(),
  );
}

/// App-wide settings as a Firestore document. There is one Alembra, so there
/// is no product or edition field; a `product` field left by an older client
/// is ignored.
Map<String, Object?> appConfigToDoc(AppConfig c) => {
  'isDataSteward': c.isDataSteward,
  'gatewayUrl': c.gatewayUrl,
  'blindModeDefault': c.blindModeDefault,
  'keybindings': c.keybindings,
  'zoomLevel': c.zoomLevel,
  'voiceInputSeconds': c.voiceInputSeconds,
  'localModelGatewayUrl': c.localModelGatewayUrl,
  'cloudBudget': c.cloudBudget,
  'distillationModelId': c.distillationModelId,
  'skipTrashOnDelete': c.skipTrashOnDelete,
  'wipeLocalCopyOnSignOut': c.wipeLocalCopyOnSignOut,
  'gettingStartedDismissed': c.gettingStartedDismissed,
  'distillation': c.distillation.toJson(),
};

AppConfig appConfigFromDoc(Map<String, Object?> d) => AppConfig(
  isDataSteward: d['isDataSteward']! as bool,
  gatewayUrl: d['gatewayUrl']! as String,
  blindModeDefault: d['blindModeDefault']! as bool,
  keybindings: {
    for (final e in (d['keybindings']! as Map).entries) e.key as String: List<String>.from(e.value as List),
  },
  zoomLevel: d['zoomLevel']! as int,
  // Missing in documents written before voice input (D39).
  voiceInputSeconds: d['voiceInputSeconds'] as int? ?? AppConfig.defaultVoiceInputSeconds,
  // Missing in documents written before the Local Model Gateway (G1);
  // named deviceGatewayUrl before it was renamed.
  localModelGatewayUrl:
      d['localModelGatewayUrl'] as String? ?? d['deviceGatewayUrl'] as String? ?? AppConfig.defaultLocalModelGatewayUrl,
  // Missing in documents written before the cloud budget, and when none is set.
  cloudBudget: (d['cloudBudget'] as num?)?.toDouble(),
  // Missing in documents written before D67; the Distillation settings saved
  // before D70 are read as version N.0.
  distillationModelId: d['distillationModelId'] as String?,
  // Missing in documents written before D72.
  skipTrashOnDelete: d['skipTrashOnDelete'] as bool? ?? false,
  // Missing in documents written before D74.
  wipeLocalCopyOnSignOut: d['wipeLocalCopyOnSignOut'] as bool? ?? false,
  // Missing until Don't show this again is chosen in Getting started.
  gettingStartedDismissed: d['gettingStartedDismissed'] as bool? ?? false,
  distillation: DistillationConfiguration.fromJson(d['distillation'] as Map?),
);

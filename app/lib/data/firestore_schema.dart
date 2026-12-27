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

  /// The Model Inventory: one document per model, keyed by model id.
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
  static const systemPrompt = 'systemPrompt';
  static const quantization = 'quantization';
  static const vramGb = 'vramGb';
  static const inRosterBar = 'inRosterBar';
  static const active = 'active';
  static const costPer1kTokens = 'costPer1kTokens';
  static const trainingMode = 'trainingMode';
  static const batchSchedule = 'batchSchedule';

  // On Device Knowledge Cloud only; null for other categories.
  static const source = 'source';
  static const providerModelId = 'providerModelId';
  static const fileSizeBytes = 'fileSizeBytes';
  static const license = 'license';
  static const keepAlive = 'keepAlive';
  static const deviceId = 'deviceId';
  static const deviceName = 'deviceName';

  /// Sort key: the roster is read with `orderBy('order')`.
  static const order = 'order';
}

/// A Model Inventory entry as a Firestore document. The id is the document id,
/// not a field. Connection health is runtime state and is not stored.
Map<String, Object?> rosterModelToDoc(RosterModel m, {required int order}) => {
  RosterFields.name: m.name,
  RosterFields.provider: m.provider,
  RosterFields.llmType: m.llmType.name,
  RosterFields.governance: m.governance.name,
  RosterFields.temperature: m.temperature,
  RosterFields.contextWindow: m.contextWindow,
  RosterFields.systemPrompt: m.systemPrompt,
  RosterFields.quantization: m.quantization,
  RosterFields.vramGb: m.vramGb,
  RosterFields.inRosterBar: m.inRosterBar,
  RosterFields.active: m.active,
  RosterFields.costPer1kTokens: m.costPer1kTokens,
  RosterFields.trainingMode: m.trainingMode.name,
  RosterFields.batchSchedule: m.batchSchedule.name,
  RosterFields.source: m.source?.name,
  RosterFields.providerModelId: m.providerModelId,
  RosterFields.fileSizeBytes: m.fileSizeBytes,
  RosterFields.license: m.license,
  RosterFields.keepAlive: m.keepAlive,
  RosterFields.deviceId: m.deviceId,
  RosterFields.deviceName: m.deviceName,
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
    systemPrompt: d[RosterFields.systemPrompt]! as String,
    quantization: d[RosterFields.quantization] as String?,
    vramGb: (d[RosterFields.vramGb] as num?)?.toDouble(),
    inRosterBar: d[RosterFields.inRosterBar]! as bool,
    active: d[RosterFields.active]! as bool,
    costPer1kTokens: (d[RosterFields.costPer1kTokens]! as num).toDouble(),
    health: HealthStatus.unknown,
    // Documents written before training modes default to not training.
    trainingMode: TrainingMode.values.byName(d[RosterFields.trainingMode] as String? ?? TrainingMode.off.name),
    batchSchedule: BatchSchedule.values.byName(d[RosterFields.batchSchedule] as String? ?? BatchSchedule.nightly.name),
    // On Device fields are missing in documents written before step A1: an On
    // Device model then reads as imported from Ollama, kept loaded for Ollama's
    // default time, on an unrecorded device (which counts as this device).
    source: source != null ? ModelSource.values.byName(source) : (onDevice ? ModelSource.imported : null),
    providerModelId: d[RosterFields.providerModelId] as String?,
    fileSizeBytes: d[RosterFields.fileSizeBytes] as int?,
    license: d[RosterFields.license] as String?,
    keepAlive: d[RosterFields.keepAlive] as String?,
    deviceId: d[RosterFields.deviceId] as String?,
    deviceName: d[RosterFields.deviceName] as String?,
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
  'distillation': {
    'instructions': c.distillation.instructions,
    'temperature': c.distillation.temperature,
    'version': c.distillation.version,
  },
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
  // Both missing in documents written before the Distillation Model could be
  // any model (D67).
  distillationModelId: d['distillationModelId'] as String?,
  distillation: switch (d['distillation']) {
    final Map<Object?, Object?> m => DistillationSettings(
      instructions: m['instructions'] as String? ?? DistillationSettings.defaultInstructions,
      temperature: (m['temperature'] as num?)?.toDouble() ?? DistillationSettings.defaultTemperature,
      version: m['version'] as int? ?? 1,
    ),
    _ => null,
  },
);

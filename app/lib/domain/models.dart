/// Domain model for the Alembra client.
///
/// Vocabulary follows docs/CoreLexicon.md.
library;

import 'on_device.dart';

export 'on_device.dart';

/// `LLM_type`: the model category (docs/CoreLexicon.md, Model Categories).
/// Each category has its own Roster Palette color (docs/BrandGuidelines.md,
/// section 4).
enum LlmType {
  /// Third-party hosted models (Claude, Gemini, GPT) through the user's own
  /// accounts, routed by the Gateway.
  frontierSaas,

  /// The user's own hosted LLM in their Personal Knowledge Cloud, continually
  /// trained on their Refined Winners.
  personalKnowledgeCloud,

  /// LLMs running on the user's own machine (Ollama), in their On Device
  /// Knowledge Cloud: trained LLMs that learn from Consultations, and plain
  /// open-weight models used as they are (D35, Q42). Stored as `onDevice`.
  onDevice,

  /// A hosted LLM shared by a team or organization in its Shared Knowledge
  /// Cloud, continually trained on its members' Refined Winners.
  sharedKnowledgeCloud,
}

extension LlmTypeLabel on LlmType {
  String get label => switch (this) {
    LlmType.frontierSaas => 'Frontier SaaS',
    LlmType.personalKnowledgeCloud => 'Personal Knowledge Cloud',
    LlmType.onDevice => 'On Device Knowledge Cloud',
    LlmType.sharedKnowledgeCloud => 'Shared Knowledge Cloud',
  };

  /// Whether this category is a Knowledge Cloud, which can learn from
  /// Consultations: every category but Frontier SaaS (D35).
  bool get isKnowledgeCloud => this != LlmType.frontierSaas;
}

/// Whether, and how, a Knowledge Cloud model is being trained (D36). Analytics
/// and training data are always captured, whatever the mode: training is
/// decoupled from capture, so a model can be trained later on data collected
/// before, and several models can be trained at the same time.
enum TrainingMode {
  /// Not being trained. Its Consultations are still captured.
  off,

  /// Trained continually as new Refinements arrive.
  continuous,

  /// Trained in batches on a schedule ([BatchSchedule]).
  batch,
}

extension TrainingModeLabel on TrainingMode {
  String get label => switch (this) {
    TrainingMode.off => 'Not training',
    TrainingMode.continuous => 'Continuous',
    TrainingMode.batch => 'Batch',
  };
}

/// When a model in [TrainingMode.batch] is trained.
enum BatchSchedule { nightly, weekly, whenEnoughData }

extension BatchScheduleLabel on BatchSchedule {
  String get label => switch (this) {
    BatchSchedule.nightly => 'Nightly',
    BatchSchedule.weekly => 'Weekly',
    BatchSchedule.whenEnoughData => 'When enough new data arrives',
  };
}

/// BYOM Governance: whether a model's outputs may be used for weight training.
enum Governance { trainingEligible, ragOnly }

extension GovernanceLabel on Governance {
  String get label => switch (this) {
    Governance.trainingEligible => 'Training-eligible',
    Governance.ragOnly => 'RAG-only',
  };
}

/// A model's connection, from the Gateway's checks.
enum HealthStatus {
  /// Not checked yet.
  unknown,
  checking,

  /// Online: the model answers.
  healthy,

  /// The provider or route fails, for example a bad key. A model in the Model
  /// Roster Bar stays there when it becomes unreachable.
  unreachable,

  /// The model is not running, for example not loaded or switched off. An
  /// offline model cannot be in the Model Roster.
  offline,
}

/// An entry in the Model Inventory.
class RosterModel {
  RosterModel({
    required this.id,
    required this.name,
    required this.provider,
    required this.llmType,
    this.governance = Governance.trainingEligible,
    this.temperature = 0.7,
    this.contextWindow = 8192,
    this.systemPrompt = '',
    this.quantization,
    this.vramGb,
    this.inRosterBar = false,
    this.active = false,
    this.costPer1kTokens = 0,
    this.health = HealthStatus.healthy,
    this.trainingMode = TrainingMode.off,
    this.batchSchedule = BatchSchedule.nightly,
    this.source,
    this.providerModelId,
    this.fileSizeBytes,
    this.license,
    String? keepAlive,
    this.deviceId,
    this.deviceName,
  }) : keepAlive = keepAlive ?? (llmType == LlmType.onDevice ? defaultKeepAlive : null);

  /// Ollama's own default: unload after five idle minutes.
  static const defaultKeepAlive = '5m';

  final String id;

  /// The display name; editable for On Device models (step A7).
  String name;
  final String provider;

  /// `LLM_type`: where the model runs.
  final LlmType llmType;
  Governance governance;
  double temperature;
  int contextWindow;
  String systemPrompt;
  final String? quantization;

  /// Estimated GPU memory; for an On Device model, updated when its context
  /// window changes (step A7).
  double? vramGb;

  /// Checked in the Model Inventory: shown in the Model Roster above
  /// the composer. Only a reachable model can be checked.
  bool inRosterBar;

  /// Member of the Active Roster: selected in the Model Roster, so it
  /// receives the next prompt. Only a model in the bar can be active.
  bool active;
  final double costPer1kTokens;
  HealthStatus health;

  /// Whether this model is being trained, and how (D36). Only a Knowledge
  /// Cloud model can be trained; a Frontier SaaS model is always off.
  TrainingMode trainingMode;
  BatchSchedule batchSchedule;

  /// Whether this model is being trained on captured data now.
  bool get isTraining => llmType.isKnowledgeCloud && trainingMode != TrainingMode.off;

  /// A short description of the training, such as "Batch · Nightly".
  String get trainingLabel => switch (trainingMode) {
    TrainingMode.batch => '${trainingMode.label} · ${batchSchedule.label}',
    _ => trainingMode.label,
  };

  /// When [health] was last checked (runtime state, not stored).
  DateTime? healthCheckedAt;

  // ── On Device Knowledge Cloud only; null for other categories ──────────

  /// Where the model came from.
  final ModelSource? source;

  /// The exact Ollama name, such as `gemma3:12b` or
  /// `hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M`.
  final String? providerModelId;

  /// Size on disk.
  final int? fileSizeBytes;

  /// As Hugging Face or Ollama reports it: an SPDX id when there is one.
  final String? license;

  /// Ollama `keep_alive`: how long the model stays loaded when idle, such as
  /// `5m`, `30m`, `-1` (keep loaded) or `0` (unload after each answer).
  String? keepAlive;

  /// The machine whose Ollama holds the weights (G2). Null in documents
  /// written before it was recorded, which count as this device.
  final String? deviceId;
  final String? deviceName;
}

enum ResponseStatus { waiting, streaming, done, error }

/// One model's response within a turn.
class ModelResponse {
  ModelResponse({required this.modelId, required this.blindLabel});

  final String modelId;

  /// Label shown in Blind Mode (A, B, C...).
  final String blindLabel;
  String text = '';
  ResponseStatus status = ResponseStatus.waiting;
  int tokens = 0;
  Duration? latency;
  bool winner = false;

  /// Why the response failed, when [status] is [ResponseStatus.error].
  ResponseFailure? failure;

  /// The provider's own error message, for the details.
  String? errorDetail;
}

/// The context windows a model can be set to, in tokens.
const contextWindowOptions = [4096, 8192, 32768, 128000, 200000, 1000000];

/// Why a model's response failed (step A11).
enum ResponseFailure {
  /// The model and its context window did not fit in GPU memory.
  outOfMemory,

  /// The model did not start answering in time.
  timeout,

  /// The answer did not stop cleanly: the chat template looks wrong.
  template,

  /// Anything else.
  other,
}

/// A response that failed, as the Gateway or the Local Model Gateway reports it.
class CompletionException implements Exception {
  const CompletionException(this.failure, this.message);

  final ResponseFailure failure;

  /// The provider's own message, such as Ollama's.
  final String message;

  @override
  String toString() => message;
}

/// One prompt and the responses of the Active Roster.
class Turn {
  Turn({required this.id, required this.prompt, required this.createdAt, required this.responses});

  final String id;
  final String prompt;
  final DateTime createdAt;
  final List<ModelResponse> responses;

  /// The user marked every response as unacceptable (see Q3).
  bool noneAcceptable = false;

  /// The Consultation LLM's analysis of the responses, shown in the
  /// Summary tab. Model output: never training material.
  String summary = '';
  ResponseStatus summaryStatus = ResponseStatus.waiting;

  /// The user's saved Refinement, from the Refinement tab, or null. Only a
  /// Refined Winner is training material (D28).
  Refinement? refinement;
}

extension TurnTraining on Turn {
  /// The Winner the saved Refinement was made from, if it is still marked.
  ModelResponse? get refinedWinner {
    final r = refinement;
    if (r == null || noneAcceptable) return null;
    return responses.where((x) => x.modelId == r.baseModelId && x.winner).firstOrNull;
  }

  /// The responses the saved Refinement is paired against for DPO: the
  /// original Winner and every response that is not a Winner. A failed response
  /// is never a Loser. Empty when there is no Refinement or its Winner is no
  /// longer marked, so an unrefined Winner produces no training record.
  List<ModelResponse> get refinementLosers {
    final base = refinedWinner;
    if (base == null) return const [];
    return [
      base,
      for (final x in responses)
        if (!x.winner && x.status != ResponseStatus.error) x,
    ];
  }
}

/// Elements the user picked from the best answers, refined with their own
/// knowledge and judgment: a Refined Winner. One
/// per turn (Q38). For now any edit qualifies (Q37).
class Refinement {
  Refinement({required this.text, required this.baseModelId, required this.savedAt});

  final String text;

  /// The model whose Winner the user refined: the "original Winner".
  final String baseModelId;
  final DateTime savedAt;
}

/// A conversation: a sequence of Roster Consultation turns.
class Conversation {
  Conversation({required this.id, required this.title, required this.turns});

  final String id;

  /// The description the user gave it, or the first prompt's opening words.
  /// Empty until either: Panel 3 then shows it as a text box.
  String title;
  final List<Turn> turns;

  /// What lists show: [title], or "New consultation" while it has none.
  String get displayTitle => title.trim().isEmpty ? newConversationTitle : title;

  static const newConversationTitle = 'New consultation';
}

enum PairStatus { pending, approved, excluded }

/// A DPO Preference Pair `(prompt, refined winner, loser)`. The chosen side is
/// always a Refined Winner: a selected answer is never training material
/// without the user's edit (D28). The rejected side is the original Winner
/// (when [loserModelId] equals [winnerModelId]) or another response.
class PreferencePair {
  PreferencePair({
    required this.id,
    required this.prompt,
    required this.winnerModelId,
    required this.winner,
    required this.loserModelId,
    required this.loser,
    required this.createdAt,
    this.turnId,
    this.status = PairStatus.pending,
    List<String>? tags,
  }) : tags = tags ?? [];

  final String id;

  /// The consultation turn this pair came from, if any.
  final String? turnId;
  final String prompt;

  /// The model whose Winner the user refined.
  final String winnerModelId;

  /// The Refined Winner's text: the user's own version.
  final String winner;
  final String loserModelId;
  final String loser;
  final DateTime createdAt;
  PairStatus status;
  final List<String> tags;
}

/// A trained model checkpoint.
class Checkpoint {
  Checkpoint({
    required this.version,
    required this.baseModel,
    required this.createdAt,
    required this.pairCount,
    required this.evalScore,
    required this.passedGate,
    this.active = false,
  });

  final String version;
  final String baseModel;
  final DateTime createdAt;
  final int pairCount;
  final double evalScore;
  final bool passedGate;
  bool active;
}

enum MemorySourceKind { consultations, geminiTakeout, claudeExport, documents }

/// A source indexed into Long-Term Memory.
class MemorySource {
  MemorySource({
    required this.id,
    required this.name,
    required this.kind,
    required this.items,
    required this.lastIndexed,
    this.enabled = true,
  });

  final String id;
  final String name;
  final MemorySourceKind kind;
  final int items;
  final DateTime lastIndexed;
  bool enabled;
}

/// A newly released open-weight base model available for Re-Hydration.
class BaseModelRelease {
  BaseModelRelease({required this.name, required this.parameters, required this.vramGb, required this.released});

  final String name;
  final String parameters;
  final double vramGb;
  final DateTime released;
}

enum StewardDecision { pending, approved, rejected }

/// A Preference Pair submitted by a Shared Knowledge Cloud member for Data
/// Steward review (a proposed guardrail, Q35).
class StewardItem {
  StewardItem({
    required this.id,
    required this.submitter,
    required this.role,
    required this.prompt,
    required this.winner,
    required this.redactions,
    this.decision = StewardDecision.pending,
  });

  final String id;
  final String submitter;
  final String role;
  final String prompt;
  final String winner;

  /// Substrings that automated PII/entity redaction would remove.
  final List<String> redactions;
  StewardDecision decision;
}

/// App-wide configuration (stored in Firestore in the real app).
class AppConfig {
  AppConfig({
    this.isDataSteward = false,
    this.gatewayUrl = 'http://localhost:4000',
    this.blindModeDefault = false,
    this.keybindings = const {},
    this.zoomLevel = 0,
    this.voiceInputSeconds = defaultVoiceInputSeconds,
    this.localModelGatewayUrl = defaultLocalModelGatewayUrl,
  });

  static const defaultVoiceInputSeconds = 10;

  /// Where the Local Model Gateway listens on the user's machine (G1).
  static const defaultLocalModelGatewayUrl = 'http://127.0.0.1:4001';

  /// Choices for [voiceInputSeconds] in Settings.
  static const voiceInputChoices = [5, 10, 15, 20, 30, 60];

  /// The user reviews a Shared Knowledge Cloud's Preference Pairs (a proposed
  /// guardrail, Q35).
  bool isDataSteward;
  String gatewayUrl;
  bool blindModeDefault;

  /// The user's keyboard shortcut changes: shortcut name to keys in VS Code
  /// `keybindings.json` format. Shortcuts not listed keep their defaults.
  Map<String, List<String>> keybindings;

  /// Window zoom in steps of 10%: 0 is 100%, 2 is 120%, -2 is 80% (VS Code window.zoomLevel).
  int zoomLevel;

  /// Voice input in the prompt composer turns off after this many seconds (D39).
  int voiceInputSeconds;

  /// The Local Model Gateway on the user's machine, which serves On Device
  /// Knowledge Cloud models (G1). Empty means none.
  String localModelGatewayUrl;

  AppConfig copy() => AppConfig(
    isDataSteward: isDataSteward,
    gatewayUrl: gatewayUrl,
    blindModeDefault: blindModeDefault,
    keybindings: {for (final e in keybindings.entries) e.key: List.of(e.value)},
    zoomLevel: zoomLevel,
    voiceInputSeconds: voiceInputSeconds,
    localModelGatewayUrl: localModelGatewayUrl,
  );
}

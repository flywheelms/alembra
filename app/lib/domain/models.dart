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
  /// Third-party hosted models (Claude, Gemini, GPT, Muse) through the user's own
  /// accounts, routed by the Gateway.
  frontierSaas,

  /// The user's own hosted LLM in their Personal Knowledge Cloud, continually
  /// trained on their Refinements.
  personalKnowledgeCloud,

  /// LLMs running on the user's own GPU workstation (Ollama), in their On Device
  /// Knowledge Cloud: trained LLMs that learn from Consultations, and plain
  /// open-weight models used as they are (D35, Q42). Stored as `onDevice`.
  onDevice,

  /// A hosted LLM shared by a team or organization in its Shared Knowledge
  /// Cloud, continually trained on its members' Refinements.
  sharedKnowledgeCloud,
}

extension LlmTypeLabel on LlmType {
  String get label => switch (this) {
    LlmType.frontierSaas => 'Frontier Models',
    LlmType.personalKnowledgeCloud => 'Personal Knowledge Cloud',
    LlmType.onDevice => 'On Device Knowledge Cloud',
    LlmType.sharedKnowledgeCloud => 'Shared Knowledge Cloud',
  };

  /// Whether this category is a Knowledge Cloud, which can learn from
  /// Consultations: every category but Frontier Models (D35).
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
  /// Cloud model can be trained; a Frontier Model is always off.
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

  /// Tokens in the answer: Ollama's count when the model reports one,
  /// otherwise the number of streamed pieces.
  int tokens = 0;

  /// Time to the first token, measured by the client from when the prompt
  /// was sent, so it includes loading the model.
  Duration? latency;

  /// Tokens in the conversation the model read, when the model reports it.
  int? promptTokens;

  /// Generation speed, when the model reports it.
  double? tokensPerSecond;

  /// The whole answer's time as the model reports it, loading included.
  Duration? duration;

  /// Why the response failed, when [status] is [ResponseStatus.error].
  ResponseFailure? failure;

  /// The provider's own error message, for the details.
  String? errorDetail;

  /// Which model answered, and with which settings, as they were when the
  /// prompt was sent (Consultation K11). The model can be renamed or removed
  /// later; the response keeps this. Null only for responses captured before
  /// provenance was recorded.
  ResponseProvenance? provenance;

  /// Sample text from the review build's mock Gateway, not a real model's
  /// answer (Consultation K10). A sample response is never training material.
  bool sample = false;
}

/// A model and its settings as they were when it answered (Consultation K11).
class ResponseProvenance {
  const ResponseProvenance({
    required this.modelName,
    required this.provider,
    required this.llmType,
    required this.governance,
    required this.temperature,
    required this.contextWindow,
    this.providerModelId,
    this.quantization,
  });

  ResponseProvenance.of(RosterModel m)
    : this(
        modelName: m.name,
        provider: m.provider,
        llmType: m.llmType,
        governance: m.governance,
        temperature: m.temperature,
        contextWindow: m.contextWindow,
        providerModelId: m.providerModelId,
        quantization: m.quantization,
      );

  final String modelName;
  final String provider;
  final LlmType llmType;
  final Governance governance;
  final double temperature;
  final int contextWindow;

  /// On Device models: the exact Ollama name.
  final String? providerModelId;
  final String? quantization;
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

/// One piece of a streamed answer ([GatewayClient.streamCompletion]).
sealed class CompletionEvent {
  const CompletionEvent();
}

/// More of the answer's text.
final class CompletionText extends CompletionEvent {
  const CompletionText(this.text);

  final String text;

  @override
  bool operator ==(Object other) => other is CompletionText && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'CompletionText($text)';
}

/// The model's own counts and timings, sent once when it finishes. Models
/// that report none send no [CompletionUsage].
final class CompletionUsage extends CompletionEvent {
  const CompletionUsage({this.promptTokens, this.tokens, this.tokensPerSecond, this.duration});

  final int? promptTokens;
  final int? tokens;
  final double? tokensPerSecond;
  final Duration? duration;

  @override
  String toString() => 'CompletionUsage(prompt: $promptTokens, tokens: $tokens, $tokensPerSecond tok/s, $duration)';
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

  /// The Distillation Model's analysis of the responses, shown in the
  /// Distillation tab. Model output: never training material.
  String summary = '';
  ResponseStatus summaryStatus = ResponseStatus.waiting;

  /// The model that wrote [summary], and the version of the prompt template
  /// it was given (Consultation K5). Null until it has run.
  /// Picked for each turn in the Distillation tab (D67), and part of the
  /// consultation's history.
  String? summaryModelId;
  String? summaryTemplateVersion;

  /// Why the Distillation failed, while [summaryStatus] is an error. Not stored.
  String? summaryError;

  /// A response arrived or was retried after the Distillation ran.
  bool summaryOutOfDate = false;

  /// Every saved version of the user's Refinement, oldest first. Only the
  /// latest is training material.
  final List<Refinement> refinementVersions = [];

  /// The latest saved Refinement, or null.
  Refinement? get refinement => refinementVersions.lastOrNull;

  /// Saves [text] as a new version of the Refinement.
  Refinement addRefinementVersion(String text, {required DateTime savedAt, List<Contribution>? contributions}) {
    final r = Refinement(
      text: text,
      savedAt: savedAt,
      version: (refinement?.version ?? 0) + 1,
      contributions: contributions,
    );
    refinementVersions.add(r);
    return r;
  }

  /// Deletes the Refinement, every version of it.
  void clearRefinement() => refinementVersions.clear();
}

/// The user's own answer to a turn, refined with their own knowledge and
/// judgment. It can build on the Distillation and on elements of any response, or
/// reference neither. One per turn; only a saved Refinement is training
/// material, and for now it qualifies unless it is identical to a response or
/// to the Distillation (Q37).
class Refinement {
  Refinement({required this.text, required this.savedAt, this.version = 1, List<Contribution>? contributions})
    : contributions = contributions ?? [];

  final String text;
  final DateTime savedAt;

  /// 1 for the first saved version, then 2, 3...
  final int version;

  /// What the user added to this version from the responses and the Distillation
  /// (the Contribution Record, Consultation K6).
  final List<Contribution> contributions;
}

/// Where a contribution to a Refinement came from.
enum ContributionSource { response, summary }

/// One element the user added to their Refinement from a response or the
/// Distillation: an entry in the Contribution Record (D31, Consultation K6).
class Contribution {
  const Contribution({
    required this.id,
    required this.source,
    required this.text,
    required this.start,
    required this.end,
    required this.addedAt,
    required this.order,
    required this.insertedAt,
    this.modelId,
    this.blindLabel,
    this.survivingChars,
  });

  final String id;
  final ContributionSource source;

  /// The response's model, or the model that wrote the Distillation.
  final String? modelId;

  /// The response's blind label; null for the Distillation.
  final String? blindLabel;

  /// The highlighted text, and where it was in its source.
  final String text;
  final int start;
  final int end;
  final DateTime addedAt;

  /// 1 for the first element added to this Refinement, then 2, 3...
  final int order;

  /// Where in the Refinement it was inserted.
  final int insertedAt;

  /// How many of its characters survive in the saved Refinement; null until
  /// computed.
  final int? survivingChars;
}

/// A conversation: a sequence of Roster Consultation turns.
class Conversation {
  Conversation({
    required this.id,
    required this.title,
    required this.turns,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.activeSince,
    this.pinnedOrder,
    this.archivedAt,
    this.blindMode = false,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? createdAt ?? DateTime.now();

  final String id;

  /// The description the user gave it, or the first prompt's opening words.
  /// Empty until either: Panel 3 then shows it as a text box.
  String title;
  final List<Turn> turns;
  final DateTime createdAt;

  /// The last time a turn, a response, the Distillation or a Refinement changed.
  DateTime updatedAt;

  /// When it was opened in the Active tab; null when closed (Consultation K8).
  DateTime? activeSince;

  /// Its place in the Pinned tab; null when not pinned.
  int? pinnedOrder;

  /// Blind Mode: model names are hidden in this consultation, its responses
  /// labeled A, B, C. Each consultation keeps its own, starting from the
  /// user's default, so revealing one reveals no other.
  bool blindMode;

  /// When it was archived; null when not. An archived consultation can be
  /// read but not continued until it is restored.
  DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  /// What lists show: [title], or "New consultation" while it has none.
  String get displayTitle => title.trim().isEmpty ? newConversationTitle : title;

  static const newConversationTitle = 'New consultation';
}

enum PairStatus { pending, approved, excluded }

/// A DPO Preference Pair `(prompt, chosen, rejected)`. The chosen side is
/// always the user's saved Refinement; the rejected side is a response that
/// finished. Model output is never the chosen side.
class PreferencePair {
  PreferencePair({
    required this.id,
    required this.prompt,
    required this.chosen,
    required this.rejectedModelId,
    required this.rejected,
    required this.createdAt,
    this.turnId,
    this.sample = false,
    this.status = PairStatus.pending,
    List<String>? tags,
  }) : tags = tags ?? [];

  final String id;

  /// The consultation turn this pair came from, if any.
  final String? turnId;
  final String prompt;

  /// The user's Refinement: their own answer.
  final String chosen;

  /// The model whose response is the rejected side.
  final String rejectedModelId;
  final String rejected;

  /// The rejected side is a sample response (Consultation K10): never
  /// training material, and left out of exports unless asked for.
  final bool sample;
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
    required this.refinement,
    required this.redactions,
    this.decision = StewardDecision.pending,
  });

  final String id;
  final String submitter;
  final String role;
  final String prompt;

  /// The member's Refinement.
  final String refinement;

  /// Substrings that automated PII/entity redaction would remove.
  final List<String> redactions;
  StewardDecision decision;
}

/// How a turn is distilled, whichever model distills it (D67). Any healthy
/// model in the Model Inventory can be the Distillation Model: the user picks
/// it for each turn in the Distillation tab, and these settings, edited on the
/// Distillation Model settings page of the Model Inventory, apply to it.
class DistillationSettings {
  DistillationSettings({
    this.instructions = defaultInstructions,
    this.temperature = defaultTemperature,
    this.version = 1,
  });

  /// The instructions sent with every Distillation: the versioned prompt
  /// template that makes any model a Distillation Model.
  static const defaultInstructions =
      'You are the Distillation Model in Alembra. Several models answered the same prompt. Each response is labeled '
      'only by a letter (A, B, C...), so you never know which model wrote it: never guess.\n\n'
      'Compare and analyze the responses, then distill the best elements of each. Write Markdown with these '
      'sections, citing responses by their letter:\n'
      '## Where they agree\n'
      '## Where they differ\n'
      '## Likely errors\n'
      '## Strongest elements\n'
      '## Draft\n'
      'The Draft merges the strongest elements into one answer for the user to refine. Never name a best response.';

  static const defaultTemperature = 0.3;

  String instructions;
  double temperature;

  /// Goes up by one each time [instructions] or [temperature] change. Each
  /// turn records the version its Distillation was made with.
  int version;

  /// The version as a turn records it, such as `v3`.
  String get versionLabel => 'v$version';

  DistillationSettings copy() =>
      DistillationSettings(instructions: instructions, temperature: temperature, version: version);

  /// The message a Distillation Model is sent: the prompt, then each response
  /// under its blind label only.
  static String request(String prompt, Map<String, String> responses) =>
      ['Prompt:\n$prompt', for (final e in responses.entries) 'Response ${e.key}:\n${e.value}'].join('\n\n');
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
    this.cloudBudget,
    this.distillationModelId,
    DistillationSettings? distillation,
  }) : distillation = distillation ?? DistillationSettings();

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

  /// What the user plans to spend on their Personal Knowledge Cloud in Google
  /// Cloud each calendar month, in US dollars. This month's cost so far is
  /// shown against it, in red once it is exceeded. Null means no budget.
  double? cloudBudget;

  /// The model last picked in the Distillation tab: new turns are distilled
  /// by it while it is healthy (D67). Each turn records its own.
  String? distillationModelId;

  /// How turns are distilled, whichever model distills them (D67).
  DistillationSettings distillation;

  AppConfig copy() => AppConfig(
    isDataSteward: isDataSteward,
    gatewayUrl: gatewayUrl,
    blindModeDefault: blindModeDefault,
    keybindings: {for (final e in keybindings.entries) e.key: List.of(e.value)},
    zoomLevel: zoomLevel,
    voiceInputSeconds: voiceInputSeconds,
    localModelGatewayUrl: localModelGatewayUrl,
    cloudBudget: cloudBudget,
    distillationModelId: distillationModelId,
    distillation: distillation.copy(),
  );
}

/// What the user's Personal Knowledge Cloud has cost in Google Cloud in the
/// current calendar month, as its Gateway reports it.
class CloudCost {
  const CloudCost({required this.monthToDate, required this.asOf});

  /// The cost so far this month, in US dollars.
  final double monthToDate;

  /// When the amount was worked out. Google's billing data lags by some
  /// hours, so the Gateway adds its own estimate of the compute used since.
  final DateTime asOf;

  /// Whether [monthToDate] is more than [budget].
  bool exceeds(double? budget) => budget != null && monthToDate > budget;
}

/// [amount] in US dollars with cents, such as `\$41.20`.
String formatDollars(double amount) => '\$${amount.toStringAsFixed(2)}';

// ── Chat and the Knowledge Cloud ─────────────────────────────────────────────

enum ChatRole { user, assistant }

/// One message of the conversation a model is sent.
class ChatMessage {
  const ChatMessage(this.role, this.content);

  final ChatRole role;
  final String content;

  @override
  bool operator ==(Object other) => other is ChatMessage && other.role == role && other.content == content;

  @override
  int get hashCode => Object.hash(role, content);

  @override
  String toString() => '${role.name}: $content';
}

/// The tabs at the top of Panel 2 (Consultation K8).
enum ConsultationTab { active, pinned, history, archived }

/// What lists of consultations show, without the turns.
class ConsultationHeader {
  const ConsultationHeader({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.turnCount,
    this.activeSince,
    this.pinnedOrder,
    this.archivedAt,
  });

  ConsultationHeader.of(Conversation c)
    : this(
        id: c.id,
        title: c.title,
        createdAt: c.createdAt,
        updatedAt: c.updatedAt,
        turnCount: c.turns.length,
        activeSince: c.activeSince,
        pinnedOrder: c.pinnedOrder,
        archivedAt: c.archivedAt,
      );

  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int turnCount;
  final DateTime? activeSince;
  final int? pinnedOrder;
  final DateTime? archivedAt;
}

/// One page of a consultation list; [nextCursor] fetches the next, and is null
/// on the last page.
class ConsultationPage {
  const ConsultationPage(this.items, {this.nextCursor});

  final List<ConsultationHeader> items;
  final String? nextCursor;
}

/// A turn that matches a search.
class SearchHit {
  const SearchHit({required this.consultationId, required this.turnId, required this.snippet});

  final String consultationId;
  final String turnId;

  /// The matching text, with some context.
  final String snippet;
}

/// Which kind of Knowledge Cloud holds the user's Preference Store.
enum KnowledgeCloudKind { onDevice, personal, shared }

/// The user's Knowledge Cloud: where its Preference Store is and what it holds.
class KnowledgeCloudInfo {
  const KnowledgeCloudInfo({
    required this.kind,
    required this.sample,
    required this.storageBytes,
    required this.consultations,
    required this.turns,
    required this.refinements,
    required this.pairs,
    this.deviceName,
    this.location,
  });

  final KnowledgeCloudKind kind;

  /// The review build's sample Preference Store, kept in memory.
  final bool sample;

  /// The machine that runs it (On Device Knowledge Cloud).
  final String? deviceName;

  /// Where the Preference Store lives, such as a file path.
  final String? location;
  final int storageBytes;
  final int consultations;
  final int turns;
  final int refinements;
  final int pairs;
}

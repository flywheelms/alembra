/// Domain model for the Alembra client.
///
/// Vocabulary follows docs/CoreLexicon.md.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'distillation.dart';
export 'distillation.dart';
import 'on_device.dart';
import 'training_pipeline.dart';

export 'on_device.dart';
export 'training_pipeline.dart';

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
    LlmType.frontierSaas => 'OpenRouter Models',
    LlmType.personalKnowledgeCloud => 'Personal Knowledge Cloud',
    LlmType.onDevice => 'On Device Knowledge Cloud',
    LlmType.sharedKnowledgeCloud => 'Shared Knowledge Cloud',
  };

  /// Whether this category is a Knowledge Cloud, which can learn from
  /// Consultations: every category but OpenRouter Models (D35).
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

  /// Trained periodically, on a schedule ([RecurrenceRule], D84).
  periodic,
}

extension TrainingModeLabel on TrainingMode {
  String get label => switch (this) {
    TrainingMode.off => 'Not training',
    TrainingMode.continuous => 'Continuous',
    TrainingMode.periodic => 'Periodic',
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

/// An entry in the Model Library.
class RosterModel {
  RosterModel({
    required this.id,
    required this.name,
    required this.provider,
    required this.llmType,
    this.governance = Governance.trainingEligible,
    this.temperature = 0.7,
    this.contextWindow = 8192,
    this.contextWindowChosen = false,
    this.systemPrompt = '',
    this.quantization,
    this.vramGb,
    this.inRosterBar = false,
    this.active = false,
    this.costPer1kTokens = 0,
    this.health = HealthStatus.healthy,
    this.trainingMode = TrainingMode.off,
    RecurrenceRule? trainingSchedule,
    List<String>? trainingTags,
    this.lastTrainingRun,
    Set<String>? trainedPairKeys,
    this.source,
    this.providerModelId,
    this.fileSizeBytes,
    this.license,
    String? keepAlive,
    this.deviceId,
    this.deviceName,
    this.openWeight = false,
    this.promptPrice,
    this.completionPrice,
  }) : keepAlive = keepAlive ?? (llmType == LlmType.onDevice ? defaultKeepAlive : null),
       trainingSchedule = trainingSchedule ?? RecurrenceRule.nightly(DateTime.now()),
       trainingTags = trainingTags ?? [],
       trainedPairKeys = trainedPairKeys ?? {};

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

  /// The user picked [contextWindow] themselves, so Alembra no longer sizes it
  /// to the GPU when the model is put to work (D90).
  bool contextWindowChosen;
  String systemPrompt;
  final String? quantization;

  /// Estimated GPU memory; for an On Device model, updated when its context
  /// window changes (step A7).
  double? vramGb;

  /// Checked in the Model Library: shown in the Model Roster above
  /// the composer. Only a reachable model can be checked.
  bool inRosterBar;

  /// Member of the Active Roster: selected in the Model Roster, so it
  /// receives the next prompt. Only a model in the bar can be active.
  bool active;
  final double costPer1kTokens;
  HealthStatus health;

  /// Whether this model is being trained, and how (D36). Only a Knowledge
  /// Cloud model can be trained; an OpenRouter Model is always off.
  TrainingMode trainingMode;

  // ── Its Training Pipeline (D84) ────────────────────────────────────────

  /// When it is trained, if [TrainingMode.periodic].
  RecurrenceRule trainingSchedule;

  /// The tags whose consultations it is trained on; empty means all data.
  List<String> trainingTags;

  /// Its last training run, if it has had one.
  TrainingRun? lastTrainingRun;

  /// The [PreferencePair.trainingKey]s of every pair it has been trained on,
  /// over all its runs (D86).
  Set<String> trainedPairKeys;

  /// Whether this model is being trained on captured data now.
  bool get isTraining => llmType.isKnowledgeCloud && trainingMode != TrainingMode.off;

  /// A short description of the training, such as "Periodic · Daily at 2:00 AM".
  String get trainingLabel => switch (trainingMode) {
    TrainingMode.periodic => '${trainingMode.label} · ${trainingSchedule.label}',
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
  /// written before it was recorded: such a model counts as this device's
  /// until the first device whose Ollama has it claims it.
  String? deviceId;
  String? deviceName;

  // ── OpenRouter Models only ─────────────────────────────────────────────

  /// An open-weight model hosted through OpenRouter, such as DeepSeek or
  /// Qwen, rather than a frontier model such as Claude or GPT: the two tabs
  /// of Manage OpenRouter Models. False for other categories, and in
  /// documents written before it was recorded.
  final bool openWeight;

  /// US dollars per token, in and out, from OpenRouter's catalog when the
  /// model was added; null when not known.
  final double? promptPrice;
  final double? completionPrice;

  /// The estimated cost of [promptTokens] in and [tokens] out, in US dollars,
  /// for an answer whose charge is not reported.
  double estimatedCost({int promptTokens = 0, int tokens = 0}) => promptPrice == null && completionPrice == null
      ? costPer1kTokens / 1000 * (promptTokens + tokens)
      : (promptPrice ?? 0) * promptTokens + (completionPrice ?? 0) * tokens;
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

/// Why a turn's Distillation failed, for the fixes its tab offers.
enum DistillationFailure {
  /// No model in the Model Library is healthy.
  noModel,

  /// No response arrived, so there is nothing to distill.
  noResponses,

  /// The responses and the output budget do not fit the model's context window.
  overflow,

  /// The model did not finish within the configured time.
  timeout,

  /// Anything else, such as an error from the model.
  other,
}

/// Always sent to a Roster model, after its own system prompt, so every
/// answer can be displayed formatted (D103).
const markdownInstruction =
    'Format your response in Markdown: use headings, lists, tables, fenced code blocks and links where they help '
    'the reader.';

/// The system prompt a Roster model is sent: its own, then
/// [markdownInstruction].
String rosterSystemPrompt(String own) => [if (own.trim().isNotEmpty) own.trim(), markdownInstruction].join('\n\n');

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
  const CompletionUsage({this.promptTokens, this.tokens, this.tokensPerSecond, this.duration, this.cost});

  final int? promptTokens;
  final int? tokens;
  final double? tokensPerSecond;
  final Duration? duration;

  /// What the answer was charged, in US dollars, when OpenRouter says so.
  final double? cost;

  @override
  String toString() =>
      'CompletionUsage(prompt: $promptTokens, tokens: $tokens, $tokensPerSecond tok/s, $duration, cost: $cost)';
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

/// A file the user added to a turn for the models to reference (D91): a text
/// file's name and contents, kept with the turn.
class TurnFile {
  const TurnFile({
    required this.name,
    this.text = '',
    this.kind = TurnFileKind.text,
    this.image,
    this.mimeType,
    this.pages,
  });

  final String name;

  /// A text file's contents, or a PDF's text; empty for an image.
  final String text;
  final TurnFileKind kind;

  /// An image's bytes, in base64 (D92).
  final String? image;

  /// An image's type, such as `image/png`.
  final String? mimeType;

  /// A PDF's page count.
  final int? pages;

  bool get isImage => kind == TurnFileKind.image;

  /// Its size in bytes: an image's, or its text's as UTF-8.
  int get size => switch (image) {
    final b64? => b64.length * 3 ~/ 4 - (b64.endsWith('==') ? 2 : (b64.endsWith('=') ? 1 : 0)),
    null => utf8.encode(text).length,
  };

  @override
  bool operator ==(Object other) =>
      other is TurnFile &&
      other.name == name &&
      other.text == text &&
      other.kind == kind &&
      other.image == image &&
      other.pages == pages;

  @override
  int get hashCode => Object.hash(name, text, kind, image, pages);
}

/// What a [TurnFile] is (D91, D92).
enum TurnFileKind {
  /// A UTF-8 text file.
  text,

  /// A PDF, kept as its text, which the Local Model Gateway reads.
  pdf,

  /// A PNG, JPEG or GIF image, which models that can see receive as an image.
  image,
}

/// [bytes] in a short form: `812 B`, `12 KB`, `1.4 MB`.
String formatBytes(int bytes) => switch (bytes) {
  < 1024 => '$bytes B',
  < 1024 * 1024 => '${(bytes / 1024).round()} KB',
  _ => '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB',
};

/// [prompt] with [files] ahead of it, as the models, the Distillation Model
/// and training see it: a text file or a PDF's text between
/// `<file name="…">` and `</file>`, and an image as `<image name="…"/>`, whose
/// pixels go only to models that can see (D92).
String promptWithFiles(String prompt, List<TurnFile> files) {
  if (files.isEmpty) return prompt;
  final blocks = [
    for (final f in files)
      f.isImage ? '<image name="${f.name}"/>' : '<file name="${f.name}">\n${f.text.trimRight()}\n</file>',
  ];
  return '${blocks.join('\n\n')}\n\n$prompt';
}

/// One prompt and the responses of the Active Roster.
class Turn {
  Turn({
    required this.id,
    required this.prompt,
    required this.createdAt,
    required this.responses,
    List<TurnFile> files = const [],
  }) : files = List.unmodifiable(files);

  final String id;
  final String prompt;

  /// The files the user added to the turn (D91), in the order added.
  final List<TurnFile> files;

  /// [prompt] with its [files]: what the models were asked.
  String get fullPrompt => promptWithFiles(prompt, files);

  /// Its images, in base64, for models that can see them (D92).
  List<String> get images => [for (final f in files) ?f.image];

  /// Its images as data URIs (`data:image/png;base64,…`), for training (D93).
  List<String> get imageDataUris => [
    for (final f in files)
      if (f.image case final b64?) 'data:${f.mimeType ?? 'image/png'};base64,$b64',
  ];
  final DateTime createdAt;
  final List<ModelResponse> responses;

  /// The Distillation Model's analysis of the responses, shown in the
  /// Distillation tab. Without a saved Refinement, its Distilled Response is
  /// the turn's training material when [summaryGovernance] allows (D81).
  String summary = '';

  /// The governance of the model that wrote [summary], recorded when it ran:
  /// a Distillation by a RAG-only model, such as an OpenRouter Model, is never
  /// training material (D81). RAG-only until it has run.
  Governance summaryGovernance = Governance.ragOnly;
  ResponseStatus summaryStatus = ResponseStatus.waiting;

  /// The model that wrote [summary], and the version of the prompt template
  /// it was given (Consultation K5). Null until it has run.
  /// Picked for each turn in the Distillation tab (D67), and part of the
  /// consultation's history.
  String? summaryModelId;

  /// The configuration version's id: `1.2` for a standard version, `C3` for
  /// a custom one (D106).
  String? summaryTemplateVersion;

  /// The fingerprint of that version's content, so an id that means other
  /// content on another device can be told apart (D106).
  String? summaryTemplateFingerprint;

  /// Why the Distillation failed, while [summaryStatus] is an error. Not stored.
  String? summaryError;

  /// What kind of failure [summaryError] is, for its fixes. Not stored.
  DistillationFailure? summaryFailure;

  /// The Distillation Configuration version picked for this turn, until it
  /// runs; null is the version new turns use (D69, D106). Not stored: the turn stores the version it
  /// used, [summaryTemplateVersion].
  String? requestedTemplateVersion;

  /// A response arrived or was retried after the Distillation ran.
  bool summaryOutOfDate = false;

  /// The Distillation's tokens, the tokens of the prompt its model read, and
  /// the context window it ran with, when the model reports them. Null until
  /// it has run, and for Distillations made before they were recorded.
  int? summaryTokens;
  int? summaryPromptTokens;
  int? summaryContextWindow;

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
/// reference neither. One per turn; a saved Refinement is the turn's training
/// material in place of its Distillation (D81), and for now it qualifies unless it is identical to a response or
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
    this.removedAt,
    this.blindMode = false,
    List<String>? tags,
    this.importedFrom,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? createdAt ?? DateTime.now(),
       tags = tags ?? [];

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

  /// Its place in the Pinned tab, a fractional order key (pins sort by it,
  /// then by id); null when not pinned. Moving a pin writes only its own key,
  /// between its new neighbours' ([PinOrder.between]), so two devices'
  /// reorders merge without moving unrelated pins.
  double? pinnedOrder;

  /// Blind Mode: model names are hidden in this consultation, its responses
  /// labeled A, B, C. Each consultation keeps its own, starting from the
  /// user's default, so revealing one reveals no other.
  bool blindMode;

  /// When it was archived; null when not. An archived consultation can be
  /// read but not continued until it is restored.
  DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  /// When it was deleted from Alembra's lists while its data was kept; null
  /// when not. It is then shown nowhere (no tab, search, quick open or recent
  /// list), but its turns, Refinements and Preference Pairs stay in the
  /// Preference Store, count as training data and are exported.
  DateTime? removedAt;

  bool get isRemoved => removedAt != null;

  /// Its tags, in alphabetical order, each kept once ([normalizeTag]). The
  /// Dataset view edits them; Panel 2 searches by them (D79).
  final List<String> tags;

  /// Who shared it, when it was imported from another Alembra user (D80);
  /// null for the user's own. Otherwise it is one of theirs like any other.
  /// Set once, when the consultation is created.
  ImportSource? importedFrom;

  /// A tag as kept: trimmed, single-spaced and lower case; empty when blank.
  static String normalizeTag(String tag) => tag.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// When its last turn was sent, or when it was created while it has none:
  /// Active and Archived list consultations newest first by this.
  DateTime get lastTurnAt => turns.fold(createdAt, (at, t) => t.createdAt.isAfter(at) ? t.createdAt : at);

  /// Newest last turn first; ties by id, so the order is the same everywhere.
  static int byLastTurn(Conversation a, Conversation b) {
    final c = b.lastTurnAt.compareTo(a.lastTurnAt);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  /// Pinned order: by [pinnedOrder], then by id, so every device agrees.
  static int byPinOrder(Conversation a, Conversation b) {
    final c = a.pinnedOrder!.compareTo(b.pinnedOrder!);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  /// What lists show: [title], or "New consultation" while it has none.
  String get displayTitle => title.trim().isEmpty ? newConversationTitle : title;

  static const newConversationTitle = 'New consultation';
}

/// Who shared an imported consultation, and when (D80, EP-016).
class ImportSource {
  const ImportSource({required this.name, required this.email, required this.sharedAt});

  final String name;
  final String email;
  final DateTime sharedAt;

  Map<String, Object?> toJson() => {'name': name, 'email': email, 'sharedAt': sharedAt.toUtc().toIso8601String()};

  static ImportSource? fromJson(Object? j) => switch (j) {
    final Map<Object?, Object?> m => ImportSource(
      name: m['name'] as String? ?? '',
      email: m['email'] as String? ?? '',
      sharedAt:
          DateTime.tryParse(m['sharedAt'] as String? ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    ),
    _ => null,
  };
}

enum PairStatus { pending, approved, excluded }

/// What a Preference Pair's chosen side is (D81).
enum PairSource {
  /// The user's saved Refinement.
  refinement,

  /// The turn's Distilled Response, when the turn has no saved Refinement.
  distillation,
}

/// A DPO Preference Pair `(prompt, chosen, rejected)`. The chosen side is the
/// user's saved Refinement or, without one, the turn's Distilled Response
/// (D81); the rejected side is a response that finished.
class PreferencePair {
  PreferencePair({
    required this.id,
    required this.prompt,
    required this.chosen,
    required this.rejectedModelId,
    required this.rejected,
    required this.createdAt,
    this.turnId,
    this.source = PairSource.refinement,
    this.sample = false,
    this.status = PairStatus.pending,
    List<String>? tags,
    this.images = const [],
  }) : tags = tags ?? [];

  final String id;

  /// The consultation turn this pair came from, if any.
  final String? turnId;
  final String prompt;

  /// The user's Refinement or, without one, the Distilled Response ([source]).
  final String chosen;

  /// Where [chosen] came from.
  final PairSource source;

  /// The model whose response is the rejected side.
  final String rejectedModelId;
  final String rejected;

  /// The turn's images as data URIs (D93): the prompt names them with
  /// `<image name="…"/>`, in the same order.
  final List<String> images;

  /// The rejected side is a sample response (Consultation K10): never
  /// training material, and left out of exports unless asked for.
  final bool sample;
  final DateTime createdAt;
  PairStatus status;
  final List<String> tags;

  /// Identifies this pair's training content: the same prompt, chosen and
  /// rejected text always give the same key, on every device and platform,
  /// and any change to them gives a new one. A Training Pipeline records the
  /// keys it has trained on (D86), so a pair is trained once, and again only
  /// when its content changes. Images count too (D93); a pair without any
  /// keeps the key it always had.
  String get trainingKey => sha256
      .convert(utf8.encode(['$prompt\u0000$chosen\u0000$rejected', ...images].join('\u0000')))
      .toString()
      .substring(0, 32);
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
    this.skipTrashOnDelete = false,
    this.wipeLocalCopyOnSignOut = false,
    this.gettingStartedDismissed = false,
    DistillationConfiguration? distillation,
  }) : distillation = distillation ?? DistillationConfiguration();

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

  /// The last model used to distil a turn in any consultation: new turns are
  /// distilled by it while it is healthy (D69). Each turn records its own.
  String? distillationModelId;

  /// A consultation deleted with its data skips Google Drive's Trash and is
  /// deleted for good at once (D72). Off by default: its folder goes to the
  /// Trash, where it can be recovered for 30 days.
  bool skipTrashOnDelete;

  /// Signing out erases this device's local copy of the Preference Store
  /// (D74). Off by default: it stays, so signing back in opens it at once.
  bool wipeLocalCopyOnSignOut;

  /// Don't show this again was chosen in Getting started, which is offered
  /// each time Alembra opens until then; Help: Getting started and About
  /// Alembra always open it.
  bool gettingStartedDismissed;

  /// The Distillation Configuration: every saved version, and the unsaved
  /// draft (D69, D70).
  DistillationConfiguration distillation;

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
    skipTrashOnDelete: skipTrashOnDelete,
    wipeLocalCopyOnSignOut: wipeLocalCopyOnSignOut,
    gettingStartedDismissed: gettingStartedDismissed,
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
  const ChatMessage(this.role, this.content, {this.images = const []});

  final ChatRole role;
  final String content;

  /// Images in base64 that come with the message, for a model that can see (D92).
  final List<String> images;

  @override
  bool operator ==(Object other) =>
      other is ChatMessage &&
      other.role == role &&
      other.content == content &&
      other.images.length == images.length &&
      Iterable.generate(images.length).every((i) => other.images[i] == images[i]);

  @override
  int get hashCode => Object.hash(role, content, images.length);

  @override
  String toString() => '${role.name}: $content';
}

/// The tabs at the top of Panel 2 (Consultation K8).
enum ConsultationTab {
  active,
  pinned,
  history,
  archived,

  /// Deleted from Alembra's lists with its data kept (D71): its data still
  /// counts as training data, so only the Dataset view lists it.
  removed,
}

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
  final double? pinnedOrder;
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

/// Fractional order keys for the Pinned tab (D77).
abstract final class PinOrder {
  /// The key for a pin added after [keys], the existing pins' keys.
  static double after(Iterable<double> keys) => keys.isEmpty ? 0 : keys.reduce(max) + 1;

  /// A key strictly between [before] and [after], either of which may be
  /// null at an end of the list; null when no such key can be told apart
  /// from them, and the pins must be numbered afresh.
  static double? between(double? before, double? after) {
    final double key;
    if (before == null && after == null) {
      key = 0;
    } else if (before == null) {
      key = after! - 1;
    } else if (after == null) {
      key = before + 1;
    } else {
      key = before + (after - before) / 2;
    }
    if ((before != null && key <= before) || (after != null && key >= after)) return null;
    return key;
  }
}

/// A hosted-model provider's key, as the Local Model Gateway reports it
/// (D124): whether it is set and accepted, never the key itself.
class ProviderKey {
  const ProviderKey({required this.id, required this.label, required this.keyUrl, this.status, this.checkedAt});

  /// `openrouter`, `anthropic`, `openai`, `google` or `mistral`.
  final String id;
  final String label;

  /// Where the provider's keys are made.
  final String keyUrl;

  /// `set` or `rejected`; null when no key is set.
  final String? status;
  final DateTime? checkedAt;

  bool get isSet => status == 'set';

  static const openRouter = 'openrouter';
}

/// Connecting OpenRouter with OAuth PKCE (D124), as the Local Model Gateway
/// reports it: `waiting`, `connected`, `failed`, `expired` or `unknown`.
class OpenRouterConnectProgress {
  const OpenRouterConnectProgress(this.status, [this.message]);

  final String status;

  /// What to tell the user when it ended without a key.
  final String? message;

  bool get waiting => status == 'waiting';
  bool get connected => status == 'connected';
}

/// How a hosted model is reached now (D124).
enum HostedRouteKind {
  /// With the user's own key for its provider, so the provider's credits pay.
  direct,

  /// With the OpenRouter key.
  openrouter,

  /// No key reaches it yet.
  none,
}

class HostedRoute {
  const HostedRoute({required this.kind, this.provider, this.model, this.note, this.reason});

  final HostedRouteKind kind;

  /// The provider whose own key could reach it, such as `anthropic`, if any.
  final String? provider;

  /// The ID it is asked by: the provider's own for [HostedRouteKind.direct],
  /// the OpenRouter ID otherwise.
  final String? model;

  /// Why a model with a provider key still goes through OpenRouter.
  final String? note;

  /// What to add when no key reaches it.
  final String? reason;
}

extension HostedModel on RosterModel {
  /// The OpenRouter ID of a hosted model the Local Model Gateway reaches
  /// (D124), such as `anthropic/claude-opus-5.6`; null for any other model.
  String? get openRouterId =>
      llmType == LlmType.frontierSaas && (providerModelId?.contains('/') ?? false) ? providerModelId : null;
}

/// How [route] reaches a model, in a few words, with [providers] naming the
/// provider whose key is used.
String hostedRouteLabel(HostedRoute route, List<ProviderKey> providers) {
  String label(String? id) => providers.where((p) => p.id == id).firstOrNull?.label ?? id ?? '';
  return switch (route.kind) {
    HostedRouteKind.direct => 'Directly, with your ${label(route.provider)} key',
    HostedRouteKind.openrouter => 'Through OpenRouter',
    HostedRouteKind.none => 'No key reaches it yet',
  };
}

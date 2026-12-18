/// Domain model for the Alembra client.
///
/// Vocabulary follows docs/CoreLexicon.md.
library;

/// `LLM_type`: where a model runs. Each type has its own Roster Palette color
/// (docs/BrandGuidelines.md, section 4).
enum LlmType {
  /// Third-party frontier models (Claude, Gemini, GPT) via LiteLLM, bring-your-own-key.
  frontier,

  /// The user's own models served from their own backend, such as the
  /// AlembraPro Gateway on a remote or cloud GPU server.
  personalCloud,

  /// Open-weight models running on the user's own machine (Ollama).
  onDevice,

  /// Team LLMs served to the whole organization by AlembraEnterprise.
  sharedCloud,
}

extension LlmTypeLabel on LlmType {
  String get label => switch (this) {
    LlmType.frontier => 'Frontier',
    LlmType.personalCloud => 'Personal Cloud',
    LlmType.onDevice => 'On Device',
    LlmType.sharedCloud => 'Shared Cloud',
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
  /// offline model cannot be in the Model Roster Bar.
  offline,
}

/// An entry in the Model Roster.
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
  });

  final String id;
  final String name;
  final String provider;

  /// `LLM_type`: where the model runs.
  final LlmType llmType;
  Governance governance;
  double temperature;
  int contextWindow;
  String systemPrompt;
  final String? quantization;
  final double? vramGb;

  /// Checked in the Model Roster panel: shown in the Model Roster Bar above
  /// the composer. Only a reachable model can be checked.
  bool inRosterBar;

  /// Member of the Active Roster: selected in the Model Roster Bar, so it
  /// receives the next prompt. Only a model in the bar can be active.
  bool active;
  final double costPer1kTokens;
  HealthStatus health;

  /// When [health] was last checked (runtime state, not stored).
  DateTime? healthCheckedAt;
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
}

/// A conversation: a sequence of Roster Consultation turns.
class Conversation {
  Conversation({required this.id, required this.title, required this.turns});

  final String id;
  String title;
  final List<Turn> turns;
}

enum PairStatus { pending, approved, excluded }

/// A `(prompt, winner, loser)` Preference Pair.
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
  final String winnerModelId;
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

/// A Preference Pair submitted by an AlembraTeam user for Data Steward review.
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

/// Which Alembra version the client runs as. Each version has its own Settings.
///
/// Only AlembraPro is implemented; AlembraPro is fully implemented before the
/// other versions (Product Roadmap, Release 27.4).
enum ProductConfig { alembraPro, alembraTeam, alembraEnterprise }

extension ProductConfigLabel on ProductConfig {
  String get label => switch (this) {
    ProductConfig.alembraPro => 'AlembraPro',
    ProductConfig.alembraTeam => 'AlembraTeam',
    ProductConfig.alembraEnterprise => 'AlembraEnterprise',
  };

  /// Whether the client can switch to this version yet.
  bool get isImplemented => this == ProductConfig.alembraPro;

  /// The Product Roadmap release that delivers this version.
  String get release => switch (this) {
    ProductConfig.alembraPro => '27.1',
    ProductConfig.alembraTeam || ProductConfig.alembraEnterprise => '27.4',
  };
}

/// App-wide configuration (stored in Firestore in the real app).
class AppConfig {
  AppConfig({
    this.product = ProductConfig.alembraPro,
    this.isDataSteward = false,
    this.gatewayUrl = 'http://localhost:4000',
    this.blindModeDefault = false,
    this.keybindings = const {},
    this.zoomLevel = 0,
  });

  ProductConfig product;
  bool isDataSteward;
  String gatewayUrl;
  bool blindModeDefault;

  /// The user's keyboard shortcut changes: shortcut name to keys in VS Code
  /// `keybindings.json` format. Shortcuts not listed keep their defaults.
  Map<String, List<String>> keybindings;

  /// Window zoom in steps of 10%: 0 is 100%, 2 is 120%, -2 is 80% (VS Code window.zoomLevel).
  int zoomLevel;

  AppConfig copy() => AppConfig(
    product: product,
    isDataSteward: isDataSteward,
    gatewayUrl: gatewayUrl,
    blindModeDefault: blindModeDefault,
    keybindings: {for (final e in keybindings.entries) e.key: List.of(e.value)},
    zoomLevel: zoomLevel,
  );
}

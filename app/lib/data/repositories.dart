/// Repository interfaces.
///
/// The client reaches storage, inference, memory, and training only through
/// these interfaces (docs/TechnologyStack.md, Day-1 constraints). The UX
/// review build wires them to mock implementations in `mock/`; real
/// implementations will call the Gateway and Firestore.
library;

import 'package:flutter/foundation.dart';

import '../domain/consultation.dart';
import '../domain/models.dart';

/// Inference through the Gateway (LiteLLM + FastAPI).
abstract interface class GatewayClient {
  /// Streams [model]'s answer to [messages], the conversation so far ending
  /// with the new prompt (Consultation K7). The model's own settings (system
  /// prompt, temperature, context window and, for On Device models,
  /// `keep_alive`) come from [model]. Cancelling the subscription stops the
  /// answer: the adapter closes its connection, and the Local Model Gateway
  /// stops generating.
  ///
  /// The stream carries the answer's text as [CompletionText], then, from
  /// models that report them, the counts and timings as one
  /// [CompletionUsage]. A failure is a [CompletionException].
  Stream<CompletionEvent> streamCompletion(RosterModel model, List<ChatMessage> messages);

  /// Whether [model]'s answers from this client are sample text rather than a
  /// real model's (Consultation K10). Sample responses are never training
  /// material.
  bool isSample(RosterModel model);

  /// Streams [model]'s Turn Distillation (D68) for [request], assembled by
  /// the client from the Distillation Configuration (D70). The responses are
  /// keyed by blind label (A, B, C...), so it never reveals which model wrote
  /// which response. Any model can be the Distillation Model (D67). A failure
  /// is a [CompletionException].
  /// The Distillation's text, then the model's usage when it reports it.
  Stream<CompletionEvent> streamDistillation(RosterModel model, DistillationRequest request);

  /// Checks that the model's provider is reachable.
  Future<HealthStatus> checkHealth(RosterModel model);
}

/// On Device Knowledge Cloud models: this machine, its Ollama models, and the
/// Hugging Face catalog, through the Local Model Gateway on the user's machine (G1).
/// The same on web and desktop. Each method names the Local Model Gateway route it
/// maps to (SDLC/3-Construction/OnDeviceModel_TaskList.md, step A1).
///
/// Weights and runtime only: a model's Model Library entry (its name and
/// settings) is configuration, saved through [RosterRepository].
abstract interface class OnDeviceService {
  /// The Local Model Gateway's version and the machine it runs on. Throws when the
  /// Local Model Gateway cannot be reached. `GET /api/v1/device`
  Future<LocalModelGatewayInfo> status();

  /// `GET /api/v1/device/hardware`
  Future<HardwareProfile> hardwareProfile();

  /// Every model in Ollama, including ones not in the Model Library.
  /// `GET /api/v1/device/models`
  Future<List<InstalledModel>> listInstalled();

  /// Runs every Local Device Doctor check. The Ollama check also reports a
  /// newer release ([DoctorCheck.updateVersion]), except under Offline Lock.
  /// `GET /api/v1/device/doctor`
  Future<List<DoctorCheck>> runDoctor();

  /// Runs one check again, after the user applies a fix.
  /// `POST /api/v1/device/doctor/{checkId}`
  Future<DoctorCheck> recheck(String checkId);

  /// Curated starter models from trusted quantizers. `GET /api/v1/hf/recommended`
  Future<List<HfModel>> recommended();

  /// GGUF repositories matching [query]. Fails under Offline Lock.
  /// `GET /api/v1/hf/search?q=&limit=`
  Future<List<HfModel>> search(String query, {int limit = 20});

  /// A repository's quantizations, with sizes and split flags.
  /// `GET /api/v1/hf/models/{owner}/{repo}/files`
  Future<List<GgufFile>> files(String repoId);

  /// Pulls [providerModelId] into Ollama. Cancelling the subscription cancels
  /// the pull. `POST /api/v1/device/models/pull` (SSE)
  Stream<PullProgress> pull(String providerModelId);

  /// Deletes the weights from Ollama. `DELETE /api/v1/device/models/{name}`
  Future<void> remove(String providerModelId);

  /// Tests the model end to end, loading it if it is not loaded. It then
  /// stays loaded for [keepAlive] when idle (Ollama `keep_alive`: `30m`, `-1`
  /// to keep it loaded), or Ollama's default without it.
  /// `POST /api/v1/device/models/{name}/validate`
  Future<ValidationResult> validate(String providerModelId, {String? keepAlive});

  /// Models loaded in memory now. `GET /api/v1/device/ps`
  Future<List<LoadedModel>> loaded();

  /// Loads the model into memory. With [keepAlive] (Ollama `keep_alive`, such
  /// as `30m`, or `-1` to keep it loaded) it stays that long when idle;
  /// otherwise for Ollama's default of five minutes.
  /// `POST /api/v1/device/models/{name}/load`
  Future<void> load(String providerModelId, {String? keepAlive});

  /// `POST /api/v1/device/models/{name}/unload`
  Future<void> unload(String providerModelId);

  /// A PDF's text and page count, read by the Local Model Gateway (D92).
  /// Throws when it cannot be read, with the reason.
  /// `POST /api/v1/device/documents/text`
  Future<(String, int)> documentText(List<int> bytes);

  /// Starts Ollama as the user (`ollama serve`). Throws when that is not
  /// possible, for example when Ollama runs as a system service, which needs
  /// a command the user runs themselves. `POST /api/v1/device/ollama/start`
  Future<void> startOllama();

  /// Updates Ollama to the latest release ([DoctorCheck.updateVersion]):
  /// downloads the release and checks its SHA-256 against the release's
  /// checksums while Ollama keeps running, then stops it, installs the
  /// release, and starts it again, even if it was stopped. Models and
  /// settings are kept.
  ///
  /// - Linux: the release archive, installed by `pkexec`, so the system asks
  ///   for the user's password; a systemd service is restarted.
  /// - macOS: quits the Ollama app, replaces `Ollama.app`, and opens it.
  /// - Windows: quits the Ollama app and runs `OllamaSetup.exe` silently.
  ///
  /// Throws [OllamaUpdateException] when it cannot finish, for example when
  /// the user declines the password prompt; Ollama is then back on the
  /// version it had and running. Refused under Offline Lock.
  /// `POST /api/v1/device/ollama/update`
  Stream<OllamaUpdateProgress> updateOllama();

  /// Stores a Hugging Face access token in the Local Model Gateway's secret store
  /// and validates it against the Hub; an empty token removes it. Returns
  /// whether Hugging Face accepted it. The token is never sent back (G6).
  /// `PUT /api/v1/device/hf-token`
  Future<bool> setHfToken(String token);

  /// Each hosted-model provider, OpenRouter first, with whether its key is
  /// set and accepted (D124). `GET /api/v1/device/providers`
  Future<List<ProviderKey>> providerKeys();

  /// Stores a provider's key in the Local Model Gateway's secret store once
  /// the provider accepts it; an empty key removes it. Returns whether it was
  /// accepted. The key is never sent back.
  /// `PUT /api/v1/device/providers/{provider}/key`
  Future<bool> setProviderKey(String provider, String key);

  /// Starts connecting OpenRouter with OAuth PKCE: the authorization URL to
  /// open in the browser, and the `state` to ask [openRouterConnectProgress]
  /// about. The Local Model Gateway receives OpenRouter's callback and keeps
  /// the key; it never reaches the client.
  /// `POST /api/v1/device/providers/openrouter/connect`
  Future<({String url, String state})> connectOpenRouter();

  /// How the connection [connectOpenRouter] started is going.
  /// `GET /api/v1/device/providers/openrouter/connect?state=`
  Future<OpenRouterConnectProgress> openRouterConnectProgress(String state);

  /// How the hosted model with [openRouterId] is reached now: directly with
  /// its provider's key, through OpenRouter, or not at all.
  /// `GET /api/v1/device/hosted/route?model=`
  Future<HostedRoute> hostedRoute(String openRouterId);

  /// A hosted model's answer, reached as [hostedRoute] says.
  /// `POST /api/v1/device/hosted/chat` (SSE)
  Stream<CompletionEvent> hostedChat(
    String openRouterId,
    List<ChatMessage> messages, {
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
  });

  /// The public key Ollama signs private-repository pulls with
  /// (`~/.ollama/id_ed25519.pub`), or null when there is none.
  /// `GET /api/v1/device/ollama/public-key`
  Future<String?> ollamaPublicKey();

  /// Tells the Local Model Gateway that Offline Lock is on or off. While it is on,
  /// the Local Model Gateway refuses every request that leaves the machine
  /// ([search], [recommended], [files], and every [pull]) with
  /// [OfflineLockedException]; installed models keep working.
  /// `PUT /api/v1/device/offline-lock`
  Future<void> setOfflineLock(bool on);
}

/// An [OnDeviceService] that reaches a real Local Model Gateway at the URL set
/// in Settings ([AppConfig.localModelGatewayUrl]); the app keeps the two in step.
abstract interface class LocalModelGatewayEndpoint {
  String get baseUrl;
  set baseUrl(String url);
}

/// Starts the Local Model Gateway bundled with the desktop app (G1). The web app
/// cannot start programs, so there it is not available.
abstract interface class LocalModelGatewayLauncher {
  /// Whether this platform can start the Local Model Gateway: desktop only.
  bool get canStart;

  /// Whether the app starts it when it opens, unless one already answers,
  /// and stops it when it closes.
  bool get startsWithApp;

  /// Starts it and returns once it answers, or throws. Returns the URL it
  /// answers at, which differs from the one in Settings when that port was
  /// taken; null when it is the one in Settings.
  Future<String?> start();

  /// Stops the copy this app started, if any.
  Future<void> stop();
}

/// What the UX review build lets a reviewer simulate on the Local Device
/// Doctor page, so every state can be seen without the real machine. Only
/// mock services implement it.
abstract interface class DoctorSimulator {
  /// Makes [checkId] report [status] from now on.
  void simulateCheck(String checkId, CheckStatus status);

  /// What [checkId] is set to report, whether or not it can run now.
  CheckStatus simulatedStatus(String checkId);

  /// Whether a newer Ollama release than the installed one is available.
  bool get ollamaUpdateAvailable;
  set ollamaUpdateAvailable(bool available);

  /// Whether updating Ollama fails because the user declines the password prompt.
  bool get refuseOllamaUpdate;
  set refuseOllamaUpdate(bool refuse);

  /// Whether the smoke test's answer fails to stop, as with a broken chat
  /// template.
  bool get failSmokeTest;
  set failSmokeTest(bool fail);

  /// How On Device models' answers fail in a Roster Consultation; null when
  /// they answer (step A11).
  ResponseFailure? get onDeviceFailure;
  set onDeviceFailure(ResponseFailure? failure);

  /// Whether the Local Model Gateway answers, or the browser blocks it.
  LocalModelGatewayState get localModelGatewayState;
  set localModelGatewayState(LocalModelGatewayState state);
}

enum LocalModelGatewayState { running, stopped, localNetworkDenied }

/// The Model Library: every configured model.
abstract interface class RosterRepository {
  Future<List<RosterModel>> loadRoster();
  Future<void> saveModel(RosterModel model);

  /// Removes a model from the Model Library.
  Future<void> deleteModel(String id);
}

/// The user's Knowledge Cloud and its Preference Store: every consultation,
/// turn, response, Distillation, Refinement version, Contribution Record and
/// Preference Pair, kept for the long term (Consultation K4). The On Device
/// Knowledge Cloud's Local Model Gateway implements it first (Consultation
/// C3); a Personal Knowledge Cloud's Gateway implements the same contract
/// later. Records use the capture format in `consultation_json.dart`.
///
/// Every write names its records by client-generated ids and can be repeated
/// safely. The Knowledge Cloud derives Preference Pairs itself, with
/// [preferencePairsFor], whenever a Refinement is saved or deleted or a
/// response is recorded, so the client never sends pairs.
abstract interface class KnowledgeCloudService {
  /// Which Knowledge Cloud this is, where its store lives, and what it holds.
  Future<KnowledgeCloudInfo> info();

  /// Fires when changes from another device arrive: the views reload.
  Stream<void> get remoteChanges;

  /// Changes waiting to be uploaded, the last sync, and why it failed.
  ValueListenable<SyncStatus> get syncStatus;

  /// One page of the consultations in [tab]: Active and Archived by their last
  /// turn, newest first; Pinned in the order the user gave them; History by
  /// last activity.
  Future<ConsultationPage> listConsultations({
    ConsultationTab tab = ConsultationTab.history,
    String? cursor,
    int limit = 50,
  });

  /// A whole consultation with its turns, or null if there is none.
  Future<Conversation?> loadConsultation(String id);

  /// Stores a new consultation, without its turns. Storing one that exists
  /// changes nothing.
  Future<void> createConsultation(Conversation consultation);

  Future<void> renameConsultation(String id, String title);

  /// Opens it in the Active tab, or closes it there. Closing never archives.
  Future<void> setActive(String id, bool active);

  /// Pins it in the Pinned tab at [order], a fractional order key, or unpins
  /// it when [order] is null. Moving a pin sets only its own key (D77).
  Future<void> setPinOrder(String id, double? order);

  /// Adds [tag] to the consultation, or removes it when [on] is false. Each
  /// tag is its own setting, so tags added on two devices are both kept.
  Future<void> setTag(String id, String tag, bool on);

  /// Turns Blind Mode on or off in this consultation only.
  Future<void> setBlindMode(String id, bool on);

  /// Archives it: it leaves Active and Pinned, and can be read but not
  /// continued. It stays captured, exportable and usable for training.
  Future<void> archive(String id);

  Future<void> restore(String id);

  /// Deletes it from Alembra's lists on every device, keeping its data: it
  /// leaves Active and Pinned, and is shown nowhere, but its turns,
  /// Refinements and Preference Pairs stay, count as training data and are
  /// exported.
  Future<void> remove(String id);

  /// Deletes it with its data: its turns, Contribution Records, Refinements
  /// and Preference Pairs, on every device. It cannot be undone in Alembra.
  /// In Google Drive its folder goes to the Trash, where it can be recovered
  /// for 30 days, or with [skipTrash] is deleted for good at once (D72).
  Future<void> delete(String id, {bool skipTrash = false});

  /// Adds [turn] to the end of a consultation, with its responses as they
  /// are when the prompt is sent.
  Future<void> appendTurn(String consultationId, Turn turn);

  /// Withdraws a turn that was stopped before its Distillation finished: it
  /// leaves the consultation on every device, with its responses.
  Future<void> removeTurn(String consultationId, String turnId);

  /// Records [response]'s final state: text, tokens, latency, failure.
  Future<void> recordResponse(String consultationId, String turnId, ModelResponse response);

  /// Records the turn's Distillation: its text, state, model and template version.
  Future<void> recordSummary(String consultationId, Turn turn);

  /// Saves [refinement] as the turn's newest version, with its Contribution
  /// Record. Its Preference Pairs replace the turn's earlier ones.
  Future<void> saveRefinement(String consultationId, String turnId, Refinement refinement);

  /// Deletes every version of the turn's Refinement, and its Preference Pairs.
  Future<void> deleteRefinement(String consultationId, String turnId);

  /// Turns whose prompt, responses or Refinement contain [query].
  Future<List<SearchHit>> search(String query, {bool includeArchived = false});

  /// Every consultation as JSONL, one consultation per line.
  Future<String> exportConsultations({bool includeArchived = true, bool includeSample = false});

  /// Every Preference Pair, newest first.
  Future<List<PreferencePair>> listPairs();

  /// Saves a pair's review status and tags.
  Future<void> updatePair(PreferencePair pair);

  Future<void> deletePair(String id);

  /// Preference Pairs as training JSONL (`prompt`, `chosen`, `rejected`),
  /// those with [status] only when given. Pairs on sample responses are left
  /// out unless [includeSample].
  Future<String> exportPairs({PairStatus? status, bool includeSample = false});
}

/// How the Preference Store stands with Google Drive (Consultation C4).
class SyncStatus {
  const SyncStatus({
    this.pending = 0,
    this.syncing = false,
    this.connected = false,
    this.paused = false,
    this.lastSynced,
    this.error,
    this.firstSync,
  });

  /// Changes made on this device and not yet uploaded.
  final int pending;
  final bool syncing;

  /// Signed in, with the `Alembra` folder found.
  final bool connected;

  /// Waiting under Offline Lock.
  final bool paused;
  final DateTime? lastSynced;

  /// Why the last sync failed; it is tried again.
  final String? error;

  /// A new device's first download: records read, of how many.
  final (int, int)? firstSync;

  SyncStatus copyWith({
    int? pending,
    bool? syncing,
    bool? connected,
    bool? paused,
    DateTime? lastSynced,
    String? Function()? error,
    (int, int)? Function()? firstSync,
  }) => SyncStatus(
    pending: pending ?? this.pending,
    syncing: syncing ?? this.syncing,
    connected: connected ?? this.connected,
    paused: paused ?? this.paused,
    lastSynced: lastSynced ?? this.lastSynced,
    error: error == null ? this.error : error(),
    firstSync: firstSync == null ? this.firstSync : firstSync(),
  );
}

/// The Training Pipeline in the Knowledge Cloud.
abstract interface class TrainingService {
  Future<List<Checkpoint>> loadCheckpoints();

  /// Runs a training job; emits loss values as training proceeds.
  Stream<double> train();
}

/// What the user's Personal Knowledge Cloud costs in Google Cloud, from its
/// Gateway (SDLC/2-Architecture/PersonalGCP.md).
abstract interface class CloudCostService {
  /// The current calendar month's cost so far, or null when there is no
  /// Personal Knowledge Cloud to ask.
  Future<CloudCost?> monthToDate();
}

/// No Personal Knowledge Cloud: no cost to report.
class NoCloudCostService implements CloudCostService {
  const NoCloudCostService();

  @override
  Future<CloudCost?> monthToDate() async => null;
}

/// Long-Term Memory and Re-Hydration.
abstract interface class MemoryService {
  Future<List<MemorySource>> loadSources();
  Future<List<BaseModelRelease>> loadBaseModelFeed();
}

/// Data Steward review queue for a Shared Knowledge Cloud (a proposed guardrail, Q35).
abstract interface class StewardshipRepository {
  Future<List<StewardItem>> loadQueue();
}

/// The UX review build's sample data, kept between launches.
abstract interface class SampleData {
  /// Forgets every change, back to the sample data.
  Future<void> reset();
}

/// App-wide configuration (Firestore in the real app).
abstract interface class ConfigRepository {
  Future<AppConfig> load();
  Future<void> save(AppConfig config);
}

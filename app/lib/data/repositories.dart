/// Repository interfaces.
///
/// The client reaches storage, inference, memory, and training only through
/// these interfaces (docs/TechnologyStack.md, Day-1 constraints). The UX
/// review build wires them to mock implementations in `mock/`; real
/// implementations will call the Gateway and Firestore.
library;

import '../domain/models.dart';

/// Inference through the Gateway (LiteLLM + FastAPI).
abstract interface class GatewayClient {
  /// Streams the response tokens of [model] to [prompt].
  Stream<String> streamCompletion(RosterModel model, String prompt);

  /// Streams the Consultation LLM's analysis of a turn's [responses], keyed by
  /// blind label (A, B, C...) so the analysis never reveals which model wrote
  /// which response. Which model is the Consultation LLM is open (Q38).
  Stream<String> streamConsultation(String prompt, Map<String, String> responses);

  /// Checks that the model's provider is reachable.
  Future<HealthStatus> checkHealth(RosterModel model);
}

/// On Device Knowledge Cloud models: this machine, its Ollama models, and the
/// Hugging Face catalog, through the Local Model Gateway on the user's machine (G1).
/// The same on web and desktop. Each method names the Local Model Gateway route it
/// maps to (SDLC/3-Construction/OnDeviceModel_TaskList.md, step A1).
///
/// Weights and runtime only: a model's Model Inventory entry (its name and
/// settings) is configuration, saved through [RosterRepository].
abstract interface class OnDeviceService {
  /// The Local Model Gateway's version and the machine it runs on. Throws when the
  /// Local Model Gateway cannot be reached. `GET /api/v1/device`
  Future<LocalModelGatewayInfo> status();

  /// `GET /api/v1/device/hardware`
  Future<HardwareProfile> hardwareProfile();

  /// Every model in Ollama, including ones not in the Model Inventory.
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

/// The Model Inventory: every configured model.
abstract interface class RosterRepository {
  Future<List<RosterModel>> loadRoster();
  Future<void> saveModel(RosterModel model);

  /// Removes a model from the Model Inventory.
  Future<void> deleteModel(String id);
}

/// Conversations and turns.
abstract interface class ConsultationRepository {
  Future<List<Conversation>> loadConversations();
  Future<void> saveConversation(Conversation conversation);
}

/// The backend-owned Preference Store.
abstract interface class PreferenceRepository {
  Future<List<PreferencePair>> loadPairs();
  Future<void> savePairs(List<PreferencePair> pairs);
  Future<String> exportJsonl(List<PreferencePair> pairs);
}

/// The Training Pipeline in the Knowledge Cloud.
abstract interface class TrainingService {
  Future<List<Checkpoint>> loadCheckpoints();

  /// Runs a training job; emits loss values as training proceeds.
  Stream<double> train();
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

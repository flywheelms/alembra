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

  /// Pulls a local open-weight model into Ollama; emits progress 0..1.
  Stream<double> pullLocalModel(String name);
}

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

/// App-wide configuration (Firestore in the real app).
abstract interface class ConfigRepository {
  Future<AppConfig> load();
  Future<void> save(AppConfig config);
}

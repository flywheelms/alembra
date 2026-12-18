# Technology Stack

| Layer | Technology | Role |
| :--- | :--- | :--- |
| **Client UX** | Flutter (Dart — Windows, macOS, Linux, Web WASM / PWA) | 60/120fps parallel Roster Consultation streaming via browser-safe Fetch SSE, Active Roster toggles, tabbed/grid UX, keyboard Winner selection. Talks only to the configured Gateway. |
| **Gateway** | LiteLLM + FastAPI; client-side `dio` with a Fetch-based streaming adapter | Single OpenAI-compatible endpoint (`localhost`, a remote AlembraPro server, or AlembraEnterprise) that routes inference across the Model Inventory, keeps API keys server-side, handles CORS, and exposes the Preference Store, Long-Term Memory, model-management, and training APIs |
| **Local Inference** | Ollama (behind the Gateway) | Local GGUF execution, embeddings, and local model lifecycle (discover, pull, configure), exposed to the client through Gateway endpoints |
| **Preference Store** | Client repository interface → Gateway API → SQLite (AlembraPro) / PostgreSQL (AlembraEnterprise) | Backend-owned storage for consultations and `(prompt, winner, loser)` Preference Pairs; identical client code on desktop and web |
| **Training Engine** | Python + FastAPI + Unsloth (Training Daemon) | QLoRA SFT/DPO training on a 24 GB NVIDIA GPU, Eval Gate, and GGUF export |
| **Long-Term Memory** | Qdrant or Chroma (behind the Gateway) | Local-first or RBAC-scoped vector index for past consultations and imported histories |
| **Configuration Store** | Firestore | All configuration data (Model Inventory definitions, Model Roster and Active Roster selections, user and UI settings, governance toggles). Secrets such as provider API keys stay in the Gateway, never in Firestore. Document layout: [FirestoreSchema.md](FirestoreSchema.md). The UX review build uses an in-memory mock of Firestore with the same documents. Offline and air-gapped behavior is an open question; see [OutstandingQuestions.md](OutstandingQuestions.md). |

## Day-1 Web-Compatibility Constraints

So that the same Flutter client runs on **Windows, macOS, Linux, and modern web browsers (Flutter Web / WASM PWA)** from Day 1 without rework:

1. **Gateway-Only Backend Access:** Apart from reading and writing configuration in Firestore (whose Flutter SDK supports web), the client never calls Ollama, frontier providers, databases, or vector stores directly. Every call goes through the configured Gateway URL, which handles CORS and keeps API keys server-side. This also lets AlembraPro's backend run on a remote or cloud GPU server with no client changes.
2. **Backend-Owned Preference Storage:** All preference storage sits behind clean client repository interfaces backed by the Gateway API. Browser storage is never the only copy of the dataset.
3. **Browser-Safe Parallel Streaming:** Use a Fetch-based streaming adapter for parallel Active Roster SSE streams so tokens render live in every supported browser.

## Initial Support Matrix

| Target | Status |
| :--- | :--- |
| **Chrome (web)** | Primary — thoroughly tested |
| **Linux desktop** | Primary — thoroughly tested |
| Windows, macOS, other browsers | Built from the same codebase; best-effort until promoted to primary |

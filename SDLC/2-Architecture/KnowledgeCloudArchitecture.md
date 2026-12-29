# Alembra — Knowledge Cloud Architecture (GPU Workstation & Google Cloud Platform) V0.01

> **Models change. You retain and build on what you learn.**

*Architecture baseline derived from a full review of the Alembra repository: Flutter client (`app/lib/`), Python Gateway (`gateway/alembra_gateway/`), product and technical documentation (`docs/`), product roadmap (`SDLC/1-ProductManagement/`), and construction task lists (`SDLC/3-Construction/`).*

---

## 1. Executive Overview

**Alembra** is a **Knowledge Distillation & Refinement Environment** built around one decoupled Flutter client (native **Linux, Windows, macOS** and **Flutter Web / WASM PWA**) and a modular, source-available (BSL 1.1) backend architecture called the **Knowledge Cloud**.

Every **Roster Consultation** follows the same human-in-the-loop flywheel:
1. One prompt fans out in parallel across the user's **Active Roster** (any mix of **Frontier Models**, **On Device Knowledge Cloud**, **Personal Knowledge Cloud**, and **Shared Knowledge Cloud** models).
2. A **Distillation Model** (any healthy model the user picks for the turn, often their own Knowledge Cloud LLM, seeing only blind labels `A, B, C...`; D67) analyzes the responses and writes a **Distillation** of their strongest elements.
3. The **Human in the Loop (HITL)** highlights elements from any response or the Distillation and edits them in place into a **Refinement** containing **Refined Knowledge**—along with a detailed **Contribution Record**.
4. **Capture is always on and decoupled from training (D36).** Every consultation, Refinement version, Contribution Record, and derived `(prompt, chosen, rejected)` **Preference Pair** is stored in the user's own **Google Drive** (the durable **Preference Store**), with a complete offline-capable local copy on every device.
5. **Continual Training** learns from approved Refinements via **QLoRA SFT + DPO** (Unsloth) through an automated **Eval Gate** into the user's chosen Knowledge Cloud model(s)—on a **GPU workstation**, in **Google Cloud Platform (GCP)**, or both simultaneously (D35).

### 1.1 One Alembra, Three Trainable Knowledge Cloud Topologies

There are no product editions. Capabilities are determined purely by which model categories (`LLM_type`) a user configures in their **Model Inventory**:

| Model Category (`LLM_type`) | Execution Plane | Learns from Consultations? | Target Release |
| :--- | :--- | :--- | :--- |
| **Frontier Models** (`frontierSaas`) | Third-party vendor APIs via Cloud Gateway (keys server-side) | No (`trainingMode` always `off`; defaults `ragOnly`) | 27.1 (mocked until Cloud Gateway ships) |
| **On Device Knowledge Cloud** (`onDevice`) | User's **GPU Workstation** via **Local Model Gateway** (`127.0.0.1:4001`) + **Ollama** (untrained) / **`llama-server`** (LoRA-trained) | **Yes** — local QLoRA SFT + DPO (or cloud-trained GGUF export, Q42) | 27.1 (inference built), TR1–TR9 (local training planned) |
| **Personal Knowledge Cloud** (`personalKnowledgeCloud`) | Single-user backend in user's **GCP** account (or Alembra-hosted, Q31) | **Yes** — continual QLoRA SFT + DPO on cloud GPUs | 27.2 (planned) |
| **Shared Knowledge Cloud** (`sharedKnowledgeCloud`) | Team/org backend in organization's **GCP** account (or Alembra-hosted) | **Yes** — continual training across members with guardrails (Q35) | 27.4 (planned) |

### 1.2 End-to-End Hybrid System Context

```mermaid
flowchart TB
    subgraph ClientTier["Client Tier - Identical Flutter Codebase (Desktop & Web WASM PWA)"]
        UI["Flutter Workbench UX (Consultation, Roster, Dataset, Training, Analytics)"]
        Auth["Google Auth Module (Desktop PKCE + Loopback / Web GIS)"]
        Sync["DriveKnowledgeCloudService (HLC + CRDT Fold + Outbox)"]
        LocalDB[("LocalStore - Sembast (File on Desktop / IndexedDB on Web)")]
        GWClient["HttpGatewayClient + HttpOnDeviceService (dio + Fetch SSE)"]
        UI --> Auth
        UI --> Sync
        Sync <--> LocalDB
        UI --> GWClient
    end

    subgraph GoogleUserPlane["Google Identity & User-Owned Storage Plane"]
        OAuth["Google Auth Platform (OAuth 2.0: openid, email, profile, drive.file)"]
        Drive[("User Google Drive - Alembra Folder (Durable Preference & Config Store)")]
    end

    subgraph Workstation["GPU Workstation - On Device Knowledge Cloud (127.0.0.1)"]
        LGW["Local Model Gateway (FastAPI --device, port 4001, OfflineLockTransport)"]
        Ollama["Ollama (127.0.0.1:11434 - Untrained GGUF Models)"]
        LlamaSrv["llama-server (Planned TR5 - Base GGUF + Multi-LoRA Adapters)"]
        LocalTrain["Local Training Worker (Planned TR1-TR8 - Unsloth QLoRA + Eval Gate)"]
        LocalGPU[("Workstation GPU (CUDA / ROCm / Apple Unified Memory)")]
        LGW --> Ollama
        LGW --> LlamaSrv
        LGW --> LocalTrain
        Ollama --> LocalGPU
        LlamaSrv --> LocalGPU
        LocalTrain -.->|"GPU VRAM Handoff"| LocalGPU
    end

    subgraph GCP["Google Cloud Platform - Personal & Shared Knowledge Cloud (27.2 - 27.4)"]
        CGW["Cloud Gateway (LiteLLM + FastAPI - CORS & Server-Side Secrets)"]
        CloudServe["Cloud LLM Serving (vLLM / SGLang on Cloud GPU)"]
        RAG[("Long-Term Memory - Qdrant / Chroma Vector DB (27.3)")]
        CloudStage[("Training Staging & Checkpoint Store (Cloud Storage)")]
        CloudTrain["Cloud Training Pipeline (Unsloth QLoRA SFT + DPO + Eval Gate)"]
        Steward["Shared KC Guardrails (Planned 27.4 - PII Redaction + Data Stewards)"]
        CGW --> CloudServe
        CGW --> RAG
        CGW --> Steward
        CloudStage --> CloudTrain
        CloudTrain --> CloudServe
    end

    Frontier["Frontier Model APIs (OpenAI, Anthropic, Google, Meta, xAI, Mistral, DeepSeek, OpenRouter)"]
    HF["Hugging Face Hub & Ollama Library (Blocked under Offline Lock)"]

    Auth <--> OAuth
    Sync <-->|"Direct REST v3 + Changes Feed (No Alembra Server)"| Drive
    GWClient <-->|"Fetch SSE + REST (Loopback / LNA)"| LGW
    GWClient <-->|"Parallel Fetch SSE + REST"| CGW
    LGW -.->|"Catalog / Weights Pull"| HF
    CGW -->|"Server-Side BYOK Keys"| Frontier
    Drive -.->|"Training Dataset Sync (27.2+)"| CloudStage
```

---

## 2. Core Architectural Principles & Implementation Maturity

### 2.1 Non-Negotiable Architectural Invariants

1. **Client-Side Web Parity from Day 1:** The Flutter app uses a single Dart codebase for Linux/Windows/macOS desktop and Chrome WASM/PWA. All inference streaming uses a Fetch-based SSE adapter (`app/lib/data/local_model_gateway/sse.dart` and `http_on_device_service.dart`), never XHR or direct browser-to-provider calls.
2. **Gateway-Only Model Access (D41):** Apart from Google Sign-In and direct Google Drive REST v3 calls (both browser CORS-native), the Flutter client **never** speaks directly to Ollama, Hugging Face, Frontier Model APIs, vector stores, or GPU workers. Everything routes through either the **Local Model Gateway** (`127.0.0.1:4001`) or the configured **Cloud Gateway**.
3. **User-Owned Durable Store with Zero Alembra Server (D49, D50):** Google Sign-In is the sole identity mechanism. The user's own Google Drive (`Alembra/` folder under `drive.file` scope) is the authoritative Preference Store. Each device maintains a rebuildable local `sembast` copy plus a transactional outbox.
4. **Human-in-the-Loop Refined Knowledge Only (D46–D48):** Training learns from what the human keeps, not from a chosen response. Only a saved, qualifying **Refinement** produces training records: an SFT record `(prompt, refinement)` and DPO Preference Pairs `(prompt, chosen, rejected)` against every finished response. Failed responses, `sample: true` responses, and `ragOnly` BYOM Governance responses never enter training.
5. **Decoupled Capture & Full Provenance (D36, K11):** Every consultation is captured in versioned JSON (`schemaVersion: 1`) with full model provenance (provider, `LLM_type`, governance, quantization, temperature, adapter/version, timings, tokens), enabling retrospective analytics, training of newly added models, and **Base Model Re-Hydration** (27.3).
6. **Secret Isolation & Hard Offline Lock (D7, D45):** Provider API keys and Hugging Face tokens stay strictly inside Gateways (OS `keyring` on workstation; cloud secret management in GCP)—never in Drive, Firestore, or browser storage. **Offline Lock** enforces a transport-level internet cutoff (`OfflineLockTransport`) in the Local Model Gateway while preserving local Ollama inference, local training (once installed), and local Drive outbox queuing.

### 2.2 Implementation Maturity Matrix (Code-Verified)

| Subsystem | Status | Codebase / Spec Reference |
| :--- | :--- | :--- |
| **Local Model Gateway (`--device`, port 4001)** | **Implemented** | `gateway/alembra_gateway/` (app, chat, ollama, ollama_control, hardware, doctor, hf, hf_token, recommended, releases, secrets, smoke, offline) |
| **Desktop Bundling & Web User-Service Installers** | **Implemented** | `gateway/packaging/`, `gateway/install/install.sh`, `install.ps1`, `app/lib/data/local_model_gateway/launcher_io.dart`, `.github/workflows/package-local-model-gateway.yml` |
| **Live On-Device Consultation Streaming & Doctor** | **Implemented** | `HttpOnDeviceService`, `HttpGatewayClient`, `POST /api/v1/device/models/{name}/chat`, `POST .../validate`, verified in `OnDeviceModel_Verification.md` |
| **Google OAuth (Desktop PKCE + Web GIS + BYO Setup)** | **Implemented (GCP org setup pending)** | `app/lib/data/auth/` (`desktop_google_auth.dart`, `web_google_auth.dart`, `configurable_auth.dart`, `google_client_checker.dart`), `tools/drive_spike.py` |
| **Google Drive Preference Store, HLC & CRDT Sync** | **Implemented (Compaction & locks pending)** | `app/lib/data/drive/` (`drive_client.dart`, `drive_root.dart`), `app/lib/data/sync/` (`hlc.dart`, `sync_record.dart`, `fold.dart`, `local_store.dart`, `drive_knowledge_cloud.dart`) |
| **Configuration Store (Model Inventory & App Settings)** | **Firestore in the user's Google Cloud project (D75)** | `app/lib/data/firestore/` (`FirestoreClient` over the REST API with the `datastore` scope, `ConfigSync` three-way sync); the device's copy is `mock_firestore.dart` persisted via `SharedPreferencesWithCache` |
| **Consultation Distillation Endpoint & Highlighting/Refinement UX** | **In Progress (C5–C15)** | Domain & JSON capture complete (`consultation.dart`, `consultation_json.dart`); `POST /consultation/distillation`, Refinement diff/contributions UI pending |
| **Workstation Local Training & `llama-server` Multi-LoRA** | **Planned (TR1–TR9)** | Specified in `ModelTraining_TaskList.md`; UI currently backed by `MockTrainingService` |
| **Model Analytics (`AnalyticsService` & Contribution Rate)** | **Planned (AN1–AN9)** | Specified in `ModelAnalytics_TaskList.md`; status bar cost currently mocked |
| **Cloud Gateway (`--cloud`, port 4000) & Frontier Model Routing** | **Stubbed (`GET /healthz` only)** | `gateway/alembra_gateway/app.py`; client falls back to `MockGatewayClient` for non-`onDevice` models |
| **GCP Personal & Shared Knowledge Clouds (vLLM, Unsloth, RAG)** | **Planned (27.2–27.4)** | Specified in `ProductRoadmap.md`, `Alembra_ProductVision.md`, `TechnologyStack.md`; no IaC or GCP service code yet |

---

## 3. Shared Data Fabric: Identity, Google Drive & Local-First Sync

Both the **GPU Workstation** and **GCP Knowledge Clouds** share a single, user-owned persistence and identity spine: **Google Identity** and **Google Drive**. Because the Flutter client speaks directly to Drive on both web and desktop, the Preference Store functions across multiple devices without requiring an always-on Alembra server.

### 3.1 Identity & OAuth 2.0 Architecture (`app/lib/data/auth/`)

* **Required Scopes:** `openid`, `email`, `profile`, `https://www.googleapis.com/auth/drive.file`. Both platforms explicitly verify that `drive.file` was granted (`requireDriveAccess()`); partial grants are rejected because Alembra cannot persist data without it.
* **Desktop Flow (`DesktopGoogleAuth`):** Binds an ephemeral loopback HTTP server (`127.0.0.1:0`), opens the system browser with PKCE (`S256`) and `access_type=offline`, extracts `GoogleAccount` from `id_token` JWT claims, and saves the refresh token exclusively in the OS credential store via `flutter_secure_storage` (`libsecret` on Linux, Keychain on macOS, Credential Manager on Windows). Automatically refreshes access tokens 60 seconds prior to expiry and revokes the refresh token on sign-out.
* **Web Flow (`WebGoogleAuth`):** Uses Google Identity Services (`google_sign_in_web`). Access tokens (~1 hour) stay in memory only—no refresh token is ever persisted in the browser. When expired or after a page reload, writes queue safely in the IndexedDB outbox while the status bar prompts the user to renew with one click (enforcing same-account renewal).
* **BYO-GCP Initial Setup (`ConfigurableAuth`):** Release builds embed Alembra's OAuth client IDs via `--dart-define` (`ALEMBRA_GOOGLE_WEB_CLIENT_ID`, `ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID`, `ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET`). Developer or self-hosted builds without those defines open on `InitialSetupScreen`, guiding the user to configure their own GCP project + Drive API + Firestore database + OAuth clients, and taking the project ID for Firestore, and validating credentials via `GoogleClientChecker` before saving (desktop client secret stored in `SecureSecretStore`).
* **Offline Startup:** Non-secret profile metadata (`id`, `email`, `name`, `pictureUrl`) is cached in `SharedPreferencesWithCache` (`alembra.account`) so a previously signed-in device launches offline or under Offline Lock and queues local writes in its outbox.

### 3.2 Google Drive Storage Layout (`app/lib/data/drive/`)

Files and folders are discovered strictly via Drive **`appProperties`**, never by folder name or path, so users may freely move or rename the visible `Alembra` folder in My Drive:

```text
My Drive/
└── Alembra/                                    [appProperties: alembraRoot="1"]
    ├── alembra.json                            [appProperties: kind="manifest"]
    │     {"format":"alembra","schemaVersion":1,"createdAt":"...","createdBy":{"app":"...","platform":"..."}}
    ├── consultations/                          [appProperties: folder="consultations"]
    │   └── <consultationId>/                   [appProperties: folder="consultation:<id>"]
    │       ├── <UTC>_<kind>_<rep>-<cnt>.json   [appProperties: kind="record", recordId, schemaVersion, consultationId]
    │       └── bundle-<recordId>.json          [appProperties: kind="bundle", ...]  (read implemented; compaction writer planned)
    ├── tombstones/                             [appProperties: folder="tombstones"]
    │   └── <UTC>_consultation-deleted_<rep>-<cnt>.json
    ├── config/                                 [appProperties: folder="config"]  (planned config.set records)
    ├── devices/                                (planned: <replicaId>.json device registry)
    └── exports/                                (planned: user-requested JSONL exports)
```

* **Concurrent Root Resolution (`DriveRoot.ensure()`):** If two brand-new devices create an `Alembra` folder simultaneously, both re-query `alembraRoot='1'`. The oldest `createdTime` wins (lexicographically smallest Drive `id` breaks ties); the losing device moves its non-manifest children into the winner and trashes the duplicate root.

### 3.3 Append-Only Event Log, HLC & Multi-Device Sync (`app/lib/data/sync/`)

Every mutation creates an immutable `SyncRecord` JSON file keyed by a **Hybrid Logical Clock (`Hlc`)** formatted as `<13-digit millis>-<4-digit counter>-<6-char replica>` (lexicographic order equals causal order, resilient to device clock skew).

* **Local Database (`LocalStore` on `sembast`):**
  * Desktop: `<ApplicationSupportDirectory>/sync/account-<googleSub>.db`
  * Web: IndexedDB `'alembra-account-<googleSub>'` (with `navigator.storage.persist()` requested)
  * Stores: `records` (all folded records), `outbox` (FIFO queue with pre-reserved Drive `fileId`), `meta` (`replica`, `pageToken`, cached Drive folder IDs), and `files` (Drive `fileId` deduplication map).
* **Idempotent Upload (`_push`):** Reserves Drive file IDs in advance via `files.generateIds` (batches up to 1,000) and stores them on outbox entries before uploading. On timeout/retry, HTTP `409 alreadyExists` is treated as success—guaranteeing exact-once file creation.
* **Deletes with the data (D72):** after a `consultation.deleted` tombstone uploads, `_discardFolder` trashes every `consultation:<id>` folder (`files.update trashed=true`, recoverable for 30 days), or deletes it (`files.delete`) when the tombstone body has `skipTrash: true` (`AppConfig.skipTrashOnDelete`). Records of a tombstoned consultation are dropped from the outbox, not uploaded; an upload answered 404 (its folder deleted elsewhere) clears the cached folder id, pulls, and uploads only if no tombstone arrived.
* **Local erasure (D73):** after every fold that sees a tombstone (a local delete, a download, opening the store), `_eraseDeleted` collects the deleted consultation's records and the `pair.*` records of its turns, and `LocalStore.erase` deletes them and their outbox entries in one transaction, then calls sembast's `compact()` (desktop: the file is rewritten; web: history purged). Only the content-free tombstone is kept, so later arrivals are dropped by the fold and erased again.
* **Erase at sign-out (D74):** with `AppConfig.wipeLocalCopyOnSignOut`, `AppState.signOut` calls `DriveKnowledgeCloudService.wipe()`, which closes the store and calls the injected `deleteStore` (`deleteLocalStore` in `local_database_io.dart` / `local_database_web.dart`: `databaseFactoryIo` / `databaseFactoryWeb.deleteDatabase`).
* **Incremental Pull (`_pull`):** First sync saves `changes.getStartPageToken` *before* listing and downloading all `kind='record'` / `kind='bundle'` files so concurrent writes are never missed. Subsequent syncs poll `changes.list(pageToken)` every 15 seconds while foregrounded, on local writes, on app resume, and when Offline Lock is lifted.
* **Deterministic Fold (`fold.dart`):** Deduplicates records by `recordId`, sorts ascending by HLC, applies tombstone dominance (`consultation.deleted` suppresses all prior/concurrent records for that consultation), merges grow-only sets (`turn.appended`, `refinement.saved`) less the turns Stop withdrew (`turn.removed`, which wins over its append in any order) and per-field LWW attributes (`consultation.set`, `response.recorded`, `summary.recorded`, `pair.reviewed`), preserves unknown future `schemaVersion` records without folding, and recomputes derived values (`updatedAt`, `summaryOutOfDate`, Refinement version numbers, and `preferencePairsFor`).

```mermaid
sequenceDiagram
    autonumber
    participant DevA as Device A (Flutter Client)
    participant StoreA as Device A LocalStore (Sembast)
    participant Drive as Google Drive API v3 (drive.file)
    participant StoreB as Device B LocalStore (Sembast)
    participant DevB as Device B (Flutter Client)

    DevA->>DevA: HlcClock.next() creates SyncRecord (e.g. refinement.saved)
    DevA->>StoreA: Atomic tx: put(records) + enqueue(outbox)
    DevA->>DevA: Optimistic UI update + fold()

    Note over DevA,Drive: Single-flight sync: pull (changes feed) first, then push (retried with backoff on 429/5xx/offline)
    DevA->>Drive: files.generateIds(count)
    Drive-->>DevA: Reserved fileIds[]
    DevA->>StoreA: Save fileId on outbox entry
    DevA->>Drive: Multipart upload JSON with reserved fileId + appProperties
    Drive-->>DevA: 200 OK (or 409 alreadyExists treated as success)
    DevA->>StoreA: Atomic tx: remove(outbox) + put(files[fileId])

    Note over Drive,DevB: Poll every 15s / app resume / Offline Lock lifted
    DevB->>Drive: changes.list(savedPageToken)
    Drive-->>DevB: New file IDs + nextPageToken
    DevB->>Drive: files.get(fileId, alt=media) for unseen files
    Drive-->>DevB: SyncRecord JSON
    DevB->>DevB: HlcClock.observe(remoteHlc)
    DevB->>StoreB: put(records) + put(files) + update(pageToken)
    DevB->>DevB: fold() recomputes turns, summaryOutOfDate & PreferencePairs
    DevB->>DevB: Emit remoteChanges -> reload UI (preserving active streams)
```

### 3.4 Capture & Configuration Data Model (`schemaVersion: 1`)

```mermaid
erDiagram
    SYNC_RECORD {
        string recordId PK "HLC: millis-counter-replica"
        int schemaVersion "1"
        string kind "10 immutable RecordKind values"
        string consultationId FK "nullable for config"
        string replica "6-char replica id"
        string device "e.g. Linux desktop"
        string at "UTC ISO-8601"
        json body "Capture JSON payload"
    }

    CONSULTATION {
        string id PK
        int schemaVersion "1"
        string title
        string createdAt
        string updatedAt "Derived on fold"
        string activeSince "nullable"
        double pinnedOrder "nullable, fractional order key"
        string archivedAt "nullable - read-only when set"
        string removedAt "nullable - out of every list, data kept, D71"
        bool blindMode "Per-consultation D53"
    }

    TURN {
        string id PK
        string consultationId FK
        string prompt
        string createdAt
        string summaryText
        string summaryStatus "waiting|streaming|done|error"
        string summaryModelId
        string summaryTemplateVersion
        bool summaryOutOfDate "Derived on fold"
    }

    MODEL_RESPONSE {
        string turnId FK
        string modelId FK
        string blindLabel "A, B, C..."
        string status "waiting|streaming|done|error"
        string text
        int tokens
        int latencyMs
        int promptTokens
        float tokensPerSecond
        int durationMs
        string failure "outOfMemory|timeout|template|other"
        bool sample "Never training material"
        json provenance "name, provider, llmType, governance, quant, temp, ctx"
    }

    REFINEMENT {
        string turnId FK
        int version "Derived 1, 2, 3... from HLC order"
        string text "Only latest qualifies for training"
        string savedAt
    }

    CONTRIBUTION {
        string id PK
        string refinementTurnId FK
        string source "response|summary"
        string modelId
        string blindLabel
        string text
        int start
        int end
        int order
        int insertedAt
        int survivingChars "Recalculated on save"
    }

    PREFERENCE_PAIR {
        string id PK "Derived: turnId~rejectedModelId"
        string turnId FK
        string prompt
        string chosen "Latest Refinement text"
        string rejectedModelId
        string rejected "Each finished response"
        string status "pending|approved|excluded"
        string tags
        bool sample "Excluded from training export"
    }

    ROSTER_MODEL {
        string modelId PK
        string name
        string provider
        string LLM_type "frontierSaas|onDevice|personalKC|sharedKC"
        string governance "trainingEligible|ragOnly"
        bool inRosterBar "Model Roster"
        bool active "Active Roster"
        string trainingMode "off|continuous|periodic"
        map trainingSchedule "recurrence, D84"
        list trainingTags "empty = all data"
        map lastTrainingRun "at, oldestTurnAt, newestTurnAt"
        string providerModelId "On Device Ollama/LoRA id"
        string deviceId "Ties On Device model to workstation"
        string quantization
        float vramGb
        string keepAlive "5m|30m|-1|0"
    }

    APP_CONFIG {
        string uid PK
        string gatewayUrl "Cloud Gateway URL"
        string localModelGatewayUrl "Default http://127.0.0.1:4001"
        bool isDataSteward
        bool blindModeDefault
        int voiceInputSeconds "Default 10"
        json keybindings
    }

    SYNC_RECORD }o--|| CONSULTATION : "folds into"
    CONSULTATION ||--o{ TURN : "contains"
    TURN ||--o{ MODEL_RESPONSE : "fans out to"
    TURN ||--o{ REFINEMENT : "versions"
    REFINEMENT ||--o{ CONTRIBUTION : "Contribution Record"
    TURN ||--o{ PREFERENCE_PAIR : "derives via preferencePairsFor"
    ROSTER_MODEL ||--o{ MODEL_RESPONSE : "referenced by provenance"
```

---

## 4. GPU Workstation Architecture (On Device Knowledge Cloud)

The **On Device Knowledge Cloud** turns the user's GPU workstation into a self-contained, offline-capable inference and (in TR1–TR9) continual-training node. Both the native desktop app and the web PWA (`https://alembra.org/app`) drive the workstation identically through the **Local Model Gateway**.

### 4.1 Workstation Component Topology

```mermaid
flowchart TB
    subgraph ClientSide["User Client (Same Workstation)"]
        DesktopApp["Flutter Desktop App (Linux / macOS / Windows)"]
        WebApp["Flutter Web WASM PWA (Chrome on alembra.org/app)"]
        Launcher["BundledLocalModelGatewayLauncher (--parent-pid watchdog)"]
        ClientStore[("LocalStore - Sembast (Preference Store Cache + Outbox)")]
        DesktopApp --> Launcher
        DesktopApp --> ClientStore
        WebApp --> ClientStore
    end

    subgraph LMG["Local Model Gateway - alembra_gateway --device (127.0.0.1:4001)"]
        HTTP["FastAPI + Uvicorn (Loopback Only, TrustedHost, CORS + LNA)"]
        OfflineGate["OfflineLockTransport (Hard 403 on all Internet Calls)"]
        SecretStore["OS Keyring Secret Store (HF Token - Fallback 0600 File)"]
        Doctor["Hardware Profiler & Local Device Doctor (nvidia-smi / rocm-smi / sysctl)"]
        ModelMgr["Model Manager & Smoke Validator (validate, load/unload, 30s sync)"]
        ChatRouter["Chat & Distillation Router (SSE: token, thinking, usage, error)"]
        TrainOrch["Training Orchestrator & Scheduler (Planned TR4-TR8: Continuous / Batch)"]
        AnalyticsEng["Local Analytics Engine (Planned AN1: Open Boundary with Sembast)"]

        HTTP --> Doctor
        HTTP --> ModelMgr
        HTTP --> ChatRouter
        HTTP --> TrainOrch
        HTTP --> AnalyticsEng
        Doctor --> OfflineGate
        ModelMgr --> OfflineGate
        OfflineGate --> SecretStore
    end

    subgraph Runtimes["Local Inference & Training Runtimes"]
        Ollama["Ollama Daemon (127.0.0.1:11434 - Untrained GGUF Models)"]
        LlamaSrv["llama-server Processes (Planned TR5 - 1 per Base GGUF + Multi-LoRA at scale 0)"]
        Worker["Unsloth + TRL Training Worker (Planned TR1-TR6 - Separate Python CUDA venv)"]
        EvalGate["Local Eval Gate (Planned TR6 - 10% Held-Out Slice + General Benchmark)"]
    end

    subgraph Hardware["Workstation Resources & Storage"]
        GPU[("Workstation GPU (NVIDIA CUDA / AMD ROCm / Apple Unified Memory)")]
        OllamaDisk[("Ollama Models Dir (OLLAMA_MODELS / ~/.ollama/models)")]
        GatewayHome[("ALEMBRA_GATEWAY_HOME (device-id, caches, LoRA GGUFs, logs)")]
    end

    Internet["Internet (Hugging Face Hub, GitHub Releases, alembra.org recommended.json)"]

    Launcher -.->|"Spawns / Stops PyInstaller Binary"| HTTP
    DesktopApp <-->|"dart:io HTTP + SSE"| HTTP
    WebApp <-->|"Browser Fetch API + SSE (CORS + Chrome LNA)"| HTTP
    OfflineGate -.->|"Allowed only when Offline Lock OFF"| Internet

    ModelMgr <--> Ollama
    ChatRouter <--> Ollama
    ChatRouter <-->|"Per-Request LoRA Scales + cache_prompt=false"| LlamaSrv
    TrainOrch --> Worker
    Worker --> EvalGate
    EvalGate -.->|"Promote GGUF LoRA"| LlamaSrv

    Ollama --> GPU
    LlamaSrv --> GPU
    Worker -.->|"Exclusive VRAM Handoff"| GPU
    Ollama --> OllamaDisk
    LMG --> GatewayHome
    LlamaSrv --> GatewayHome
```

### 4.2 Local Model Gateway (`gateway/alembra_gateway/`)

The Local Model Gateway is the same Python/FastAPI codebase as the future Cloud Gateway, launched in device mode (`alembra-gateway --device`):

* **Packaging & Lifecycle:**
  * **Desktop:** Packaged with PyInstaller (`alembra-local-model-gateway`, zero Python prerequisite) and bundled inside the Flutter desktop release. `BundledLocalModelGatewayLauncher` checks if `localModelGatewayUrl` is already reachable; if not, it starts the binary with `--device --port 4001 --port-fallback --parent-pid <pid>`, reads `ALEMBRA_LOCAL_MODEL_GATEWAY_URL=<url>` from stdout, and stops it on `onExitRequested` (the gateway also polls `psutil.Process(parent_pid)` every 1 s and self-exits if the app crashes).
  * **Web (Chrome on `https://alembra.org/app`):** Installed once via `install.sh` (Linux `systemd --user` service or macOS `LaunchAgent`) or `install.ps1` (Windows Scheduled Task). Browsers reach `http://127.0.0.1:4001` via CORS + Chrome's one-time HTTPS **Local Network Access** permission (`FetchAdapter` detects permission state).
  * **Version Handshake:** `GET /api/v1/device` returns `{version, api, deviceId, deviceName}`. The client checks `api == localModelGatewayApi` (`1`) so mismatched gateways are surfaced cleanly before failing mid-consultation.
* **Security & Network Boundaries:**
  * Refuses non-loopback `--host` in `--device` mode; `TrustedHostMiddleware` allows only `127.0.0.1`, `localhost`, `[::1]` to block DNS rebinding.
  * `CORSMiddleware` whitelists `https://alembra.org`, `https://www.alembra.org`, and loopback origins with `allow_private_network=True`.
  * **Two Separate `httpx.AsyncClient` Instances:** Local Ollama traffic uses a direct loopback client, while all internet traffic (Hugging Face Hub, GitHub release checks, `alembra.org/local-model-gateway/recommended.json`) traverses `OfflineLockTransport`, which raises HTTP `403` before any packet leaves the host when Offline Lock is enabled.
  * **Credential Storage (`secrets.py`):** Hugging Face token is stored via `keyring` (`service='alembra-local-model-gateway'`, `key='huggingface-token'`), falling back to a `0700`/`0600` file in `ALEMBRA_GATEWAY_HOME/secrets/huggingface-token`. No endpoint ever returns the token; `PUT /api/v1/device/hf-token` validates against `huggingface.co/api/whoami-v2` and returns only `{"accepted": bool}`.
* **Implemented Workstation HTTP API (`app.py`):**

| Group | Endpoints | Implementation Notes |
| :--- | :--- | :--- |
| **Identity & Health** | `GET /healthz`, `GET /api/v1/device`, `PUT /api/v1/device/offline-lock` | Reports mode, version, API level, persistent UUIDv4 `deviceId`, and toggles `OfflineLockTransport`. |
| **Hardware & Doctor** | `GET /api/v1/device/hardware`, `GET /api/v1/device/doctor`, `POST /api/v1/device/doctor/{check_id}` | Concurrent checks (`os`, `gpu`, `disk`, `ollama`, `huggingFace`, `hfToken`, `hfSshKey`). Detects NVIDIA (`nvidia-smi`, warns driver `<550`), AMD (`rocm-smi`), Apple Silicon unified memory (`sysctl`, 75% usable), AVX2/NEON SIMD, and free disk at `OLLAMA_MODELS`. |
| **Ollama Lifecycle** | `POST /api/v1/device/ollama/start`, `POST /api/v1/device/ollama/update` (SSE), `GET /api/v1/device/ollama/public-key` | Never executes silent commands; Ollama update verifies SHA-256 against `sha256sum.txt` + GitHub digest and uses `pkexec` (Linux) / `ditto` (macOS) / `OllamaSetup.exe` (Windows) with rollback. |
| **Model Lifecycle & Inference** | `GET /api/v1/device/models`, `POST /api/v1/device/models/pull` (SSE), `GET /api/v1/device/ps`, `POST .../load`, `POST .../unload`, `POST .../validate`, `POST .../chat` (SSE), `DELETE /api/v1/device/models/{name}` | Streaming `/chat` emits `token`, `thinking` (isolated from answer text), `usage`, and classified `error` events; caps at 8,192 tokens, 300 s first-token timeout, and detects 13 leaked chat-template markers. Closing the SSE stream cancels Ollama generation. |
| **Hugging Face Proxy** | `GET /api/v1/hf/recommended`, `GET /api/v1/hf/search`, `GET /api/v1/hf/models/{owner}/{repo}/files` | GGUF-only search (10 min cache), quant/split-part parsing (blocking split GGUFs incompatible with Ollama), and curated `recommended.json` (6 h refresh from `alembra.org`, version-compared with bundled fallback). Blocked (`403`) under Offline Lock. |
| **Planned Workstation APIs** | `POST /consultation/distillation` (C7), `POST /training/jobs` + SSE (TR4), `GET /lora-adapters` / `llama-server` routing (TR5), `/knowledge-cloud/analytics` (AN1) | Defined in Consultation, ModelTraining, and ModelAnalytics task lists. |

### 4.3 Dual Local Inference Runtimes: Ollama & `llama-server`

* **Untrained Open-Weight Models — Ollama (Implemented):**
  * Runs on `http://127.0.0.1:11434`. Pulls from `ollama.com/library` or `hf.co/{owner}/{repo}:{quant}` (min Ollama `0.4.0`, resumable across restarts).
  * `AppState` mirrors local Ollama inventory at startup, window focus, and every 30 s (`ollamaRescanInterval`). Each model carries `deviceId` and `deviceName` (D42); models from other workstations display *Not on this device* with an **Install here** action.
  * **VRAM Fit Heuristic (`HuggingFace_Integration.md`):**
    * Pre-install (8,192 ctx): `GGUF size + max(20% GGUF, 1.5 GB)`, scaled proportionally for larger context windows.
    * Post-install (architecture-aware via `/api/show`): `GGUF size + max(10% GGUF, 1.5 GB) + (layers × kv_heads × head_size × 2 × 2 bytes) × ctx`.
    * Monochrome Fit Badges (D40): `<85%` `● Fits GPU`, `85–100%` `▲ Tight fit`, `>100%` `■ Too large`. Multi-model Active Rosters exceeding VRAM show a turn-taking warning in the composer.
  * **Smoke Test (`smoke.py`):** Runs a deterministic prompt (`temp=0, seed=42, num_predict=256, think=False`) after pull/import or **Test connection**, verifying streaming (>1 chunk), clean stop, exact sentence match, load time, TTFT, tok/s, resident VRAM (`/api/ps`), and capabilities (`/api/show`), while preserving `keep_alive`.
* **Trained Models & Multi-LoRA Serving — `llama-server` (Planned TR5, D60):**
  * **Architectural Rationale:** Ollama removed runtime LoRA adapter support in `v0.34.1`. Merging full weights per checkpoint would consume tens of gigabytes per version and force expensive reloads when comparing versions or domain adapters.
  * **Design:** The Local Model Gateway downloads `llama.cpp`'s `llama-server` (CUDA/Metal/CPU) on demand and runs **one process per trained base model**, holding the base GGUF in VRAM once with all its GGUF LoRA adapters (`convert_lora_to_gguf.py`, megabytes on disk) pre-loaded at scale `0`.
  * **Per-Request Routing & Cache Isolation:** For each consultation request, the Gateway maps the requested model/version/adapter ID to per-request LoRA scales (`1` for the target adapter, `0` for all others) and sets `cache_prompt: false` whenever the active adapter changes so KV prompt caches never bleed between versions or domain adapters.
  * **Multi-Version & Multi-Adapter Support (P5, T4):** One Model Inventory entry exposes a **Versions** list (`base`, `v1`, `v2`…) with instant **Roll back** and side-by-side Roster comparison. Specialized domain/client/dataset adapters appear as named variants of the same base with independent data filters and Training Modes. An optional **Export to Ollama** action merges, converts, quantizes, and registers `alembra/<model>:v<n>` for external tools.

### 4.4 Workstation Continual Training, GPU Handoff & Eval Gate (Planned TR1–TR9)

* **On-Demand Training Worker (T1):** Installed into an isolated Python environment by the Local Model Gateway (not bundled in the PyInstaller binary because PyTorch + CUDA is several gigabytes) using pinned **Unsloth + TRL + QLoRA** versions. Linux NVIDIA CUDA first, Windows next; Apple Silicon deferred to MLX-LM. Operates fully offline under Offline Lock once worker and base weights are installed.
* **Base Model Link & License Gate (T2):** Each trainable On Device GGUF links to its full-precision `safetensors` Hugging Face repository (auto-suggested, user-confirmed). Derivative-forbidding licenses block training before download.
* **Two-Stage Training & Data Selection (T3, T5, T6):**
  1. **Stage 1 (SFT):** Trains on `(prompt, refinement)` including multi-turn carry-forward history (`chatHistoryFor`).
  2. **Stage 2 (DPO):** Trains on `(prompt, chosen, rejected)` Preference Pairs derived from the latest qualifying Refinement against finished responses.
  3. **Exclusions:** Never trains on `sample: true` responses, failed responses, excluded Refinements, or `ragOnly` responses as rejected pairs. Auto-approved for personal Knowledge Clouds; filterable by task type, tags, and date range (including data captured before the model existed).
* **Pre-Promotion Eval Gate (T7):** A stable-hash ~10% held-out slice is permanently excluded from training. Both candidate and serving versions answer held-out prompts (judged against the user's Refinement as reference) plus a small fixed general regression benchmark to detect catastrophic forgetting. Promotion occurs automatically only when non-regressing on both (manual override permitted with confirmation).

```mermaid
sequenceDiagram
    autonumber
    participant Sched as Training Scheduler (Continuous / Batch / Train Now)
    participant LGW as Local Model Gateway
    participant Infer as Ollama & llama-server
    participant Worker as Unsloth + TRL QLoRA Worker
    participant Eval as Local Eval Gate (10% Held-Out + General Bench)

    Sched->>LGW: Trigger run (e.g. 20 new Refinements or nightly schedule)
    LGW->>LGW: Wait until zero active Consultation streams
    LGW->>Infer: Unload active inference models to free GPU VRAM
    Infer-->>LGW: VRAM reclaimed

    LGW->>Worker: POST /training/jobs (selected dataset minus stable-hash 10% holdout)
    Note over Worker: Stage 1: QLoRA SFT on (prompt, refinement)
    Note over Worker: Stage 2: QLoRA DPO on (prompt, chosen, rejected)
    Worker-->>LGW: Stream SSE loss curves & progress (shown in Status Bar)
    Worker->>Worker: Convert trained adapter via convert_lora_to_gguf.py
    Worker-->>LGW: Candidate GGUF LoRA artifact (MBs on disk)

    LGW->>Eval: Evaluate Candidate vs Serving Version on held-out slice + general bench
    Eval-->>LGW: Eval Gate Report (pass / fail + scores)

    alt Eval Gate Passed (or User Confirms Override)
        LGW->>Infer: Load/register candidate LoRA adapter at scale 0 in llama-server
        LGW->>LGW: Advance serving version pointer (previous version kept for instant Roll back)
    else Eval Gate Failed
        LGW->>LGW: Keep current serving version; mark candidate Discarded/Reviewable
    end
```

### 4.5 Workstation Connectivity & Offline Lock Lifecycle

```mermaid
stateDiagram-v2
    [*] --> SignedOut
    SignedOut --> OnlineSynced : Google Sign-In (drive.file verified)
    SignedOut --> PreviewMode : Public Preview / UX Review (Mock Data, Nothing Saved)

    OnlineSynced --> OfflineQueued : Network lost / Web access token expired
    OnlineSynced --> OfflineLocked : User enables Offline Lock (PUT /api/v1/device/offline-lock)

    state OfflineLocked {
        [*] --> LocalOnly
        LocalOnly : OfflineLockTransport blocks all internet (HTTP 403)
        LocalOnly : Drive polling & uploads paused; writes enter Sembast outbox
        LocalOnly : Browser voice input disabled
        LocalOnly : Installed Ollama, llama-server & local training continue working
    }

    OfflineQueued --> OnlineSynced : Network restored / Token renewed -> Outbox drains (generateIds) + Changes feed syncs
    OfflineLocked --> OnlineSynced : User lifts Offline Lock -> Immediate outbox drain + Changes feed sync
```

---

## 5. Google Cloud Platform (GCP) Architecture

Google Cloud is Alembra's primary—and potentially sole—cloud target (`TechnologyStack.md`, `Alembra_ProductVision.md`). The GCP footprint evolves across two clearly separated horizons: what is **active today** for identity and Drive storage, and the **target Knowledge Cloud architecture** for Releases **27.2 – 27.4**.

### 5.1 Today's GCP Footprint (Implemented in C3–C4)

Today, Alembra uses **no cloud compute, no cloud database, and no Alembra-hosted backend server**:
* **One Google Cloud Project** (either Alembra's official project for release builds, or a user's own GCP project via `InitialSetupScreen`) enables the **Google Drive API** and hosts **Google Auth Platform**:
  * **Web OAuth 2.0 Client** (authorized JS origins: `https://alembra.org`, `http://localhost:*`).
  * **Desktop OAuth 2.0 Client** (loopback redirect + PKCE).
  * **OAuth Consent Screen** (low-risk `drive.file` scope requiring brand verification, linked to `alembra.org/privacy.html` and `alembra.org/terms.html`).
* **Zero user data resides in Alembra's GCP project.** All user consultations, Refinements, and Preference Pairs live solely in each user's personal Google Drive.
* *(Note on Firestore: `app/lib/data/firestore_schema.dart` documents `users/{uid}/settings/app` and `users/{uid}/roster/{modelId}`, currently backed only by `MockFirestore` persisted in `SharedPreferencesWithCache`. Per D50 and `GoogleDrive.md`, configuration is planned to move into Drive `config.set` records rather than deploying live Cloud Firestore, and the remote Frontier catalog is candidates for static JSON on `alembra.org` similar to `recommended.json`.)*

### 5.2 Target GCP Knowledge Cloud Architecture (Releases 27.2 – 27.4)

When a user deploys a **Personal Knowledge Cloud (27.2)** or an organization deploys a **Shared Knowledge Cloud (27.4)**—either in their **own GCP account** (full data/weight sovereignty) or as an **Alembra-hosted** option (Q31)—the source-available backend runs in GCP.

> **Open GCP Product Bindings (Q33):** The repository intentionally specifies the *logical platform components* (Gateway, Cloud GPU Serving, Cloud GPU Training, Vector DB, Drive/Cloud Storage staging, and IAM/Secrets) while keeping exact managed-service choices (e.g., Cloud Run vs. GKE vs. Compute Engine GPU, Vertex AI Training vs. ephemeral GPU VMs, Cloud Storage bucket layout, Secret Manager) open under **Q33** for cost control and deployment simplicity. The architecture below maps each documented logical responsibility onto its corresponding GCP architectural tier.

```mermaid
flowchart TB
    subgraph Clients["Clients (Zero Local GPU Required)"]
        WebClient["Flutter Web WASM PWA (Chrome - Zero Install)"]
        DeskClient["Flutter Desktop App (Linux / macOS / Windows)"]
    end

    subgraph GooglePlatform["Google Identity & Drive Layer"]
        GAuth["Google Auth Platform (OAuth 2.0 / OIDC Identity)"]
        PersonalDrive[("Personal Google Drive - Alembra/ (User Preference Store)")]
        SharedDrive[("Shared Drive / Org Store - Candidate Q35 (Shared KC)")]
    end

    subgraph GCPProject["GCP Project - User-Owned, Org-Owned, or Alembra-Hosted (Q31, Q33)"]
        subgraph EdgeIngress["API & Routing Tier"]
            CloudGW["Cloud Gateway (alembra_gateway cloud mode: LiteLLM + FastAPI)"]
            Secrets["Server-Side Secret Store (Frontier API Keys & Service Credentials)"]
            CloudGW --> Secrets
        end

        subgraph ServingTier["Cloud Inference Tier (Cloud GPU - 27.2 / 27.4)"]
            VLLM["Inference Server (Personal: llama-server + LoRA on Cloud Run; Shared: vLLM / SGLang) - OpenAI-Compatible API"]
            ModelReg[("Model & LoRA Artifact Registry (Cloud Storage - Versioned Checkpoints)")]
            VLLM <--> ModelReg
        end

        subgraph MemoryTier["Long-Term Memory & Ingestion Tier (27.3)"]
            VectorDB[("Vector DB (Qdrant / Chroma - Per-User or RBAC-Scoped RAG)")]
            Ingest["History Importer (Gemini Takeout / Claude -> ShareGPT JSONL + PII Scrub)"]
            Ingest --> VectorDB
        end

        subgraph GovernanceTier["Shared Knowledge Cloud Guardrails (27.4 - Q35)"]
            AggStore[("Centralized Org Preference Store / Curation Hub")]
            Redactor["Automated PII & Client-Entity Redaction Pipeline"]
            StewardGate["Data Steward Review Queue / Role-Weighted Approval"]
            AggStore --> Redactor --> StewardGate
        end

        subgraph TrainingTier["Continual Training & Re-Hydration Tier (Ephemeral Cloud GPU - 27.2+)"]
            Stage[("Training Dataset Staging (Cloud Storage - Synced from Drive)")]
            UnslothJob["Training Pipeline (Python + FastAPI + Unsloth QLoRA SFT + DPO)"]
            CloudEval{"Pre-Promotion Regression Eval Gate"}
            ReHydrate["One-Click Base Model Re-Hydration (27.3)"]
            GGUFExport["Optional GGUF Export to Workstation (Q36 / Q42)"]
            Stage --> UnslothJob
            ReHydrate --> UnslothJob
            UnslothJob --> CloudEval
            CloudEval -->|"Pass: Promote"| ModelReg
            CloudEval -->|"Optional Export"| GGUFExport
        end

        CloudGW -->|"Knowledge Cloud LLM + Distillation"| VLLM
        CloudGW -->|"RAG Retrieval + Citations"| VectorDB
        CloudGW -->|"Training Status & Triggers"| UnslothJob
        CloudGW -->|"Stewardship & Analytics APIs"| AggStore
    end

    Frontier["Frontier Model APIs (OpenAI, Anthropic, Google AI Studio, Meta, xAI, Mistral, DeepSeek, OpenRouter)"]

    WebClient <-->|"OAuth 2.0"| GAuth
    DeskClient <-->|"OAuth 2.0"| GAuth
    WebClient <-->|"Direct Drive REST v3"| PersonalDrive
    DeskClient <-->|"Direct Drive REST v3"| PersonalDrive
    WebClient <-->|"Parallel Fetch SSE + REST (Single Gateway URL)"| CloudGW
    DeskClient <-->|"Parallel Fetch SSE + REST (Single Gateway URL)"| CloudGW

    CloudGW -->|"BYOK / Org Keys Server-Side"| Frontier
    PersonalDrive -.->|"Copy Approved Refinements (27.2)"| Stage
    SharedDrive -.->|"Member Contributions (27.4)"| AggStore
    StewardGate --> Stage
```

### 5.3 Personal vs. Shared Knowledge Cloud in GCP

| Dimension | Personal Knowledge Cloud (27.2) | Shared Knowledge Cloud (27.4) |
| :--- | :--- | :--- |
| **Ownership & Hosting** | User's own GCP project (or Alembra-hosted, Q31). | Organization's GCP project / private VPC (or Alembra-hosted). |
| **Client Access** | Native Desktop or Web WASM PWA pointing to user's Gateway URL. | Zero-install Web WASM PWA or Desktop; members join via invite code; shared LLM auto-appears in every member's Model Inventory. |
| **Inference Serving** | `llama-server` with the base GGUF and its LoRA adapters on a scale-to-zero Cloud Run L4, behind the Cloud Gateway: the same files as on a GPU workstation (D60; [PersonalGCP.md](PersonalGCP.md)). | High-concurrency continuous-batching vLLM / SGLang serving concurrent team members behind the same OpenAI-compatible Gateway API. |
| **Training Data Approval** | User's saved Refinement is ground truth (approved by default; user can exclude/edit in Dataset view). | Guardrails to be finalized (Q35): automated PII/client-entity redaction + **Data Steward** review gate or role-weighted approval to prevent weight poisoning. |
| **Confidentiality Boundary (Weights vs. RAG)** | User's own private context and weights. | Strict separation proposed (Q35): **client-specific facts** remain isolated in **RBAC-scoped RAG**; only **de-identified reasoning, methodology, and style** feed shared model weights. |
| **Training Compute & Cost Control** | A Cloud Run Job on one L4 per run (Continuous or Batch cadence, Q34), released when it finishes; also serves workstations lacking a local GPU (T1). This month's cost so far is shown in the app against the user's **cloud budget**, in red once over, and a Cloud Billing budget is kept in step with it (D61). | Scheduled / threshold-triggered cloud GPU runs on steward-approved organizational datasets; versioned checkpoints with instant rollback. |
| **Base Model Re-Hydration (27.3)** | Replays full approved dataset onto a newly released base model in one click. | Replays steward-approved organizational dataset onto a newer base model, preserving institutional judgment across model churn. |

### 5.4 Hybrid Multi-Cloud Consultation & Training Flywheel

A single **Roster Consultation** seamlessly spans the GPU Workstation, GCP Knowledge Clouds, and Frontier Model APIs—and its saved **Refinement** can train more than one Knowledge Cloud simultaneously (D35):

```mermaid
sequenceDiagram
    autonumber
    participant User as Human in the Loop (Flutter Client)
    participant LGW as Local Model Gateway (Workstation 127.0.0.1:4001)
    participant CGW as Cloud Gateway (GCP LiteLLM + FastAPI)
    participant Drive as Google Drive (Preference Store)
    participant LocalTrain as On Device Training (Workstation GPU)
    participant CloudTrain as GCP Training Pipeline (Cloud GPU)

    User->>User: Compose prompt + build shared thread via chatHistoryFor()
    par Parallel Active Roster Fan-Out (Fetch SSE)
        User->>LGW: Stream On Device model (Ollama / llama-server)
        User->>CGW: Stream Frontier Model(s) (server-side keys)
        User->>CGW: Stream Personal / Shared Knowledge Cloud LLM (vLLM / SGLang)
    end
    LGW-->>User: SSE tokens, thinking, usage (tok/s, latency)
    CGW-->>User: SSE tokens, usage, citations (if RAG enabled)

    Note over User,CGW: All finished responses trigger blind Distillation by the turn's picked model (labels A, B, C only)
    User->>CGW: POST /consultation/distillation with the Distillation Configuration version (or LGW chat for an On Device Distillation Model)
    CGW-->>User: Distillation tab (Agree, Differ, Likely Errors, Strongest Elements, Draft)

    User->>User: Highlight spans across Models & Distillation -> edit Refinement tab
    User->>Drive: Save refinement.saved (SFT + derived DPO Preference Pairs + Contribution Record)

    par Decoupled Continual Training (D35, D36)
        Drive-->>LocalTrain: Qualifying Refinements -> Local QLoRA SFT+DPO -> Eval Gate -> llama-server LoRA
        Drive-->>CloudTrain: Qualifying Refinements -> Cloud Storage -> Unsloth SFT+DPO -> Eval Gate -> vLLM/SGLang
    end
```

---

## 6. Cross-Cutting Architecture: Context, Analytics & Security

### 6.1 Multi-Turn Context Carry-Forward (`chatHistoryFor`) & Blind Distillation Model

* **Unified Multi-Turn Thread (D51 / K7):** Implemented in `app/lib/domain/consultation.dart` (`chatHistoryFor`). On every follow-up turn, every model in the Active Roster—even one newly toggled on—receives the same prior conversation thread:
  1. Each prior turn's `prompt`, followed by:
  2. The turn's saved **Refinement** (`turn.refinement.text`), or if none exists,
  3. The turn's finished **Distillation** (`turn.summary`), or if neither exists,
  4. That model's own finished response (omitted for models that did not answer that turn).
* **Any model, picked per turn (D67):** The user picks the Distillation Model for each turn from every healthy model in the Model Inventory; the turn records it (`summary.modelId`) and the settings version (`summary.templateVersion`). One **Distillation Configuration** (sections C1–C9, every version kept, edited in its own Panel 1 view; D69, D70) applies to whichever model is picked, in place of that model's own system prompt and temperature.
* **Blind Distillation Model (K5 / C7):** The Distillation Configuration's instructions strip all model and provider names, passing only blind labels (`A`, `B`, `C`…) and producing fixed sections (*Where they agree*, *Where they differ*, *Likely errors*, *Strongest elements*, *Draft*). It never becomes training material on its own and never enters DPO pairs.

### 6.2 Model Analytics Architecture (`ModelAnalytics_TaskList.md` — Planned AN1–AN9)

* **Zero Telemetry:** All analytics execute strictly inside the user's own Knowledge Cloud behind an `AnalyticsService` interface returning aggregated rows (never raw consultations).
* **North Star Metric (M2):** Because no response is ranked best (D46), the North Star is **Contribution Rate**—the share of surviving text in saved Refinements originating from each model (computed from the **Contribution Record**), plus **Your own share** (human-authored text), comparing Knowledge Cloud LLMs against Frontier Models on blind consultations.
* **Capabilities:**
  * **Cost Meter (M3 / Q12):** Per-turn, per-consultation, session/day/month spend, pre-send estimates, and optional budget warnings (On Device models report time and GPU-seconds at `$0`).
  * **Task-Type Labeling (M5):** The Distillation Model classifies each turn (`code`, `writing`, `analysis`, `research`, `other`) in the same call that produces the Distillation.
  * **Roster Suggestions (M6 / P4):** Recommends cost- and contribution-optimal Active Rosters per task type (never auto-applied without user click).

### 6.3 Security, Secrets & Data Governance Matrix

| Asset | Storage Location | Protection & Access Rule | Never Stored In |
| :--- | :--- | :--- | :--- |
| **Consultations, Refinements, Contribution Records, Preference Pairs** | User's Google Drive (`Alembra/`) + local `sembast` cache/outbox | Narrow `drive.file` scope; per-Google-account local DB isolation; versioned append-only records | Alembra servers (none exist in personal path) |
| **Google OAuth Refresh Token** | Desktop OS credential store (`flutter_secure_storage`: libsecret / Keychain / Credential Manager) | PKCE `S256`; revoked on sign-out | Web browser (no refresh token kept), Drive, `SharedPreferences`, logs |
| **Hugging Face Token** | Local Model Gateway OS `keyring` (fallback `0600` file in `ALEMBRA_GATEWAY_HOME/secrets/`) | Never returned by any API route; validated server-side; blocked under Offline Lock | Flutter client, Drive, Firestore, browser storage |
| **Frontier Model Provider API Keys** | Cloud Gateway server-side secret store (planned) | Injected server-side during LiteLLM routing; CORS handled by Gateway | Flutter client, Drive, Firestore, browser storage |
| **Device-Local Settings** | Local device only (`SharedPreferences` / local prefs) | Gateway URLs, Offline Lock, zoom, window/panel layout, per-turn UI state, `replicaId`, `deviceId` | Google Drive (G7) |
| **Client-Specific Facts (Shared KC)** | RBAC-scoped Vector DB (RAG) in org's GCP account (27.4, Q35) | Isolated per client/project access boundary | Shared Knowledge Cloud model weights |
| **Training Exclusions (`sample`, `ragOnly`, Restricted Licenses)** | Marked on `ModelResponse.sample`, `RosterModel.governance`, `RosterModel.license` | Filtered automatically before SFT/DPO export and training; derivative-forbidding licenses block training (T2, T5) | Training datasets / LoRA weights |

---

## 7. Open Architectural Boundaries & Design Decisions to Resolve

A full cross-check of the codebase, docs, and task lists surfaces seven concrete architectural boundaries that must be resolved as construction moves from **Consultation (C3–C15)** into **Model Training (TR1–TR9)**, **Model Analytics (AN1–AN9)**, and **GCP Knowledge Clouds (27.2–27.4)**:

1. **Workstation Preference Store ↔ Local Model Gateway Bridge (D50 vs. M1 / TR4 / TR7 — High Priority):**
   * **Tension:** Under **D50**, the Flutter client reads and writes Google Drive directly into a Dart `sembast` local copy (`IndexedDB` on web, local file on desktop), with nothing passing through the Local Model Gateway. However, `ModelTraining_TaskList.md` (TR4, TR7) expects the Python **Local Model Gateway** to run training autonomously *"even when the app is closed on desktop"*, and `ModelAnalytics_TaskList.md` (M1) proposes computing analytics via SQL inside the Local Model Gateway (`/knowledge-cloud/analytics`).
   * **Decision Needed:** Define the workstation data handoff contract between the client's `sembast` / Drive store and the Python Local Model Gateway (e.g., client-pushed JSONL dataset snapshots for on-demand jobs vs. optional Drive/local-mirror read access for unattended desktop background runs vs. client-side Dart analytics over `sembast` for On Device mode).
2. **Remote Catalog (Q27):** *(The Configuration Store now syncs with Firestore in the user's project, D75.)*
   * `Model Inventory` (`roster`) and `AppConfig` (`settings`) currently reside in `MockFirestore` persisted in `SharedPreferencesWithCache`. Moving them to Drive `config.set` records (`GoogleDrive.md` + `FirestoreSchema.md` note) and serving the global Frontier Model catalog as a static JSON file on `alembra.org` (mirroring `recommended.json`) eliminates any runtime dependency on Cloud Firestore.
3. **Drive Sync Completion (C4 Pending Items):**
   * Implement compaction bundle writing (>100 loose records or on archive), multi-instance synchronization locks (Web Locks + `BroadcastChannel` on web; lock file on desktop), conflict resolution UI notices (Refinement compare/restore, tombstone recovery), `devices/<replicaId>.json`, and incremental folding for 10,000+ turn scale (C12).
4. **Cross-Platform `drive.file` Verification (C3 Spike):**
   * Execute `tools/drive_spike.py` against a live test Google account to verify that Desktop and Web OAuth clients inside one GCP project share `drive.file` visibility (fallback: Google Picker).
5. **GCP Infrastructure, Cost Control & Hosting Model (Q25, Q31, Q33, Q34, Q36):**
   * Select concrete GCP services for the Cloud Gateway, ephemeral GPU training jobs (scale-to-zero when idle), continuous-batching vLLM/SGLang serving, Cloud Storage staging/checkpoint buckets, and Vector DB hosting.
   * Resolve the 27.1 **Starter Gateway** question (Q25) for Frontier Model access before Personal Knowledge Clouds ship in 27.2, the **Alembra-hosted** commercial/operational model (Q31), and optional cloud-to-workstation GGUF export (Q36).
6. **On-Device vs. Cloud Training Topology & Multi-Cloud Targeting (D35, Q42, Q43):**
   * Define how one Roster Consultation selects and fans out approved Refinements to multiple Knowledge Clouds (e.g., On Device + Shared), and how non-GPU workstations seamlessly delegate On Device model training to a GCP Personal Knowledge Cloud and pull back the resulting GGUF/LoRA.
7. **Shared Knowledge Cloud Guardrails & Refinement Qualification (Q5, Q6, Q35, Q37):**
   * Finalize Shared Knowledge Cloud storage topology (Google Shared Drive vs. centralized GCP store), Data Steward approval/weighted-voting mechanics, PII/entity redaction pipeline, Frontier provider ToS compliance (`ragOnly` defaults), and stricter Refinement qualification criteria beyond non-identity (D48).

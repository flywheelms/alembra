# Model Training — Implementation Task List

*Draft 1, 2026-12-23. Ideas, for the effort that follows the [Consultation](Consultation_TaskList.md) work. Epics: **EP-005** (Training Data Review & Curation), and the Continual Training parts of the On Device Knowledge Cloud (D35, D36, Q42, Q43).*

**Scope:** training the user's **On Device Knowledge Cloud** models on their own captured Refinements, on their own GPU:

* review and curate the captured data;
* prepare the machine and the base model;
* train, evaluate and promote a new version;
* serve it as a LoRA adapter on the base model the user already runs, compare versions and adapters side by side, and roll back;
* run all of this on the model's **Training Mode**: Not training, Continuous, or Batch.

Personal and Shared Knowledge Cloud training in Google Cloud comes later ([Later](#later)). It reuses the same data, method and Eval Gate.

**Out of scope:**
* analytics: [ModelAnalytics_TaskList.md](ModelAnalytics_TaskList.md);
* capturing the data: [Consultation_TaskList.md](Consultation_TaskList.md).

---

## How to use this list

* **One step is one branch and one PR,** with tests and docs, as in the other task lists.
* **Real data.** Training runs on the user's real captured Refinements, on a real GPU, with real base models.
  * CI and unit tests use a tiny model and a generated dataset, so a training run finishes in minutes on a CPU.
  * The public preview keeps its sample data.
* **Never disturb the user's models.** Training writes new versions next to a model; it never changes or deletes the model the user already runs. Tests use temporary Ollama and `llama-server` instances and temporary data directories.
* **Web and desktop, fully.** The Local Model Gateway runs the training on the user's machine, so the web app and the desktop app drive it identically.

## What already exists

| Area | Today | File |
| :--- | :--- | :--- |
| Training Mode | Stored on each Knowledge Cloud model (`trainingMode`: off, continuous or periodic); shown in the Model Inventory and Training Pipelines Panel 2 as ∞ or a repeating calendar. | `app/lib/domain/models.dart`, [FirestoreSchema.md](../../docs/FirestoreSchema.md) |
| Training Pipelines view | One Training Pipeline per trained model (D84): Panel 2 lists the trained models by location; Panel 3 sets the type, a Google Calendar style schedule (`RecurrenceRule`, with its next run), the data tags, and shows the last run with the span of its turn data; **Train now** records a run (`AppState.trainNow`, `pipelineTurns`); runs are incremental, selecting only approved pairs the pipeline has not trained on, recorded by content (`PreferencePair.trainingKey`, `trainedPairs`; D86), explained by a **?** beside **Data** (`DataHelpDialog`). The run itself, its loss curve and checkpoints are still simulated (`TrainingService`). A **?** beside the Checkpoints heading explains checkpoints (`CheckpointsHelpDialog`), and one beside **Eval Gate result · vN** explains its rows (`EvalGateHelpDialog`). Stored on the model: `trainingSchedule`, `trainingTags`, `lastTrainingRun`. *Tests: `test/training_pipelines_test.dart`, `test/recurrence_rule_test.dart`, `test/training_modes_test.dart`.* | `app/lib/ui/views/training_view.dart`, `app/lib/domain/training_pipeline.dart` |
| Dataset view | Browses sample Preference Pairs, with approve and exclude. | `app/lib/ui/views/dataset_view.dart`, `PreferenceRepository` |
| Status bar | A training progress item and its dialog (mock). | `app/lib/ui/status_bar.dart` |
| Local Model Gateway | Hardware profile (GPU, VRAM, disk), the Doctor, the Ollama adapter, the Hugging Face catalog and token. No `llama-server` yet. | `gateway/alembra_gateway/` |
| Captured data | Every consultation, Refinement version, Contribution Record and Preference Pair, in the Preference Store, after Consultation C3 and C4. | — |

---

## Ideas to decide

| # | Question | Proposal |
| :--- | :--- | :--- |
| **T1** | **Where On Device training runs** (Q42) | • **On the user's own NVIDIA GPU, in a training worker:** a separate Python environment that the Local Model Gateway installs on request and starts for each run. It uses Unsloth and TRL with QLoRA.<br>• **Not bundled:** the worker is not in the Local Model Gateway's download, because PyTorch with CUDA is several gigabytes.<br>• **Platforms:** Linux first. Windows next (Unsloth supports it). Apple silicon would need MLX-LM instead, so it comes later.<br>• **A machine that cannot train** is told why, and offered cloud training when Personal Knowledge Clouds exist (27.2).<br>• **Offline Lock:** training works under it once the worker and the base model are installed. |
| **T2** | **The base model** (Q42 *base-model link*, Q6) | Training needs the full-precision weights (safetensors) of the model the user runs as GGUF.<br>• **The link:** each trainable On Device model records its **base model** (a Hugging Face repository), suggested automatically for well-known GGUF repositories and confirmable by the user.<br>• **License:** shown, and checked before training (Q6). A license that forbids derivatives blocks training.<br>• **Suggestions:** the recommended models list marks which models can be trained on this GPU. |
| **T3** | **The method** (Q34, P5) | • **A LoRA adapter** on a fixed base model.<br>• **Two stages:** SFT on `(prompt, refinement)`, then DPO on `(prompt, chosen, rejected)` (Consultation K2). Multi-turn history is included as the model saw it.<br>• **Defaults** scale with the amount of data. Advanced settings are hidden behind *Show training settings*.<br>• **Several adapters** (P5, D60): one per domain, client or training dataset, each trained on its own data selection (T5) and served side by side (T4). |
| **T4** | **Serving a trained version** (D60; rationale and memory math in [KnowledgeCloudArchitecture.md § 4.3](../2-Architecture/KnowledgeCloudArchitecture.md#43-dual-local-inference-runtimes-ollama--llama-server)) | • **The runtime:** trained versions are served by llama.cpp's **`llama-server`**, not Ollama, which removed LoRA adapters in v0.34.1. The Local Model Gateway downloads `llama-server` on request, as it does the training worker (T1), and starts one process per trained base model. Each process holds the base GGUF once, with every adapter for it loaded at scale 0. Ollama keeps serving the models the user has not trained.<br>• **Building a version:** convert the adapter to a GGUF LoRA with llama.cpp's `convert_lora_to_gguf.py`. It is applied to the GGUF the user already runs, at its current quantization. Nothing is merged, so a version costs megabytes of disk, not a second copy of the model.<br>• **Routing:** the Local Model Gateway turns a request for a version into that request's adapter scales: 1 for its adapter, 0 for the others. It turns off prompt-cache reuse (`cache_prompt: false`) when the adapter changes, so one adapter's cache never colors another's answer. Requests for different adapters on the same base take turns; none reloads weights.<br>• **In the inventory:** the model keeps one Model Inventory entry with a **Versions** list (base, v1, v2…). One version is the serving version; **Roll back** switches to an earlier one. Any version can also be put in the Model Roster on its own, so one consultation compares versions side by side.<br>• **Several adapters** (P5): an adapter per domain, client or training dataset uses the same mechanism. Each is a named variant of the base model with its own data selection (T5), its own Versions and its own Training Mode, and appears in the Model Inventory as its own model. This is how the user compares what different training data teaches, or uses a model's specialized knowledge.<br>• **Export to Ollama** (optional): merge a version into the base, convert and quantize it with llama.cpp, and register it as **`alembra/<model>:v<n>`**, for use in other tools.<br>• **Provenance:** every captured response records the base model, the adapter and the version that wrote it (Consultation K11). |
| **T5** | **What each model trains on** (Q43 *training data selection*, Q5) | • **The default:** every qualifying Refinement (Consultation K3) that the user has not excluded, and, for a turn without one, its Distilled Response when a training-eligible model wrote it (D81).<br>• **Never included:** sample responses (Consultation K10).<br>• **BYOM Governance:** responses from a model set to *RAG-only* are never used as the rejected side.<br>• **Narrowing it:** a model can be limited to consultations of certain task types (from Model Analytics), tags or dates.<br>• **Data from before the model existed** is included, so a model configured later trains on everything captured before it (Q43 *training later*). |
| **T6** | **Approval of captured data** (EP-005) | **Approved by default** for the user's own Knowledge Clouds: a saved Refinement is already the user's judgment. The user can exclude records, edit them or tag them in the Dataset view. Shared Knowledge Clouds need their own guardrails (Q35), later. |
| **T7** | **The Eval Gate** (Q8) | • **A held-out slice:** about 10% of qualifying turns, chosen by a stable hash so it never changes, is never trained on.<br>• **The test:** the candidate and the serving version both answer the held-out prompts. A judge model compares each answer with the user's Refinement, the reference. A small fixed general benchmark catches catastrophic forgetting.<br>• **Promotion:** only when the candidate is not worse on both. The report is shown, and the user can promote anyway after confirming. |
| **T8** | **Training Mode** (D36, Q43) | • **Continuous:** a run after every N new qualifying Refinements (default 20), at most once an hour.<br>• **Batch:** nightly, weekly, or when enough new data has arrived.<br>• **The GPU is shared with Ollama and `llama-server`.** Runs wait until no consultation is streaming, unload the models they need room from, and can be paused or cancelled.<br>• **Visibility:** progress shows in the status bar and its dialog (D34). |

---

## Steps

### TR0. Decisions and docs *(T1–T8)*

- [ ] Record the confirmed ideas in the decision log, resolving the training parts of Q8, Q34, Q42 and Q43.
- [ ] Update HuggingFace_Integration.md, TechnologyStack.md, CoreLexicon (Versions, Eval Gate) and the roadmap.

### TR1. Reviewing and curating captured data *(T5, T6)*

- [ ] **The Dataset view on the real Preference Store:**
  - browse, search and filter Refinements and their Preference Pairs;
  - exclude, restore, tag and edit;
  - a **readiness** counter per model: qualifying Refinements, held-out turns, and new data since the last run.
- [ ] **Export of the training set** as JSONL, in the SFT and DPO formats the worker uses.

### TR2. Preparing the machine *(T1)*

- [ ] **A Training section in the Doctor:** NVIDIA driver and CUDA, free VRAM, free disk, and the training worker. Each check has a fix, and none runs a command silently.
- [ ] **Install training support:** the Local Model Gateway creates the worker's environment with pinned versions, shows progress, and can remove it.

### TR3. The base model *(T2)*

- [ ] **The link:** the base-model link on each On Device model's details, suggested automatically and confirmable.
- [ ] **Download:** the base weights are downloaded through the Local Model Gateway, with the Hugging Face token for gated models.
- [ ] **Checks:** the license and the disk space are checked first.

### TR4. A training run *(T3)*

- [ ] **The jobs API:** `POST /training/jobs`, progress as SSE, cancel, and logs. The worker runs SFT, then DPO, on the selected data (T5), with the held-out slice removed (T7).
- [ ] **The GPU handoff** with Ollama (T8).
- [ ] **Tests** with a tiny model on a CPU in CI.

### TR5. Serving the new version *(T4)*

- [ ] **`llama-server` in the Local Model Gateway:** download the build for the platform and GPU on request (CUDA, Metal or CPU), start one process per trained base model with its adapters at scale 0, and stop it when idle. Check `GET /lora-adapters` on start.
- [ ] **Convert** each trained adapter to a GGUF LoRA, and load it without a restart where the build allows, else restart that base model's process between consultations.
- [ ] **Routing:** a model id per version and per adapter, the per-request adapter scales, and `cache_prompt: false` when the adapter changes. Streaming and cancel behave as they do for Ollama models.
- [ ] **Adapters as models:** a trained variant, and each of its versions, can be added to the Model Roster, so a consultation compares them side by side.
- [ ] **A Versions list** on the model's details:
  - the serving version;
  - **Roll back**;
  - remove a version (never the base);
  - the disk each version uses.
- [ ] **Export to Ollama:** merge, convert and quantize a version, and register it as `alembra/<model>:v<n>`.
- [ ] **Tests:** a tiny base GGUF and two tiny adapters on a CPU in CI, checking that each adapter's answers differ and that switching adapters never reuses the other's cache.

### TR6. The Eval Gate *(T7)*

- [ ] **The held-out split,** the comparison against the serving version, and the general benchmark.
- [ ] **A report** on the Training view, with **Promote** and **Discard**.

### TR7. Training Mode runs *(T8)*

- [ ] **Triggers:** Continuous and Batch start runs on their own, in the Local Model Gateway, even when the app is closed on desktop. On web, the Local Model Gateway runs them while it is running.
- [ ] **On real data:** the Training view shows runs, versions and Eval Gate results. The status bar item and its dialog show real progress.

### TR8. Training a model on everything captured so far

- [ ] **A model configured later** trains on all the data captured before it existed.
- [ ] **Re-Hydration preview:** move to a new base model by training it on the whole approved dataset. The full Re-Hydration flow is a 27.3 feature.

### TR9. Real-device verification

- [ ] **On the user's Linux machine with its GPU:** train a small model on real Refinements, pass the Eval Gate, serve the new version in a consultation, roll it back, and compare its contribution rate in Model Analytics.
- [ ] **Record the results** in a `ModelTraining_Verification.md`.

---

## Later

* **Personal Knowledge Cloud training in Google Cloud** (27.2):
  * the same worker, data and Eval Gate, on cloud GPUs (Q31, Q33, Q34);
  * exporting a trained model to the device as GGUF (Q36);
  * cloud training for machines that cannot train.
* **Shared Knowledge Cloud training** (27.4): Data Steward review, redaction and membership (Q35).
* **Apple silicon training** with MLX-LM.
* **Element-level preference pairs** from the Contribution Record (Q39 *Analysis*): pairs built from the pieces the user kept or dropped, not only whole answers.

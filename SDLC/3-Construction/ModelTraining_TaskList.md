# Model Training — Implementation Task List

*Draft 1, 2026-12-23. Ideas, for the effort that follows the [Consultation](Consultation_TaskList.md) work. Epics: **EP-005** (Training Data Review & Curation), and the Continual Training parts of the On Device Knowledge Cloud (D35, D36, Q42, Q43).*

**Scope:** training the user's **On Device Knowledge Cloud** models on their own captured Refinements, on their own GPU:

* review and curate the captured data;
* prepare the machine and the base model;
* train, evaluate and promote a new version;
* serve it through Ollama, and roll it back;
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
* **Never disturb the user's models.** Training writes new versions next to a model; it never changes or deletes the model the user already runs. Tests use temporary Ollama instances and temporary data directories.
* **Web and desktop, fully.** The Local Model Gateway runs the training on the user's machine, so the web app and the desktop app drive it identically.

## What already exists

| Area | Today | File |
| :--- | :--- | :--- |
| Training Mode | Stored on each Knowledge Cloud model (`trainingMode`, `batchSchedule`); shown in the Model Inventory as ∞ or a repeating calendar. Nothing runs. | `app/lib/domain/models.dart`, [FirestoreSchema.md](../../docs/FirestoreSchema.md) |
| Training view | Checkpoints and a **Train now** progress bar, on sample data. | `app/lib/ui/views/training_view.dart`, `TrainingService` |
| Dataset view | Browses sample Preference Pairs, with approve and exclude. | `app/lib/ui/views/dataset_view.dart`, `PreferenceRepository` |
| Status bar | A training progress item and its dialog (mock). | `app/lib/ui/status_bar.dart` |
| Local Model Gateway | Hardware profile (GPU, VRAM, disk), the Doctor, the Ollama adapter, the Hugging Face catalog and token. | `gateway/alembra_gateway/` |
| Captured data | Every consultation, Refinement version, Contribution Record and Preference Pair, in the Preference Store, after Consultation C3 and C4. | — |

---

## Ideas to decide

| # | Question | Proposal |
| :--- | :--- | :--- |
| **T1** | **Where On Device training runs** (Q42) | • **On the user's own NVIDIA GPU, in a training worker:** a separate Python environment that the Local Model Gateway installs on request and starts for each run. It uses Unsloth and TRL with QLoRA.<br>• **Not bundled:** the worker is not in the Local Model Gateway's download, because PyTorch with CUDA is several gigabytes.<br>• **Platforms:** Linux first. Windows next (Unsloth supports it). Apple silicon would need MLX-LM instead, so it comes later.<br>• **A machine that cannot train** is told why, and offered cloud training when Personal Knowledge Clouds exist (27.2).<br>• **Offline Lock:** training works under it once the worker and the base model are installed. |
| **T2** | **The base model** (Q42 *base-model link*, Q6) | Training needs the full-precision weights (safetensors) of the model the user runs as GGUF.<br>• **The link:** each trainable On Device model records its **base model** (a Hugging Face repository), suggested automatically for well-known GGUF repositories and confirmable by the user.<br>• **License:** shown, and checked before training (Q6). A license that forbids derivatives blocks training.<br>• **Suggestions:** the recommended models list marks which models can be trained on this GPU. |
| **T3** | **The method** (Q34, P5) | • **A LoRA adapter** on a fixed base model.<br>• **Two stages:** SFT on `(prompt, refinement)`, then DPO on `(prompt, chosen, rejected)` (Consultation K2). Multi-turn history is included as the model saw it.<br>• **Defaults** scale with the amount of data. Advanced settings are hidden behind *Show training settings*.<br>• **Several adapters:** one adapter per domain or client (P5) can come later, using the same mechanics. |
| **T4** | **Serving a trained version** | • **Building it:** merge the adapter, convert to GGUF with llama.cpp at the model's current quantization, and register it in Ollama as **`alembra/<model>:v<n>`**.<br>• **In the inventory:** the model keeps one Model Inventory entry with a **Versions** list (base, v1, v2…). One version is the serving version; **Roll back** switches to an earlier one.<br>• **Provenance:** every captured response records the version that wrote it (Consultation K11). |
| **T5** | **What each model trains on** (Q43 *training data selection*, Q5) | • **The default:** every qualifying Refinement (Consultation K3) that the user has not excluded.<br>• **Never included:** sample responses (Consultation K10).<br>• **BYOM Governance:** responses from a model set to *RAG-only* are never used as the rejected side.<br>• **Narrowing it:** a model can be limited to consultations of certain task types (from Model Analytics), tags or dates.<br>• **Data from before the model existed** is included, so a model configured later trains on everything captured before it (Q43 *training later*). |
| **T6** | **Approval of captured data** (EP-005) | **Approved by default** for the user's own Knowledge Clouds: a saved Refinement is already the user's judgment. The user can exclude records, edit them or tag them in the Dataset view. Shared Knowledge Clouds need their own guardrails (Q35), later. |
| **T7** | **The Eval Gate** (Q8) | • **A held-out slice:** about 10% of qualifying turns, chosen by a stable hash so it never changes, is never trained on.<br>• **The test:** the candidate and the serving version both answer the held-out prompts. A judge model compares each answer with the user's Refinement, the reference. A small fixed general benchmark catches catastrophic forgetting.<br>• **Promotion:** only when the candidate is not worse on both. The report is shown, and the user can promote anyway after confirming. |
| **T8** | **Training Mode** (D36, Q43) | • **Continuous:** a run after every N new qualifying Refinements (default 20), at most once an hour.<br>• **Batch:** nightly, weekly, or when enough new data has arrived.<br>• **The GPU is shared with Ollama.** Runs wait until no consultation is streaming, unload the models they need room from, and can be paused or cancelled.<br>• **Visibility:** progress shows in the status bar and its dialog (D34). |

---

## Steps

### TR0. Decisions and docs *(T1–T8)*

- [ ] Record the confirmed ideas in [OutstandingQuestions.md](../../docs/OutstandingQuestions.md), resolving the training parts of Q8, Q34, Q42 and Q43.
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

- [ ] **Merge, convert and quantize** the adapter, then register it in Ollama as `alembra/<model>:v<n>`.
- [ ] **A Versions list** on the model's details:
  - the serving version;
  - **Roll back**;
  - remove a version (never the base);
  - the disk each version uses.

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
* **LoRA adapters per domain or client** (P5).
* **Element-level preference pairs** from the Contribution Record (Q39 *Analysis*): pairs built from the pieces the user kept or dropped, not only whole answers.

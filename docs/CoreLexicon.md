# Alembra Core Lexicon

The canonical vocabulary used across Alembra documentation, UI copy, and code. When another document disagrees with this one, this one wins.

## Product

| Term | Definition |
| :--- | :--- |
| **Alembra** | The one and only version of the product: a Flutter client (desktop or web browser) and a source-available backend. Every feature is available to every user. What a user gets depends on which **model categories** they configure, not on an edition. Free and source-available under the Business Source License 1.1 (BSL 1.1). |

There are no editions. The earlier names AlembraPro, AlembraTeam, and AlembraEnterprise are retired.

## Model Categories

Every Model Inventory entry has exactly one category, stored as its `LLM_type`. Each category has its own color and icon in the app (see [BrandGuidelines.md](BrandGuidelines.md#4-color-the-roster-palette)).

| Category | `LLM_type` | Definition |
| :--- | :--- | :--- |
| **Frontier SaaS** | `frontierSaas` | A third-party provider's hosted model (OpenAI, Anthropic, Google, and others), reached through the Gateway with the user's own account. See [FrontierModelInventory.md](FrontierModelInventory.md). |
| **On Device Knowledge Cloud** | `onDevice` | LLMs running on the user's own machine through Ollama, **able to learn from the user's Roster Consultations** (D35). It holds both trained On Device Knowledge Cloud LLMs and plain open-weight models used as they are. It works offline and under Offline Lock. Where its training runs is open (Q42). |
| **Personal Knowledge Cloud** | `personalKnowledgeCloud` | A hosted LLM belonging to one user and **continually trained with the knowledge acquired during that user's Roster Consultations**. It runs in a Knowledge Cloud. |
| **Shared Knowledge Cloud** | `sharedKnowledgeCloud` | A hosted LLM shared by a team or organization and **continually trained with the knowledge acquired during its members' Roster Consultations**. It runs in a Knowledge Cloud. Its guardrails are still to be decided (see [OutstandingQuestions.md](OutstandingQuestions.md#q35-shared-knowledge-cloud-guardrails)). |

Frontier SaaS models are used as they are. The three Knowledge Cloud categories can learn, and **one Roster Consultation can train more than one Knowledge Cloud**, for example the user's On Device Knowledge Cloud and their team's Shared Knowledge Cloud (D35, Q42).

## Core Workflow

| Term | Definition |
| :--- | :--- |
| **Model Inventory** | The full configured pool of models available to a user, and the panel (Panel 2 of the Roster view) that lists them with their connection status, grouped by model category. Its **Roster** column of checkboxes decides which models are in the Model Roster. |
| **Model Roster** | The models checked in the Roster column of the Model Inventory, shown as the Model Roster bar: the chip row above the prompt composer in the Consultation view. A model must be reachable to be checked. "Model Roster" never means the whole Model Inventory. |
| **Active Roster** | The models selected in the Model Roster: the subset that receives the next prompt in parallel. |
| **Roster Consultation** | The core workflow: broadcasting one prompt across the Active Roster, reviewing the competing responses in a Tabbed or Split-Grid View, highlighting the elements the user agrees with, and refining them. Only Refined Winners train the Knowledge Cloud LLMs. |
| **Consultation panel** | The response area of the Consultation view. Vertical tabs on its right edge, **Models**, **Summary** and **Refinement**, choose what it shows (D38). Models shows a **Model tab** for each Active Roster model, as tabs (Tabbed View) or side by side (Split-Grid View); Summary shows the **Summary tab**; Refinement shows the **Refinement tab**. A new prompt opens on Models. |
| **Consultation LLM** | A purpose-built LLM that aggregates and analyzes the Active Roster's responses in a turn, shown in the Summary tab. Its output is model output and, like any response, is never training material unless refined. How it is chosen and run is open (Q38). |
| **Summary tab** | The tab after the Model tabs that shows the Consultation LLM's analysis of the responses: where they agree and disagree, likely errors, and which answer is strongest. Called the Summary so that *Consultation* means only the whole Roster Consultation (D37). |
| **Refinement tab** | The tab where the user builds the Refinement: each submitted Highlight appears there, to be moved around and edited. Only what is saved there becomes training material. |
| **Highlight** | An element of a response, or of the Summary tab, that the user literally highlights because they agree with it, and submits to the Refinement tab. |
| **Contribution Record** | The detailed record of each contribution to a Refinement: which tab and model each Highlight came from, the highlighted text, where it was placed, and how it was edited. It enables later in-depth analysis of the Consultation and the generation of more highly refined training data (Q39). |
| **Winner** | A response the user selects as best in a Roster Consultation turn. A turn may have more than one Winner. A Winner that is not refined is a preference record only (for win rates and memory) and is never trained on. |
| **Refinement** | Elements the user highlights in the best answers or the Summary, refined with their own knowledge and judgment during a Roster Consultation: correcting what it got wrong, adding what only they know, and deciding what matters. A Refinement creates new knowledge, better than any model's answer. A selected answer is never training material without a Refinement. For now, any edit qualifies; stricter criteria will come later (Q37). Human-in-the-loop (HITL) knowledge refinement is the core of Alembra's value: the models propose, the user decides and refines. |
| **Refined Winner** | The result of a Refinement: new and better knowledge, created by the user. It is the user's personal knowledge and the only training material Alembra uses. |
| **Loser** | A response in the same turn that the user did not select. |
| **Preference Pair** | A DPO training record with a Refined Winner on the chosen side: `(prompt, refined winner, original winner)` and `(prompt, refined winner, loser)`. Each Refined Winner also yields an SFT record `(prompt, refined winner)`. A selection with no Refinement produces no training record. |
| **Preference Store** | The backend-owned database of consultations and Preference Pairs, exportable as JSONL. It lives in the Knowledge Cloud. The client reaches it only through a repository interface. |

## Platform Components

| Term | Definition |
| :--- | :--- |
| **Knowledge Cloud** | The source-available Alembra backend running in a cloud account: the Gateway, Preference Store, Long-Term Memory, Training Pipeline, and serving of its Knowledge Cloud LLM. A **Personal** Knowledge Cloud serves one user; a **Shared** one serves a team or organization. It runs either in the **user's or organization's own cloud account** (Google Cloud first) or as an **Alembra-hosted** option (see Q31). An **On Device Knowledge Cloud** runs on the user's own machine (D35). |
| **Knowledge Cloud LLM** | The hosted open-weight model a Knowledge Cloud serves and continually trains. Its `LLM_type` is Personal Knowledge Cloud or Shared Knowledge Cloud. |
| **Gateway** | The single configurable HTTP endpoint the Flutter client talks to (LiteLLM + FastAPI). It routes inference to Frontier SaaS providers, Knowledge Cloud LLMs, and On Device Knowledge Cloud models; keeps API keys server-side; handles CORS; and exposes the Preference Store, memory, and training APIs. It runs in the Knowledge Cloud. On Device Knowledge Cloud models are reached through the Local Model Gateway (D41). |
| **Local Model Gateway** | The Gateway's on-device counterpart: the same codebase running on the user's machine, serving On Device Knowledge Cloud models (Ollama, the machine's hardware, the Local Device Doctor, and the Hugging Face catalog). The desktop app starts it; web users install it once. Its machine is "this device" for On Device models (D41, D42). |
| **Training Pipeline** | The Python (FastAPI + Unsloth) jobs that run on cloud GPU compute in the Knowledge Cloud: Continual Training with QLoRA SFT + DPO, the Eval Gate, and promotion of each new checkpoint to serving. |
| **Configuration Store** | Firestore, which holds all configuration data (Model Inventory definitions, Model Roster and Active Roster selections, settings, governance toggles). Never holds secrets. |
| **Long-Term Memory** | The vector index (Qdrant or Chroma) of past consultations, documents, and imported histories used for retrieval-augmented generation (RAG). It lives in the Knowledge Cloud. |

## Training & Governance

| Term | Definition |
| :--- | :--- |
| **Continual Training** | How a Knowledge Cloud LLM learns: approved Refined Winners and their Preference Pairs are trained into new checkpoints on a schedule or once enough new data has arrived (see Q34). |
| **Voice input** | Dictating a prompt into the prompt composer with the microphone at its right end. The user can edit while it listens; it turns off after 10 seconds (configurable) or when Consult sends the prompt (D39). |
| **Capture** | Recording a Roster Consultation's analytics and training data (responses, Refinements, the Contribution Record, Preference Pairs) in the Preference Store. **Capture always happens, and is decoupled from training** (D36): the data can be used for reporting only, trained into a model configured later, or trained into several models at once. |
| **Training Mode** | Whether, and how, a Knowledge Cloud model is being trained: **Not training**, **Continuous** (as new Refinements arrive), or **Batch** (on a schedule: nightly, weekly, or when enough new data arrives). Shown on the model in the Model Inventory: an infinity glyph for Continuous, a repeating-calendar glyph for Batch. Frontier SaaS models are never trained. |
| **Eval Gate** | The automated regression check every newly trained checkpoint must pass before it is promoted into daily use. |
| **Re-Hydration** | Replaying the accumulated, approved dataset onto a newly released base model so the Knowledge Cloud LLM's tailored behavior carries forward. |
| **BYOM Governance** | Per-model controls marking each Model Inventory entry as *training-eligible* or *RAG-only*. |
| **Data Steward** | A proposed Shared Knowledge Cloud role that reviews and approves Preference Pairs before shared training, to prevent weight poisoning. Part of the guardrails still to be decided (Q35). |
| **Local Device Doctor** | The page that checks whether the user's machine can run On Device Knowledge Cloud models (the Local Model Gateway, CPU, GPU and memory, disk, Ollama, Hugging Face) and offers a fix for each problem, without ever running a command silently. |
| **Offline Lock** | A one-click mode that disables all external network calls, so only On Device Knowledge Cloud models can be consulted. |
| **Smoke test** | The short check that an On Device Knowledge Cloud model runs on this device: whether it is in Ollama, whether a short deterministic prompt streams and stops cleanly, and its load time, speed, GPU memory and capabilities. It runs after a download or an import and with **Test connection**. |
| **Fit badge** | The monochrome mark of whether an On Device model fits this device's GPU at its context window: ● Fits GPU, ▲ Tight fit, ■ Too large (runs slowly across CPU and GPU), ○ No GPU (D40). |
| **Blind Mode** | A Roster Consultation mode that hides model identities while the user selects Winners. |

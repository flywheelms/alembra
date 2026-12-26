# Alembra Core Lexicon

The canonical vocabulary used across Alembra documentation, UI copy, and code. When another document disagrees with this one, this one wins.

## Product

| Term | Definition |
| :--- | :--- |
| **Knowledge Distillation & Refinement Environment** | What Alembra is: what an IDE is to code, Alembra is to knowledge. It is where the user distills and refines knowledge: consulting several models, comparing their answers and the Distillation, refining them into Refined Knowledge, and training their own model on it. Formerly the *Knowledge Development Environment* (D65). Written out in full on first use; after that it may be shortened to **KDRE**, pronounced *cadre*. Never *KDE*, the name of a well-known Linux desktop. Here *knowledge distillation* means distilling knowledge from the models' answers, not the machine-learning technique of the same name (see Distillation tab). |
| **Alembra** | A Knowledge Distillation & Refinement Environment. The one and only version of the product: a Flutter client (desktop or web browser) and a source-available backend. Every feature is available to every user. What a user gets depends on which **model categories** they configure, not on an edition. Free and source-available under the Business Source License 1.1 (BSL 1.1). |

## Model Categories

Every Model Inventory entry has exactly one category, stored as its `LLM_type`. Each category has its own color and icon in the app (see [BrandGuidelines.md](BrandGuidelines.md#4-color-the-roster-palette)).

| Category | `LLM_type` | Definition |
| :--- | :--- | :--- |
| **Frontier Models** | `frontierSaas` | A third-party provider's hosted model (OpenAI, Anthropic, Google, Meta, and others), reached through the Gateway with the user's own account. See [FrontierModelInventory.md](FrontierModelInventory.md). Formerly "Frontier SaaS"; the stored value keeps that name (D62). The main ones are Claude, Gemini, GPT and Muse (D63). |
| **On Device Knowledge Cloud** | `onDevice` | LLMs running on the user's own GPU workstation through Ollama, **able to learn from the user's Roster Consultations** (D35). It holds both trained On Device Knowledge Cloud LLMs and plain open-weight models used as they are. It works offline and under Offline Lock. Where its training runs is open (Q42). |
| **Personal Knowledge Cloud** | `personalKnowledgeCloud` | A hosted LLM belonging to one user and **continually trained with the knowledge acquired during that user's Roster Consultations**. It runs in a Knowledge Cloud. |
| **Shared Knowledge Cloud** | `sharedKnowledgeCloud` | A hosted LLM shared by a team or organization and **continually trained with the knowledge acquired during its members' Roster Consultations**. It runs in a Knowledge Cloud. Its guardrails are still to be decided (Q35, still open). |

Frontier Models are used as they are. The three Knowledge Cloud categories can learn, and **one Roster Consultation can train more than one Knowledge Cloud**, for example the user's On Device Knowledge Cloud and their team's Shared Knowledge Cloud (D35, Q42).

## Core Workflow

| Term | Definition |
| :--- | :--- |
| **Model Inventory** | The full configured pool of models available to a user, and the panel (Panel 2 of the Roster view) that lists them with their connection status, grouped by model category. Its **Roster** column of checkboxes decides which models are in the Model Roster. |
| **Model Roster** | The models checked in the Roster column of the Model Inventory, shown as the Model Roster bar: the chip row above the prompt composer in the Consultation view. A model must be reachable to be checked. "Model Roster" never means the whole Model Inventory. |
| **Active Roster** | The models selected in the Model Roster: the subset that receives the next prompt in parallel. |
| **Roster Consultation** | The core workflow, and the way Alembra discovers and creates Refined Knowledge: broadcasting one prompt across the Active Roster, reviewing the competing responses in a Tabbed or Split-Grid View and the Distillation, and writing the user's Refinement. The models propose, the Distillation Model distills the best elements of their answers, and the user, the Human in the Loop, refines it. No answer is marked best (D46). Only Refinements train the Knowledge Cloud LLMs. |
| **Consultation panel** | The response area of the Consultation view. Vertical tabs on its right edge, **Models**, **Distillation** and **Refinement**, choose what it shows (D38). Models shows a **Model tab** for each Active Roster model, as tabs (Tabbed View) or side by side (Split-Grid View); Distillation shows the **Distillation tab**; Refinement shows the **Refinement tab**. A new prompt opens on Models. |
| **Distillation Model** | *(Formerly Consultation LLM, then Consultation Model; D64.)* A purpose-built model, usually the user's own custom Knowledge Cloud model, that compares and analyzes the Active Roster's responses in a turn and distills the best elements of each, shown in the Distillation tab. As a Knowledge Cloud LLM learns from the user's Refinements, its Distillations start closer to what the user would write. Its output is model output and, like any response, is never training material unless refined. How it is chosen and run is open (Q38). |
| **Distillation tab** | The tab after the Model tabs that shows the Distillation Model's analysis of the responses: where they agree and disagree, likely errors, and the best elements of each, distilled into a draft. It is the usual starting point for the Refinement. Formerly the Summary tab: *Distillation* fits the name, which recalls the *alembic*, a distillation still, and keeps *Consultation* for the whole Roster Consultation (D37, D64). In Alembra, distillation draws the best elements out of several answers for the Human in the Loop to refine. It is not the machine-learning technique called *knowledge distillation*, training a smaller model to imitate a larger one. |
| **Refinement tab** | The tab where the user builds the Refinement: each submitted Highlight appears there, to be moved around and edited. Only what is saved there becomes training material. |
| **Highlight** | An element of a response, or of the Distillation tab, that the user literally highlights because they agree with it, and submits to the Refinement tab. |
| **Contribution Record** | The detailed record of each contribution to a Refinement: which tab and model each Highlight came from, the highlighted text, where it was placed, and how it was edited. It enables later in-depth analysis of the Consultation and the generation of more highly refined training data (Q39). |
| **Refinement** | The user's own answer to a turn, refined with their own knowledge and judgment during a Roster Consultation: correcting what the models got wrong, adding what only they know, and deciding what matters. It usually refines the Distillation, and can draw on elements highlighted in any response, or reference neither (D46). A Refinement holds Refined Knowledge, better than any model's answer, and a saved Refinement is the only training material Alembra uses. For now it qualifies unless it is identical to a response or to the Distillation (D48); stricter criteria will come later (Q37). Human-in-the-loop (HITL) knowledge refinement is the core of Alembra's value: the models propose, the Distillation Model distills, the user decides and refines. |
| **Refined Knowledge** | What a Refinement holds: knowledge the user creates from the models' answers and the Distillation with their own experience and wisdom, better than any of the models' answers. **Discovering and creating Refined Knowledge is Alembra's objective and value proposition.** The models and the Distillation help discover it; only the Human in the Loop creates it. It is the only thing a Knowledge Cloud LLM learns from, so it compounds: the model's next Distillation starts closer to what the user would write. |
| **Human in the Loop (HITL)** | The user, in the role Alembra is built around. The models propose answers and the Distillation Model distills the best of them, but only the user brings the experience and wisdom to decide what is right for their work, correct what the models got wrong and add what only they know. Every training example has passed through the Human in the Loop's hands. |
| **Preference Pair** | A DPO training record `(prompt, chosen, rejected)`: the user's saved Refinement is the chosen side, against every response in the turn that finished (D47). Each Refinement also yields an SFT record `(prompt, refinement)`. A turn with no saved Refinement produces no training record, and a failed response is never paired. |
| **Preference Store** | The long-term store of consultations and Preference Pairs, exportable as JSONL. It lives in the user's own Google Drive, which the client reads and writes directly, with a full local copy on each device (D50). The client reaches it only through the `KnowledgeCloudService` interface ([PreferenceStore.md](PreferenceStore.md), [GoogleDrive.md](GoogleDrive.md)). |

## Platform Components

| Term | Definition |
| :--- | :--- |
| **Knowledge Cloud** | The source-available Alembra backend running in a cloud account. It holds the user's **Distillation Model**, **any other models the user configures** there, and the **Training Pipeline** that updates the models in it that the user is training, with the Gateway, Preference Store and Long-Term Memory that serve them. A **Personal** Knowledge Cloud serves one user; a **Shared** one serves a team or organization. It runs either in the **user's or organization's own cloud account** (Google Cloud first) or as an **Alembra-hosted** option (see Q31). An **On Device Knowledge Cloud** runs on the user's own machine (D35). |
| **Knowledge Cloud LLM** | A hosted open-weight model in a Knowledge Cloud, continually trained when the user chooses to train it; the Distillation Model is often one. Its `LLM_type` is Personal Knowledge Cloud or Shared Knowledge Cloud. |
| **Gateway** | The single configurable HTTP endpoint the Flutter client talks to (LiteLLM + FastAPI). It routes inference to Frontier Model providers, Knowledge Cloud LLMs, and On Device Knowledge Cloud models; keeps API keys server-side; handles CORS; and exposes the Preference Store, memory, and training APIs. It runs in the Knowledge Cloud. On Device Knowledge Cloud models are reached through the Local Model Gateway (D41). |
| **Local Model Gateway** | The Gateway's on-device counterpart: the same codebase running on the user's machine, serving On Device Knowledge Cloud models (Ollama, the machine's hardware, the Local Device Doctor, and the Hugging Face catalog). The desktop app starts it; web users install it once. Its machine is "this device" for On Device models (D41, D42). |
| **Training Pipeline** | The Python (FastAPI + Unsloth) jobs that run on cloud GPU compute in the Knowledge Cloud: Continual Training with QLoRA SFT + DPO, the Eval Gate, and promotion of each new checkpoint to serving. |
| **Configuration Store** | The user's Google Drive (D50), which holds the configuration that follows the user (Model Inventory definitions, Model Roster and Active Roster selections, settings, governance toggles). Device settings stay on the device. Never holds secrets. |
| **Long-Term Memory** | The vector index (Qdrant or Chroma) of past consultations, documents, and imported histories used for retrieval-augmented generation (RAG). It lives in the Knowledge Cloud. |

## Training & Governance

| Term | Definition |
| :--- | :--- |
| **Continual Training** | How a Knowledge Cloud LLM learns: approved Refinements and their Preference Pairs are trained into new checkpoints on a schedule or once enough new data has arrived (see Q34). |
| **Voice input** | Dictating a prompt into the prompt composer with the microphone at its right end. The user can edit while it listens; it turns off after 10 seconds (configurable) or when Consult sends the prompt (D39). |
| **Capture** | Recording a Roster Consultation's analytics and training data (responses, Refinements, the Contribution Record, Preference Pairs) in the Preference Store. **Capture always happens, and is decoupled from training** (D36): the data can be used for reporting only, trained into a model configured later, or trained into several models at once. |
| **Training Mode** | Whether, and how, a Knowledge Cloud model is being trained: **Not training**, **Continuous** (as new Refinements arrive), or **Batch** (on a schedule: nightly, weekly, or when enough new data arrives). Shown on the model in the Model Inventory: an infinity glyph for Continuous, a repeating-calendar glyph for Batch. Frontier Models are never trained. |
| **Eval Gate** | The automated regression check every newly trained checkpoint must pass before it is promoted into daily use. |
| **Re-Hydration** | Replaying the accumulated, approved dataset onto a newly released base model so the Knowledge Cloud LLM's tailored behavior carries forward. |
| **BYOM Governance** | Per-model controls marking each Model Inventory entry as *training-eligible* or *RAG-only*. |
| **Data Steward** | A proposed Shared Knowledge Cloud role that reviews and approves Preference Pairs before shared training, to prevent weight poisoning. Part of the guardrails still to be decided (Q35). |
| **Local Device Doctor** | The page that checks whether the user's machine can run On Device Knowledge Cloud models (the Local Model Gateway, CPU, GPU and memory, disk, Ollama, Hugging Face) and offers a fix for each problem, without ever running a command silently. |
| **Offline Lock** | A one-click mode that disables all external network calls, so only On Device Knowledge Cloud models can be consulted. |
| **Smoke test** | The short check that an On Device Knowledge Cloud model runs on this device: whether it is in Ollama, whether a short deterministic prompt streams and stops cleanly, and its load time, speed, GPU memory and capabilities. It runs after a download or an import and with **Test connection**. |
| **Fit badge** | The monochrome mark of whether an On Device model fits this device's GPU at its context window: ● Fits GPU, ▲ Tight fit, ■ Too large (runs slowly across CPU and GPU), ▲ No GPU (runs on the CPU) (D40). |
| **Blind Mode** | A Roster Consultation mode that hides model identities while the user reviews the responses and writes the Refinement. |

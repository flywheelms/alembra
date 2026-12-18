# Alembra Core Lexicon

The canonical vocabulary used across Alembra documentation, UI copy, and code. When another document disagrees with this one, this one wins.

## Products

| Term | Definition |
| :--- | :--- |
| **AlembraPro** | The standalone, single-user product. A Flutter client (desktop or web browser) paired with a local or self-hosted backend (Gateway + Training Daemon) on a 24 GB GPU machine that runs the full flywheel end to end. |
| **AlembraTeam** | The lightweight client configuration for members of an organization. Same Flutter client (desktop or web browser), with local training hidden; connects to AlembraEnterprise. No GPU required. |
| **AlembraEnterprise** | The shared organizational backend: aggregates preference pairs from AlembraTeam users, applies PII scrubbing and Data Steward review, trains and publishes Team LLMs, and serves the web client. |

All three products are 100% open source under the Apache License 2.0.

## Core Workflow

| Term | Definition |
| :--- | :--- |
| **Model Inventory** | The full configured pool of models available to a user, and the panel (Panel 2 of the Roster view) that lists them with their connection status, grouped by `LLM_type`: Frontier models (Gemini, Claude, OpenAI, and others via LiteLLM, bring-your-own-key), Personal Cloud models (such as the user's own trained model on their AlembraPro backend), On Device models (open-weight models served by Ollama), and Shared Cloud models (published Team LLMs). Its **Roster** column of checkboxes decides which models are in the Model Roster. |
| **`LLM_type`** | Where a Model Inventory entry runs; every entry has exactly one. **Frontier**: a third-party provider's cloud. **Personal Cloud**: the user's own backend on a remote or cloud server. **On Device**: the user's own machine. **Shared Cloud**: the organization's AlembraEnterprise server. Each type has its own color and icon in the app (see [BrandGuidelines.md](BrandGuidelines.md#4-color-the-roster-palette)). In code: `LlmType.frontier`, `personalCloud`, `onDevice`, `sharedCloud`. |
| **Model Roster** | The models checked in the Roster column of the Model Inventory, shown as the Model Roster bar: the chip row above the prompt composer in the Consultation view. A model must be reachable to be checked. "Model Roster" never means the whole Model Inventory. |
| **Active Roster** | The models selected in the Model Roster: the subset that receives the next prompt in parallel. |
| **Roster Consultation** | The core workflow: broadcasting one prompt across the Active Roster, reviewing the competing responses in a Tabbed or Split-Grid View, and selecting the Winner(s) to grow the training dataset. |
| **Winner** | A response the user selects as best in a Roster Consultation turn. A turn may have more than one Winner. |
| **Loser** | A response in the same turn that the user did not select. |
| **Preference Pair** | The training record `(prompt, winner, loser)` produced by a Roster Consultation; used for DPO. Each Winner also yields an SFT record `(prompt, winner)`. |
| **Preference Store** | The backend-owned database of consultations and Preference Pairs (SQLite in AlembraPro, PostgreSQL in AlembraEnterprise), exportable as JSONL. The client reaches it only through a repository interface. |

## Platform Components

| Term | Definition |
| :--- | :--- |
| **Gateway** | The single configurable HTTP endpoint the Flutter client talks to (LiteLLM + FastAPI). It routes inference to Ollama, frontier providers, and Team LLMs; keeps API keys server-side; handles CORS; and exposes the Preference Store, memory, and training APIs. It runs on `localhost` or on a remote server for AlembraPro, and inside AlembraEnterprise for AlembraTeam. |
| **Training Daemon** | The Python (FastAPI + Unsloth) service that runs QLoRA SFT + DPO training, the Eval Gate, and GGUF export. |
| **Configuration Store** | Firestore, which holds all configuration data (Model Inventory definitions, Model Roster and Active Roster selections, settings, governance toggles). Never holds secrets. |
| **Long-Term Memory** | The vector index (Qdrant or Chroma) of past consultations, documents, and imported histories used for retrieval-augmented generation (RAG). |
| **Team LLM** | An organization's shared open-weight model, trained by AlembraEnterprise on steward-approved Preference Pairs and published into every AlembraTeam user's Model Inventory. Its `LLM_type` is Shared Cloud. |

## Training & Governance

| Term | Definition |
| :--- | :--- |
| **Eval Gate** | The automated regression check every newly trained checkpoint must pass before it is promoted into daily use. |
| **Re-Hydration** | Replaying the accumulated, approved dataset onto a newly released base model so tailored behavior carries forward. |
| **BYOM Governance** | Per-model controls marking each Model Inventory entry as *training-eligible* or *RAG-only*. |
| **Data Steward** | An AlembraEnterprise role that reviews and approves Preference Pairs before team-wide training, to prevent weight poisoning. |
| **Offline Lock** | A one-click mode that disables all external network calls. |
| **Blind Mode** | A Roster Consultation mode that hides model identities while the user selects Winners. |

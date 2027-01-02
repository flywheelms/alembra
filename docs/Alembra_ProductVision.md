# Alembra — Product Vision

> **Models change. You retain and build on what you learn.**

## 1. The Problem
Today's AI landscape forces individuals and organizations into an unsustainable trade-off:
* **Cloud Dependency & Fragility:** Relying solely on frontier SaaS APIs exposes critical workflows to outages, rate limits, pricing shifts, and data lock-in.
* **Knowledge That Never Accumulates:** Every chat with an OpenRouter Model starts from zero. The judgment a professional applies when they highlight the best elements of the answers, and the corrections they make to them, are thrown away, and local chat UIs and fine-tuning pipelines live in completely separate worlds. Most professionals and teams also do not have GPU workstations on every desk to train models themselves.
* **Fragmented Organizational Knowledge:** Across a company or consultancy, team members use different OpenRouter Models (Gemini, Claude, OpenAI) with no shared memory of what worked. When an employee leaves, or when a new base model drops, their accumulated prompts, reasoning standards, and institutional judgment vanish.

## 2. The Vision
**Alembra** is the free, source-available (BSL 1.1), **consumer-grade Knowledge Distillation & Refinement Environment** that turns everyday prompting into permanent, continuously improving intelligence, for one person or a whole organization.

**Useful from the first question.** Many individuals will benefit immediately from Alembra's accelerated research and document generation features, long before implementing a personal or team **Knowledge Cloud**. Ask several models at once, read one Distillation of their best elements instead of every answer in turn, then refine it into a finished document you can download as Markdown or PDF. A Knowledge Cloud then builds on the Refinements the user has already saved.

**Consumer-grade: anyone can create and train a special-purpose model of their own** (D104). Any person, team or organization can capture and refine their intellectual property in a model they own, without an ML team, a labeling project or a GPU cluster. Their everyday work is the training data: they ask, compare and refine, each saved Refinement becomes Preference Pairs they review, and their Knowledge Cloud trains, tests and deploys the model in accounts they own. A special-purpose model trained on their own Refined Knowledge beats a general-purpose one on their work, and because the Refined Knowledge is theirs, it can retrain the next good open base model: the knowledge outlives any one model.

**What an IDE is to code, Alembra is to knowledge.** An integrated development environment brings everything a developer needs to write, run, test and improve code into one place. Alembra does the same for knowledge: it asks several models (run), lays their answers side by side with a Distillation of the best elements (inspect), lets the user refine them with their own knowledge and judgment (edit), and trains the user's own model on the result (build). It also looks and works like the IDE many of its users already know: a VS Code layout, VS Code's keyboard shortcuts where they fit, and a command palette.

**The objective is the discovery and creation of Refined Knowledge, leveraging the experience and wisdom of the Human in the Loop (HITL).** Models are fast at proposing answers and AI is good at finding the best elements among them, but neither knows what is right for the user's work. The user does.

Every **Roster Consultation** follows one workflow:
1. **Several models answer** the same prompt: OpenRouter Models, On Device Knowledge Cloud and the user's own Knowledge Cloud models. Each sees the question differently, which is how the best elements are discovered.
2. **A model the user picks distills them.** The Distillation Model, any model the user picks for the turn, often their own Knowledge Cloud model, compares and analyzes the answers and writes a **Distillation** of the best elements of each.
3. **The Human in the Loop refines the Distillation** with their own knowledge and judgment, drawing on elements of any answer, or writes their own from scratch. The result is **Refined Knowledge**, better than any of the models' answers.
4. **The user's model learns it.** Alembra captures the Refinement and **continually trains the models you choose to train in your Knowledge Cloud**, which holds the models you configure there, any of which can be your Distillation Model, and the Training Pipeline that updates them, so your knowledge and judgment are decoupled from any single vendor or set of model weights. Because that model also writes the Distillations, each Distillation starts closer to what the user would write, and the knowledge compounds. When a frontier vendor changes its prices, when team members rotate, or when a superior open-weight model is released, what you have learned stays with you and keeps improving.

**Human-in-the-loop knowledge refinement.** The models only propose answers. No answer is marked best. AI, usually the user's own custom Knowledge Cloud model, writes a **Distillation** of the best elements of the answers. The user then writes their own answer with their own knowledge and judgment, usually by refining the Distillation, drawing on elements of any answer, or referencing neither: correcting what the models got wrong, adding what only they know, and deciding what matters. This **Refinement** holds Refined Knowledge, better than any of the models' answers. **A saved Refinement is the training material, and without one the Distillation is (D81).** The Distillation is the new knowledge distilled from the answers; the Refinement improves on it with what only the user knows. A Distillation written by a RAG-only model, such as an OpenRouter Model, is never training material, and OpenRouter Model answers are always reference-only. So what a Knowledge Cloud LLM learns from is always new knowledge, distilled or refined, never a copy of any one model's answer. This is the heart of the value proposition, and it matters for the training restrictions in some frontier providers' terms (Q5). For now, a Refinement qualifies unless it is identical to an answer or to the Distillation; stricter criteria will be defined and implemented later (Q37).

## 3. One Alembra, Four Model Categories
There is **one version of Alembra**. Every feature is available to every user; what a user gets depends on which model categories they configure. The canonical definitions are in [CoreLexicon.md](CoreLexicon.md).

| Category | What it is | Learns from your Consultations? |
| :--- | :--- | :--- |
| **OpenRouter Models** | Third-party hosted models (OpenAI, Anthropic, Google, Meta, and others) through the user's own accounts. See [FrontierModelLibrary.md](FrontierModelLibrary.md). | No |
| **On Device Knowledge Cloud** | LLMs running on the user's own GPU workstation through Ollama: trained On Device Knowledge Cloud LLMs and plain open-weight models alike. Works offline and under Offline Lock. | **Yes**: on the user's own GPU workstation (where it trains is open, Q42) |
| **Personal Knowledge Cloud** | A hosted LLM belonging to one user, continually trained with the knowledge acquired during that user's Roster Consultations. | **Yes**: from one user |
| **Shared Knowledge Cloud** | A hosted LLM shared by a team or organization, continually trained with the knowledge acquired during its members' Roster Consultations. | **Yes**: from every member |

A new user can start with OpenRouter Models alone and add a Personal Knowledge Cloud, On Device Knowledge Cloud models, or membership of a Shared Knowledge Cloud whenever they choose. All four categories sit side by side in one **Model Library**:
* **Model Library:** The full configured pool of models, grouped by category.
* **Model Roster:** The models checked in the Model Library, shown as a row of chips above the prompt composer.
* **Active Roster:** The models selected in the Model Roster to receive the next prompt in parallel.
* **Roster Consultation:** The core workflow: broadcasting one prompt across the Active Roster, reviewing competing responses in a Tabbed or Split-Grid View and the Distillation of their best elements, and refining it into Refined Knowledge, the only training material.
* **Refinement:** The user's own answer, refined with their own knowledge and judgment. It usually refines the Distillation, and can draw on elements of any answer, or reference neither. It holds **Refined Knowledge**, the user's personal knowledge and the preferred training material; a turn without one trains on its Distillation (D81).

## 4. Knowledge Clouds
A **Knowledge Cloud** is the source-available Alembra backend running in a cloud account: the Gateway, the Preference Store, Long-Term Memory, the Training Pipeline, and serving of the Knowledge Cloud LLM.

| | Personal Knowledge Cloud | Shared Knowledge Cloud |
| :--- | :--- | :--- |
| **Belongs to** | One user | A team or organization |
| **Learns from** | That user's Roster Consultations | Every member's Roster Consultations |
| **Runs in** | The user's own cloud account, or Alembra-hosted | The organization's own cloud account, or Alembra-hosted |
| **Guardrails** | The user's own click is ground truth | To be decided (see [§ 6](#6-shared-knowledge-clouds-for-teams-and-organizations)) |

**Where a Knowledge Cloud runs.** There are two options:
* **In your own cloud account.** The user or organization provides a cloud account with virtual compute, and Alembra deploys the source-available backend into it. **Google Cloud is the first, and possibly only, target.** The data, the dataset, and the trained weights stay in an account the user controls.
* **Alembra-hosted.** For users who do not want to run a cloud account. What this option includes, and how it is paid for, is still open (Q31).

Training runs on GPU compute in the Knowledge Cloud. **Nobody needs a GPU workstation to benefit from Alembra.** A GPU workstation is only needed for an On Device Knowledge Cloud.

**On Device Knowledge Cloud.** The user's own GPU workstation can host a Knowledge Cloud too: LLMs running in Ollama that learn from the user's Roster Consultations, alongside plain open-weight models used as they are (D35). It keeps learning and working with no network at all. **One Roster Consultation can train several Knowledge Clouds at once**, for example a user's On Device Knowledge Cloud and their team's Shared Knowledge Cloud. Where on-device training runs (on the local GPU, or in a cloud Knowledge Cloud and then exported to the device), and how a Consultation chooses which Knowledge Clouds it trains, are open (Q42).

## 5. Core Architectural Pillars

### 1. Decoupled, Model-Agnostic Permanence
Your intelligence is your dataset, not your current weights:
* **Long-Term Memory (RAG):** Past conversations, documents, and imported histories live in the Knowledge Cloud's vector store, so any newly loaded model immediately inherits context.
* **Judgment (Preference Store):** Every Consultation is stored in a portable Preference Store in the user's own Google Drive, exportable as JSONL. Each saved Refinement yields the training records: an SFT record `(prompt, refinement)` and DPO Preference Pairs `(prompt, chosen, rejected)` against every response that finished, ready for Supervised Fine-Tuning (SFT) and Direct Preference Optimization (DPO).

### 2. High-Velocity Roster Consultation UX
* **Cross-Platform & Web-Ready UX:** Because Alembra's Flutter client is strictly decoupled from inference, storage, and training, the exact same codebase compiles natively for **Windows, macOS, and Linux** as well as **modern web browsers (WASM / PWA)**. The client talks to one configurable Gateway URL.
* **Parallel Fan-Out:** Submit one prompt simultaneously to an Active Roster that mixes OpenRouter Models, On Device Knowledge Cloud, and Knowledge Cloud models.
* **Keyboard-First Navigation:** Every view, panel, tab and response is a keystroke away, for professionals and everyday users alike, so the work never waits on the mouse or trackpad. VS Code's shortcuts are used wherever the action is analogous, and a VS Code key never gets a different meaning. A command palette and quick open reach any command or consultation by name, and the arrow keys walk through every turn. Every key can be changed, conflicts show at once, and VS Code keybindings can be imported.
* **Hybrid Layout:** Defaults to a clean **Tabbed View** (`Alt+1..N`) for 3+ models, with a one-click toggle to a **Split-Grid View** on wide monitors.
* **Three Kinds of Tab:** A **Model tab** for each Active Roster model; a **Distillation tab**, where the **Distillation Model**, any model the user picks for that turn (often their own custom Knowledge Cloud model), compares and analyzes the responses and distills the best elements of each; and a **Refinement tab**, where the user writes their Refinement. Vertical tabs on the right, **Models**, **Distillation** and **Refinement**, keep the models apart from the Distillation and the Refinement; a new prompt opens on Models.
* **In-Place Refinement:** You write your Refinement in the Refinement tab, drawing on the Distillation and any response, without leaving the Consultation. Refining is what creates training material: the Refinement is the training target, and every response is kept as its rejected side, so each Refinement teaches the model the knowledge the user added.

### 3. Continual Training & Safety Gates
* **Capture Is Decoupled from Training:** Every Consultation's analytics and training data are always captured in the Preference Store. Whether any model is trained on them, and which models, is chosen separately (D36): the data can serve reporting alone, train a model that is configured later, or train several models at once.
* **Continual Training:** In the Knowledge Cloud, approved Refinements and their Preference Pairs are trained into the Knowledge Cloud LLM with **QLoRA SFT + DPO** (Unsloth) on cloud GPU compute. Each Knowledge Cloud model has a **Training Mode**: not training, **continuous**, or **batch** on a schedule, shown on the model in the Model Library. No ML engineering is required.
* **Pre-Promotion Eval Gate:** Every newly trained checkpoint is tested against a regression benchmark suite before it is promoted to serving. A failed checkpoint is never served, and the previous one can be restored instantly.
* **Shared Guardrails:** Before shared training, a Shared Knowledge Cloud may apply PII scrubbing and Data Steward review. These guardrails are still to be decided (§ 6).

### 4. One-Click Base Model Re-Hydration
When a superior open-weight model is released, neither individuals nor teams start from scratch. The Knowledge Cloud replays the accumulated preference dataset onto the new base weights, carrying months of tailored reasoning forward onto the latest open-weight architecture.

### 5. Ownership & Zero Lock-In
* **Source-Available (BSL 1.1):** Zero license-gating: every feature is free for individuals, organizations, and commercially hosted Knowledge Clouds. The whole backend can be deployed into an account the user or organization owns. Only a commercial competing user interface or white-labeled client needs a Commercial License (see [LicenseConsiderations.md](LicenseConsiderations.md)).
* **Your Data in Your Accounts:** In a self-run Knowledge Cloud, prompts, Preference Pairs, memory, and weights stay in the user's own cloud account, and On Device Knowledge Cloud models keep working with no network at all. The Alembra-hosted option trades some of that control for convenience, and says so plainly.
* **BYOM Governance:** Explicit per-model controls govern which outputs feed RAG archiving versus Continual Training.
* **Tight Data Control When Needed:** Deleting a consultation with its data removes it from Google Drive and erases it from every device's local copy (D73). Two Account settings, both off by default, tighten that for sensitive research or regulated data: **Skip the Trash when deleting** (D72) and **Erase this device's copy when signing out** (D74). The limits deletion cannot reach are documented in [GoogleDrive.md](GoogleDrive.md#deleting-sensitive-data).

## 6. Shared Knowledge Clouds for Teams and Organizations
A Shared Knowledge Cloud turns Alembra into an organizational intelligence platform:
* **No Hardware Bottleneck:** A 30-person consultancy does not need 30 GPU workstations. Everyone runs Alembra on their existing machine or in a browser, while the Shared Knowledge Cloud trains and serves the shared model in everyone's Model Library.
* **Institutional Judgment Stays:** When a senior partner or principal engineer leaves, their prompts, reasoning standards, and formatting preferences normally leave with them. With Alembra, their Refinements stay behind and build up inside the Shared Knowledge Cloud LLM.
* **Unified Frontier Usage:** If half the team prefers Claude for code and the other half prefers Gemini for strategy, everyone keeps their preferred OpenRouter Models while their Refinements train one shared model. (See the frontier terms-of-service question, Q5.)
* **Concurrent Serving:** When 20 members query the shared model at once, it is served by a continuous-batching server such as **vLLM** or **SGLang** behind the same OpenAI-compatible Gateway API, so the client is unchanged.

**Guardrails, to be decided (Q35).** These proposals carry over from earlier designs:
1. **Curation & Stewardship (preventing weight poisoning):** For one user, their click is ground truth. On a team, a junior hire's preferences should not automatically override a principal's standards. Options include a **Data Steward** review gate or weighted voting by role.
2. **Client Confidentiality (weights vs. RAG):** Consultancies cannot let Client A's proprietary data leak into shared weights and surface in Client B's session. A proposed boundary: client-specific facts stay in access-controlled RAG; only de-identified reasoning, methodology, and style feed the shared weights, after a PII and entity-redaction pass.
3. **Membership:** Who may join, how a member's Consultations contribute (always, or opt-in), and how this relates to the member's Personal Knowledge Cloud.

## 7. Target Audience
**One model gives you an answer. A roster gives you perspective. Alembra turns perspective into refined knowledge you own.** Alembra is for people whose accuracy, judgment and evolving knowledge are too valuable to rent from one vendor. The site's [Who it's for](https://alembra.org/#who) section presents these audiences.

| Audience | Who | The risk today | What Alembra gives them |
| :--- | :--- | :--- | :--- |
| **High-stakes professionals** | Executives, attorneys, clinicians, financial analysts, architects, principal engineers, consultants | Confident, polished, wrong answers | Several models at once, and a Turn Distillation that audits each answer before it synthesizes (D68) |
| **Researchers and analysts** | Researchers, journalists, policy and market analysts, due-diligence teams | Shared blind spots, and the dissenting answer lost | Agreement strength, flags on agreement that may be a shared blind spot, the root causes of disagreement, the minority view kept; each turn records its Distillation Model and configuration version (D67, D69) |
| **Model trainers and AI builders** | Fine-tuning practitioners, applied AI teams, builders of domain models | Scarce preference data, detached from real prompts | Refinements from real consultations, or the Distillation where there is no Refinement, and their Preference Pairs, exported as JSONL for SFT and DPO. A model's answer is never the chosen side, and an OpenRouter Model's output is never training material (D47, D81) |
| **Organizations with hard-won expertise** | Engineering organizations, advisory firms, boutique practices, R&D departments | Institutional knowledge that evaporates | A Shared Knowledge Cloud in the organization's own cloud (27.4) |
| **Privacy-conscious teams** | Healthcare, legal, finance and others careful about where data goes | Sensitive context sent to one cloud API | On Device Knowledge Cloud models beside OpenRouter Models, per-model training switches, Offline Lock, deletion that reaches Drive and every device, and optional settings to skip Drive's Trash and erase a device's copy at sign-out (D72 to D74). Alembra makes no compliance claims; Frontier providers' terms apply |
| **Engineering leaders avoiding lock-in** | CTOs, VPs of Engineering, technical leads | One vendor, model drift, leaderboards that don't reflect their work | Side-by-side comparison on real prompts; refined knowledge kept as data, so switching models loses nothing (Re-hydration, 27.3) |
| **Independent experts** | Solo consultants, technical authors, advisors, fractional executives | Generic AI pulling their thinking toward the average | A Personal Knowledge Cloud trained on their own refinements (27.2) |

No GPU is required; On Device Knowledge Cloud models are an option for those who have one.

**Built for** people and teams whose decisions carry consequences, who weigh competing perspectives for a living, care where their data goes, and want their use of AI to build something that lasts. **Not built for** quick one-off questions where any single answer is good enough.

**Messaging themes.** Use these where they fit; each must stay true to the product:
* **Ownership:** *Stop renting intelligence. Start compounding your own.*
* **Epistemic rigor:** *Every model has a blind spot. Alembra shows you where, before you act.*
* **Institutional memory:** *Your best judgment shouldn't vanish when the chat tab closes.*
* **No lock-in:** *Keep the knowledge, swap the models.*
* **Audit first:** *Don't average five guesses. Audit the roster, expose the errors, refine the answer.*
* **Tight control:** *Delete means deleted: from your Drive and every device.* Name its limits alongside it.
* **From use to asset:** *Every consultation you refine can make your next model smarter.* Only refined answers train, never a Distillation alone (D47).

Avoid claims the product cannot back: the Distilled Response is a starting point for the user's Refinement, not an authoritative answer; Alembra holds no compliance certifications; model switching keeps the user's data but retraining takes time.

Initial supported clients: **Chrome** (web) and **Linux desktop**, both thoroughly tested. Other desktop platforms and browsers are built from the same codebase on a best-effort basis.

## 8. Day-1 Design Discipline
The client reaches storage, inference, memory, and training only through repository interfaces backed by the configured Gateway. Moving a user from OpenRouter Models alone to a Personal Knowledge Cloud, or adding a Shared Knowledge Cloud, is then a configuration change, not a rewrite.

## 9. North Star Metric
The transition from **renting intelligence** to **owning it**, measured by how often a user's Personal or Shared Knowledge Cloud LLM wins blind side-by-side Roster Consultations against OpenRouter Models on real domain tasks.

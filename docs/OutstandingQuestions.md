# Outstanding Questions

Open design decisions for Alembra. When a question is resolved, record the decision in the **Resolved** section and update the affected documents.

---

## Priority — Blocks Release 27.1 Design

### Q1. Firestore vs. sovereignty and air-gapped operation
Firestore is the store for all configuration data. It is a Google Cloud service, which conflicts with several existing commitments:
- **Offline Lock / air-gapped mode** (EP-015) promises zero external network calls.
- **Zero telemetry** and "all data on hardware the user owns or controls" (Alembra and AlembraPro visions).
- **AlembraEnterprise** is described as self-hosted on-prem or in a private VPC; some organizations will not allow a Google Cloud dependency.

Options:
- **(a)** Firestore everywhere, relying on the SDK's offline cache. Simplest, but air-gapped mode only works after a first online sync, and the sovereignty claims must be softened.
- **(b)** A configuration repository interface with a Firestore adapter as the default, plus a local adapter (for example, a JSON/SQLite store behind the Gateway) for air-gapped and self-hosted deployments.
- **(c)** Firestore for AlembraPro only; AlembraEnterprise uses its own PostgreSQL.

Also decide: which Firebase project owns the data (one per user/organization, or a shared Alembra project), and whether a Firebase account becomes a prerequisite for open-source contributors running Alembra locally.

### Q2. Confirm the backend-owned Preference Store *(applied; please confirm)*
To let AlembraPro run in a browser (decision A3) with a fully decoupled UX (decision A2), the docs now say the Preference Store is owned by the backend (SQLite behind the Gateway for AlembraPro), not by the client (the earlier `drift` / `sqlite3.wasm` plan). Browser storage can be cleared, so it must never be the only copy of the dataset.
- Confirm this direction.
- Should the client also keep an offline cache (for example, `drift` on desktop) that syncs to the backend?

### Q3. Multiple Winners and how Preference Pairs are formed
When a user selects two Winners out of four responses:
- Is every Winner × Loser combination a DPO pair (2 × 2 = 4 pairs), or only the top Winner against each Loser?
- How are ties recorded, and how is "all responses are bad" recorded? (That is useful negative signal and could prompt the user to write or edit a better answer.)

### Q4. Multi-turn Roster Consultations
After a Winner is selected in turn 1, what history does each model see in turn 2?
- **Winner carries forward:** every model continues from the winning response (one shared thread).
- **Parallel threads:** each model continues its own conversation.
- **User choice per consultation.**

### Q5. Frontier terms of service and training eligibility
OpenAI, Anthropic, and Google terms restrict using model outputs to develop competing models. The core loop trains on Winners, which are often frontier outputs, and AlembraEnterprise distills them into a shared Team LLM.
- Should BYOM Governance default each frontier provider to *RAG-only* according to its terms, with users opting in to *training-eligible*?
- Should every Preference Pair record its provider, model, and timestamp so ineligible data can be filtered out later?
- Seek legal review before marketing AlembraEnterprise as distilling frontier models.

### Q6. Open-weight base model licenses
Llama, Gemma, and other base models have their own terms for fine-tuned derivatives and redistribution. Should each checkpoint record its base model's license, and should AlembraEnterprise block publishing when the license is incompatible?

---

## Product & Roadmap

### Q7. Blind Mode timing
The North Star metric (local/Team LLM win rate in blind consultations) cannot be measured until EP-015 in Release 27.4. Should Blind Mode (hidden model names, shuffled order) move into Release 27.1 and perhaps become the default? It would also remove brand bias from the training data.

### Q8. Eval Gate contents
What does the "regression benchmark suite" contain? A proposal: a held-out slice (about 10%) of the user's own consultations as the primary promotion test (the local model's win rate against prior Winners), plus a small general benchmark to catch catastrophic forgetting.

### Q9. Apple Silicon
Decision A4 requires a 24 GB NVIDIA GPU, and Apple Silicon has been removed from the AlembraPro audience. Should Mac support return later through a separate training path (for example, MLX-LM)? Mac users can still run the client against a remote NVIDIA backend.

### Q10. Remote AlembraPro backend
Decision A4 allows the AlembraPro backend to run on a remote or cloud GPU server. What protects that Gateway (authentication, TLS, single-user tokens), and is that work in scope for Release 27.1?

### Q11. AlembraEnterprise product vision
There is no dedicated AlembraEnterprise vision document; it is currently covered in [AlembraTeam_ProductVision.md](AlembraTeam_ProductVision.md). Split it into its own document, or rename the file to cover both products?

### Q12. Single-model default vs. fan-out
Should every prompt go to the whole Active Roster, or should the default be a single model with a "Consult Roster" key to fan out? Fan-out multiplies frontier API cost, and deliberate consultations may produce cleaner training signal. Should a per-consultation cost and latency meter be added to EP-003?

---

## Onboarding & Frontier Model Inventory

Open items from the Engineering Priorities in [FrontierModelInventory.md](FrontierModelInventory.md): first consultation within 2 minutes (E1), bring existing vendor accounts (E2), and a broad, constantly evolving model choice (E3).

### Q25. A Gateway on first launch
All provider access goes through the Gateway (A2), and API keys are stored only there (D7). For AlembraPro the Gateway runs on the user's own GPU backend, so a new user must install and start a backend before any Frontier model answers, which alone breaks the 2-minute target (E1). Options:
- **(a)** An **Alembra-hosted starter Gateway** serves Frontier and free-tier models on first launch. The user switches the Gateway URL to their own backend later. This works for desktop and web, but Alembra then runs a service that holds user keys and sees their prompts, which conflicts with the "data on hardware the user owns or controls" commitment (see Q1).
- **(b)** A **lightweight Gateway built into the desktop app** for Frontier models only. No hosted service is needed, but the web app is not covered, and there are two Gateway implementations to keep in step.
- **(c)** An **Alembra-funded trial** on the starter Gateway: a few free consultations with no sign-in at all. This has the least friction, but Alembra pays for the tokens and has to prevent abuse.

Also decide: where Winners and Preference Pairs from first-run consultations are stored before the user has a backend, and whether they move to the Preference Store when one is connected (see Q2).

### Q26. Existing subscriptions and vendor terms
Consumer chat subscriptions (ChatGPT Plus, Claude Pro, Gemini subscriptions) do not include API access, and some vendors restrict third-party apps from using a consumer login. A user whose login is used against the terms may lose their account.
- Confirm, for each vendor, whether any officially permitted route lets a third-party app use a consumer subscription. Record the result in the catalog's `subscriptionAccess` field.
- Until a vendor permits it, E2 means connecting existing vendor *accounts* (OAuth or a guided key deep link), not chat subscriptions. Agree this wording.

### Q27. The remote model catalog
E3 needs the Frontier list to change without an app release. Proposed in [FrontierModelInventory.md](FrontierModelInventory.md#the-catalog): global read-only Firestore documents at `catalog/frontier/models/{catalogId}`, filled by a scheduled job from provider models endpoints and OpenRouter's models API, and published only after a person reviews the changes.
- Approve the location and fields. Global catalog documents are a new kind of Firestore data, and Q1 applies to them too: an air-gapped install needs a bundled or locally hosted copy.
- Who reviews and publishes catalog changes, and how often?
- What happens to a user's Model Inventory when a catalog model is deprecated: a notice and suggested successor only, or automatic replacement?

### Q28. Free tiers that train on prompts
Some free API tiers allow the vendor to use prompts and responses to improve their products. That clashes with Alembra's privacy commitments and with Offline Lock.
- Show a badge on those models, leave them out of the default first-run selection, or both?
- Should BYOM Governance or a privacy setting let a user hide them altogether? See also Q5, which covers using the outputs for training.

### Q29. First-run action and free-tier limits
- Which single primary action does the first-run screen offer: the starter Gateway (Q25), "Connect with OpenRouter (1-click)", or a Google free-tier sign-in?
- Define the E1 clock: from first launch to the first streamed token?
- Free tiers are tightly rate-limited, and the first prompt fans out to the whole Active Roster (see Q12). How many free models are pre-selected, and should requests to the same provider be staggered? What does the "free limit reached" state look like?

### Q30. Direct and aggregator routes to the same model
Many models are reachable both directly (with the vendor's key) and through OpenRouter. Aggregators may add a fee and route through another company, which affects cost, privacy, and BYOM Governance.
- Does each model appear once in the Model Inventory with a chosen route, or once per route?
- Which route is preferred when both are connected, and can the user override it in Panel 3?
- Does the `provider` field (for example, `Anthropic via OpenRouter`) record the route so Preference Pair provenance stays accurate (see Q5)?

---

## UX Layout

Open items from the VS Code–style layout review. See [UX_Layout.md](UX_Layout.md) for context.

### Q16. Panel 1 glyph order
The set of Panel 1 views is decided (see [UX_Layout.md](UX_Layout.md)). What order should the glyphs appear in, and which views should be visible by default versus revealed as features ship?

### Q18. Settings: modal or view?
Settings opens in a modal today. A modal blocks watching a response stream while it is open, and VS Code itself moved settings into a tab. Keep the modal, or make Settings a view that uses Panels 2 and 3?

### Q19. Winner and Blind Mode markers
Proposed: a ★ on Winner tabs; A/B/C tab labels in place of model names in Blind Mode.

### Q21. Narrow-window behavior
Proposed: Panel 2 collapses on narrow browser windows while Panel 1 stays visible. What is the minimum supported window width?

### Q22. Keyboard shortcut conflicts in Chrome
Test each shortcut in a Chrome tab and in an installed PWA window on Linux, especially `Ctrl+N`, `Ctrl+P`, `Ctrl+Tab`, `Ctrl+1`, `F1`, `F11`, `Ctrl+=`/`Ctrl+-`, `Ctrl+PageUp/PageDown`, `Ctrl+K`, `Alt+1..9`, and `Alt+W`. Users can now change any key a browser takes. The current rule (see [UX_Layout.md](UX_Layout.md#keyboard-shortcuts)) keeps the same keys everywhere and marks the keys a browser may take. Should web get different keys for those actions instead?

### Q24. Analytics for alembra.org
Share links now carry source tags (D14), but GitHub Pages has no visitor analytics, so nothing reads them yet. Should alembra.org add a cookieless, privacy-focused analytics tool (self-hosted or hosted)? If so, the site's "no third-party requests" and "no telemetry" wording must be updated to say what is measured.
---

## Proposals Awaiting a Decision

These ideas came out of the consistency review. Each needs a yes, no, or later decision before it goes on the roadmap.

| # | Proposal | Benefit |
| :--- | :--- | :--- |
| P1 | **Edit the Winner during the consultation** (not only in EP-005 curation) | Produces a better training example than any model generated |
| P2 | **One-tap reason tags** (correct, concise, tone, format, code works) | Richer training signal; faster Data Steward review |
| P3 | **Merge mode:** a model combines the best parts of several responses; the approved result becomes a Winner | Better training examples |
| P4 | **Roster recommendations** from win rates by task type, eventually answering locally first and consulting frontier models only on request | Lower cost; directly advances the North Star |
| P5 | **LoRA adapters per domain or client** instead of one merged model | Cheaper retraining; stronger client isolation in AlembraEnterprise |
| P6 | **Published open preference-dataset format** (versioned JSONL schema with provenance) | Makes "zero lock-in" concrete; supports Q5 and Re-Hydration |
| P7 | **Expose the trained model and memory** as an OpenAI-compatible API and MCP server for other tools | Value beyond the Alembra window |
| P8 | **Rater-agreement weighting** in AlembraEnterprise | Turns "weighted voting by role" into a working mechanism |

---

## Housekeeping

- **H1.** Rename `LICENSE.md` and `NOTICE.md` to `LICENSE` and `NOTICE`? Apache 2.0 conventions (and section 4(d)'s "NOTICE text file") expect the plain names; links currently point to the `.md` files.
- **H2.** Verify that the chosen Flutter HTTP client (`dio` or `package:http` with a Fetch-based client) streams SSE token-by-token in Chrome; some web adapters buffer the whole response.

---

## Resolved

| # | Decision | Date |
| :--- | :--- | :--- |
| A1 | Alembra is **100% open source** (Apache 2.0) across all three products; no open-core tier. Adoption and developer community are the priority. | 2026-12-16 |
| A2 | The UX stays fully decoupled and configurable so it can run in a modern web browser; all backend access goes through the Gateway. | 2026-12-16 |
| A3 | AlembraPro runs in a web browser or on the desktop; **Chrome** and **Linux desktop** are the initial thoroughly tested targets. | 2026-12-16 |
| A4 | AlembraPro requires a **24 GB NVIDIA GPU**, either local or on a remote/cloud server. | 2026-12-16 |
| B1 | Preference Pair terminology is **`(prompt, winner, loser)`**. | 2026-12-16 |
| B2 | Product names follow [Alembra_ProductVision.md](Alembra_ProductVision.md): AlembraPro, AlembraTeam, AlembraEnterprise. | 2026-12-16 |
| B3 | [CoreLexicon.md](CoreLexicon.md) is the canonical vocabulary and has been expanded. | 2026-12-16 |
| C1 | Firestore stores all configuration data (scope and offline behavior still open; see Q1). | 2026-12-16 |
| D1 | The client UX is loosely based on VS Code: Panel 1 activity bar (Roster, Consultation, Settings), Panel 2 list, Panel 3 details; Settings opens in its own modal. See [UX_Layout.md](UX_Layout.md). | 2026-12-17 |
| D2 | The prompt composer is pinned to the bottom of Panel 3 in the Consultation view, chat-style (was Q13). | 2026-12-17 |
| D3 | An Active Roster button row sits above the composer; the Roster view remains where models are added and configured (was Q14). | 2026-12-17 |
| D4 | Prompt History in Panel 2 is a tree of conversations that expand to their turns (was Q15; turn behavior still depends on Q4). | 2026-12-17 |
| D5 | Panel 1 reserves glyphs for Dataset, Training, Memory, and Stewardship views; Account and Settings sit at the bottom of the bar (glyph order still open in Q16). | 2026-12-17 |
| D6 | A Panel 4 status bar shows Gateway connection, GPU memory, training progress, Offline Lock, Blind Mode, and running Consultation cost (was Q17). | 2026-12-17 |
| D7 | Per-model settings live in Panel 3 of the Roster view; the Settings modal holds app-wide settings; API keys are entered in Settings but stored only in the Gateway (was Q18; modal vs. view still open). | 2026-12-17 |
| D8 | The first status bar item is an Alembra version drop-down (default AlembraPro). Each version has its own Settings. AlembraPro is fully implemented first; until then, AlembraTeam and AlembraEnterprise open a Product Roadmap dialog and the app stays on AlembraPro. | 2026-12-17 |
| D9 | Alembra desktop uses standard VS Code keyboard shortcuts for power users, for the current and all future UX. One shortcut registry drives key handling, the command palette (`Ctrl+Shift+P` / `F1`, was Q20), and Settings > Keyboard Shortcuts. See [UX_Layout.md](UX_Layout.md#keyboard-shortcuts). | 2026-12-18 |
| D10 | Implemented P9–P11: users can change, add, remove, and reset keys (saved in Settings in VS Code `keybindings.json` format), import a VS Code `keybindings.json`, and copy their changes out; more VS Code keys (`Ctrl+Shift+F`, `Ctrl+Tab`, `Ctrl+0`/`Ctrl+1`, zoom, `F11`); and every tooltip and menu item shows its current key. See [UX_Layout.md](UX_Layout.md#keyboard-shortcuts). | 2026-12-18 |
| D11 | Brand: the mark's colors map to three model types (Team Cobalt, Local Emerald, Frontier Coral; see D15) distilling a Memory Amber drop; one generator builds every logo, icon, and PNG; the app theme is seeded from Memory Amber; the name and logo follow a permissive trademark policy. See [BrandGuidelines.md](BrandGuidelines.md). | 2026-12-18 |
| D12 | The Alembra logo sits at the top of Panel 1 and opens **About Alembra**: the tagline, the version (from the git tag in CI builds), four key benefits, and share buttons for email, text message, LinkedIn, and copy link. The palette command **Help: About Alembra** opens it too. See [UX_Layout.md](UX_Layout.md#panel-1--activity-bar). | 2026-12-17 |
| D13 | The domain is **alembra.org**. Share buttons and Copy link send potential users to the web site; Star on GitHub goes to the repository. | 2026-12-17 |
| D14 | Share links carry a source tag (was Q23): `?ref=app-email`, `app-sms`, `app-linkedin`, and `app-copy` from the About dialog; `site-email` and `site-linkedin` from the web site. Analytics to read them is a separate decision (Q24). | 2026-12-18 |
| D15 | Every Model Inventory entry has an `LLM_type`: **Frontier** (Frontier Coral), **Personal Cloud** (Personal Violet, new), **On Device** (Local Emerald), or **Shared Cloud** (Team Cobalt). Active Roster chips are filled in the type's color when selected and outlined when not; Memory Amber stays reserved for Winners, retained memory, and primary actions. The mark is unchanged. AlembraTeam shows no On Device or Personal Cloud models. See [BrandGuidelines.md](BrandGuidelines.md#4-color-the-roster-palette). | 2026-12-18 |
| D16 | All configuration data (Model Inventory, Model Roster, settings) is stored in Firestore, and is mocked in memory with the same documents to support UX design, implementation, and sign-off. See [FirestoreSchema.md](FirestoreSchema.md). | 2026-12-18 |
| D17 | The app is dark only: no light theme and no theme setting. | 2026-12-18 |
| D18 | Connection health is checked on startup, when a model is added to the Model Inventory, the Model Roster, or the Active Roster, and on every prompt. An unreachable model cannot be added to the Active Roster; Consult asks to remove unreachable models and continue, or says consultation is not available if none is reachable. Unreachable is shown with an error icon (see D19). See [UX_Layout.md](UX_Layout.md#connection-health). | 2026-12-18 |
| D19 | Status is monochrome: connection health, the Gateway, responses, Preference Pairs, and the Eval Gate use a distinct icon shape per state in the normal text color, never green or red, so the `LLM_type` colors keep their one meaning. See [BrandGuidelines.md](BrandGuidelines.md#8-in-the-app). | 2026-12-18 |
| D20 | Two levels: a model checked in the Model Inventory appears in the Model Roster, and selecting its chip there adds it to the Active Roster. A model must be reachable to be checked; one that becomes unreachable later stays in the bar. Status glyphs: online ●, unreachable ▲, offline ○ (offline cannot be checked or appear in the bar). The sample data covers every combination. See [UX_Layout.md](UX_Layout.md#connection-health). | 2026-12-18 |
| D21 | The Model Roster panel is renamed **Model Inventory**. Its checkboxes form a labeled **Roster** column, which decides what appears in the Model Roster. See [UX_Layout.md](UX_Layout.md#panel-2--list). | 2026-12-18 |
| D22 | Nomenclature: **Model Inventory** is the full configured pool of models and the panel that lists them; **Model Roster** means only the models checked in its Roster column, shown as the Model Roster bar above the composer; **Active Roster** is the models selected there. See [CoreLexicon.md](CoreLexicon.md). | 2026-12-18 |

# Outstanding Questions

Open design decisions for Alembra. When a question is resolved, record the decision in the **Resolved** section and update the affected documents.

---

## Priority — Blocks Release 27.1 Design

### Q1. Firestore vs. sovereignty and air-gapped operation
Firestore is the store for all configuration data. It is a Google Cloud service. Knowledge Clouds now run in the user's or organization's own Google Cloud account (D26), so Firestore can live in the same project, which eases the earlier conflict. What remains:
- **Offline Lock / air-gapped mode** (EP-015) promises zero external network calls, yet On Device Knowledge Cloud models should keep working with no network.
- **"Your data in your accounts"** (Product Vision): users without a Knowledge Cloud, or on the Alembra-hosted option (Q31), would keep their configuration in a project they do not own.

Options:
- **(a)** Firestore everywhere, relying on the SDK's offline cache. Simplest, but air-gapped mode only works after a first online sync, and the sovereignty claims must be softened.
- **(b)** A configuration repository interface with a Firestore adapter as the default, plus a local adapter (for example, a JSON/SQLite store behind the Gateway) for air-gapped and self-hosted deployments.
- **(c)** Firestore in each Knowledge Cloud's own Google Cloud project, with a local adapter only for On Device Knowledge Cloud use without a network.

Also decide: which Firebase project owns the data (one per user/organization, or a shared Alembra project), and whether a Firebase account becomes a prerequisite for contributors running Alembra locally.

### Q2. Confirm the backend-owned Preference Store *(applied; please confirm)*
To let Alembra run in a browser (decision A3) with a fully decoupled UX (decision A2), the docs now say the Preference Store is owned by the backend (behind the Gateway, in the Knowledge Cloud), not by the client (the earlier `drift` / `sqlite3.wasm` plan). Browser storage can be cleared, so it must never be the only copy of the dataset.
- Confirm this direction.
- Should the client also keep an offline cache (for example, `drift` on desktop) that syncs to the backend?
- Where are Preference Pairs stored in Release 27.1, before the user has a Knowledge Cloud (see Q25)?

### Q4. Multi-turn Roster Consultations
After turn 1, what history does each model see in turn 2?
- **Refinement carries forward:** every model continues from the user's saved Refinement (one shared thread).
- **Parallel threads:** each model continues its own conversation.
- **User choice per consultation.**

### Q5. Frontier SaaS terms of service and training eligibility
OpenAI, Anthropic, and Google terms restrict using model outputs to develop competing models. The core loop trains Knowledge Cloud LLMs on the user's Refinements, which often build on Frontier SaaS outputs, and a Shared Knowledge Cloud trains them into a model used by a whole organization.
- Alembra trains only on saved Refinements (D46, D48): model output is never training material as it is. How far does that answer the restriction, and does it differ by provider? Does the answer depend on how much of the Refinement the user wrote (Q37)?
- DPO pairs still place unedited model output on the rejected side: every response that finished (D47). Is that acceptable under each provider's terms?
- Should BYOM Governance default each frontier provider to *RAG-only* according to its terms, with users opting in to *training-eligible*?
- Should every Preference Pair record its provider, model, timestamp, and how much of the Refinement came from it, so ineligible data can be filtered out later?
- Seek legal review before marketing Knowledge Clouds as learning from Frontier SaaS models.

### Q6. Open-weight base model licenses
Llama, Gemma, and other base models have their own terms for fine-tuned derivatives and redistribution. Should each checkpoint record its base model's license, and should a Knowledge Cloud block promoting or exporting a checkpoint when the license is incompatible?

---

## Product & Roadmap

### Q7. Blind Mode timing
The North Star metric (Knowledge Cloud LLM win rate in blind consultations) cannot be measured until EP-015 in Release 27.4. Should Blind Mode (hidden model names, shuffled order) move into Release 27.1 and perhaps become the default? It would also remove brand bias from the training data.

### Q8. Eval Gate contents
What does the "regression benchmark suite" contain? A proposal: a held-out slice (about 10%) of the user's own consultations as the primary promotion test (how the Knowledge Cloud LLM's answers compare with the user's prior Refinements), plus a small general benchmark to catch catastrophic forgetting.

### Q9. macOS for On Device Knowledge Cloud models
Decision A4 required a 24 GB NVIDIA GPU, which removed Apple Silicon from the audience. Training now runs in Knowledge Clouds (D26), so a Mac only needs to run On Device Knowledge Cloud models, which Ollama supports on Apple Silicon. Should macOS become a thoroughly tested target for On Device Knowledge Cloud models, and in which release?

### Q10. Securing the Knowledge Cloud
A Knowledge Cloud's Gateway is reachable over the internet from the client. What protects it (authentication, TLS, per-user tokens, Shared Knowledge Cloud membership and roles), how do users sign in to it, and which parts are in scope for Release 27.2?

### Q12. Single-model default vs. fan-out
Should every prompt go to the whole Active Roster, or should the default be a single model with a "Consult Roster" key to fan out? Fan-out multiplies frontier API cost, and deliberate consultations may produce cleaner training signal. Should a per-consultation cost and latency meter be added to EP-003?

---

## Onboarding & Frontier SaaS Model Inventory

Open items from the Engineering Priorities in [FrontierModelInventory.md](FrontierModelInventory.md): first consultation within 2 minutes (E1), bring existing vendor accounts (E2), and a broad, constantly evolving model choice (E3).

### Q25. A Gateway on first launch
All provider access goes through the Gateway (A2), and API keys are stored only there (D7). The Gateway runs in a Knowledge Cloud (D26), but a new user has not deployed one yet, and in Release 27.1 none exists. Without a Gateway no Frontier SaaS model answers, which alone breaks the 2-minute target (E1). Options:
- **(a)** An **Alembra-hosted starter Gateway** serves Frontier SaaS and free-tier models on first launch. The user switches the Gateway URL to their own Knowledge Cloud later. This works for desktop and web, but Alembra then runs a service that holds user keys and sees their prompts. This may be the same service as the Alembra-hosted Knowledge Cloud (Q31).
- **(b)** A **lightweight Gateway built into the desktop app** for Frontier SaaS models only. No hosted service is needed, but the web app is not covered, and there are two Gateway implementations to keep in step.
- **(c)** An **Alembra-funded trial** on the starter Gateway: a few free consultations with no sign-in at all. This has the least friction, but Alembra pays for the tokens and has to prevent abuse.

Also decide: where Refinements and Preference Pairs from first-run consultations are stored before the user has a Knowledge Cloud, and whether they move to its Preference Store when one is connected (see Q2).

### Q26. Existing subscriptions and vendor terms
Consumer chat subscriptions (ChatGPT Plus, Claude Pro, Gemini subscriptions) do not include API access, and some vendors restrict third-party apps from using a consumer login. A user whose login is used against the terms may lose their account.
- Confirm, for each vendor, whether any officially permitted route lets a third-party app use a consumer subscription. Record the result in the catalog's `subscriptionAccess` field.
- Until a vendor permits it, E2 means connecting existing vendor *accounts* (OAuth or a guided key deep link), not chat subscriptions. Agree this wording.

### Q27. The remote model catalog
E3 needs the Frontier SaaS list to change without an app release. Proposed in [FrontierModelInventory.md](FrontierModelInventory.md#the-catalog): global read-only Firestore documents at `catalog/frontier/models/{catalogId}`, filled by a scheduled job from provider models endpoints and OpenRouter's models API, and published only after a person reviews the changes.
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

## One Alembra & Knowledge Clouds

Open items from the move to one version of Alembra with four model categories (D24–D27). See [Alembra_ProductVision.md](Alembra_ProductVision.md) and [CoreLexicon.md](CoreLexicon.md#model-categories).

### Q31. The Alembra-hosted option
Knowledge Clouds run in the user's or organization's own cloud account, or Alembra-hosted (D26). What does the Alembra-hosted option mean in practice?
- **(a)** A multi-tenant service that Alembra runs, with each user's or organization's data kept separate.
- **(b)** An Alembra-managed deployment into the customer's own Google Cloud account, so the data stays theirs and Alembra only operates it.
- Who pays for its compute, and is it a paid service? The BSL 1.1 Additional Use Grant permits commercially hosted Knowledge Clouds, and every feature of the software stays free (see [LicenseConsiderations.md](LicenseConsiderations.md)).
- How does a user move from Alembra-hosted to their own account (and back) without losing their dataset or weights?
- In which release does it ship? It may also provide the starter Gateway (Q25).

### Q32. Reaching On Device Knowledge Cloud models
*(Resolved by D41: a Local Model Gateway, option (a). Still open: how consultations with On Device Knowledge Cloud responses reach the Preference Store, especially under Offline Lock.)* The Gateway runs in the Knowledge Cloud (D26), but On Device Knowledge Cloud models run in Ollama on the user's machine, which a cloud Gateway cannot reach. Options:
- **(a)** A **local Gateway** on the user's machine for On Device Knowledge Cloud models, beside the Knowledge Cloud's Gateway. The client then talks to two Gateways.
- **(b)** The desktop client calls Ollama on `localhost` directly, as a documented exception to Gateway-only access (A2). The web app would need Ollama to allow its origin (CORS).
- **(c)** A secure tunnel from the user's machine to the cloud Gateway.

Also decide: how consultations with On Device Knowledge Cloud responses reach the Preference Store, and how On Device Knowledge Cloud consultations work under Offline Lock with no Gateway at all.

### Q33. Google Cloud services and cost
Which Google Cloud services make up a Knowledge Cloud?
- **Training:** Compute Engine GPU VMs, Vertex AI custom training, or GKE.
- **Serving:** Cloud Run with GPUs, GKE with vLLM or SGLang, or Vertex AI endpoints. A Personal Knowledge Cloud is used by one person a few hours a day, so scale-to-zero matters.
- **Storage:** Cloud SQL (PostgreSQL) or AlloyDB for the Preference Store; Cloud Storage for checkpoints; where the vector store runs.
- **Deployment:** Terraform, a one-click deploy, or a guided setup in the app (EP-006); how GPU quota is requested.
- **Cost controls:** budgets and alerts, idle shutdown, and showing the expected monthly cost before deployment.
- Is Google Cloud the only target, or should the design stay portable to other clouds?

### Q34. Continual Training
- **Cadence:** after every N approved Refinements, nightly, or on demand only?
- **Method:** a LoRA adapter on a fixed base model (cheap to train and swap, see P5), or merged full checkpoints?
- **Base model:** which open-weight base and size does a new Knowledge Cloud start from, and under what license (Q6)?
- **Promotion:** every checkpoint passes the Eval Gate (Q8) before serving; how many checkpoints are kept for rollback?

### Q35. Shared Knowledge Cloud guardrails
A Shared Knowledge Cloud belongs to a team or organization; its guardrails are still to be decided. Carried over from the earlier AlembraEnterprise design:
- **Curation:** Data Steward approval, weighted voting by role (P8), or trust every member's Refinements?
- **Confidentiality:** automated PII and client-entity redaction before shared training; client-specific facts kept in access-controlled RAG rather than the shared weights?
- **Membership:** who can create a Shared Knowledge Cloud, invite and remove members, and see its data?
- **Contribution:** does every member Consultation feed the shared model, or only those the member marks as shareable? One Consultation can train several Knowledge Clouds (D35), such as the member's On Device and the Shared Knowledge Cloud; how that choice is made is Q42.

### Q36. Exporting a Knowledge Cloud LLM to the device
*(Folded into Q42 by D35.)* Should a Personal or Shared Knowledge Cloud LLM be exportable (for example, as a GGUF file) to run in the user's On Device Knowledge Cloud, for outage readiness (EP-015) and privacy? This depends on the base model's license (Q6), and for a Shared Knowledge Cloud, on its guardrails (Q35).

### Q37. Refinement UX and qualifying criteria
For now, a saved Refinement is training material unless it is identical to a response or to the Summary (D48). Still open:
- **Criteria:** what will eventually qualify an edit: a minimum amount of change, excluding whitespace and typo fixes, a substantive-change check, or a reviewer's approval? How is that shown to the user?
- The editor is the Refinement tab (D29). Is there a key to open it?
- Can the user refine after the turn, for example from the Training Data Review workspace (EP-005), and is that the same Refinement?
- Should the Refinement be shown as a diff against the Summary or a response it built on?
- In Blind Mode, is refining allowed before model identities are revealed?
- Should the Training Data Review workspace show turns without a Refinement as "needs refinement", so a user can turn them into training material later?

### Q38. The Summary tab and Refinement tab
The Consultation panel has a Model tab for each Active Roster model, a Summary tab, and a Refinement tab (D29), grouped by vertical tabs on the right: Models, Summary and Refinement (D38).

**Consultation LLM**
- **Which model:** a model chosen in Settings, the user's Knowledge Cloud LLM, a Frontier SaaS model, or one model shipped for the purpose? Is "purpose-built" a system prompt, or a model trained for the job?
- **When it runs:** automatically once every response has arrived, or on demand? Does it wait for slow models, and how does it treat a response that failed?
- **What it produces:** a comparison, points of agreement and disagreement, likely errors, the strongest elements, or a merged draft (P3)? It never names a best answer (D46).
- **Blind Mode:** its analysis must not reveal which model wrote which response.
- **Cost:** it is one more model call per turn; is it shown in the status bar cost?
- Does it count against Frontier SaaS terms when it reads Frontier SaaS responses (Q5)?

**Refinement tab**
- **Starting text:** empty until the first highlight is submitted (D31), or seeded with a response or the Consultation LLM's merged draft? *(For now it starts empty, with **Start from** to copy in the Summary or a response.)*
- **How many per turn:** *(Resolved by D47: one Refinement per turn, paired against every response that finished.)*
- **Keys and layout:** `Alt+1..N` show Model tabs, and `Ctrl+PageDown`/`Ctrl+PageUp` cycle through the Model tabs, Summary and Refinement. Should Summary and Refinement have their own keys? The Split-Grid View now shows only the models (D38); should it also offer the Refinement beside the models, so highlights can be placed while the responses are in view?

### Q39. Highlighting and the Contribution Record
The user highlights the elements they agree with in each response or in the Summary, and submits them to the Refinement tab, where they are moved around and edited (D31).
- **Highlighting:** how is a highlight made and submitted (select and press a button, a key, or a context menu)? Can one highlight be submitted more than once, or removed? Are highlights shown on the response after they are submitted?
- **Consultation highlights:** the Consultation LLM's output is model output, not a Roster response. How do its highlights count in the Contribution Record and in Preference Pairs?
- **Contribution Record:** what exactly is recorded for each contribution (source tab and model, the highlighted text and its position, the order submitted, where it was placed, every edit, timestamps)? Where is it stored (the Preference Store, alongside the turn), and is it exported with the JSONL?
- **Analysis:** what analysis of the Consultation does the Contribution Record enable (for example, per-model contribution rates instead of win rates, or how much the user added), and how does it generate more highly refined training data, such as element-level preference pairs?
- **Blind Mode:** the record must keep the model behind each contribution without revealing it during the turn.
---

### Q40. Contributions under BSL 1.1
Under BSL 1.1 (D32), the Licensor also offers Alembra under separate Commercial Licenses, so it needs the right to offer contributors' code that way too. Require a Contributor License Agreement (CLA), a Developer Certificate of Origin (DCO), or both? How is it enforced on pull requests (for example, a CLA bot)? Contributions merged so far came only from the Licensor.

### Q41. Category management pages
Each model category is managed from its own page (D33). Still open:
- **Frontier SaaS:** a list of each provider's current models to choose from (see [FrontierModelInventory.md](FrontierModelInventory.md)) instead of typing a name? How does the user add a provider's API key to the Gateway?
- **On Device Knowledge Cloud:** pulls run in the Local Model Gateway (D41). Pulling from Hugging Face and removing a model with or without its weights are planned in [OnDeviceModel_TaskList.md](../SDLC/3-Construction/OnDeviceModel_TaskList.md) (steps A4, A5 and A8).
- **Personal Knowledge Cloud:** how does connecting work (Gateway URL, Google sign-in)? Where is the serving checkpoint chosen: here or in Knowledge Cloud Training? How does this page relate to the Account view's Knowledge Cloud connections?
- **Shared Knowledge Cloud:** how invites are issued and accepted, and how leaving works (Q35).
- **Removing a model:** does it remove only this user's entry, or can it stop a Knowledge Cloud or leave a Shared Knowledge Cloud?

### Q42. On Device Knowledge Cloud
The On Device category is now the **On Device Knowledge Cloud**: LLMs on the user's machine that can learn from Consultations, alongside plain open-weight models used as they are, and one Consultation can train several Knowledge Clouds (D35). Still open:
- **Where it trains:** on the user's own GPU (as earlier designs did, needing a capable GPU), in a cloud Knowledge Cloud and then exported to the device as GGUF (Q36), or either? What hardware does local training need, and does it work under Offline Lock with no network?
- **Trained vs. plain models:** how does the app show which On Device Knowledge Cloud LLMs learn and which are plain open-weight models? Can a plain model become a trained one (as its base model)?
- **Which Knowledge Clouds a Consultation trains:** all the user's Knowledge Clouds, a default set chosen in Settings, or a choice per Consultation or per conversation? How is it shown in the Consultation view?
- **Shared Knowledge Clouds:** when one Consultation trains both an On Device and a Shared Knowledge Cloud, do the Shared guardrails (Q35: redaction, steward review) apply only to the shared copy?
- **Storage:** where the On Device Knowledge Cloud's Preference Store, memory, and checkpoints live, and how they sync with the Personal Knowledge Cloud.
- **Eval Gate and rollback** on the device.

### Q43. Training modes and decoupled capture
Capture is always on and decoupled from training (D36). Still open:
- **Continuous training:** what "continuous" means in practice: a micro-batch after every Refinement, or every N; how it fits the Eval Gate (Q8) and the cost of cloud GPU compute.
- **Batch schedules:** nightly, weekly, and when enough new data arrives are the starting set; are custom schedules or manual-only runs needed? Does Q34's cadence question become per model?
- **Training data selection:** with several models training at once, does each get every captured Refinement, or only those from Consultations it took part in, a date range, or tagged conversations? How does this relate to Shared Knowledge Cloud guardrails (Q35)?
- **Training later:** how a model configured later is trained on data captured before it existed (overlapping with Re-Hydration), and how far back it goes.
- **Reporting:** what analytics are offered from captured data when no model is trained.

### Q44. Voice input
Voice input is in the prompt composer (D39). Still open:
- **Desktop speech engine:** Linux has no built-in speech recognition, so the desktop preview simulates it. Options: an on-device model such as Whisper (through Ollama or a bundled runtime, so no audio leaves the machine and Offline Lock can allow it), the operating system's engine on macOS and Windows, or a Frontier SaaS speech service through the Gateway.
- **Privacy:** browser speech recognition may send audio to the browser maker's service. Offline Lock turns it off; should it also need a one-time consent, or be off by default for Shared Knowledge Cloud users?
- **Time limit:** turn off a fixed time after starting (now), or after that long without speech? Should speaking extend it?
- **Language:** follow the browser or system language, or a setting?
- **Keyboard:** a shortcut to start and stop voice input (VS Code uses `Ctrl+I` held for voice chat), and push-to-talk.
- **Capture:** is dictation recorded in the Contribution Record or analytics, for example to tell spoken prompts from typed ones?

### Q45. On Device models when Ollama stops
When Ollama or the Local Model Gateway stops, this device's On Device models go offline, and under the connection rules an offline model leaves the Model Roster and the Active Roster. When Ollama comes back, they do not return on their own, so a short outage changes the user's roster. Options:
- **(a)** Keep the current rule: the user checks them back in.
- **(b)** Remember which models left because their device was not ready, and put them back when it is.
- **(c)** Keep them in the Model Roster, marked offline and unselectable, while the device is not ready.

---

## UX Layout

Open items from the VS Code–style layout review. See [UX_Layout.md](UX_Layout.md) for context.

### Q16. Panel 1 glyph order
The set of Panel 1 views is decided (see [UX_Layout.md](UX_Layout.md)). What order should the glyphs appear in, and which views should be visible by default versus revealed as features ship?

### Q18. Settings: modal or view?
Settings opens in a modal today. A modal blocks watching a response stream while it is open, and VS Code itself moved settings into a tab. Keep the modal, or make Settings a view that uses Panels 2 and 3?

### Q19. Blind Mode markers
Proposed: A/B/C tab labels in place of model names in Blind Mode.

### Q21. Narrow-window behavior
Proposed: Panel 2 collapses on narrow browser windows while Panel 1 stays visible. What is the minimum supported window width?

### Q22. Keyboard shortcut conflicts in Chrome
Test each shortcut in a Chrome tab and in an installed PWA window on Linux, especially `Ctrl+N`, `Ctrl+P`, `Ctrl+Tab`, `Ctrl+1`, `F1`, `F11`, `Ctrl+=`/`Ctrl+-`, `Ctrl+PageUp/PageDown`, `Ctrl+K`, and `Alt+1..9`. Users can now change any key a browser takes. The current rule (see [UX_Layout.md](UX_Layout.md#keyboard-shortcuts)) keeps the same keys everywhere and marks the keys a browser may take. Should web get different keys for those actions instead?

### Q24. Analytics for alembra.org
Share links now carry source tags (D14), but GitHub Pages has no visitor analytics, so nothing reads them yet. Should alembra.org add a cookieless, privacy-focused analytics tool (self-hosted or hosted)? If so, the site's "no third-party requests" and "no telemetry" wording must be updated to say what is measured.
---

## Proposals Awaiting a Decision

These ideas came out of the consistency review. Each needs a yes, no, or later decision before it goes on the roadmap.

| # | Proposal | Benefit |
| :--- | :--- | :--- |
| P1 | **Edit an answer during the consultation** (not only in EP-005 curation). *Adopted as Refinement (D28), the user's own answer since D46.* | Produces a better training example than any model generated |
| P2 | **One-tap reason tags** (correct, concise, tone, format, code works) | Richer training signal; faster Data Steward review |
| P3 | **Merge mode:** a model combines the best parts of several responses; the result is a starting point the user can build their Refinement on, and must be refined to become training material | Better training examples |
| P4 | **Roster recommendations** from win rates by task type, eventually answering locally first and consulting frontier models only on request | Lower cost; directly advances the North Star |
| P5 | **LoRA adapters per domain or client** instead of one merged model | Cheaper retraining; stronger client isolation in Shared Knowledge Clouds |
| P6 | **Published open preference-dataset format** (versioned JSONL schema with provenance) | Makes "zero lock-in" concrete; supports Q5 and Re-Hydration |
| P7 | **Expose the trained model and memory** as an OpenAI-compatible API and MCP server for other tools | Value beyond the Alembra window |
| P8 | **Rater-agreement weighting** in Shared Knowledge Clouds | Turns "weighted voting by role" into a working mechanism |

---

## Housekeeping

- **H1.** Rename `LICENSE.md` and `NOTICE.md` to `LICENSE` and `NOTICE`? The plain names are the convention, and they help GitHub detect the license; links currently point to the `.md` files.
- **H2.** Verify that the chosen Flutter HTTP client (`dio` or `package:http` with a Fetch-based client) streams SSE token-by-token in Chrome; some web adapters buffer the whole response.

---

## Resolved

| # | Decision | Date |
| :--- | :--- | :--- |
| A1 | *(Superseded by D32.)* Alembra is **100% open source** (Apache 2.0); no open-core tier. (Written when there were three products; see D24.) Adoption and developer community are the priority. | 2026-12-16 |
| A2 | The UX stays fully decoupled and configurable so it can run in a modern web browser; all backend access goes through the Gateway. | 2026-12-16 |
| A3 | Alembra runs in a web browser or on the desktop; **Chrome** and **Linux desktop** are the initial thoroughly tested targets. | 2026-12-16 |
| A4 | *(Superseded by D26.)* AlembraPro requires a **24 GB NVIDIA GPU**, either local or on a remote/cloud server. | 2026-12-16 |
| B1 | *(Superseded by D47.)* Preference Pair terminology is **`(prompt, winner, loser)`**. | 2026-12-16 |
| B2 | *(Superseded by D24.)* Product names follow [Alembra_ProductVision.md](Alembra_ProductVision.md): AlembraPro, AlembraTeam, AlembraEnterprise. | 2026-12-16 |
| B3 | [CoreLexicon.md](CoreLexicon.md) is the canonical vocabulary and has been expanded. | 2026-12-16 |
| C1 | Firestore stores all configuration data (scope and offline behavior still open; see Q1). | 2026-12-16 |
| D1 | The client UX is loosely based on VS Code: Panel 1 activity bar (Roster, Consultation, Settings), Panel 2 list, Panel 3 details; Settings opens in its own modal. See [UX_Layout.md](UX_Layout.md). | 2026-12-17 |
| D2 | The prompt composer is pinned to the bottom of Panel 3 in the Consultation view, chat-style (was Q13). | 2026-12-17 |
| D3 | An Active Roster button row sits above the composer; the Roster view remains where models are added and configured (was Q14). | 2026-12-17 |
| D4 | Prompt History in Panel 2 is a tree of conversations that expand to their turns (was Q15; turn behavior still depends on Q4). | 2026-12-17 |
| D5 | Panel 1 reserves glyphs for Dataset, Training, Memory, and Stewardship views; Account and Settings sit at the bottom of the bar (glyph order still open in Q16). | 2026-12-17 |
| D6 | A Panel 4 status bar shows Gateway connection, GPU memory, training progress, Offline Lock, Blind Mode, and running Consultation cost (was Q17). | 2026-12-17 |
| D7 | Per-model settings live in Panel 3 of the Roster view; the Settings modal holds app-wide settings; API keys are entered in Settings but stored only in the Gateway (was Q18; modal vs. view still open). | 2026-12-17 |
| D8 | *(Superseded by D23.)* The first status bar item is an Alembra version drop-down (default AlembraPro). Each version has its own Settings. AlembraPro is fully implemented first; until then, AlembraTeam and AlembraEnterprise open a Product Roadmap dialog and the app stays on AlembraPro. | 2026-12-17 |
| D9 | Alembra desktop uses standard VS Code keyboard shortcuts for power users, for the current and all future UX. One shortcut registry drives key handling, the command palette (`Ctrl+Shift+P` / `F1`, was Q20), and Settings > Keyboard Shortcuts. See [UX_Layout.md](UX_Layout.md#keyboard-shortcuts). | 2026-12-18 |
| D10 | Implemented P9–P11: users can change, add, remove, and reset keys (saved in Settings in VS Code `keybindings.json` format), import a VS Code `keybindings.json`, and copy their changes out; more VS Code keys (`Ctrl+Shift+F`, `Ctrl+Tab`, `Ctrl+0`/`Ctrl+1`, zoom, `F11`); and every tooltip and menu item shows its current key. See [UX_Layout.md](UX_Layout.md#keyboard-shortcuts). | 2026-12-18 |
| D11 | Brand: the mark's colors map to three model types (Team Cobalt, Local Emerald, Frontier Coral; see D15) distilling a Memory Amber drop; one generator builds every logo, icon, and PNG; the app theme is seeded from Memory Amber; the name and logo follow a permissive trademark policy. See [BrandGuidelines.md](BrandGuidelines.md). | 2026-12-18 |
| D12 | The Alembra logo sits at the top of Panel 1 and opens **About Alembra**: the tagline, the version (from the git tag in CI builds), four key benefits, and share buttons for email, text message, LinkedIn, and copy link. The palette command **Help: About Alembra** opens it too. See [UX_Layout.md](UX_Layout.md#panel-1--activity-bar). | 2026-12-17 |
| D13 | The domain is **alembra.org**. Share buttons and Copy link send potential users to the web site; Star on GitHub goes to the repository. | 2026-12-17 |
| D14 | Share links carry a source tag (was Q23): `?ref=app-email`, `app-sms`, `app-linkedin`, and `app-copy` from the About dialog; `site-email` and `site-linkedin` from the web site. Analytics to read them is a separate decision (Q24). | 2026-12-18 |
| D15 | *(Names superseded by D25; colors unchanged; Memory Amber marks saved Refinements, not Winners, since D46.)* Every Model Inventory entry has an `LLM_type`: **Frontier** (Frontier Coral), **Personal Cloud** (Personal Violet, new), **On Device** (Local Emerald), or **Shared Cloud** (Team Cobalt). Active Roster chips are filled in the type's color when selected and outlined when not; Memory Amber stays reserved for Winners, retained memory, and primary actions. The mark is unchanged. AlembraTeam shows no On Device or Personal Cloud models. See [BrandGuidelines.md](BrandGuidelines.md#4-color-the-roster-palette). | 2026-12-18 |
| D16 | All configuration data (Model Inventory, Model Roster, settings) is stored in Firestore, and is mocked in memory with the same documents to support UX design, implementation, and sign-off. See [FirestoreSchema.md](FirestoreSchema.md). | 2026-12-18 |
| D17 | The app is dark only: no light theme and no theme setting. | 2026-12-18 |
| D18 | Connection health is checked on startup, when a model is added to the Model Inventory, the Model Roster, or the Active Roster, and on every prompt. An unreachable model cannot be added to the Active Roster; Consult asks to remove unreachable models and continue, or says consultation is not available if none is reachable. Unreachable is shown with an error icon (see D19). See [UX_Layout.md](UX_Layout.md#connection-health). | 2026-12-18 |
| D19 | Status is monochrome: connection health, the Gateway, responses, Preference Pairs, and the Eval Gate use a distinct icon shape per state in the normal text color, never green or red, so the `LLM_type` colors keep their one meaning. See [BrandGuidelines.md](BrandGuidelines.md#8-in-the-app). | 2026-12-18 |
| D20 | Two levels: a model checked in the Model Inventory appears in the Model Roster, and selecting its chip there adds it to the Active Roster. A model must be reachable to be checked; one that becomes unreachable later stays in the bar. Status glyphs: online ●, unreachable ▲, offline ○ (offline cannot be checked or appear in the bar). The sample data covers every combination. See [UX_Layout.md](UX_Layout.md#connection-health). | 2026-12-18 |
| D21 | The Model Roster panel is renamed **Model Inventory**. Its checkboxes form a labeled **Roster** column, which decides what appears in the Model Roster. See [UX_Layout.md](UX_Layout.md#panel-2--list). | 2026-12-18 |
| D22 | Nomenclature: **Model Inventory** is the full configured pool of models and the panel that lists them; **Model Roster** means only the models checked in its Roster column, shown as the Model Roster bar above the composer; **Active Roster** is the models selected there. See [CoreLexicon.md](CoreLexicon.md). | 2026-12-18 |
| D23 | There is one version of Alembra (supersedes D8; see D24). The status bar's first item is the text **Alembra**, not a version drop-down; clicking it opens a dialog with details of every status bar item. Settings and About say "Alembra". See [UX_Layout.md](UX_Layout.md#alembra). | 2026-12-19 |
| D24 | **One Alembra.** There is one version of Alembra, with every feature available to every user; what a user gets depends on the model categories they configure. AlembraPro, AlembraTeam, and AlembraEnterprise are retired (supersedes B2). | 2026-12-19 |
| D25 | *(On Device renamed On Device Knowledge Cloud by D35.)* **Four model categories**, stored as `LLM_type`: **Frontier SaaS** (`frontierSaas`, Frontier Coral), **On Device** (`onDevice`, Local Emerald), **Personal Knowledge Cloud** (`personalKnowledgeCloud`, Personal Violet), and **Shared Knowledge Cloud** (`sharedKnowledgeCloud`, Team Cobalt). The two Knowledge Cloud categories are hosted LLMs continually trained with the knowledge acquired during Roster Consultations: one user's, or a team's or organization's. See [CoreLexicon.md](CoreLexicon.md#model-categories). | 2026-12-19 |
| D26 | *(Partly superseded by D35: an On Device Knowledge Cloud runs on the user's machine and can learn.)* **Knowledge Clouds run in the cloud, not on a local GPU.** A Knowledge Cloud runs in the user's or organization's own cloud account with virtual compute, **Google Cloud first (and possibly only)**, or as an Alembra-hosted option (Q31). Training and serving happen there. On Device models are inference only, and no GPU workstation is required (supersedes A4). Shared Knowledge Clouds are for teams and organizations; their guardrails are still to be decided (Q35). | 2026-12-19 |
| D27 | The three product vision documents are merged into one [Alembra_ProductVision.md](Alembra_ProductVision.md); AlembraProductSuite.md, AlembraPro_ProductVision.md, and AlembraTeam_ProductVision.md are removed (was Q11). | 2026-12-19 |
| D28 | *(Partly superseded by D46 and D48.)* **Refinement.** In a Roster Consultation the user picks, and edits or enhances, the best answer. **A selected answer cannot be training material without editing:** only a **Refined Winner**, the user's personal knowledge, is trained on, with DPO pairs against the original Winner and the Losers. Unrefined Winners are kept as preference records only. For now, any edit qualifies; stricter criteria will be defined and implemented later (Q37). Knowledge Cloud LLMs train on this human-in-the-loop knowledge refinement, not on raw model output (see Q5). | 2026-12-19 |
| D29 | **Consultation panel tabs.** The Consultation panel has three kinds of tab, in order: a **Model tab** for each Active Roster model; a **Summary tab** for the **Consultation LLM**, a purpose-built LLM that aggregates and analyzes the responses; and a **Refinement tab** for the user's Refinement (details in Q38). | 2026-12-19 |
| D30 | *(Partly superseded by D46.)* **Refinement draws on elements from the best answers.** The user picks elements from the best answers (one or more Winners) and refines them with their own knowledge and judgment, rather than improving a single answer. How Preference Pairs are formed from such a Refinement is open (Q38). The elements are highlighted (D31). | 2026-12-19 |
| D31 | **Highlighting and the Contribution Record.** The user literally highlights the elements they agree with in each response or in the Summary tab. As highlights are submitted, they appear in the Refinement tab, where they are moved around and edited. Alembra keeps a detailed **Contribution Record** of each contribution to the Refinement, to enable later in-depth analysis of the Consultation and the generation of more highly refined training data (details in Q39). | 2026-12-19 |
| D32 | **Business Source License 1.1** (supersedes A1). Alembra is free and source-available under BSL 1.1, with an Additional Use Grant permitting production use by individuals and organizations and commercially hosted Alembra Knowledge Clouds. A commercial competing user interface, a white-labeled client, or a commercial patent license needs a separate Commercial License (`licensing@alembra.org`). The Change Date and Change License are still to be chosen. See [LicenseConsiderations.md](LicenseConsiderations.md). | 2026-12-19 |
| D33 | **Each model category is managed from its own page.** The Model Inventory panel header has no add button. Each category's section header keeps its category icon and ends with a **Manage** button (a "tune" icon) that opens the category's management page in Panel 3, because adding a Frontier SaaS model, pulling an On Device Knowledge Cloud model, connecting a Personal Knowledge Cloud and joining a Shared Knowledge Cloud each need different information. All four categories are always shown. A model is removed from its details page. See [UX_Layout.md](UX_Layout.md#panel-3--details); details in Q41. | 2026-12-19 |
| D34 | **Status item dialogs.** Every status bar item has its own details dialog with the item's current value and any management or configuration it offers (for example, the Offline Lock switch, zoom buttons, Train now). Clicking the item in the status bar opens it directly, and each row of the Alembra Status bar dialog opens it, marked with a `>` glyph. No status bar click acts on its own. See [UX_Layout.md](UX_Layout.md#status-item-dialogs-d34). | 2026-12-19 |
| D35 | **On Device Knowledge Cloud.** The On Device category is renamed **On Device Knowledge Cloud** (still stored as `onDevice`). Its LLMs run on the user's own machine through Ollama and **can learn from the user's Roster Consultations**; it holds both trained On Device Knowledge Cloud LLMs and plain open-weight models used as they are. **One Roster Consultation can train more than one Knowledge Cloud**, for example the user's On Device Knowledge Cloud and their team's Shared Knowledge Cloud. Supersedes the "inference only" part of D25 and D26; open details in Q42. | 2026-12-19 |
| D36 | **Capture is decoupled from training.** Every Roster Consultation's analytics and training data are always captured. Whether any model is trained on them, and which models, is chosen separately: the data can be kept for reporting or for training a model configured later, and several models can be trained at the same time. Each Knowledge Cloud model has a **Training Mode**: not training, **continuous**, or **batch** on a schedule, shown on the model in the Model Inventory (∞ for continuous, a repeating calendar for batch). Frontier SaaS models are never trained. Open details in Q43. | 2026-12-19 |
| D37 | **The Summary tab.** The Consultation panel's tab that shows the Consultation LLM's analysis of the responses is called the **Summary** tab, not the Consultation tab. *Consultation* now means only the Roster Consultation, the top level in Panel 2. The tab's contents are unchanged, and the Consultation LLM keeps its name. | 2026-12-20 |
| D38 | **Vertical tabs in the Consultation panel.** A second layer of tabs runs down the right edge of the Consultation panel: **Models**, **Summary** and **Refinement**. Models holds the Model tabs (Tabbed View) or the models side by side (Split-Grid View), so the models are kept apart from the Summary and the Refinement. A newly submitted prompt opens on Models, and Models reopens on the Model tab last shown. The Split-Grid View shows only the models; choosing Tabbed or Split-Grid View shows Models. | 2026-12-20 |
| D39 | **Voice input.** A microphone inside the right end of the prompt composer turns on voice input. The user can edit the prompt while it listens. It turns off after 10 seconds (configurable in Settings), when Consult sends the prompt, or when the microphone is clicked again. On the web it uses the browser's speech recognition, which Offline Lock turns off because it may send audio off the device; the desktop preview simulates it until a desktop engine is chosen (details in Q44). | 2026-12-20 |
| D40 | **One meaning per status shape.** Status stays monochrome, and each shape means one thing everywhere: a solid circle is OK, a solid triangle a warning (usable, with a caveat), a solid square an error (cannot be used), and an empty circle not running or skipped. An unreachable model and a failed response therefore use the solid square, which replaces the triangle they used before. | 2026-12-20 |
| D41 | **A Local Model Gateway** (resolves Q32). On Device Knowledge Cloud models are served by a Local Model Gateway on the user's machine: the Gateway's codebase in device mode. It reports the machine's hardware, runs the Local Device Doctor, manages Ollama models, proxies the Hugging Face catalog, keeps the Hugging Face token, and works under Offline Lock with no network. The client has a second setting, the Local Model Gateway URL (default `http://127.0.0.1:4001`). Desktop bundles and starts it; the web app reaches it from alembra.org (CORS and Chrome's one-time local-network permission) after the user installs it once. Every decision supports web and desktop fully. First named the Device Gateway; renamed the Local Model Gateway so the name says what it serves. | 2026-12-20 |
| D42 | **On Device models belong to a device.** Each On Device Knowledge Cloud model records the `deviceId` and `deviceName` of the machine whose Ollama holds its weights. Configuration follows the user to every machine, so on another device the model shows as *Not on this device*, with *Install here*. On web and desktop alike, "this device" is the machine of the connected Local Model Gateway. | 2026-12-20 |
| D43 | **No separate "enabled" state.** A model is in the Model Inventory or not, in the Model Roster or not, and in the Active Roster or not. Whether an On Device model is loaded in memory is runtime state from Ollama, with Load and Unload actions, not a stored switch. | 2026-12-20 |
| D44 | **Training targets use Training Mode.** An On Device Knowledge Cloud model is trained, or not, through its Training Mode (D36), like any Knowledge Cloud model; there is no single "training target". Linking a base model for training, training preflight and versioning trained models wait for Q42. | 2026-12-20 |
| D45 | **The Hugging Face token lives in the Local Model Gateway.** A Hugging Face access token, for gated models, is sent once to the Local Model Gateway, which validates it with Hugging Face and keeps it in its secret store. It is never stored in Firestore or the app, on web or desktop, and the app sees only whether a token is set and validated. | 2026-12-20 |
| D46 | **No Winner.** No answer is ever marked best. AI, usually the user's own custom Knowledge Cloud model, writes the **Summary**; the user's **Refinement**, their own answer refined with their own knowledge and judgment, can build on the Summary and on elements of any response, or reference neither. *None acceptable* is gone too: a turn without a saved Refinement simply has no training material. **Refined Winner** is now **Refinement** everywhere, and Memory Amber marks saved Refinements and retained memory. Partly supersedes D28 and D30; removes Q19's Winner marker and Q39's Winners question. | 2026-12-23 |
| D47 | **Preference Pairs from a Refinement** (was Q3). One Refinement per turn. Its latest saved version is the **chosen** side of a DPO pair against **every response that finished**; failed responses never take part. The Summary is not paired. Records are named **`(prompt, chosen, rejected)`** (supersedes B1), and each Refinement also yields an SFT record `(prompt, refinement)`. | 2026-12-23 |
| D48 | **What qualifies a Refinement, for now** (part of Q37). A saved Refinement is training material unless it is empty or identical, ignoring whitespace, to one of the turn's responses or to the Summary. The Refinement tab says why when it does not qualify. Stricter criteria stay open in Q37. | 2026-12-23 |

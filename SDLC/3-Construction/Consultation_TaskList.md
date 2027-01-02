# Consultation — Implementation Task List

*Draft 3, 2026-12-23. Epics: **EP-003** (Roster Consultation UX & Parallel Execution) and **EP-004** (Zero-Friction Preference Capture), Release 27.1.*

**Scope:** fully implement the Consultation view's Panel 2 (**Model Collaboration**: Active, Pinned and History) and Panel 3 (the **Models**, **Distillation** and **Refinement** tabs), using the On Device Knowledge Cloud that is already built ([OnDeviceModel_TaskList.md](OnDeviceModel_TaskList.md)) as the user's first real Knowledge Cloud:

* remove every trace of **Winner**;
* resolve the open questions that are specific to the Consultation;
* sign in with Google, the only account Alembra needs (D49);
* define and configure the user's Knowledge Cloud;
* capture every Consultation, for the long term, in the **Preference Store** in the user's own Google Drive (D50), kept in step across every device ([GoogleDrive.md](../../docs/GoogleDrive.md));
* manage the state of the Model tabs in the Models tab;
* generate the Distillation with AI;
* pin, archive and restore consultations in Panel 2;
* edit the Refinement.

The user can always return to a consultation, review it and continue it at any time, unless it is archived.

**Out of scope:**
* **Training**, in any form: [ModelTraining_TaskList.md](ModelTraining_TaskList.md).
* **Analytics**, including the cost meter: [ModelAnalytics_TaskList.md](ModelAnalytics_TaskList.md).

Capture is in scope. D36 makes it independent of training, so everything captured now can be analyzed, and can train a model configured later.

---

## How to use this list

* **One step is one branch and one PR.** Each step leaves the app working, adds tests, and passes the checks:
  * `dart format`, `flutter analyze` and `flutter test`;
  * the Gateway's `pytest` and `ruff`, when it changes.

  Each step updates the docs it changes in the same PR.
* **Real data first.** Real On Device answers and the real Preference Store come right after the contract (C2 to C4). Every later step is then built and judged on real answers, real Distillations and real captured history.
  * **Sample data stays for three things:**
    * OpenRouter Models, until the cloud Gateway exists (K10);
    * tests;
    * the public preview at alembra.org/preview, which has no Local Model Gateway.
* **Step C1 defines the contract.** The client implements `KnowledgeCloudService` over Google Drive (C4); a mock of it backs the tests and the public preview. The chat call written in C1 is the API the Local Model Gateway implements, and later a Personal Knowledge Cloud's Gateway.
* **Web and desktop, fully.** Every step works the same in the web app (Chrome) and the desktop app (Linux first). Where the platforms differ, the step says how each one works.
* **Decisions** below are proposed. Confirm or change them before C1 starts; each confirmed one is recorded in the decision log as a D-number.

## What already exists

| Area | Today | File |
| :--- | :--- | :--- |
| Panel 2 | **Consultations**: a tree of conversations that expand to their turns; search with `Ctrl+Shift+F`. No tabs, pinning, archive or delete. | `app/lib/ui/views/consultation_view.dart` |
| Panel 3 heading | The consultation's description, or *New consultation* until one is given, with a pencil immediately to its right that turns it into a text box. | `consultation_view.dart` (`_ConsultationTitle`) |
| Vertical tabs | **Models**, **Distillation** and **Refinement** (D38), in Tabbed or Split-Grid View. Models reopens on the Model tab last shown; that is remembered once for the whole app, not per turn. | `consultation_view.dart`, `app_state.dart` |
| Streaming | `GatewayClient.streamCompletion(model, prompt)` sends a single prompt with no conversation history. **Only a mock implements it**, for every category including On Device. Failures are simulated: out of memory, timeout, template, and other. *(C1 added the history; C2 made On Device answers real.)* | `app/lib/data/repositories.dart`, `app/lib/data/mock/mock_repositories.dart` |
| Distillation | `streamConsultation` (mock) runs automatically once every response has finished or failed, with blind labels as keys. Shown as plain text. | `app_state.dart` (`_runConsultation`) |
| Winner | About 200 references in the app and 60 in the docs. The main ones:<br>• `ModelResponse.winner`, `toggleWinner` and *None acceptable*;<br>• `Refinement.baseModelId`, `refinedWinner` and `refinementLosers`;<br>• `PreferencePair.winner` and `winnerModelId`.<br>Pairs are built only from a Refinement of a marked Winner. | `app/lib/domain/models.dart`, `app_state.dart` and others |
| Refinement | A text editor. Saving needs a marked Winner and an edit to it. No versions. | `consultation_view.dart` |
| Storage | `KnowledgeCloudService` (C1), with an in-memory mock only. | `repositories.dart`, `mock_knowledge_cloud.dart` |
| Sign-in | None: the app opens straight into the workbench. *(C3 added Google sign-in.)* | — |
| Markdown | Responses and the Distillation are shown as plain text; the app has no Markdown renderer. | — |
| Local Model Gateway | Ollama adapter with a streaming `chat()` that only the smoke test uses; secret store; a config directory per device; Offline Lock. No consultation or storage endpoints. | `gateway/alembra_gateway/ollama.py`, `app.py`, `device.py` |
| Account view | Lists Personal and Shared Knowledge Clouds as placeholders, with *Deploy to Google Cloud*. | `app/lib/ui/views/account_view.dart` |

---

## Decisions

Proposed 2026-12-23. **K** numbers are local to this list; each becomes a D-number when confirmed.

| # | Question | Proposal | Used in |
| :--- | :--- | :--- | :--- |
| **K1** | **No Winner** | **Decided 2026-12-23; recorded as D46.** Partly supersedes D28 and D30, and replaces Q19's ★ and Q39's *Winners* bullet.<br>• **No answer is ever marked best.** AI, usually a custom Knowledge Cloud model, writes the **Distillation**. The user's **Refinement** can build on the Distillation or not reference it at all.<br>• **None acceptable goes too.** A turn without a saved Refinement simply has no training material.<br>• **Refined Winner becomes Refinement** everywhere: the lexicon, the vision, the roadmap, the UX and the brand.<br>• **Memory Amber** marks a saved Refinement and retained memory, no longer Winners. | C0 |
| **K2** | **How Preference Pairs are formed** (Q3, Q38 *How many per turn*) | **Recorded as D47.**<br>• **One Refinement per turn.** Its **latest saved version** is the chosen side of a DPO pair against **every response that finished**. Failed responses never take part.<br>• **The Distillation is not paired**, because it is not a Roster response and is often the user's own model.<br>• **New names:** B1's `(prompt, winner, loser)` becomes **`(prompt, chosen, rejected)`**, the usual DPO terms. SFT records are `(prompt, refinement)`. | C0, C8 |
| **K3** | **What qualifies a Refinement as training material for now** (Q37 criteria) | **Recorded as D48 and built in C0,** because without a Winner the old "any edit" rule had nothing to compare against. Saved, not empty, and not identical (ignoring whitespace) to any one response or to the Distillation. Stricter criteria stay open in Q37. The Refinement tab says whether the current text qualifies, and why not. | C8 |
| **K4** | **The user's Knowledge Cloud in 27.1, and where Consultation History is stored** (was Q2; the storage parts of Q25, Q32 and Q42) | **Revised 2026-12-23 by D49 and D50.**<br>• **The first Knowledge Cloud** is the **On Device Knowledge Cloud**: its models run through the Local Model Gateway.<br>• **Its Preference Store is the user's Google Drive.** The client reads and writes Drive directly, on web and desktop: every consultation, turn, response, Distillation, Refinement version and Preference Pair review. Nothing passes through the Local Model Gateway, and there is no Alembra server.<br>• **Every device keeps a full local copy,** which can be rebuilt from Drive, and an outbox of changes not yet uploaded. It works with no network and under Offline Lock, and uploads when it can.<br>• **How devices stay in step** (records that are only ever added, hybrid logical clocks, and the latest change winning per field) is decided in [GoogleDrive.md](../../docs/GoogleDrive.md) as G1 to G7 (2026-12-24).<br>• **Later:** a Personal Knowledge Cloud (27.2) trains from the same records. | C1, C3, C4, C5 |
| **K5** | **The Distillation Model** (Q38: which model, when it runs, what it produces, cost) | • **Which model** *(revised 2026-12-26 by D67)*: **any model can be the Distillation Model.** It is picked **for each turn** from a drop-down in the Distillation tab's header, listing every model in the Model Library whose health is a solid circle (healthy). A new turn starts with the last model used in any consultation; out of the box, or when that model is not healthy, the first healthy model in the Model Library's order *(D69, replacing "Knowledge Cloud models first")*. The tab also picks the **configuration version**, *Latest* pre-selected, and every version is kept (D69). The turn records the model, so it is part of the consultation's history. "Purpose-built" means one versioned **Distillation Configuration** applied to whichever model is picked, not a separately trained model; every version is kept, and it has its own Panel 1 view (D69, D70).<br>• **When:** automatically, once every response has finished or failed, or a set time (default 60 s) after the first one finishes, whichever comes first. A late response marks the Distillation *out of date*, with **Regenerate**. Picking another model for a distilled turn distills it again.<br>• **What:** Markdown in fixed sections, citing responses by blind label: *Where they agree*, *Where they differ*, *Likely errors*, *Strongest elements*, and a merged *Draft*. It never names a best answer.<br>• **Blind:** it always sees blind labels, so it can never reveal which model wrote what. Blind Mode is only about the user interface and never changes this (D69).<br>• **Cost:** included in the status bar's Consultation cost (0 for On Device). Detailed metering belongs to Model Analytics.<br>• **Offline Lock:** only On Device models can be picked. | C5, C7 |
| **K6** | **Highlighting** (Q39) | **Dropped (D88, D89):** no highlighting feature and no Contribution Record. |
| **K7** | **Continuing a consultation** (Q4) | • **Any consultation that is not archived can be reopened and continued at any time.** Archived consultations can be read but not continued until restored.<br>• **Each turn carries forward its Refinement, else its Distillation** (D51, 2026-12-24). Every model sees one shared thread: each earlier turn's prompt, then the user's saved Refinement of that turn or, without one, its Distillation, so the user's knowledge, or the analysis of every answer, carries forward rather than any one model's answer. Only a turn with neither (the Distillation failed or had not finished) gives each model its own answer.<br>• The composer says which history is sent. A per-consultation choice can come later. | C2, C11 |
| **K8** | **Panel 2: Active, Pinned and Archived** (new; extends D4; **revised 2026-12-24 by D52**) | • **Three vertical tabs** on Panel 2's right edge, like Panel 3's: **Active** (every consultation that is neither pinned nor archived, by its last turn, newest first), **Pinned** (in the order the user gives it by dragging, the only tab that can be reordered; kept across sessions and devices) and **Archived** (by its last turn, newest first) (D77). **Each consultation is on exactly one tab** (D59): pinning moves it from Active to Pinned, unpinning moves it back, and archiving moves it to Archived.<br>• **Each row** shows no turn count, and has buttons as they apply: **Pin** or **Unpin**, **Archive** or **Restore**, and **Delete permanently** on archived consultations only, which asks first. A consultation with no turns yet cannot be pinned or archived.<br>• **Archive** removes a consultation from Pinned. Archived consultations stay captured, exportable and usable for training, and can be read but not continued until restored.<br>• **Delete permanently** removes the consultation and its Preference Pairs from the Preference Store, on every device.<br>• **Pinned and archived** are stored with the consultation, so they follow the user to every device.<br>• *Dropped by D52:* the separate History tab, and closing a consultation from Active. | C10 |
| **K9** | **Model tab state** (extends D38) | • **Per turn:** which vertical tab and Model tab were shown, and the scroll positions. Restored when the turn is shown again, and kept in local preferences, not the Preference Store.<br>• **Streams keep running** when the user moves to another turn or consultation.<br>• **Each Model tab** shows its status shape and live counters. **Stop** and **Retry** work per response and for the whole turn.<br>• **Tab order** is the Active Roster order when the prompt was sent. A model removed from the Model Library later still shows under the name stored with the response. | C6 |
| **K10** | **Sample responses in a real store** | • **OpenRouter Models stay sample data** in this scope, because the cloud Gateway does not exist yet. A mixed roster streams real On Device answers and sample Frontier answers.<br>• **Every sample response** is captured with `sample: true`, is never training material, and is left out of exports unless the user asks for it. | C1, C3 |
| **K11** | **The capture format** (adopts P6 for consultations) | • **One versioned JSON document per turn** (`schemaVersion: 1`), the same in the client, the Gateway's API and the JSONL export.<br>• **Every record keeps its provenance:** model, provider, route, `LLM_type`, BYOM Governance, quantization, temperature, timestamps and `sample`. This lets data that a provider's terms make ineligible be filtered out later (Q5), and gives Model Analytics what it measures. | C1, C3, C14 |

**Left open by this list**, to resolve when the step that needs them starts:
* Blind Mode timing (Q7);
* the OpenRouter Model terms (Q5);
* stricter Refinement criteria (Q37);
* Split-Grid View with the Refinement beside the models (Q38);
* keys for the Distillation and the Refinement (Q38).

---

## Steps

### C0. Remove Winner *(K1, K2)*

- [x] **Domain and state:**
  - Remove `ModelResponse.winner`, `toggleWinner`, `noneAcceptable` and `markNoneAcceptable`.
  - Remove `Refinement.baseModelId`, `refinedWinner` and `refinementLosers`.
  - Rename `PreferencePair.winner`, `winnerModelId` and `loserModelId` to `chosen` and `rejectedModelId` (K2).
  - Build pairs from the Refinement against every response that finished.
- [x] **UI:**
  - Remove the Winner and *None acceptable* buttons, the ★ markers, the Q3 badge and the Winner hint texts from the Consultation view.
  - Update the Dataset, Training, Stewardship and Memory views, the status bar ("Approved Refinements") and the About dialog.
  - Remove the keymap's Winner commands.
- [x] **Sample data and tests:** update `mock_data.dart`, `mock_repositories.dart`, `review_sample_data.dart` and every test that marks Winners.
- [x] **Docs:**
  - Update CoreLexicon (Refined Winner becomes Refinement; drop Winner and Loser).
  - Update Alembra_ProductVision, ProductRoadmap (EP-004, EP-005), UX_Layout, BrandGuidelines (Memory Amber), TechnologyStack, FirestoreSchema, README and app/README.
  - In OutstandingQuestions, record K1, K2 and K3 as D46, D47 and D48; resolve Q3; reduce Q19 to the Blind Mode markers; reword Q4, Q5, Q8, Q25, Q32, Q34, Q35, Q37 to Q39, Q43, P1 and P3; mark B1, D15, D28 and D30 as superseded where D46 to D48 change them.
- [x] **Refinement tab, interim:** it starts empty, with a button (D96) to insert a Distillation at the cursor; saving pairs the Refinement against every finished response, and pairs are rebuilt when a late response finishes. C8 builds the full editor.
- [x] **Check:** `grep -ri winner` finds nothing in `app/` or `docs/` except the history in the Resolved table.

### C1. The contract *(K4, K10, K11)*

- [x] **`KnowledgeCloudService`:**
  - information about the Knowledge Cloud: kind, device, storage used, counts;
  - list consultations by tab (Active, Pinned, History, Archived), a page at a time;
  - load a consultation;
  - create, rename, open, close, pin, unpin, reorder pins, archive, restore and delete a consultation;
  - append a turn;
  - record a response's final state and the Distillation;
  - save a Refinement version;
  - search and export.
- [x] **The chat call:** `GatewayClient.streamCompletion` takes the conversation's messages, built by `chatHistoryFor` (K7), rather than a bare prompt. The model's settings (system prompt, temperature, context window, `keep_alive`) come from the model. Cancelling the stream's subscription is the cancel signal, so no separate cancel token is needed. `isSample` says whether a model's answers are sample text (K10).
- [x] **Domain:**
  - `Conversation` gains `updatedAt`, `activeSince`, `pinnedOrder` and `archivedAt`.
  - `Turn` gains the Distillation's model, template version and state (`outOfDate`), and Refinement versions.
  - `ModelResponse` stores the model's name and provenance at send time (K11), and `sample` (K10).
- [x] **Serialization:** JSON at `schemaVersion: 1`, with round-trip tests.
- [x] **The mock:** `MockKnowledgeCloudService` replaces `MockConsultationRepository` and `MockPreferenceRepository`, for tests and the public preview. It stores every record in the capture format.
- [x] **The app writes as things happen:**
  - a consultation is stored once it is described or sent a prompt;
  - each turn is stored when sent;
  - each response when it ends, and the Distillation when it is done;
  - each Refinement version when saved, and pair reviews when changed.

  The store derives the Preference Pairs itself, with the same rule as the app (`preferencePairsFor`, stable pair ids). [docs/PreferenceStore.md](../../docs/PreferenceStore.md) documents the contract and the format.

### C2. Real On Device answers *(K7)*

- [x] **`POST /api/v1/device/models/{name}/chat` in the Local Model Gateway** (`gateway/alembra_gateway/chat.py`): an SSE stream wrapping Ollama's `/api/chat`.
  - It sends the model's system prompt, temperature, context window and `keep_alive`, and the conversation's messages.
  - Events: `token`, `thinking` (kept apart from the answer; the client drops it until C6 decides how to show it), `usage`, and `error`.
  - Closing the connection stops generation. Checked against a real Ollama: a long answer cancelled after 279 tokens left Ollama idle within 3 seconds.
- [x] **Failures** map to `ResponseFailure`, always as an `error` event, never an HTTP error:
  - out of memory, from Ollama's messages;
  - timeout, from Ollama's or when nothing arrives within 5 minutes;
  - template, when a chat-template marker appears in the answer or it runs past 8,192 tokens (runaway output stopped);
  - other, including a model not in Ollama and Ollama not running.
- [x] **Token counts and timings** come from Ollama's final chunk. The client stores the model's own token count, prompt tokens, tokens per second and total time with the response (new optional fields in capture format version 1). `streamCompletion` now carries `CompletionText` and `CompletionUsage` events.
- [x] **Context window details** *(D102)*: after a finished answer's token details, its Model tab's footer adds the context window it ran with and how much of it the prompt and answer used: *First token 54585 ms · Wrote 1,176 tokens · Context window 8,192 tokens: read 2,234 + wrote 1,176 = 3,410 used (42%)* (`tokenDetails`; the size from the response's provenance; the read + wrote split only when the model reports its prompt tokens). The Distillation tab gets the same footer once it is done (*Wrote 1,267 tokens · Context window …*, where *wrote* includes the audit the tab does not show): `streamDistillation` now carries `CompletionText` and `CompletionUsage` events too, and the turn stores `summaryTokens`, `summaryPromptTokens` and `summaryContextWindow` (in the capture format and the `summary.recorded` record). *Tests: `test/workbench_test.dart`, `test/consultation_json_test.dart`.*
- [x] **`HttpGatewayClient`** (`app/lib/data/local_model_gateway/http_gateway_client.dart`) routes On Device models here, and everything else to the sample Gateway (K10). Their responses are captured with `sample: false`. From this step on, the desktop app and the web app with a Local Model Gateway consult real On Device models.
- [x] **Tests:**
  - Gateway: `tests/test_chat.py`;
  - app: `test/http_gateway_client_test.dart`, and the usage test in `knowledge_cloud_test.dart`;
  - live, on the VM and in Chrome, against a real Local Model Gateway and Ollama: `test/local_model_gateway_live_test.dart` with `ALEMBRA_LMG_CHAT`. This also settles H2: the browser streams the answer piece by piece.

### C3. Google sign-in *(D49, G1, G6)*

- [ ] **A spike first,** against a test Google account, with `tools/drive_spike.py` *(written; to run once the project below exists)*:
  - files written by the Desktop client can be read by the Web client in the same Google Cloud project with `drive.file`;
  - creating a file with a reserved id twice is refused;
  - the changes feed lists only Alembra's files, though the test account's own file changed too.

  If the first check fails, switch to the Google Picker fallback ([GoogleDrive.md](../../docs/GoogleDrive.md#both-platforms)) before C4.
- [ ] **Alembra's Google Cloud project** *(the owner's to create)*:
  - the OAuth consent screen, with brand verification;
  - a Web client (alembra.org, and `localhost` with a fixed port for development, plus `http://localhost:8765` as a redirect URI for the spike) and a Desktop client;
  - the client ids as repository secrets: `ALEMBRA_GOOGLE_WEB_CLIENT_ID`, `ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID` and `ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET` (CI's release builds already pass them to the app).
- [x] **A privacy policy and terms of service on alembra.org:** `privacy.html` and `terms.html`, linked from the landing page's footer, the sign-in screen, About Alembra's footer, the Account view's **Privacy and terms** section (with **Manage access in your Google Account** when signed in) and the command palette (**Help: Privacy policy**, **Help: Terms of service**), and from Google's consent screen once Branding has them (Initial Setup, step 4d). *Drafts: the owner reviews them before brand verification.*
- [x] **`AuthService`** (`app/lib/data/auth/`): signs in, remembers the account's identity on the device (never a token), gives the Drive store `drive.file` access tokens, and signs out. Both platforms refuse a sign-in that left Drive unchecked. A build without Alembra's OAuth clients (`--dart-define`) opens on Initial Setup instead, never on the workbench without an account.
- [x] **Web:** Google Identity Services through `google_sign_in_web`. One click asks for the account and every scope; the token reads the account from Google's userinfo endpoint. No refresh token in the browser: an expired access token is renewed from a click, as the same account.
- [x] **Desktop:** the system browser with a loopback redirect and PKCE, the same on Linux, Windows and macOS. The refresh token goes in the OS credential store (`flutter_secure_storage`; CI's Linux build installs `libsecret-1-dev`). Signing out deletes it and asks Google to revoke it.
- [x] **A sign-in screen** before the workbench, with Google's own *Sign in with Google* button. It says why Google is needed: Alembra has no server, and saves the user's work in an `Alembra` folder in their own Google Drive, which is all it can see. **Create a Google account** opens Google's sign-up page in the browser. After the first sign-in, the app opens offline and under Offline Lock.
- [x] **Google Drive access and the `Alembra` folder** (`app/lib/data/drive/`): after signing in, and each time the app opens, the app finds the folder by its tag (`appProperties: alembraRoot=1`) wherever the user moved it, or creates it in My Drive with `alembra.json`, applying the two-roots rule when two devices create it at once. Drive calls renew a refused token once, retry rate limits and server errors with backoff, and wait under Offline Lock. The Account view shows the folder, with **Open in Google Drive**, **Allow access** (the web, after an hour or a reload) and **Try again**. *Tests: `test/google_drive_test.dart` on a FakeDrive (`test/fake_drive.dart`), and the Drive cases in `test/sign_in_screen_test.dart`, on the VM and in Chrome.*
- [x] **Initial Setup** (`app/lib/ui/initial_setup_screen.dart`): a build without OAuth clients walks the user through making their own in Google Cloud (project, Drive API, Google Auth Platform in four parts each with its own link and the console's labels click by click: describe the app, add yourself as a test user, add the scopes from one line to copy, and link alembra.org's privacy policy and terms under Branding, so Google's consent screen links to them instead of saying the app gave none; then a Desktop or Web client, click by click too: named Alembra, the Web client's origin to copy, not an AI-powered agent, and the secret copied at once since Google may not show it again) and pasting it in. The pasted client is checked and kept (`ConfigurableAuth`, `PrefsOAuthClientStore`: ids in shared preferences, the Desktop secret in the OS credential store), and the app goes on to the sign-in screen. Before keeping it, Initial Setup catches copying mistakes: the secret pasted as the ID or the other way round, the whole downloaded JSON file pasted (which fills both fields), and then Google's token endpoint, sent a made-up code, tells an unknown client ID from a wrong secret (`GoogleClientChecker`); **Save anyway** covers a client Google does not know yet, and offline the client is kept unchecked; the build's clients always win. **Non-functional UX Review** opens the workbench on sample data with a banner, and leads back to Initial Setup from the banner, the Account view and the command palette. *Tests: `test/initial_setup_test.dart` and `test/google_client_checker_test.dart`, on the VM and in Chrome.*
- [x] **Adding a device:** Initial Setup first asks *Have you set up Alembra before?* A browser or computer opened for the first time cannot know that the user set up a Google Cloud project on another device, so it asks. **Yes, on another device** gives **Add this browser** (or **computer**): create this device's client in the same project, then paste it. **No, this is my first time** gives the five steps. **Change** goes back to the question. *Tests: the `another device` group in `test/initial_setup_test.dart`.*
- [x] **The Account view** shows the Google account, with **Sign out** (also in the command palette), which asks first. *The warning about changes still waiting to be uploaded, and the offer to remove this device's local copy, arrive with C4's outbox and local copy (`AppState.pendingUploads`).*
- [x] **The public preview** opens without sign-in, on sample data, with a banner saying nothing is saved (G6). It moved from alembra.org/app to alembra.org/preview when /app/ became the real app.
- [x] **alembra.org serves the real app** (`.github/workflows/site.yml`): /app/ is built with Alembra's Web client (the repository secret `ALEMBRA_GOOGLE_WEB_CLIENT_ID`), so it signs in and uses the visitor's Local Model Gateway. The desktop downloads are built with the Desktop client (`ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID` and `ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET`, in `app.yml`). The landing page and privacy policy say what works today. Without the secrets, both open on Initial Setup.
- [ ] **Turn it on:** the three repository secrets set from Alembra's Google Cloud project, `https://alembra.org` among the Web client's Authorized JavaScript origins, the consent screen published (**Audience → Publish app**) so people other than the test users can sign in, and a release tagged so the downloads carry the Desktop client.
- [x] **Tests** use a fake sign-in (`test/sign_in_screen_test.dart`), and run the desktop flow against a real loopback server and a fake Google, and the web flow against a fake Google Identity Services (`test/google_sign_in_test.dart`). A test checks that no Google token is written to shared preferences.
- [ ] **A real sign-in,** on Linux and in Chrome, once the project exists: the refresh token lands in the credential store, the `Alembra` folder is created in the test account's Drive and found again from the other platform, the app reopens offline, and signing out revokes the token.

### C4. The Drive store and sync *(K4, K10, K11, G1 to G5, G7)*

*The first part is built: the store, the fold, the local copy and outbox, reading, the sync status, and the tests. A signed-in app now keeps its consultations in the user's Drive; the sample data is only for the public preview and the non-functional UX review. The spike (C3) is still to run against a real account.*

- [x] **`DriveKnowledgeCloudService`** (`app/lib/data/sync/drive_knowledge_cloud.dart`) implements C1's contract over Drive, in the layout of [GoogleDrive.md](../../docs/GoogleDrive.md#the-layout-in-drive):
  - the root folder, found by `appProperties`, with the two-roots rule *(built with C3: `DriveRoot`)*;
  - one folder per consultation, and `tombstones/`, found by a `folder` tag;
  - records that are only ever added (`sync_record.dart`), with HLC record ids (`hlc.dart`), readable file names and `appProperties` tags.
- [x] **The fold** (`fold.dart`): records are built into C1's domain objects by the merge rules. Preference Pairs come from `preferencePairsFor`, with pair reviews laid over them; a newer Refinement version starts its pairs unreviewed, as before. Records from a newer Alembra are kept but not folded, and a broken file is skipped.
- [x] **The local copy and the outbox** (`local_store.dart`): one Dart database on both platforms (`sembast`, G4), IndexedDB on web and a file in the app's data folder on desktop. Each Google account has its own.
  - Ids are reserved with `files.generateIds`, so a repeated upload is refused, never doubled.
  - Uploads are tried again at every sync, and wait under Offline Lock.
- [x] **Reading:**
  - a first sync on a new device, which saves the page token first; its progress shows in the status bar;
  - then the changes feed, every 15 seconds while connected, at once when the app comes back to the front, and when Offline Lock is turned off.
- [ ] **Compaction** into bundles once a consultation holds more than 100 loose records, or when it is archived. *(Reading bundles is built; writing them is not.)*
- [x] **The contract gains** a stream of changes from other devices (`remoteChanges`) and a sync status (`syncStatus`). The views reload when another device's changes arrive, and a turn still answering here keeps showing its stream. A turn another device is still answering is replaced at each reload, so its answers appear as that device records them (fixed 2026-12-30: such a turn used to stay stuck as waiting and show failed). A **Google Drive** status bar item shows whether everything is synced, how many changes wait, and why a sync failed.
- [x] **What is written, and when:** every turn when it is sent; every response when it ends, with its text, tokens, latency, failure and provenance; the Distillation; every Refinement version and pair review. Consultation and turn ids are now unique across devices.
- [ ] **Several instances:** Web Locks and a BroadcastChannel on web, and a lock file on desktop, so only one instance syncs.
- [ ] **What the other device did,** shown where it matters: *Sent from Chrome at the same time*, *A newer version from Linux desktop replaced yours* with **Compare** and **Restore**, *1 turn added after it was archived*, and the changes a tombstone dropped, with **Keep as a new consultation**. *(The merge itself is built and tested; these notices are not.)*
- [ ] **`devices/<replicaId>.json`:** each device's name, platform, app version and when it was last seen.
- [ ] **A faster fold** for large stores: today every change folds every record again, which is fine for thousands of records but not for tens of thousands.
- [x] **Tests** run on a `FakeDrive` (`test/drive_store_test.dart`, `test/drive_store_app_test.dart`, on the VM and in Chrome), with two or three simulated devices:
  - the cases in [When two devices change the same thing](../../docs/GoogleDrive.md#when-two-devices-change-the-same-thing): both send a prompt, both save a Refinement, both rename, archived while another continues, deleted while another holds changes, and two reviews of one pair;
  - a clock running an hour fast;
  - an upload sent again after its answer was lost;
  - records applied in shuffled orders, with duplicates, which give the same state;
  - restarting keeps the outbox, which uploads after the app opens again;
  - the outbox drains in order, and waits offline and under Offline Lock;
  - each account's local copy is its own.

### C5. The user's Knowledge Cloud *(K4, K5)*

- [ ] **A Your Knowledge Cloud page** in the Account view's Panel 3. It shows:
  - the Knowledge Cloud's kind: On Device now, with Personal and Shared marked *27.2* and *27.4*;
  - the Google account, and the `Alembra` folder in Drive, with **Open in Drive**;
  - how much Drive space Alembra uses, and how much is free;
  - sync: last synced, changes waiting, and the devices that have synced;
  - this device, and the Local Model Gateway's state, linking to the Doctor when it is not ready;
  - counts of consultations, turns, Refinements and Preference Pairs.
- [x] **Distillation Model settings** *(D67)*: their own page in Panel 3 of the Model Library, opened from Panel 2's header (and from the Distillation tab and the command palette), not on this page. Instructions and temperature, applied to whichever model distills a turn; each saved change takes a new version. *(To be replaced by the Distillation Configuration view, C7, D70.)*
- [ ] **When it runs,** on the same settings page: *Run automatically*, with the wait in seconds, or *On demand* (Q38).
- [ ] **Export and Back up**, wired up in C14. Each Knowledge Cloud model's Training Mode stays where it is, on the model.
- [ ] **A Knowledge Cloud status bar item** with its own dialog (D34): the sync state, changes waiting in the outbox, **Sign in again** when the token has expired, and a link to the page.
- [ ] **With no Local Model Gateway,** consultations are still kept in Drive; only On Device models are unavailable, with a link to the Doctor. On web, the Doctor guides installing the Local Model Gateway; on desktop it starts with the app.

### C6. Model tab state *(K9)*

- [ ] **Per-turn view state** (vertical tab, Model tab, scroll positions), restored when the turn is shown again and kept in local preferences.
- [ ] **Streams continue** while another turn or consultation is shown. Panel 2 shows a spinner on turns still streaming.
- [x] **Stop the whole turn** from the button above **Consult** (or `Escape`): enabled from Consult until the Distillation is complete; it stops every model, withdraws the turn on every device (`turn.removed`), shows the previous turn and returns the prompt to the composer. Replaces the header's Stop, which kept partial responses.
- [ ] **Stop and Retry**, for one response and for the whole turn. A retried response replaces the earlier one, which is kept in history.
- [ ] **Live counters:** status shape, tokens, tokens per second and latency on each Model tab and in Split-Grid View.
- [ ] **Keys:** `Alt+1..N` and `Ctrl+PageDown`/`Ctrl+PageUp` follow the stored tab order.
- [ ] **Markdown:** responses render Markdown (code blocks with copy, tables, lists) in Model tabs, Split-Grid View and the Distillation, identically on web and desktop. Choose the package in this step.

### C7. The Distillation *(K5)*

- [x] **Any model distills, picked for each turn** *(D67)*: the Distillation tab's drop-down lists every healthy model in the Model Library (only On Device ones under Offline Lock). Picking another model for a distilled turn distills it again. The turn records the model and the settings version, which travel with it to Drive and into the capture format.
- [x] **Real On Device Distillations:** an On Device Distillation Model distills through the Local Model Gateway's chat route, with the Distillation Configuration in place of its own system prompt and temperature, and the prompt and responses under blind labels only. Other categories distill in the sample Gateway until the cloud Gateway exists (K10).
- [x] **The Turn Distillation and its configuration** *(D68)*, as specified in [DistillationModelConfigurationDialog.md](../1-ProductManagement/DistillationModelConfigurationDialog.md): the configuration sections C1–C9 in three groups (Profile & Scope, Prompt Specification, Runtime & Safeguards), assembled into a system message and a user message with the responses isolated as untrusted input; `MAJOR.MINOR` versions (existing `vN` settings read as `N.0`); the output contract O1–O7 with the Distilled Response shown first and the audit collapsible; temperature, top P, output budget and timeout, sent to the Local Model Gateway; the context-window check (warn and stop, or truncate with a banner); the Self-Judge badge. **Start from** copies the Distilled Response.
- [ ] **The rest of the Turn Distillation** *(D68)*: validation of the output and retry, two-pass mode, reasoning policy, Grounding-Attached and Tool-Verified modes, fallbacks, and *Try on a turn*. Open points: Q47.
- [x] **The Distillation Configuration view** *(D70)*: a Panel 1 glyph directly below Roster Consultation (`Ctrl+Shift+G`; `Ctrl+S` saves); Panel 2 with the version block (every version, read-only older versions, Compare; since D106, standard and custom versions with Use … for new turns) and a row per section C1–C9 in three groups, plus *Assembled prompt*; Panel 3 the section editor, with Reset section and Compare with. One draft across sections, kept on the device; one Save makes one version. The Distillation tab's glyph (at the turn's version) and the command palette also open it; the Model Library header's button was removed (D121). Replaces the Model Library's settings page.
- [x] **Every configuration version kept, and picked per turn** *(D69)*: a Save adds a version and never overwrites; version history with view, compare and restore; a second drop-down in the Distillation tab picks the version, *Latest* pre-selected, and the turn records the actual version.
- [x] **Distillation Model and Configuration above the Model Roster** *(D67, D69)*: one line with both drop-downs, for the next prompt; its glyph and label open the Distillation Configuration view. The Distillation tab keeps its own pair for the selected turn.
- [x] **Default Distillation Model** *(D69)*: the last model used in any consultation; out of the box, the first model in the Model Library, or the first healthy one after it.
- [x] **Only suitable Distillation Models** *(D90)*: the drop-downs leave out a model whose context window cannot hold a Distillation (the instructions, the output budget and 2048 tokens for responses); an On Device model counts at the largest window that fits the GPU, and is grown to what the turn needs when picked or run.
- [x] **One-click fixes for failures** *(D90)*: **Try again** on any failed response (asks the model again, then distills the turn again); in the Distillation tab, a larger context window for the model when the GPU has room, **Distill with** another model that can hold the turn, **Try again**, **Open the Distillation Configuration**, or **Open Models**, by failure kind (`DistillationFailure`). Tests: `model_fixes_test.dart`.
- [x] **Distillation Configuration 1.1: a complete Distilled Response** *(D95)*: C3 inventories what each response adds and keeps what survived the audit; C6 asks for an answer at least as informative as the most informative response (*Complete, not minimal*, *Verified only*); O6 carries in every contribution O4 lists. The built-in configuration keeps 1.0 and adds 1.1 as the latest (`DistillationConfiguration.builtIn`); a saved configuration still on the built-in 1.0 gets 1.1 when it loads. C3 also splits compound claims and checks each superlative, ranking, number and date on its own. The Distillation tab shows only the Distilled Response; the audit is kept in the stored Turn Distillation. Tests: `distillation_model_test.dart`, `workbench_test.dart`.
- [x] **Distillation Configuration 1.2: every contribution, item by item** *(D105)*: C3 inventories each response's contributions one item per bullet and checks the list before writing the answer; C6 adds a short-factual-question example and rules out a one-sentence answer when a response says more; O4 and O6 say the same. 1.0 and 1.1 are kept as they were (`DistillationContent.v1_1`); a saved configuration still on an unchanged built-in version gets the later ones when it loads. Tests: `distillation_model_test.dart`.
- [x] **Standard and custom configuration versions** *(D106)*: standard versions (*Standard 1.2*, id `1.2`) come with the app, read-only and never stored; Save makes the next custom version (*Custom 3 · from Standard 1.2*, id `C3`), stored in the user's settings, which new turns then use. New turns use **Standard (latest)** by default, which follows each new standard version; any version can be used instead, and a newer standard is noted with Compare. Each turn records the version id and a content fingerprint (`summary.templateFingerprint`); a version this device lacks, or has with other content, is named as such. Settings saved before D106 are read by content: standard matches become references, the rest custom versions. *Raise major version* and *Restore* are gone. Tests: `distillation_model_test.dart`.
- [x] **Labeled Save and Discard below the unsaved-changes line** *(D106)*: **Save as Custom N** (disabled while a check finds a problem) and **Discard changes**, which asks first, repeat Panel 2's icon-only header buttons where the changes are counted. Tests: `distillation_model_test.dart`.
- [x] **Save only in the body** *(D106)*: the header's Save and Discard icons are gone; **Save as Custom N** (`Ctrl+S`) and **Discard changes** are the only Save and Discard. A standard version's help reads *Standard configurations are read-only.* / *Edit the configuration to create a new configuration.*; custom versions keep theirs. Tests: `distillation_model_test.dart`.
- [x] **Import and Export for sharing configurations** *(D108)*: Panel 2's header. Export (custom versions only) asks for a name (letters, numbers and dashes, at least 3; recorded as `exportedAs`) and saves `alembra-distillation-config_<name>.json` with the content, its standard version and fingerprint; Import (always) asks for a name (from the file's `exportedAs`; a duplicate turns the field red; Import disabled until valid), adds the file as the next custom version with that name (*Custom 4 · team-brief*) and selects it in the Version drop-down, without changing what new turns use; anything refused is explained in a dialog, one title per problem (`DistillationImportProblem`): a duplicate names the identical version and offers to open it; damaged JSON, a non-configuration, a newer format, a file edited after export (its fingerprint no longer matches; only files as Alembra exported them are imported) and a failed section check each say so. `DistillationConfiguration.exportFile` / `importFile`, `pickTextFile`. Labeled buttons, not icons. Tests: `distillation_model_test.dart`.
- [x] **Default for new turns, at the top of Panel 2** *(D106)*: a drop-down of the version new turns use (*Standard (latest)* or any other), above a divider from the version block; Replaces *Use … for new turns* and *Use Standard (latest)*; the version block no longer marks the default (*· in use* is gone); the turn's picker says *· default*. Tests: `distillation_model_test.dart`.
- [x] **Any version can be the basis for a custom version** *(D109)*: the version shown, standard or custom, is editable; Save makes the next custom version from it and shows it, leaving the default alone. The draft records the version it edits (`draftOf`), so changing the default keeps unsaved changes; opening another version with unsaved changes asks first. Dates read *saved 30Dec2026*. Tests: `distillation_model_test.dart`.
- [x] **Arrow keys in the configuration's rows**: Up and Down move the focus through C1–C9 and *Assembled prompt*, with a focus ring, and Panel 3 shows the focused row; a click focuses the rows, and `Ctrl+Shift+G` (or `Ctrl+2`) lands on them. Tests: `panel2_keys_test.dart`.
- [x] **The Distillation tab's header row:** the Configuration drop-down is 20% narrower, and the Distillation glyph sits right of it, opening the Distillation Configuration at the version the turn used, its tooltip naming it (*Open Standard 1.1 in the Distillation Configuration*); the glyph at the row's start is now only a label. *Tests: `distillation_model_test.dart`.*
- [x] **Rename custom versions; the saved date on its own row** *(D117)*: a **Rename** pencil to the right of a custom version's name in the version block opens a name dialog (letters, numbers and dashes, at least three), showing *Custom 3 · team-brief*. Custom version names are unique, ignoring case; renaming never changes the content or the id turns record. *Saved 30Dec2026* moves to its own line under *From Standard 1.2*.
- [ ] **`POST /consultation/distillation`:** a Gateway route that takes the settings and the blind-labeled responses, so a Personal Knowledge Cloud distills the same way. The default instructions ship with the client, and the user's edited version is sent with each Distillation.
- [ ] **States:**
  - waiting for *n* responses, with the time left before it runs;
  - writing;
  - done;
  - failed, with the reason *(the reason is shown; **Retry** remains)*;
  - *out of date*, when a response arrives or is retried after it ran.
- [ ] **Regenerate,** for a Distillation out of date. The model picker and the model and settings version that wrote it are already shown (D67); earlier Distillations of the turn are still to be kept and shown.
- [ ] **Rendering:** the fixed sections render as Markdown, and blind labels are links that open their Model tab.
- [ ] **Tests** cover the sections, failed responses, and that no model name or provider ever reaches the prompt.

### C8. Editing the Refinement *(K2, K3)*

- [x] **Starting points** *(D96)*: it starts empty. A button inserts a Distilled Response at the cursor, in place of any selection, and Ctrl+Z takes it back (on the web through the browser's `insertText` editing command, whose undo history the browser keeps; on the desktop through the controller, `platform/insert_text*.dart`): **Copy the current Distillation** while only this turn's can be copied (greyed out until it is complete), else **Copy Refinement** beside an outlined drop-down of turns, latest first: *Current Turn - <prompt>* (its Distillation, picked once complete) and *Turn n - <prompt>* (its saved Refinement) or, without a saved Refinement, *Turn n Distillation - <prompt>* (`AppState.distillationsFor`, `AppState.refinementsFor`; earlier Refinements added by D98). Responses are no longer copied in. Writing from scratch is just as valid. Tests: `workbench_test.dart`.
- [x] **Copy and paste keep the Markdown:**
  - Copying a selection in a response, the Distillation or the Refinement preview (Ctrl+C, Cmd+C or the context menu) puts the Markdown source of what was selected on the clipboard, not the rendered text. Marks, link targets and list numbers the selection only partly covers are taken in whole; when nothing matches, the selected text is copied as it is (`markdownOfSelection` in `ui/widgets/markdown_clipboard.dart`, used by `MarkdownView`).
  - Pasting into the Refinement fits the Markdown to where it lands (`adaptPastedMarkdown`): lines pasted at an empty list item, or on the line after one, carry on its bullets or its numbers, nested lines keep their indent, and a list pasted after a paragraph starts on a line of its own. Rendered bullets (•) become `- `. The copy button goes through the same adaptation. Ctrl+Z takes a paste back in one step.
  - On the desktop the editor's paste action and its context menu's Paste are overridden; on the web the browser's `paste` event is caught, which needs no clipboard permission (`platform/paste_text*.dart`).
  - Tests: `markdown_clipboard_test.dart`, `markdown_test.dart`, `workbench_test.dart`.
- [ ] **Saving:**
  - a draft is autosaved locally while typing;
  - **Save** creates a new version in the Preference Store;
  - **Discard changes** returns to the last saved version;
  - **Delete Refinement** removes it and its pairs.
- [ ] **Edit after saving,** at any time while the consultation is not archived. Earlier versions are listed and can be restored; only the latest is training material.
- [ ] **Compare** shows the Refinement against the Distillation or any response, as a diff.
- [ ] **A line under the editor** says whether the text qualifies (K3), and how many Preference Pairs saving it will make.
- [ ] **The Refinement vertical tab** turns Memory Amber when a saved version exists.

### C9. Highlighting — dropped (D88, D89)

*Not to be built: users copy from a response into the Refinement as in any document, which needs no feature or documentation.*

### C9a. Interrupted steps

- [x] **A response or Distillation that nothing is running** (cut off by a reload, or a failure that was not stored) shows it failed, in the error color, instead of waiting forever (`AppState.responseInterrupted`, `distillationStalled`). The Distillation tab explains it and offers **Distill now** (`distillNow`), which distills the responses that arrived; picking another Distillation Model or configuration version also runs it. *Tests: `test/app_state_test.dart`, `test/consultation_stages_test.dart`.*

### C9b. Context for a turn *(D91)*

- [x] **A + to the left of the composer** opens a menu that adds context to the turn; for now, **Add files…** (`file_selector`: the system's dialog on the desktop, the browser's on the web).
- [x] **Text files only,** up to 256 KB each and ten in all (`AppState.addPendingFiles`); a file too large is never read whole, and a file with the name of one already added replaces it. What is left out is explained.
- [x] **Chips above the prompt** for the added files, each opening the file and removable; under the prompt once sent, in Panel 3 and the Dataset view. **Stop** hands them back with the prompt.
- [x] **Where the files go:** stored with the turn (`Turn.files`, the capture format's `files`); every model gets them ahead of the prompt (`Turn.fullPrompt`), and so do the Distillation Model, later turns' shared thread and the turn's Preference Pairs.
- [x] Tests: `turn_files_test.dart`.
- [x] **Images and PDFs** *(D92)*: PNG, JPEG and GIF images up to 5 MB (20 MB per turn), sent as images to models that can see (an On Device model whose Ollama reports `vision`, an OpenRouter Model) and as `<image name="…"/>` to every model; a line above the chips names the models that cannot see. PDFs up to 20 MB, kept as the text the Local Model Gateway reads with `pypdf` (`POST /api/v1/device/documents/text`); a scanned PDF is refused. The Local Model Gateway's interface level is now 2. Tests: `turn_files_test.dart`, the Gateway's `test_documents.py` and `test_chat.py`.
- [x] **Images for the Distillation Model and in the training export** *(D93)*: a Distillation Model that can see gets the turn's images with its request (`DistillationRequest.images`, each reckoned at 1,024 tokens, which its context window and the other models offered are sized for), and the composer's line names a Distillation Model that cannot. Each Preference Pair carries the turn's images as data URIs (`PreferencePair.images`), and the training JSONL adds them as `images` for vision DPO; they count in the pair's content key, and a pair without images keeps its key. Tests: `turn_files_test.dart`, `http_gateway_client_test.dart`.
- [x] **Pasting an image** *(D94)*: Ctrl+V or Cmd+V in the composer adds the clipboard's image as *Pasted image HH.MM.SS.png*; any image Flutter decodes that is not PNG, JPEG or GIF (Windows gives BMP) becomes a PNG; text on the clipboard pastes as text. The web reads the browser's paste event (`platform/paste_image_web.dart`); the desktop overrides the prompt's `PasteTextIntent` and reads the clipboard with `pasteboard` (`platform/paste_image_io.dart`). The prompt's right-click **Paste** still pastes text only. Tests: `turn_files_test.dart`.
- [ ] **More kinds of context:** text from scanned PDFs (OCR), pasted text, a folder, a URL, Long-Term Memory sources.
- [x] **Dropping files** onto the composer (`desktop_drop`, on the desktop and the web): the prompt is outlined while files are dragged over it; a folder is left out, with a note. The chips sit just above the prompt.

### C10. Model Collaboration: Active, Pinned and Archived *(K8, D52)*

- [x] **Three vertical tabs** on Panel 2's right edge: **Active** (neither pinned nor archived), **Pinned** and **Archived** (`CollaborationTab` in `app_state.dart`); each consultation is on exactly one of them (D59). A new consultation shows Active. Each tab says when it is empty.
- [x] **Each row:** no turn count; **Pin** or **Unpin**, **Archive** or **Restore**, and **Delete permanently** on archived rows, confirmed and naming what is lost. *Revised by D71, below.*
- [x] **Delete on every row** *(D71)*: right of the pin (after **Restore** on archived rows). A confirmation deletes the consultation from Alembra's lists on every device and keeps its data (a synced `removedAt`; no tab, search, quick open or recent list shows it, while its Refinements and Preference Pairs stay in the Dataset and in exports); **Also delete its data** deletes it with its data instead, for any consultation, not only archived ones. *Tests: the Panel 2 group in `test/workbench_test.dart`, the store contract in `test/knowledge_cloud_test.dart`, and two devices in `test/drive_store_test.dart`.* The buttons sit outside the row's double-click area, so they act at once. A consultation with no turns shows neither **Pin** nor **Archive**, and the state refuses both (`canPinOrArchive`). *Tests: the Panel 2 group in `test/workbench_test.dart`.*
- [x] **Drive's Trash for deletes with the data** *(D72)*: once the tombstone is uploaded, the consultation's Drive folder goes to the Trash (recoverable for 30 days), or is deleted at once with **Skip the Trash when deleting** (Account view, Google Drive section; off by default, saved in `AppConfig.skipTrashOnDelete`, recorded in the tombstone). Each sync now reads the changes feed before uploading, so another device's late changes to a deleted consultation are dropped, not sent into a new folder. *Tests: `test/drive_store_test.dart` (Trash, skip the Trash, late changes dropped), `test/sign_in_screen_test.dart` (the setting).*
- [x] **Erased from every device** *(D73)*: deleting with the data erases the consultation's records from the local copy (with its Preference Pair reviews and any unsent changes, which leave the outbox) on this device at once and on each other device when it syncs or opens; only the tombstone is kept. The local database is compacted afterwards, so the text is not left in the desktop file. The dialog says when each device is erased. *Tests: `test/drive_store_test.dart` (two devices, the outbox), `test/local_store_test.dart` (the file's bytes).*
- [x] **Erase this device's copy when signing out** *(D74)*: a second **Data protection** setting in the Account view (with **Skip the Trash when deleting**), off by default, saved in `AppConfig.wipeLocalCopyOnSignOut`. When on, `signOut` calls `DriveKnowledgeCloudService.wipe`, which closes the local copy and deletes its database (`deleteLocalStore`: the file on desktop, the IndexedDB database on the web); the sign-out dialog says so. *Tests: `test/drive_store_test.dart` (wipe, then rebuilt from Drive), `test/drive_store_app_test.dart` (sign-out keeps the copy by default and erases it when on), `test/sign_in_screen_test.dart` (the setting and the dialog).*
- [x] **Tight data control on the site** *(D72 to D74)*: `index.html` (three privacy cards, the privacy-conscious teams card, an FAQ on sensitive research and regulated data), `privacy.html` (deleting a consultation, erasing at sign-out) and `docs/Alembra_ProductVision.md` (pillar 5, audience table, a messaging theme).
- [x] **An archived consultation** cannot be sent a prompt: Consult says to restore it.
- [x] **The focus key on the panel headers**: hovering the empty space in Panel 2's or Panel 3's header shows *Focus Panel 2 (Ctrl+2)* or *Focus Panel 3 (Ctrl+3)*, from the user's keymap (`PanelSlot`, set by the workbench; `PanelHeader`). *Tests: `test/workbench_test.dart`.*
- [x] **Keys for the tabs** (D55): in the panel with focus, `Ctrl+PageDown` / `Ctrl+PageUp` show the next / previous vertical tab and `Ctrl+Alt+1` to `3` show one by position, the same in Panel 2 (Active, Pinned, Archived) and Panel 3 (Models, Distillation, Refinement). Each tab's tooltip shows its key on a second line. A Panel 1 shortcut puts focus in its view's Panel 2, so from another view `Ctrl+Shift+C` then `Ctrl+Alt+2` shows Pinned; pressed again while its view is shown, it hides and shows Panel 2, like a click on its glyph. A click anywhere in a panel gives it focus. The app opens with focus in Panel 2. `Ctrl+2` and `Ctrl+3` focus Panel 2 and Panel 3 (D57). *Tests: `vertical-tab keys act on the panel with focus` in `test/workbench_test.dart`.*
- [x] **Arrow keys in Panel 2's Consultations list**, as in VS Code's tree views: `Up` / `Down` move the keyboard focus through the rows shown (consultations and turns), stopping at the first and last; `Left` collapses the focused row's consultation and `Right` expands it; `Enter` or `Space` opens the focused row. Moving onto a turn opens it in Panel 3; onto a consultation, Panel 3 keeps what it shows, and `Down` onto an expanded consultation goes on to its first turn (`Up` still reaches its row). The focused row has a ring. `Ctrl+2` lands on the list, at the selected turn (`ConversationTree.listFocus`), and a click focuses the row clicked. *Tests: `test/panel2_keys_test.dart`.*
- [x] **Pinned:** drag to reorder, by a handle at the start of each pinned row; the order is saved with each consultation as a fractional order key (`setPinOrder` writes only the moved pin's key, between its new neighbours', so reorders on two devices merge), so it follows the user to the next session and every device. Active and Archived are listed by the last turn, newest first, and cannot be reordered (D77). *Tests: `test/consultation_order_test.dart`, and the Pinned order test in `test/drive_store_test.dart`.*
- [x] **No new consultation from Archived:** the header's **New conversation** button, Panel 3's **New consultation** button and `Ctrl+N` are available in Active and Pinned only. One started from Pinned is pinned at the end of Pinned and stays there across sessions and devices; one started from Active, or from another view, opens in Active. *Tests: `test/consultation_selection_test.dart`, `test/consultation_order_test.dart`.*
- [x] **A consultation's dataset** *(D79)*: **Dataset**, on the consultation's row in Panel 2 right of **Share** (moved from Panel 3's header by D100), opens the Dataset view on that consultation alone (search filled with its description). Dataset Panel 2 lists one dataset per consultation, searchable by a **Search:** drop-down's choice (Description, Tags, Description & Tags, Import Source, Prompts, All; D83, `DatasetSearchField`) above the search field, and a count line, *N of M Consultations* (`AppState.datasetTotal`); Panel 3 shows its tags first (add, delete, suggestions), then every turn in full, its Distillation headed with its model and Distillation Configuration version, with **Delete turn** and, on its Preference Pairs, **Approve all** (`AppState.approveAllPairs`); rebuilt pairs keep their review when their content is unchanged (`keepReviews`, and the content key in `pair.reviewed`; D87); the header's **Delete**, right of **Open consultation**, deletes the consultation with its data after a warning that it also leaves the Consultations view (`AppState.deleteDataset`). Consultations deleted from the lists with their data kept stay in the Dataset view, marked, read through the store's `removed` tab (`AppState.keptConsultations`, D82). Panel 2's header **Export JSONL** saves the listed consultations as one JSONL file (`AppState.datasetExportJsonl`, `lib/platform/save_file.dart`: a browser download, or the desktop's Downloads folder); Panel 3's **Export JSONL** saves its one consultation the same way (`turn.removed`, on every device). Tags are synced per tag (`consultation.tagged`). *Tests: `test/consultation_dataset_test.dart`, the tags test in `test/drive_store_test.dart`.*
- [x] **Delete a turn from Consultation Panel 3** *(D97)*: **Delete**, first in Panel 3's header, deletes the selected turn after the same confirmation as the Dataset view's **Delete turn** (`lib/ui/delete_turn.dart`, `AppState.deleteTurn`). The turn leaves the consultation, the Dataset and its Preference Pairs. Its data is erased, as a consultation deleted with its data is (D73): every record about it, except the content-free `turn.removed`, is erased from each device's local copy (`_eraseDeleted`), and the Drive files that held them are deleted for good at the next sync (`LocalStore.filesOf`, the `eraseFiles` note, `_eraseFiles`). Stop's withdrawn turns are erased the same way. *Tests: `test/consultation_dataset_test.dart` (the button, Cancel, the turn and its data gone), `test/drive_store_test.dart` (erased on three devices and from Drive).*
- [x] **Share on the consultation's row** *(D99)*: **Share** moved from Panel 3's header to each consultation's row in Panel 2, right of **Pin** / **Unpin** (once it has a turn), since it shares the whole consultation, not the selected turn. *Tests: `test/consultation_sharing_test.dart`.*
- [x] **Share** *(EP-016, D66, D80, D99, D111, D113, D114; open details Q46)*: **Share** on a consultation's row opens the **Share a consultation** dialog (`ShareConsultationDialog` in `app/lib/ui/consultation_sharing.dart`), built first as a UX preview and then made to work. It has:
  - **Turns:** every turn (number, first line of its prompt, what it holds) with a checkbox, under **All turns**. The counts below and the file size follow the chosen turns, and **Share** is disabled with none.
  - **Include:** prompts (always included), model responses, Distillations, your Refinements with the Contribution Record, earlier Refinement versions, and tags.
  - **Model names:** **Blind Mode labels** by default, or **Show names**. Blind, the file never holds a real model's identity (D114): each response's model id and provenance name become a synthesized `Blind contribution - A` (its Blind Mode label), its provider, provider model id, quantization and error detail are dropped (category and governance stay, since governance decides training), Contributions follow their response, and the Distillation's model becomes `Blind Distillation Model`. The recipient's copy opens in Blind Mode, and their Show names shows the synthesized names.
  - **Download** puts the file in Downloads (a browser download, or the desktop's Downloads folder), for the user to send any way they like; a snack says where it went and which turns it holds, and a file that cannot be saved keeps the dialog open. Email and text message were tried and dropped (D113).
  - A note on where the file goes and who to share it with, the file name (`alembra-consultation_<title>.json`) and its estimated size. The dialog is tall, so most choices show without scrolling.
  - **The file** (`app/lib/data/consultation_share.dart`): `format` `alembra.consultation`, `formatVersion` 1, `exportedBy`, `sharedBy` (the account's name and email), `sharedAt`, `turnNumbers` (each shared turn's number in the sharer's consultation), `included` (the choices), `fingerprint`, and `consultation` in the capture format with only what was chosen and without the sharer's list state (pin order, archive, removal).
  - **Fingerprints read the same on the web and the desktop** (`canonicalJson` in `app/lib/domain/fingerprint.dart`): a whole-number decimal is written as an int before hashing, since the web writes `1.0` as `1`. This also fixes Distillation Configuration imports, where a file with, say, Top P 1.0 exported on one platform was refused as edited on the other.
  - *Tests: `app/test/consultation_sharing_test.dart`.*
- [x] **Who shared a configuration** *(D108)*: Export records `sharedBy` (the account's name and email) and `sharedAt` in the file, outside the fingerprint; the Distillation Import dialog shows the file's name and *Shared by Pat Lee (pat@example.com) · 30Dec2026*, as the consultation Import does. Files exported before have neither. *Tests: `app/test/distillation_model_test.dart`.*
- [x] **Import** *(EP-016, D80, D114, D115; open details Q46)*: **Import** in Panel 2's header picks an `alembra-consultation_….json` file (up to 64 MB), reads and checks it (`readConsultationShare` in `app/lib/data/consultation_share.dart`), and opens the **Import a consultation** dialog (`ImportConsultationDialog` in `app/lib/ui/consultation_sharing.dart`) on what it really holds. Built first as a UX preview, then made to work. The dialog has:
  - **What the file holds:** its title and file name, who shared it (name and email) and when, its turns (and, for a partial share, which of the sharer's turns, such as *their turns 1 and 3*), and its responses and models.
  - **Import as:** the consultation's name, prefilled from the file, with the helper text *The name of your imported consultation.*; **Import** is disabled while it is empty.
  - **Roster model names:** **Keep names** or **Make blind** (synthesized names, D114), only when the file names its models; a file shared blind says so, lists its synthesized names, and notes the real names are not in it.
  - **Include**, all checked by default: model responses, Distillations, Refinements (with the Contribution Record), and tags; prompts are always included, and what the file does not hold is disabled.
  - A file that cannot be imported shows a modal dialog with the large Alembra Red warning: damaged, not a shared consultation, from a newer format, changed after it was shared (fingerprint), or too large.
  - **Import** adds it as the user's own consultation (`AppState.importConsultation`, `importedConsultation`): named as given, with only what was chosen, its models blind when chosen, marked `importedFrom` the sharer (name, email, when shared), with new ids so it never collides with one already here, opened in Active and selected. It is stored with its turns (the `consultation.created` record now carries `importedFrom`), so it syncs to every device, and its Preference Pairs are built, so it trains the user's models (D80). A turn whose Distillation was left out offers **Distill now** with the user's own model. A model the user does not have shows by its name from the file.
  - **Consultation names are unique** *(D116)*, ignoring case and the spaces at either end (`AppState.consultationNameTaken`, `uniqueConsultationName`); every named consultation counts, archived ones and those deleted from the lists with their data kept too; a consultation not yet named never conflicts. **Import as** is prefilled with the file's name or, when taken, `name-2`, `name-3`…, with a second helper line saying the original name already exists, that names are unique, and which name is suggested; and a taken name turns the field red and disables **Import**. Renaming in Panel 3's header refuses a taken name: the field says *A consultation is already named …*, Enter keeps it open, and leaving it keeps the old name. The name a first prompt gives takes the next free suffix too. Names that were already alike are left as they are.
  - Still to come: importing a consultation that came back (adding its new turns to the one already here, Q46) instead of a copy.
  - *Tests: `app/test/consultation_sharing_test.dart`, the import test in `app/test/drive_store_test.dart`.*
- [x] **Dataset on the consultation's row** *(D100)*: **Dataset** moved from Panel 3's header to each consultation's row in Panel 2, right of **Share** (once it has a turn), since it opens the whole consultation's dataset. *Tests: `test/consultation_dataset_test.dart`.*
- [x] **Preference Pairs explained in the Dataset view** *(D101)*: each pair reads *Your Refinement preferred over <model>'s response* (or *The Distillation preferred over …*), expands into a side-by-side comparison of the preferred answer and the rejected response, and a **?** right of **Approve all** opens *How Preference Pairs work* (`PreferencePairsHelpDialog`, with the Training view's `HelpButton` and `HelpTopicsDialog`). *Tests: `test/consultation_dataset_test.dart`.*
- [x] **Markdown** *(D103)*: Roster models are always sent `markdownInstruction` after their own system prompt (`rosterSystemPrompt`), and the Distillation's system message always ends with `DistillationContent.formatRule` before the injection guard. The Model and Distillation tabs render Markdown (`MarkdownView`, on `flutter_markdown_plus`): links open outside Alembra (`openMarkdownLink`, only http(s) and mailto), and images are never fetched. The Refinement tab is a Markdown editor: a formatting toolbar (`markdown_editing.dart`, each edit one undoable replacement), Write / Split / Preview, and a link dialog (`normalizeLink`). *Tests: `test/markdown_test.dart`, `test/workbench_test.dart`, `test/http_gateway_client_test.dart`.*
- [x] **Select any part of an answer** *(D103)*: rendered Markdown (responses, Distillations, the Refinement's preview) is one selection area, so a selection runs across paragraphs, list items, headings and table cells and copies as one piece; before, each block was its own selectable text and a selection stopped at its end. Links still open on a click.
- [x] **Unsaved Refinement text survives leaving the tab**: the Refinement's unsaved text is kept for each turn while the app runs, so moving to a response or the Distillation to copy from it and coming back keeps what was typed (incremental editing and copy and paste between them). Save or Discard clears it. Arriving at the Refinement tab, by mouse or shortcut, puts the focus in the Write editor at the cursor's last place in that turn (the end, the first time); Preview leaves the focus alone. **Undo survives too:** Alembra keeps each turn's Refinement undo history itself (`EditHistory`, in AppState), on the web and the desktop alike, so `Ctrl+Z`, `Ctrl+Shift+Z` and `Ctrl+Y` reach edits made before leaving the tab; a burst of typing is one step, and a toolbar edit or copied-in answer is a step of its own. (The text field's own history is lost when it is rebuilt, and on the web whenever it loses the focus.)
- [x] **The obvious next action has the focus** (UX_Layout, *Discoverable, Frictionless, Self-Documenting*): *Continue as …* on the web's continue screen (with mouse-over text) and *Sign in with Google* start focused, so Enter does them.
- [x] **Unsaved changes on closing** *(D118)*: closing the app lists what is not saved in a modal, by area (Model Library, Consultations, Distillation Configuration, Datasets, Training Pipelines; only areas with changes), each a link that keeps the app open and goes to it: a Refinement not saved, a prompt not sent (now kept across views), Distillation Configuration changes not saved, a model name that could not be used (now kept). A ? opens help on what is saved and what is not. Desktop: the window's close and `Ctrl+Q` ask, with **Keep working** (focused) and **Discard All & Exit**, which discards every change (the Distillation draft on this device too), then exits. Web: the browser's leave-site prompt asks; once the user is clearly staying (their next click or key, or 2.5 s with the page not being left) the list shows, with **Keep working** and **Discard All** (a page cannot close its own tab; it then closes without asking).
- [x] **`Ctrl+Q` in a browser signs out** *(D119)*: a page cannot close its own tab, so Quit ends the session, signing out to the Google sign-in page, to sign in again later or with another account. Unsaved changes are listed first, with **Keep working** and **Discard All & Sign Out**. Quit is no longer marked desktop only in the Keyboard Shortcuts list or the command palette.
- [x] **Work accounts: a blocked sign-in is never silent** *(D120)*: a closed Google window, **Cancel** or a timeout shows *Did Google say access is blocked?* with a **?** help dialog (what to ask the Workspace administrator, the OAuth client ID to copy, other reasons); `admin_policy_enforced`, `access_denied`, `org_internal`, blocked pop-ups and client misconfiguration are said plainly; Drive `domainPolicy` and Firestore 403 mention the administrator. Both Drive and Firestore permissions are required to sign in.
- [x] **The Refinement editor styles its Markdown as it is typed** *(D107)*: `MarkdownEditingController` (`markdown_highlight.dart`) shows headings larger and bold, bold and italic text, code in a monospace font, list markers, quotes and links in color, and the marks dimmed but kept; only the style changes, never the text, so the cursor, selection and undo are unchanged (plain while an input method composes). **Split** is the default mode, kept for the session in `AppState.refinementEditorMode`; Write and Preview are a click away, and a toolbar button in Preview switches to Split. *Tests: `test/markdown_highlight_test.dart`, `test/workbench_test.dart`.*
- [ ] **Search by tags in Consultation Panel 2** (D79), with the search below.
- [ ] **Pin** and **Archive** in a context menu, the command palette and keys (proposed `Delete` to archive), with **Undo** in a toast.
- [ ] **An archived consultation** opens read-only in Panel 3, with **Restore to continue** in place of the composer.
- [ ] **Search** in Panel 2, and grouping Active by date (Today, Yesterday, This week, Older).
- [ ] **Which tab is shown** and the expanded rows are kept in local preferences.

### C11. Continuing a consultation *(K7)*

- [ ] **Reopening:** a consultation reopened from any tab shows its last turn, ready for a follow-up prompt.
- [ ] **Follow-up prompts** go to the current Active Roster:
  - every model, including one new to the consultation, gets the same thread: each turn's prompt, then its Refinement or, without one, its Distillation (D51). *The rule is built (`chatHistoryFor` and `carriedForward` in `app/lib/domain/consultation.dart`, tested in `test/consultation_rules_test.dart`).*
- [ ] **Above the composer,** a line says what history is sent. For example: "Carries forward your Refinement of turn 2 and the Distillation of turn 1".
- [ ] **Earlier turns stay editable:** their Refinements can be revised at any time. Revising one changes the history only for turns sent after the change.

### C12. Search and history at scale

- [ ] **`Ctrl+Shift+F`** searches the device's full local copy, with an index built from it, including archived consultations when asked.
- [ ] **Performance:**
  - Panel 2 and search stay responsive with 10,000 turns, tested on a generated local copy;
  - a new device's first sync of that history from a `FakeDrive` shows progress and finishes in reasonable time.

### C13. Durability

- [ ] **Capture** of Distillations and Refinement versions is complete. Preference Pairs are rebuilt from the latest version, and sample responses are never paired.
- [ ] **Recovery:**
  - the app closed mid-turn;
  - the Local Model Gateway or Ollama stopped;
  - Drive storage full;
  - the access token expired on web;
  - a device offline for a week, then reconnected with changes on both sides;
  - a device whose clock is wrong;
  - a broken or deleted file in the `Alembra` folder;
  - a record from a newer Alembra.

### C14. Export, backup and restore *(K11)*

- [ ] **Export** the Consultation History and the Preference Pairs as versioned JSONL. The user can include or leave out archived consultations and sample responses; by default archived ones are included and sample responses are left out.
- [ ] **Drive is the lasting copy,** so there is no separate backup. **Download my data** saves the `Alembra` folder's records as JSONL.
- [ ] **Import** reads an export back into Drive as records. Their ids are kept, so importing the same file twice changes nothing.

### C14a. Discoverability *(UX_Layout, "Discoverable, Frictionless, Self-Documenting")*

From the discoverability review of 31Dec2026. The rest of the review's items (help dialogs per view, helper text, tooltips on labeled buttons, palette help, glossary, getting started) wait for the user's choice.

- [x] **Shared help widgets:** `HelpButton` and `HelpTopicsDialog` moved from the Training view to `widgets/common.dart`.
- [x] **`PanelHeader` takes `help:`,** a `HelpButton` always placed last in the header.
- [x] **Helper text in headers:** a subtitle on Consultations, Consultation (none selected), Model Library, Distillation Configuration, Training Pipelines, Memory Sources, Long-Term Memory, Share and Import; a subtitle's tooltip shows it whole.
- [x] **Test:** every `IconButton` under `lib/ui` has a tooltip; the header's ? is last and opens its dialog.
- [ ] **A ? in every Panel 2 and Panel 3 header,** as each view's help is written; then the test requires it.
- [x] **Helper text on fields and settings** (the review's second step):
  - Blind Mode default, in Settings and in the status bar dialog.
  - Model details: Temperature, Context window, System prompt.
  - Distillation Temperature and Top P: a tooltip on each label.
  - A Memory Source's switch: a tooltip saying whether it is included.
  - Google Cloud project ID in the Account view; the Desktop client secret in Initial Setup.
  - Add On Device model: the name in the Model Library, and an example search.
  - OpenRouter Model name: the provider's model ID.
  - Training repeat counts: a tooltip giving the range.
  - The Refinement link address; the Dataset view's tag field.
  - The Hugging Face token and the import name already had helper text; Share has no name field.
- [x] **Help dialogs for the core workflow** (the review's third step), in `ui/help/core_help.dart`; shortcuts in them are read from the keymap, so a rebound key reads right:
  - *How a consultation works:* the ? in the Consultation header, with or without a consultation selected.
  - *How the Distillation works:* the ? at the right of the Distillation tab's header row.
  - *How the Refinement works:* the ? at the right of the Refinement toolbar.
  - *How Blind Mode works:* beside the Blind Mode default in Settings, and in the status bar's Blind Mode dialog.
  - *How the Model Library works* and *How the Distillation Configuration works:* the ? in each view's header.
- [x] **Help in the command palette** (the review's fourth step): a `Help: <topic>` command for every help dialog, from `helpEntries()` in `ui/help/core_help.dart`.
  - **Help: Glossary:** Alembra's terms, from CoreLexicon.
  - **Help: Getting started:** the workflow in seven steps, offered each time Alembra opens until **Don't show this again** (`AppConfig.gettingStartedDismissed`, synced in Firestore), and on each visit to the public preview, which has no Don't show this again. Also the **Getting started** tab of About Alembra.
  - **Glossary button** in every help dialog, beside Close; the Glossary opens over the help.
- [x] **The rest of the help** (the review's fifth step), in `ui/help/more_help.dart`, each also a `Help:` command:
  - The composer; a model's BYOM Governance and Parameters.
  - The Account view's Firestore, Google Drive and Knowledge Clouds.
  - Settings: provider API keys and Offline Lock.
  - Long-Term Memory and Data Steward review, each saying it is planned.
  - Sharing (Share and Import), Add On Device model, Keyboard Shortcuts and the Dataset view.
- [x] **Tooltips on labeled buttons whose effect is not obvious:**
  - Dataset: Approve, Exclude, Approve all.
  - Model details: Load now, Unload now, Test connection, Fit the GPU.
  - Distillation Configuration: Reset section to default; Discard changes, with the number of sections.
  - Long-Term Memory: Re-index, Re-hydrate.
  - Training: the rollback. Data Steward: Approve for shared training, Reject.
  - Consultation: Distill now.
  - Account: Deploy to Google Cloud, Manage access in your Google Account.
  - A downloaded model: Add to the Model Roster and Add to the Active Roster.
  - About: the share buttons.

### C14b. RAG-only responses make no Preference Pairs *(D122)*

- [x] **The rule:** `pairable` in `domain/consultation.dart`; a response is the rejected side only when its recorded governance is training-eligible. Without recorded governance it is treated as RAG-only.
- [x] **Dataset view:** each RAG-only model is listed under the turn's Preference Pairs with a note, and a tooltip says why; the Preference Pairs ? explains it.
- [x] **Model Library:** the BYOM Governance helper text says what each setting means for training, and no longer speaks of winning responses.

### C14c. OpenRouter Models *(D123)*

- [x] **The rename:** Frontier Models are called **OpenRouter Models** in the app, the website and the docs. The stored value stays `frontierSaas`; the brand color stays Frontier Coral.
- [x] **No sample OpenRouter Models in the real app:** `ReviewSampleData.useRealData` removes them along with the sample On Device models, now and after a reset, and the Firestore sync removes them from the user's project. The public preview and the tests keep them (`sampleOpenRouterModelIds`). Tests: `review_sample_data_test.dart`.
- [x] **Empty-section help:** with no OpenRouter Models, the Model Library's section says what they are under *Add an OpenRouter Model* (`emptyCategoryHelp`). Tests: `category_management_test.dart`.
- [x] **Two tabs in Manage OpenRouter Models:** **Frontier Models** and **Open-weight Models**, each adding and listing its own (`RosterModel.openWeight`, stored as `openWeight`; missing reads as a frontier model). Tests: `category_management_test.dart`.
- [x] **Tabs everywhere alike:** horizontal tabs sit side by side at the left and `Alt+1` … `Alt+9` shows them (`HorizontalTabBar`, `TabShortcuts`): Manage OpenRouter Models, About Alembra, Add On Device model. Open-weight Models has no LiteLLM route and no Other. No 27.1 badge on management pages. Tests: `category_management_test.dart`, `about_test.dart`.
- [x] **Add a Frontier Model dialog:** **Add model** in Frontier Models opens a dialog for frictionless onboarding of one model (`add_frontier_model.dart`, `frontierPresets`): the chosen model fills in its display name and Model ID (`providerModelId`, now kept for OpenRouter Models too), links to the provider's key page and to Settings (which now has Meta and Mistral keys too), refuses a model already in the Library, and has the toggle **Use its responses as training data** (`TrainingDataToggle`, off by default, Q5). The same toggle replaces the Training-eligible / RAG-only buttons under BYOM Governance in every model's details. Tests: `category_management_test.dart`, `governance_license_test.dart`.
- [x] **Model IDs from OpenRouter:** the dialog lists the chosen provider's models from OpenRouter's public catalog (`GET https://openrouter.ai/api/v1/models`: no key and no user data; any origin allowed, so web and desktop fetch it alike), newest first, and picks the newest (`HttpOpenRouterCatalog`, fetched once per session and again after a failure; `MockOpenRouterCatalog` in tests and the public preview). Tests: `openrouter_catalog_test.dart`, `category_management_test.dart`.
- [x] **Find an Open-weight Model:** a search of OpenRouter's catalog in the Open-weight Models tab (`open_weight_search.dart`): use case and order asked of OpenRouter (`openRouterCategories`, `openRouterSorts`; the catalog is asked for every modality and cached per query); text, maker, context, price, output, endpoint, input modalities, supported parameters and tiers filtered in the app (`OpenRouterFilter`). Checked against the live API on 2027-01-01: a use case returns 20 models and combines with an order; an unknown value is refused with the valid list; benchmark orders put router aliases (`~…-latest`) first, which are never listed; `coding-high-to-low` came back alphabetical, so OpenRouter had no coding scores then. Tests: `open_weight_search_test.dart`, `openrouter_catalog_test.dart`.
- [ ] **Upstream hosts:** approved or excluded hosts are per endpoint (`/api/v1/models/<id>/endpoints`), not in the catalog; filter by them once OpenRouter Models are reached through OpenRouter.
- [x] **Reaching them, per model (D124):** a frontier model is called directly with the user's key for its provider (Anthropic, OpenAI, Google, Mistral) when it is set and the account lists the model, so the user's credits and promotions pay; everything else goes through OpenRouter with one key. The Local Model Gateway keeps the keys (`hosted.py`: `ProviderKeys`, checked with the provider, kept in the secret store, never returned), matches an OpenRouter ID to the provider's own (`match_native`: `anthropic/claude-opus-5.6` is `claude-opus-5-6`; a dated ID such as `claude-sonnet-4-20250514` counts), and streams every provider through its OpenAI-compatible chat endpoint (`GET /api/v1/device/providers`, `PUT …/providers/{id}/key`, `GET …/hosted/route`, `POST …/hosted/chat`; Local Model Gateway API 3). The client routes hosted models there (`HttpGatewayClient.servesHosted`), checks their health by their route, and shows it: Settings' **Hosted model keys** (`ProviderKeysEditor`), the dialog's **How it's reached**, and **Reached** in a model's details. The Other chip is now another maker on OpenRouter; LiteLLM is no longer named. Tests: `gateway/tests/test_hosted.py`, `hosted_routes_test.dart`.
- [x] **Connect OpenRouter with OAuth (PKCE)** instead of pasting a key, on web and desktop (D124): Settings' OpenRouter row has **Connect OpenRouter**; the Local Model Gateway makes the verifier and `state`, OpenRouter sends the browser back to it on `localhost` (any port is accepted), and it exchanges the code for a key labeled *Alembra* and keeps it like a pasted one, so the key never reaches the client (`openrouter_connect.py`, `POST`/`GET …/providers/openrouter/connect`, `GET …/providers/openrouter/callback`). The row asks how it is going every 2 seconds, with **Open OpenRouter again** (in case the browser blocked the tab) and **Cancel**; a connection waits 10 minutes, as long as OpenRouter's code lasts. Pasting a key still works, such as for a Local Model Gateway on another computer. Tests: `gateway/tests/test_hosted.py`, `hosted_routes_test.dart`.
- [ ] **Vertex AI, Amazon Bedrock and Azure** as direct routes, where many promotional credits are held. Deferred: roadmap epic EP-017 (Release 27.2), not before April 2027.

### C15. Real-device verification

- [ ] **On Linux desktop and in Chrome, signed in to the same test Google account** (never the user's own Drive), with the user's real Ollama models (read-only use) and a temporary Local Model Gateway data directory:
  - several consultations with a mixed roster, continued on another day;
  - a Distillation from an On Device model;
  - pin, close, archive, restore and delete;
  - export;
  - a restart in the middle of a stream;
  - the same consultation continued on both devices, one of them offline for a while, with Refinements saved on both.
- [ ] **Record the results** in a `Consultation_Verification.md`.
- [ ] **Smoke test** the Windows and macOS builds in CI.
- [ ] **Update** the docs and the roadmap.

---

## Sequencing

1. **C0 first.** Removing Winner touches the domain, state, views, tests and docs that every later step changes.
2. **C1, then C2 to C4: the contract, then real data.** After C4, every consultation is a real one: real On Device answers, captured in the user's Google Drive and kept in step across devices.
3. **C5 to C11 on real data.**
   * C6 (Model tabs and Markdown) comes before C7 and C9, which render inside it.
   * C8 comes before C9, which inserts into the editor.
   * C10 depends only on C4, so it can be done at any point after it, as a small step between larger ones.
4. **C12 to C15** harden what is built, and verify it on real machines.

**Possible later additions,** not in this draft:
* **Reason tags** on a Refinement (P2).
* **Forking a turn** into a new consultation, to try a different direction without changing the original.

---

## Deferred

* **Training** in any form: [ModelTraining_TaskList.md](ModelTraining_TaskList.md).
* **Long-Term Memory** (27.3): its glyph is left out of Panel 1, and so has no shortcut, until its implementation begins.
* **Analytics**, including the per-consultation cost meter (Q12): [ModelAnalytics_TaskList.md](ModelAnalytics_TaskList.md).
* **Personal and Shared Knowledge Clouds:** deploying them, and training them from the records in Drive (Q31, Q33, Q35, Q42).
* **Configuration in Drive:** moving the Model Library and settings from the Firestore mock to Drive `config.set` records ([GoogleDrive.md](../../docs/GoogleDrive.md)), after C4.
* **Real OpenRouter Model answers:** the cloud Gateway and provider keys (Q25 to Q30).
* **Blind Mode** (Q7). The Distillation already uses blind labels, so Blind Mode can be added without changing captured data. *Done ahead: Blind Mode belongs to each consultation (D53), kept in Drive with it (`consultation.set` `blindMode`) and starting from **On for every new consultation**; the switches read **Blind Mode for this consultation** and **On for every new consultation**. It is off by default: **On for every new consultation** starts off (D53). Still open: shuffled order.*
* **Stricter Refinement criteria** (Q37), and reviewing captured data in the Dataset view beyond what C0 changes (EP-005, see [ModelTraining_TaskList.md](ModelTraining_TaskList.md)).

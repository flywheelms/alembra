# On Device Knowledge Cloud Models — Implementation Task List

*Draft 3, 2026-12-21; Track A (A0–A13) and Track B (B0–B8) done, verified on Linux and in Chrome; macOS and Windows built and smoke tested in CI, not yet tried on real machines or signed. Epic: **EP-002** (Release 27.1).*

**Scope:** the full lifecycle of `LLM_type: onDevice` models: check the device, find a model, install it, configure it, test it, use it in a Roster Consultation, and remove it. Hugging Face Hub is the catalog and Ollama on the user's machine runs the models ([HuggingFace_Integration.md](../../docs/HuggingFace_Integration.md)). The client never calls Ollama or Hugging Face directly (A2), honors **Offline Lock**, and shows status as monochrome shapes ([BrandGuidelines.md §8](../../docs/BrandGuidelines.md#8-in-the-app)).

**Out of scope:** collecting training data, collecting analytics, and training a model, including training preflight and versioning trained models (see [Deferred](#deferred)).

---

## How to use this list

* **One step is one branch and one PR.** Each step leaves the app working, adds tests, passes `dart format`, `flutter analyze` and `flutter test`, and updates the docs it changes in the same PR.
* **Two tracks, in order.**
  * **Track A** builds the whole user experience in the Flutter client against sample data first, as every feature is built. Each Track A step deploys to alembra.org/app.
  * **Track B** then builds the real Local Model Gateway and swaps the mocks for it, behind the same interface.
* **Step A1 defines the contract.** The `OnDeviceService` interface written in A1 is the API the Local Model Gateway implements in Track B, so the mock and the real service stay interchangeable.
* **Web and desktop, fully.** Every step works the same in the web app (Chrome) and the desktop app (Linux first). Where the platforms differ, the step says how each one works; neither gets a reduced version.
* **Decisions** below were settled before implementation started. A step that depends on one names it.

## What already exists

| Area | Today | File |
| :--- | :--- | :--- |
| Management page | **Manage On Device Knowledge Cloud** page in Panel 3. It pulls by Ollama tag, with three suggested tags, a progress bar and a GPU memory total. | `app/lib/ui/views/category_manager.dart` (`_PullOnDeviceModel`) |
| Pull | `GatewayClient.pullLocalModel(name)` emits progress from 0 to 1 (mock). `AppState.pullModel` adds the model when the pull finishes, with a fixed `Q4_K_M` quantization and 8 GB of VRAM. | `app/lib/data/repositories.dart`, `app/lib/state/app_state.dart` |
| Inventory progress | A pull-progress tile in the On Device section of Panel 2. | `app/lib/ui/views/roster_view.dart` (`_PullProgressTile`) |
| Model fields | `name`, `provider`, `LLM_type`, `governance`, `temperature`, `contextWindow`, `systemPrompt`, `quantization`, `vramGb`, `inRosterBar`, `active`, `trainingMode`, `trainingSchedule`, `trainingTags`, `lastTrainingRun` | `app/lib/domain/models.dart`, [FirestoreSchema.md](../../docs/FirestoreSchema.md) |
| Health | Solid circle (online), solid triangle (unreachable), empty circle (offline); **Test connection**; offline models cannot be checked into the Model Roster. | `app/lib/ui/connection_health.dart` |
| Offline Lock | Blocks every category but On Device Knowledge Cloud (`blockedByOfflineLock`); blocked chips show a lock. | `app/lib/state/app_state.dart` |
| Chips | Local Emerald fill with Ink text when selected; emerald outline and icon with `#F8FAFC` text when not; computer icon. **Already done**, so draft 1's §6 styling task is dropped. | `app/lib/ui/brand.dart` (`LlmTypeBrand`) |
| Status bar | **GPU 18.6 GB** item; its dialog lists each model's GPU memory and links to the management page. | `app/lib/ui/status_bar.dart`, `status_item_dialog.dart` |
| Detail pane | Temperature, context window, system prompt, Training Mode, BYOM Governance, Model Roster switch, **Test connection**, **Remove from Model Inventory**. | `app/lib/ui/views/roster_view.dart` (`_ModelSettings`) |

---

## Decisions

Settled 2026-12-20 and recorded in the decision log.

| # | Question | Decision | Used in |
| :--- | :--- | :--- | :--- |
| **G1** (D41) | **How the client reaches Ollama and the device (Q32).** The Gateway runs in the Knowledge Cloud, so it can neither reach Ollama on `localhost` nor read the GPU, the disk or the Ollama binary. | **A Local Model Gateway:** the same FastAPI codebase, run on the user's machine in *device mode*, serving the `onDevice` API below. It works with no network under Offline Lock and keeps the Hugging Face token. The client has a second URL setting, **Local Model Gateway** (default `http://127.0.0.1:4001`). **Desktop** bundles it and starts it with the app. **Web** reaches it from alembra.org: the Local Model Gateway allows that origin (CORS), and Chrome asks the user once for permission to reach a local address (Local Network Access). The web app cannot start a local program, so web users install the Local Model Gateway once, guided by the Doctor (A2, B7). This also answers part of Q25 for 27.1. | A1, A2, Track B |
| **G2** (D42) | **Per-device inventory.** Firestore configuration follows the user to every machine, but installed weights live on one machine. A model installed on the desktop would appear in the laptop's Model Inventory. | Store a `deviceId` and `deviceName` on each `onDevice` entry. On another device the model shows as **Not on this device** (offline, with an empty circle) and offers **Install here**. On both web and desktop, "this device" is the machine whose Local Model Gateway the app is connected to. | A1, A3 |
| **G3** (D43) | **Draft 1's third state, `enabled`.** The lexicon has two levels (Model Roster, Active Roster), and an offline model is already unselectable. | **No `enabled` field.** Loaded or not loaded is runtime state from Ollama (step A10), and *in the inventory or not* is membership. A third switch would mean the same as **Unload** plus unchecking the Roster box. | A1 |
| **G4** (D40) | **Status shapes.** A triangle conventionally means *warning*. Today it marks an unreachable model, which is really an error, and the Doctor needs warning and error as separate states. | One meaning per shape everywhere: **solid circle** = OK, **solid triangle** = warning (usable, with a caveat), **solid square** = error (cannot be used), **empty circle** = not running, or skipped (with the reason). So **an unreachable model and a failed response change from the triangle to the square** (step A0), and the Doctor uses pass ● · warn ▲ · fail ■ · skipped ○. All shapes are in the text color. Record as D40. | A0, A2, A4 |
| **G5** | **VRAM fit badges: monochrome or colored?** | **Monochrome**, by the rule that status never uses a status color, with G4's shapes and text: **Fits GPU** ●, **Tight fit** ▲, **Too large** ■. | A4 |
| **G6** (D45) | **Where the Hugging Face token lives.** Draft 1 says the OS keychain, but the web app has no keychain, and secrets stay in the Gateway (D7). | In the **Local Model Gateway's secret store**, never in Firestore or the client, the same on web and desktop. The client sends it once and sees only *Token set · validated 2m ago*. | A2, B5 |
| **G7** (D44) | **Training targets.** Draft 1's single `isTrainingTarget` conflicts with D35 (one Consultation trains several Knowledge Clouds) and D36 (several models train at once). | **Reuse Training Mode** (D36), which On Device models already have. The base-model link, training preflight and versioning wait for Q42. | Deferred |

---

## Field mapping

Draft 1's schema mapped onto the existing Firestore fields ([FirestoreSchema.md](../../docs/FirestoreSchema.md)). Existing names stay, so old documents keep reading.

| Draft 1 | Existing or new | Notes |
| :--- | :--- | :--- |
| `id`, `llmType`, `displayName`, `quant` | document id, `LLM_type`, `name`, `quantization` | Existing. |
| `inRoster`, `inActiveRoster` | `inRosterBar`, `active` | Existing. |
| `governanceMode` | `governance` | Existing (`trainingEligible`, `ragOnly`). |
| `temperature`, `contextWindow`, `systemPrompt` | same | Existing. Sent to Ollama per request (`options.temperature`, `options.num_ctx`, `system`), so no model is re-created when they change. |
| `isTrainingTarget` | `trainingMode` | Existing (G7). |
| `enabled` | none | Dropped (G3). |
| `trainingBaseRepoId` | none | Deferred (G7). |
| `source` | **new** `source` | `ollamaLibrary`, `huggingFace` or `imported`; `trained` comes with Q42. |
| `providerModelId` | **new** `providerModelId` | Exact Ollama name, such as `hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M` or `gemma3:12b`. |
| `fileSizeBytes` | **new** `fileSizeBytes` | Size on disk, from Ollama `/api/tags`. |
| `licenseSpdx` | **new** `license` | SPDX id when there is one. Hugging Face often reports `other`, `gemma` or `llama3.1`, so store the raw value and a display name. |
| none | **new** `keepAlive` | Ollama `keep_alive`: `5m` (Ollama's default), `30m`, `-1` (keep loaded) or `0` (unload after each answer). |
| none | **new** `deviceId`, `deviceName` | G2. |
| `chatTemplateVerified` | runtime | The smoke test result (A9) is runtime state, like health, and is not stored. |
| none | `vramGb` | Existing. Becomes the *estimated* runtime need (A4 heuristic) instead of a fixed 8 GB. |

---

## Track A — Client UX against sample data

### A0. One meaning per status shape
- [x] Add a solid square beside `SolidTriangle` (Material's `Icons.square`, noted in `common.dart`).
- [x] Unreachable becomes the square everywhere: the Model Inventory glyph, the chip mark after the model name, the status bar's unreachable item, and the detail pane. A failed response's Model tab mark (`response-error`) becomes the square too.
- [x] The triangle is kept for warnings, starting with the Doctor (A2) and **Tight fit** (A4).
- [x] Tests: the existing health and response-status tests check the new shape.
- [x] Docs: BrandGuidelines.md §8 (the shape table), UX_Layout.md, OutstandingQuestions.md (D40).

### A1. Contract, domain and schema
- [x] Add the new fields to `RosterModel`, `firestore_schema.dart` and the mock Firestore; old documents read with defaults (`source: imported`, `keepAlive: 5m`, `deviceId` of the current device).
- [x] **An old entry gets its device:** an On Device model with no `deviceId` is claimed by the first device whose Ollama has it, which records its id and name and saves the entry, so it no longer counts as every device's own; a device without it leaves it unrecorded, and another device with the same model adds its own entry, as **Install here** does. *Tests: `a model with no device recorded` in `test/ollama_sync_test.dart`.*
- [x] Define `OnDeviceService` in `repositories.dart`, the contract Track B implements. Methods, with the Gateway route each maps to:

  | Method | Route |
  | :--- | :--- |
  | `status()`: the Local Model Gateway's version, interface level (`api`) and this machine's id and name (G2) | `GET /api/v1/device` |
  | `listInstalled()`: models in Ollama, including ones Alembra did not install | `GET /api/v1/device/models` |
  | `hardwareProfile()` | `GET /api/v1/device/hardware` |
  | `runDoctor()` / `recheck(checkId)` | `GET /api/v1/device/doctor`, `POST /api/v1/device/doctor/{checkId}` |
  | `recommended()` | `GET /api/v1/hf/recommended` |
  | `search(query)` | `GET /api/v1/hf/search?q=&limit=` |
  | `files(repo)`: quantizations with sizes and split flags | `GET /api/v1/hf/models/{owner}/{repo}/files` |
  | `pull(providerModelId)`: a stream of `PullProgress` (bytes done, total, phase); cancelling the subscription cancels the pull | `POST /api/v1/device/models/pull` (SSE) |
  | `remove(providerModelId)` | `DELETE /api/v1/device/models/{name}` |
  | `validate(providerModelId)` | `POST /api/v1/device/models/{name}/validate` |
  | `loaded()`, `load(name)`, `unload(name)` | `GET /api/v1/device/ps`, `POST …/load`, `POST …/unload` |
  | `setOfflineLock(on)`: the Local Model Gateway refuses Hugging Face requests while it is on | `PUT /api/v1/device/offline-lock` |

- [x] Move `pullLocalModel` from `GatewayClient` into `OnDeviceService`. Write `MockOnDeviceService` with realistic sample data: an RTX 4090 with 24 GB, the three sample On Device models installed, and a fourth (`phi4:14b`) installed outside Alembra.
- [x] Inventory edits (name, settings, removal from the inventory) stay in `RosterRepository`, since they are configuration in Firestore. Only weights and runtime go through `OnDeviceService`.
- [x] Tests: schema round trip with the new fields, old documents, mock contract.
- [x] Add the **Local Model Gateway** URL to `AppConfig`, Settings and `users/{uid}/settings/app` (G1). An empty URL means no Local Model Gateway; in the sample-data build the mock answers at the default URL.
- [x] Docs: FirestoreSchema.md; contract table in HuggingFace_Integration.md; TechnologyStack.md and CoreLexicon.md (**Local Model Gateway**); record G1 (resolving Q32), G2, G3 and G7 as decisions in OutstandingQuestions.md.

### A2. Local Device Doctor
- [x] A **Local Device Doctor** page in Panel 3, opened from the On Device management page, from the empty On Device section in Panel 2, from the GPU memory status dialog, and from a command palette entry (`Model Inventory: Run Local Device Doctor`).
- [x] One row per check, with its shape (G4), label, measured value and a fix:
  - [x] **Local Model Gateway** (checked by the client itself, first, because every other check runs through it): URL set, reachable, version. When it is not reachable:
    - desktop: **Start Local Model Gateway** (the app starts its bundled copy) and **Re-check**;
    - web: install instructions per OS with a download link (B7), **Re-check**, and, when Chrome's local-network permission was refused, how to allow it for alembra.org.
    - Every other row shows *Skipped: the Local Model Gateway is not reachable* until it is.
  - [x] **OS and CPU:** OS, architecture, core count, AVX2 or ARM NEON.
  - [x] **GPU and memory:** vendor and model, driver and CUDA, ROCm or Metal runtime, total and free VRAM (or Apple unified memory), system RAM as the fallback.
  - [x] **Disk:** free space where Ollama stores models (`OLLAMA_MODELS` or the OS default).
  - [x] **Ollama:** installed, version (new enough for `hf.co/…` pulls), running and reachable, bound to `127.0.0.1` (warn if it is exposed to the network), and whether a newer release is available (not looked for under Offline Lock).
  - [x] **Hugging Face:** Hub reachable (skipped under Offline Lock); optional token valid for gated models (G6); optional Ollama SSH key for private repos (`~/.ollama/id_ed25519.pub`).
- [x] Fixes, never silent shell execution:
  - [x] **Start Ollama** and **Re-check** (the Gateway starts `ollama serve` as the user; a system service that needs `sudo` gets a copyable command instead).
  - [x] Copyable install or update commands per OS, with a link to the official docs.
  - [x] **Update to Ollama {version}** when a newer release is available, whatever the check's status, with its release notes. After the user confirms, the Local Model Gateway stops Ollama, downloads and installs the release, and starts it again, showing each step (`updateOllama`). The system's own password prompt covers the install, so nothing runs silently. It waits while model downloads run. If it does not finish, Ollama is back on its old version and running, and the row offers **Try again** and the manual way.
  - [x] A disk note when the model folder's partition is nearly full, explaining `OLLAMA_MODELS`.
  - [x] **Set token** with **Validate**, showing only whether a token is set and validated (G6).
  - [x] **Create a token**: a guide to sign in to Hugging Face in the browser, create a Read token named *Alembra* and copy it, ending in **Set token**.
  - [x] **Copy public key** with a link to `https://huggingface.co/settings/keys`.
- [x] Mock: a switch in the mock service makes each check pass, warn or fail, so every state can be reviewed and tested, including the web and desktop versions of the Local Model Gateway row.
- [x] Tests: each shape, each fix's action on web and on desktop, Offline Lock skipping the Hub check, re-check updating one row.
- [x] Contract additions: `startOllama`, `setHfToken` and `ollamaPublicKey` on `OnDeviceService`; `LocalModelGatewayLauncher` for the desktop app's bundled copy; `LocalModelGatewayUnreachableException` (with `localNetworkDenied` for the browser's refusal); `DoctorSimulator` for the review build's **Simulate** dialog.
- [x] Docs: UX_Layout.md (the page and its entry points), CoreLexicon.md (**Local Device Doctor**), BrandGuidelines.md §8 (the shapes' Doctor examples), HuggingFace_Integration.md (new routes), OutstandingQuestions.md (D45, the token, G6).

### A3. Readiness gating
- [x] When a critical check fails (Local Model Gateway unreachable, or Ollama missing or stopped), the management page disables **Add model** and shows one line linking to the failing Doctor row. When Ollama is stopped, the line also offers **Start Ollama**, here and in the Model Inventory.
- [x] The Model Inventory's On Device section shows the same line when its models are offline because Ollama is down.
- [x] Models from another device show **Not on this device** with **Install here** (G2).
- [x] Tests for each state.
- [x] Also: the readiness check runs at startup and whenever the management page opens or the Doctor runs; the blocker line opens the Doctor at the failing check and highlights it; GPU totals count only this device; a sample model on the user's laptop shows the *Not on this device* state. Open: whether models that went offline with their device return to the Model Roster (Q45).

### A4. Add On Device Knowledge Cloud model: browsing
- [x] Replace the tag field with an **Add model** button that opens an **Add On Device Knowledge Cloud model** dialog with three tabs:
  - [x] **Recommended** (default): 4 to 6 curated models from trusted quantizers (`unsloth`, `bartowski`, official labs), each with its specialty, license, download size and fit badge, sorted so models that fit come first. Models too large for the GPU, or already in the Model Inventory on this device, are left out (see *After B8*).
  - [x] **Search Hugging Face:** GGUF-only search showing author, downloads, last updated and license; an inline Offline Lock banner replaces the results when the lock is on.
  - [x] **Ollama library:** today's tag field and suggestions, for models from `ollama.com/library`, which has no search API.
- [x] Fit badge (G5) from the heuristic `estimated VRAM = file size + KV cache`, where the KV cache is about 20% of the file size, at least 1.5 GB, at the model's context window. Compare with **total** GPU memory (three quarters of RAM on unified memory), not free VRAM, which changes whenever a model loads or unloads: below 85% **Fits GPU**, up to 100% **Tight fit**, over 100% **Too large** (Ollama then splits it across CPU and GPU, which is slow but works). With no usable GPU the badge reads **No GPU: runs on the CPU** (▲).
- [x] Split GGUFs (`*-00001-of-0000N.gguf`) are marked **Not supported yet** and cannot be selected, unless B3 confirms that Ollama pulls them. B3 confirmed that it does not: Hugging Face's registry refuses them.
- [x] Offline Lock refuses every download, from the Ollama library too, since it also leaves the machine; each tab shows the banner instead of its content.
- [x] Choosing a model already shows its quantizations, and **Download and add** pulls the chosen file with a generated name, its source, quantization and license. A5 adds the pre-flight, the editable name and richer progress.
- [x] Tests: tabs, Offline Lock banner, badges at the thresholds, split files.
- [x] Docs: HuggingFace_Integration.md (three tabs, thresholds).

### A5. Choose and install
- [x] Choosing a model shows its quantizations, defaulting to `Q4_K_M` when present, each with its exact size and fit badge.
- [x] Pre-flight before **Download and add**: enough free disk space (size plus 10%), and a warning, not a block, for **Too large**.
- [x] Editable display name, generated from the repository and quantization (`Qwen3 Coder 30B (Q4_K_M)`).
- [x] Progress keeps the Panel 2 tile and adds MB/s, ETA and **Cancel**. Cancelling stops the download; Ollama keeps the partial download and resumes it on the next pull, even after a restart (confirmed in B1 and stated in the cancel confirmation).
- [x] A status bar item, **Downloading 1 model · 42%**, while a pull runs, so the user can keep consulting.
- [x] When the pull finishes: register the model with its real metadata, run the smoke test (A9), then offer **Add to the Model Roster** and **Add to the Active Roster**.
- [x] **A download that fails is never silent:** it stays in the list (Panel 2, the On Device management page and the status bar's details) as *Could not download …*, with a ■, Ollama's reason in plain words, **Try again** and **Dismiss**. Trying again goes on from what Ollama kept. Found on a real device: Ollama 0.40.25 and 0.40.26 fail some Hugging Face pulls with `http: no Location header in response` after the main file has downloaded, when Hugging Face serves a small file (such as `system`) without a redirect ([ollama/ollama#20912](https://github.com/ollama/ollama/issues/20912)).
- [x] **The Local Model Gateway finishes those pulls itself:** on that error, for an `hf.co` model, it reads the manifest from Hugging Face's registry, fetches each file Ollama lacks, checks it against its SHA-256 digest, hands it to Ollama and creates the model under the pulled name, so the download simply finishes. If that fails too, the error gives both reasons. Gateway tests with a fake registry (relative redirects, a vision projector, a tampered file, Ollama refusing to create); verified on a real device with Mistral Small 3.2 24B.
- [x] Tests: default quantization, disk pre-flight, cancel, registration with metadata, the post-install offer. A failed download, tried again and dismissed.
- [x] Docs: HuggingFace_Integration.md (pre-flight, editable name, progress and cancel, the post-install offer).

### A6. Import models already in Ollama
- [x] The management page lists models that are in Ollama but not in the Model Inventory (`listInstalled`), each with **Add**. Many users will already have some.
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (Import from Ollama).

### A7. Modify
- [x] The detail pane of an On Device model adds: source, `providerModelId`, quantization, size on disk, license, and device.
- [x] Editable display name and `keepAlive`.
- [x] Changing the context window updates the estimated VRAM and fit badge as the value changes.
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (the estimate at a context window, and with a known KV cache per token).

### A8. Remove
- [x] **Remove from Model Inventory** on an On Device model asks which kind of removal, showing the disk space each frees: **Remove from Alembra only** (keeps the weights in Ollama, so it reappears under Import), or **Remove and delete the weights**.
- [x] Removal takes the model out of the Model Roster and the Active Roster, and warns first if its Training Mode is not **Not training**.
- [x] Weights another inventory entry still uses (the same `providerModelId`) are never deleted.
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (Remove).

### A9. Test and smoke test
- [x] **Test connection** on an On Device model runs `validate`:
  - [x] presence in Ollama;
  - [x] a short deterministic prompt that checks streaming, a clean stop (chat template sanity) and a complete answer;
  - [x] metrics: load time, time to first token, tokens per second, resident VRAM;
  - [x] capabilities from Ollama `/api/show` (tools, vision, thinking), with no extra prompts.
- [x] Results appear in the detail pane, marked with the time of the test.
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (Test connection and the smoke test).

### A10. Loaded models and GPU memory
- [x] **Load now** and **Unload now** in the detail pane.
- [x] The status bar's GPU item shows *resident* memory from `loaded()` (for example **GPU 7.9 / 12 GB**), and its dialog lists what is loaded, each with **Unload**.
- [x] When the Active Roster's On Device models need more VRAM together than the GPU has, the composer shows one line: *These models will take turns on the GPU, so answers will be slower.*
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (loaded models and GPU memory).

### A11. Failures in a Roster Consultation
- [x] An On Device model's failure in its Model tab reads in plain words, with quick actions:
  - out of memory: **Lower the context window**, **Choose a smaller quantization**;
  - timeout: **Run the Local Device Doctor**;
  - template error: **Run the smoke test**.
- [x] Tests.
- [x] Docs: HuggingFace_Integration.md (failures in a Roster Consultation).

### A12. Governance and license
- [x] The BYOM Governance toggle on an On Device model shows the license and a reminder when the license may restrict training on outputs or derivative models. The wording is checked against [LicenseConsiderations.md](../../docs/LicenseConsiderations.md).
- [x] Tests.
- [x] Docs: LicenseConsiderations.md (Licenses of On Device models), which had nothing on model licenses yet.

### A13. End-to-end review and docs
- [x] With Offline Lock on and only On Device models active, run the whole flow in the mock, in the web build and the desktop build: add, install, consult, Winner, Refinement, captured record. `app/test/on_device_end_to_end_test.dart` runs it on the desktop VM and on Chrome (`flutter test --platform chrome`); the web (WASM) and Linux release builds build and start.
- [x] Sync CoreLexicon.md, UX_Layout.md, HuggingFace_Integration.md, BrandGuidelines.md, FirestoreSchema.md, `app/README.md`, and EP-002 in ProductRoadmap.md.
- [x] Docs: CoreLexicon.md (Smoke test, Fit badge), UX_Layout.md (On Device model details, GPU and Downloads status items, GPU turns, failed On Device responses), BrandGuidelines.md (status shape examples), FirestoreSchema.md (`vramGb`, `quantization`), `app/README.md` (On Device review row and the offline walkthrough), ProductRoadmap.md (EP-002). HuggingFace_Integration.md was already current.

---

## Track B — Local Model Gateway and real services *(after Track A)*

### B0. Gateway scaffold
- [x] A `gateway/` folder: FastAPI app, `pytest`, a CI job beside the Flutter jobs, a `--device` mode, and loopback-only binding by default. Device mode serves `GET /api/v1/device` (version, device id and name) and binds to loopback only; another address needs `--allow-remote` and is refused in device mode. A loopback Gateway also refuses other `Host` names, against DNS rebinding.
- [x] Web access: CORS for the alembra.org origin and `localhost` builds, and whatever Chrome's Local Network Access requires of the local server (confirm the current requirements when implementing). Confirmed 2026-12-20: Chrome asks the user for a one-time Local Network Access permission (loopback network, for 127.0.0.1) and only on HTTPS pages, so alembra.org qualifies and a local `http://localhost` build does not need it; the server needs ordinary CORS. The deprecated Private Network Access preflight is still answered for older Chrome releases.
- [x] Docs: TechnologyStack.md, `gateway/README.md`, the root README's repository structure.

### B1. Ollama adapter
- [x] List, pull (SSE, with cancellation), delete, `ps`, load and unload (`keep_alive`), and `show`, through Ollama's HTTP API. Ollama reports a missing model inside a 200 stream, so the Gateway reads up to the manifest before answering and returns a 404; a failure later is an `error` event. A `keep_alive` of `-1` or `0` goes to Ollama as a number, since it refuses `"-1"`. A model kept loaded has no `expiresAt`.
- [x] `listInstalled` reports each model's KV cache per token from its architecture in `show` (layers × KV heads × head size × 2 × 2 bytes), for A7's estimate. Explicit key and value sizes (Gemma) and KV heads per layer are handled.
- [x] Confirm how a cancelled pull behaves (resume, pruning on restart) and update A5's wording. Confirmed with Ollama 0.32.1: closing the pull keeps the partial files, the next pull resumes from them, and a restart does not prune them.
- [x] `pytest` against a mocked Ollama, plus a run against a real Ollama in a temporary models folder: pull, cancel, resume, list, load, `ps`, unload and delete.
- [x] Docs: HuggingFace_Integration.md (cancel and resume), `gateway/README.md`; the cancel confirmation now says the download resumes even after a restart.

### B2. Local Device Doctor checks
- [x] Every A2 check, each with a measured value, a remediation id and a message; `nvidia-smi` or NVML, ROCm, Metal, disk, Ollama binary and version, and binding. `nvidia-smi` (name, driver, CUDA, total and free memory; driver 550 or newer, as Ollama's GPU docs ask), `rocm-smi` on Linux, Apple silicon's unified memory, AVX2 or NEON, free space where Ollama keeps models (`OLLAMA_MODELS`, the Linux service's folder, or `~/.ollama/models`). Ollama is *exposed* when it answers on this machine's network address, which needs no privileges. Hugging Face reachability is timed against the Hub API and skipped under Offline Lock; the token check reports *Not set* until B5. Also served: `GET /hardware`, `PUT /offline-lock` (which already refuses pulls and updates; B3 adds the Hugging Face proxy), `POST /ollama/start` (as this user; a Linux system service gets `sudo systemctl start ollama` to copy) and `GET /ollama/public-key` (the service user's key on Linux).
- [x] The minimum Ollama version for `hf.co` pulls, looked up and pinned in a constant. Ollama's release notes never name it: pulling from `hf.co` works through Hugging Face's Ollama-compatible registry, announced on 2024-10-16, so `MIN_VERSION_FOR_HF` is 0.4.0, the first release after that. Older versions may work but are not relied on.
- [x] The latest Ollama release from `api.github.com/repos/ollama/ollama/releases/latest`, cached for a day and never fetched under Offline Lock, compared with `ollama --version` (which works while Ollama is stopped), and returned as `updateVersion`. Cached in memory and on disk, so a restart does not ask again; when GitHub cannot be reached the check says *Could not check for updates*.
- [x] `updateOllama` per OS: the release asset for this OS and architecture, its SHA-256 checked against the release's checksums, then Linux through `pkexec` (restarting a systemd service, or a user install in place), macOS by replacing `Ollama.app`, Windows by running `OllamaSetup.exe` silently. On any failure, the old version is restored and started. The release downloads first, while Ollama keeps running, so `OllamaUpdatePhase` now starts with downloading. On Linux one `pkexec` script (one password prompt) moves the old version aside, unpacks the release (`.tar.zst`, plus the ROCm add-on when the old install had it), checks that the new one runs and, for the service, answers, and puts the old one back on any failure. Refused under Offline Lock and while pulls run. The script is tested for real on a throwaway folder; the update itself has not been run against a real installation and is verified in B8, macOS and Windows included.
- [x] `pytest` per check, with mocked system calls.
- [x] Docs: `gateway/README.md`, HuggingFace_Integration.md and UX_Layout.md (the update downloads before stopping Ollama).

### B3. Hugging Face proxy
- [x] Search (`library=gguf`), repository files with sizes, license from the model card and tags, a short-TTL cache, and the curated recommended list as a versioned file. Search filters on `gguf`, most downloaded first. Files come from the repository tree: a split GGUF is one entry with all its parts' size, a quantization held twice is listed once (Ollama pulls by tag), and vision projectors are left out. The license is the card's (its `license_name` when it says `other`), else the `license:` tag. Answers are cached for 10 minutes. Hugging Face answers 401 for a repository that does not exist, so a missing, private or gated one is a 404. The list is `gateway/alembra_gateway/data/recommended.json`, version 1, with the review build's five models.
- [x] Confirm whether Ollama pulls split GGUFs, and update A4. It does not: Hugging Face's Ollama registry answers 400 for a sharded tag (*Ollama does not yet support pulling sharded GGUF via the registry*, ollama#5245), so **Not supported yet** stays.
- [x] **Offline Lock in the Gateway:** every request to `huggingface.co` or `hf.co` is refused while the lock is on; installed models keep working. The Gateway's one internet client goes through a transport that refuses every request while the lock is on (Hugging Face, GitHub, anything else), and the catalog routes answer 403 even with a cached answer. Ollama on this machine keeps working.
- [x] `pytest`, including the lock.
- [x] Docs: HuggingFace_Integration.md (split files, the curated list, the lock), `gateway/README.md`.

### B4. Validation endpoint
- [x] The A9 smoke test and metrics. `POST /api/v1/device/models/{name}/validate` asks for one sentence (*Reply with exactly this sentence and nothing else: The smoke test passed.*) at temperature 0, with at most 256 tokens, so a template that never stops is cut off (`done_reason: length`). A thinking model answers with thinking off, and any `<think>` text is not counted. It streamed when more than one chunk carried text; it is complete when it stopped cleanly and holds the sentence. Metrics from Ollama's final chunk (load time, prompt time as the time to first token, tokens per second) and `/api/ps` (GPU memory); capabilities from `/api/show`. A failed test is a result with a plain-word `error`, not an HTTP error; it works under Offline Lock. On this machine llama3.1, qwen2.5-coder, gemma2 and deepseek-r1 (thinking) all pass.
- [x] `pytest`.
- [x] Docs: HuggingFace_Integration.md (the test prompt), `gateway/README.md`.

### B5. Secrets
- [x] The Hugging Face token in the Gateway's secret store (G6), validated against the Hub, never returned to the client. `PUT /api/v1/device/hf-token` checks it with Hugging Face's `whoami-v2` and keeps it only if accepted; a rejected token never replaces one that works; an empty one removes it; under Offline Lock it cannot be checked (403) but can be removed. The secret store is the operating system's credential store through `keyring` (Secret Service, Keychain, Credential Manager), tried once before use, or else a file readable only by this user. Only the status and when it was checked are kept beside it. The Doctor checks a stored token again after 10 minutes (a token can be revoked) and shows *Set · validated 5 min ago*; the token also lets the catalog list gated and private repositories. No route returns it.
- [x] `pytest`, including that no route returns the token.
- [x] Docs: HuggingFace_Integration.md, TechnologyStack.md, `gateway/README.md`.

### B6. Client adapters
- [x] A real `OnDeviceService` over `dio` with the Fetch-based SSE adapter, so the same code streams on web and desktop; used by every build but the public preview at alembra.org/preview, which keeps the mock. `HttpOnDeviceService` (`app/lib/data/local_model_gateway/`) uses dart:io's client on desktop and `fetch` in a browser (XMLHttpRequest, dio's browser default, does not stream); cancelling a pull's subscription aborts the request, and Ollama stops the download. Errors become the domain's: not reachable (with the browser's Local Network Access refusal read from the Permissions API), Offline Lock, and the Local Model Gateway's own explanation (`LocalModelGatewayException`); a failed update is an `OllamaUpdateException`. Every build but the public preview uses the real Local Model Gateway at the URL in Settings and never falls back to the sample one, so the Doctor reports a Local Model Gateway it cannot reach (it once chose by a 1.5 s check at startup, which in Chrome on alembra.org ended before the user could answer the Local Network Access prompt, so sample models were shown); the public preview (`--dart-define=ALEMBRA_SAMPLE_DATA=true`) never asks, so visitors get no permission prompt. A changed URL in Settings is used at once. Until B7 the desktop app cannot start a Local Model Gateway, so the Doctor shows how to start one.
- [x] Unit tests against a fake adapter, and a live test (`test/local_model_gateway_live_test.dart`, skipped without `ALEMBRA_LMG_URL`) run against the Python Local Model Gateway over a scratch Ollama on the VM and in Chrome, including a pull cancelled after its first progress.
- [x] Docs: HuggingFace_Integration.md, TechnologyStack.md, `app/README.md`.

### B7. Packaging
- [x] **Desktop:** the Local Model Gateway is bundled with the Linux build and started and stopped with the app (on a free port if 4001 is taken, reported to the client). `gateway/packaging/build.py` packages it with PyInstaller (no Python needed); the Linux build bundles it in `lib/` when it has been packaged. The app starts it when it opens unless one already answers at the URL in Settings, or when another program has the port, with `--port 4001 --port-fallback --parent-pid`; the Local Model Gateway prints the URL it got, which the app uses without changing Settings. The app stops it when asked to exit, and it exits on its own within a second once the app's process has gone, however the app ended (verified by killing the app; closing the window was not tested here). The Doctor says why it could not be started, and that another program answers when one does.
- [x] **Web:** a standalone Local Model Gateway download per OS (Linux first), started as a user service, with the install page the Doctor links to (`https://alembra.org/local-model-gateway/`) and the install scripts its commands name (`install.sh`, `install.ps1`); until then the Doctor marks them as sample instructions. Linux x86_64: each release carries `alembra-local-model-gateway-linux-x64.tar.gz` and its `.sha256` (built on Ubuntu 22.04 for older glibc); `install.sh` checks the checksum, installs in `~/.local/share/alembra/local-model-gateway` without root, runs it as the systemd user service `alembra-local-model-gateway`, updates when run again, and `--uninstall` removes it. The install page and script are deployed with the site (`gateway/install/`). The Doctor shows the Linux command as real and says macOS and Windows are not available yet, so there is no `install.ps1`.
- [x] **macOS and Windows:** packaged programs, `install.ps1` and a macOS installer, each started at login (a launch agent; a scheduled task), and bundled with those desktop builds. Built in CI on macOS 15 (Apple silicon only) and Windows Server 2025: the Local Model Gateway is packaged on each (windowed on Windows, its output then going to a log), smoke tested, installed and removed with `install.sh` (a LaunchAgent on macOS) or the new `install.ps1` (a scheduled task at sign-in); the Windows build bundles it in `lib/`, the macOS app in `Contents/Resources` (signed again, ad hoc), and CI starts each app to check that it starts its Gateway and that the Gateway exits when the app is killed. The Gateway's tests run on both too. The Doctor and the install page show the macOS and Windows commands. Not done here: trying them on real Macs and Windows PCs (Gatekeeper, SmartScreen, starting at login after a restart, Apple and Windows GPUs), Intel Macs, and signing (an Apple Developer ID and notarization; a Windows code-signing certificate).
- [x] One version number for both, and the Doctor's version check warns when the client and the Local Model Gateway are out of step. CI sets both from the git tag; a source checkout is `0.1.0` in `app/pubspec.yaml`, `pyproject.toml` and the Gateway (a test keeps them in step). The Doctor compares releases (`0.2.0-5-g1a2b3c4` is `0.2.0`) and warns, without blocking, with the install steps to update.
- [x] Tests: the launcher against a stand-in program (the URL it reports, its arguments, why it stopped), starting with the app, the version warning, the port fallback and exiting with the app (`pytest`), and the install script against the packaged archive (a bad checksum changes nothing; the user service starts, updates and is removed). The built Linux app started its Gateway on 4001, and on a free port when another program had 4001, and the Gateway exited when the app was killed.
- [x] Docs: `gateway/README.md` (Packaging), HuggingFace_Integration.md, TechnologyStack.md, UX_Layout.md, `app/README.md`.

### B8. Real-device verification
- [x] On Linux desktop and in Chrome, against a real Ollama: Doctor (including a first run with no Local Model Gateway installed, on web), install from each tab, cancel, import, modify, smoke test, load and unload, remove both ways, and a local-only Roster Consultation with Offline Lock on. An integration test (`app/integration_test/on_device_real_test.dart`) drove the app's widgets through every step on Linux desktop and in Chromium, against the Local Model Gateway and an Ollama 0.32.1 instance of its own (so the machine's own models were never touched), downloading 5.7 GB. Results, and what still needs a person: [OnDeviceModel_Verification.md](OnDeviceModel_Verification.md).
- [x] Fixed what it found: in a browser, an answer slower than 3 seconds (the smoke test of a large model) failed as *not reachable*; **Unload now** left the model shown as loaded, because Ollama answers before the model leaves its listing; **Load now** ignored **Keep loaded when idle**; and the preselected quantization was out of sight in a long list.

### After B8: the Model Inventory follows Ollama
- [x] Every model in this device's Ollama is added to the Model Inventory on its own, without opening, smoke testing or offering it; the **Already in Ollama** list, its **Add** and its trash button are gone (this replaces A6's **Add**). Ollama is scanned again at startup, when the window comes back to the front, and every 30 seconds.
- [x] A model deleted outside Alembra stays, with its settings, as *Not in Ollama on this device*, offline, with **Download again**.
- [x] **Remove** always deletes the weights when they are on this device and no other entry uses them (this replaces A8's **Remove from Alembra only**, which the next scan would undo), and cannot be done while Ollama cannot be reached.
- [x] Tests: `ollama_sync_test.dart`, `remove_on_device_test.dart`, and the real-device integration test's steps.
- [x] Docs: HuggingFace_Integration.md, FirestoreSchema.md, `app/README.md`.
- [x] **An out-of-date Local Model Gateway is caught and explained.** A Linux build from source bundled a Local Model Gateway packaged before Consultation C2, which answered every chat with *Method Not Allowed*. The version check passed, because a build from source calls itself `0.1.0` and compares releases only. Now:
  - The Local Model Gateway reports an interface level (`api` in `GET /api/v1/device`; 1 = chat), and the client knows the level it needs (`localModelGatewayApi`).
  - A lower level, or none, fails the Local Model Gateway check, so On Device models read as offline instead of failing one by one.
  - A modal, shown once for each mismatch when it is found and again from the Doctor's **How to fix this**, explains how to update it. That depends on where it came from: the bundle of a build from source (the commands to package it again and build the app again, for this system), the bundle of a release (install Alembra again), or one installed on its own (the install command, or let the app start its own).
  - A higher level warns that Alembra needs updating (reload the page on web).
  - `bin/alembra.sh` packages the Local Model Gateway again before a desktop build whenever its source (the package, the packaging scripts, `pyproject.toml`) is newer than `gateway/dist`'s copy, or there is none. When `gateway/.venv` has no PyInstaller, it says how to set it up and builds with what `gateway/dist` holds. On Linux, the modal for a build from source also offers the launcher. Docs: `app/README.md`.
  - A build from source does not know its own version (`knownAlembraVersion` is null), so it no longer compares releases. Otherwise it would warn wrongly against a freshly packaged `0.1.2-35-g…` Gateway.
  - Tests: `local_model_gateway_launch_test.dart` and `local_model_gateway_mismatch_test.dart` (each kind of modal, shown once, reopened from the Doctor); the Gateway's `test_app.py`. Docs: `gateway/README.md`.
- [x] **Recommended** leaves out models too large for this machine's GPU, and those already in the Model Inventory on this device in any quantization (matched by the Hugging Face repository in their Ollama name), and counts them under the list (*Not shown: 2 already in your Model Inventory, 1 too large for this GPU.*). When nothing is left it points to the other two tabs. Tests in `add_on_device_model_test.dart`.
- [x] The Recommended list changes without a release: the site publishes `recommended.json` at `alembra.org/local-model-gateway/recommended.json`, and the Local Model Gateway (`recommended.py`) checks it every 6 hours, 5 minutes after a failure, keeps the last good copy in its config folder, and uses the highest `version` among that, the download and its own. Unreadable copies are ignored, Offline Lock contacts nothing, and the Hugging Face token is not sent. Tests in `test_recommended.py`. Docs: HuggingFace_Integration.md, `gateway/README.md`, `site.yml`.
- [x] Every build and release bundles the latest published list as the fallback: CI runs `packaging/refresh_recommended.py` before packaging, which writes the published list over the commit's when its `version` is higher and it is valid, and warns without failing when alembra.org cannot be reached. The desktop builds reuse that packaged Gateway. Tests in `test_recommended.py`.
- [x] Run no macOS job on pull requests (the macOS desktop build, the Local Model Gateway's macOS package and its macOS tests), only on main, release tags and manual runs: macOS runners were often unavailable, and jobs were cancelled after waiting 15 minutes without one, blocking PRs. A macOS problem now shows up after merging.
- [x] Each desktop build waits only for its own system's Local Model Gateway package: the packaging moved from one three-system matrix job to `package-local-model-gateway.yml`, a reusable workflow `app.yml` calls once per system. Before, a macOS package left without a runner skipped the Linux and Windows desktop builds too. The release still waits for every job.
- [x] Re-run Build macOS desktop automatically when GitHub cancels it for lack of a macOS machine: `retry-macos.yml` starts when an App run completes and re-runs it, at most twice, on main (only the latest commit, since a re-run would cancel a newer run) and on release tags. It reads the job's annotation, so a job cancelled for another reason, such as a newer push, is not re-run.
- [x] Fix: new ids (`m1000`, …) started at 1000 at every launch, so a model added after a restart (such as one found in Ollama) could take a saved model's id: the two shared one saved entry, and checking one in the Model Inventory acted on the other. New ids now start above every saved one, before the Ollama sync runs. Test: `unique_ids_test.dart`.
- [x] **Test** in an On Device model's **Test results**: loads the model if it is not loaded, runs the smoke test, and leaves the model loaded as **Keep loaded when idle** says. The smoke test now sends that setting as Ollama's `keep_alive` (`POST …/validate` takes `{"keepAlive": …}`), so testing a model set to stay loaded no longer cuts it back to Ollama's five-minute default; Test connection and the test after a download do the same. Disabled while the test runs and when this device cannot run the model. Tests in `smoke_test_test.dart`, `http_on_device_service_test.dart` and the Gateway's `test_smoke.py`. Docs: HuggingFace_Integration.md, UX_Layout.md, `gateway/README.md`.
- [x] The landing page (`index.html`) offers the desktop preview for Linux, Windows and macOS beside the browser preview, for partners to download and run: a Download section with each system's requirements and first-run steps (including getting past SmartScreen and Gatekeeper, as the apps are not signed yet), and the visitor's own system offered first in the hero. The links point at the latest GitHub Release; v0.1.1 is the first with all three.
- [x] Each desktop download includes a `README.md` for its system (`app/packaging/desktop/README.<system>.md`, copied in by CI): what the preview is, what the computer needs, how to run it, get past the first-launch warning, install, update and remove it, what to try, On Device models with Ollama, where it keeps data and logs, and how to send feedback. The macOS zip now unpacks to an `Alembra` folder holding the app and its README; the Linux archive also carries the icon for an app-menu entry. Choosing a download on the landing page opens a dialog saying the download has started and to open the README inside (a page cannot see when a download finishes), with a link to the README online.
- [x] The landing page drops the idea of a **Winner**: no answer is marked best. AI, usually your own custom Knowledge Cloud model, writes the **Distillation**, and your **Refinement** can build on it or not reference it at all. The page now calls that tab Distillation throughout, and shows v0.1.2.
- [x] Remove **Winner** from the app and the docs: done in [Consultation_TaskList.md](Consultation_TaskList.md) step C0 (D46 to D48).
- [x] **Start at the largest context window the GPU fits (D90).** An On Device model gets the largest context window option whose estimate fits the GPU when it is checked into the Model Roster, selected in it, sent a prompt, or picked as the Distillation Model. The Local Model Gateway reports each model's longest context (`maxContextWindow`, from `context_length` in `/api/show`), which caps the options. A window the user picks is kept (`contextWindowChosen`) until **Fit the GPU** in the model's details. Every failed response offers **Try again**. Tests: `model_fixes_test.dart`, the Gateway's `test_ollama.py`. Docs: HuggingFace_Integration.md, UX_Layout.md, FirestoreSchema.md.

---

## Deferred

These depend on open questions and are not part of this list:

* **Training on the device (Q42):** training-readiness checks (Python, PyTorch, Unsloth, VRAM and disk headroom), a `safetensors` base-model link, training preflight, and registering trained GGUF exports as new versions with rollback.
* **Shared or synced On Device inventories across devices,** beyond G2's *Not on this device*.

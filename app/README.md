# Alembra Client (Flutter)

The Alembra client for **desktop** (Linux, macOS on Apple silicon, Windows) and **web browsers**, built from one Flutter codebase.

> **UX review build.** Every repository is a mock (`lib/data/mock/`), except that On Device models always use the real Local Model Gateway at the URL in Settings (`http://127.0.0.1:4001` by default; see [gateway/README.md](../gateway/README.md)). No Gateway, Ollama, Firestore, or training backend is needed. All data is fictional, except real On Device answers when a Local Model Gateway is used. Changes to settings, the Model Inventory and this device are kept between launches; the command palette's **Reset sample data** starts again from the sample data.

## Run it

Requires Flutter 3.44.8 (stable). For the Linux desktop target, also install `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev`.

```bash
cd app
flutter pub get

flutter run -d linux     # Ubuntu desktop
flutter run -d chrome    # Web browser
```

`flutter run` keeps the terminal busy and supports hot reload, which suits development.

**Google sign-in** (D49, Consultation C3) needs Alembra's OAuth clients, given with `--dart-define`. With them it opens on the sign-in screen. Without them it opens on **Initial Setup**, which asks whether you set up Alembra before. If so, on another device, you only create this device's client in the same Google Cloud project and paste it in with the project ID; if not, it walks you through creating your own project, turning on Firestore, and creating an OAuth client, then pasting the client and the project ID in (kept on this device). Or it opens the workbench as a **Non-functional UX Review** on sample data:

```bash
flutter run -d linux \
  --dart-define=ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID=... --dart-define=ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET=...
flutter run -d chrome --web-port 7357 --dart-define=ALEMBRA_GOOGLE_WEB_CLIENT_ID=...
```

The Web client must list the origin (`http://localhost:7357`) Chrome is served from. The launcher script below passes the same three variables through from the environment. On the desktop the refresh token is kept in the system's credential store; the browser keeps none. Only the account's id, name, email address and picture are kept in shared preferences. See [docs/GoogleDrive.md](../docs/GoogleDrive.md#signing-in).

To just use the app, run the launcher script. It builds the app (showing any build errors), starts it in the background, and returns you to the console. It works from any directory; the paths below are relative to the repository root:

```bash
bin/alembra.sh           # Ubuntu desktop
bin/alembra.sh -web      # Web browser: serves on http://localhost:8484 and opens Chrome;
                         # refreshing the tab always loads the latest app, rebuilt first if the source changed;
                         # starts the Local Model Gateway too, unless one already answers on port 4001
bin/alembra.sh -stop     # Stop the app, the local web server and the Local Model Gateway -web started
bin/alembra.sh --help    # Usage
```

Logs go to `~/.local/state/alembra/`. Set `ALEMBRA_WEB_PORT` to use a different port for the web app, and `ALEMBRA_LMG_PORT` for the Local Model Gateway (the app's default Local Model Gateway URL uses 4001).

The web app cannot start programs, so `-web` starts the Local Model Gateway that `gateway/dist` holds, packaged again first when stale, as the desktop app starts its bundled copy; each `-web` starts it afresh. A Local Model Gateway that already answers on port 4001 (the desktop app's, or one installed as a user service) is used instead and left alone. Web users of alembra.org install it once instead ([gateway/README.md](../gateway/README.md)).

The desktop build bundles the Local Model Gateway that `gateway/dist` holds. Before building, the launcher packages it again when the Gateway's source is newer than that copy, or there is none, so the app never bundles a Local Model Gateway older than itself. It needs the Gateway's environment with PyInstaller (`cd gateway && python3 -m venv .venv && .venv/bin/pip install -e '.[dev,package]'`); without it, the launcher says so and builds with what `gateway/dist` holds. A plain `flutter build linux` does not package it.

To type just `alembra` anywhere, link it onto your PATH once:

```bash
ln -s "$PWD/bin/alembra.sh" ~/.local/bin/alembra   # run from the repository root
```

## Check it

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build linux --release
flutter build web --release --wasm
```

CI runs the same steps on every pull request ([.github/workflows/app.yml](../.github/workflows/app.yml)).

## What to review

The layout follows [docs/UX_Layout.md](../docs/UX_Layout.md):

| Panel | What is mocked |
| :--- | :--- |
| **Panel 1 — Activity Bar** | Alembra logo at the top (opens **About Alembra**, with share buttons); Roster, Consultation, Dataset, Knowledge Cloud Training, Memory (and Data Steward Review for Data Stewards); Account and Settings at the bottom. There is one Alembra: every view is available. Clicking the active glyph hides Panel 2. |
| **Panel 2 — List** | Model Inventory grouped by `LLM_type`, with a Roster column and a **Manage** button on each category header (every category always shown); a training glyph on each Knowledge Cloud model being trained (∞ continuous, repeating calendar for batch); Prompt History as a conversation tree; Preference Pairs with search and filters; checkpoints; memory sources; steward queue. Drag the divider to resize. |
| **Panel 3 — Details** | Per-model settings, Training Mode (Not training, Continuous, or Batch with a schedule) and governance, and **Remove from Model Inventory**; a management page per model category (add a Frontier Model, pull an On Device Knowledge Cloud model, connect a Personal Knowledge Cloud, join a Shared Knowledge Cloud); the **Distillation Model settings** page, opened from the Model Inventory's header (instructions and temperature, applied to whichever model distills a turn); the Consultation panel, with vertical **Models**, **Distillation** and **Refinement** tabs on its right edge: Models shows a Model tab per Active Roster model, in tabs or Split-Grid View (simulated streaming), the **Distillation** tab (any healthy model, picked for each turn from a drop-down, analyzes the responses by blind label once they have all arrived: really for an On Device model, as sample text for the others), and the **Refinement** tab (your own answer: start from the Distillation or a response, or from scratch, refine it, and save it; only a saved Refinement makes Preference Pairs, against every finished response, and for now it qualifies unless it is identical to a response or the Distillation); Active Roster button row; prompt composer with **voice input** (the microphone at its right end: browser speech recognition on the web, simulated on the desktop; edit while it listens; off after 10 seconds, configurable, or on Consult); dataset curation; Knowledge Cloud training with a simulated loss curve and Eval Gate; Knowledge Cloud connections in Account; Long-Term Memory and Re-Hydration; redaction preview for Data Stewards. |
| **On Device Knowledge Cloud** | The sample Local Model Gateway: **Add model** (Recommended, Search Hugging Face with a quantization picker and fit badges, Ollama library), a disk pre-flight, downloads with progress, speed, time left and Cancel (resumed on the next pull), models already in Ollama added on their own (Ollama is scanned again every 30 seconds and when the window comes back), *Not in Ollama on this device* with **Download again** for a model deleted outside Alembra, the smoke test and **Test results**, the GPU memory estimate at each context window, **Load now** / **Unload now**, the license reminder under BYOM Governance, **Remove**, which deletes the weights, failed responses with quick actions, and the **Local Device Doctor**, whose **Simulate (sample data)** button sets other results (a stopped Ollama, little disk, a failing smoke test, an On Device failure in the next Roster Consultation). |
| **Panel 4 — Status Bar** | **Alembra** (first item), Gateway, GPU memory in use against the GPU's total (while a model is loaded or an On Device Knowledge Cloud model is active), Downloads (while one runs), Knowledge Cloud training, Offline Lock, Blind Mode, session cost, approved pairs. Clicking any item opens its details dialog, with its settings (for example, the Offline Lock switch, zoom buttons, or Train now). |
| **Alembra** | Opens a **Status bar** dialog with the current value of every status bar item, including items hidden until needed; each row's `>` opens that item's details dialog. There is one version of Alembra, so there is no version drop-down. |
| **Settings modal** | Alembra Settings: app-wide settings. |

To try the whole On Device flow offline (step A13): download a model from **Add model** on the On Device management page, add it to the Active Roster from its details, leave only On Device models active, turn on **Offline Lock** in the status bar, then consult and save a Refinement; the Preference Pairs appear in the Dataset. `test/on_device_end_to_end_test.dart` runs the same flow, on the desktop VM and with `flutter test --platform chrome`.

Controls tagged **Q3**, **Q4**, **Q5**, **Q8**, or **Q18** depend on open questions, cited by number.

### Keyboard shortcuts

Alembra uses VS Code's keys where they fit. The full list, with descriptions, is in the app under **Settings > Keyboard Shortcuts** (or `Ctrl+K Ctrl+S`) and in [docs/UX_Layout.md](../docs/UX_Layout.md#keyboard-shortcuts). The most useful:

| Shortcut | Action |
| :--- | :--- |
| `Ctrl+Shift+P` or `F1` | Command palette |
| `Ctrl+P` | Go to conversation |
| `Ctrl+Shift+M`, `C`, `D`, `K`, `A`, `S` | Model Inventory, Consultations, Dataset, Knowledge Cloud Training, Account, Settings (each but Settings also focuses its Panel 2) |
| `Ctrl+B` | Show or hide Panel 2 |
| `Ctrl+Enter` | Send the prompt to the Active Roster |
| `Ctrl+2`, `Ctrl+3` | Focus Panel 2, focus Panel 3 (the composer) |
| `Ctrl+PageDown/PageUp`, `Ctrl+Alt+1` … `3` | Next / previous vertical tab, or one by position, in the panel with focus |
| `Alt+1` … `Alt+9` | Show Model tab 1–9 |
| `Ctrl+\` | Toggle Tabbed / Split-Grid View |
| `Ctrl+P`, `Ctrl+Tab`, `Ctrl+Shift+F` | Go to, switch between, and search conversations |
| `Ctrl+=`, `Ctrl+-`, `F11` | Zoom, full screen |
| `Ctrl+Q` | Quit (desktop app; in a browser, close the tab) |

Change any key in **Settings > Keyboard Shortcuts**, or paste your VS Code `keybindings.json` there. New shortcuts go in `lib/keymap/keymap.dart`; see the guidelines in UX_Layout.md. In a Chrome tab, some keys may be taken by the browser (Q22); the command palette always works.

## Code layout

```text
lib/
├── main.dart                 # Wires services into the app: mocks, and a real Local Model Gateway (and its answers) if one answers
├── app.dart                  # MaterialApp, dark theme (the app is dark only)
├── domain/models.dart        # Plain domain model (CoreLexicon vocabulary)
├── domain/on_device.dart     # Local Model Gateway types: hardware, Ollama models, Doctor, Hugging Face
├── data/
│   ├── repositories.dart     # Interfaces: Gateway, Local Model Gateway, stores, training, memory, config
│   ├── auth/                 # Google sign-in: AuthService, the desktop's loopback flow, the web's Google Identity Services, clients from Initial Setup
│   ├── drive/                # Google Drive's REST API (DriveClient) and the Alembra folder (DriveRoot)
│   ├── firestore_schema.dart # Firestore documents for configuration (docs/FirestoreSchema.md)
│   ├── local_model_gateway/  # The real OnDeviceService and On Device answers (HttpGatewayClient) over dio; Fetch streaming in a browser, SSE parsing
│   └── mock/                 # Mock implementations, sample data, mock Firestore, the store kept between launches
├── state/app_state.dart      # ChangeNotifier holding all client state
├── keymap/                   # Shortcut registry, keys in VS Code format, keybindings.json import/export
├── platform/window_mode*.dart # Full screen (Linux runner channel / browser Fullscreen API)
├── platform/open_url*.dart   # Opens share links (xdg-open / browser)
├── version.dart              # Version shown in About (set from the git tag in CI)
└── ui/
    ├── keyboard_shortcuts.dart # Keyboard Shortcuts list, key recorder, import
    ├── workbench.dart        # Panels 1–4, shortcut handling, responsive layout
    ├── activity_bar.dart     # Panel 1
    ├── status_bar.dart       # Panel 4
    ├── settings_dialog.dart  # Settings modal
    ├── initial_setup_screen.dart # Walks a build without OAuth clients through making one, or the UX review
    ├── sign_in_screen.dart   # Sign in with Google, and the preview and UX review banners
    ├── about_dialog.dart     # About Alembra modal and share links
    ├── links.dart            # Opens links (replaced in tests)
    ├── command_palette.dart
    └── views/                # Panel 2 + Panel 3 per view
```

The UI depends only on the interfaces in `lib/data/repositories.dart`. Replacing the mocks with real Gateway and Google Drive implementations needs no UI changes.

Each desktop download carries a README for its system, from [packaging/desktop/](packaging/desktop/), on how to run, test and install it; CI copies it in as `README.md`.

A desktop build bundles the Local Model Gateway when it has been packaged first (`gateway/packaging/build.py`; see [gateway/README.md](../gateway/README.md#packaging)), as CI's desktop builds do (in `lib/` beside the app on Linux and Windows, in `Contents/Resources` on macOS). The app then starts it when it opens, unless one already answers at the URL in Settings, and stops it when it closes; if port 4001 is taken it uses the free port the Local Model Gateway reports. Its log is `local-model-gateway.log` in `~/.local/state/alembra` on Linux, `~/Library/Logs/Alembra` on macOS and `%LOCALAPPDATA%\Alembra\logs` on Windows. The macOS app is not sandboxed, since it starts the Local Model Gateway, which reads Ollama's folder. While developing, set `ALEMBRA_LOCAL_MODEL_GATEWAY` to a program to start instead, such as `../gateway/.venv/bin/alembra-gateway`.

Otherwise On Device models, the Local Device Doctor and the Hugging Face catalog use the Local Model Gateway at the URL in Settings (`HttpOnDeviceService`). Every build but the public preview does, and none falls back to the sample one when nothing answers: the Doctor reports it and shows how to fix it. An earlier version chose the sample one when nothing answered within 1.5 seconds of startup, but in a browser that first request waits on Chrome's Local Network Access prompt, so a user who had not clicked **Allow** yet saw sample models and a Doctor that passed on sample data. The Doctor's **Simulate (sample data)** button is shown only in the public preview. The sample On Device models (installed on the sample machines `workstation` and `laptop`) are removed from the Model Inventory, and **Reset sample data** does not bring them back, so the On Device Knowledge Cloud lists only models added on this machine; the rest of the inventory is still sample data. The public preview at alembra.org/preview is built with `--dart-define=ALEMBRA_SAMPLE_DATA=true` and never reaches for a Local Model Gateway (the real app at alembra.org/app does, like a local build), so a visitor's browser does not ask them for permission to reach their computer. On Device models answer Roster Consultations for real, through its chat route (`HttpGatewayClient`, Consultation C2); every other category still answers with sample text, captured as `sample` (Consultation K10).

To test the real client against a running Local Model Gateway, on the VM or in Chrome:

```bash
flutter test test/local_model_gateway_live_test.dart --dart-define=ALEMBRA_LMG_URL=http://127.0.0.1:4001
flutter test --platform chrome test/local_model_gateway_live_test.dart --dart-define=ALEMBRA_LMG_URL=http://127.0.0.1:4001
```

Add `--dart-define=ALEMBRA_LMG_PULL=qwen3:0.6b` to also pull a small model and cancel it after its first progress report. Without `ALEMBRA_LMG_URL` the live test is skipped.

`integration_test/on_device_real_test.dart` drives the whole On Device flow through the app's widgets against a real Local Model Gateway: the Doctor, installing from each tab, cancelling and resuming, importing, modifying, the smoke test, loading and unloading, removing both ways, and an offline Roster Consultation (step B8; results in [OnDeviceModel_Verification.md](../SDLC/3-Construction/OnDeviceModel_Verification.md)). It downloads about 5.7 GB and deletes models, so point it at an Ollama you can spare; its header shows how to run it on Linux desktop (`flutter test -d linux`) and in Chrome (`flutter drive`).

All configuration data (the Model Inventory and settings) goes through `MockFirestore`, an in-memory store holding the same documents that will be kept in the user's Google Drive ([docs/FirestoreSchema.md](../docs/FirestoreSchema.md), [docs/GoogleDrive.md](../docs/GoogleDrive.md)). The review build saves it, and the sample Local Model Gateway's state (Ollama's models and version, whether a Hugging Face token is set, and simulated Doctor results), after every change, and restores them at the next launch (`ReviewSampleData`, through `shared_preferences`: the browser's local storage on web, an app data file on desktop). The Hugging Face token itself is never saved, only that one is set, as the real Local Model Gateway's secret store would report (D45). Once the user signs in, consultations, Refinements and Preference Pairs are kept in their own Google Drive by `DriveKnowledgeCloudService` (`lib/data/sync/`, Consultation C4): every change is saved at once in a local copy (`sembast`: a file in the app's data folder on desktop, IndexedDB on web), uploaded in order, and other devices' changes are read every 15 seconds ([docs/GoogleDrive.md](../docs/GoogleDrive.md)). The public preview and the non-functional UX review use `MockKnowledgeCloudService`, an in-memory Preference Store that stores every record in the capture format ([docs/PreferenceStore.md](../docs/PreferenceStore.md)) and starts fresh at every launch. **Reset sample data**, in the command palette, forgets every change after a confirmation.

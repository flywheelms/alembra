# Alembra Client (Flutter)

The Alembra client for **Linux desktop** and **web browsers**, built from one Flutter codebase.

> **UX review build.** Every repository is a mock (`lib/data/mock/`). No Gateway, Ollama, Firestore, or training backend is needed. All data is fictional.

## Run it

Requires Flutter 3.44.8 (stable). For the Linux desktop target, also install `clang cmake ninja-build pkg-config libgtk-3-dev`.

```bash
cd app
flutter pub get

flutter run -d linux     # Ubuntu desktop
flutter run -d chrome    # Web browser
```

`flutter run` keeps the terminal busy and supports hot reload, which suits development.

To just use the app, run the launcher script. It builds the app (showing any build errors), starts it in the background, and returns you to the console. It works from any directory; the paths below are relative to the repository root:

```bash
bin/alembra.sh           # Ubuntu desktop
bin/alembra.sh -web      # Web browser: serves on http://localhost:8484 and opens Chrome
bin/alembra.sh -stop     # Stop the app and the local web server
bin/alembra.sh --help    # Usage
```

Logs go to `~/.local/state/alembra/`. Set `ALEMBRA_WEB_PORT` to use a different port.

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
| **Panel 1 — Activity Bar** | Alembra logo at the top (opens **About Alembra**, with share buttons); Roster, Consultation, Dataset, Training, Memory; Settings at the bottom. Clicking the active glyph hides Panel 2. |
| **Panel 2 — List** | Model Inventory grouped by `LLM_type`, with a Roster column; Prompt History as a conversation tree; Preference Pairs with search and filters; checkpoints; memory sources; steward queue. Drag the divider to resize. |
| **Panel 3 — Details** | Per-model settings and governance; response tabs or Split-Grid View with simulated streaming, Winner marking, and "none acceptable"; Active Roster button row; prompt composer; dataset curation; training with a simulated loss curve and Eval Gate; Long-Term Memory and Re-Hydration; redaction preview for Data Stewards. |
| **Panel 4 — Status Bar** | Alembra version drop-down (first item), Gateway (click to simulate a disconnect), GPU memory, training, Offline Lock, Blind Mode, session cost, approved pairs. |
| **Version drop-down** | Defaults to **AlembraPro**. **AlembraTeam** and **AlembraEnterprise** open a Product Roadmap dialog explaining the version; after OK the app stays on AlembraPro. |
| **Settings modal** | AlembraPro Settings. Each Alembra version will have its own Settings. |

Controls tagged **Q3**, **Q4**, **Q5**, **Q8**, or **Q18** depend on open questions in [docs/OutstandingQuestions.md](../docs/OutstandingQuestions.md).

### Keyboard shortcuts

Alembra uses standard VS Code keys. The full list, with descriptions, is in the app under **Settings > Keyboard Shortcuts** (or `Ctrl+K Ctrl+S`) and in [docs/UX_Layout.md](../docs/UX_Layout.md#keyboard-shortcuts). The most useful:

| Shortcut | Action |
| :--- | :--- |
| `Ctrl+Shift+P` or `F1` | Command palette |
| `Ctrl+P` | Go to conversation |
| `Ctrl+,` | Settings |
| `Ctrl+B` | Show or hide Panel 2 |
| `Ctrl+Enter` | Send the prompt to the Active Roster |
| `Alt+1` … `Alt+9`, `Ctrl+PageDown/PageUp` | Switch response tab |
| `Ctrl+\` | Toggle Tabbed / Split-Grid View |
| `Alt+W` | Mark the current response as a Winner |
| `Ctrl+P`, `Ctrl+Tab`, `Ctrl+Shift+F` | Go to, switch between, and search conversations |
| `Ctrl+0`, `Ctrl+1` | Focus Panel 2, focus Panel 3 (the composer) |
| `Ctrl+=`, `Ctrl+-`, `F11` | Zoom, full screen |

Change any key in **Settings > Keyboard Shortcuts**, or paste your VS Code `keybindings.json` there. New shortcuts go in `lib/keymap/keymap.dart`; see the guidelines in UX_Layout.md. In a Chrome tab, some keys may be taken by the browser (Q22); the command palette always works.

## Code layout

```text
lib/
├── main.dart                 # Wires mock services into the app
├── app.dart                  # MaterialApp, dark theme (the app is dark only)
├── domain/models.dart        # Plain domain model (CoreLexicon vocabulary)
├── data/
│   ├── repositories.dart     # Interfaces: Gateway, stores, training, memory, config
│   ├── firestore_schema.dart # Firestore documents for configuration (docs/FirestoreSchema.md)
│   └── mock/                 # Mock implementations, sample data, in-memory mock Firestore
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
    ├── about_dialog.dart     # About Alembra modal and share links
    ├── command_palette.dart
    └── views/                # Panel 2 + Panel 3 per view
```

The UI depends only on the interfaces in `lib/data/repositories.dart`. Replacing the mocks with real Gateway and Firestore implementations needs no UI changes.

All configuration data (the Model Inventory and settings) goes through `MockFirestore`, an in-memory store holding the same documents the real Firestore will ([docs/FirestoreSchema.md](../docs/FirestoreSchema.md)). Changes last until the page is reloaded or the app restarts.

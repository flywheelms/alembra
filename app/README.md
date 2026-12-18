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

Or use the launcher script. It works from any directory; the paths below are relative to the repository root:

```bash
bin/alembra.sh           # Ubuntu desktop
bin/alembra.sh -web      # Web browser (Chrome)
bin/alembra.sh --help    # Usage
```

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
| **Panel 1 — Activity Bar** | Roster, Consultation, Dataset, Training, Memory; Settings at the bottom. Clicking the active glyph hides Panel 2. |
| **Panel 2 — List** | Model Roster grouped by source; Prompt History as a conversation tree; Preference Pairs with search and filters; checkpoints; memory sources; steward queue. Drag the divider to resize. |
| **Panel 3 — Details** | Per-model settings and governance; response tabs or Split-Grid View with simulated streaming, Winner marking, and "none acceptable"; Active Roster button row; prompt composer; dataset curation; training with a simulated loss curve and Eval Gate; Long-Term Memory and Re-Hydration; redaction preview for Data Stewards. |
| **Panel 4 — Status Bar** | Alembra version drop-down (first item), Gateway (click to simulate a disconnect), GPU memory, training, Offline Lock, Blind Mode, session cost, approved pairs. |
| **Version drop-down** | Defaults to **AlembraPro**. **AlembraTeam** and **AlembraEnterprise** open a Product Roadmap dialog explaining the version; after OK the app stays on AlembraPro. |
| **Settings modal** | AlembraPro Settings. Each Alembra version will have its own Settings. |

Controls tagged **Q3**, **Q4**, **Q5**, **Q8**, or **Q18** depend on open questions in [docs/OutstandingQuestions.md](../docs/OutstandingQuestions.md).

### Keyboard shortcuts

| Shortcut | Action |
| :--- | :--- |
| `Ctrl+Enter` | Send the prompt to the Active Roster |
| `Alt+1` … `Alt+9` | Switch response tab |
| `Alt+W` | Mark the current response as a Winner |
| `Ctrl+Shift+P` or `F1` | Command palette |
| `Ctrl+B` | Show or hide Panel 2 |

In Chrome, some `Alt` shortcuts may be captured by the browser (Q22).

## Code layout

```text
lib/
├── main.dart                 # Wires mock services into the app
├── app.dart                  # MaterialApp, theme
├── domain/models.dart        # Plain domain model (CoreLexicon vocabulary)
├── data/
│   ├── repositories.dart     # Interfaces: Gateway, stores, training, memory, config
│   └── mock/                 # Mock implementations and sample data
├── state/app_state.dart      # ChangeNotifier holding all client state
└── ui/
    ├── workbench.dart        # Panels 1–4, shortcuts, responsive layout
    ├── activity_bar.dart     # Panel 1
    ├── status_bar.dart       # Panel 4
    ├── settings_dialog.dart  # Settings modal
    ├── command_palette.dart
    └── views/                # Panel 2 + Panel 3 per view
```

The UI depends only on the interfaces in `lib/data/repositories.dart`. Replacing the mocks with real Gateway and Firestore implementations needs no UI changes.

# Alembra — UX Layout

The Alembra client UX is loosely based on the **VS Code** workbench layout. The pattern is familiar to Alembra's audience, works with the keyboard, and fits the same Flutter codebase on desktop and in a web browser.

Status: **draft**. The panel structure and the decisions below are agreed. Detailed visual design for Panels 2 and 3 comes later. Items marked *Proposed* are still open; see the UX Layout section of [OutstandingQuestions.md](OutstandingQuestions.md).

---

## Panel Structure

```text
┌────┬──────────────────┬──────────────────────────────────────────┐
│ P1 │        P2        │                    P3                    │
│    │                  │                                          │
│ ⚇  │  List            │  Consultation view:                      │
│ 💬 │  (LLMs, or       │  ┌ [Model A] [Model B] [Model C] ┐ tabs  │
│ 🗂  │   conversation   │  │                               │       │
│ 🏋  │   tree)          │  │  response                     │       │
│ 🧠 │                  │  │                               │       │
│    │                  │  └───────────────────────────────┘       │
│    │                  │  ( A ✓ ) ( B ✓ ) ( C ✓ ) ( D )  Active   │
│ 👤 │                  │  ┌───────────────────────────────┐ Roster│
│ ⚙  │                  │  │ prompt composer               │       │
│    │                  │  └───────────────────────────────┘       │
├────┴──────────────────┴──────────────────────────────────────────┤
│ P4 Status Bar: AlembraPro ▾ │ Gateway ● │ GPU 14/24 GB │ $0.04   │
└──────────────────────────────────────────────────────────────────┘
```

Glyphs shown are placeholders; final glyphs are not yet chosen.

### Panel 1 — Activity Bar

A narrow vertical bar of glyphs that selects the active view. VS Code puts global items at the bottom of the bar; Alembra does the same.

| Glyph | View | Release | Panels 2 and 3 show |
| :--- | :--- | :--- | :--- |
| Roster | **Model Roster** | 27.1 | Panel 2: list of LLMs. Panel 3: details and per-model settings of the selected LLM. |
| Consultation | **Roster Consultation** | 27.1 | Panel 2: Prompt History as a conversation tree. Panel 3: the selected turn's responses, the Active Roster button row, and the prompt composer. |
| Dataset | **Dataset review & curation** (EP-005) | 27.1 | Detailed UX later. |
| Training | **Training** (EP-006 – EP-008) | 27.2 | Detailed UX later. |
| Memory | **Long-Term Memory** (EP-009, EP-010) | 27.3 | Detailed UX later. |
| Stewardship | **Data Steward review** (EP-013, AlembraEnterprise only) | 27.4 | Detailed UX later. |
| *(bottom)* Account | **Account** (AlembraTeam) | 27.4 | Detailed UX later. |
| *(bottom)* Settings | **Settings** | 27.1 | Opens its own **modal window**; does not use Panels 2 or 3. |

A view's glyph appears only once that view ships, and only in configurations where it applies. For example, Training is hidden in AlembraTeam and Stewardship appears only for Data Stewards. The final order of glyphs is still open (Q16).

### Panel 2 — List

- **Roster view:** the list of LLMs in the Model Roster.
- **Consultation view:** **Prompt History as a tree of conversations.** Each conversation expands to its turns; selecting a turn shows it in Panel 3. How a turn's history carries into the next turn depends on Q4.

### Panel 3 — Details

**Roster view:** details of the selected LLM, including its **per-model settings**: temperature, context window, system prompt, and the BYOM Governance toggle (training-eligible vs. RAG-only). This is where models are added and configured.

**Consultation view**, from top to bottom:

1. **Response area:** one tab per Active Roster model in the **Tabbed View** (the default for 3+ models), or split side by side in the **Split-Grid View**.
2. **Active Roster button row:** one on/off button per Model Roster entry, for choosing which models receive the next prompt without leaving the Consultation view.
3. **Prompt composer:** pinned to the bottom of Panel 3, chat-style.

### Panel 4 — Status Bar

A thin bar across the bottom of the window, as in VS Code, showing at a glance:

- **Alembra version drop-down** (always the first item; see below)
- Gateway connection state
- GPU memory in use (AlembraPro)
- Training progress (AlembraPro)
- Offline Lock state
- Blind Mode state
- Running cost of the current Consultation

#### Alembra version drop-down

The first status bar item names the running version and opens a drop-down of **AlembraPro**, **AlembraTeam**, and **AlembraEnterprise**. It defaults to AlembraPro.

AlembraPro is fully implemented before the other versions. Until then, choosing AlembraTeam or AlembraEnterprise opens a dialog that says the version is not implemented yet and is on the Product Roadmap (Release 27.4). The dialog explains the version's features and benefits. Closing it with OK leaves the status bar and the app unchanged, still on AlembraPro.

Once implemented, the drop-down switches versions directly. Each version has its own Settings, so the user can move between them as needed.

### Settings

Settings opens in its own modal window and does not use Panels 2 or 3. It holds **app-wide settings only**: Gateway URL, theme, and account. Each Alembra version has **its own Settings**; the modal shows the Settings of the version chosen in the status bar drop-down. Per-model settings live in the Roster view (Panel 3).

**API keys** may be entered in Settings, but they are sent to the Gateway and stored only there, never in Firestore or the client.

Whether Settings should stay a modal or become a view is still open (Q18).

---

## Mapping to Existing Product Concepts

VS Code's editor area already supports tabs and side-by-side split groups, which map directly onto the Roster Consultation views in EP-003:

| Alembra concept | VS Code analogue |
| :--- | :--- |
| One response per Active Roster model | One editor tab per response |
| **Tabbed View** (default for 3+ models) | Tabs in a single editor group |
| **Split-Grid View** | Split editor groups |
| Active Roster button row + prompt composer | Chat input pinned below the editor |
| Prompt History conversation tree | Explorer tree |
| Status Bar | Status Bar |

---

## Proposed Refinements

Still open. Each has a matching question in [OutstandingQuestions.md](OutstandingQuestions.md).

1. **Winner and Blind Mode markers on response tabs:** a ★ on Winner tabs, and A/B/C labels in place of model names in Blind Mode. *(Q19)*
2. **Command palette** (`Ctrl+Shift+P` or `F1`) for keyboard-first navigation. *(Q20)*
3. **Responsive collapse:** on narrow browser windows, Panel 2 collapses while Panel 1 stays visible. *(Q21)*

---

## Web and Keyboard Constraints

Chrome and Linux desktop are the primary tested targets (see [TechnologyStack.md](TechnologyStack.md)).

- **Browser-reserved shortcuts:** Chrome claims many shortcuts, and some cannot be overridden by a page in a normal browser tab. Avoid `Ctrl+K` (search) and `Ctrl+W` (close tab). Check `Alt+1..N`, which may switch browser tabs in Chrome on Linux. An installed PWA window can usually capture more shortcuts than a browser tab. *(Q22)*
- **Same layout everywhere:** desktop and web use the same layout; only the shortcut set may differ if browser conflicts cannot be avoided.

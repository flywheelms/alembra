# Alembra — UX Layout

The Alembra client UX is loosely based on the **VS Code** workbench layout. The pattern is familiar to Alembra's audience, works with the keyboard, and fits the same Flutter codebase on desktop and in a web browser.

Status: **draft**. The panel structure and the decisions below are agreed. Detailed visual design for Panels 2 and 3 comes later. Items marked *Proposed* are still open; they have matching open questions (Q-numbers).

---

## Panel Structure

```text
┌────┬──────────────────┬──────────────────────────────────────────┐
│ P1 │        P2        │                    P3                    │
│    │                  │                                          │
│ ⚇  │  List            │  Consultation view:                      │
│ 💬 │  (LLMs, or       │  [A][B][C][Consultation][Refinement]     │
│ 🗂  │   conversation   │  ┌───────────────────────────────┐       │
│ 🏋  │   tree)          │  │                               │       │
│ 🧠 │                  │  │  response                     │       │
│    │                  │  └───────────────────────────────┘       │
│    │                  │  ( A ✓ ) ( B ✓ ) ( C ✓ ) ( D )  Active   │
│ 👤 │                  │  ┌───────────────────────────────┐ Roster│
│ ⚙  │                  │  │ prompt composer               │       │
│    │                  │  └───────────────────────────────┘       │
├────┴──────────────────┴──────────────────────────────────────────┤
│ P4 Status Bar: Alembra │ Gateway ● │ GPU 14 / 24 GB │ $0.04      │
└──────────────────────────────────────────────────────────────────┘
```

Glyphs shown are placeholders; final glyphs are not yet chosen.

### Panel 1 — Activity Bar

A narrow vertical bar of glyphs that selects the active view. The active view's glyph is highlighted in Memory Amber: an amber icon, an amber bar on its left edge and a faint amber fill. VS Code puts global items at the bottom of the bar; Alembra does the same. The Alembra logo sits at the top and opens About Alembra. Clicking the glyph of the view already shown hides Panel 2, giving Panel 3 the room, and clicking it again shows Panel 2, as in VS Code; pressing that view's shortcut again does the same. Each glyph's tooltip names its view and release on the first line and its shortcut on the second, such as *Model Inventory · Release 27.1* over *Ctrl+Shift+M*.

| Glyph | View | Release | Panels 2 and 3 show |
| :--- | :--- | :--- | :--- |
| *(top)* Alembra logo | **About Alembra** | 27.1 | Opens a **modal window**: *The Knowledge Distillation & Refinement Environment*, the tagline, version, four key benefits, and share buttons (email, text message, LinkedIn, copy link). Also the command **Help: About Alembra**. |
| Roster | **Model Inventory** | 27.1 | Panel 2: list of LLMs, with a Roster column of checkboxes and a Manage button per category; its header opens the Distillation Configuration view. Panel 3: details and per-model settings of the selected LLM, or a category's management page. |
| Consultation | **Roster Consultation** | 27.1 | Panel 2: **Consultations** as a conversation tree. Panel 3: the selected turn's responses, the Active Roster button row, and the prompt composer. |
| Distillation | **Distillation Configuration** (D70) | 27.1 | Panel 2: the configuration's version (with every saved version, compare and restore) and a row for each section, C1–C9, in three groups, then *Assembled prompt*. Panel 3: the editor for the selected section. See below. |
| Dataset | **Dataset review & curation** (EP-005) | 27.1 | **Panel 2 lists one dataset per consultation** with turns, including consultations deleted from the Consultations view with their data kept, marked *Deleted from Consultations* (D82: all training data is visible here until it is deleted here), by its last turn, newest first, with a count line above it, *N of M Consultations*: how many it lists, as the search narrows them, of all the consultations with turns (the approved and total Preference Pair counts stay in the status bar's **Approved pairs**); its search is two rows (D83): a **Search:** drop-down picks what it matches, **Description**, **Tags**, **Description & Tags** (the default), **Import Source** (the name or email of whoever shared an imported consultation, D80), **Prompts** (its turns' prompts) or **All** (any of these), and below it the search field, whose hint follows the choice; matching ignores case. Its header's **Export JSONL** saves the consultations Panel 2 lists, as the search narrows them, as one JSONL file, one consultation per line in the capture format (tags, turns, responses, Distillations with their model and configuration version, Refinements; sample responses left out), named `alembra-consultations-<date>-<time>.jsonl`: a browser download on the web, a file in the Downloads folder on the desktop. It keeps or shares a collection of consultations (EP-016). **Panel 3 shows the selected consultation's dataset:** its **Tags** first, the main thing done here (each tag a chip that can be deleted; a field adds one with Enter; tags other consultations use are offered as chips; tags are trimmed, single-spaced and lower case), then its data **by turn**: the prompt, each model's response, the Distillation (headed with the model that wrote it and the Distillation Configuration version it used, such as *Distillation · Mistral Small · Configuration 1.0*), the Refinement and the turn's Preference Pairs (each with **Approve**, **Exclude** and delete, and marked as from the Refinement or the Distillation; **Approve all**, right of the heading, approves every pair of the turn and is disabled once all are approved). Rebuilt pairs keep their review when their content is unchanged; a pair whose content changed, such as after an edited Refinement, starts pending (D87). Each turn has **Delete turn**, which asks first and deletes the turn with all its data on every device, so the consultation no longer shows it. The header has **Open consultation** (disabled, with a note in Panel 3, for a consultation deleted from the Consultations view), which opens it in the Consultation view and switches Panel 2 to the tab that lists it (Active, Pinned or Archived), so Panel 3 shows it; **Delete**, right of it, which asks first and deletes the consultation with all its data on every device (Google Drive's Trash keeps it for 30 days unless **Skip the Trash** is on, D72), warning that it also leaves the Consultations view, naming the tab that lists it; and **Export JSONL**, the same as Panel 2's but for this consultation alone, named `alembra-consultation-<description>-<date>-<time>.jsonl`. Opened from Consultation Panel 3's **Dataset** button, Panel 2's search is set to **Description**, holds the consultation's description and lists only that consultation; editing the search lists every match again. Tags will also be searched in Consultation Panel 2 and, later, Training Panel 2. |
| Training | **Training Pipelines** (EP-006 – EP-008, D84) | 27.2 | A **Training Pipeline** is the specification for the continuous or periodic training of one model; there is one per trained model. A model gets one when its training is set to **Continuous** or **Periodic** in the Models view (which then offers **Open its Training Pipeline**). **Panel 2 lists the models being trained, by location** under the same headings as Models Panel 1 (Personal, On Device and Shared Knowledge Cloud), without Frontier Models, which are never trained; a location with none says so. Right of each model's name is its training glyph: ∞ for Continuous, a repeating calendar for Periodic. **Panel 3 is the selected model's pipeline:** the **target model** and its location; the **type of training**, Continuous or Periodic; for Periodic, the **schedule**, set as a Google Calendar recurring event is: a start date and time, then a drop-down of Google Calendar's presets for that day (*Daily*, *Weekly on Monday*, *Monthly on the fourth Monday*, *Annually on December 28*, *Every weekday (Monday to Friday)*) and **Custom…**, which opens Google Calendar's **Custom recurrence** dialog (Repeat every N day, week, month or year; Repeat on, as weekday circles, for weeks; the monthly day, *day 28* or *the fourth Monday*; Ends Never, On a date, or After N occurrences); a custom rule is then listed in the drop-down; the **data**: a **Tags:** drop-down of **All** and every tag the data carries, each tag chosen becoming a chip that removes it, with how many approved Preference Pairs not yet trained on, and from how many turns, the next run would train on; training is incremental (D86): the pipeline records every pair it trains on by its content, so a run selects only approved pairs it has not trained on, which includes turns added to an old consultation, pairs approved later on older turns, pairs whose Refinement was edited (once approved again), and consultations that match only after a tag change; a **?** right of the **Data** heading explains this selection; and the **last training run**: its date and time, and the oldest and newest data dates of what it trained on (a pair's data date is when its turn was made or, once refined, when its Refinement was last saved), with the next run for Periodic. The header has **Train now** (**Cancel** while it runs), which trains this model on its data and records the run. Below are the run's phases and loss curve, and the checkpoints with the selected one's **Eval Gate result** (headed *Eval Gate result · v7*, for the checkpoint selected) and rollback; a **?** right of the **Eval Gate result** heading explains it row by row (what the gate is, which checkpoint it shows, base model, trained on, held-out win rate, gate result, rollback, Q8, sample data), and a **?** right of the **Checkpoints** heading opens a dialog explaining them: what a checkpoint is, how a run makes one, the Eval Gate (Q8), the active checkpoint, reading the list, rolling back, and that this release's checkpoints are samples. |
| Memory | **Long-Term Memory** (EP-009, EP-010) | 27.3 | Detailed UX later. Left out of Panel 1 until its implementation begins. |
| Stewardship | **Data Steward review** (EP-013, Shared Knowledge Cloud; scope depends on Q35) | 27.4 | Detailed UX later. |
| *(bottom)* Account | **Account**: Knowledge Cloud connections and Shared Knowledge Cloud membership | 27.2 | Detailed UX later. Below **Google Drive**, a **Firestore** section (D75) shows whether settings and the Model Inventory are syncing with Firestore in the user's Google Cloud project, a field for the project ID with **Save**, enabled only once the field differs from the saved ID (spaces at either end aside), **Allow access** when sign-in lacks the `datastore` scope or the token has run out (one click on it, or on the Google Drive section's, allows both, since one token covers Drive and Firestore), **Try again**, links to the three console pages that turn Firestore on, and **Open in Google Cloud** once connected. When signed in and Firestore needs the user (no project ID, access not allowed, not set up in the project, or failing), a banner across the top of the workbench says so, with **Open Account**, which opens this view, and a close button; it is hidden in the Account view, and once dismissed it stays hidden until a different problem arises. Offline and Offline Lock do not show it, since syncing resumes by itself. On the web, when the token has run out, a **Re-authorize** banner takes its place: it explains that, for security, Google requires web apps to re-authorize the sign-in token about every hour, and its **Re-authorize** button renews the token and reconnects Drive and Firestore in one click; the Account view's Google Drive and Firestore sections give the same explanation and label their button **Re-authorize** (desktop renews silently and never shows it). Then a **Data protection** section holds the settings that tighten data handling, each off by default and each with text that says what it means in either position: **Skip the Trash when deleting** (D72; off, a consultation deleted with its data stays in Drive's Trash for 30 days and can be recovered; on, it is deleted at once and cannot be recovered from the Trash) and **Erase this device's copy when signing out** (D74; off, the device keeps its copy so signing in again opens it at once; on, signing out erases it and signing in again downloads it from Drive, and the sign-out dialog says so). |
| *(bottom)* Settings | **Settings** | 27.1 | Opens its own **modal window**; does not use Panels 2 or 3. |

A view's glyph appears only once that view ships, and only when the user's configured model categories make it useful. For example, Training appears once the user has a Personal or Shared Knowledge Cloud, and Stewardship appears only for Data Stewards. The final order of glyphs is still open (Q16).

### Panel 2 — List

- **Model Inventory view:** every LLM in the Model Inventory, grouped by model category (Frontier Models, On Device Knowledge Cloud, Personal Knowledge Cloud, Shared Knowledge Cloud), with its connection status and a **Roster** column of checkboxes. The column is labeled once, in italics, on the first section header; the section rules stop short of it.
  - **Managing a category (D33):** the panel header has no add button; its one action opens the **Distillation Configuration** view (D70). Each category's section header keeps its category icon (with the color, it is how the category is recognized, here and on the Model Roster chips) and ends with a **Manage** button (a "tune" icon), which opens that category's management page in Panel 3. Every category is always shown; an empty one shows one muted line that opens its management page (for example, *Join a Shared Knowledge Cloud*). An empty On Device Knowledge Cloud section shows a second line, *Run the Local Device Doctor*.
  - **Device readiness (step A3):** while this device cannot run On Device models (the Local Model Gateway is not reachable, or Ollama is not running), the On Device section starts with one line naming the problem, with its shape, **Start Ollama** when Ollama is stopped, and **Open the Local Device Doctor**, which opens the Doctor at that check and highlights it. This device's On Device models are then offline.
  - **On Device sizes:** an On Device model's second line shows its size on disk and the GPU memory it needs at its context window, such as *5.4 GB · 7.0 GB GPU memory*, instead of the provider. On the management page the line reads *Ollama · Q4_0 · 5.4 GB · 7.0 GB GPU memory*. Neither says whether the model is loaded now: that changes by the minute and is shown where it can be acted on, in the status bar and the model's details.
  - **Not on this device (D42):** an On Device model whose weights are on another of the user's machines is offline here, and its second line reads *Not on this device · laptop*. Its details start with **Install here**, which pulls it and adds an entry for this device with the same settings; the other device's entry stays. A model recorded before devices were (step A1) belongs to the first device whose Ollama has it: that device records itself on the entry, and another device that has the same model adds an entry of its own. Each management page is also a command palette entry (`Model Inventory: Manage … models`).
  - **Training indicator (D36):** a Knowledge Cloud model being trained shows a monochrome glyph after its name: an infinity sign (∞) for **Continuous** training, a repeating calendar for **Batch** training; its tooltip names the mode and schedule. A model that is not training shows nothing. Panel 2 starts wide enough to show every category name in full beside its Manage button (at least 300 px, measured in the app's font); dragging its edge still resizes it.
- **Consultation view:** **Consultations, a tree of conversations,** with three vertical tabs on its right edge (D52): **Active** (every consultation neither pinned nor archived), **Pinned** and **Archived**, each consultation on exactly one of them (D59). **Active and Archived are always listed by the date and time of each consultation's last turn, newest first** (a consultation with no turns yet by when it was started), so a new turn moves it to the top and renaming or archiving does not; they cannot be reordered by hand. **Only Pinned can be reordered:** each pinned row has a drag handle at its start (tooltip *Drag to reorder*), and the order is saved with each consultation as a fractional order key (`pinnedOrder`; a move writes only the moved pin's key, so reorders on two devices merge), so it is the same in the next session and on every device; a newly pinned consultation goes to the end, and a new turn does not move a pinned one (D77); when Panel 2 has focus, `Ctrl+PageDown` / `Ctrl+PageUp` and `Ctrl+Alt+1` to `3` switch them (D55). **Panel 3 shows the selected consultation only while the tab shown lists it:** on another tab, or once the selected one is pinned, archived or deleted from the tab, Panel 3 is blank except for *No consultation selected. Choose one in the list, or start a new one.* and a **New consultation** button (on Archived only *No consultation selected. Choose one in the list.*, with no button), with no composer to send from; going back to the tab that lists it shows it again. The app opens on the first consultation Active lists. Each row has **Pin** or **Unpin**, then **Delete**, then **Archive** (archived rows: **Restore**, then **Delete**); it shows no turn count. **Delete** asks first (D71): by default it deletes the consultation from Alembra's lists on every device and keeps its data (turns, Refinements and Preference Pairs stay and still count as training data); checking **Also delete its data** deletes the data too, on every device, which cannot be undone in Alembra; its data is erased from this device at once and from the user's other devices when they next sync (D73), and the dialog says so and the consultation's Drive folder goes to Drive's Trash, where it can be recovered for 30 days, or, with **Skip the Trash when deleting** on, that it cannot be recovered (D72). A consultation with no turns yet has nothing to keep, so it cannot be pinned or archived and shows neither button; **Delete** simply drops it. Each conversation expands to its turns; selecting a turn shows it in Panel 3. Each turn carries its Refinement, or else its Distillation, into the next turn (D51). **Consultations are started only from Active or Pinned:** on Archived the header has no **New conversation** button, Panel 3 offers none, and `Ctrl+N` does nothing; a consultation started from Pinned is pinned at the end of Pinned and stays there, in later sessions and on every device, never appearing in Active; one started from Active, or with `Ctrl+N` from another view, opens in Active. The panel header has **Import** (the Consultation icon's two speech bubbles with an arrow entering them, a custom icon after the standard "file with an arrow entering it") beside **New conversation**: for now it opens a dialog saying that importing a consultation is not yet implemented and explaining its use cases; an imported consultation will be treated like one of the user's own, marked with who shared it, open to new turns, tag changes and training (EP-016, D66, D80; open details Q46).

### Panel 3 — Details

**Roster view:** details of the selected LLM, including its **per-model settings**: temperature, context window, system prompt, its **Training Mode** (Knowledge Cloud models only: Not training, Continuous, or Batch with a schedule; D36), the BYOM Governance toggle (training-eligible vs. RAG-only), and a **Remove from Model Inventory** button (with a confirmation).

**On Device model details (steps A5–A12):** an editable display name (unique in the Model Inventory), the exact Ollama name, **Keep loaded when idle** (Ollama `keep_alive`), and the estimated GPU memory at the chosen context window, with its fit badge. **Load now** or **Unload now** shows whether the model is in GPU memory; **Load now** keeps it loaded as long as **Keep loaded when idle** says. **Test connection** runs the smoke test too, and **Test results** show it, with the time of the test; **Test** in **Test results** loads the model if needed, runs it, and leaves the model loaded as **Keep loaded when idle** says. After a download the details offer **Add to the Model Roster** and **Add to the Active Roster**, or **Test again** when the smoke test fails. Under BYOM Governance the model's license, and a reminder of what it allows for training, with a warning when its terms limit training or use. A model whose weights were deleted outside Alembra shows *Not in Ollama on this device*, with **Download again**. **Remove from Model Inventory** deletes its weights from Ollama too, after asking, with the disk space that frees (see [HuggingFace_Integration.md](HuggingFace_Integration.md#download--roster-activation-ux)).

**Category management pages (D33):** each category needs different information, so each has its own page. Every page lists the category's models (each opens its details or can be removed) above a category-specific way to add one:

| Category | Adding a model |
| :--- | :--- |
| **Frontier Models** | Choose a provider and enter its model name. The provider's API key stays on the Gateway, never in the app. New Frontier Models start as RAG-only (Q5). |
| **On Device Knowledge Cloud** | **Add model** opens the **Add On Device Knowledge Cloud model** dialog: **Recommended** models with fit badges (leaving out those too large for the GPU and those already in the Model Inventory), **Search Hugging Face** (GGUF only, with a quantization picker), and **Ollama library** (a tag with suggestions); pull progress appears on the page. Under **GPU memory** it lists the GPU's memory and what this device's On Device Knowledge Cloud models would use if all were loaded at once (an estimate), so the user can see whether they fit: *25.7 GB total VRAM* and *24.3 GB would be used if all On Device Knowledge Cloud models were loaded at once* (on Apple silicon, *usable shared memory*; without a GPU, *No GPU: models run in system memory*); **Run Local Device Doctor**. While the device is not ready, the same one-line notice as the Model Inventory's appears at the top, and Add model is disabled. Under Offline Lock every tab shows a banner instead. The app reaches Ollama through the Local Model Gateway on the user's machine (D41). |
| **Personal Knowledge Cloud** | Connect an existing Knowledge Cloud LLM, or deploy a Knowledge Cloud into Google Cloud. |
| **Shared Knowledge Cloud** | Join with an invite code; Data Stewards also manage members (Q35). |

The details of each page are open (Q41).

**Distillation Configuration (D67, D70):** any model can be the Distillation Model, so how a turn is distilled is set once and applies to whichever model distills the turn. The configuration has its own Panel 1 view (see *Distillation Configuration view* below), which replaced the Model Inventory's earlier settings page; the Model Inventory header's Distillation glyph opens it.

**Local Device Doctor:** checks that this machine can run On Device Knowledge Cloud models, in Panel 3 of the Roster view. It opens from the On Device management page, from the empty On Device section, from the GPU memory status dialog, and from the command palette (`Model Inventory: Run Local Device Doctor`), and runs every check when it opens.

* **Checks, in order:** the **Local Model Gateway** (checked by the app itself, first, because every other check runs through it), operating system and CPU, GPU and memory, disk space, Ollama, the Hugging Face Hub (skipped under Offline Lock), the optional Hugging Face token, and Ollama's key for private repositories. While the Local Model Gateway is not reachable, every other check is skipped and says why.
* **Each check** shows its status shape (D40: ● pass, ▲ warning, ■ problem, ○ skipped), its name, what was measured, what it means, and **Re-check**. A summary line above them counts problems and warnings. **Run again** in the header runs them all.
* **Fixes** appear under a check that needs one, and never run a shell command silently. The Local Model Gateway does what it owns (**Start Ollama**, and **Update to Ollama** after the user confirms); everything else is a command to copy, with a link to the official docs:
  * Local Model Gateway not reachable: on **desktop**, **Start Local Model Gateway** (the app starts its bundled copy); on the **web**, which cannot start programs, how to install it once (one command on Linux and macOS, another in PowerShell on Windows), with a link to the install page. A Local Model Gateway of another release than the app is a warning, with the same install steps to update it. If Chrome refused alembra.org access to a local address, the steps to allow it. With no URL set, **Open Settings**.
  * Ollama not running: **Start Ollama**, the command for a system service, and how to install or update Ollama. Ollama exposed to the network: how to bind it to `127.0.0.1`. A newer Ollama release, whatever the status: **Update to Ollama {version}** and its release notes. After a confirmation (On Device responses in progress stop; models and settings are kept), the Local Model Gateway downloads the release while Ollama keeps running, then stops Ollama, installs the release (the computer may ask for the user's password) and starts it again, with each step and the download's progress in the row. It waits while model downloads run. If the update does not finish, Ollama is back on its old version and running, and the row says why, with **Try again**, the Linux installer command and the download page. Under Offline Lock the Doctor does not look for updates and says so.
  * An old GPU driver, or none: the driver command and Ollama's GPU guide. Little disk space: how to move the model folder (`OLLAMA_MODELS`).
  * **Set token** (or **Change token**): the token is validated with Hugging Face and kept only by the Local Model Gateway (D45). **Create a token** opens a short guide: open Hugging Face in the browser (its new-token page, with Read chosen) and sign in, create a Read token named *Alembra*, copy it, then **Set token**, which closes the guide and opens the token dialog. Then **Copy public key** with a link to Hugging Face's SSH keys.
* In this preview, a **Simulate** button (a flask) switches between the web and desktop versions and makes each check report any result, so every state can be reviewed.

**Distillation Configuration view (D70):** the Distillation Configuration is complex and will be reviewed and improved often, so it has its own view, laid out like VS Code's Explorer and editor. It opens from its Panel 1 glyph, directly below Consultation (`Ctrl+Shift+G`), from the Model Inventory header, from the Distillation glyph in a turn's Distillation tab (at the version that turn used), and from the command palette. The full design is in the [configuration specification](../SDLC/1-ProductManagement/DistillationModelConfigurationDialog.md#10-the-distillation-configuration-view-d70).

* **Panel 2:** a header with **Save** (`Ctrl+S`) and **Discard**; the **version block** (the version shown, such as *2.3 · Latest · saved 26 Dec*; a **Version** drop-down of every saved version, where an older one opens read-only with **Restore this version**; **Compare…**; **Raise major version**; unsaved-changes count); then **a row for each section**, grouped as **Profile & Scope** (C1), **Prompt Specification** (C2–C8) and **Runtime & Safeguards** (C9). Each row shows *Default*, *Customized* or *Changed since …*, a dot for unsaved changes, and ▲ for a problem its check found. Below them: **Assembled prompt**, and the proposed **Try on a turn** (Q47).
* **Panel 3:** the selected section's editor: its purpose (collapsed), a Markdown editor or controls, **Reset section to default** and **Compare with…**.
* **Saving:** edits to any number of sections form one draft, kept on this device until saved or discarded. **Save** makes one new version of the whole configuration. Every version is kept (D69).

**Consultation view**, from top to bottom:

0. **Heading: the consultation's description.** The heading shows the description like any panel heading, or *New consultation* until one is given, with a pencil immediately to its right. The pencil, or clicking the text, turns it into a text box (with the hint *New consultation* when empty); Enter or clicking away saves what was typed, and Escape leaves it unchanged. If a prompt is sent before a description is given, the prompt's opening words become the description. Panel 2 lists a consultation without one as *New consultation*. The heading's actions are **Share** (the three-node share glyph, as on Android and the web), then **Dataset** (the Dataset view's glyph), which opens the Dataset view on this consultation's dataset to review it and edit its tags (D79; disabled until the consultation has a turn), the Blind Mode toggle, and the Tabbed and Split-Grid View switch. **Share** opens a dialog saying that sharing a consultation is not yet implemented and explaining its use cases: sharing knowledge you have distilled, so associates can learn from it, refine it and train their own models with it; passing the ball on a hard problem, a second opinion, a hand-off, and a saved copy (EP-016, D66; open details Q46). Both dialogs are also command palette entries (`Consultation: Share`, `Consultation: Import`).
1. **Response area (the Consultation panel):** three **vertical tabs** run down its right edge, **Models**, **Distillation** and **Refinement**, so the models are kept apart from the Distillation and the Refinement (D38). When Panel 3 has focus, `Ctrl+PageDown` / `Ctrl+PageUp` and `Ctrl+Alt+1` to `3` switch them, as in Panel 2 (D55). A newly submitted prompt opens on **Models**; Models reopens on the Model tab last shown. **The tab icons show how far the turn has got,** white before a step starts, Memory Amber while it works, and green once it is complete: each **Model tab's** dot is white while its model waits its turn, amber while the model writes, and green when its response is complete (a failed response shows a square in the error color); the **Models** icon turns amber when the first model starts and green once no model is still working and at least one answered; the **Distillation** icon turns amber when the Models icon turns green, and green when the Distillation is complete. The **Refinement** tab has no state: it is the user's and can always be edited, so its glyph is always the **drop** of the Alembra logo, filled with the logo's two ambers. The same filled drop marks refined turns in Panel 2 and the chosen side of a Preference Pair in the Dataset view, and the outline heads the Refinement tab's *Start from* row.
   * **Models → Model tabs:** one per Active Roster model, in a row of tabs in the **Tabbed View** (the default for 3+ models), or side by side in the **Split-Grid View**, which shows only the models. Choosing either view shows Models. Each Model tab shows that model's streamed response. Its status glyph uses the same monochrome shapes as connection status: a spinner while the response streams, ● when it is complete, ■ if it failed.
   * **Distillation:** the **Turn Distillation** (D68) that the **Distillation Model** writes for the turn: it compares, analyzes and distills the Model tabs' responses, auditing each one, mapping where they agree and disagree, and ending with a standalone **Distilled Response**, which the tab shows first, with the audit in collapsible sections below ([DistillationModelConfigurationDialog.md](../SDLC/1-ProductManagement/DistillationModelConfigurationDialog.md); the current build still shows the earlier five sections). It never names a best answer (D46). The responses are always blind to the Distillation Model; Blind Mode only changes what the user sees (D69). Without a saved Refinement, its Distilled Response is the turn's training material, unless a RAG-only model, such as a Frontier Model, wrote it (D81). **Any model can be the Distillation Model (D67).** The tab's header has two drop-downs (D69). The first picks the model for this turn from every model in the Model Inventory whose health is a solid circle (●, healthy); Offline Lock leaves only On Device models. A new turn starts with the last model used in any consultation; out of the box, with the first model in the Model Inventory (or the first healthy one after it). The second picks the **configuration version**, with **Latest** pre-selected, from every saved version. Picking another model or version for a turn already distilled distills it again with them. The turn records the model and the actual configuration version, as part of the consultation's history; a model no longer healthy still shows, as *unavailable*, for the turns it distilled. The header also shows the number of responses, the configuration version, and the Distillation glyph, which opens the Distillation Configuration view at the version this turn used.
   * **Refinement:** where the user writes their own answer, refined with their own knowledge and judgment. It starts empty; **Start from** copies in the Distillation or a finished response to build on, or the user writes from scratch. A saved Refinement becomes the turn's training material in place of the Distillation (D81), and for now it qualifies unless it is identical to a response or to the Distillation (D48). Saving pairs it against every response that finished (D47); **Discard** removes it and its Preference Pairs.

   When the Distillation Model runs is open (Q38). There is no highlighting feature (D88).
2. **Distillation Model and Configuration** (one line above the Model Roster): two drop-downs that pick the Distillation Model and the configuration version (*Latest* pre-selected) for the next prompt (D67, D69). Its glyph and label open the Distillation Configuration view. A turn's Distillation tab shows what distilled that turn, and can change it for that turn alone.
3. **Model Roster** (the Model Roster bar): one chip per model **checked in the Roster column of the Model Inventory** (unchecked models do not appear). Selecting a chip puts that model in the **Active Roster**, which receives the next prompt, without leaving the Consultation view. So there are two levels: the Roster column decides which models are in the bar, and the bar decides which of them are consulted. Each chip shows the color and icon of the model's category (Frontier Models, Personal Knowledge Cloud, On Device Knowledge Cloud, Shared Knowledge Cloud): a solid fill when selected, a colored outline when not (see [BrandGuidelines.md](BrandGuidelines.md#8-in-the-app)). The row is labeled **Model Roster** (the filled chips already show which models are active), with the Model Inventory glyph to its left; glyph and label are one click target that does the same as the Model Inventory glyph in Panel 1 (it opens the Model Inventory).
4. **Prompt composer:** pinned to the bottom of Panel 3, chat-style.
   * **Voice input (D39):** a microphone inside the right end of the composer turns voice input on. Recognized words go in at the cursor, and the user can keep typing and editing while it listens: words still being recognized update in place, and once the user edits them, only words heard after the edit are added. A ring around the microphone counts down; voice input turns off after **10 seconds** (configurable in Settings: 5–60 seconds), when **Consult** (or `Ctrl+Enter`) sends the prompt, or when the microphone is clicked again. What it heard stays in the prompt.
   * **GPU turns:** when the Active Roster's On Device models need more GPU memory together than the GPU has, one line above the composer says: *These models will take turns on the GPU, so answers will be slower.*
   * **Where the speech is recognized:** on the web, the browser's speech recognition (the Web Speech API), which may send audio to the browser's speech service, so **Offline Lock** turns voice input off. The desktop preview has no speech engine yet and simulates dictation (Q44).

### Connection health

Every model's connection to its provider is checked through the Gateway:

* **When:** on startup (every model), when a model is added to the Model Inventory, when a model is checked into the Model Roster or selected in it (added to the Active Roster), and each time a prompt is submitted (the models it goes to).
* **Status is monochrome.** Each state has its own shape, in the normal text color, never green or red (which would read as Local Emerald and Frontier Coral). Each shape has one meaning everywhere (D40): ● OK, ▲ warning (usable, with a caveat), ■ error (cannot be used), ○ not running or skipped.

| State | Glyph | Can be checked into the bar |
| :--- | :--- | :--- |
| Online | ● solid circle | Yes |
| Unreachable (the provider or route fails) | ■ solid square | No, but a model already in the bar stays there |
| Offline (the model is not running) | ○ empty circle | No, and it leaves the bar |
| Checking | spinner | — |

* **Model Inventory panel:** the glyph before each model shows its state. An unreachable or offline model's second line reads "Unreachable · 2m ago" or "Offline · 2m ago" instead of the provider (or, for an On Device model, its sizes). An offline model's checkbox is disabled. Panel 3 shows the details, the same checkbox as a switch ("In the Model Roster"), and **Test connection**.
* **Checking a model in the panel** runs a connection check first; a model must be reachable to be checked. An unreachable one is refused with a dialog: "The ABC model is unreachable and cannot be added to the Model Roster at this time." Unchecking removes the model from the bar and the Active Roster.
* **Model Roster chips:** a model that becomes unreachable after it was checked stays in the bar, keeps its selection (the user's choice), and gets a ▲ badge after its name in the label's color; the tooltip says what to check. The composer hint counts reachable models: "Consult with your Active Roster (3 of 4 reachable)…".
* **Selecting an unreachable chip** (adding it to the Active Roster) is refused with a dialog: "The ABC model is unreachable and cannot be added to the Active Roster at this time."
* **Consult is disabled** until the prompt has at least 3 characters (spaces at either end do not count; the tooltip says *Type at least 3 characters.*), at least one model selected in the Model Roster is healthy, and so is a Distillation Model; any healthy model can distill, so there is one whenever a selected model is healthy. Its tooltip, and the composer's hint in place of *Consult with your Active Roster…*, say what is missing: *No healthy models are available to consult or distill. Check the Model Inventory.* when no model is healthy at all (so none can distill), *Select at least one model in the Model Roster to consult.*, *None of the models selected in the Model Roster is healthy yet.*, or under Offline Lock, that no On Device model is active. Ctrl+Enter is refused with the same text.
* **Stop** sits above **Consult**, the same width. It is enabled only after **Consult** sends a prompt, and only until that turn's Distillation is complete (green) or has failed; turns sent earlier cannot be stopped. **Stop** (or `Escape`) stops every model still working on the turn, Roster models and the Distillation Model alike, and withdraws the turn on every device (a `turn.removed` record, D76): the Model and Distillation tabs show the previous turn again, or no responses if there was none, and the stopped prompt goes back into the composer, ahead of anything typed since. If the stopped prompt had named the consultation, the name goes with it; a description the user gave stays. The Refinement tab is not a model tab and has nothing to stop.
* **Consult** first checks the models the prompt goes to (the button reads "Checking…"). If some are unreachable, a dialog asks "The ABC model is unreachable. Remove from the Active Roster and continue?" (or "The ABC and XYZ models are unreachable. …"). **Continue** removes them from the Active Roster and sends to the rest; **Cancel** sends nothing. If none is reachable: "No models are reachable. Consultation is not available."
* **Status bar:** "■ 1 model unreachable" while an Active Roster model is unreachable; clicking it opens the Model Inventory.
* A response that fails is never paired with the Refinement: it makes no Preference Pair.
* **A failed On Device response** (step A11) says why on its Model tab in plain words (out of memory, timeout, or a template error), with Ollama's own message below and quick actions: **Lower the context window** and **Choose a smaller quantization** for out of memory, **Run the Local Device Doctor** for a timeout, **Run the smoke test** for a template error.

### Panel 4 — Status Bar

A thin bar across the bottom of the window, as in VS Code, showing at a glance:

- **Alembra** (always the first item; see below)
- Gateway connection state
- GPU memory in use by loaded On Device Knowledge Cloud models, as Ollama reports it, against the local GPU's total (for example **GPU 19.8 / 24 GB**)
- Downloads (only while an On Device model downloads): **Downloading 1 model · 42%**
- Knowledge Cloud training progress
- Unreachable models (only while an Active Roster model is unreachable)
- Offline Lock state
- Blind Mode state
- Running cost of the current Consultation
- Cloud cost (only with a Personal Knowledge Cloud model): this month's Google Cloud cost so far against the cloud budget, **Cloud $30.48 / $80.00**, in red once over the budget (D61)
- Zoom (only when it is not 100%)
- A waiting chord (only after the first key of a two-key shortcut)
- Approved Preference Pairs

#### Alembra

There is one version of Alembra. Every feature is available to every user, and what a user sees depends on the model categories they configure (see [CoreLexicon.md](CoreLexicon.md#model-categories)). The first status bar item is the plain text **Alembra**. It is not a drop-down.

Clicking **Alembra** opens a **Status bar** dialog that lists every status bar item, including those hidden until needed. For each item it shows its current value (or "Not shown now") and explains what the item shows. The bar and the dialogs are built from the same list of items, so they always agree.

#### Status item dialogs (D34)

Every item in the Status bar dialog ends with a `>` glyph and opens that item's own **details dialog**, over the Status bar dialog. **Clicking an item in the status bar opens the same details dialog directly**; no status bar click acts on its own, so nothing changes by accident. Each details dialog shows the item's current value and description, plus whatever management or configuration the item offers:

| Item | Details and settings |
| :--- | :--- |
| Gateway | Connection status, URL, where API keys live; **Change in Settings**; in this preview, simulate a disconnect or reconnect. |
| GPU memory | Each loaded On Device Knowledge Cloud model, with its size, when it unloads if idle, and **Unload**; **Manage On Device Knowledge Cloud models**; **Run Local Device Doctor**. |
| Downloads | Each download, with percent, size, speed, time left and **Cancel** (which asks first). |
| Knowledge Cloud training | Every model being trained, with its Training Mode (each opens its Training Pipeline); progress, the serving checkpoint, approved pairs; **Train now**; open Training Pipelines. The status bar shows how many models are training, or the progress of a run. |
| Unreachable models | Each unreachable Active Roster model, with **Test connection** and **Remove from the Active Roster**; open the Model Inventory. |
| Offline Lock | An on/off switch, and which Active Roster models it blocks. |
| Blind Mode | **Blind Mode for this consultation**, an on/off switch, and **On for every new consultation**, the default a new consultation starts from, off until the user turns it on. Each consultation keeps its own (D53), so revealing one reveals no other. |
| Session cost | This session's cost, and the rate of each paid Active Roster model and of the Distillation Model the next turn will use. |
| Cloud cost | This month's Google Cloud cost so far for the Personal Knowledge Cloud, in red once over the budget; the cloud budget; what is left, or by how much it is exceeded; when it was updated; **Update now**; **Set a budget in Settings**. It is asked for again every 5 minutes and when the window comes back to the front, but not under Offline Lock (D61). |
| Zoom | Zoom out, zoom in, and reset to 100%. |
| Keyboard chord | Show keyboard shortcuts. |
| Approved pairs | Approved and total Preference Pairs; open the Dataset; export approved pairs as JSONL. |

An action that opens a view or another window (for example, open the Dataset) closes the dialogs first.

### Settings

Settings opens in its own modal window and does not use Panels 2 or 3. It holds **app-wide settings only**: Gateway URL, Local Model Gateway URL (D41), the Personal Knowledge Cloud's **cloud budget** (dollars a month, empty for none, with this month's cost so far shown under it, in red once over; D61), Knowledge Cloud connections, behavior, and account. There is no theme setting: the app is dark only. Per-model settings live in the Roster view (Panel 3).

**API keys** may be entered in Settings, but they are sent to the Gateway and stored only there, never in Firestore or the client.

Whether Settings should stay a modal or become a view is still open (Q18).

---

## Mapping to Existing Product Concepts

VS Code's editor area already supports tabs and side-by-side split groups, which map directly onto the Roster Consultation views in EP-003:

| Alembra concept | VS Code analogue |
| :--- | :--- |
| One Model tab per Active Roster model | One editor tab per response |
| Vertical **Models**, **Distillation** and **Refinement** tabs | Activity bar views of a secondary side bar, switching what the area shows |
| **Distillation** (Distillation Model analysis) | A read-only editor, like a diff or preview |
| **Refinement** (the user's Refinement) | An editable editor |
| **Tabbed View** (default for 3+ models) | Tabs in a single editor group |
| **Split-Grid View** | Split editor groups |
| Active Roster button row + prompt composer | Chat input pinned below the editor |
| Consultations conversation tree | Explorer tree |
| Status Bar | Status Bar |

---

## Proposed Improvements

Still open. Each has a matching open question (Q-number).

1. **Responsive collapse:** on narrow browser windows, Panel 2 collapses while Panel 1 stays visible. *(Q21)*

---

## Keyboard Shortcuts

Alembra is built for power users, and many of them already know VS Code. Alembra desktop therefore makes **extensive use of the standard VS Code keyboard shortcuts**. These guidelines apply to the current UX and to **every future view, dialog, and feature**.

### Guidelines

1. **VS Code where it makes sense.** When an Alembra action is like a VS Code action, use VS Code's default key for it (Linux/Windows keymap) and VS Code's command id, as long as that key is a sensible one for Alembra. Examples: `Ctrl+Shift+P` shows all commands, `Ctrl+P` goes to a conversation as Quick Open goes to a file, and `Ctrl+\` splits the responses as Split Editor splits editors.
2. **VS Code does not limit Alembra.** VS Code's keys are a guide, not a restriction: when a key that VS Code uses for something else makes sense for an Alembra action, use it. For example, each Panel 1 view has `Ctrl+Shift` and its own letter (`M` for Model Inventory, `C` for Consultations), with VS Code's view keys kept as second keys where VS Code has a similar view. Alembra-only actions use an `alembra.*` command id.
3. **Everything is in the command palette.** Every shortcut action is also a command palette entry, and the palette shows its current key. The palette is the fallback when a browser takes a key.
4. **Show the key everywhere.** Every tooltip and menu item for an action with a shortcut ends with its current key, as VS Code does: `New conversation (Ctrl+N)`. In Panel 1 and on vertical tabs the key goes on a second line. Hints follow the user's own keys. In a browser, a hint skips a key that Chrome keeps for itself and shows the shortcut's next key: Panel 1 shows `Ctrl+Shift+O` for Consultation and `Ctrl+Shift+R` for Knowledge Cloud Training.
5. **One registry.** All shortcuts are defined in one place in the code ([keymap.dart](../app/lib/keymap/keymap.dart)): the default keys, a short description, and the VS Code command id. Key handling, the command palette, tooltips, and **Settings > Keyboard Shortcuts** all read from it, so the list the user sees is always the list that is implemented.
6. **Definition of done.** A new feature with a keyboard-reachable action is not done until it is in the registry with a description. The workbench handles shortcuts with an exhaustive switch over the registry, so an entry without a handler does not compile. Tests check that Settings and the command palette list every entry, that defaults never collide, and that defaults never take over typing.
7. **Don't hijack typing.** Shortcuts need a modifier key (`Ctrl`, `Alt`, or `Super`), except function keys and `Escape`, so they never steal characters from text fields. The key recorder enforces this. Windows reports AltGr as `Ctrl` with the right `Alt`, so there a `Ctrl+Alt` shortcut takes the left `Alt` only.
8. **Chords as in VS Code.** Two-key chords such as `Ctrl+K Ctrl+S` are supported. After the first key, the status bar shows that Alembra is waiting for the second key; the chord is cancelled after 3 seconds or by any other key.
9. **Users can change any key.** Settings > Keyboard Shortcuts lets users change, add, remove, or reset keys with a key recorder (as in VS Code: press the keys, then Enter; Escape cancels). Changes are saved in Settings (Firestore) in VS Code `keybindings.json` format. A key the user assigns wins over a default that uses the same key, and the list marks keys used twice.
10. **Bring your VS Code keys.** Users can paste their VS Code `keybindings.json`: entries for VS Code commands Alembra also has are applied on top of the defaults, `-command` entries remove a default, and other commands and `when` clauses are skipped. Users can also copy their Alembra changes out as `keybindings.json`.
11. **Mark browser conflicts.** Some keys are kept by Chrome in a browser tab (for example `Ctrl+N`, `Ctrl+Tab`, `Ctrl+PageDown`, and possibly `Alt+1..9`, `Ctrl+2` and `Ctrl+3`). They stay bound for desktop and installed PWA windows, and the Keyboard Shortcuts list marks them so web users know to use the command palette or change the key. *(Q22)*
12. **Same keys on every platform for now.** macOS (`Cmd` in place of `Ctrl`) is best-effort until it becomes a tested target.

### Implemented shortcuts

Settings > Keyboard Shortcuts (or `Ctrl+K Ctrl+S`) shows the current list in the app, with a search box, and is where keys are changed.

| Keys | Action | VS Code equivalent |
| :--- | :--- | :--- |
| `Ctrl+Shift+P`, `F1` | Show all commands (command palette) | Show All Commands |
| `Ctrl+P` | Go to conversation | Go to File (Quick Open) |
| `Ctrl+Tab` | Recent conversations: hold Ctrl, press Tab to move, release to open | Quick Open Previous Recently Used Editor |
| `Ctrl+Shift+F` | Search Consultations (prompts and responses) | Search: Find in Files |
| `Ctrl+Shift+S`, `Ctrl+,` | Open Settings | Open Settings (`Ctrl+,`) |
| `Ctrl+K Ctrl+S` | Show keyboard shortcuts | Keyboard Shortcuts |
| `Ctrl+B` | Show or hide Panel 2 | Toggle Primary Side Bar |
| `Ctrl+2` | Focus Panel 2 | *(Alembra; VS Code's `Ctrl+0`)* |
| `Ctrl+3` | Focus Panel 3 (the prompt composer in Consultation) | *(Alembra; VS Code's `Ctrl+1`)* |
| `Ctrl+Shift+M`, `Ctrl+Shift+X` | Show Model Inventory | Show Extensions (`Ctrl+Shift+X`) |
| `Ctrl+Shift+C`, `Ctrl+Shift+O`, `Ctrl+Shift+E` | Show Consultation (Chrome keeps `Ctrl+Shift+C` for its DevTools; `O` is the second letter of c**O**nsultation) | Show Explorer (`Ctrl+Shift+E`) |
| `Ctrl+Shift+D` | Show Dataset | *(Alembra)* |
| `Ctrl+Shift+G` | Show Distillation Configuration (`D` is Dataset's, and `Ctrl+Shift+L` is VS Code's Select All Occurrences; like Source Control, the view saves and compares versions) | Show Source Control |
| `Ctrl+S` | Save the Distillation Configuration as a new version (in that view only) | Save |
| `Ctrl+Shift+T`, `Ctrl+Shift+R` | Show Training Pipelines (Chrome keeps `Ctrl+Shift+T` to reopen a closed tab; `R` is the second letter of t**R**aining) | *(Alembra)* |
| `Ctrl+Shift+A` | Show Account (Chrome may keep it for its tab search) | *(Alembra)* |
| `Ctrl+N` | New conversation | New Untitled Text File |
| `Ctrl+Enter` | Send prompt | *(Alembra)* |
| `Escape` | Stop (the button above **Consult**) | *(Alembra)* |
| `Alt+1` … `Alt+9` | Show response 1–9 | Open Editor at Index |
| `Ctrl+PageDown` / `Ctrl+PageUp` | Next / previous vertical tab of the panel with focus (Panel 2 when the app opens; then the panel last clicked, or reached with `Ctrl+2`, `Ctrl+3` or a Panel 1 shortcut), wrapping around: Active, Pinned and Archived in Panel 2; Models, Distillation and Refinement in Panel 3 | Open Next / Previous Editor |
| `Ctrl+Alt+1` … `Ctrl+Alt+3` | Show that vertical tab of the panel with focus, counted from the top. On Windows only the left Alt works, so AltGr keeps typing characters such as `@` | *(Alembra)* |
| `Ctrl+\` | Toggle Tabbed / Split-Grid View | Split Editor |
| `Ctrl+=` / `Ctrl+-` | Zoom in / out (10% steps, 50–200%) | Zoom In / Zoom Out |
| `Ctrl+NumPad0` | Reset zoom (the status bar also shows the zoom and resets it on click) | Reset Zoom |
| `F11` | Toggle full screen | Toggle Full Screen |
| `Ctrl+Q` | Quit Alembra (desktop app only; in a browser, close the tab with `Ctrl+W`) | Quit |

**Ctrl and a panel's number focuses it:** `Ctrl+2` for Panel 2 and `Ctrl+3` for Panel 3. `Ctrl+1` is kept free for Panel 1, and VS Code's `Ctrl+0` and `Ctrl+1` are not defaults (users can add them back), so the keypad's `Ctrl+NumPad0` keeps Reset zoom. **Digits work on the numeric keypad too** (with NumLock on): `Ctrl+Alt+NumPad2` is `Ctrl+Alt+2`, and `Alt+NumPad1` is `Alt+1`. Two exceptions: `Ctrl+NumPad0` keeps its own job, Reset zoom; and on Windows, where Alt with keypad digits types a character (`Alt+0233` is é), `Alt+1` … `Alt+9` take the top row only. A Panel 1 shortcut (all but Settings, which opens a window) also puts focus in its view's Panel 2, so the vertical-tab keys act there next: from another view, `Ctrl+Shift+C` then `Ctrl+Alt+2` shows Pinned. Like a click on its glyph, the shortcut of the view already shown toggles Panel 2: pressed again and again, it hides and shows Panel 2, and focus goes to Panel 3 while Panel 2 is hidden. About Alembra and Data Steward Review have no shortcut yet; they are reached from the activity bar or the command palette.

---

## Web and Keyboard Constraints

Chrome and Linux desktop are the primary tested targets (see [TechnologyStack.md](TechnologyStack.md)).

- **Browser-reserved shortcuts:** Chrome keeps some shortcuts, such as `Ctrl+N`, `Ctrl+T`, `Ctrl+W`, and tab switching, and a page in a normal browser tab cannot override them. Check `Alt+1..N`, which may switch browser tabs in Chrome on Linux. An installed PWA window can usually capture more shortcuts than a browser tab. *(Q22)*
- **Same layout everywhere:** desktop and web use the same layout and the same shortcuts; keys a browser takes are marked in the Keyboard Shortcuts list and stay reachable from the command palette. The one exception is **Quit** (`Ctrl+Q`): a web page cannot close its own tab, so Quit is marked desktop only and is left out of the command palette on the web.

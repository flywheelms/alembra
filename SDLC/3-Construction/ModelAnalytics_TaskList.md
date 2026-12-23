# Model Analytics — Implementation Task List

*Draft 1, 2026-12-23. Ideas, for a separate effort that follows the [Consultation](Consultation_TaskList.md) work. No epic yet; the cost meter answers part of Q12 (EP-003).*

**Scope:** what the user can learn from their own captured Consultations, with no model trained (D36: capture is decoupled from training):

* how each model answers;
* what each model, and the Summary, contributes to the user's Refinements;
* what consultations cost;
* how the user's own Knowledge Cloud models compare with Frontier SaaS models over time.

**Out of scope:**
* training, and the Eval Gate: [ModelTraining_TaskList.md](ModelTraining_TaskList.md);
* visitor analytics for alembra.org (Q24).

---

## How to use this list

* **One step is one branch and one PR,** with tests and docs, as in the other task lists.
* **Real data.** Every report is built on the user's real captured Consultations in their Knowledge Cloud's Preference Store, from [Consultation C4](Consultation_TaskList.md#c4-capturing-every-consultation) on.
  * Tests use a generated Preference Store.
  * The public preview uses sample data.
  * Sample responses (Consultation K10) are always marked as such, and are left out unless the user includes them.
* **Private by design.** Analytics are computed in the user's own Knowledge Cloud: the Local Model Gateway now, and a Personal Knowledge Cloud later. Nothing is sent to Alembra or anyone else. There is no telemetry.
* **Web and desktop, fully,** as everywhere.

## What it builds on

| Source | What it gives | From |
| :--- | :--- | :--- |
| Responses | Model and provenance, tokens, time to first token, tokens per second, latency, failure kind, `sample` | Consultation C2, C4 |
| Summaries | Consultation LLM, template version, time, whether it was out of date or regenerated | Consultation C7 |
| Refinement versions | Text, starting point (empty, the Summary's draft, or a response), versions, time spent | Consultation C8 |
| Contribution Record | Each addition's source, text, order, and how much survives in the saved Refinement | Consultation C9 |
| Model Inventory | `LLM_type`, cost per token, quantization, device | Firestore |
| Status bar | Today's running Consultation cost (mock) | `app/lib/ui/status_bar.dart` |

---

## Ideas to decide

| # | Question | Proposal |
| :--- | :--- | :--- |
| **M1** | **Where analytics are computed** | In the Knowledge Cloud, over the Preference Store, behind an `AnalyticsService` interface: SQL in the Local Model Gateway now, and the same API from a Personal Knowledge Cloud later. The client only draws the results. |
| **M2** | **A North Star without Winners** (K1 removes the Winner, so *win rate* no longer exists) | **Contribution Rate** *(concept adopted 2026-12-23; how it is determined is still to be decided)*. One candidate: the share of a saved Refinement's surviving text that came from each model, measured from the Contribution Record. The North Star becomes **the contribution rate of the user's own Knowledge Cloud models against Frontier SaaS models**, measured on blind consultations once Blind Mode exists (Q7).<br>• Also reported: how often a response or the Summary was the starting point, and **your own share**, the text in the Refinement that came from no source.<br>• Update the Product Vision, the roadmap's *blind win-rate tracking* and the lexicon to match. |
| **M3** | **The cost meter** (Q12) | • **What is counted:** the cost of every response and Summary, from its input and output tokens and the model's price. On Device models cost nothing in money, but their time and GPU-seconds are shown.<br>• **Where it is shown:**<br>&nbsp;&nbsp;◦ per turn, in Panel 3's turn header;<br>&nbsp;&nbsp;◦ per consultation, in Panel 2;<br>&nbsp;&nbsp;◦ per session, day and month, in the status bar's cost dialog (D34).<br>• **Before sending:** an estimate for the Active Roster is shown before Consult.<br>• **Budgets:** optional daily and monthly budgets in Settings warn before a prompt would exceed them.<br>• **Sample answers:** their costs are labeled *estimate (sample)*. |
| **M4** | **Where reports live** | A new **Analytics** view in Panel 1:<br>• Panel 2 lists the reports;<br>• Panel 3 shows the selected report, with filters for date range, models, model categories, task types, archived consultations and sample responses.<br>Charts follow one consistent, monochrome-friendly style that keeps the `LLM_type` colors' meaning (BrandGuidelines §4). |
| **M5** | **Task types** | For per-task reports and roster suggestions:<br>• The Consultation LLM labels each turn with a task type (code, writing, analysis, research, other) in the same call that writes the Summary.<br>• The user can change the label.<br>• A consultation's type is the most common type among its turns. |
| **M6** | **Roster suggestions** (P4) | From contribution rate, cost and speed by task type, Alembra suggests an Active Roster for a new prompt. Eventually it suggests answering with On Device and Knowledge Cloud models first, consulting Frontier SaaS models only on request. Suggestions are never applied without the user's click. |

---

## Steps

### AN0. Decisions and docs *(M1–M6)*

- [ ] Record the confirmed ideas in [OutstandingQuestions.md](../../docs/OutstandingQuestions.md).
- [ ] Redefine the North Star in [Alembra_ProductVision.md](../../docs/Alembra_ProductVision.md).
- [ ] Add **Contribution Rate** and **Your own share** to [CoreLexicon.md](../../docs/CoreLexicon.md).
- [ ] Add an epic to the roadmap.

### AN1. The analytics contract and queries *(M1)*

- [ ] **`AnalyticsService`:** each report takes filters and returns rows, never raw consultations.
- [ ] **Queries** in the Local Model Gateway under `/knowledge-cloud/analytics`.
- [ ] **Tests** on a generated Preference Store with known answers.

### AN2. The cost meter *(M3)*

- [ ] **Prices:** input and output prices per Frontier SaaS model, from the catalog (Q27) or entered by the user; 0 for On Device and self-hosted models.
- [ ] **Where costs are shown:**
  - each turn's cost and time in Panel 3;
  - each consultation's cost in Panel 2;
  - an estimate before Consult;
  - session, day and month totals in the status bar dialog.
- [ ] **Budgets and warnings** in Settings.

### AN3. The Analytics view *(M4)*

- [ ] **The view:** a Panel 1 glyph, the report list in Panel 2, and filters and charts in Panel 3.
- [ ] **Each report** can be exported as CSV and JSON.
- [ ] **An empty state** explains what to do to get data.

### AN4. Model performance

- [ ] **Per model:** answers, failures by kind (out of memory, timeout, template, other), time to first token, tokens per second, and tokens.
- [ ] **For On Device models:** load times and GPU memory, by device.
- [ ] **Trends** over time.

### AN5. Contributions *(M2)*

- [ ] **Decide how Contribution Rate is determined** (M2), then report it per model and per category.
- [ ] **Starting points:** how often each response and the Summary was the starting point.
- [ ] **Your own share** of each Refinement.
- [ ] **The Summary's value:** how much of its draft survives, by Consultation LLM and template version. This tells which model and template to use for the Summary.

### AN6. Task types *(M5)*

- [ ] **Labeling:** turns get a task-type label, which the user can edit in Panel 3.
- [ ] **Reports:** every report can be broken down by task type.

### AN7. The North Star *(M2)*

- [ ] **The trend** of the user's own Knowledge Cloud models' contribution rate against Frontier SaaS models, overall and by task type.
- [ ] **Blind consultations only,** once Blind Mode exists (Q7).
- [ ] **After training:** once [Model Training](ModelTraining_TaskList.md) exists, each trained version is marked on the trend.

### AN8. Roster suggestions *(M6)*

- [ ] **A suggestion** above the Model Roster for the prompt's likely task type, with the reason given (contribution, cost, speed).
- [ ] **One click** applies it.

### AN9. Verification

- [ ] **On real captured data,** on Linux desktop and in Chrome.
- [ ] **Docs** updated.

---

## Further ideas

* **Disagreement map:** for each turn, where the models disagreed, from the Summary's *Where they differ* section. Over time, this shows which topics need the user's judgment most.
* **Time to refine:** how long Refinements take, and whether starting from the Summary saves time.
* **Quality signals for training:** turns with a large *Your own share* are likely the most valuable training data. The Dataset view could sort by it ([ModelTraining_TaskList.md](ModelTraining_TaskList.md)).
* **Spend by provider route:** direct versus via an aggregator (Q30), once Frontier SaaS models are real.
* **A weekly digest** in the app: what was consulted, what it cost, and how the user's own models are doing.

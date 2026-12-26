# Personal Knowledge Cloud on Google Cloud — Implementation Task List

*Draft 1, 2026-12-26. Release 27.2. Architecture: [PersonalGCP.md](../2-Architecture/PersonalGCP.md) and [KnowledgeCloudArchitecture.md § 5](../2-Architecture/KnowledgeCloudArchitecture.md#5-google-cloud-platform-gcp-architecture). Decisions: D60 (serving with `llama-server` and LoRA adapters) and D61 (cost and the cloud budget).*

**Scope:** one user's **Personal Knowledge Cloud** in their own Google Cloud project:

* serve its models with `llama-server` on a scale-to-zero Cloud Run GPU service;
* train new adapter versions in a Cloud Run Job;
* report this month's cost to the app, against the user's cloud budget, and keep a Google Cloud budget in step with it.

**Out of scope:** Shared Knowledge Clouds (27.4), the Alembra-hosted option (Q31), and Long-Term Memory (27.3).

---

## How to use this list

* **One step is one branch and one PR,** with tests and docs, as in the other task lists.
* **Real data.** Each step is verified in a real Google Cloud project that belongs to a test account, never the user's own project. Until a step's real source exists, the app uses sample data, as the public preview does.
* **Web and desktop, fully.** The app reaches the Personal Knowledge Cloud only through its Gateway, so both behave identically.

## Steps

### PG1. The cloud budget and this month's cost in the app *(D61)* — done

- [x] **The cloud budget** in Settings > Personal Knowledge Cloud: dollars a month, empty for none, checked as an amount. Stored with the other settings (`cloudBudget`).
- [x] **This month's cost so far** in the status bar while the Model Inventory has a Personal Knowledge Cloud model: **Cloud $30.48 / $80.00**, or **Cloud $30.48 this month** without a budget. **Red** once over the budget.
- [x] **Its details dialog:** this month so far, the budget, what is left or by how much it is exceeded, when it was updated, **Update now**, and **Set a budget in Settings**. Settings shows the amount under the budget field, in red when over.
- [x] **Kept up to date:** asked again every 5 minutes while the app is open and when its window comes back to the front; not under Offline Lock, which keeps the last amount.
- [x] **Sample source** (`MockCloudCostService`): the month so far at $63 a month, until the Gateway reports real cost (PG4).

### PG2. The serving service

- [ ] **Deploy** the Cloud Run GPU service with `llama-server`: one L4, scale to zero, at most one instance, IAM only, weights from a regional bucket, and an HTTP startup probe on `/health`.
- [ ] **Routing** in the Personal Knowledge Cloud's Gateway: a model id per version and per adapter, per-request adapter scales, and `cache_prompt: false` when the adapter changes (as T4 does on the workstation).
- [ ] **Cold starts:** measure the first load of the base GGUF from the bucket, and show "Starting your Personal Knowledge Cloud…" in the response tab while it waits.

### PG3. Training in a Cloud Run Job

- [ ] **The job:** the training worker of the Model Training list (T1, T3), on one L4, writing a new adapter version to the bucket.
- [ ] **Promotion:** only after the Eval Gate (T7), by deploying a revision whose arguments add the new adapter.
- [ ] **Data:** approved Refinements copied from the user's Drive to the job (KnowledgeCloudArchitecture.md § 7, item 1).

### PG4. Real cost from the Gateway *(D61)*

- [ ] **`GET /knowledge-cloud/cost`:** this month so far from the Cloud Billing export to BigQuery, plus the Gateway's estimate since the export's last entry from Cloud Run's billable instance time.
- [ ] **In the app:** an HTTP `CloudCostService` that calls it, replacing the sample source once a Personal Knowledge Cloud is connected; a failed request shows its reason in the details dialog and keeps the last amount.

### PG5. The budget in Google Cloud *(D61)*

- [ ] **A Cloud Billing budget** for the project, kept in step with the app's cloud budget, with alerts at 50%, 90% and 100%.
- [ ] **An optional cap:** at 100%, a function on the budget's Pub/Sub topic sets the service's maximum instances to 0, and the app says so. Off unless the user turns it on.

### PG6. Real-project verification

- [ ] **In a test account's project:** deploy, consult, train and promote a version, compare it with the previous one in one consultation, and watch the cost rise against a small budget until it turns red.
- [ ] **Record the results** in a `PersonalGCP_Verification.md`.

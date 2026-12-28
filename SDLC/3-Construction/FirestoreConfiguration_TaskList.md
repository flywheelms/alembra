# Configuration in Firestore — Implementation Task List

*Draft 1, 2026-12-27. Replaces D50's plan to keep configuration in Drive `config.set` records ([GoogleDrive.md](../../docs/GoogleDrive.md)). Schema: [FirestoreSchema.md](../../docs/FirestoreSchema.md).*

**Goal:** all data, configuration and settings follow the user to every device.

* Consultations, Refinements and Preference Pairs stay in the user's Google Drive (D50).
* Settings, the Distillation Configuration and the Model Inventory move from the stand-in for Firestore, kept in each device's shared preferences, to **Firestore in the user's own Google Cloud project**.
* Settings that belong to one device stay on it: the Gateway and Local Model Gateway URLs, zoom and window sizes, Offline Lock, and **Erase this device's copy when signing out**.

**Every user has a Google Cloud project with Firestore turned on.** Initial Setup gains a step that turns it on.

---

## How to use this list

* **One step is one branch and one PR,** with tests and docs, as in the other task lists.
* **Real data.** Each step is verified against the tester's own project (`alembra`), as the only tester asked. CI uses a fake Firestore, as it uses `FakeDrive`, and never calls Google.
* **Web and desktop, fully.** Firestore's REST API is called the same way from both, with the user's Google access token.

## Steps

### FC1. Turn on Firestore: the onboarding step

The step Initial Setup shows as step 3, after the Drive API and before Google sign-in is set up, so the `datastore` scope goes in the same **Manually add scopes** line as the others (step 4c). Its text follows the Google Cloud console as it looks on 2026-12-27:

1. **Turn on the Cloud Firestore API.** Open [the Cloud Firestore API page](https://console.cloud.google.com/apis/library/firestore.googleapis.com), check that the project selected at the top is the one holding Alembra's OAuth clients, and click **Enable**. Google confirms with *Enabled APIs: Firestore API*.
2. **Create the database.** Open [Firestore](https://console.cloud.google.com/firestore) and click **Create database**. On the *Create database* page:
   * **Database ID:** leave `(default)`.
   * **Select your edition:** **Standard Edition** (Firestore's simple query engine with automatic indexing). The page no longer asks for a mode: Standard Edition creates a database in Native mode, which Alembra needs. Ignore *Need to access Firestore using Datastore APIs?*.
   * **Security rules:** **Restrictive** (*Deny all reads and writes by default*). Alembra reaches Firestore with the user's own Google sign-in, which is checked by the project's permissions; these rules apply only to Firebase's web and mobile SDKs.
   * **Real-time Updates:** leave **Enable real-time updates** as it is. Alembra does not use it, and it costs nothing.
   * **Location type:** **Multi-region**, with a multi-region near the user, such as **nam5 (United States)**. It is a permanent choice.
   * Leave **Show disaster recovery settings** and **Show encryption options** closed.
   * The *Pricing summary* says the first database is free-tier eligible. Alembra's settings use a tiny fraction of the free daily quota.
   * Click **Create Database**.
3. **Let Alembra's OAuth client ask for Firestore access.** Open [Data Access](https://console.cloud.google.com/auth/scopes) (**Google Auth Platform → Data Access**) and click **Add or remove scopes**. The scope is not in the panel's list, so add it by hand:
   * Scroll to the bottom of the *Update selected scopes* panel, to **Manually add scopes**.
   * Paste `https://www.googleapis.com/auth/datastore` into the box and click **Add to table**.
   * Check that it appears ticked in the table, then click **Update** to close the panel.
   * Click **Save** at the bottom of the Data Access page. Until then the scope is not kept.

   In testing mode, with the user as a test user, Google does not review it. The next sign-in asks the user to allow it.
4. **The project ID.** Alembra needs it to find the database; it is shown on the console's home page and in the address bar (`?project=alembra`). It is kept with the OAuth client ids on the device, never in Drive or logs.

With `gcloud`, steps 1 and 2 are:

```
gcloud services enable firestore.googleapis.com --project PROJECT_ID
gcloud firestore databases create --database="(default)" --location=nam5 --type=firestore-native --project PROJECT_ID
```

- [x] **The step in Initial Setup** (`app/lib/ui/initial_setup_screen.dart`): **3. Turn on Firestore**, in two parts (the API, then the database) with the text above; `datastore` added to the scopes line of step 4c; and a required **Google Cloud project ID** field in the last step, checked for form and filled from a pasted client JSON file's `project_id`. The database itself can only be checked once signed in: at sign-in the app connects, and the Account view's **Firestore** section says what is missing. *Tests: the `the project ID` group in `test/initial_setup_test.dart`.*
- [x] **Adding a device:** the project ID is asked for again, as the OAuth clients are, pointing at the other device's Account view.
- [x] **A user set up before this step** enters the project ID in the Account view's **Firestore** section, which links to the console page for each step and says what is missing (API off, no database, no access). Its **Save** is enabled only once the field differs from the saved ID. *Tests: `test/firestore_app_test.dart`.*
- [x] **A prompt after sign-in:** when Firestore needs the user (no project ID, access not allowed, not set up, or failing), a banner across the workbench says so, with **Open Account**, which opens the Account view's Firestore section. It covers users set up before this step and a database that does not answer after Initial Setup. Hidden in the Account view; dismissed, it stays hidden until a different problem arises; never for offline or Offline Lock. *Tests: the `the prompt after sign-in` group in `test/firestore_app_test.dart`.*

### FC2. Settings in Firestore

- [x] **A Firestore REST client** (`app/lib/data/firestore/firestore_client.dart`): read and write documents in `projects/<id>/databases/(default)/documents`, with the `datastore` scope added to sign-in, retries and errors as in `DriveClient`.
- [x] **Settings on Firestore:** `users/{googleSub}/settings/app`, with the fields of [FirestoreSchema.md](../../docs/FirestoreSchema.md), synced by `ConfigSync` under the existing `ConfigRepository`; device-only settings (`gatewayUrl`, `localModelGatewayUrl`, `zoomLevel`, `wipeLocalCopyOnSignOut`) never leave the device. *Tests: `test/config_sync_test.dart`.*
- [x] **A local copy** so settings work offline and under Offline Lock, written to Firestore when it can be: a three-way comparison with the version last synced, per account; when both devices changed a document, the other device's wins.
- [x] **Moving existing settings:** the first sync copies the device's settings and Model Inventory to Firestore when Firestore has none; another account's copy is never sent.

### FC3. The Model Inventory in Firestore

- [x] **Each device keeps its own Model Roster and connection health:** `inRosterBar` and `active` never leave the device, since a device that cannot reach a model takes it out of its roster (found when the web app's roster replaced the desktop's), and reloading after another device's change keeps each model's health and checks only new models (found when every model stayed unchecked at startup). Distillation needs only a healthy model, in the Roster or not. *Tests: `test/config_sync_test.dart`, `test/firestore_app_test.dart`.*
- [x] **The Model Inventory on Firestore:** `users/{googleSub}/roster/{modelId}`, synced the same way. On Device models keep the device that holds their weights (D42).

### FC4. Data protection and docs

- [x] **Erase this device's copy when signing out** erases the local copy of settings and the Model Inventory too, keeping the device's own settings; the next sign-in takes Firestore's.
- [x] **Docs:** FirestoreSchema.md, GoogleDrive.md (What is stored where), privacy.html, index.html, UX_Layout.md, KnowledgeCloudArchitecture.md, and D75 replacing D50's plan for configuration.
- [x] **Continue as … on the web after a reload** (D78): the remembered account's data stays hidden until Google confirms the user from a click; then Drive and Firestore connect. **Not you? Sign out** leads to the sign-in screen. Desktop never asks. *Tests: `test/continue_screen_test.dart`.*
- [x] **One click allows Drive and Firestore:** either section's **Allow access** calls `AppState.allowGoogleAccess`, which renews the shared token (or asks for every scope again when Firestore lacks `datastore`) and connects both. On the web, Google offers the signed-in account. Choosing another account signs out and stops the Firestore sync. *Tests: `test/firestore_app_test.dart`.*
- [x] **Web re-authorization is named as such:** when the token has run out on the web (`AppState.googleReauthNeeded`; a 401 or no token, `FirestoreStatus.tokenExpired`), a **Re-authorize** banner (`ReauthPrompt`) replaces the Firestore banner and says Google requires web apps to re-authorize the sign-in token about every hour for security; the Account view's Drive and Firestore sections say the same and label their button **Re-authorize**. A missing `datastore` scope keeps **Allow access**; desktop is unchanged. *Tests: `test/continue_screen_test.dart`.*
- [x] **Verified on desktop** against the tester's project (`alembra`), 2026-12-27: after **Allow access**, Firestore Studio shows `users/<id>/settings/app` and the `roster` collection.
- [x] **Verified on the web** against the same project, 2026-12-27: signed in, **Connected**, and a Blind Mode change on either the web or the desktop app reaches the other.
- [x] **Open Settings follows another device's change:** the Alembra Settings dialog shows a change that arrives while it is open in every field not being edited, and **Save** writes only its own fields, so a change made elsewhere meanwhile is kept. *Tests: `test/settings_dialog_test.dart`.*
- [x] **A fault in the sign-in plugin is shown,** not lost: found on the web, where a stale Flutter build cache left Google's sign-in plugin unregistered and the click did nothing. *Tests: `test/sign_in_screen_test.dart`.*

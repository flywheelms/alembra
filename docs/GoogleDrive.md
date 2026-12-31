# Google Sign-In and Drive Storage

*Draft 1, 2026-12-23. Decided: D49 and D50, and the **G** decisions below (2026-12-24).*

Alembra keeps every user's data in that user's own **Google Drive**, and Google sign-in is the only account a user needs.
* The client, on the web and on the desktop, reads and writes Drive **directly**. No Alembra server is involved, and nothing passes through the Local Model Gateway.
* The Drive copy is the only lasting copy. Each device keeps a local copy so it can work quickly and offline. That copy can always be thrown away and rebuilt from Drive.
* Everything is stored: consultations, Refinements, Preference Pairs, analytics and configuration. The sections below say which device settings and secrets never go to Drive.

This document covers signing in, what is stored where, how it is laid out in Drive, and how devices stay in step. That last part is the main design problem: several devices write the same data, sometimes offline, with no server in between.

---

## Decisions

| # | Decision or proposal | Status |
| :--- | :--- | :--- |
| **D49** | **Google sign-in is required, and is the only authentication.** An Alembra account is a Google account. There is no Firebase account, no Alembra password, and no other identity provider. | Decided 2026-12-23 |
| **D50** | **Google Drive is the store.** On web and desktop, the client reads and writes the user's Drive directly. This holds consultations, Refinements, Preference Pairs, analytics and configuration. The Preference Store and the configuration store are both Drive (supersedes C1 and D16; partly supersedes A2). | Decided 2026-12-23 |
| **G1** | **A visible `Alembra` folder** in My Drive, with the `drive.file` scope: Alembra can see only the files it created, and the user can browse, download and keep the folder. Drive's hidden app folder was the alternative. It can't be browsed, and it is deleted if the user removes the app's access. | Decided 2026-12-24 |
| **G2** | **Records that are only ever added.** Every change is a new, small JSON file that is never edited afterwards. A device's state is computed from the set of records, so two devices can never overwrite each other's files. | Decided 2026-12-24 |
| **G3** | **Hybrid logical clocks** order the records. Where two devices change the same field, the later change wins. Turns, responses, Distillations and Refinement versions are never overwritten: all of them are kept. | Decided 2026-12-24 |
| **G4** | **A full local copy on every device:** IndexedDB on web and a file in the app's data folder on desktop, through one Dart database that works on both (`sembast`). Writes go through a local **outbox**. | Decided 2026-12-24 |
| **G5** | **Polling for changes** with Drive's changes feed, every 15 seconds while the app is in front, and at once when it regains focus, comes back online or leaves Offline Lock. Drive's push notifications need a public web server, which Alembra doesn't have. | Decided 2026-12-24 |
| **G6** | **The public preview** at alembra.org/preview (alembra.org/app until it became the real app) keeps working without sign-in. It shows sample data, saves nothing, and says so in a banner. | Decided 2026-12-24 |
| **G7** | **Device settings and secrets stay on the device** (see [What is stored where](#what-is-stored-where)). | Decided 2026-12-24 |
| **G9** | **Deleting with the data erases every device's local copy** (D73), for research data that must be tightly controlled. Its records, including Preference Pair reviews and changes still waiting to upload, are erased from the deleting device at once and from each other device when it next syncs; only the tombstone, which holds no content, is kept. The local database is then compacted, so the deleted text is not left in the file. See [Deleting sensitive data](#deleting-sensitive-data). | Decided 2026-12-27 |
| **G10** | **Signing out can erase the device's local copy** (D74). **Erase this device's copy when signing out**, in the Account view's **Data protection** section, is off by default. When on, signing out deletes the account's local database (the file on desktop, the IndexedDB database on the web); signing in again downloads it from Drive. The sign-out dialog says so, and warns as before about changes not yet uploaded, which would be lost. | Decided 2026-12-27 |
| **G8** | **Deleting with the data uses Drive's Trash** (D72). Once its tombstone is uploaded, a consultation's folder goes to the Trash, where the user can recover it for 30 days. **Skip the Trash when deleting**, in the Account view's Google Drive section, is off by default; when on, the folder is deleted for good at once. The tombstone records the choice, so it holds even if the upload waits in the outbox. | Decided 2026-12-27 |

---

## Signing in

### Both platforms

* **Scopes:** `openid`, `email`, `profile`, `drive.file` and `datastore` (Firestore, D75); both `drive.file` and `datastore` are required to sign in. Google treats `drive.file` as a low-risk scope, so the consent screen needs only brand verification, not a security assessment.
* **One Google Cloud project, owned by Alembra,** holds the OAuth clients: a Web client for alembra.org and a Desktop client. It holds no user data. `drive.file` access is granted to the app as a whole, so files written by the desktop app can be read on the web, and the other way round. *To verify in step C3's first spike; if it fails, the fallback is the Google Picker, which lets the user grant access to the folder once.*
* **Sign-in is required.** The app opens on a sign-in screen. After the first sign-in, the user's identity (Google user id, name, email address and picture) is kept on the device. The app then opens with no network and under Offline Lock, and its writes wait in the outbox.
* **A truly air-gapped machine** that has never been online can't use Alembra, because the first sign-in needs Google. Offline Lock (EP-015) works on any device that has signed in once.
* **Signing out** warns if the outbox still holds unsaved changes, and offers to remove this device's local copy.
* **Each account** has its own local copy, keyed by its Google user id, so switching accounts never mixes data.

### Web

* Google Identity Services, through the `google_sign_in_web` plugin. One click on **Sign in with Google** opens Google's window, which asks for the account and every scope at once. The access token it gives is checked for `drive.file` and `datastore` (`tokeninfo`), and reads the account from Google's userinfo endpoint. *Built in C3:* `app/lib/data/auth/web_google_auth.dart`.
* **No refresh token is ever kept in the browser.** Access tokens last about an hour. Google's browser library renews one only from a click, so when one runs out the Knowledge Cloud status item says **Sign in again to keep saving**, and writes wait in the outbox (C4). Renewing must be done as the same account; another account is refused.
* **After a reload, nothing is shown until Google confirms the user** (D78). The browser keeps the account and its local copy but no token, so instead of the workbench the app shows **Continue as** *name* (with the email address) and **Not you? Sign out**. **Continue** opens Google's window for that account; once Google confirms it, the workbench opens and Drive and Firestore connect, with no second click. Nothing of the account is shown before then, not even offline: the screen says Google cannot be reached, and **Continue** tries again. A token still valid (no reload) opens the workbench directly. Desktop renews its token silently with the refresh token, so it opens straight into the workbench, with no network and under Offline Lock.
* The browser calls `www.googleapis.com` directly. Drive supports CORS for this.
* The app asks the browser for persistent storage (`navigator.storage.persist()`), so the local copy and the outbox are not evicted under storage pressure.

### Desktop (Linux, Windows, macOS)

* The app opens the system browser and receives the result on a loopback address (`http://127.0.0.1:<port>`), with PKCE, as Google's flow for installed apps requires. It works the same way on all three platforms.
* **The refresh token is kept in the operating system's credential store** (libsecret, Windows Credential Manager, the macOS Keychain) through `flutter_secure_storage`. It is never written to Drive, to shared preferences or to logs. Signing out deletes it and asks Google to revoke it. *Built in C3:* `app/lib/data/auth/desktop_google_auth.dart`.
* **Both platforms check what was granted.** Google's consent screen lets the user leave a permission unchecked; Alembra then refuses the sign-in and asks again, since it needs both `drive.file` and `datastore`.
* **Personal and work accounts** (D120). A Google Workspace administrator can block Alembra. Google then shows its own *Access blocked* (`admin_policy_enforced`) page and often tells the app nothing: on the web the window just closes, on the desktop the browser never returns. So a closed window, **Cancel** or the desktop's 5-minute timeout shows no error but a line under the button, *Did Google say access is blocked? Your Google Workspace administrator may not allow Alembra*, with a **?** that explains what to ask the administrator (Admin console, Security, Access and data control, API controls, Manage third-party app access), shows this copy's OAuth client ID with a copy button, and lists other reasons (Drive turned off for apps, a client still in testing, blocked pop-ups, an unticked permission). Error codes Google does send are said plainly: `admin_policy_enforced`, `access_denied` (no longer treated as a cancel, since a policy refusal uses it too), `org_internal`, `disallowed_useragent`, client misconfiguration, and the web's blocked pop-up. After sign-in, Drive's `domainPolicy` refusal and a Firestore 403 mention the administrator too.

### Alembra's OAuth clients

* The Web and Desktop client ids (and the Desktop client's secret, which Google does not treat as a secret) are given to the build with `--dart-define`: `ALEMBRA_GOOGLE_WEB_CLIENT_ID`, `ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID` and `ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET`. CI's release builds take them from repository secrets of the same names, and `bin/alembra.sh` from the environment.
* **A build without them opens on Initial Setup,** never on the workbench without an account. It first asks whether Alembra was set up before. A new browser or computer cannot tell: it shares nothing with the user's other devices, and cannot sign in to look. **Yes, on another device** needs only this device's own client in the same project (a Web client on the web, a Desktop client on the desktop), so the screen, titled **Add this browser** or **Add this computer**, shows just two steps: create the client, and paste it with the project ID. **No, this is my first time** walks the user through creating their own Google Cloud project, turning on the Drive API, turning on Firestore (the Cloud Firestore API, then a `(default)` Standard Edition database with Restrictive rules in a multi-region; D75), setting up Google Auth Platform with Alembra's scopes, `datastore` among them, and, under Branding, alembra.org's home page, privacy policy and terms (so the consent screen links to them), and creating a Desktop or Web client (the Web client lists the origin the page shows), then takes the pasted client id (and the Desktop client's secret) and the project ID, which a pasted JSON file fills in too. The project ID is kept in shared preferences; at sign-in the app connects to the project's Firestore, and the Account view's **Firestore** section says what is missing, if anything. Before keeping a pasted client, the app asks Google's token endpoint about it with a sign-in code that cannot exist: `invalid_client` means the ID is unknown or the secret is wrong, and any other answer means Google knows the client. Nothing else is sent, and no one is signed in. A client created minutes ago may be unknown to Google for a while, so the user can **Save anyway**; offline, the client is kept unchecked. The build's clients always win over pasted ones. Pasted ids are kept in shared preferences; the Desktop secret goes only in the OS credential store. After saving, the app goes on to the sign-in screen.
* **Non-functional UX Review,** offered on Initial Setup, opens the workbench on sample data without an account, with a banner saying nothing is saved and a way back to Initial Setup. The public preview never signs in and never shows Initial Setup (G6).
* **The spike** in step C3 (`tools/drive_spike.py`) checks, against a test Google account, that the Desktop client's files can be read by the Web client, that a reserved id is refused the second time, and that the changes feed lists only Alembra's files.

---

## What is stored where

| Where | What |
| :--- | :--- |
| **Drive** (the only lasting copy) | Consultations, turns, responses with provenance, Distillations, Refinement versions, Preference Pair reviews, and what Model Analytics records |
| **The device's local copy** | Everything in Drive, plus the outbox and the changes-feed position. It can always be rebuilt from Drive. It stays after signing out, unless **Erase this device's copy when signing out** is on (D74) |
| **Firestore in the user's Google Cloud project** (D75) | The Model Inventory and the settings that follow the user: keyboard shortcuts, the Blind Mode default, the Distillation Model and Configuration, voice input, the cloud budget, and **Skip the Trash when deleting**. See [FirestoreSchema.md](FirestoreSchema.md). The device keeps a copy, so they work offline |
| **The device only** (never synced) | The Gateway and Local Model Gateway URLs, zoom, **Erase this device's copy when signing out**, Offline Lock, zoom, window and panel sizes, per-turn view state (Consultation K9), which Panel 2 tab is shown, and the device's own name and replica id |
| **Never stored by the client** | Provider API keys and the Hugging Face token: they stay in the Gateway (D7, D45). The Google refresh token is kept only in the desktop's credential store |

On Device models are already tied to a device (D42): the model's record in Drive says which device holds its weights, and other devices show *Not on this device*.

---

## The layout in Drive

```
My Drive/
  Alembra/                                   the root folder (appProperties: alembraRoot=1)
    alembra.json                             format version, created at, by which device
    devices/
      <replicaId>.json                       device name, platform, app version, last seen
    config/
      <recordId>.json                        Model Inventory and settings changes
    consultations/
      <consultationId>/                      one folder per consultation
        <recordId>.json                      one file per change
        bundle-<recordId>.json               records gathered up by compaction
    tombstones/
      <consultationId>.json                  a consultation deleted permanently
    exports/                                 JSONL exports the user asked for
```

* **Files are found by their `appProperties`, never by name or path.** Every file carries `kind`, `consultationId`, `recordId` and `schemaVersion`. So the user can rename or move the `Alembra` folder, and lists can be read without downloading files.
* **File names are readable** (for example `2026-12-23T10-15-02Z_refinement_7Q4.json`). The folder is the user's data, in an open format they can keep with them.

---

## Records

Every change is one record, written once and never edited.

```json
{
  "schemaVersion": 1,
  "recordId": "1766484902123-0000-r7f3k2",
  "kind": "refinement.saved",
  "consultationId": "c-…",
  "replica": "r7f3k2",
  "device": "Chrome on Linux",
  "at": "2026-12-23T10:15:02.123Z",
  "body": { "turnId": "t-…", "text": "…" }
}
```

* **The record id is a hybrid logical clock (HLC):** milliseconds, a counter and the replica id. Sorting record ids sorts the records in causal order. A device's clock running fast or slow can't put a change before one it has already seen.
* **The replica id** is generated by each running copy of the app: one per desktop install, and one per browser profile.
* **The body** uses the capture format of [PreferenceStore.md](PreferenceStore.md) (version 1) for turns, responses, Distillations, Refinements and contributions, so the record format adds only the envelope.

| Kind | Body | Merge rule |
| :--- | :--- | :--- |
| `consultation.created` | id, created at | Kept once |
| `consultation.tagged` | tag, on | Latest wins, per tag, so tags added on two devices are both kept (D79) |
| `consultation.set` | one field: `title`, `activeSince`, `pinnedOrder`, `archivedAt`, `removedAt` (D71) or `blindMode` | Latest record wins, per field |
| `turn.appended` | the turn: prompt, Active Roster, sent at, and the turn it followed | All kept, in HLC order |
| `turn.removed` | turn | Stop withdrew the turn before its Distillation finished, or the user deleted it, from Consultation Panel 3 or the Dataset view (D79, D97): it leaves the consultation, even if its `turn.appended` is read later; every record about it is erased from each device's local copy and its Drive file is deleted for good, and later records about it are dropped. Only this record, which holds no content, is kept |
| `response.recorded` | turn, model, attempt, final state, text, tokens, timings, provenance, `sample` | All kept; per turn and model, the latest attempt is shown |
| `summary.recorded` | turn, model, template version, text | All kept; the latest is shown |
| `refinement.saved` | turn, text | All kept as versions; the latest is current |
| `refinement.deleted` | turn | Hides every version older than itself |
| `pair.reviewed` | pair id, status, tags, content key | Latest wins. A newer Refinement or Distillation makes new pairs, so an older review no longer applies, unless its content key (`PreferencePair.trainingKey`) matches the new pair's: unchanged content keeps its review (D87) |
| `pair.deleted` | pair id | Hides the pair, unless a newer Refinement version brings it back |
| `config.set` | document (`settings/app` or `roster/<modelId>`), field, value | Latest wins, per field |

### Building the state

Each device folds the records it holds into the C1 domain objects, and every device does it in the same way:
1. Records are de-duplicated by record id and taken in record-id order.
2. Sets (turns, responses, Distillations, Refinement versions) are unions.
3. Fields (title, pins, archive, Active, pair reviews, settings) take their latest value.
4. Derived values are recomputed and never stored:
   * Refinement version numbers, from the order of the versions;
   * whether the Distillation is out of date: a response recorded after it;
   * the Preference Pairs, from `preferencePairsFor`, with the pair reviews laid over them;
   * `updatedAt`.

**Two devices holding the same records always compute the same state, whatever order the records arrived in.** That property is what makes the design safe. It is tested by applying the same records in shuffled orders.

*Built in C4:* `app/lib/data/sync/` holds the record envelope (`sync_record.dart`), the clocks (`hlc.dart`), the fold (`fold.dart`), the local copy and outbox (`local_store.dart`, on `sembast`) and `DriveKnowledgeCloudService`, which writes and syncs. Records are tagged `kind=record` with their `recordId` and `consultationId`; folders are found by a `folder` tag (`consultations`, `consultation:<id>`, `tombstones`).

---

## Keeping devices in step

### Writing

1. A change is applied to the local copy at once, and its record goes into the **outbox**, on disk or in IndexedDB. Each sync reads the changes feed first, then uploads the outbox, so a change to a consultation deleted on another device is dropped rather than sent (D72).
2. The outbox uploads records in order. Each record's Drive file id is reserved in advance with `files.generateIds` and kept in the outbox. If an upload is sent again after a timeout, Drive refuses the duplicate id, and that counts as success. So **a record can never be stored twice**, and the fold removes duplicates anyway.
3. Upload failures are retried with exponential backoff: no network, Offline Lock, an expired token, rate limits or server errors. The **Knowledge Cloud** status item shows how many changes are waiting.
4. A streaming response is written once, when it ends. If the app stops mid-stream, only the unfinished response is lost.

### Reading

* **The changes feed** (`changes.list` from a saved page token) lists every Alembra file added or removed since the last check. With `drive.file` it lists only Alembra's own files. New records are downloaded and folded in, and the views update.
* **A new device** first saves a page token, then finds the root folder and lists and downloads every record and bundle, with a progress bar. Once that is done it switches to the changes feed. Changes made during the first download are caught because the page token was saved first.
* **The local copy is complete.** All history can be read and searched offline, and C12's search runs on it.

### Compaction

A consultation with many record files is slower to read on a new device. Once a consultation holds more than 100 loose records, or when it is archived, a device:
1. uploads a **bundle**: one file holding those records, unchanged;
2. then deletes the loose files the bundle holds, and any older bundle it fully contains.

* **Deleting a record file never deletes data.** A bundle holds the same records, so a device that sees the file disappear changes nothing.
* **Two devices compacting at once** produce two overlapping bundles. Both are valid, the fold removes the duplicates, and the next compaction merges them.

### The root folder

* *Built in C3:* `app/lib/data/drive/drive_root.dart`, over a small Drive REST client (`drive_client.dart`). The app finds or creates the folder after signing in and each time it opens; the Account view shows it, with **Open in Google Drive**.
* A device looks for the root folder before creating one. A new folder gets a description saying what it holds, and `alembra.json`: `{"format": "alembra", "schemaVersion": 1, "createdAt", "createdBy": {"app", "platform"}}`.
* **Two new devices can each create a root at the same moment.** After creating one, a device looks again. If there are two, the older one wins, with the smaller file id breaking a tie. The device that created the other root moves its files into the winner and puts its own root in the Trash.

---

## When two devices change the same thing

| Situation | What happens |
| :--- | :--- |
| **Both send a prompt** to the same consultation | Both turns are kept, in HLC order. Each records the turn it followed. The later one is marked *Sent from Chrome at the same time*, because its models didn't see the other turn. The next prompt's history includes both. |
| **Both save a Refinement** of the same turn | Both are kept as versions; the later one is current. The other device shows *A newer version from Linux desktop replaced yours*, with **Compare** and **Restore** (restoring saves a new version). |
| **A remote version arrives while the user is typing** | The draft being typed is never replaced. A banner offers **Compare** with the newer saved version. |
| **Both rename, pin, reorder or close** | The latest change wins, per field. Pins use fractional order keys (`pinnedOrder`, a number): moving a pin writes only its own key, between its new neighbours', so two devices' reorders merge into one order without moving unrelated pins. Pins with the same key sort by id, so every device shows the same order. When two neighbours' keys are too close to split, the moving device numbers every pin afresh, once. |
| **Archived on one device while another, offline, continues it** | Nothing is lost. The offline device's turns are kept. The consultation stays archived and shows *1 turn added on Linux desktop after it was archived*. |
| **Deleted permanently on one device while another holds unsent changes to it** | The tombstone wins: the deleting device uploads it to `tombstones/`, then puts the consultation's folder in Drive's Trash, where it can be recovered for 30 days, or deletes it for good when **Skip the Trash when deleting** is on (D72). The tombstone stays, so every device drops the consultation. The other device reads the changes feed before it uploads, finds the tombstone and drops those changes instead of sending them; if its upload still finds the folder gone, it reads the feed and drops them then. *Planned:* say how many were dropped, with **Keep as a new consultation**. |
| **Restored on one device, archived on the other** | The latest change wins. |
| **Two devices review the same Preference Pair** | The latest review wins. |
| **A response is still streaming on another device** | The turn shows *Answering on Linux desktop*. If that device stops before the response ends, the response shows as unfinished, and **Retry** works from any device. |
| **Two tabs or windows on the same device** | On web, one tab syncs and the others share its local copy, coordinated with the Web Locks API and a BroadcastChannel. On desktop, a lock file in the app's data folder does the same. |
| **The same settings field changed on two devices** | The latest change wins, per field. Device settings are never synced (see [What is stored where](#what-is-stored-where)). |

---

## Web and desktop

| | Web (Chrome) | Desktop (Linux first) |
| :--- | :--- | :--- |
| Sign-in | Google Identity Services in the page | System browser, loopback redirect, PKCE |
| Tokens | Access token only, renewed silently | Refresh token in the OS credential store |
| Local copy and outbox | IndexedDB, persistent storage requested | A file in the app's data folder |
| Drive calls | Fetch, from the page | dart:io HTTP |
| Several instances | Web Locks and BroadcastChannel | A lock file |
| Risk | Clearing the site's data loses changes still in the outbox; the status item warns while any are waiting | — |

The Drive code is the same Dart on both platforms (the `googleapis` package over an authenticated client). Only sign-in and the local database adapter differ.

---

## Limits and failures

* **Drive storage full:** uploads stop, the outbox keeps the changes, and the status item links to Google's storage page. Text is small: a turn of five responses is about 20 to 40 KB, so 10,000 turns use roughly 300 MB of the free 15 GB.
* **Rate limits:** a turn writes about seven records, well within Drive's per-user limits. Errors 403 `rateLimitExceeded`, 429 and 5xx are retried with backoff (three times: 0.5, 1 and 2 seconds).
* **An access token Google refuses** (401) is dropped and renewed once; if it is refused again, or cannot be renewed without the user (the web after an hour or a reload), the Account view asks to **Allow access**. Drive and Firestore share one token, so one click on either section's **Allow access** renews it and connects both: Google is asked for every scope again when Firestore lacks `datastore` (a sign-in from before it was asked for), and otherwise the token is renewed for the signed-in account. Google sets a user's access token to last one hour, which Alembra cannot change; on the web, with no refresh token kept in the browser, renewing it needs a click. So that this hourly click is not mistaken for a fault, the web names it for what it is: a banner across the workbench, and the Account view's two sections, say that for security Google requires web apps to re-authorize the sign-in token about every hour, and the button reads **Re-authorize**. A missing scope (403) keeps the **Allow access** wording.
* **Offline Lock:** Drive is on the network, so no Drive call is made while the lock is on; the app connects when it is lifted.
* **A file the user changed or broke** in the folder is skipped and reported, and the rest still loads. A record the user deleted is gone, but the state stays consistent.
* **A record from a newer Alembra** (higher `schemaVersion`) is kept but not folded. Its consultation opens read-only with **Update Alembra to see every change**.
* **Removing Alembra's access** in the Google account stops syncing, and the app asks to sign in again. The `Alembra` folder stays in the user's Drive, because `drive.file` files belong to the user.

## Deleting sensitive data

**Delete with its data** (D71 to D73) is meant to leave no copy that Alembra controls:

* **Google Drive:** the consultation's folder goes to the Trash for 30 days, or is deleted at once with **Skip the Trash when deleting**. Records are never edited, so Drive keeps no older versions of them. The tombstone left in `tombstones/` holds only the consultation's id, the device's name and the time.
* **This device:** its records are erased from the local copy at once, with any still waiting to upload, so they are never sent. The database is then compacted: on desktop its file is rewritten without them; on the web the database's history is purged.
* **Other devices:** each erases its copy the next time it syncs, and when it opens. A record that arrives later, from a device that was offline, is dropped and erased.
* **The app's memory:** the consultation leaves every view and the Dataset at once.

**Deleting a turn** (D97), from Consultation Panel 3 or the Dataset view, erases it the same way: its prompt, responses, Distillation, Refinements and Preference Pair reviews.

* **Google Drive:** its record files are deleted for good at the next sync, not sent to the Trash, since a turn's records restored without the turn would show nothing. Every device that knows a file deletes it; one already gone is skipped. A record still waiting to upload is erased before it is sent, and one erased while it was being sent has its file deleted after. The `turn.removed` record stays: it holds only the turn's id.
* **Every device:** as for a consultation, its records are erased from the local copy at once on the deleting device, and on each other device when it next syncs, and the database is compacted. A record about it that arrives later is dropped and erased.
* **Bundles:** compaction into `bundle-*` files is not built yet. When it is, a bundle must leave out the records of deleted turns, since one file cannot be partly deleted.

What it cannot reach, which a data-handling policy should cover:

* **A device that never syncs again** keeps its copy until it does: one that is signed out, switched off or lost. Signing out leaves the local copy on the device, unless **Erase this device's copy when signing out** is on (D74), which closes this gap for devices that are signed out.
* **Files already exported** (Dataset or consultation exports) are outside Alembra.
* **Frontier Model providers** keep prompts and responses under their own terms. The Local Model Gateway logs no prompts or responses; Ollama keeps none unless its debug logging (`OLLAMA_DEBUG`) is on.
* **The browser's own storage:** on the web, IndexedDB deletes the records, but the browser decides when the space on disk is reused.
* **Drive's Trash**, while **Skip the Trash when deleting** is off: anyone with access to the Google account can recover the folder for 30 days.

---

## Testing

* **The local copy's file:** `test/local_store_test.dart` writes a record to a real desktop database file, erases it, and checks that its text is gone from the file's bytes (without compaction it is not).
* **CI never calls Google.** A `FakeDrive` implements the small part of the Drive API that Alembra uses: reserving ids, creating with an id, listing by `appProperties`, downloading, moving, trashing and the changes feed. It can simulate failures, delays and duplicate uploads.
* **Two or three `DriveKnowledgeCloudService` instances over one `FakeDrive`** act as devices, each with its own clock (some deliberately skewed) and its own offline switch. Every row of [When two devices change the same thing](#when-two-devices-change-the-same-thing) is a test.
* **Property tests** apply the same records in random orders, with duplicates, and require the same state.
* **Real Drive** is used only in C15's manual verification, with a dedicated test Google account, never the user's own Drive.

---

## What this changes

* **The Consultation task list:**
  * **K4** is revised;
  * **C3** becomes Google sign-in;
  * **C4** becomes the Drive store, the local copy and sync;
  * C5, C7, C12, C13, C14 and C15 follow.

  See [Consultation_TaskList.md](../SDLC/3-Construction/Consultation_TaskList.md).
* **The Local Model Gateway** serves models only. It has no Preference Store endpoints. The Distillation endpoint (C7) builds the prompt and streams the answer, and the client stores it.
* **The C1 contract stays.** `KnowledgeCloudService` gains a stream of changes from other devices, and a sync status (waiting changes, last synced, error). A `DriveKnowledgeCloudService` implements it. The mock still backs tests and the public preview.
* **Configuration** is kept in Firestore in the user's own Google Cloud project (D75), not in Drive `config.set` records as first planned. The documents in [FirestoreSchema.md](FirestoreSchema.md) keep their fields.
* **Training** reads the same records. On Device training (ModelTraining TR steps) reads the local copy. Training in Google Cloud first copies the training set to Cloud Storage.
* **Alembra's Google Cloud project** needs:
  * the OAuth consent screen, with brand verification;
  * the Web and Desktop clients;
  * alembra.org (and `localhost` for development) as authorized origins;
  * a privacy policy and terms of service on alembra.org, which verification requires.

---

## Open questions

* **Shared Knowledge Clouds:** a team's data could live in a Shared Drive. Whose Drive holds it, and how roles map to Drive permissions, is part of Q35.
* **The remote model catalog (Q27):** without Firestore, a static JSON file published on alembra.org with each release, like the recommended Hugging Face models.
* **The changes-feed interval:** is 15 seconds in front, and none in the background, right? Is a faster interval needed while another device is streaming?

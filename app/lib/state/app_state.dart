import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';

import '../data/firestore/config_sync.dart';
import '../data/firestore/firestore_client.dart';
import '../data/firestore/firestore_project.dart';
import '../data/auth/auth_service.dart';
import '../data/consultation_share.dart';
import '../data/drive/drive_client.dart';
import '../data/drive/drive_root.dart';
import '../data/knowledge_queries.dart';
import '../data/openrouter_catalog.dart';
import '../data/repositories.dart';
import '../data/sync/drive_knowledge_cloud.dart';
import '../domain/consultation.dart';
import '../domain/models.dart';
import '../keymap/keymap.dart';
import '../platform/save_folder.dart';
import '../version.dart';
import 'edit_history.dart';

/// The views selectable from Panel 1 (docs/UX_Layout.md).
/// The vertical tabs on the right of the Consultation panel (D38).
enum ConsultationSection {
  models('Models'),
  summary('Distillation'),
  refinement('Refinement');

  const ConsultationSection(this.label);

  final String label;
}

/// The Refinement editor's modes (D103, D107): Write, the Markdown source
/// styled as it is typed; Split, the source beside its preview; Preview.
enum RefinementEditorMode { write, split, preview }

enum AppView { roster, consultation, distillation, dataset, training, memory, stewardship, account }

/// Where an unsaved change is, in the order the closing dialog lists them.
enum UnsavedArea {
  modelLibrary('Model Library'),
  consultations('Consultations'),
  distillationConfiguration('Distillation Configuration'),
  datasets('Datasets'),
  trainingPipelines('Training Pipelines');

  const UnsavedArea(this.label);

  final String label;
}

/// Something typed or changed and not saved yet, with [open] to go to it.
class UnsavedChange {
  const UnsavedChange({
    required this.area,
    required this.key,
    required this.title,
    required this.detail,
    required this.open,
  });

  final UnsavedArea area;

  /// Unique among the changes: the dialog's keys use it.
  final String key;
  final String title;
  final String detail;
  final void Function() open;
}

extension AppViewInfo on AppView {
  String get label => switch (this) {
    AppView.roster => 'Model Library',
    AppView.consultation => 'Roster Consultation',
    AppView.distillation => 'Distillation Configuration',
    AppView.dataset => 'Dataset',
    AppView.training => 'Training Pipelines',
    AppView.memory => 'Long-Term Memory',
    AppView.stewardship => 'Data Steward Review',
    AppView.account => 'Account',
  };

  /// Planned release (docs/UX_Layout.md, Panel 1 table).
  String get release => switch (this) {
    AppView.roster || AppView.consultation || AppView.distillation || AppView.dataset => '27.1',
    AppView.training || AppView.account => '27.2',
    AppView.memory => '27.3',
    AppView.stewardship => '27.4',
  };
}

enum ResponseLayout { tabbed, grid }

/// Whether Alembra can use the user's Google Drive (D50).
enum DriveStatus {
  /// Not signed in, or not tried yet.
  notConnected,
  connecting,

  /// The `Alembra` folder is found or created.
  ready,

  /// Google needs the user again: on the web after an hour or a reload, or
  /// when the user removed Alembra's access.
  accessNeeded,

  /// No network.
  offline,

  /// Offline Lock is on.
  offlineLock,
  failed,
}

/// All repositories the client depends on.
class Services {
  const Services({
    required this.gateway,
    required this.onDevice,
    required this.launcher,
    required this.roster,
    required this.knowledgeCloud,
    required this.training,
    required this.memory,
    required this.stewardship,
    required this.config,
    this.sampleData,
    this.auth = const UnavailableAuth(),
    this.clientChecker = const NoClientCheck(),
    this.driveRoot,
    this.configSync,
    this.firestoreProject,
    this.firestoreHttp,
    this.publicPreview = false,
    this.appVersion = knownAlembraVersion,
    this.cloudCost = const NoCloudCostService(),
    this.openRouter = const UnavailableOpenRouterCatalog(),
  });

  final GatewayClient gateway;

  /// The Local Model Gateway on the user's machine (G1).
  final OnDeviceService onDevice;

  /// Starts the desktop app's bundled Local Model Gateway.
  final LocalModelGatewayLauncher launcher;
  final RosterRepository roster;

  /// The user's Knowledge Cloud: every consultation, kept for the long term
  /// (Consultation K4).
  final KnowledgeCloudService knowledgeCloud;
  final TrainingService training;
  final MemoryService memory;
  final StewardshipRepository stewardship;
  final ConfigRepository config;

  /// What the Personal Knowledge Cloud costs in Google Cloud.
  final CloudCostService cloudCost;

  /// OpenRouter's public model catalog, which suggests the models to add.
  final OpenRouterCatalog openRouter;

  /// The review build's saved sample data; null with real services.
  final SampleData? sampleData;

  /// Google sign-in, the only account Alembra needs (D49).
  final AuthService auth;

  /// Checks a client pasted in Initial Setup with Google before it is kept.
  final OAuthClientChecker clientChecker;

  /// Finds or creates the `Alembra` folder in the user's Google Drive (G1);
  /// null without Google sign-in.
  final DriveRoot? driveRoot;

  /// Keeps settings and the Model Library in step with Firestore in the
  /// user's own Google Cloud project (D75); null without Google sign-in.
  final ConfigSync? configSync;

  /// The Google Cloud project whose Firestore holds them.
  final FirestoreProjectStore? firestoreProject;

  /// The HTTP client Firestore is called with; a fake in tests.
  final Dio? firestoreHttp;

  /// The public preview at alembra.org/app: sample data, no sign-in, and
  /// nothing saved (G6).
  final bool publicPreview;

  /// This build's version, compared with the Local Model Gateway's release;
  /// null in a build from source, which does not know it ([knownAlembraVersion]).
  final String? appVersion;
}

/// Client state for the whole workbench.
class AppState extends ChangeNotifier {
  AppState(this.services);

  final Services services;

  bool loaded = false;
  AppConfig config = AppConfig();

  // ── Account ──────────────────────────────────────────────────────────────

  /// The Google account signed in on this device, or null (D49).
  GoogleAccount? account;

  /// Whether the app waits for the user to finish signing in.
  bool signingIn = false;

  /// Why the last sign-in failed; null when it did not, or was cancelled.
  String? signInError;

  /// Whether the app shows the sign-in screen rather than the workbench: a
  /// build that can sign in, with no account remembered on this device. The
  /// public preview never asks (G6).
  bool get signInRequired => services.auth.available && !services.publicPreview && account == null;

  /// On the web after a reload, the remembered account's data stays hidden
  /// until Google confirms the user from a click (**Continue as …**): the
  /// browser keeps the account and a local copy, but no token. Desktop renews
  /// its token silently, so it never asks.
  bool continueRequired = false;

  /// Confirms the remembered account with Google, from a click, then opens
  /// the workbench and connects Drive and Firestore. Google offers that
  /// account; choosing another is refused. Nothing of the account is shown
  /// until Google confirms it, even offline: the screen then says Google
  /// cannot be reached, and Continue tries again.
  Future<void> continueAsAccount() async {
    if (signingIn || account == null) return;
    signingIn = true;
    signInError = null;
    signInMayBeBlocked = false;
    notifyListeners();
    try {
      await services.auth.accessToken(interactive: true);
      continueRequired = false;
      unawaited(connectDrive());
      connectFirestore();
    } on SignInException catch (e) {
      if (!e.cancelled) signInError = e.message;
      signInMayBeBlocked = e.mayBeBlocked;
    } on Object catch (e) {
      signInError = unexpectedSignInError(e);
    } finally {
      signingIn = false;
      notifyListeners();
    }
  }

  /// The user chose **Non-functional UX Review** on Initial Setup: the
  /// workbench on sample data, without signing in, for this session.
  bool uxReview = false;

  /// Whether the app shows Initial Setup: it cannot sign in with Google yet,
  /// because it has no OAuth client, and the user has not chosen the UX
  /// review. The app never opens the workbench without an account otherwise.
  bool get setupRequired => !services.publicPreview && !services.auth.available && !uxReview;

  /// Where Initial Setup keeps the OAuth clients it is given; null when the
  /// clients cannot be set while the app runs.
  OAuthSetup? get oauthSetup => switch (services.auth) {
    final OAuthSetup setup => setup,
    _ => null,
  };

  /// Keeps the OAuth clients from Initial Setup and signs in with them: the
  /// sign-in screen follows.
  Future<void> saveOAuthClients(GoogleOAuthConfig clients) async {
    final setup = oauthSetup;
    if (setup == null) return;
    await setup.save(clients);
    if (services.auth.available) uxReview = false;
    account = await services.auth.restore();
    if (account != null) {
      await _openKnowledgeFor(account);
      unawaited(connectDrive());
      connectFirestore();
    }
    notifyListeners();
  }

  /// Opens the workbench without signing in (**Non-functional UX Review**).
  void startUxReview() {
    uxReview = true;
    notifyListeners();
  }

  /// Back to Initial Setup from the UX review.
  void showInitialSetup() {
    uxReview = false;
    notifyListeners();
  }

  /// Whether Alembra can use the user's Google Drive now.
  DriveStatus driveStatus = DriveStatus.notConnected;

  /// The `Alembra` folder in the user's Drive, once found or created.
  DriveFile? driveFolder;

  /// Why Drive could not be used, when [driveStatus] is [DriveStatus.failed].
  String? driveError;

  /// Finds the `Alembra` folder in the user's Drive, creating it when it
  /// does not exist. With [interactive] (from a click) it may first ask
  /// Google for access again, which the web needs after an hour or a reload.
  /// Waits while Offline Lock is on, since Drive is on the network.
  Future<void> connectDrive({bool interactive = false}) async {
    final root = services.driveRoot;
    if (root == null || account == null || !services.auth.available || driveStatus == DriveStatus.connecting) return;
    if (offlineLock) {
      driveStatus = DriveStatus.offlineLock;
      notifyListeners();
      return;
    }
    driveStatus = DriveStatus.connecting;
    driveError = null;
    notifyListeners();
    try {
      if (interactive) await services.auth.accessToken(interactive: true);
      driveFolder = await root.ensure();
      driveStatus = DriveStatus.ready;
      // The Preference Store syncs with the folder from now on (step C4).
      if (services.knowledgeCloud case final DriveKnowledgeCloudService store) {
        store.connect(root.drive, driveFolder!.id);
      }
    } on DriveAccessNeeded {
      driveStatus = DriveStatus.accessNeeded;
    } on DriveUnreachable {
      driveStatus = DriveStatus.offline;
    } on DriveException catch (e) {
      driveStatus = DriveStatus.failed;
      driveError = e.message;
    } on SignInException catch (e) {
      driveStatus = e.cancelled ? DriveStatus.accessNeeded : DriveStatus.failed;
      driveError = e.cancelled ? null : e.message;
    }
    notifyListeners();
  }

  // ── Firestore: settings and the Model Library (D75) ───────────────────

  /// The Google Cloud project whose Firestore holds the user's configuration.
  String get firestoreProjectId => services.firestoreProject?.read() ?? '';

  /// How configuration stands with Firestore.
  FirestoreStatus get firestoreStatus =>
      services.configSync?.status.value ?? const FirestoreStatus(FirestoreState.notConfigured);

  StreamSubscription<void>? _configChanges;

  /// The Firestore problem the user should be told of after signing in, or
  /// null when there is none: no project ID yet, access not allowed,
  /// Firestore not set up in the project, or failing. Offline and Offline
  /// Lock are not problems: syncing resumes by itself.
  FirestoreState? get firestoreAttention {
    if (account == null || services.configSync == null || uxReview || services.publicPreview) return null;
    return switch (firestoreStatus.state) {
      FirestoreState.notConfigured when firestoreProjectId.isEmpty => FirestoreState.notConfigured,
      // An expired token on the web has its own prompt (googleReauthNeeded).
      FirestoreState.accessNeeded when googleReauthNeeded => null,
      final s && (FirestoreState.accessNeeded || FirestoreState.notSetUp || FirestoreState.failed) => s,
      _ => null,
    };
  }

  /// The problem the user dismissed the prompt for: it stays hidden until
  /// a different one arises.
  FirestoreState? _firestorePromptDismissed;

  /// Whether the workbench prompts about [firestoreAttention]; not in the
  /// Account view, whose Firestore section already says it.
  bool get showFirestorePrompt {
    final attention = firestoreAttention;
    return attention != null && attention != _firestorePromptDismissed && view != AppView.account;
  }

  void dismissFirestorePrompt() {
    _firestorePromptDismissed = firestoreAttention;
    notifyListeners();
  }

  /// Opens the Account view, where the Firestore section fixes the problem.
  void openFirestoreSettings() {
    if (view != AppView.account) setView(AppView.account);
  }

  /// Keeps the project ID, then connects to its Firestore.
  Future<void> setFirestoreProject(String projectId) async {
    await services.firestoreProject?.write(projectId.trim());
    connectFirestore();
    notifyListeners();
  }

  /// Starts syncing settings and the Model Library with the project's
  /// Firestore, once signed in with a project ID.
  void connectFirestore() {
    final sync = services.configSync, user = account;
    if (sync == null || user == null) return;
    final project = firestoreProjectId;
    if (project.isEmpty) {
      sync.disconnect();
      return;
    }
    sync.status.removeListener(notifyListeners);
    sync.status.addListener(notifyListeners);
    _configChanges ??= sync.remoteChanges.listen((_) => unawaited(_reloadConfiguration()));
    sync.paused = offlineLock;
    sync.connect(FirestoreClient(auth: services.auth, projectId: project, http: services.firestoreHttp), user.id);
  }

  /// Allows Google access again, from one click, for Drive and Firestore
  /// together: one token covers both. When Firestore lacks the `datastore`
  /// scope (a sign-in from before it was asked for), Google is asked for
  /// every scope again; otherwise the token is renewed, which the web needs
  /// after an hour or a reload. Google may ask which account: the same one
  /// must be chosen. Then both connect again.
  Future<void> allowGoogleAccess() async {
    final before = account;
    if (before == null) return;
    try {
      if (firestoreStatus.state == FirestoreState.accessNeeded) {
        final after = await services.auth.signIn();
        if (after.id != before.id) {
          signInError = 'That is ${after.email}. Allow access as ${before.email}.';
          await services.auth.signOut();
          account = null;
          services.configSync?.disconnect();
          await _openKnowledgeFor(null);
          notifyListeners();
          return;
        }
      } else {
        await services.auth.accessToken(interactive: true);
      }
    } on SignInException catch (e) {
      if (!e.cancelled) signInError = e.message;
      notifyListeners();
      return;
    } on Object catch (e) {
      signInError = unexpectedSignInError(e);
      notifyListeners();
      return;
    }
    signInError = null;
    _reauthPromptDismissed = false;
    connectFirestore();
    await connectDrive();
  }

  /// On the web, whether Google's sign-in token ran out: as a security
  /// precaution, Google has web apps re-authorize it about every hour, from
  /// a click, and Drive and Firestore wait until then. Desktop renews its
  /// token silently, so this is never true there.
  bool get googleReauthNeeded =>
      onWeb &&
      account != null &&
      !continueRequired &&
      (driveStatus == DriveStatus.accessNeeded ||
          (firestoreStatus.state == FirestoreState.accessNeeded && firestoreStatus.tokenExpired));

  bool _reauthPromptDismissed = false;

  /// Whether the workbench shows the re-authorization prompt: not in the
  /// Account view, which says it, and not once dismissed until the next time.
  bool get showReauthPrompt => googleReauthNeeded && !_reauthPromptDismissed && view != AppView.account;

  void dismissReauthPrompt() {
    _reauthPromptDismissed = true;
    notifyListeners();
  }

  /// Whether Drive or Firestore waits for the user to allow Google access.
  bool get googleAccessNeeded =>
      account != null &&
      (driveStatus == DriveStatus.accessNeeded || firestoreStatus.state == FirestoreState.accessNeeded);

  /// Rereads settings and the Model Library after another device changed them.
  Future<void> _reloadConfiguration() async {
    config = await services.config.load();
    _keymap = null;
    _useLocalModelGatewayUrl();
    // Connection health is this device's and is not stored: keep what was
    // found, and check the models that have no answer yet.
    final before = {for (final m in roster) m.id: m};
    roster = await services.roster.loadRoster();
    final unchecked = <RosterModel>[];
    for (final m in roster) {
      final old = before[m.id];
      if (old == null || old.health == HealthStatus.unknown || old.health == HealthStatus.checking) {
        unchecked.add(m);
      } else {
        m
          ..health = old.health
          ..healthCheckedAt = old.healthCheckedAt;
      }
    }
    if (!roster.any((m) => m.id == selectedModelId)) selectedModelId = roster.firstOrNull?.id;
    notifyListeners();
    if (unchecked.isNotEmpty) unawaited(checkHealthOf(unchecked));
  }

  /// Changes made on this device and not yet uploaded to Drive (step C4).
  int get pendingUploads => services.knowledgeCloud.syncStatus.value.pending;

  /// How the Preference Store stands with Drive: waiting changes, the last
  /// sync, and any error.
  SyncStatus get syncStatus => services.knowledgeCloud.syncStatus.value;

  StreamSubscription<void>? _remoteChanges;
  AppLifecycleListener? _lifecycle;

  /// Opens [account]'s local copy of the Preference Store (each account has
  /// its own) and shows what it holds. Without an account, the sample data
  /// of the non-functional UX review.
  Future<void> _openKnowledgeFor(GoogleAccount? account) async {
    final store = services.knowledgeCloud;
    if (store is! DriveKnowledgeCloudService) return;
    await store.openFor(account?.id);
    store.paused = offlineLock;
    await _reloadKnowledge();
  }

  /// Rereads consultations and pairs, after another device's changes arrive
  /// or the account changes. A turn still answering here keeps its live
  /// object, so its stream goes on showing; a new consultation not stored
  /// yet stays. A turn another device is answering is not live here: it is
  /// replaced, so its answers show as that device records them.
  Future<void> _reloadKnowledge() async {
    bool live(Turn t) => _distillations.containsKey(t.id) || t.responses.any(_liveResponses.contains);
    final liveTurns = {
      for (final c in conversations)
        for (final t in c.turns)
          if (live(t)) t.id: t,
    };
    final fresh = await _loadConsultations();
    for (final c in fresh) {
      for (var i = 0; i < c.turns.length; i++) {
        if (liveTurns[c.turns[i].id] case final t?) c.turns[i] = t;
      }
    }
    final ids = {for (final c in fresh) c.id};
    final unsaved = conversations.where((c) => !ids.contains(c.id) && !_stored.contains(c.id)).toList();
    conversations = [...unsaved, ...fresh.where((c) => !c.isRemoved)];
    keptConsultations = [...fresh.where((c) => c.isRemoved)];
    _stored
      ..clear()
      ..addAll(ids);
    pairs = await services.knowledgeCloud.listPairs();
    if (!conversations.any((c) => c.id == selectedConversationId)) {
      final first = consultationsIn(collaborationTab).firstOrNull;
      selectedConversationId = first?.id;
      selectedTurnId = first?.turns.lastOrNull?.id;
    }
    notifyListeners();
  }

  /// Listens for other devices' changes and the sync status, once.
  void _listenToKnowledgeCloud() {
    final store = services.knowledgeCloud;
    _remoteChanges ??= store.remoteChanges.listen((_) => unawaited(_reloadKnowledge()));
    store.syncStatus.removeListener(notifyListeners);
    store.syncStatus.addListener(notifyListeners);
    // Drive is read at once when the app comes back to the front.
    if (store is DriveKnowledgeCloudService) {
      _lifecycle ??= AppLifecycleListener(onResume: () => unawaited(store.sync()));
    }
  }

  /// Signs in with Google: the system browser on the desktop, Google's window
  /// on the web.
  Future<void> signIn() async {
    if (signingIn) return;
    signingIn = true;
    signInError = null;
    signInMayBeBlocked = false;
    notifyListeners();
    try {
      account = await services.auth.signIn();
      await _openKnowledgeFor(account);
      unawaited(connectDrive());
      connectFirestore();
    } on SignInException catch (e) {
      signInError = e.cancelled ? null : e.message;
      signInMayBeBlocked = e.mayBeBlocked;
    } on Object catch (e) {
      // A fault in the sign-in plugin itself, never silent (D75 web check).
      signInError = unexpectedSignInError(e);
    } finally {
      signingIn = false;
      notifyListeners();
    }
  }

  /// The last sign-in ended in a way a Google Workspace administrator's block
  /// may explain (a closed window, Cancel, a timeout, a refusal): the sign-in
  /// screen offers help on what to ask them.
  bool signInMayBeBlocked = false;

  /// The OAuth client ID this copy of Alembra signs in with on this platform,
  /// which an administrator needs to allow it; null when unknown.
  String? get signInClientId {
    if (services.auth case final OAuthSetup setup) {
      final id = onWeb ? setup.config.webClientId : setup.config.desktopClientId;
      return id.isEmpty ? null : id;
    }
    return null;
  }

  /// Stops waiting for the browser.
  void cancelSignIn() => services.auth.cancelSignIn();

  /// Signs out of Google on this device: forgets the account and its tokens.
  /// The app then shows the sign-in screen.
  Future<void> signOut() async {
    final signedOut = account;
    await services.auth.signOut();
    account = null;
    services.configSync?.disconnect();
    // With the setting on, this device's copy of settings and the Model
    // Library is erased too (D74, D75).
    if (signedOut != null && config.wipeLocalCopyOnSignOut && services.configSync != null) {
      await services.configSync!.forget(signedOut.id);
      await _reloadConfiguration();
    }
    // With the setting on, this device's copy is erased, not just closed (D74).
    if (services.knowledgeCloud case final DriveKnowledgeCloudService store when config.wipeLocalCopyOnSignOut) {
      await store.wipe();
    }
    await _openKnowledgeFor(null);
    signInError = null;
    continueRequired = false;
    driveStatus = DriveStatus.notConnected;
    driveFolder = null;
    driveError = null;
    notifyListeners();
  }

  // ── Workbench ────────────────────────────────────────────────────────────
  AppView view = AppView.consultation;
  bool sidePanelVisible = true;
  bool offlineLock = false;

  /// Blind Mode in the selected consultation; the user's default when none
  /// is selected. Each consultation keeps its own.
  bool get blindMode => selectedConversation?.blindMode ?? config.blindModeDefault;

  // ── Roster ───────────────────────────────────────────────────────────────
  List<RosterModel> roster = [];
  String? selectedModelId;

  /// The model category whose management page Panel 3 shows in the Model
  /// Library view, in place of a model's details. Null shows the selected model.
  LlmType? managedCategory;

  /// Downloads running now, by the display name each model is added under.
  final Map<String, PullJob> pulls = {};
  final Map<String, StreamSubscription<PullProgress>> _pullSubscriptions = {};

  /// Models just downloaded whose details offer to add them to the Model
  /// Roster or the Active Roster (step A5), until either is chosen or the
  /// offer is dismissed.
  final Set<String> installOffers = {};

  /// The smoke test run when each model finished downloading (step A9), by
  /// model id; absent while it runs.
  final Map<String, ValidationResult> smokeTests = {};

  /// The Local Model Gateway and the machine it runs on, or null when it cannot be
  /// reached. Its machine is "this device" for On Device models (G2).
  LocalModelGatewayInfo? localModelGateway;

  /// The last check of the Local Model Gateway, which the status bar shows;
  /// null until it has been checked.
  DoctorCheck? localModelGatewayCheck;

  /// The Local Model Gateway offers another interface than this client needs.
  /// The workbench explains it in a modal, once for each mismatch
  /// ([explainedLocalModelGatewayMismatch]), and the Doctor offers it again.
  LocalModelGatewayMismatch? localModelGatewayMismatch;

  /// The [LocalModelGatewayMismatch.key] the user has already been shown.
  String? explainedLocalModelGatewayMismatch;

  void markLocalModelGatewayMismatchExplained(LocalModelGatewayMismatch m) {
    explainedLocalModelGatewayMismatch = m.key;
  }

  /// The URL the desktop app's own Local Model Gateway answers at, when it
  /// started one on another port than the one in Settings (step B7).
  String? _startedLocalModelGatewayUrl;

  /// Why the Local Model Gateway could not be started; null when it was, or
  /// was not tried.
  String? localModelGatewayStartError;
  bool _startedWithApp = false;

  /// The Local Model Gateway URL in use: the one this app started it at, or
  /// the one in Settings.
  String get localModelGatewayUrl => _startedLocalModelGatewayUrl ?? config.localModelGatewayUrl;

  // ── Local Device Doctor ──────────────────────────────────────────────────

  /// Panel 3 of the Model Library view shows the Local Device Doctor.
  bool doctorOpen = false;

  /// The Doctor check to bring into view and highlight, when the Doctor was
  /// opened from a problem elsewhere.
  String? doctorFocus;

  /// The critical problem that stops On Device models from working on this
  /// device now: the Local Model Gateway unreachable, or Ollama not running. Null
  /// when they can run (or before the first check).
  DoctorCheck? deviceBlocker;

  /// The Local Model Gateway check, made by the client, then the Local Model Gateway's
  /// own checks; empty before the first run.
  List<DoctorCheck> doctorChecks = [];
  bool doctorRunning = false;
  DateTime? doctorRanAt;

  /// Checks being run again, or fixed, now.
  final Set<String> doctorBusy = {};

  /// Set by the UX review build's simulator to show the web or desktop
  /// version of platform-specific screens; null follows the real platform.
  bool? get simulateWeb => _simulateWeb;
  bool? _simulateWeb;
  set simulateWeb(bool? web) {
    _simulateWeb = web;
    _keymap = null; // Its tooltips depend on the platform.
  }

  /// Whether the app runs in a browser, so it cannot start programs (G1).
  bool get onWeb => simulateWeb ?? kIsWeb;

  /// Whether the user can start the Local Model Gateway from the app: desktop only.
  bool get canStartLocalModelGateway => !onWeb && services.launcher.canStart;

  // ── Consultation ─────────────────────────────────────────────────────────
  List<Conversation> conversations = [];

  /// Consultations deleted from Alembra's lists with their data kept (D71).
  /// Their data still counts as training data, so the Dataset view lists
  /// them; nothing else does.
  List<Conversation> keptConsultations = [];
  String? selectedConversationId;
  String? selectedTurnId;
  int activeResponseIndex = 0;
  ResponseLayout layout = ResponseLayout.tabbed;
  double consultationCost = 0;

  /// Counts one answer's cost in [consultationCost]: an estimate that grows as
  /// it streams, replaced once its usage arrives by what OpenRouter charged or,
  /// reached directly, by its price for the tokens the provider counted.
  void Function(CompletionEvent) _costMeter(RosterModel model) {
    var counted = 0.0;
    var pieces = 0;
    return (event) {
      final cost = switch (event) {
        CompletionText() => model.estimatedCost(tokens: ++pieces),
        CompletionUsage(:final cost, :final promptTokens, :final tokens) =>
          cost ?? model.estimatedCost(promptTokens: promptTokens ?? 0, tokens: tokens ?? pieces),
      };
      consultationCost += cost - counted;
      counted = cost;
    };
  }

  /// Each turn's response streams, by turn id.
  final Map<String, List<StreamSubscription<Object>>> _streams = {};

  /// The responses this session is streaming now. A response still waiting
  /// or streaming that is not here was interrupted ([responseInterrupted]).
  final Set<ModelResponse> _liveResponses = {};

  /// Turns sent with Consult whose Distillation has not finished: Stop can
  /// withdraw them.
  final Set<String> _consulting = {};
  int _ids = 1000;

  /// Starts new ids (`m1003`, `c1004`, …) above every id in [ids], so a model,
  /// consultation or pair made after a restart never takes the id of a saved
  /// one: two models with one id would share a saved entry, and a click on
  /// one would act on the other.
  void _idsAbove(Iterable<String> ids) {
    for (final id in ids) {
      final n = int.tryParse(RegExp(r'^[a-z]+(\d+)$').firstMatch(id)?.group(1) ?? '');
      if (n != null && n >= _ids) _ids = n + 1;
    }
  }

  /// An id no other device makes: consultations and turns are synced, so
  /// a counter alone could collide (step C4). Such as `c1004-mj3x9k2a-q7f1`.
  String _uniqueId(String prefix) {
    final n = _ids++;
    final time = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final rnd = [for (var i = 0; i < 4; i++) 'abcdefghijklmnopqrstuvwxyz0123456789'[_idRandom.nextInt(36)]].join();
    return '$prefix$n-$time-$rnd';
  }

  final _idRandom = Random();

  // ── Dataset ──────────────────────────────────────────────────────────────
  List<PreferencePair> pairs = [];

  /// What Dataset Panel 2's search holds: matched against each
  /// consultation's description, tags and prompts.
  String datasetSearch = '';

  /// What Dataset Panel 2's search matches, picked above the search field.
  DatasetSearchField datasetSearchField = DatasetSearchField.descriptionAndTags;

  void setDatasetSearchField(DatasetSearchField field) {
    datasetSearchField = field;
    datasetScopeId = null;
    notifyListeners();
  }

  /// The one consultation Dataset Panel 2 lists, when opened from its
  /// Consultation panel; editing the search lists all again.
  String? datasetScopeId;

  /// How many datasets there are in all, listed or not: every consultation
  /// with turns, kept ones included.
  int get datasetTotal => [...conversations, ...keptConsultations].where((c) => c.turns.isNotEmpty).length;

  /// The consultation whose dataset Dataset Panel 3 shows.
  String? selectedDatasetId;

  // ── Training ─────────────────────────────────────────────────────────────
  List<Checkpoint> checkpoints = [];
  bool training = false;
  List<double> losses = [];
  String? selectedCheckpointVersion;

  /// The model whose Training Pipeline Training Panel 3 shows (D84).
  String? selectedPipelineId;

  /// The model the current training run trains.
  String? trainingModelId;
  StreamSubscription<double>? _trainSub;
  static const trainingSteps = 60;

  // ── Memory ───────────────────────────────────────────────────────────────
  List<MemorySource> memorySources = [];
  List<BaseModelRelease> baseModelFeed = [];
  bool ragEnabled = true;
  String? selectedMemorySourceId;
  String? rehydratingModel;

  // ── Stewardship ──────────────────────────────────────────────────────────
  List<StewardItem> stewardQueue = [];
  String? selectedStewardItemId;

  /// Review build: forgets every change and starts again from the sample data.
  Future<void> resetSampleData() async {
    final sample = services.sampleData;
    if (sample == null) return;
    await sample.reset();
    offlineLock = false;
    deviceBlocker = null;
    doctorOpen = false;
    doctorFocus = null;
    doctorChecks = [];
    for (final sub in _pullSubscriptions.values) {
      await sub.cancel();
    }
    _pullSubscriptions.clear();
    pulls.clear();
    failedPulls.clear();
    _pullRetries.clear();
    installOffers.clear();
    smokeTests.clear();
    smokeTesting.clear();
    loadingModels.clear();
    loadedHere = null;
    installedHere = null;
    _missing = {};
    hardwareHere = null;
    ollamaUpdateError = null;
    managedCategory = null;
    if (services.knowledgeCloud case final SampleData store) await store.reset();
    await load();
  }

  Future<void> load() async {
    account = services.publicPreview ? null : await services.auth.restore();
    if (services.knowledgeCloud case final DriveKnowledgeCloudService store) {
      await store.openFor(account?.id);
    }
    _listenToKnowledgeCloud();
    config = await services.config.load();
    _useLocalModelGatewayUrl();
    _keymap = null;
    roster = await services.roster.loadRoster();
    // Before anything adds a model: syncing with Ollama below can.
    _idsAbove(roster.map((m) => m.id));
    await _startWithApp();
    // Before health checks, so On Device models read as offline when this
    // device cannot run them.
    await checkDeviceReadiness(recheckModels: false);
    final all = await _loadConsultations();
    conversations = [...all.where((c) => !c.isRemoved)];
    keptConsultations = [...all.where((c) => c.isRemoved)];
    _stored
      ..clear()
      ..addAll(all.map((c) => c.id));
    pairs = await services.knowledgeCloud.listPairs();
    checkpoints = await services.training.loadCheckpoints();
    memorySources = await services.memory.loadSources();
    baseModelFeed = await services.memory.loadBaseModelFeed();
    stewardQueue = await services.stewardship.loadQueue();
    _idsAbove([
      for (final c in all) ...[c.id, for (final t in c.turns) t.id],
      for (final p in pairs) p.id,
      for (final s in memorySources) s.id,
      for (final i in stewardQueue) i.id,
    ]);
    selectedModelId = roster.firstOrNull?.id;
    // The first consultation Panel 2's tab lists, which Panel 3 then shows.
    final first = consultationsIn(collaborationTab).firstOrNull;
    selectedConversationId = first?.id;
    if (first != null) _touchConversation(first.id);
    selectedTurnId = first?.turns.lastOrNull?.id;
    selectedCheckpointVersion = checkpoints.firstOrNull?.version;
    selectedMemorySourceId = memorySources.firstOrNull?.id;
    selectedStewardItemId = stewardQueue.firstOrNull?.id;
    // On the web, a remembered account with no token waits for Continue.
    continueRequired =
        onWeb && account != null && !uxReview && services.auth.available && await services.auth.accessToken() == null;
    loaded = true;
    notifyListeners();
    // Connection health is checked on startup (docs/UX_Layout.md, Connection health).
    unawaited(checkAllHealth());
    unawaited(refreshCloudCost());
    if (account != null && !continueRequired) {
      unawaited(connectDrive());
      connectFirestore();
    }
  }

  // ── Workbench actions ────────────────────────────────────────────────────

  /// Views shown at the top of Panel 1. There is one Alembra: every view is
  /// shown, except Data Steward Review, which only Data Stewards see (Q35).
  List<AppView> get visibleViews => [
    AppView.roster,
    AppView.consultation,
    // Below Roster Consultation, whose turns it distills (D70).
    AppView.distillation,
    AppView.dataset,
    AppView.training,
    // Long-Term Memory returns when its implementation begins (27.3).
    if (config.isDataSteward) AppView.stewardship,
  ];

  void setView(AppView v) {
    if (view == v) {
      // Clicking the active glyph toggles Panel 2, as in VS Code.
      sidePanelVisible = !sidePanelVisible;
    } else {
      view = v;
      sidePanelVisible = true;
    }
    notifyListeners();
  }

  void toggleSidePanel() {
    sidePanelVisible = !sidePanelVisible;
    notifyListeners();
  }

  void toggleOfflineLock() {
    offlineLock = !offlineLock;
    // The Local Model Gateway enforces the lock on Hugging Face requests (B3).
    // The Doctor's Hugging Face check is skipped while the lock is on.
    unawaited(
      services.onDevice.setOfflineLock(offlineLock).then((_) => doctorOpen ? runDoctor() : null).catchError((_) {}),
    );
    // Drive waits under the lock, and is reached again when it is lifted.
    if (offlineLock && driveStatus != DriveStatus.notConnected) driveStatus = DriveStatus.offlineLock;
    if (!offlineLock && driveStatus == DriveStatus.offlineLock) unawaited(connectDrive());
    if (services.knowledgeCloud case final DriveKnowledgeCloudService store) store.paused = offlineLock;
    services.configSync?.paused = offlineLock;
    notifyListeners();
  }

  /// Turns Blind Mode on or off in the selected consultation only, starting
  /// one when none is selected.
  void toggleBlindMode() {
    if (selectedConversation == null) newConversation();
    final c = selectedConversation!;
    c.blindMode = !c.blindMode;
    // A consultation not stored yet keeps it when it is stored.
    if (_stored.contains(c.id)) _persist((s) => s.setBlindMode(c.id, c.blindMode));
    notifyListeners();
  }

  /// Getting started is offered each time Alembra opens, until Don't show
  /// this again is chosen; the choice follows the user to every device. The
  /// public preview, where newcomers arrive without signing in and nothing is
  /// saved, offers it on each visit.
  bool get offerGettingStarted =>
      !_gettingStartedOfferedThisSession &&
      (services.publicPreview || (account != null && !config.gettingStartedDismissed));
  bool _gettingStartedOfferedThisSession = false;

  /// Don't show this again can be chosen only where it is saved.
  bool get canDismissGettingStarted => !services.publicPreview && account != null;

  /// Records that Getting started was offered since Alembra opened.
  void gettingStartedOffered() => _gettingStartedOfferedThisSession = true;

  /// Don't show this again: Getting started is no longer offered when Alembra
  /// opens, on any device.
  Future<void> dismissGettingStarted() => saveConfig(config.copy()..gettingStartedDismissed = true);

  Future<void> saveConfig(AppConfig next) async {
    final urlChanged = next.localModelGatewayUrl != config.localModelGatewayUrl;
    config = next;
    _keymap = null;
    await services.config.save(next);
    if (!visibleViews.contains(view) && view != AppView.account) {
      view = AppView.consultation;
    }
    notifyListeners();
    if (urlChanged) {
      // The user's choice wins over the port the app's own copy got.
      _startedLocalModelGatewayUrl = null;
      _useLocalModelGatewayUrl();
      unawaited(checkDeviceReadiness());
    }
  }

  /// Points a real Local Model Gateway client at [localModelGatewayUrl].
  void _useLocalModelGatewayUrl() {
    if (services.onDevice case final LocalModelGatewayEndpoint endpoint) {
      endpoint.baseUrl = localModelGatewayUrl;
    }
  }

  /// Desktop: starts the bundled Local Model Gateway when the app opens,
  /// unless one already answers at the URL in Settings (step B7).
  Future<void> _startWithApp() async {
    if (_startedWithApp || !services.launcher.startsWithApp) return;
    _startedWithApp = true;
    if (config.localModelGatewayUrl.isNotEmpty) {
      try {
        await services.onDevice.status();
        return;
      } on Exception {
        // Not running, or another program has its port: start it, on a free
        // port if need be.
      }
    }
    await _launch();
  }

  /// Starts the bundled Local Model Gateway and points the client at it.
  Future<void> _launch() async {
    try {
      _startedLocalModelGatewayUrl = await services.launcher.start() ?? _startedLocalModelGatewayUrl;
      localModelGatewayStartError = null;
      _useLocalModelGatewayUrl();
    } catch (e) {
      localModelGatewayStartError = '$e';
    }
  }

  /// Stops the Local Model Gateway this app started, when the app closes.
  Future<void> stopLocalModelGateway() => services.launcher.stop();

  // ── Roster actions ───────────────────────────────────────────────────────

  /// The Knowledge Cloud models being trained now, continually or in batches.
  /// Capture never depends on this (D36).
  List<RosterModel> get trainingModels => roster.where((m) => m.isTraining).toList();

  /// Sets whether, and how, [m] is trained. An OpenRouter Model cannot be trained.
  void setTrainingMode(RosterModel m, TrainingMode mode, {RecurrenceRule? schedule}) {
    if (!m.llmType.isKnowledgeCloud && mode != TrainingMode.off) return;
    updateModel(m, (x) {
      x.trainingMode = mode;
      if (schedule != null) x.trainingSchedule = schedule;
    });
  }

  RosterModel? modelById(String id) => roster.where((m) => m.id == id).firstOrNull;

  RosterModel? get selectedModel => selectedModelId == null ? null : modelById(selectedModelId!);

  List<RosterModel> get activeRoster => roster.where((m) => m.active).toList();

  /// The Model Roster above the composer: the models checked in the Roster
  /// column of the Model Library.
  List<RosterModel> get rosterBar => roster.where((m) => m.inRosterBar).toList();

  /// Whether Offline Lock blocks [m]: every model but On Device Knowledge Cloud ones reaches
  /// the network, Knowledge Cloud LLMs included.
  bool blockedByOfflineLock(RosterModel m) => offlineLock && m.llmType != LlmType.onDevice;

  void selectModel(String id) {
    selectedModelId = id;
    managedCategory = null;
    doctorOpen = false;
    notifyListeners();
  }

  /// Opens the management page of a model category in Panel 3: adding,
  /// changing and removing that category's models (docs/UX_Layout.md).
  void manageCategory(LlmType type) {
    view = AppView.roster;
    managedCategory = type;
    doctorOpen = false;
    notifyListeners();
    if (type == LlmType.onDevice) unawaited(checkDeviceReadiness());
  }

  /// Opens the Local Device Doctor in Panel 3 and runs every check. [focus]
  /// brings one check into view and highlights it.
  void openDoctor({String? focus}) {
    view = AppView.roster;
    managedCategory = null;
    doctorOpen = true;
    doctorFocus = focus;
    notifyListeners();
    unawaited(runDoctor());
  }

  /// Whether [m] is an On Device model whose weights are on another machine
  /// (D42). Unknown, so false, while the Local Model Gateway cannot be reached; a
  /// model with no recorded device counts as this device until one claims it.
  bool isOnOtherDevice(RosterModel m) {
    final here = localModelGateway?.deviceId;
    return m.llmType == LlmType.onDevice && m.deviceId != null && here != null && m.deviceId != here;
  }

  /// The Hugging Face repositories, lowercased, that On Device models in the
  /// Model Library on this device were pulled from, in any quantization: the
  /// Recommended tab leaves them out. Ollama names them
  /// `hf.co/{owner}/{repo}:{quant}`.
  Set<String> get onDeviceRepoIds => {
    for (final m in roster)
      if (m.llmType == LlmType.onDevice && !isOnOtherDevice(m)) ?hfRepoOf(m.providerModelId),
  };

  /// Checks the two things On Device models cannot work without: the Device
  /// Gateway, then Ollama. Updates [deviceBlocker].
  Future<void> checkDeviceReadiness({bool recheckModels = true}) async {
    final gateway = await _checkLocalModelGateway();
    DoctorCheck? blocker = gateway.status == CheckStatus.fail ? gateway : null;
    if (blocker == null) {
      try {
        final ollama = await services.onDevice.recheck(DoctorCheckIds.ollama);
        if (ollama.status == CheckStatus.fail) blocker = ollama;
      } on LocalModelGatewayUnreachableException {
        blocker = await _checkLocalModelGateway();
      }
    }
    _setBlocker(blocker, recheckModels: recheckModels);
  }

  /// The blocker the Doctor's latest results show.
  void _blockerFromDoctor() {
    final critical = doctorChecks.where(
      (c) =>
          (c.id == DoctorCheckIds.localModelGateway || c.id == DoctorCheckIds.ollama) && c.status == CheckStatus.fail,
    );
    _setBlocker(critical.firstOrNull);
  }

  void _setBlocker(DoctorCheck? blocker, {bool recheckModels = true}) {
    final changed = blocker?.id != deviceBlocker?.id;
    deviceBlocker = blocker;
    // What Ollama holds can be listed only while it and the Local Model Gateway run.
    if (blocker == null) {
      unawaited(refreshInstalled());
      unawaited(refreshLoaded());
    } else {
      installedHere = null;
      loadedHere = null;
    }
    if (blocker == null && hardwareHere == null) unawaited(_loadHardware());
    notifyListeners();
    // On Device models go offline, or come back, with their device.
    if (changed && recheckModels) {
      unawaited(checkHealthOf(roster.where((m) => m.llmType == LlmType.onDevice).toList()));
    }
  }

  /// The client's own check of the Local Model Gateway, which every other check
  /// runs through.
  Future<DoctorCheck> _checkLocalModelGateway() async => localModelGatewayCheck = await _askLocalModelGateway();

  /// Checks the Local Model Gateway and asks it for the hosted model keys.
  Future<void> refreshLocalModelGateway() => Future.wait([checkDeviceReadiness(), refreshProviderKeys()]);

  Future<DoctorCheck> _askLocalModelGateway() async {
    const id = DoctorCheckIds.localModelGateway;
    final label = DoctorCheckIds.label(id);
    final url = localModelGatewayUrl;
    if (url.isEmpty) {
      localModelGateway = null;
      localModelGatewayMismatch = null;
      return DoctorCheck(
        id: id,
        label: label,
        status: CheckStatus.fail,
        measured: 'No URL set',
        message: 'Set the Local Model Gateway URL in Settings.',
        remediationId: Remediations.setLocalModelGatewayUrl,
      );
    }
    try {
      final info = await services.onDevice.status();
      localModelGateway = info;
      final measured = '${info.version} · ${info.deviceName} · $url';
      if (info.api != localModelGatewayApi) {
        final mismatch = LocalModelGatewayMismatch(
          info: info,
          needed: localModelGatewayApi,
          url: url,
          startedByApp: _startedLocalModelGatewayUrl != null && url == _startedLocalModelGatewayUrl,
          builtFromSource: services.appVersion == null,
        );
        localModelGatewayMismatch = mismatch;
        return DoctorCheck(
          id: id,
          label: label,
          // Too old, it lacks routes the client calls: On Device models cannot
          // answer. Too new, it most likely still serves this client.
          status: mismatch.gatewayOutOfDate ? CheckStatus.fail : CheckStatus.warn,
          measured: mismatch.gatewayOutOfDate ? 'Out of date: $measured' : 'Newer than Alembra: $measured',
          message: mismatch.gatewayOutOfDate
              ? 'This Local Model Gateway is older than this copy of Alembra needs, so On Device models cannot answer. '
                    'Update it.'
              : 'This Local Model Gateway is newer than this copy of Alembra. Update Alembra.',
          remediationId: Remediations.updateLocalModelGateway,
        );
      }
      localModelGatewayMismatch = null;
      final appVersion = services.appVersion;
      if (appVersion != null && !sameRelease(info.version, appVersion)) {
        return DoctorCheck(
          id: id,
          label: label,
          status: CheckStatus.warn,
          measured: measured,
          message:
              'This Local Model Gateway is version ${info.version} and Alembra is $appVersion. '
              'Install the Local Model Gateway again to bring it up to date.',
          remediationId: Remediations.installLocalModelGateway,
        );
      }
      return DoctorCheck(id: id, label: label, status: CheckStatus.pass, measured: measured, message: 'Ready.');
    } on LocalModelGatewayException {
      localModelGateway = null;
      localModelGatewayMismatch = null;
      return DoctorCheck(
        id: id,
        label: label,
        status: CheckStatus.fail,
        measured: 'Something else answers at $url',
        message: 'Another program answers at this URL, not the Local Model Gateway. Check the URL in Settings.',
        remediationId: Remediations.setLocalModelGatewayUrl,
      );
    } on LocalModelGatewayUnreachableException catch (e) {
      localModelGateway = null;
      localModelGatewayMismatch = null;
      if (e.localNetworkDenied && onWeb) {
        return DoctorCheck(
          id: id,
          label: label,
          status: CheckStatus.fail,
          measured: 'Blocked by the browser',
          message: 'The browser does not allow this page to reach the Local Model Gateway on your computer.',
          remediationId: Remediations.allowLocalNetwork,
        );
      }
      return DoctorCheck(
        id: id,
        label: label,
        status: CheckStatus.fail,
        measured: 'Not reachable at $url',
        message: onWeb
            ? 'Install the Local Model Gateway on this computer, or start it if it is installed.'
            : switch (localModelGatewayStartError) {
                final error? => 'The Local Model Gateway could not be started: $error',
                null => 'The Local Model Gateway is not running.',
              },
        remediationId: onWeb ? Remediations.installLocalModelGateway : Remediations.startLocalModelGateway,
      );
    }
  }

  static DoctorCheck _skipped(String id) => DoctorCheck(
    id: id,
    label: DoctorCheckIds.label(id),
    status: CheckStatus.skipped,
    measured: 'Not checked',
    message: 'Skipped: the Local Model Gateway is not reachable.',
  );

  /// Runs every Local Device Doctor check: the Local Model Gateway first, then,
  /// if it answers, its own checks; otherwise they are skipped.
  Future<void> runDoctor() async {
    if (doctorRunning) return;
    doctorRunning = true;
    notifyListeners();
    final gateway = await _checkLocalModelGateway();
    List<DoctorCheck> rest;
    if (gateway.status != CheckStatus.fail) {
      try {
        rest = await services.onDevice.runDoctor();
      } on LocalModelGatewayUnreachableException {
        rest = [for (final id in DoctorCheckIds.all) _skipped(id)];
      }
    } else {
      rest = [for (final id in DoctorCheckIds.all) _skipped(id)];
    }
    doctorChecks = [gateway, ...rest];
    doctorRanAt = DateTime.now();
    doctorRunning = false;
    _blockerFromDoctor();
  }

  /// Runs one check again. The Local Model Gateway check runs them all again,
  /// because every other check depends on it.
  Future<void> recheck(String id) async {
    if (id == DoctorCheckIds.localModelGateway) return runDoctor();
    await _busy(id, () async {
      try {
        _replaceCheck(await services.onDevice.recheck(id));
        _blockerFromDoctor();
      } on LocalModelGatewayUnreachableException {
        await runDoctor();
      }
    });
  }

  void _replaceCheck(DoctorCheck check) {
    final i = doctorChecks.indexWhere((c) => c.id == check.id);
    if (i >= 0) doctorChecks[i] = check;
  }

  Future<void> _busy(String id, Future<void> Function() work) async {
    doctorBusy.add(id);
    notifyListeners();
    try {
      await work();
    } finally {
      doctorBusy.remove(id);
      notifyListeners();
    }
  }

  /// Desktop: starts the bundled Local Model Gateway, then checks again.
  Future<void> startLocalModelGateway() async {
    await _busy(DoctorCheckIds.localModelGateway, _launch);
    await runDoctor();
  }

  /// Starts Ollama through the Local Model Gateway, then checks it again. Returns
  /// an error message when it could not be started.
  Future<String?> startOllama() async {
    String? error;
    await _busy(DoctorCheckIds.ollama, () async {
      try {
        await services.onDevice.startOllama();
      } catch (e) {
        error = 'Ollama could not be started: $e';
      }
      _replaceCheck(await services.onDevice.recheck(DoctorCheckIds.ollama));
      // Also started from the blocker line, when the Doctor has not run.
      await checkDeviceReadiness();
    });
    return error;
  }

  /// The Ollama update in progress, or null.
  OllamaUpdateProgress? ollamaUpdate;

  /// Why the last Ollama update did not finish, or null.
  String? ollamaUpdateError;

  /// Updates Ollama through the Local Model Gateway, showing its progress in
  /// the Doctor, then checks Ollama and the device again.
  void updateOllama() {
    if (ollamaUpdate != null) return;
    ollamaUpdate = const OllamaUpdateProgress(phase: OllamaUpdatePhase.downloading);
    ollamaUpdateError = null;
    doctorBusy.add(DoctorCheckIds.ollama);
    notifyListeners();
    Future<void> finish() async {
      try {
        _replaceCheck(await services.onDevice.recheck(DoctorCheckIds.ollama));
        await checkDeviceReadiness();
      } catch (_) {}
      ollamaUpdate = null;
      doctorBusy.remove(DoctorCheckIds.ollama);
      notifyListeners();
    }

    services.onDevice.updateOllama().listen(
      (p) {
        ollamaUpdate = p;
        notifyListeners();
      },
      onError: (Object e) {
        ollamaUpdateError = e is OllamaUpdateException ? e.message : 'Ollama could not be updated: $e';
        unawaited(finish());
      },
      onDone: () => unawaited(finish()),
      cancelOnError: true,
    );
  }

  /// Sends a Hugging Face token to the Local Model Gateway, which validates and
  /// keeps it (G6). Returns whether Hugging Face accepted it, or throws
  /// [OfflineLockedException] under Offline Lock.
  Future<bool> setHfToken(String token) async {
    var valid = false;
    await _busy(DoctorCheckIds.hfToken, () async {
      valid = await services.onDevice.setHfToken(token);
      _replaceCheck(await services.onDevice.recheck(DoctorCheckIds.hfToken));
    });
    return valid;
  }

  // ── Hosted model keys and routes (D124) ──────────────────────────────────

  /// Each hosted-model provider's key status, OpenRouter first; empty until
  /// the Local Model Gateway has been asked, or when it cannot be.
  List<ProviderKey> providerKeys = const [];

  /// How each hosted model is reached, by OpenRouter ID, as last asked.
  final hostedRoutes = <String, HostedRoute>{};

  /// The key status for [provider], if known.
  ProviderKey? providerKey(String provider) => providerKeys.where((k) => k.id == provider).firstOrNull;

  /// Asks the Local Model Gateway for every provider's key status.
  Future<void> refreshProviderKeys() async {
    try {
      providerKeys = await services.onDevice.providerKeys();
    } catch (_) {
      providerKeys = const [];
    }
    notifyListeners();
  }

  /// Sends a provider's key to the Local Model Gateway, which checks it with
  /// the provider and keeps it; an empty key removes it. Returns whether it
  /// was accepted. Routes and the hosted models' health are checked again,
  /// since a key can change how each is reached.
  Future<bool> setProviderKey(String provider, String key) async {
    final accepted = await services.onDevice.setProviderKey(provider, key);
    await _providerKeysChanged();
    return accepted;
  }

  Future<void> _providerKeysChanged() async {
    hostedRoutes.clear();
    await refreshProviderKeys();
    unawaited(checkHealthOf(roster.where((m) => m.llmType == LlmType.frontierSaas).toList()));
  }

  /// Starts connecting OpenRouter with OAuth PKCE (D124): the URL to open in
  /// the browser and the `state` to follow with [openRouterConnectProgress].
  Future<({String url, String state})> connectOpenRouter() => services.onDevice.connectOpenRouter();

  /// How a connection is going; once it is `connected`, the keys, routes and
  /// hosted models' health are checked again, as after [setProviderKey].
  Future<OpenRouterConnectProgress> openRouterConnectProgress(String state) async {
    final progress = await services.onDevice.openRouterConnectProgress(state);
    if (progress.connected) await _providerKeysChanged();
    return progress;
  }

  /// How the hosted model with [openRouterId] is reached, asked once until a
  /// key changes, or with [refresh]; null when it cannot be asked.
  Future<HostedRoute?> hostedRouteFor(String openRouterId, {bool refresh = false}) async {
    final known = hostedRoutes[openRouterId];
    if (!refresh && known != null) return known;
    try {
      final route = await services.onDevice.hostedRoute(openRouterId);
      hostedRoutes[openRouterId] = route;
      notifyListeners();
      return route;
    } catch (_) {
      return null;
    }
  }

  /// The UX review build's Doctor simulator, or null with real services.
  DoctorSimulator? get doctorSimulator => switch (services.onDevice) {
    final DoctorSimulator s => s,
    _ => null,
  };

  /// Simulates [status] for [checkId] and runs the Doctor again.
  void simulateCheck(String checkId, CheckStatus status) {
    doctorSimulator?.simulateCheck(checkId, status);
    unawaited(runDoctor());
  }

  /// Simulates whether a newer Ollama is available, and whether updating it
  /// is refused, then runs the Doctor again.
  void simulateOllamaUpdate({required bool available, bool refused = false}) {
    doctorSimulator
      ?..ollamaUpdateAvailable = available
      ..refuseOllamaUpdate = refused;
    ollamaUpdateError = null;
    unawaited(runDoctor());
  }

  void simulateLocalModelGateway(LocalModelGatewayState state) {
    doctorSimulator?.localModelGatewayState = state;
    unawaited(runDoctor());
  }

  void simulatePlatform({required bool web}) {
    simulateWeb = web;
    unawaited(runDoctor());
  }

  /// The other Model Library entries on this device that use [m]'s weights
  /// (the same `providerModelId`), whose weights must never be deleted with
  /// it (step A8).
  List<RosterModel> sharingWeights(RosterModel m) => [
    for (final x in roster)
      if (x != m && x.llmType == LlmType.onDevice && x.providerModelId == m.providerModelId && !isOnOtherDevice(x)) x,
  ];

  /// Why [m]'s weights cannot be deleted from here, or null if they can.
  String? whyWeightsStay(RosterModel m) {
    if (m.llmType != LlmType.onDevice || m.providerModelId == null) return 'It has no weights on this device.';
    if (isOnOtherDevice(m)) return 'Its weights are on ${m.deviceName ?? 'another device'}; delete them there.';
    final sharing = sharingWeights(m);
    if (sharing.isNotEmpty) return '${sharing.first.name} uses the same weights.';
    if (deviceBlocker != null) return 'Ollama cannot be reached: ${deviceBlocker!.message}';
    return null;
  }

  /// [m]'s size on disk, from the Model Library or Ollama.
  int? sizeOnDisk(RosterModel m) =>
      m.fileSizeBytes ?? installedHere?.where((i) => i.providerModelId == m.providerModelId).firstOrNull?.sizeBytes;

  /// Whether removing [m] deletes its weights from Ollama on this device: the
  /// Model Library mirrors Ollama, so an entry whose weights stayed would be
  /// added again by the next scan. Its weights stay only when they are on
  /// another device, another entry uses them, or they are already gone.
  bool removeDeletesWeights(RosterModel m) =>
      m.llmType == LlmType.onDevice &&
      m.providerModelId != null &&
      !isOnOtherDevice(m) &&
      sharingWeights(m).isEmpty &&
      !isMissingFromOllama(m);

  /// Why [m] cannot be removed now, or null if it can: its weights must be
  /// deleted, and Ollama cannot be reached.
  String? whyCannotRemove(RosterModel m) {
    if (!removeDeletesWeights(m) || deviceBlocker == null) return null;
    return 'Its weights must be deleted with it, and Ollama cannot be reached: ${deviceBlocker!.message}';
  }

  /// Removes an On Device model from the Model Library, deleting its weights
  /// from Ollama first when [removeDeletesWeights]. If they cannot be deleted,
  /// the entry stays. Returns an error message, or null.
  Future<String?> removeOnDeviceModel(String id) async {
    final m = modelById(id);
    if (m == null) return null;
    if (whyCannotRemove(m) case final why?) return why;
    if (removeDeletesWeights(m)) {
      try {
        await services.onDevice.remove(m.providerModelId!);
      } catch (e) {
        await refreshInstalled();
        return 'The weights of ${m.name} could not be deleted, so it stays: $e';
      }
    }
    removeModel(id);
    await refreshInstalled();
    await refreshLoaded();
    return null;
  }

  /// Removes a model from the Model Library, and so from the Model Roster
  /// and the Active Roster. Past turns keep its responses.
  void removeModel(String id) {
    final m = modelById(id);
    if (m == null) return;
    roster.remove(m);
    services.roster.deleteModel(id);
    installOffers.remove(id);
    if (selectedModelId == id) selectedModelId = null;
    notifyListeners();
  }

  /// Selects or deselects a model in the Model Roster, without a
  /// connection check (see [activateIfReachable]). Selecting a model also puts
  /// it in the bar: only a model in the bar can be active.
  void toggleActive(String id) {
    final m = modelById(id);
    if (m == null) return;
    m.active = !m.active;
    if (m.active) m.inRosterBar = true;
    services.roster.saveModel(m);
    if (m.active) fitContextWindow(m);
    notifyListeners();
  }

  /// Checks a model in the Model Library, putting it in the Model Roster
  /// Bar, after checking its connection. Returns false, leaving it out, if it
  /// is unreachable or offline: only a reachable model can be checked.
  Future<bool> addToBarIfReachable(String id) async {
    final m = modelById(id);
    if (m == null) return false;
    await checkHealth(m);
    if (m.health != HealthStatus.healthy) return false;
    if (!m.inRosterBar) {
      m.inRosterBar = true;
      services.roster.saveModel(m);
      fitContextWindow(m);
      notifyListeners();
    }
    return true;
  }

  /// Unchecks a model in the Model Library: it leaves the Model Roster
  /// Bar and the Active Roster.
  void removeFromBar(String id) {
    final m = modelById(id);
    if (m == null) return;
    m.inRosterBar = false;
    m.active = false;
    services.roster.saveModel(m);
    notifyListeners();
  }

  void updateModel(RosterModel m, void Function(RosterModel) change) {
    change(m);
    services.roster.saveModel(m);
    notifyListeners();
  }

  Future<void> checkHealth(RosterModel m) async {
    m.health = HealthStatus.checking;
    notifyListeners();
    // An On Device model is offline when this device cannot run it: its
    // weights are on another machine (D42) or no longer in Ollama, or Ollama
    // or the Local Model Gateway is down.
    final notHere =
        m.llmType == LlmType.onDevice && (deviceBlocker != null || isOnOtherDevice(m) || isMissingFromOllama(m));
    m.health = notHere ? HealthStatus.offline : await services.gateway.checkHealth(m);
    m.healthCheckedAt = DateTime.now();
    // An offline model cannot be in the Model Roster. An unreachable one
    // stays: it was reachable when it was checked.
    if (m.health == HealthStatus.offline && (m.inRosterBar || m.active)) {
      m.inRosterBar = false;
      m.active = false;
      services.roster.saveModel(m);
    }
    notifyListeners();
  }

  /// Checks the connection of [models] in parallel.
  Future<void> checkHealthOf(Iterable<RosterModel> models) => Future.wait(models.map(checkHealth));

  /// Checks every model in the Model Library (on startup).
  Future<void> checkAllHealth() => checkHealthOf(List.of(roster));

  /// The models the next prompt goes to: the Active Roster, without the
  /// models Offline Lock blocks.
  List<RosterModel> get consultRoster =>
      activeRoster.where((m) => m.inRosterBar).where((m) => !blockedByOfflineLock(m)).toList();

  /// Models in [consultRoster] whose last connection check failed.
  List<RosterModel> get unreachableInConsultRoster =>
      consultRoster.where((m) => m.health == HealthStatus.unreachable).toList();

  /// Checks [consultRoster] before a prompt is sent; returns the unreachable models.
  Future<List<RosterModel>> checkConsultRoster() async {
    await checkHealthOf(consultRoster);
    return unreachableInConsultRoster;
  }

  /// Selects a model in the Model Roster, adding it to the Active Roster,
  /// after checking its connection. Returns false, leaving it unselected, if it
  /// is not in the bar or not reachable.
  Future<bool> activateIfReachable(String id) async {
    final m = modelById(id);
    if (m == null || !m.inRosterBar) return false;
    await checkHealth(m);
    if (m.health != HealthStatus.healthy) return false;
    if (!m.active) {
      m.active = true;
      services.roster.saveModel(m);
      notifyListeners();
    }
    return true;
  }

  /// Removes [models] from the Active Roster.
  void deactivate(Iterable<RosterModel> models) {
    for (final m in models) {
      m.active = false;
      services.roster.saveModel(m);
    }
    notifyListeners();
  }

  RosterModel addModel(
    String name,
    LlmType llmType,
    String provider, {
    int? fileSizeBytes,
    String? providerModelId,
    ModelSource source = ModelSource.ollamaCatalog,
    String? quantization,
    String? license,
    bool openWeight = false,
    double? promptPrice,
    double? completionPrice,
    int? contextLength,
    Governance? governance,
    bool open = true,
  }) {
    final onDevice = llmType == LlmType.onDevice;
    final hosted = llmType == LlmType.frontierSaas;
    final m = RosterModel(
      id: 'm${_ids++}',
      name: name,
      provider: provider,
      llmType: llmType,
      // Hosted models start RAG-only unless the user allows training (Q5).
      governance: governance ?? (hosted ? Governance.ragOnly : Governance.trainingEligible),
      quantization: onDevice ? quantization ?? 'Q4_K_M' : null,
      vramGb: onDevice
          ? (fileSizeBytes == null ? 8.0 : double.parse(estimatedVramGb(fileSizeBytes).toStringAsFixed(1)))
          : null,
      health: HealthStatus.unknown,
      // Pulled onto this device (G2).
      source: onDevice ? source : null,
      // The Ollama tag, or the ID of a hosted model in its provider's API.
      providerModelId: onDevice ? providerModelId ?? name : (hosted ? providerModelId : null),
      fileSizeBytes: fileSizeBytes,
      license: onDevice ? license : null,
      deviceId: onDevice ? localModelGateway?.deviceId : null,
      deviceName: onDevice ? localModelGateway?.deviceName : null,
      openWeight: llmType == LlmType.frontierSaas && openWeight,
      promptPrice: hosted ? promptPrice : null,
      completionPrice: hosted ? completionPrice : null,
      // All a hosted model can read, since it uses no GPU memory here; a
      // model the catalog doesn't list keeps the default.
      contextWindow: hosted && contextLength != null && contextLength > 0 ? contextLength : 8192,
    );
    roster.add(m);
    services.roster.saveModel(m);
    // Opens its details, unless it was added by the scan of Ollama.
    if (open) {
      selectedModelId = m.id;
      managedCategory = null;
      doctorOpen = false;
    }
    notifyListeners();
    unawaited(checkHealth(m));
    return m;
  }

  /// Pulls [providerModelId] into Ollama, then adds it to the Model Library
  /// as [name] (the tag itself when not given) with what Ollama reports about
  /// it, runs the smoke test, and offers to add it to the Model Roster
  /// (step A5).
  void pullModel(
    String providerModelId, {
    String? name,
    ModelSource source = ModelSource.ollamaCatalog,
    String? quantization,
    String? license,
  }) {
    final label = name ?? providerModelId;
    if (pulls.containsKey(label)) return;
    _pull(label, providerModelId, (installed) {
      final m = addModel(
        label,
        LlmType.onDevice,
        'Ollama',
        fileSizeBytes: installed?.sizeBytes,
        providerModelId: providerModelId,
        source: source,
        quantization: installed?.quantization ?? quantization,
        license: license,
      );
      installOffers.add(m.id);
      notifyListeners();
      unawaited(runSmokeTest(m));
    });
  }

  /// Runs the smoke test on [m] (step A9 adds Test connection, which shows
  /// the whole result).
  Future<void> runSmokeTest(RosterModel m) async {
    final id = m.providerModelId;
    if (id == null || smokeTesting.contains(m.id)) return;
    smokeTests.remove(m.id);
    smokeTesting.add(m.id);
    notifyListeners();
    ValidationResult result;
    try {
      // Leaves it loaded as its **Keep loaded when idle** setting says.
      result = await services.onDevice.validate(id, keepAlive: m.keepAlive);
    } catch (e) {
      result = ValidationResult(checkedAt: DateTime.now(), present: false, error: '$e');
    }
    smokeTesting.remove(m.id);
    smokeTests[m.id] = result;
    notifyListeners();
    // The test loads the model.
    unawaited(refreshLoaded());
  }

  /// Models whose smoke test is running now, by id.
  final Set<String> smokeTesting = {};

  /// **Test connection** (step A9): checks [m]'s connection and, for an On
  /// Device model this device can run, runs the smoke test too.
  Future<void> testModel(RosterModel m) async {
    await checkHealth(m);
    if (m.llmType == LlmType.onDevice && !isOnOtherDevice(m) && !isMissingFromOllama(m) && deviceBlocker == null) {
      await runSmokeTest(m);
    }
  }

  /// Simulates a smoke test whose answer does not stop (review build).
  void simulateSmokeTestFailure(bool fail) {
    doctorSimulator?.failSmokeTest = fail;
    notifyListeners();
  }

  /// Takes up the offer to add a just-downloaded model to the Model Roster,
  /// and to the Active Roster when [active]. Returns false if it is not
  /// reachable.
  Future<bool> acceptInstallOffer(String id, {required bool active}) async {
    final added = await addToBarIfReachable(id);
    if (added && active) await activateIfReachable(id);
    if (added) dismissInstallOffer(id);
    return added;
  }

  void dismissInstallOffer(String id) {
    if (installOffers.remove(id)) notifyListeners();
  }

  /// The models in this device's Ollama, as last listed; null when they
  /// cannot be listed (step A6).
  List<InstalledModel>? installedHere;

  /// This device's hardware, for fit badges in a model's details (step A7);
  /// null until the Local Model Gateway has reported it.
  HardwareProfile? hardwareHere;

  Future<void> _loadHardware() async {
    try {
      hardwareHere = await services.onDevice.hardwareProfile();
      notifyListeners();
    } catch (_) {
      // Without it, a model's details show no fit badge.
    }
  }

  /// Why [name] cannot be [m]'s new display name, or null if it can.
  String? modelNameError(RosterModel m, String name) {
    final n = name.trim();
    if (n.isEmpty) return 'Give the model a name.';
    if (roster.any((x) => x != m && x.name == n)) return 'Another model is already named $n.';
    if (pulls.containsKey(n)) return '$n is the name of a model downloading now.';
    return null;
  }

  /// Renames [m] if [name] can be used (see [modelNameError]).
  bool renameModel(RosterModel m, String name) {
    if (modelNameError(m, name) != null) return false;
    updateModel(m, (x) => x.name = name.trim());
    return true;
  }

  /// [m]'s KV cache per token, when this device's Ollama reports it.
  int? kvBytesPerTokenOf(RosterModel m) {
    if (isOnOtherDevice(m)) return null;
    return installedHere?.where((i) => i.providerModelId == m.providerModelId).firstOrNull?.kvBytesPerToken;
  }

  /// [m]'s estimated GPU memory at its context window, or null without its size.
  double? estimatedVramOf(RosterModel m) {
    final size = m.fileSizeBytes;
    if (m.llmType != LlmType.onDevice || size == null) return null;
    return estimatedVramGb(size, contextWindow: m.contextWindow, kvBytesPerToken: kvBytesPerTokenOf(m));
  }

  /// [m]'s size on disk and the GPU memory it needs at its context window, for
  /// its line in the Model Library, such as `5.4 GB · 7.0 GB GPU memory`.
  /// Null for a model that is not On Device or whose size is unknown.
  String? onDeviceSizes(RosterModel m) {
    if (m.llmType != LlmType.onDevice) return null;
    final size = sizeOnDisk(m);
    final gpu = estimatedVramOf(m) ?? m.vramGb;
    final parts = [if (size != null) formatGb(size), if (gpu != null) '${gpu.toStringAsFixed(1)} GB GPU memory'];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Sets [m]'s context window; an On Device model's estimated GPU memory
  /// follows it (step A7). A window the user picks, here or with a fix, is
  /// [chosen]: Alembra then stops sizing it to the GPU (D90).
  void setContextWindow(RosterModel m, int contextWindow, {bool chosen = true}) {
    updateModel(m, (x) {
      x.contextWindow = contextWindow;
      if (chosen) x.contextWindowChosen = true;
      if (estimatedVramOf(x) case final gb?) x.vramGb = double.parse(gb.toStringAsFixed(1));
    });
  }

  /// Lets Alembra size [m]'s context window to the GPU again (D90).
  void useLargestContextWindow(RosterModel m) {
    updateModel(m, (x) => x.contextWindowChosen = false);
    fitContextWindow(m);
  }

  /// [m]'s longest context, when this device's Ollama reports it.
  int? maxContextWindowOf(RosterModel m) {
    if (m.llmType != LlmType.onDevice || isOnOtherDevice(m)) return null;
    return installedHere?.where((i) => i.providerModelId == m.providerModelId).firstOrNull?.maxContextWindow;
  }

  /// The context windows [m] can be set to: the usual options, up to the
  /// longest context Ollama reports for it, and that length itself when no
  /// option is close to it. [m]'s own window is always among them.
  List<int> contextWindowOptionsFor(RosterModel m) {
    final max = maxContextWindowOf(m);
    final options = {
      for (final c in contextWindowOptions)
        if (max == null || c <= max) c,
    };
    if (max != null && (options.isEmpty || options.reduce((a, b) => a > b ? a : b) < max * 0.9)) options.add(max);
    return (options..add(m.contextWindow)).toList()..sort();
  }

  /// The largest context window [m] can use whose estimate fits this device's
  /// GPU (D90). Null when [m] is not an On Device model on this device, or its
  /// size or the GPU is unknown.
  int? largestContextWindowFor(RosterModel m) {
    if (m.llmType != LlmType.onDevice || isOnOtherDevice(m)) return null;
    final gpu = gpuTotalGb;
    final size = m.fileSizeBytes;
    if (gpu == null || size == null) return null;
    final kv = kvBytesPerTokenOf(m);
    return contextWindowOptionsFor(
      m,
    ).where((c) => estimatedVramGb(size, contextWindow: c, kvBytesPerToken: kv) <= gpu).lastOrNull;
  }

  /// The smallest context window of at least [tokens] that [m] can use and
  /// that fits the GPU, or null when none does.
  int? contextWindowAtLeast(RosterModel m, int tokens) {
    final largest = largestContextWindowFor(m);
    if (largest == null) return null;
    return contextWindowOptionsFor(m).where((c) => c >= tokens && c <= largest).firstOrNull;
  }

  /// Starts an On Device model at the largest context window that fits the
  /// GPU when it is put to work (D90): checked into the Model Roster,
  /// selected, sent a prompt, or picked as the Distillation Model. A window
  /// the user picked is kept, unless it is smaller than [atLeast], which a
  /// Distillation needs: it then grows to the smallest that holds it.
  void fitContextWindow(RosterModel m, {int? atLeast}) {
    final target = m.contextWindowChosen
        ? (atLeast != null && m.contextWindow < atLeast ? contextWindowAtLeast(m, atLeast) : null)
        : largestContextWindowFor(m);
    if (target != null && target != m.contextWindow) setContextWindow(m, target, chosen: m.contextWindowChosen);
  }

  /// The models loaded in this device's GPU memory, as last listed; null
  /// when they cannot be listed (step A10).
  List<LoadedModel>? loadedHere;

  /// Models being loaded or unloaded now, by id.
  final Set<String> loadingModels = {};

  /// Lists the models loaded in this device's GPU memory again.
  Future<void> refreshLoaded() async {
    try {
      loadedHere = await services.onDevice.loaded();
    } catch (_) {
      loadedHere = null;
    }
    notifyListeners();
  }

  /// What Ollama reports of [m] in GPU memory, or null when it is not loaded.
  LoadedModel? loadedOf(RosterModel m) {
    if (m.llmType != LlmType.onDevice || isOnOtherDevice(m)) return null;
    return loadedHere?.where((l) => l.providerModelId == m.providerModelId).firstOrNull;
  }

  /// GPU memory in use by loaded models.
  double get residentVramGb => (loadedHere ?? const []).fold(0, (sum, l) => sum + l.vramGb);

  /// This device's GPU memory, or null when unknown or there is no GPU.
  double? get gpuTotalGb {
    final hw = hardwareHere;
    if (hw == null) return null;
    final gb = usableGpuMemoryGb(hw);
    return gb > 0 ? gb : null;
  }

  /// The GPU memory the On Device models in the Model Library on this device
  /// would need together, from each model's estimate at its context window.
  /// An estimate, not memory in use: see [residentVramGb].
  double get libraryVramGb => roster
      .where((m) => m.llmType == LlmType.onDevice && !isOnOtherDevice(m))
      .fold(0, (sum, m) => sum + (estimatedVramOf(m) ?? m.vramGb ?? 0));

  /// The **GPU memory** lines on the On Device management page: the GPU's
  /// memory, then what the On Device models in the Model Library would use if
  /// all were loaded at once, so the user can see whether they fit. What is
  /// loaded now is left to the status bar and each model's details, where it
  /// can be acted on.
  List<String> get gpuMemoryLines {
    final hw = hardwareHere;
    final gpu = gpuTotalGb;
    return [
      if (gpu != null)
        hw!.unifiedMemory
            ? '${gpu.toStringAsFixed(1)} GB usable shared memory'
            : '${gpu.toStringAsFixed(1)} GB total VRAM'
      else if (hw != null)
        'No GPU: models run in system memory',
      '${libraryVramGb.toStringAsFixed(1)} GB would be used if all On Device Knowledge Cloud models were loaded '
          'at once',
    ];
  }

  /// The GPU memory the Active Roster's On Device models on this device need
  /// together, from each model's estimate at its context window.
  double get consultRosterVramGb => consultRoster
      .where((m) => m.llmType == LlmType.onDevice && !isOnOtherDevice(m))
      .fold(0, (sum, m) => sum + (estimatedVramOf(m) ?? m.vramGb ?? 0));

  /// Whether the Active Roster's On Device models need more GPU memory
  /// together than this device has, so Ollama must swap them in and out.
  bool get onDeviceModelsTakeTurns {
    final gpu = gpuTotalGb;
    final models = consultRoster.where((m) => m.llmType == LlmType.onDevice && !isOnOtherDevice(m));
    return gpu != null && models.length > 1 && consultRosterVramGb > gpu;
  }

  /// Loads [m] into GPU memory now, or unloads it when [load] is false.
  Future<void> setLoaded(RosterModel m, {required bool load}) async {
    final id = m.providerModelId;
    if (id == null || loadingModels.contains(m.id)) return;
    loadingModels.add(m.id);
    notifyListeners();
    try {
      if (load) {
        // Kept loaded as long as the model's setting says (Keep loaded when
        // idle). Unload after each answer would unload it at once, so Load
        // now then uses Ollama's default.
        await services.onDevice.load(id, keepAlive: m.keepAlive == '0' ? null : m.keepAlive);
      } else {
        await services.onDevice.unload(id);
      }
    } catch (_) {
      // The listing below shows what is loaded either way.
    }
    loadingModels.remove(m.id);
    await refreshLoaded();
  }

  /// Unloads [providerModelId] from GPU memory, whether or not it is in the
  /// Model Library.
  Future<void> unloadProviderModel(String providerModelId) async {
    try {
      await services.onDevice.unload(providerModelId);
    } catch (_) {
      // The listing below shows what is loaded either way.
    }
    await refreshLoaded();
  }

  /// Lists the models in this device's Ollama again, and brings the Model
  /// Library in step with it (see [_syncWithOllama]).
  Future<void> refreshInstalled() async {
    try {
      installedHere = await services.onDevice.listInstalled();
    } catch (_) {
      installedHere = null;
    }
    _syncWithOllama();
    notifyListeners();
  }

  /// Scans Ollama again, so changes made outside Alembra (a model pulled or
  /// deleted with the `ollama` command line, or Ollama stopped or started)
  /// show up. Run when the window comes back to the front and every
  /// [ollamaRescanInterval] while the app is open.
  Future<void> rescanOllama() async {
    if (deviceBlocker != null || installedHere == null) return checkDeviceReadiness();
    await refreshInstalled();
    if (installedHere == null) return checkDeviceReadiness();
    await refreshLoaded();
  }

  /// How often the open app scans Ollama again.
  static const ollamaRescanInterval = Duration(seconds: 30);

  // ── Cloud cost ───────────────────────────────────────────────────────────

  /// What the Personal Knowledge Cloud has cost in Google Cloud this month,
  /// last asked; null before the first answer.
  CloudCost? cloudCost;

  /// Why the last request for [cloudCost] failed, or null.
  String? cloudCostError;

  /// How often the open app asks for [cloudCost] again; also when the window
  /// comes back to the front.
  static const cloudCostRefreshInterval = Duration(minutes: 5);

  /// Whether the Model Library has a Personal Knowledge Cloud model, whose
  /// Google Cloud cost is shown.
  bool get hasPersonalKnowledgeCloud => roster.any((m) => m.llmType == LlmType.personalKnowledgeCloud);

  /// Whether this month's cost so far is more than the cloud budget.
  bool get overCloudBudget => cloudCost?.exceeds(config.cloudBudget) ?? false;

  /// Asks the Personal Knowledge Cloud's Gateway for this month's cost so far.
  /// Not under Offline Lock, which blocks the request: the last amount stays,
  /// with its time.
  Future<void> refreshCloudCost() async {
    if (!hasPersonalKnowledgeCloud) {
      // Its last Personal Knowledge Cloud model was removed.
      if (cloudCost != null) {
        cloudCost = null;
        notifyListeners();
      }
      return;
    }
    if (offlineLock) return;
    try {
      cloudCost = await services.cloudCost.monthToDate();
      cloudCostError = null;
    } on Object catch (e) {
      cloudCostError = '$e';
    }
    notifyListeners();
  }

  /// Models in this device's Ollama that are not in the Model Library for
  /// this device and are not downloading now, such as models pulled outside
  /// Alembra; [_syncWithOllama] adds them.
  List<InstalledModel> get notInLibrary {
    final installed = installedHere;
    if (installed == null) return const [];
    final known = {
      for (final m in roster)
        if (m.llmType == LlmType.onDevice && !isOnOtherDevice(m)) m.providerModelId,
      for (final job in pulls.values) job.providerModelId,
    };
    return installed.where((i) => !known.contains(i.providerModelId)).toList();
  }

  /// Whether [m] is an On Device model of this device whose weights are no
  /// longer in Ollama, deleted outside Alembra: it stays in the Model
  /// Library with its settings, offline, until downloaded again
  /// ([downloadAgain]). False while Ollama cannot be listed.
  bool isMissingFromOllama(RosterModel m) {
    final installed = installedHere;
    final id = m.providerModelId;
    if (installed == null || id == null || m.llmType != LlmType.onDevice || isOnOtherDevice(m)) return false;
    if (pulls.values.any((job) => job.providerModelId == id)) return false;
    return !installed.any((i) => i.providerModelId == id);
  }

  /// The ids of the models last seen missing from Ollama.
  Set<String> _missing = {};

  /// Brings the Model Library in step with this device's Ollama: adds every
  /// model there that it does not have (models pulled outside Alembra
  /// included), and checks the connection again of entries whose weights left
  /// Ollama or came back. Needs the device's id, so that new entries belong to
  /// it.
  void _syncWithOllama() {
    final here = localModelGateway;
    if (installedHere == null || here == null) return;
    _claimUnrecorded(here);
    for (final i in notInLibrary) {
      _addInstalled(i);
    }
    final missing = {
      for (final m in roster)
        if (isMissingFromOllama(m)) m.id,
    };
    final changed = missing.difference(_missing).union(_missing.difference(missing));
    _missing = missing;
    if (changed.isNotEmpty) unawaited(checkHealthOf(roster.where((m) => changed.contains(m.id)).toList()));
  }

  /// Records this device on every On Device model with no device recorded
  /// (entries made before step A1) whose weights are in this device's Ollama,
  /// so that each entry belongs to one device. One left unrecorded here is
  /// claimed by the device that has it. When two devices have the same
  /// model, the first to claim the entry keeps it and its settings; the other
  /// then adds its own entry, as Install here does (D42).
  void _claimUnrecorded(LocalModelGatewayInfo here) {
    final installed = {for (final i in installedHere!) i.providerModelId};
    final claimed = <String>{};
    for (final m in roster) {
      final id = m.providerModelId;
      if (m.llmType != LlmType.onDevice || m.deviceId != null || id == null || !installed.contains(id)) continue;
      // Two unrecorded entries for the same weights: this device takes one.
      if (!claimed.add(id)) continue;
      m
        ..deviceId = here.deviceId
        ..deviceName = here.deviceName;
      services.roster.saveModel(m);
    }
  }

  /// Adds [installed], in this device's Ollama but not in the Model
  /// Library, with what Ollama reports about it, without opening it.
  RosterModel _addInstalled(InstalledModel installed) {
    final id = installed.providerModelId;
    final hf = RegExp(r'^hf\.co/([^:]+)(?::(.+))?$').firstMatch(id);
    final base = hf == null ? id : '${repoDisplayName(hf.group(1)!)}${hf.group(2) == null ? '' : ' (${hf.group(2)})'}';
    final names = roster.map((m) => m.name).toSet();
    var name = base;
    for (var n = 2; names.contains(name); n++) {
      name = '$base $n';
    }
    return addModel(
      name,
      LlmType.onDevice,
      'Ollama',
      fileSizeBytes: installed.sizeBytes,
      providerModelId: id,
      source: ModelSource.imported,
      quantization: installed.quantization,
      open: false,
    );
  }

  /// Downloads [m]'s weights again after they left Ollama outside Alembra,
  /// keeping its entry and settings.
  void downloadAgain(RosterModel m) {
    final id = m.providerModelId;
    if (id == null || pulls.containsKey(m.name)) return;
    _pull(m.name, id, (_) {});
  }

  /// Downloads that did not finish, by label, with why.
  final Map<String, FailedPull> failedPulls = {};
  final Map<String, void Function()> _pullRetries = {};

  /// Tries the failed download [label] again; Ollama goes on from what it has.
  void retryPull(String label) {
    final retry = _pullRetries.remove(label);
    failedPulls.remove(label);
    notifyListeners();
    retry?.call();
  }

  /// Forgets the failed download [label].
  void dismissFailedPull(String label) {
    _pullRetries.remove(label);
    if (failedPulls.remove(label) != null) notifyListeners();
  }

  /// Stops the download shown as [label]. Ollama keeps what it has and goes on
  /// from there the next time the same model is pulled.
  Future<void> cancelPull(String label) async {
    final sub = _pullSubscriptions.remove(label);
    pulls.remove(label);
    notifyListeners();
    await sub?.cancel();
  }

  /// Installs [m], whose weights are on another device, on this device too:
  /// a new Model Library entry for this device with the same settings
  /// (D42). The other device keeps its own entry.
  void installHere(RosterModel m) {
    final id = m.providerModelId;
    if (id == null || pulls.containsKey(m.name)) return;
    _pull(m.name, id, (installed) {
      final copy = RosterModel(
        id: 'm${_ids++}',
        name: m.name,
        provider: m.provider,
        llmType: LlmType.onDevice,
        governance: m.governance,
        temperature: m.temperature,
        contextWindow: m.contextWindow,
        systemPrompt: m.systemPrompt,
        quantization: m.quantization,
        vramGb: m.vramGb,
        health: HealthStatus.unknown,
        source: m.source,
        providerModelId: id,
        fileSizeBytes: installed?.sizeBytes ?? m.fileSizeBytes,
        license: m.license,
        keepAlive: m.keepAlive,
        deviceId: localModelGateway?.deviceId,
        deviceName: localModelGateway?.deviceName,
      );
      roster.add(copy);
      services.roster.saveModel(copy);
      selectedModelId = copy.id;
      managedCategory = null;
      doctorOpen = false;
      notifyListeners();
      unawaited(checkHealth(copy));
    });
  }

  /// Pulls [providerModelId], showing progress under [label], then calls
  /// [onDone] with what Ollama reports about it.
  void _pull(String label, String providerModelId, void Function(InstalledModel? installed) onDone) {
    failedPulls.remove(label);
    _pullRetries.remove(label);
    final job = PullJob(label: label, providerModelId: providerModelId);
    pulls[label] = job;
    notifyListeners();
    void finish() {
      _pullSubscriptions.remove(label);
      pulls.remove(label);
    }

    _pullSubscriptions[label] = services.onDevice
        .pull(providerModelId)
        .listen(
          (p) {
            job.report(p, DateTime.now());
            notifyListeners();
          },
          onError: (Object e) {
            if (!identical(pulls[label], job)) return;
            unawaited(_pullSubscriptions[label]?.cancel());
            finish();
            failedPulls[label] = FailedPull(
              label: label,
              providerModelId: providerModelId,
              message: explainPullFailure(e),
            );
            _pullRetries[label] = () => _pull(label, providerModelId, onDone);
            notifyListeners();
          },
          onDone: () async {
            if (!identical(pulls[label], job)) return;
            finish();
            final installed = await services.onDevice.listInstalled();
            installedHere = installed;
            onDone(installed.where((m) => m.providerModelId == providerModelId).firstOrNull);
            _syncWithOllama();
            notifyListeners();
          },
        );
  }

  // ── Consultation actions ─────────────────────────────────────────────────

  Conversation? get selectedConversation => conversations.where((c) => c.id == selectedConversationId).firstOrNull;

  /// The consultation Panel 3 shows: the selected one, while the tab Panel 2
  /// shows lists it. Null otherwise, as when another tab is shown or the
  /// selected one was pinned, archived or deleted from the tab: Panel 3 then
  /// says no consultation is selected, and has no composer to send from.
  Conversation? get shownConversation {
    final c = selectedConversation;
    return c != null && collaborationTab.lists(c) ? c : null;
  }

  Turn? get selectedTurn => selectedConversation?.turns.where((t) => t.id == selectedTurnId).firstOrNull;

  bool get isStreaming {
    final t = selectedTurn;
    if (t == null) return false;
    bool running(ResponseStatus s) => s == ResponseStatus.waiting || s == ResponseStatus.streaming;
    return t.responses.any((r) => running(r.status) && !responseInterrupted(r)) ||
        (t.responses.isNotEmpty && running(t.summaryStatus) && !distillationStalled(t));
  }

  /// Whether [r] was interrupted: still waiting or streaming, but not being
  /// streamed by this session, such as after a reload midway (a response is
  /// stored only when it ends). Its tab shows it failed.
  bool responseInterrupted(ModelResponse r) =>
      (r.status == ResponseStatus.waiting || r.status == ResponseStatus.streaming) && !_liveResponses.contains(r);

  /// Whether [t]'s Distillation was interrupted: every response has finished,
  /// failed or was interrupted, yet it is still waiting and none is running.
  /// This happens when it failed or timed out and the page was reloaded
  /// (failures are not stored), or when a reload stopped it midway. Its tab
  /// shows it failed, and [distillNow] runs it on the responses that arrived.
  bool distillationStalled(Turn t) =>
      t.summaryStatus == ResponseStatus.waiting &&
      t.responses.isNotEmpty &&
      t.responses.every(
        (r) => r.status == ResponseStatus.done || r.status == ResponseStatus.error || responseInterrupted(r),
      ) &&
      !_distillations.containsKey(t.id);

  /// Runs [t]'s interrupted Distillation now.
  void distillNow(Turn t) {
    if (!distillationStalled(t)) return;
    if (!t.responses.any((r) => r.status == ResponseStatus.done && r.text.isNotEmpty)) {
      t
        ..summaryStatus = ResponseStatus.error
        ..summaryFailure = DistillationFailure.noResponses
        ..summaryError = 'No response arrived, so there is nothing to distill.';
      notifyListeners();
      return;
    }
    _runConsultation(t);
  }

  /// Tab positions in the Consultation panel (D29): a Model tab per response,
  /// then the Distillation tab, then the Refinement tab. The vertical tabs on the
  /// right (D38) group them: Models holds the Model tabs.
  int get summaryTabIndex => selectedTurn?.responses.length ?? 0;

  int get refinementTabIndex => summaryTabIndex + 1;

  int get _tabCount => (selectedTurn?.responses.length ?? -2) + 2;

  /// The Model tab last shown, so the Models section reopens on it.
  int _lastModelIndex = 0;

  /// The section of the Consultation panel that is showing (D38).
  ConsultationSection get section {
    final n = selectedTurn?.responses.length ?? 0;
    if (activeResponseIndex < n) return ConsultationSection.models;
    return activeResponseIndex == n ? ConsultationSection.summary : ConsultationSection.refinement;
  }

  /// Shows [s]: the Models section reopens on the Model tab last shown.
  void selectSection(ConsultationSection s) {
    final n = selectedTurn?.responses.length ?? 0;
    selectResponse(switch (s) {
      ConsultationSection.models => _lastModelIndex.clamp(0, n == 0 ? 0 : n - 1),
      ConsultationSection.summary => n,
      ConsultationSection.refinement => n + 1,
    });
  }

  void selectTurn(String conversationId, String turnId) {
    _touchConversation(conversationId);
    selectedConversationId = conversationId;
    selectedTurnId = turnId;
    activeResponseIndex = 0;
    _lastModelIndex = 0;
    notifyListeners();
  }

  /// Selects consultation [conversationId] at its last turn, and shows the
  /// Panel 2 tab that lists it (Active, Pinned or Archived), so Panel 3 shows
  /// it wherever it was opened from: the Dataset view, the command palette.
  void selectConversation(String conversationId) {
    final c = conversations.firstWhere((c) => c.id == conversationId);
    if (!collaborationTab.lists(c)) {
      collaborationTab = CollaborationTab.values.where((t) => t.lists(c)).firstOrNull ?? collaborationTab;
    }
    selectTurn(c.id, c.turns.isEmpty ? '' : c.turns.last.id);
  }

  /// Every consultation, archived ones next and those deleted from the lists
  /// with their data kept (D71) last, with its turns.
  Future<List<Conversation>> _loadConsultations() async {
    final store = services.knowledgeCloud;
    final result = <Conversation>[];
    for (final tab in const [ConsultationTab.history, ConsultationTab.archived, ConsultationTab.removed]) {
      String? cursor;
      do {
        final page = await store.listConsultations(tab: tab, cursor: cursor);
        for (final h in page.items) {
          if (await store.loadConsultation(h.id) case final c?) result.add(c);
        }
        cursor = page.nextCursor;
      } while (cursor != null);
    }
    return result;
  }

  /// The Refinement editor's mode, for the session: Split until the user
  /// picks another (D107).
  RefinementEditorMode refinementEditorMode = RefinementEditorMode.split;

  /// The folder and format the last Refinement was downloaded in, offered
  /// again for the next while Alembra runs. A null folder is the default one.
  SaveFolder? refinementDownloadFolder;
  bool refinementDownloadsPdf = false;

  /// Unsaved Refinement text by turn id, kept while the app runs so that
  /// moving to a response or the Distillation tab and back, to copy from
  /// them, keeps what was typed. A turn has an entry only while its text
  /// differs from its saved Refinement.
  final Map<String, String> refinementDrafts = {};

  /// Where the cursor was in each turn's Refinement editor, by turn id, so
  /// coming back to the tab puts it there again.
  final Map<String, TextSelection> refinementSelections = {};

  /// Each turn's Refinement undo history, kept while the app runs so Ctrl+Z
  /// still takes back earlier edits after leaving the tab and coming back.
  final Map<String, EditHistory> refinementHistories = {};

  /// The prompt typed in the composer and not sent yet, kept here so it
  /// survives leaving the Consultation view and can be listed on closing.
  String composerDraft = '';

  /// A name typed for an On Device model that could not be used, by model
  /// id: the model keeps its old name until the problem is fixed.
  final Map<String, String> unsavedModelNames = {};

  /// Everything not saved yet, in the order of [UnsavedArea], each with a
  /// way to open it: listed when the app is closed (D118). Most of Alembra
  /// saves each change as it is made, so only these can be lost.
  List<UnsavedChange> get unsavedChanges {
    final changes = <UnsavedChange>[];
    // Model Library: a name that could not be used.
    for (final MapEntry(key: id, value: name) in unsavedModelNames.entries) {
      final m = roster.where((x) => x.id == id).firstOrNull;
      if (m == null) continue;
      changes.add(
        UnsavedChange(
          area: UnsavedArea.modelLibrary,
          key: 'model-name-${m.id}',
          title: '${m.name}: name not saved',
          detail: '"$name": ${modelNameError(m, name) ?? 'not saved'}',
          open: () {
            view = AppView.roster;
            sidePanelVisible = true;
            selectModel(m.id);
          },
        ),
      );
    }
    // Consultations: Refinements not saved, then a prompt not sent.
    for (final MapEntry(key: turnId, value: text) in refinementDrafts.entries) {
      final c = conversations.where((c) => c.turns.any((t) => t.id == turnId)).firstOrNull;
      if (c == null) continue;
      final t = c.turns.firstWhere((t) => t.id == turnId);
      changes.add(
        UnsavedChange(
          area: UnsavedArea.consultations,
          key: 'refinement-$turnId',
          title: '${c.displayTitle}, turn ${turnNumber(t)}: Refinement not saved',
          detail: _firstLine(text),
          open: () {
            view = AppView.consultation;
            sidePanelVisible = true;
            selectConversation(c.id);
            selectTurn(c.id, t.id);
            selectSection(ConsultationSection.refinement);
          },
        ),
      );
    }
    if (composerDraft.trim().isNotEmpty) {
      final c = shownConversation;
      changes.add(
        UnsavedChange(
          area: UnsavedArea.consultations,
          key: 'composer',
          title: 'Prompt not sent${c == null ? '' : ' in ${c.displayTitle}'}',
          detail: _firstLine(composerDraft),
          open: () {
            view = AppView.consultation;
            sidePanelVisible = true;
            notifyListeners();
          },
        ),
      );
    }
    // Distillation Configuration: the draft, kept on this device.
    final sections = unsavedDistillationSections;
    if (sections.isNotEmpty) {
      final first = DistillationSection.values.firstWhere(sections.contains);
      changes.add(
        UnsavedChange(
          area: UnsavedArea.distillationConfiguration,
          key: 'distillation-draft',
          title: 'Changes to ${distillationConfig.editing.label} not saved',
          detail: [
            for (final s in DistillationSection.values)
              if (sections.contains(s)) '${s.number} ${s.title}',
          ].join(', '),
          open: () => openDistillationConfiguration(section: first),
        ),
      );
    }
    // Datasets and Training Pipelines save every change as it is made.
    return changes;
  }

  /// Counts Discard All: editors showing unsaved text start again from what
  /// is saved when it changes.
  int unsavedDiscards = 0;

  /// Discards every unsaved change (Discard All on closing, D118): unsaved
  /// Refinements, the unsent prompt, model names that could not be used, and
  /// the Distillation Configuration's draft, which is removed from this
  /// device too.
  Future<void> discardAllUnsaved() async {
    refinementDrafts.clear();
    composerDraft = '';
    unsavedModelNames.clear();
    final c = distillationConfig;
    if (c.draft != null) {
      c
        ..draft = null
        ..draftOf = null;
      _draftSave?.cancel();
      await services.config.save(config);
    }
    unsavedDiscards++;
    notifyListeners();
  }

  static String _firstLine(String text) {
    final line = text.trim().split('\n').first.trim();
    return line.length > 80 ? '${line.substring(0, 80)}…' : line;
  }

  /// Which of Panel 2's vertical tabs is shown.
  CollaborationTab collaborationTab = CollaborationTab.active;

  void showCollaborationTab(CollaborationTab tab) {
    collaborationTab = tab;
    notifyListeners();
  }

  /// Shows the next (+1) or previous (-1) of Panel 2's vertical tabs, wrapping around.
  void cycleCollaborationTab(int delta) {
    const tabs = CollaborationTab.values;
    showCollaborationTab(tabs[(collaborationTab.index + delta) % tabs.length]);
  }

  /// The consultations [tab] lists: Active and Archived by their last turn,
  /// newest first; Pinned in the order the user gave them, the only tab that
  /// can be reordered.
  List<Conversation> consultationsIn(CollaborationTab tab) {
    final list = conversations.where(tab.lists).toList();
    switch (tab) {
      case CollaborationTab.active || CollaborationTab.archived:
        list.sort(Conversation.byLastTurn);
      case CollaborationTab.pinned:
        list.sort(Conversation.byPinOrder);
    }
    return list;
  }

  /// Moves the pinned consultation at [from] to place [to] in the Pinned tab.
  /// Only its own order key changes, to one between its new neighbours', so
  /// a reorder on another device merges with it (D77). The key is saved in
  /// the Knowledge Cloud, so the order follows the user to every device and
  /// the next session. When the neighbours' keys are too close to split,
  /// every pin is numbered afresh, once.
  void reorderPinned(int from, int to) {
    final pinned = consultationsIn(CollaborationTab.pinned);
    if (from < 0 || from >= pinned.length) return;
    final target = to.clamp(0, pinned.length - 1);
    if (target == from) return;
    final moved = pinned.removeAt(from);
    pinned.insert(target, moved);
    final before = target > 0 ? pinned[target - 1].pinnedOrder : null;
    final after = target < pinned.length - 1 ? pinned[target + 1].pinnedOrder : null;
    final key = PinOrder.between(before, after);
    if (key != null) {
      moved.pinnedOrder = key;
      _persist((s) => s.setPinOrder(moved.id, key));
    } else {
      for (var i = 0; i < pinned.length; i++) {
        final c = pinned[i], order = i.toDouble();
        if (c.pinnedOrder == order) continue;
        c.pinnedOrder = order;
        _persist((s) => s.setPinOrder(c.id, order));
      }
    }
    notifyListeners();
  }

  /// The key a newly pinned consultation gets: after every pin.
  double get _nextPinOrder => PinOrder.after(conversations.map((c) => c.pinnedOrder).nonNulls);

  /// The consultation [id], including one deleted from the lists with its
  /// data kept, which only the Dataset view acts on.
  Conversation? _conversation(String id) =>
      conversations.where((c) => c.id == id).firstOrNull ?? keptConsultations.where((c) => c.id == id).firstOrNull;

  /// Whether it can be pinned or archived: only once it has a turn. A new
  /// consultation has nothing to keep yet.
  bool canPinOrArchive(Conversation c) => !c.isArchived && c.turns.isNotEmpty;

  /// Pins it at the end of Pinned, or unpins it.
  void togglePin(String id) {
    final c = _conversation(id);
    if (c == null || c.isArchived || (c.pinnedOrder == null && !canPinOrArchive(c))) return;
    _ensureStored(c);
    final order = c.pinnedOrder == null ? _nextPinOrder : null;
    c.pinnedOrder = order;
    _persist((s) => s.setPinOrder(id, order));
    notifyListeners();
  }

  /// Archives it: it leaves Active and Pinned, stays captured and usable for
  /// training, and can be restored.
  void archiveConsultation(String id) {
    final c = _conversation(id);
    if (c == null || !canPinOrArchive(c)) return;
    _ensureStored(c);
    c
      ..archivedAt = DateTime.now()
      ..activeSince = null
      ..pinnedOrder = null;
    _persist((s) => s.archive(id));
    notifyListeners();
  }

  void restoreConsultation(String id) {
    final c = _conversation(id);
    if (c == null || !c.isArchived) return;
    c.archivedAt = null;
    _persist((s) => s.restore(id));
    notifyListeners();
  }

  /// Deletes it from Alembra's lists on every device, keeping its data: it is
  /// shown nowhere, but its turns, Refinements and Preference Pairs stay in
  /// the Preference Store and count as training data. A consultation with no
  /// turn yet, never stored, is simply dropped.
  void removeConsultation(String id) {
    final c = _conversation(id);
    if (c == null || c.isRemoved) return;
    // Gone from every list here at once. Its data stays in the Dataset view.
    conversations.remove(c);
    if (_stored.contains(id)) {
      c
        ..removedAt = DateTime.now()
        ..activeSince = null
        ..pinnedOrder = null;
      keptConsultations.insert(0, c);
      _persist((s) => s.remove(id));
    }
    recentConversationIds.remove(id);
    _deselect(id);
    notifyListeners();
  }

  void _deselect(String id) {
    if (selectedConversationId != id) return;
    selectedConversationId = null;
    selectedTurnId = null;
  }

  /// Deletes it with its data: its turns, Refinements and Preference Pairs,
  /// on every device. In Google Drive its folder goes to the Trash for 30
  /// days, or is deleted for good with [AppConfig.skipTrashOnDelete] (D72).
  void deleteConsultation(String id) {
    final c = _conversation(id);
    if (c == null) return;
    conversations.remove(c);
    keptConsultations.remove(c);
    final turnIds = {for (final t in c.turns) t.id};
    pairs.removeWhere((p) => turnIds.contains(p.turnId));
    recentConversationIds.remove(id);
    _deselect(id);
    final skipTrash = config.skipTrashOnDelete;
    if (_stored.remove(id)) _persist((s) => s.delete(id, skipTrash: skipTrash));
    notifyListeners();
  }

  /// Whether signing out erases this device's local copy (D74).
  Future<void> setWipeLocalCopyOnSignOut(bool value) => value == config.wipeLocalCopyOnSignOut
      ? Future.value()
      : saveConfig(config.copy()..wipeLocalCopyOnSignOut = value);

  /// Whether a consultation deleted with its data skips Google Drive's Trash
  /// (D72).
  Future<void> setSkipTrashOnDelete(bool value) =>
      value == config.skipTrashOnDelete ? Future.value() : saveConfig(config.copy()..skipTrashOnDelete = value);

  /// Consultations are kept in the user's Google Drive (D50).
  bool get usesDrive => account != null && services.driveRoot != null;

  /// The last write to the Knowledge Cloud that failed, for the status bar.
  String? knowledgeCloudError;

  /// Writes to the Knowledge Cloud without waiting. A failure is kept in
  /// [knowledgeCloudError]; Consultation C4 adds an outbox that retries.
  void _persist(Future<void> Function(KnowledgeCloudService store) write) {
    write(services.knowledgeCloud).catchError((Object e) {
      knowledgeCloudError = '$e';
      notifyListeners();
    });
  }

  /// Consultations already stored in the Knowledge Cloud. A new one is stored
  /// when it is first described or sent a prompt, not when it is opened.
  final Set<String> _stored = {};

  void _ensureStored(Conversation c) {
    if (!_stored.add(c.id)) return;
    _persist((s) => s.createConsultation(c));
  }

  /// Whether a consultation can be started from what is shown: from Active
  /// or Pinned, never while Panel 2 shows Archived.
  bool get canStartConsultation => !(view == AppView.consultation && collaborationTab == CollaborationTab.archived);

  /// Starts a consultation where it was asked for: started while Panel 2
  /// shows Pinned, it is pinned at the end of Pinned and stays there, in
  /// later sessions too; otherwise it opens in Active.
  void newConversation() {
    final pinned = view == AppView.consultation && collaborationTab == CollaborationTab.pinned;
    final c = Conversation(
      id: _uniqueId('c'),
      title: '',
      turns: [],
      activeSince: DateTime.now(),
      pinnedOrder: pinned ? _nextPinOrder : null,
      blindMode: config.blindModeDefault,
    );
    conversations.insert(0, c);
    _touchConversation(c.id);
    selectedConversationId = c.id;
    selectedTurnId = null;
    activeResponseIndex = 0;
    _lastModelIndex = 0;
    view = AppView.consultation;
    collaborationTab = pinned ? CollaborationTab.pinned : CollaborationTab.active;
    notifyListeners();
  }

  /// Imports [shared] as the user's own consultation (D80, D115), with only
  /// what they chose: stored in the Knowledge Cloud with its turns, so it
  /// syncs to every device; its Preference Pairs built, so it trains their
  /// models; and opened in Active. Returns it.
  Conversation importConsultation(
    SharedConsultation shared, {
    required String name,
    bool responses = true,
    bool distillations = true,
    bool refinements = true,
    bool tags = true,
    bool blind = false,
  }) {
    final c = importedConsultation(
      shared,
      name: consultationNameTaken(name) ? uniqueConsultationName(name) : name,
      responses: responses,
      distillations: distillations,
      refinements: refinements,
      tags: tags,
      blind: blind,
      newId: _uniqueId,
      at: DateTime.now(),
    );
    conversations.insert(0, c);
    _stored.add(c.id);
    _persist((s) async {
      await s.createConsultation(c);
      for (final t in c.turns) {
        await s.appendTurn(c.id, t);
      }
    });
    c.turns.forEach(_rebuildPairsFor);
    _touchConversation(c.id);
    selectedConversationId = c.id;
    selectedTurnId = c.turns.lastOrNull?.id;
    activeResponseIndex = 0;
    _lastModelIndex = 0;
    view = AppView.consultation;
    collaborationTab = CollaborationTab.active;
    notifyListeners();
    return c;
  }

  /// Sets the selected consultation's description, starting a consultation
  /// when none is selected. A blank [description] changes nothing.
  /// Whether another consultation, other than [except], is already named
  /// [name], ignoring case and the spaces at either end. Names are unique:
  /// every named consultation counts, archived ones and those deleted from
  /// the lists with their data kept too, since the Dataset view shows them by
  /// name. A blank name is never taken.
  bool consultationNameTaken(String name, {String? except}) {
    final n = name.trim().toLowerCase();
    if (n.isEmpty) return false;
    return [...conversations, ...keptConsultations].any((c) => c.id != except && c.title.trim().toLowerCase() == n);
  }

  /// [name] if no consultation has it, else the first of `name-2`, `name-3`…
  /// that none has.
  String uniqueConsultationName(String name) {
    final base = name.trim();
    if (!consultationNameTaken(base)) return base;
    for (var n = 2; ; n++) {
      if (!consultationNameTaken('$base-$n')) return '$base-$n';
    }
  }

  /// Names the selected consultation [description], starting a consultation
  /// when none is selected. A blank [description], or one another
  /// consultation already has, changes nothing; returns whether it was set.
  bool describeConsultation(String description) {
    final text = description.trim();
    if (text.isEmpty) return false;
    if (consultationNameTaken(text, except: selectedConversation?.id)) return false;
    if (selectedConversation == null) newConversation();
    final c = selectedConversation!;
    c.title = text;
    if (_stored.contains(c.id)) {
      _persist((s) => s.renameConsultation(c.id, text));
    } else {
      _ensureStored(c);
    }
    notifyListeners();
    return true;
  }

  /// Shows tab [index] of the Consultation panel: a Model tab, the
  /// Distillation tab ([summaryTabIndex]), or the Refinement tab
  /// ([refinementTabIndex]).
  void selectResponse(int index) {
    if (selectedTurn == null || index < 0 || index >= _tabCount) return;
    activeResponseIndex = index;
    if (index < selectedTurn!.responses.length) _lastModelIndex = index;
    notifyListeners();
  }

  /// Shows the next (+1) or previous (-1) of Panel 3's vertical tabs (Models,
  /// Distillation, Refinement), wrapping around.
  void cycleSection(int delta) {
    if (selectedTurn == null) return;
    const sections = ConsultationSection.values;
    selectSection(sections[(section.index + delta) % sections.length]);
  }

  // ── Keyboard shortcuts & window ──────────────────────────────────────────
  Keymap? _keymap;

  /// The keys in effect: defaults plus the user's changes from Settings.
  Keymap get keymap => _keymap ??= Keymap(config.keybindings, onWeb);

  /// Saves [next] as the user's keyboard shortcuts.
  Future<void> setKeymap(Keymap next) => saveConfig(config.copy()..keybindings = next.overrides);

  static const minZoomLevel = -5;
  static const maxZoomLevel = 10;

  /// Window scale for [AppConfig.zoomLevel].
  double get zoomFactor => 1 + config.zoomLevel / 10;

  Future<void> zoomBy(int steps) {
    final level = (config.zoomLevel + steps).clamp(minZoomLevel, maxZoomLevel);
    if (level == config.zoomLevel) return Future.value();
    return saveConfig(config.copy()..zoomLevel = level);
  }

  Future<void> resetZoom() => config.zoomLevel == 0 ? Future.value() : saveConfig(config.copy()..zoomLevel = 0);

  /// Conversation ids, most recently used first.
  final List<String> recentConversationIds = [];

  void _touchConversation(String id) {
    recentConversationIds
      ..remove(id)
      ..insert(0, id);
  }

  /// Conversations, most recently used first, then the rest in Panel 2's order.
  List<Conversation> get recentConversations {
    final byId = {for (final c in conversations) c.id: c};
    return [
      for (final id in recentConversationIds)
        if (byId[id] != null) byId[id]!,
      for (final c in conversations)
        if (!recentConversationIds.contains(c.id)) c,
    ];
  }

  /// The first key of a chord the user has pressed, shown in the status bar.
  String? pendingChord;

  void setPendingChord(String? keys) {
    if (pendingChord == keys) return;
    pendingChord = keys;
    notifyListeners();
  }

  /// Tabbed or Split-Grid View applies to the Models section, so choosing one
  /// shows that section.
  void setLayout(ResponseLayout l) {
    layout = l;
    if (section != ConsultationSection.models) {
      selectSection(ConsultationSection.models);
      return;
    }
    notifyListeners();
  }

  void toggleLayout() => setLayout(layout == ResponseLayout.tabbed ? ResponseLayout.grid : ResponseLayout.tabbed);

  /// The title a consultation's first prompt gives it.
  static String _titleFrom(String prompt) => prompt.length > 48 ? '${prompt.substring(0, 48)}…' : prompt;

  // ── Files added to the next turn (D91, D92) ───────────────────────────────

  /// The most files one turn can have.
  static const maxTurnFiles = 10;

  /// The largest text file a turn can have, and the most text a PDF can
  /// give, in bytes.
  static const maxTurnFileBytes = 256 * 1024;

  /// The largest image a turn can have, in bytes.
  static const maxImageBytes = 5 * 1024 * 1024;

  /// The most image bytes one turn can have, in all.
  static const maxTurnImageBytes = 20 * 1024 * 1024;

  /// The largest PDF read, in bytes, and so the most of any file read.
  static const maxPdfBytes = 20 * 1024 * 1024;

  /// The files added in the composer, for the next turn.
  final List<TurnFile> pendingFiles = [];

  /// Adds files read as [bytes] by name to the next turn, at most
  /// [maxTurnFiles] in all; a file with the name of one already added replaces
  /// it. Text files (UTF-8, up to [maxTurnFileBytes]) are taken as they are;
  /// PNG, JPEG and GIF images up to [maxImageBytes] as images; PDFs up to
  /// [maxPdfBytes] as the text the Local Model Gateway reads from them (D92).
  /// Returns why any file was left out, one line each.
  Future<List<String>> addPendingFiles(List<(String, List<int>)> files) async {
    final problems = <String>[];
    for (final (name, bytes) in files) {
      final file = await _turnFileOf(name, bytes, problems);
      if (file == null) continue;
      final existing = pendingFiles.indexWhere((f) => f.name == name);
      final imageBytes = [
        for (final (i, f) in pendingFiles.indexed)
          if (f.isImage && i != existing) f.size,
      ].fold(0, (a, b) => a + b);
      if (file.isImage && imageBytes + file.size > maxTurnImageBytes) {
        problems.add('$name was not added: a turn\'s images can be at most ${formatBytes(maxTurnImageBytes)} in all.');
      } else if (existing >= 0) {
        pendingFiles[existing] = file;
      } else if (pendingFiles.length >= maxTurnFiles) {
        problems.add('$name was not added: a turn can have at most $maxTurnFiles files.');
      } else {
        pendingFiles.add(file);
      }
    }
    notifyListeners();
    return problems;
  }

  /// [bytes] as a turn's file, by what they start with; null, with the reason
  /// added to [problems], when it cannot be added.
  Future<TurnFile?> _turnFileOf(String name, List<int> bytes, List<String> problems) async {
    bool startsWith(List<int> magic) =>
        bytes.length >= magic.length && Iterable.generate(magic.length).every((i) => bytes[i] == magic[i]);
    final mimeType = startsWith(const [0x89, 0x50, 0x4E, 0x47])
        ? 'image/png'
        : startsWith(const [0xFF, 0xD8, 0xFF])
        ? 'image/jpeg'
        : startsWith(const [0x47, 0x49, 0x46, 0x38])
        ? 'image/gif'
        : null;
    if (mimeType != null) {
      if (bytes.length > maxImageBytes) {
        problems.add('$name is larger than ${formatBytes(maxImageBytes)}, the most an image can be.');
        return null;
      }
      return TurnFile(name: name, kind: TurnFileKind.image, image: base64Encode(bytes), mimeType: mimeType);
    }
    if (startsWith(const [0x25, 0x50, 0x44, 0x46])) {
      if (bytes.length > maxPdfBytes) {
        problems.add('$name is larger than ${formatBytes(maxPdfBytes)}, the most a PDF can be.');
        return null;
      }
      final String text;
      final int pages;
      try {
        (text, pages) = await services.onDevice.documentText(bytes);
      } on LocalModelGatewayUnreachableException {
        problems.add('$name was not added: the Local Model Gateway reads PDFs, and it is not running.');
        return null;
      } on LocalModelGatewayException catch (e) {
        problems.add(
          e.statusCode == 404 || e.statusCode == 405
              ? '$name was not added: update the Local Model Gateway to add PDFs.'
              : '$name was not added. ${e.message}',
        );
        return null;
      } catch (e) {
        problems.add('$name was not added: $e');
        return null;
      }
      if (text.trim().isEmpty) {
        problems.add('$name has no text to read; it may be scanned.');
        return null;
      }
      if (utf8.encode(text).length > maxTurnFileBytes) {
        problems.add('$name has more than ${formatBytes(maxTurnFileBytes)} of text, the most a PDF can give.');
        return null;
      }
      return TurnFile(name: name, kind: TurnFileKind.pdf, text: text, pages: pages);
    }
    if (bytes.length > maxTurnFileBytes) {
      problems.add('$name is larger than ${formatBytes(maxTurnFileBytes)}, the most a text file can be.');
      return null;
    }
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      problems.add('$name is not a text, PDF or image file.');
      return null;
    }
    if (text.contains('\u0000')) {
      problems.add('$name is not a text, PDF or image file.');
      return null;
    }
    return TurnFile(name: name, text: text);
  }

  /// Whether [m] can see images (D92): an On Device model whose Ollama
  /// reports vision, or an OpenRouter Model.
  bool seesImages(RosterModel m) => switch (m.llmType) {
    LlmType.onDevice =>
      (smokeTests[m.id]?.capabilities.contains('vision') ?? false) ||
          (installedHere?.any((i) => i.providerModelId == m.providerModelId && i.capabilities.contains('vision')) ??
              false),
    LlmType.frontierSaas => true,
    _ => false,
  };

  /// The Active Roster's models that cannot see the next turn's images, and
  /// the Distillation Model when it cannot either (D93): they get only the
  /// images' names.
  List<RosterModel> get blindToPendingImages {
    if (!pendingFiles.any((f) => f.isImage)) return const [];
    final blind = [...consultRoster.where((m) => !seesImages(m))];
    if (distillationModel case final d? when !seesImages(d) && !blind.contains(d)) blind.add(d);
    return blind;
  }

  /// Removes [file] from the next turn.
  void removePendingFile(TurnFile file) {
    if (pendingFiles.remove(file)) notifyListeners();
  }

  /// Sends [prompt] to the Active Roster, with the [pendingFiles]. Returns an
  /// error message, or null.
  String? sendPrompt(String prompt) {
    final error = validatePrompt(prompt);
    if (error != null) return error;
    final text = prompt.trim();
    final models = consultRoster;
    for (final m in models) {
      fitContextWindow(m);
    }

    var c = selectedConversation;
    if (c == null) {
      newConversation();
      c = selectedConversation!;
    }
    // A description the user gave is kept; otherwise the first prompt names it.
    if (c.turns.isEmpty && c.title.trim().isEmpty) {
      c.title = uniqueConsultationName(_titleFrom(text));
    }

    // What each model is sent, before this turn is added (D51): the shared
    // thread of Refinements and Distillations, then the prompt with its files.
    final files = [...pendingFiles];
    pendingFiles.clear();
    final images = [for (final f in files) ?f.image];
    final histories = [
      for (final m in models)
        chatHistoryFor(c, m.id, promptWithFiles(text, files), images: images, seesImages: seesImages(m)),
    ];
    const labels = 'ABCDEFGHIJ';
    final turn =
        Turn(
            id: _uniqueId('t'),
            prompt: text,
            files: files,
            createdAt: DateTime.now(),
            responses: [
              for (var i = 0; i < models.length; i++)
                ModelResponse(modelId: models[i].id, blindLabel: labels[i % labels.length])
                  ..provenance = ResponseProvenance.of(models[i])
                  ..sample = services.gateway.isSample(models[i]),
            ],
          )
          ..summaryModelId = distillationModel?.id
          ..requestedTemplateVersion = nextDistillationVersion;
    final consultation = c..turns.add(turn);
    consultation.updatedAt = turn.createdAt;
    _ensureStored(consultation);
    _persist((s) => s.appendTurn(consultation.id, turn));
    selectedTurnId = turn.id;
    activeResponseIndex = 0;
    _lastModelIndex = 0;
    _consulting.add(turn.id);
    notifyListeners();

    for (var i = 0; i < models.length; i++) {
      _streamResponse(consultation, turn, turn.responses[i], models[i], histories[i]);
    }
    if (models.isEmpty) {
      turn.summaryStatus = ResponseStatus.done;
      _consulting.remove(turn.id);
    }
    return null;
  }

  /// Streams [model]'s answer to [history] into [response].
  void _streamResponse(
    Conversation consultation,
    Turn turn,
    ModelResponse response,
    RosterModel model,
    List<ChatMessage> history,
  ) {
    final started = DateTime.now();
    final countCost = _costMeter(model);
    _liveResponses.add(response);
    final sub = services.gateway
        .streamCompletion(model, history)
        .listen(
          (event) {
            countCost(event);
            switch (event) {
              case CompletionText(:final text):
                response.status = ResponseStatus.streaming;
                response.latency ??= DateTime.now().difference(started);
                response.text += text;
                response.tokens++;
              case CompletionUsage(:final promptTokens, :final tokens, :final tokensPerSecond, :final duration):
                // The model's own count replaces the count of streamed pieces.
                response
                  ..tokens = tokens ?? response.tokens
                  ..promptTokens = promptTokens
                  ..tokensPerSecond = tokensPerSecond
                  ..duration = duration;
            }
            notifyListeners();
          },
          onError: (Object e) {
            _liveResponses.remove(response);
            response.status = ResponseStatus.error;
            response.failure = e is CompletionException ? e.failure : ResponseFailure.other;
            response.errorDetail = '$e';
            _recordResponse(consultation, turn, response);
            _finishIfAllArrived(turn);
            notifyListeners();
          },
          onDone: () {
            _liveResponses.remove(response);
            if (response.status != ResponseStatus.error) response.status = ResponseStatus.done;
            _recordResponse(consultation, turn, response);
            _finishIfAllArrived(turn);
            notifyListeners();
          },
          cancelOnError: true,
        );
    (_streams[turn.id] ??= []).add(sub);
  }

  /// The turn that holds [response].
  Turn? turnOf(ModelResponse response) {
    for (final c in [?selectedConversation, ...conversations]) {
      for (final t in c.turns) {
        if (t.responses.contains(response)) return t;
      }
    }
    return null;
  }

  /// Whether [response]'s model can be asked again: it failed, and its model
  /// is still in the Model Library and not blocked by Offline Lock.
  bool canRetryResponse(ModelResponse response) {
    final m = modelById(response.modelId);
    return response.status == ResponseStatus.error && m != null && !blockedByOfflineLock(m);
  }

  /// Asks [response]'s model again after it failed, with the turns before
  /// [turn] and the model's settings now (D90). The turn is distilled again
  /// once the new answer is in.
  void retryResponse(Turn turn, ModelResponse response) {
    final c = _conversationOf(turn);
    final model = modelById(response.modelId);
    if (c == null || model == null || !canRetryResponse(response)) return;
    fitContextWindow(model);
    response
      ..text = ''
      ..status = ResponseStatus.waiting
      ..tokens = 0
      ..latency = null
      ..promptTokens = null
      ..tokensPerSecond = null
      ..duration = null
      ..failure = null
      ..errorDetail = null
      ..provenance = ResponseProvenance.of(model);
    _cancelDistillation(turn.id);
    turn
      ..summary = ''
      ..summaryError = null
      ..summaryFailure = null
      ..summaryOutOfDate = false
      ..summaryStatus = ResponseStatus.waiting;
    _consulting.add(turn.id);
    _streamResponse(
      c,
      turn,
      response,
      model,
      chatHistoryFor(c, model.id, turn.fullPrompt, before: turn, images: turn.images, seesImages: seesImages(model)),
    );
    notifyListeners();
  }

  /// Records [response]'s final state in the Knowledge Cloud. A response that
  /// arrives after the turn has training material joins its Preference Pairs.
  void _recordResponse(Conversation c, Turn turn, ModelResponse response) {
    c.updatedAt = DateTime.now();
    _rebuildPairsFor(turn);
    _persist((s) => s.recordResponse(c.id, turn.id, response));
  }

  /// The consultation that holds [turn].
  Conversation? _conversationOf(Turn turn) => conversations.where((c) => c.turns.contains(turn)).firstOrNull;

  /// The turns whose Distillation [turn]'s Refinement can copy in (D96):
  /// that turn and the earlier ones in its consultation, with a finished
  /// Distillation, the latest first, so this turn's comes first once it is
  /// complete.
  List<Turn> distillationsFor(Turn turn) {
    final turns = _conversationOf(turn)?.turns ?? [turn];
    final i = turns.indexOf(turn);
    final upTo = i < 0 ? [turn] : turns.sublist(0, i + 1);
    return [
      for (final t in upTo.reversed)
        if (t.summaryStatus == ResponseStatus.done && t.summary.trim().isNotEmpty) t,
    ];
  }

  /// The earlier turns whose saved Refinement [turn]'s Refinement can copy
  /// in (D98), the latest first, so the previous turn's comes first.
  List<Turn> refinementsFor(Turn turn) {
    final turns = _conversationOf(turn)?.turns ?? [turn];
    final i = turns.indexOf(turn);
    if (i <= 0) return [];
    return [
      for (final t in turns.sublist(0, i).reversed)
        if (t.refinement?.text.trim().isNotEmpty ?? false) t,
    ];
  }

  /// The number of [turn] in its consultation, from 1.
  int turnNumber(Turn turn) => (_conversationOf(turn)?.turns.indexOf(turn) ?? 0) + 1;

  void _recordSummary(Turn turn) {
    final c = _conversationOf(turn);
    if (c == null) return;
    _rebuildPairsFor(turn);
    _persist((s) => s.recordSummary(c.id, turn));
  }

  /// Runs the Distillation Model once every response of [turn] has finished or failed.
  void _finishIfAllArrived(Turn turn) {
    if (turn.responses.every((r) => r.status == ResponseStatus.done || r.status == ResponseStatus.error)) {
      _runConsultation(turn);
    }
  }

  /// Simulates how On Device models' answers fail (review build).
  void simulateOnDeviceFailure(ResponseFailure? failure) {
    doctorSimulator?.onDeviceFailure = failure;
    notifyListeners();
  }

  /// The largest context window option below [m]'s whose estimate fits this
  /// device's GPU, else the next one down; null when none is smaller.
  int? lowerContextWindowFor(RosterModel m) {
    final smaller = contextWindowOptions.where((c) => c < m.contextWindow).toList()..sort();
    if (smaller.isEmpty) return null;
    final gpu = gpuTotalGb;
    final size = m.fileSizeBytes;
    if (gpu != null && size != null) {
      final kv = kvBytesPerTokenOf(m);
      final fits = smaller.where((c) => estimatedVramGb(size, contextWindow: c, kvBytesPerToken: kv) <= gpu);
      if (fits.isNotEmpty) return fits.last;
    }
    return smaller.last;
  }

  // ── Distillation Model (D67, D69) ────────────────────────────────────────

  /// The models that can distill a turn now: every model in the Model
  /// Library whose health is a solid circle (healthy), less those Offline
  /// Lock blocks and those whose context window cannot reach what a
  /// Distillation needs (D90), in the Model Library's order on screen.
  List<RosterModel> get distillationCandidates {
    final needed = distillationContextNeeded;
    return [
      for (final type in LlmType.values)
        ...roster.where(
          (m) =>
              m.llmType == type &&
              m.health == HealthStatus.healthy &&
              !blockedByOfflineLock(m) &&
              reachableContextWindow(m) >= needed,
        ),
    ];
  }

  /// Room for the responses in [distillationContextNeeded], in tokens.
  static const distillationResponseRoom = 2048;

  /// The context window a Distillation needs at least (D90): the latest
  /// Distillation Configuration's instructions and output budget, and room
  /// for the responses.
  int get distillationContextNeeded {
    final content = config.distillation.current.content;
    final instructions = DistillationRequest.assemble(
      content,
      turnDate: DateTime(2026),
      prompt: '',
      responses: const {},
    ).estimatedInputTokens;
    return instructions + content.maxOutputTokens + distillationResponseRoom;
  }

  /// The largest context window [m] can have: an On Device model's largest
  /// that fits the GPU, when that is known and larger; otherwise its own.
  int reachableContextWindow(RosterModel m) {
    final largest = largestContextWindowFor(m);
    return largest != null && largest > m.contextWindow ? largest : m.contextWindow;
  }

  /// The configuration content [turn] is distilled with.
  DistillationContent _distillationContentFor(Turn turn) {
    final configuration = config.distillation;
    final version =
        (turn.requestedTemplateVersion == null ? null : configuration.version(turn.requestedTemplateVersion!)) ??
        (turn.summaryTemplateVersion == null ? null : configuration.version(turn.summaryTemplateVersion!)) ??
        configuration.current;
    return version.content;
  }

  /// The context window [turn]'s Distillation needs: its request and the
  /// output budget, and its images when [model] can see them (D93).
  int distillationTokensFor(Turn turn, [RosterModel? model]) {
    final content = _distillationContentFor(turn);
    final images = model != null && seesImages(model);
    return _distillationRequest(turn, content, images: images).estimatedInputTokens + content.maxOutputTokens;
  }

  /// The context window to give [m] so that it can distill [turn], or null
  /// when its window already holds it or none that fits the GPU does.
  int? distillationContextWindowFor(RosterModel m, Turn turn) {
    final needed = distillationTokensFor(turn, m);
    if (m.contextWindow >= needed) return null;
    return contextWindowAtLeast(m, needed);
  }

  /// The other models that could distill [turn]: candidates whose context
  /// window can hold it.
  List<RosterModel> otherDistillationModelsFor(Turn turn) {
    return [
      for (final m in distillationCandidates)
        if (m.id != turn.summaryModelId && reachableContextWindow(m) >= distillationTokensFor(turn, m)) m,
    ];
  }

  /// Gives [turn]'s Distillation Model the context window it needs, then
  /// distills the turn again (D90).
  void enlargeContextWindowAndDistill(Turn turn) {
    final m = turn.summaryModelId == null ? null : modelById(turn.summaryModelId!);
    if (m == null) return;
    final window = distillationContextWindowFor(m, turn);
    if (window == null) return;
    setContextWindow(m, window, chosen: m.contextWindowChosen);
    retryDistillation(turn);
  }

  /// Distills [turn] again after it failed.
  void retryDistillation(Turn turn) {
    if (turn.summaryStatus != ResponseStatus.error) return;
    _distillAgain(turn);
  }

  /// The model that will distill the next turn (D69): the last model used to
  /// distil a turn in any consultation, while it is healthy; out of the box,
  /// or when that one is not healthy, the first healthy model in the Model
  /// Library. Null when none is healthy.
  RosterModel? get distillationModel {
    final candidates = distillationCandidates;
    return candidates.where((m) => m.id == config.distillationModelId).firstOrNull ?? candidates.firstOrNull;
  }

  /// Picks [modelId] as the Distillation Model of [turn], and of the turns
  /// after it. A Distillation already made, or being made, by another model is
  /// made again by the new one; the turn records which model made it, so the
  /// choice is part of the consultation's history.
  void setDistillationModel(Turn turn, String modelId) {
    final model = modelById(modelId);
    if (model == null || !distillationCandidates.contains(model)) return;
    _rememberDistillationModel(modelId);
    fitContextWindow(model, atLeast: distillationTokensFor(turn, model));
    if (turn.summaryModelId == modelId && turn.summaryStatus != ResponseStatus.error) return;
    turn.summaryModelId = modelId;
    _distillAgain(turn);
  }

  /// The configuration version that will distill the next turn, picked above
  /// the Model Roster: null is *Latest* (D69). Kept for this session.
  String? get nextDistillationVersion => switch (_nextDistillationVersion) {
    final v? when config.distillation.version(v) != null && v != config.distillation.current.id => v,
    _ => null,
  };
  String? _nextDistillationVersion;

  /// Picks the Distillation Model of the next turn, and of the turns after it.
  void setNextDistillationModel(String modelId) {
    final model = modelById(modelId);
    if (model == null || !distillationCandidates.contains(model)) return;
    _rememberDistillationModel(modelId);
    fitContextWindow(model, atLeast: distillationContextNeeded);
    notifyListeners();
  }

  /// Picks the configuration version of the next turn, or *Latest* when null.
  void setNextDistillationVersion(String? label) {
    if (label != null && config.distillation.version(label) == null) return;
    _nextDistillationVersion = label;
    notifyListeners();
  }

  /// The configuration version picked for [turn] in the Distillation tab:
  /// null is *Latest* (D69).
  String? distillationVersionPickedFor(Turn turn) {
    if (turn.requestedTemplateVersion case final v?) return v;
    final used = distillationVersionId(turn.summaryTemplateVersion);
    return used == null || used == config.distillation.current.id ? null : used;
  }

  /// What to know about the version [turn] recorded, or null: this device
  /// does not have it, or it has the same id with other content, such as a
  /// custom version saved on two devices at once (D106).
  String? distillationVersionCaveat(Turn turn) {
    final id = distillationVersionId(turn.summaryTemplateVersion);
    if (id == null) return null;
    final v = config.distillation.version(id);
    if (v == null) return 'This turn was distilled with ${distillationVersionMissingLabel(id)}.';
    final used = turn.summaryTemplateFingerprint;
    if (used != null && used != v.fingerprint) {
      return 'This turn was distilled with a ${v.label} whose content differs from ${v.label} on this device.';
    }
    return null;
  }

  /// Picks the configuration version [label] for [turn], or *Latest* when
  /// null. A turn already distilled with another version is distilled again.
  void setDistillationVersion(Turn turn, String? label) {
    if (label != null && config.distillation.version(label) == null) return;
    if (label == distillationVersionPickedFor(turn)) return;
    turn.requestedTemplateVersion = label;
    _distillAgain(turn);
  }

  void _rememberDistillationModel(String modelId) {
    if (config.distillationModelId != modelId) unawaited(saveConfig(config.copy()..distillationModelId = modelId));
  }

  /// Distills [turn] again, with its picked model and version: now if its
  /// responses have all arrived, otherwise when they have.
  void _distillAgain(Turn turn) {
    if (turn.summaryStatus == ResponseStatus.waiting) {
      notifyListeners();
      // Interrupted, with every response in: run it now.
      if (distillationStalled(turn)) _runConsultation(turn);
      return;
    }
    _cancelDistillation(turn.id);
    turn
      ..summary = ''
      ..summaryError = null
      ..summaryFailure = null
      ..summaryOutOfDate = false
      ..summaryStatus = ResponseStatus.waiting;
    notifyListeners();
    _finishIfAllArrived(turn);
  }

  /// Each turn's running Distillation and its timeout, by turn id.
  final Map<String, StreamSubscription<CompletionEvent>> _distillations = {};
  final Map<String, Timer> _distillationTimers = {};

  void _cancelDistillation(String turnId) {
    _distillations.remove(turnId)?.cancel();
    _distillationTimers.remove(turnId)?.cancel();
  }

  /// What the earlier turns of [turn]'s consultation carry forward to the
  /// Distillation Model (D51): each prompt, then its Refinement, otherwise its
  /// Distilled Response.
  List<(String, String)> _priorTurnsOf(Turn turn) {
    final c = _conversationOf(turn);
    if (c == null) return const [];
    return [
      for (final t in c.turns.takeWhile((t) => t != turn))
        if (t.refinement?.text ??
                (t.summaryStatus == ResponseStatus.done
                    ? TurnDistillationParts.parse(t.summary).distilledResponse
                    : null)
            case final answer? when answer.trim().isNotEmpty)
          (t.fullPrompt, answer),
    ];
  }

  /// The request [content] makes for [turn] (§ 1.2 of the specification):
  /// finished responses only, in an order shuffled by the turn's id, so the
  /// same turn is always presented the same way. With [budget] characters,
  /// each response is cut to its share, with a banner (C7). With [images], a
  /// Distillation Model that can see gets the turn's images (D93).
  DistillationRequest _distillationRequest(Turn turn, DistillationContent content, {int? budget, bool images = false}) {
    final done = {
      for (final r in turn.responses)
        if (r.status == ResponseStatus.done && r.text.isNotEmpty) r.blindLabel: r.text,
    };
    final share = budget == null || done.isEmpty ? null : budget ~/ done.length;
    final responses = {
      for (final e in done.entries)
        e.key: share != null && e.value.length > share
            ? '${e.value.substring(0, share)}\n[TRUNCATED: originally ${e.value.length} characters]'
            : e.value,
    };
    final order = done.keys.toList()..shuffle(Random(turn.id.hashCode));
    return DistillationRequest.assemble(
      content,
      turnDate: turn.createdAt,
      prompt: turn.fullPrompt,
      responses: responses,
      priorTurns: _priorTurnsOf(turn),
      order: order,
      failed: turn.responses.where((r) => r.status == ResponseStatus.error).length,
      images: images ? turn.images : const [],
    );
  }

  /// The request the Distillation Configuration view's *Assembled prompt*
  /// shows: the selected turn's, or a sample turn's.
  DistillationRequest assembledDistillationPrompt(DistillationContent content) {
    final turn =
        selectedTurn ??
        Turn(
          id: 'sample',
          prompt: 'How should I structure the data layer of a Flutter app that must run on desktop and web?',
          createdAt: DateTime(2026, 12, 26, 9),
          responses: [
            for (final (l, t) in [
              ('A', 'Use repository interfaces with a mock for tests.'),
              ('B', 'Separate domain, data and UI layers.'),
            ])
              ModelResponse(modelId: l, blindLabel: l)
                ..text = t
                ..status = ResponseStatus.done,
          ],
        );
    return _distillationRequest(turn, content);
  }

  /// Runs [turn]'s Distillation Model over its finished responses, once every
  /// response has finished or failed (Q38: when it runs is still open), with
  /// the picked configuration version, *Latest* by default. The turn records
  /// the model and the version it used.
  void _runConsultation(Turn turn) {
    if (turn.summaryStatus != ResponseStatus.waiting) return;
    final picked = turn.summaryModelId == null ? null : modelById(turn.summaryModelId!);
    final model = picked != null && distillationCandidates.contains(picked) ? picked : distillationModel;
    void fail(String why, DistillationFailure failure) {
      _consulting.remove(turn.id);
      turn
        ..summaryStatus = ResponseStatus.error
        ..summaryFailure = failure
        ..summaryError = why;
      notifyListeners();
    }

    if (model == null) {
      if (picked != null) turn.summaryModelId = null;
      return fail(
        'No model in the Model Library is healthy and has a large enough context window, so none can distill '
        'this turn.',
        DistillationFailure.noModel,
      );
    }
    final configuration = config.distillation;
    final version =
        (turn.requestedTemplateVersion == null ? null : configuration.version(turn.requestedTemplateVersion!)) ??
        configuration.current;
    final content = version.content;
    final sees = seesImages(model);
    var request = _distillationRequest(turn, content, images: sees);
    fitContextWindow(model, atLeast: request.estimatedInputTokens + content.maxOutputTokens);
    // What fits: the model's context window less the output budget (C7).
    final room = model.contextWindow - content.maxOutputTokens;
    if (request.estimatedInputTokens > room) {
      if (content.overflow == OverflowPolicy.truncateWithBanner && room > 0) {
        final fixed = _distillationRequest(turn, content, budget: 0, images: sees).estimatedInputTokens;
        request = _distillationRequest(
          turn,
          content,
          budget: ((room - fixed) * 4).clamp(0, 1 << 30).toInt(),
          images: sees,
        );
      } else {
        turn.summaryModelId = model.id;
        return fail(
          'The responses (about ${request.estimatedInputTokens} tokens) and the output budget '
          '(${content.maxOutputTokens}) do not fit ${model.name}\'s context window (${model.contextWindow}). Pick a '
          'model with a larger context window, or lower the output budget (C9) or choose Truncate with a banner (C7) '
          'in the Distillation Configuration.',
          DistillationFailure.overflow,
        );
      }
    }
    _rememberDistillationModel(model.id);
    turn
      ..summaryModelId = model.id
      ..summaryGovernance = model.governance
      ..summaryTemplateVersion = version.id
      ..summaryTemplateFingerprint = version.fingerprint
      ..requestedTemplateVersion = null
      ..summaryError = null
      ..summaryTokens = null
      ..summaryPromptTokens = null
      ..summaryContextWindow = model.contextWindow
      ..summaryStatus = ResponseStatus.streaming;
    late final StreamSubscription<CompletionEvent> sub;
    void finish() {
      if (_distillations[turn.id] == sub) {
        _distillations.remove(turn.id);
        _distillationTimers.remove(turn.id)?.cancel();
      }
    }

    final countCost = _costMeter(model);
    sub = services.gateway
        .streamDistillation(model, request)
        .listen(
          (event) {
            countCost(event);
            switch (event) {
              case CompletionText(:final text):
                turn.summary += text;
                turn.summaryTokens = (turn.summaryTokens ?? 0) + 1;
              case CompletionUsage(:final promptTokens, :final tokens):
                // The model's own count replaces the count of streamed pieces.
                turn
                  ..summaryTokens = tokens ?? turn.summaryTokens
                  ..summaryPromptTokens = promptTokens;
            }
            notifyListeners();
          },
          onError: (Object e) {
            finish();
            fail('${model.name} could not distill this turn: $e', DistillationFailure.other);
          },
          onDone: () {
            finish();
            _consulting.remove(turn.id);
            turn.summaryStatus = ResponseStatus.done;
            _recordSummary(turn);
            notifyListeners();
          },
          cancelOnError: true,
        );
    _distillations[turn.id] = sub;
    _distillationTimers[turn.id] = Timer(Duration(seconds: content.timeoutSeconds), () {
      if (_distillations[turn.id] != sub) return;
      _cancelDistillation(turn.id);
      fail(
        '${model.name} did not finish the Distillation within ${content.timeoutSeconds} seconds (C9).',
        DistillationFailure.timeout,
      );
    });
  }

  // ── Distillation Configuration view (D70) ────────────────────────────────

  /// The section Panel 3 edits.
  DistillationSection distillationSection = DistillationSection.persona;

  /// Panel 3 shows the assembled prompt in place of a section.
  bool assembledPromptOpen = false;

  /// The version chosen to be shown, or null for the default. While there
  /// is a draft, the version it edits is shown instead.
  String? viewedDistillationVersion;

  /// The version the sections are compared with, or null.
  String? comparedDistillationVersion;

  DistillationConfiguration get distillationConfig => config.distillation;

  /// The saved version the view shows and edits: the one the draft edits,
  /// else the one chosen, else the default. Any version can be edited; Save
  /// makes the next custom version from it.
  DistillationVersion get distillationShownVersion {
    final c = distillationConfig;
    if (c.draft != null) return c.editing;
    return (viewedDistillationVersion == null ? null : c.version(viewedDistillationVersion!)) ?? c.current;
  }

  /// What the view shows: the draft, or the version shown.
  DistillationContent get distillationShown => distillationConfig.draft ?? distillationShownVersion.content;

  DistillationContent? get comparedDistillation =>
      comparedDistillationVersion == null ? null : distillationConfig.version(comparedDistillationVersion!)?.content;

  /// The sections with unsaved changes.
  Set<DistillationSection> get unsavedDistillationSections {
    final c = distillationConfig;
    final draft = c.draft;
    if (draft == null) return const {};
    return {
      for (final s in DistillationSection.values)
        if (!draft.sameSection(c.editing.content, s)) s,
    };
  }

  /// Opens the Distillation Configuration view, at [version] when given
  /// (such as the version a turn used) and at [section]. Unsaved changes keep
  /// the version they edit in view.
  void openDistillationConfiguration({String? version, DistillationSection? section}) {
    view = AppView.distillation;
    sidePanelVisible = true;
    viewedDistillationVersion = version != null && distillationConfig.version(version) != null ? version : null;
    if (section != null) {
      distillationSection = section;
      assembledPromptOpen = false;
    }
    notifyListeners();
  }

  void selectDistillationSection(DistillationSection s) {
    distillationSection = s;
    assembledPromptOpen = false;
    notifyListeners();
  }

  void openAssembledPrompt() {
    assembledPromptOpen = true;
    notifyListeners();
  }

  /// Shows version [id] to read and edit, or the default when null. Unsaved
  /// changes to another version are discarded (the view asks first).
  void viewDistillationVersion(String? id) {
    final c = distillationConfig;
    if (c.draft != null && (id ?? c.current.id) != c.editing.id) {
      c
        ..draft = null
        ..draftOf = null;
      _draftSave?.cancel();
      unawaited(services.config.save(config));
    }
    viewedDistillationVersion = id;
    notifyListeners();
  }

  void compareDistillationWith(String? label) {
    comparedDistillationVersion = label;
    notifyListeners();
  }

  /// Edits the draft of the version shown.
  void editDistillation(void Function(DistillationContent c) change) {
    final c = distillationConfig;
    final base = distillationShownVersion;
    final draft = (c.draft ?? base.content).copy();
    change(draft);
    final same = draft.sameAs(base.content);
    c
      ..draft = same ? null : draft
      ..draftOf = same ? null : base.id;
    viewedDistillationVersion = base.id;
    notifyListeners();
    _saveDistillationDraftSoon();
  }

  Timer? _draftSave;

  /// The draft is kept on this device until it is saved or discarded (D70).
  void _saveDistillationDraftSoon() {
    _draftSave?.cancel();
    _draftSave = Timer(const Duration(milliseconds: 400), () => unawaited(services.config.save(config)));
  }

  /// Why the draft cannot be saved now, or null.
  String? get distillationSaveProblem {
    final shown = distillationShown;
    for (final s in DistillationSection.values) {
      if (shown.problemIn(s) case final p?) return '${s.number}: $p';
    }
    return null;
  }

  /// Saves the draft as the next custom version, edited from the version
  /// shown, and shows it; new turns keep their default (D106). Returns an
  /// error, or null.
  Future<String?> saveDistillation() async {
    final c = distillationConfig;
    final draft = c.draft;
    if (draft == null) return 'Nothing to save.';
    if (distillationSaveProblem case final p?) return p;
    final v = c.save(draft);
    viewedDistillationVersion = v.id;
    _draftSave?.cancel();
    await services.config.save(config);
    notifyListeners();
    return null;
  }

  void discardDistillationDraft() {
    final c = distillationConfig;
    viewedDistillationVersion = c.editing.id;
    c
      ..draft = null
      ..draftOf = null;
    _draftSave?.cancel();
    unawaited(services.config.save(config));
    notifyListeners();
  }

  /// Adds a shared configuration, read with
  /// [DistillationConfiguration.readImport], as the next custom version named
  /// [name] (D108), and selects it in the Version drop-down. Unsaved changes
  /// are discarded (the import dialog says so); new turns keep their version.
  Future<DistillationVersion> addDistillationImport(DistillationImport import, String name) async {
    final c = distillationConfig;
    final v = c.addImport(import, name: name);
    c
      ..draft = null
      ..draftOf = null;
    _draftSave?.cancel();
    viewedDistillationVersion = v.id;
    await services.config.save(config);
    notifyListeners();
    return v;
  }

  /// Names custom version [id] [name] (unique among custom versions). False
  /// when it cannot be.
  Future<bool> renameDistillationVersion(String id, String name) async {
    if (!distillationConfig.renameCustom(id, name)) return false;
    await services.config.save(config);
    notifyListeners();
    return true;
  }

  /// Makes new turns use version [id], or *Standard (latest)* when null
  /// (D106), and shows it unless there are unsaved changes, which keep the
  /// version they edit.
  Future<void> useDistillationVersion(String? id) async {
    final c = distillationConfig;
    if (id != null && c.version(id) == null) return;
    c.use(id);
    if (c.draft == null) viewedDistillationVersion = null;
    await services.config.save(config);
    notifyListeners();
  }

  void stopStreaming() {
    for (final s in _streams.values.expand((l) => l)) {
      s.cancel();
    }
    _streams.clear();
    _liveResponses.clear();
    _consulting.clear();
    for (final id in [..._distillations.keys]) {
      _cancelDistillation(id);
    }
    final t = selectedTurn;
    final c = selectedConversation;
    if (t != null && c != null) {
      for (final r in t.responses) {
        if (r.status == ResponseStatus.waiting || r.status == ResponseStatus.streaming) {
          r.status = ResponseStatus.done;
          _recordResponse(c, t, r);
        }
      }
      // Stopping also stops the Distillation Model, or keeps it from starting.
      if (t.summaryStatus != ResponseStatus.done) {
        t.summaryStatus = ResponseStatus.done;
        _recordSummary(t);
      }
    }
    notifyListeners();
  }

  /// The turn Stop withdraws: the shown consultation's last turn, while it
  /// was sent with Consult and its Distillation has not finished.
  Turn? get stoppableTurn {
    final t = shownConversation?.turns.lastOrNull;
    return t != null && _consulting.contains(t.id) ? t : null;
  }

  /// A prompt Stop handed back, for the composer to take.
  String? _returnedPrompt;

  /// Takes the prompt Stop handed back, once.
  String? takeReturnedPrompt() {
    final p = _returnedPrompt;
    _returnedPrompt = null;
    return p;
  }

  bool get hasReturnedPrompt => _returnedPrompt != null;

  /// Stops every model working on [stoppableTurn], and withdraws the turn:
  /// Panel 3 shows the turn before it, or no responses if there is none, and
  /// its prompt goes back to the composer. Returns the prompt, or null when
  /// there is nothing to stop.
  String? stopConsultation() {
    final c = shownConversation;
    final t = stoppableTurn;
    if (c == null || t == null) return null;
    _withdrawTurn(c, t);
    // The title the first prompt gave goes with it.
    if (c.turns.isEmpty && RegExp('^${RegExp.escape(_titleFrom(t.prompt))}(-\\d+)?\$').hasMatch(c.title)) {
      c.title = '';
      _persist((s) => s.renameConsultation(c.id, ''));
    }
    c.updatedAt = c.turns.lastOrNull?.createdAt ?? c.createdAt;
    selectedTurnId = c.turns.lastOrNull?.id;
    activeResponseIndex = 0;
    _lastModelIndex = 0;
    _returnedPrompt = t.prompt;
    // Its files go back to the composer too, ahead of any added since.
    pendingFiles.insertAll(0, [
      for (final f in t.files)
        if (!pendingFiles.any((p) => p.name == f.name)) f,
    ]);
    notifyListeners();
    return t.prompt;
  }

  /// Stops any model still working on [t], and removes it from [c] with its
  /// Preference Pairs, on every device (`turn.removed`).
  void _withdrawTurn(Conversation c, Turn t) {
    for (final s in _streams.remove(t.id) ?? const <StreamSubscription<Object>>[]) {
      s.cancel();
    }
    _liveResponses.removeAll(t.responses);
    _cancelDistillation(t.id);
    _consulting.remove(t.id);
    c.turns.remove(t);
    pairs.removeWhere((p) => p.turnId == t.id);
    _persist((s) => s.removeTurn(c.id, t.id));
  }

  /// The fewest characters a prompt needs, spaces at either end aside: Consult
  /// stays disabled until the composer holds this many.
  static const minPromptLength = 3;

  /// Why Consult cannot be used now, whatever the prompt, or null when it
  /// can: a Distillation Model must be healthy, which any healthy model can
  /// be, and so must at least one model selected in the Model Roster. The
  /// Consult button is disabled while this is not null, and both its tooltip
  /// and the composer's hint say why.
  String? get consultBlocker {
    if (distillationModel == null) {
      return 'No healthy models are available to consult or distill. Check the Model Library.';
    }
    if (consultRoster.isEmpty) {
      if (offlineLock && activeRoster.any((m) => m.inRosterBar)) {
        return 'Offline Lock is on and no On Device Knowledge Cloud models are active.';
      }
      return 'Select at least one model in the Model Roster to consult.';
    }
    if (!consultRoster.any((m) => m.health == HealthStatus.healthy)) {
      return 'None of the models selected in the Model Roster is healthy yet.';
    }
    return null;
  }

  /// Why [prompt] cannot be sent now, or null if it can. The unreachable
  /// models among those selected are checked again before sending (see
  /// [checkConsultRoster]).
  String? validatePrompt(String prompt) {
    final length = prompt.trim().length;
    if (length == 0) return 'Type a prompt first.';
    if (length < minPromptLength) return 'Type at least $minPromptLength characters.';
    if (selectedConversation?.isArchived ?? false) return 'This consultation is archived. Restore it to continue.';
    return consultBlocker;
  }

  /// Why [text] cannot be saved as the selected turn's Refinement, or null if
  /// it can. The Refinement can build on the Distillation and on elements of any
  /// response, or reference neither; for now it qualifies unless it is
  /// identical, ignoring whitespace, to a response or to the Distillation (Q37).
  String? validateRefinement(String text) {
    final t = selectedTurn;
    if (t == null) return 'Select a turn first.';
    final mine = _normalized(text);
    if (mine.isEmpty) return 'The Refinement is empty.';
    if (t.summary.isNotEmpty &&
        (mine == _normalized(t.summary) ||
            mine == _normalized(TurnDistillationParts.parse(t.summary).distilledResponse))) {
      return 'This is the Distillation as it is. Refine it with your own knowledge and judgment first.';
    }
    for (final r in t.responses) {
      if (r.text.isNotEmpty && mine == _normalized(r.text)) {
        return 'This is ${responseLabel(r)}\'s response as it is. Refine it with your own knowledge and judgment first.';
      }
    }
    return null;
  }

  static String _normalized(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Saves [text] as the selected turn's Refinement. Returns an error
  /// message, or null.
  String? saveRefinement(String text) {
    final error = validateRefinement(text);
    if (error != null) return error;
    final t = selectedTurn!;
    final c = selectedConversation!;
    final r = t.addRefinementVersion(text.trim(), savedAt: DateTime.now());
    refinementDrafts.remove(t.id);
    c.updatedAt = r.savedAt;
    _rebuildPairsFor(t);
    _persist((s) => s.saveRefinement(c.id, t.id, r));
    notifyListeners();
    return null;
  }

  /// Discards the selected turn's Refinement and its Preference Pairs.
  void discardRefinement() {
    final t = selectedTurn;
    final c = selectedConversation;
    if (t == null || c == null || t.refinement == null) return;
    t.clearRefinement();
    refinementDrafts.remove(t.id);
    _rebuildPairsFor(t);
    _persist((s) => s.deleteRefinement(c.id, t.id));
    notifyListeners();
  }

  /// Rebuilds [t]'s Preference Pairs as the Knowledge Cloud does
  /// ([preferencePairsFor]): its saved Refinement or, without one, its
  /// Distilled Response (D81), the chosen side, against every response that
  /// finished. A turn with neither has none.
  void _rebuildPairsFor(Turn t) {
    final previous = pairsOf(t);
    pairs
      ..removeWhere((p) => p.turnId == t.id)
      ..insertAll(0, keepReviews(preferencePairsFor(t), previous));
  }

  /// Display name for a model, respecting Blind Mode.
  String responseLabel(ModelResponse r) =>
      blindMode ? 'Response ${r.blindLabel}' : (modelById(r.modelId)?.name ?? r.provenance?.modelName ?? r.modelId);

  // ── Dataset actions ──────────────────────────────────────────────────────

  /// The datasets Dataset Panel 2 lists, one per consultation with turns,
  /// by its last turn, newest first: only [datasetScopeId] when set, else
  /// those where [datasetSearchField] contains [datasetSearch], any case.
  List<Conversation> get datasetConsultations {
    final q = datasetSearch.trim().toLowerCase();
    final list = [
      for (final c in [...conversations, ...keptConsultations])
        if (c.turns.isNotEmpty)
          if (datasetScopeId != null ? c.id == datasetScopeId : q.isEmpty || datasetSearchField.matches(c, q)) c,
    ]..sort(Conversation.byLastTurn);
    return list;
  }

  /// The consultation whose dataset Dataset Panel 3 shows: the selected one
  /// while Panel 2 lists it, else the first listed.
  Conversation? get datasetConsultation {
    final listed = datasetConsultations;
    return listed.where((c) => c.id == selectedDatasetId).firstOrNull ?? listed.firstOrNull;
  }

  /// Every tag in use, alphabetically, to suggest when adding one.
  List<String> get allConsultationTags => {
    for (final c in [...conversations, ...keptConsultations]) ...c.tags,
  }.toList()..sort();

  int get approvedPairCount => pairs.where((p) => p.status == PairStatus.approved).length;

  /// The Preference Pairs of [t].
  List<PreferencePair> pairsOf(Turn t) => [
    for (final p in pairs)
      if (p.turnId == t.id) p,
  ];

  void setDatasetSearch(String q) {
    datasetSearch = q;
    datasetScopeId = null;
    notifyListeners();
  }

  void selectDataset(String id) {
    selectedDatasetId = id;
    notifyListeners();
  }

  /// Deletes the consultation of Dataset Panel 3 with its data, on every
  /// device ([deleteConsultation]): it also leaves the Consultations view.
  /// A search that held only it lists every consultation again.
  void deleteDataset(String consultationId) {
    if (datasetScopeId == consultationId) {
      datasetScopeId = null;
      datasetSearch = '';
    }
    if (selectedDatasetId == consultationId) selectedDatasetId = null;
    deleteConsultation(consultationId);
  }

  /// Opens the Dataset view on [consultationId]'s dataset, to review and
  /// edit it: Panel 2's search holds its description and lists only it, and
  /// Panel 3 shows it.
  void openDatasetFor(String consultationId) {
    final c = _conversation(consultationId);
    if (c == null) return;
    datasetSearchField = DatasetSearchField.description;
    datasetSearch = c.displayTitle;
    datasetScopeId = c.id;
    selectedDatasetId = c.id;
    setView(AppView.dataset);
  }

  /// Adds [tag] to the consultation; a blank tag, or one it has, changes
  /// nothing. The tag follows the user to every device.
  void addConsultationTag(String consultationId, String tag) {
    final c = _conversation(consultationId);
    final t = Conversation.normalizeTag(tag);
    if (c == null || t.isEmpty || c.tags.contains(t)) return;
    c.tags
      ..add(t)
      ..sort();
    _ensureStored(c);
    _persist((s) => s.setTag(c.id, t, true));
    notifyListeners();
  }

  void removeConsultationTag(String consultationId, String tag) {
    final c = _conversation(consultationId);
    if (c == null || !c.tags.remove(tag)) return;
    _persist((s) => s.setTag(c.id, tag, false));
    notifyListeners();
  }

  /// Deletes [turnId] from its consultation with all its data: its
  /// responses, Distillation, Refinement and Preference Pairs, on every
  /// device. The consultation no longer shows it. A model still working on
  /// it stops.
  void deleteTurn(String consultationId, String turnId) {
    final c = _conversation(consultationId);
    final t = c?.turns.where((t) => t.id == turnId).firstOrNull;
    if (c == null || t == null) return;
    _withdrawTurn(c, t);
    c.updatedAt = c.turns.lastOrNull?.createdAt ?? c.createdAt;
    if (selectedTurnId == turnId) {
      selectedTurnId = c.turns.lastOrNull?.id;
      activeResponseIndex = 0;
      _lastModelIndex = 0;
    }
    notifyListeners();
  }

  void setPairStatus(PreferencePair p, PairStatus s) {
    p.status = s;
    _persist((store) => store.updatePair(p));
    notifyListeners();
  }

  /// Approves every Preference Pair of [t] not yet approved.
  void approveAllPairs(Turn t) {
    for (final p in pairsOf(t)) {
      if (p.status == PairStatus.approved) continue;
      p.status = PairStatus.approved;
      _persist((store) => store.updatePair(p));
    }
    notifyListeners();
  }

  void deletePair(PreferencePair p) {
    pairs.remove(p);
    _persist((store) => store.deletePair(p.id));
    notifyListeners();
  }

  /// The consultations Dataset Panel 2 lists ([datasetConsultations]) as
  /// JSONL, one consultation per line in the capture format, with their tags,
  /// turns, Distillations and Refinements: a collection to keep or share.
  /// Sample responses are left out (Consultation K10).
  /// Dataset Panel 3 exports [only] its consultation the same way.
  String datasetExportJsonl({Conversation? only}) =>
      exportConsultationsJsonl(only == null ? datasetConsultations : [only]);

  /// The exported file's name: `alembra-consultations-2026-12-28-1405.jsonl`
  /// for Panel 2's list, or, for [only] one consultation, its description
  /// in it, such as `alembra-consultation-glaciology-2026-12-28-1405.jsonl`.
  static String datasetExportName(DateTime now, {Conversation? only}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${now.year}-${two(now.month)}-${two(now.day)}-${two(now.hour)}${two(now.minute)}';
    if (only == null) return 'alembra-consultations-$stamp.jsonl';
    var slug = only.title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.length > 40) slug = slug.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
    return slug.isEmpty ? 'alembra-consultation-$stamp.jsonl' : 'alembra-consultation-$slug-$stamp.jsonl';
  }

  /// Exports the approved Preference Pairs as training JSONL. Pairs on sample
  /// responses are never training material, so they are left out
  /// (Consultation K10); [sampleLeftOut] counts them.
  Future<({int exported, int sampleLeftOut})> exportApproved() async {
    final approved = pairs.where((p) => p.status == PairStatus.approved).toList();
    await services.knowledgeCloud.exportPairs(status: PairStatus.approved);
    final sample = approved.where((p) => p.sample).length;
    return (exported: approved.length - sample, sampleLeftOut: sample);
  }

  // ── Training actions ─────────────────────────────────────────────────────

  Checkpoint? get selectedCheckpoint => checkpoints.where((c) => c.version == selectedCheckpointVersion).firstOrNull;

  Checkpoint? get activeCheckpoint => checkpoints.where((c) => c.active).firstOrNull;

  double get trainingProgress => losses.length / trainingSteps;

  void selectCheckpoint(String version) {
    selectedCheckpointVersion = version;
    notifyListeners();
  }

  // ── Training Pipelines (D84) ─────────────────────────────────────────────

  /// The Knowledge Cloud categories Training Panel 2 groups pipelines by, in
  /// the Model Library's order; OpenRouter Models are never trained.
  static final pipelineLocations = [
    for (final t in LlmType.values)
      if (t.isKnowledgeCloud) t,
  ];

  /// The pipeline Training Panel 3 shows: the selected one while it is still
  /// trained, else the first.
  RosterModel? get selectedPipeline =>
      trainingModels.where((m) => m.id == selectedPipelineId).firstOrNull ?? trainingModels.firstOrNull;

  void selectPipeline(String id) {
    selectedPipelineId = id;
    notifyListeners();
  }

  /// Opens the Training Pipelines view on [m]'s pipeline.
  void openPipelineFor(RosterModel m) {
    selectedPipelineId = m.id;
    if (view != AppView.training) setView(AppView.training);
    notifyListeners();
  }

  void setTrainingSchedule(RosterModel m, RecurrenceRule rule) => updateModel(m, (x) => x.trainingSchedule = rule);

  /// Sets the tags whose consultations [m] trains on; none means all data.
  void setTrainingTags(RosterModel m, List<String> tags) =>
      updateModel(m, (x) => x.trainingTags = {for (final t in tags) Conversation.normalizeTag(t)}.toList()..sort());

  /// The Preference Pairs [m]'s next run trains on: the approved ones, not
  /// on sample responses, in consultations carrying any of its tags (every
  /// consultation when it has none), kept ones included, that it has not
  /// trained on yet. Training is incremental (D86): each run continues from
  /// the active checkpoint, and the pipeline records what it trained on by
  /// content ([PreferencePair.trainingKey]), so a pair is trained once, and
  /// again only when its content changes, such as an edited Refinement.
  List<PreferencePair> pipelinePairs(RosterModel m) {
    final turnIds = {
      for (final c in [...conversations, ...keptConsultations])
        if (m.trainingTags.isEmpty || c.tags.any(m.trainingTags.contains))
          for (final t in c.turns) t.id,
    };
    return [
      for (final p in pairs)
        if (p.status == PairStatus.approved &&
            !p.sample &&
            turnIds.contains(p.turnId) &&
            !m.trainedPairKeys.contains(p.trainingKey))
          p,
    ];
  }

  /// The turns [m]'s next run trains on: those with a pair in
  /// [pipelinePairs].
  List<Turn> pipelineTurns(RosterModel m) {
    final ids = {for (final p in pipelinePairs(m)) p.turnId};
    return [
      for (final c in [...conversations, ...keptConsultations])
        for (final t in c.turns)
          if (ids.contains(t.id)) t,
    ];
  }

  /// Trains [m], by default the selected pipeline's model, now. When the run
  /// finishes it is recorded as [m]'s last training run, with the span of
  /// the turns it trained on.
  void trainNow([RosterModel? m]) {
    m ??= selectedPipeline;
    if (training || m == null || !m.isTraining) return;
    final target = m;
    final batch = pipelinePairs(target);
    training = true;
    trainingModelId = target.id;
    losses = [];
    notifyListeners();
    _trainSub = services.training.train().listen(
      (loss) {
        losses = [...losses, loss];
        notifyListeners();
      },
      onDone: () {
        training = false;
        trainingModelId = null;
        final times = [for (final p in batch) p.createdAt]..sort();
        updateModel(target, (x) {
          x.lastTrainingRun = TrainingRun(
            at: DateTime.now(),
            oldestTurnAt: times.firstOrNull,
            newestTurnAt: times.lastOrNull,
          );
          x.trainedPairKeys = {...x.trainedPairKeys, for (final p in batch) p.trainingKey};
        });
        final next = Checkpoint(
          version: 'v${checkpoints.length + 4}',
          baseModel: target.name,
          createdAt: DateTime.now(),
          pairCount: approvedPairCount + 1240,
          evalScore: 0.74,
          passedGate: true,
        );
        for (final c in checkpoints) {
          c.active = false;
        }
        next.active = true;
        checkpoints.insert(0, next);
        selectedCheckpointVersion = next.version;
        notifyListeners();
      },
    );
  }

  void cancelTraining() {
    _trainSub?.cancel();
    training = false;
    trainingModelId = null;
    notifyListeners();
  }

  void rollbackTo(Checkpoint c) {
    if (!c.passedGate) return;
    for (final x in checkpoints) {
      x.active = false;
    }
    c.active = true;
    notifyListeners();
  }

  // ── Memory actions ───────────────────────────────────────────────────────

  MemorySource? get selectedMemorySource => memorySources.where((m) => m.id == selectedMemorySourceId).firstOrNull;

  void selectMemorySource(String id) {
    selectedMemorySourceId = id;
    notifyListeners();
  }

  void toggleMemorySource(MemorySource m) {
    m.enabled = !m.enabled;
    notifyListeners();
  }

  void toggleRag() {
    ragEnabled = !ragEnabled;
    notifyListeners();
  }

  void importHistory(MemorySourceKind kind, String name) {
    final m = MemorySource(
      id: 'm${_ids++}',
      name: name,
      kind: kind,
      items: 500 + _ids % 700,
      lastIndexed: DateTime.now(),
    );
    memorySources.add(m);
    selectedMemorySourceId = m.id;
    notifyListeners();
  }

  void rehydrate(BaseModelRelease release) {
    rehydratingModel = release.name;
    notifyListeners();
  }

  // ── Stewardship actions ──────────────────────────────────────────────────

  StewardItem? get selectedStewardItem => stewardQueue.where((s) => s.id == selectedStewardItemId).firstOrNull;

  void selectStewardItem(String id) {
    selectedStewardItemId = id;
    notifyListeners();
  }

  void decide(StewardItem item, StewardDecision d) {
    item.decision = d;
    notifyListeners();
  }

  @override
  void dispose() {
    for (final s in [..._streams.values.expand((l) => l), ..._distillations.values]) {
      s.cancel();
    }
    for (final t in _distillationTimers.values) {
      t.cancel();
    }
    _draftSave?.cancel();
    _trainSub?.cancel();
    _remoteChanges?.cancel();
    _lifecycle?.dispose();
    services.knowledgeCloud.syncStatus.removeListener(notifyListeners);
    super.dispose();
  }
}

/// Makes [AppState] available to the widget tree.
/// What the sign-in screen says when signing in fails for a reason Alembra
/// does not expect, such as a fault in Google's sign-in plugin.
String unexpectedSignInError(Object error) =>
    'Signing in failed unexpectedly ($error). Reload the page or restart Alembra, then try again.';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// What Dataset Panel 2's search matches, picked in its **Search:** drop-down.
enum DatasetSearchField {
  description('Description', 'Search descriptions'),
  tags('Tags', 'Search tags'),
  descriptionAndTags('Description & Tags', 'Search descriptions and tags'),

  /// Who shared an imported consultation (D80): their name or email.
  importSource('Import Source', 'Search by who shared it'),

  /// The prompts of its turns.
  prompts('Prompts', 'Search prompts'),

  /// Any of the above.
  all('All', 'Search descriptions, tags, prompts and import sources');

  const DatasetSearchField(this.label, this.hint);

  final String label;

  /// The search field's hint.
  final String hint;

  /// Whether [c] matches [query], already trimmed and lower case.
  bool matches(Conversation c, String query) {
    bool description() => c.displayTitle.toLowerCase().contains(query);
    bool tags() => c.tags.any((t) => t.contains(query));
    bool importSource() => switch (c.importedFrom) {
      final from? => from.name.toLowerCase().contains(query) || from.email.toLowerCase().contains(query),
      null => false,
    };
    bool prompts() => c.turns.any((t) => t.prompt.toLowerCase().contains(query));
    return switch (this) {
      DatasetSearchField.description => description(),
      DatasetSearchField.tags => tags(),
      DatasetSearchField.descriptionAndTags => description() || tags(),
      DatasetSearchField.importSource => importSource(),
      DatasetSearchField.prompts => prompts(),
      DatasetSearchField.all => description() || tags() || prompts() || importSource(),
    };
  }
}

/// Panel 2's vertical tabs. Each consultation is on exactly one of them.
enum CollaborationTab {
  /// Every consultation that is neither pinned nor archived.
  active('Active'),

  /// The pinned ones, in the order they were pinned.
  pinned('Pinned'),

  /// Archived: read-only until restored.
  archived('Archived');

  const CollaborationTab(this.label);

  final String label;

  bool lists(Conversation c) =>
      !c.isRemoved &&
      switch (this) {
        active => !c.isArchived && c.pinnedOrder == null,
        pinned => !c.isArchived && c.pinnedOrder != null,
        archived => c.isArchived,
      };
}

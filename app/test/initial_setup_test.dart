// Initial Setup: a build without an OAuth client walks the user through
// making one and pasting it in, and opens the workbench without signing in
// only as the non-functional UX review.

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/auth/configurable_auth.dart';
import 'package:alembra/data/auth/prefs_account_store.dart';
import 'package:alembra/data/firestore/firestore_project.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/initial_setup_screen.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/sign_in_screen.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import 'sign_in_screen_test.dart' show FakeAuth, appState, pumpApp, showAccount;
import 'test_helpers.dart';

const desktopId = '1234567890-abc123def.apps.googleusercontent.com';
const webId = '1234567890-web456.apps.googleusercontent.com';

/// The platform's sign-in for a config, as the app makes it: none without
/// this platform's client.
AuthService fakeCreate(GoogleOAuthConfig c) =>
    c.desktopClientId.isEmpty && c.webClientId.isEmpty ? const UnavailableAuth() : FakeAuth();

Future<ConfigurableAuth> setupAuth({
  GoogleOAuthConfig build = const GoogleOAuthConfig(),
  MemoryOAuthClientStore? store,
}) => ConfigurableAuth.open(build: build, store: store ?? MemoryOAuthClientStore(), create: fakeCreate);

/// Answers every check with [result], and records what was checked.
class FakeChecker implements OAuthClientChecker {
  FakeChecker(this.result);

  final ClientCheck result;
  final checked = <(String, String?)>[];

  @override
  Future<ClientCheck> check({required String id, String? secret}) async {
    checked.add((id, secret));
    return result;
  }
}

const projectId = 'alembra-test';

/// Answers Initial Setup's first question: a first device, or one more
/// for a Google Cloud project set up on [another] device. Then types the
/// project ID, unless [project] is null.
Future<void> choosePath(WidgetTester tester, {bool another = false, String? project = projectId}) async {
  await tester.tap(find.byKey(Key(another ? 'setup-another-device' : 'setup-first-device')));
  await tester.pumpAndSettle();
  if (project != null) await tester.enterText(find.byKey(const Key('setup-project')), project);
}

void main() {
  late List<String> opened;
  late Future<bool> Function(String) previous;

  setUp(() {
    opened = [];
    previous = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
  });
  tearDown(() => urlOpener = previous);

  testWidgets('without an OAuth client the app opens on Initial Setup, never the workbench', (tester) async {
    await pumpApp(tester, fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth));
    appState(tester).simulatePlatform(web: false);
    await tester.pumpAndSettle();
    await choosePath(tester);
    expect(find.byType(InitialSetupScreen), findsOneWidget);
    expect(find.byType(Workbench), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text('For developers'), findsNothing);
    expect(find.text('Initial Setup'), findsOneWidget);
    expect(find.byKey(const Key('setup-client-secret')), findsOneWidget, reason: 'a Desktop client has a secret');
    expect(find.text(setupScopesLine), findsOneWidget, reason: 'one line for Manually add scopes');
    expect(setupScopesLine, contains(GoogleScopes.driveFile));
    expect(setupScopesLine, contains(GoogleScopes.datastore), reason: 'Firestore, in the same paste');
    expect(find.text('Alembra'), findsNWidgets(2), reason: 'the app and client names to paste');
    expect(find.byKey(const Key('client-name')), findsOneWidget, reason: 'the client is named Alembra');
    expect(find.textContaining('AI-powered agent'), findsOneWidget);
    expect(find.textContaining('Desktop app'), findsOneWidget);
    expect(find.byKey(const Key('web-origin')), findsNothing);
    expect(find.byKey(const Key('setup-privacy')), findsOneWidget);
    expect(find.byKey(const Key('setup-terms')), findsOneWidget);
    for (final part in ['setup-3a', 'setup-3b', 'setup-4a', 'setup-4b', 'setup-4c', 'setup-4d', 'setup-client']) {
      expect(find.byKey(Key(part)), findsOneWidget);
    }

    for (final label in [
      'Open Google Cloud',
      'Open the Google Drive API',
      'Open the Cloud Firestore API',
      'Open Firestore',
      'Open Google Auth Platform',
      'Open Audience',
      'Open Data Access',
      'Open Branding',
      'Open Clients',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(opened, [
      SetupLinks.createProject,
      SetupLinks.driveApi,
      SetupLinks.firestoreApi,
      SetupLinks.firestore,
      SetupLinks.authPlatform,
      SetupLinks.audience,
      SetupLinks.dataAccess,
      SetupLinks.branding,
      SetupLinks.createClient,
    ]);
  });

  testWidgets('a pasted Desktop client is checked, kept, and leads to the sign-in screen', (tester) async {
    final store = MemoryOAuthClientStore();
    await pumpApp(tester, fastServices(auth: await tester.runAsync(() => setupAuth(store: store)) as ConfigurableAuth));
    appState(tester).simulatePlatform(web: false);
    await tester.pumpAndSettle();
    await choosePath(tester);

    await tester.ensureVisible(find.byKey(const Key('setup-save')));
    await tester.tap(find.byKey(const Key('setup-save')));
    await tester.pumpAndSettle();
    expect(find.text('Paste the client ID.'), findsOneWidget);
    expect(find.text('Paste the client secret.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('setup-client-id')), 'not-a-client');
    await tester.tap(find.byKey(const Key('setup-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('A client ID looks like'), findsOneWidget);
    expect(store.clients, const GoogleOAuthConfig());

    await tester.enterText(find.byKey(const Key('setup-client-id')), '  $desktopId ');
    await tester.enterText(find.byKey(const Key('setup-client-secret')), 'GOCSPX-secret');
    await tester.tap(find.byKey(const Key('setup-save')));
    await tester.pumpAndSettle();

    expect(store.clients, const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 'GOCSPX-secret'));
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(InitialSetupScreen), findsNothing);
  });

  testWidgets('on the web it asks for a Web client and shows the origin to allow', (tester) async {
    final store = MemoryOAuthClientStore();
    await pumpApp(tester, fastServices(auth: await tester.runAsync(() => setupAuth(store: store)) as ConfigurableAuth));
    appState(tester).simulatePlatform(web: true);
    await tester.pumpAndSettle();
    await choosePath(tester);
    expect(find.byKey(const Key('web-origin')), findsOneWidget);
    expect(find.byKey(const Key('setup-client-secret')), findsNothing);
    expect(find.textContaining('Authorized JavaScript origins'), findsOneWidget);
    expect(find.textContaining('Web application'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('setup-client-id')), webId);
    await tester.ensureVisible(find.byKey(const Key('setup-save')));
    await tester.tap(find.byKey(const Key('setup-save')));
    await tester.pumpAndSettle();
    expect(store.clients.webClientId, webId);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  group('the project ID', () {
    Future<MemoryFirestoreProjectStore> open(WidgetTester tester, {bool another = false}) async {
      final projects = MemoryFirestoreProjectStore();
      await pumpApp(
        tester,
        fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth, firestoreProject: projects),
      );
      appState(tester).simulatePlatform(web: true);
      await tester.pumpAndSettle();
      await choosePath(tester, another: another, project: null);
      return projects;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('setup-save')));
      await tester.tap(find.byKey(const Key('setup-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('the first time, a Turn on Firestore step comes before sign-in is set up', (tester) async {
      await open(tester);
      expect(find.text('Turn on Firestore'), findsOneWidget);
      expect(find.textContaining('Standard Edition'), findsWidgets);
      expect(find.textContaining('Restrictive'), findsWidgets);
      expect(find.textContaining('nam5'), findsOneWidget);
      expect(find.text('Paste the project ID and the client here'), findsOneWidget);
    });

    testWidgets('is required, checked, and kept for Firestore', (tester) async {
      final projects = await open(tester);
      await tester.enterText(find.byKey(const Key('setup-client-id')), webId);
      await save(tester);
      expect(find.text('Paste the project ID.'), findsOneWidget);
      expect(find.byType(InitialSetupScreen), findsOneWidget);

      await tester.enterText(find.byKey(const Key('setup-project')), 'My Project');
      await save(tester);
      expect(find.textContaining('A project ID has 6 to 30 lowercase letters'), findsOneWidget);
      expect(projects.projectId, isEmpty);

      await tester.enterText(find.byKey(const Key('setup-project')), ' $projectId ');
      await save(tester);
      expect(projects.projectId, projectId);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('a pasted JSON file fills it in', (tester) async {
      final projects = await open(tester);
      await tester.enterText(
        find.byKey(const Key('setup-client-id')),
        '{"web":{"client_id":"$webId","project_id":"alembra-12345"}}',
      );
      await save(tester);
      expect(projects.projectId, 'alembra-12345');
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('adding a device asks for it again, pointing at the other device', (tester) async {
      final projects = await open(tester, another: true);
      expect(find.byKey(const Key('setup-project')), findsOneWidget);
      expect(find.textContaining('same project as on your other device'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('setup-project')), projectId);
      await tester.enterText(find.byKey(const Key('setup-client-id')), webId);
      await save(tester);
      expect(projects.projectId, projectId);
    });
  });

  group('another device', () {
    testWidgets('Initial Setup first asks whether Alembra was set up before', (tester) async {
      await pumpApp(tester, fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth));
      appState(tester).simulatePlatform(web: true);
      await tester.pumpAndSettle();
      expect(find.text('Have you set up Alembra before?'), findsOneWidget);
      expect(find.textContaining('Add this browser to the Google Cloud project'), findsOneWidget);
      for (final key in ['setup-3a', 'setup-client', 'setup-project', 'setup-client-id']) {
        expect(find.byKey(Key(key)), findsNothing, reason: 'no steps until the user answers');
      }
      expect(find.byKey(const Key('start-ux-review')), findsOneWidget);
    });

    testWidgets('on the web, a project set up on another device needs only a Web client', (tester) async {
      final store = MemoryOAuthClientStore();
      await pumpApp(
        tester,
        fastServices(auth: await tester.runAsync(() => setupAuth(store: store)) as ConfigurableAuth),
      );
      appState(tester).simulatePlatform(web: true);
      await tester.pumpAndSettle();
      await choosePath(tester, another: true);

      expect(find.textContaining('Adding this browser'), findsOneWidget);
      expect(find.text('Add this browser'), findsOneWidget);
      expect(find.text('Initial Setup'), findsNothing);
      for (final key in ['setup-3a', 'setup-3b', 'setup-4a', 'setup-4b', 'setup-4c', 'setup-4d']) {
        expect(find.byKey(Key(key)), findsNothing, reason: 'the project is already set up');
      }
      expect(find.text('Open Google Cloud'), findsNothing);
      expect(find.byKey(const Key('setup-client')), findsOneWidget);
      expect(find.byKey(const Key('web-origin')), findsOneWidget);
      expect(find.textContaining('project you set up on your other device'), findsOneWidget);
      expect(find.textContaining('for step 2'), findsOneWidget, reason: 'the steps are numbered 1 and 2');
      expect(find.byKey(const Key('setup-client-secret')), findsNothing);

      await tester.enterText(find.byKey(const Key('setup-client-id')), webId);
      await tester.ensureVisible(find.byKey(const Key('setup-save')));
      await tester.tap(find.byKey(const Key('setup-save')));
      await tester.pumpAndSettle();
      expect(store.clients.webClientId, webId);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('on the desktop it needs a Desktop client, and points back to step 1', (tester) async {
      final checker = FakeChecker(ClientCheck.unknownClient);
      await pumpApp(
        tester,
        fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth, clientChecker: checker),
      );
      appState(tester).simulatePlatform(web: false);
      await tester.pumpAndSettle();
      await choosePath(tester, another: true);
      expect(find.textContaining('Adding this computer'), findsOneWidget);
      expect(find.textContaining('Desktop app'), findsOneWidget);
      expect(find.byKey(const Key('setup-client-secret')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('setup-client-id')), desktopId);
      await tester.enterText(find.byKey(const Key('setup-client-secret')), 'GOCSPX-secret');
      await tester.ensureVisible(find.byKey(const Key('setup-save')));
      await tester.tap(find.byKey(const Key('setup-save')));
      await tester.pumpAndSettle();
      expect(find.textContaining('the client you created in step 1'), findsOneWidget);
    });

    testWidgets('Change goes back to the question', (tester) async {
      await pumpApp(tester, fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth));
      appState(tester).simulatePlatform(web: true);
      await tester.pumpAndSettle();
      await choosePath(tester, another: true, project: null);
      await tester.tap(find.byKey(const Key('setup-change-path')));
      await tester.pumpAndSettle();
      expect(find.text('Have you set up Alembra before?'), findsOneWidget);
      await choosePath(tester, project: null);
      expect(find.textContaining('Setting up Alembra for the first time'), findsOneWidget);
      expect(find.byKey(const Key('setup-3a')), findsOneWidget);
    });
  });

  testWidgets('Non-functional UX Review opens the workbench with a banner, and leads back', (tester) async {
    await pumpApp(tester, fastServices(auth: await tester.runAsync(setupAuth) as ConfigurableAuth));
    await tester.ensureVisible(find.byKey(const Key('start-ux-review')));
    await tester.tap(find.byKey(const Key('start-ux-review')));
    await tester.pumpAndSettle();

    expect(find.byType(Workbench), findsOneWidget);
    expect(find.text(PreviewBanner.uxReviewMessage), findsOneWidget);
    await showAccount(tester);
    expect(find.textContaining('non-functional UX review'), findsOneWidget);

    await tester.tap(find.byKey(const Key('account-initial-setup')));
    await tester.pumpAndSettle();
    expect(find.byType(InitialSetupScreen), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('start-ux-review')));
    await tester.tap(find.byKey(const Key('start-ux-review')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('banner-initial-setup')));
    await tester.pumpAndSettle();
    expect(find.byType(InitialSetupScreen), findsOneWidget);
  });

  testWidgets('the public preview never shows Initial Setup', (tester) async {
    await pumpApp(tester, fastServices(auth: const UnavailableAuth(), publicPreview: true));
    expect(find.byType(Workbench), findsOneWidget);
    expect(find.byType(InitialSetupScreen), findsNothing);
    expect(find.text(PreviewBanner.previewMessage), findsOneWidget);
  });

  group("Google's check", () {
    Future<(MemoryOAuthClientStore, FakeChecker)> open(WidgetTester tester, ClientCheck result) async {
      final store = MemoryOAuthClientStore();
      final checker = FakeChecker(result);
      final auth = await tester.runAsync(() => setupAuth(store: store)) as ConfigurableAuth;
      await pumpApp(tester, fastServices(auth: auth, clientChecker: checker));
      appState(tester).simulatePlatform(web: false);
      await tester.pumpAndSettle();
      await choosePath(tester);
      await tester.ensureVisible(find.byKey(const Key('setup-save')));
      return (store, checker);
    }

    Future<void> paste(WidgetTester tester, String id, [String secret = 'GOCSPX-secret']) async {
      await tester.enterText(find.byKey(const Key('setup-client-id')), id);
      await tester.enterText(find.byKey(const Key('setup-client-secret')), secret);
      await tester.tap(find.byKey(const Key('setup-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('a client Google does not know is not kept, unless saved anyway', (tester) async {
      final (store, checker) = await open(tester, ClientCheck.unknownClient);
      await paste(tester, desktopId);
      expect(checker.checked, [(desktopId, 'GOCSPX-secret')]);
      expect(find.textContaining('Google does not recognize this client ID'), findsOneWidget);
      expect(store.clients, const GoogleOAuthConfig());
      expect(find.byType(InitialSetupScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('setup-save-anyway')));
      await tester.pumpAndSettle();
      expect(checker.checked, hasLength(1), reason: 'Save anyway does not ask again');
      expect(store.clients.desktopClientId, desktopId);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('a wrong secret is pointed at the secret', (tester) async {
      final (store, _) = await open(tester, ClientCheck.wrongSecret);
      await paste(tester, desktopId);
      expect(find.textContaining('does not accept this secret'), findsOneWidget);
      expect(store.clients, const GoogleOAuthConfig());

      await tester.enterText(find.byKey(const Key('setup-client-secret')), 'GOCSPX-other');
      await tester.pump();
      expect(find.byKey(const Key('setup-save-anyway')), findsNothing, reason: 'an edit asks Google again');
    });

    testWidgets('offline, the client is kept unchecked', (tester) async {
      final (store, _) = await open(tester, ClientCheck.unreachable);
      await paste(tester, desktopId);
      expect(store.clients.desktopClientId, desktopId);
      expect(find.byType(SignInScreen), findsOneWidget);
    });

    testWidgets('mistakes of form never reach Google', (tester) async {
      final (_, checker) = await open(tester, ClientCheck.ok);
      await paste(tester, 'GOCSPX-secret', desktopId);
      expect(find.text('This is the client secret. Paste the client ID here.'), findsOneWidget);
      expect(find.text('This is the client ID. Paste the client secret here.'), findsOneWidget);
      expect(checker.checked, isEmpty);
    });

    testWidgets('the whole downloaded JSON file fills both fields', (tester) async {
      final (store, checker) = await open(tester, ClientCheck.ok);
      await paste(
        tester,
        '{"installed":{"client_id":"$desktopId","project_id":"alembra","client_secret":"GOCSPX-fromfile"}}',
        '',
      );
      expect(checker.checked, [(desktopId, 'GOCSPX-fromfile')]);
      expect(
        store.clients,
        const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 'GOCSPX-fromfile'),
      );
    });

    test("the file's project ID is read, when it is one", () {
      expect(projectIdFromClientJson('{"installed":{"client_id":"$desktopId","project_id":"alembra"}}'), 'alembra');
      expect(projectIdFromClientJson('{"web":{"client_id":"$webId","project_id":"alembra-12345"}}'), 'alembra-12345');
      expect(projectIdFromClientJson('{"web":{"client_id":"$webId","project_id":"Not A Project"}}'), isNull);
      expect(projectIdFromClientJson(desktopId), isNull);
      expect(projectIdFromClientJson('{not json'), isNull);
    });

    testWidgets("a Web client's file on the desktop says which client to create", (tester) async {
      final (store, checker) = await open(tester, ClientCheck.ok);
      await paste(tester, '{"web":{"client_id":"$webId"}}');
      expect(find.textContaining('This file is for a Web application client'), findsOneWidget);
      expect(checker.checked, isEmpty);
      expect(store.clients, const GoogleOAuthConfig());
    });
  });

  group('the clients', () {
    test('a client kept from Initial Setup signs in on the next launch', () async {
      final store = MemoryOAuthClientStore(
        const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 's'),
      );
      final auth = await setupAuth(store: store);
      expect(auth.available, isTrue);
      expect(auth.config.desktopClientId, desktopId);
    });

    test("the build's clients win over pasted ones", () async {
      const build = GoogleOAuthConfig(desktopClientId: 'built.apps.googleusercontent.com', desktopClientSecret: 'b');
      final store = MemoryOAuthClientStore(
        const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 's'),
      );
      final auth = await setupAuth(build: build, store: store);
      expect(auth.config, build);
      await auth.save(const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 's2'));
      expect(auth.config, build);
    });

    test('clearing forgets the pasted client', () async {
      final store = MemoryOAuthClientStore();
      final auth = await setupAuth(store: store);
      await auth.save(const GoogleOAuthConfig(webClientId: webId));
      expect(auth.available, isTrue);
      await auth.clear();
      expect(auth.available, isFalse);
      expect(store.clients, const GoogleOAuthConfig());
    });

    test('ids are kept in shared preferences, a Desktop secret only in the credential store', () async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      final secrets = MemorySecretStore();
      final store = await PrefsOAuthClientStore.open(secrets: secrets);
      await store.write(const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 'GOCSPX-secret'));

      final saved = await SharedPreferencesAsyncPlatform.instance!.getPreferences(
        const GetPreferencesParameters(filter: PreferencesFilters()),
        const SharedPreferencesOptions(),
      );
      expect(saved, {PrefsOAuthClientStore.desktopKey: desktopId});
      expect(secrets.values, {PrefsOAuthClientStore.secretKey: 'GOCSPX-secret'});
      final reopened = await PrefsOAuthClientStore.open(secrets: secrets);
      expect(
        await reopened.read(),
        const GoogleOAuthConfig(desktopClientId: desktopId, desktopClientSecret: 'GOCSPX-secret'),
      );

      await store.write(const GoogleOAuthConfig());
      expect(secrets.values, isEmpty);
    });

    test('client ids are checked', () {
      expect(checkClientId(desktopId), isNull);
      expect(checkClientId(' $desktopId\n'), isNull);
      expect(checkClientId(''), 'Paste the client ID.');
      expect(checkClientId('abc.apps.googleusercontent.com'), isNotNull);
      expect(checkClientId('1234-abc.example.com'), isNotNull);
    });
  });

  test('AppState: setup is required only without a client, outside the preview and the UX review', () async {
    final auth = await setupAuth();
    final state = AppState(fastServices(auth: auth));
    expect(state.setupRequired, isTrue);
    state.startUxReview();
    expect(state.setupRequired, isFalse);
    state.showInitialSetup();
    await state.saveOAuthClients(const GoogleOAuthConfig(webClientId: webId));
    expect(state.setupRequired, isFalse);
    expect(state.signInRequired, isTrue);
  });
}

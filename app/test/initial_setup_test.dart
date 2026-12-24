// Initial Setup: a build without an OAuth client walks the user through
// making one and pasting it in, and opens the workbench without signing in
// only as the non-functional UX review.

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/auth/configurable_auth.dart';
import 'package:alembra/data/auth/prefs_account_store.dart';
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
    expect(find.byType(InitialSetupScreen), findsOneWidget);
    expect(find.byType(Workbench), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.text('Initial Setup'), findsOneWidget);
    expect(find.byKey(const Key('setup-client-secret')), findsOneWidget, reason: 'a Desktop client has a secret');
    expect(find.text(setupScopesLine), findsOneWidget, reason: 'one line for Manually add scopes');
    expect(setupScopesLine, contains(GoogleScopes.driveFile));
    expect(find.text('Alembra'), findsOneWidget, reason: 'the app name to paste');
    for (final part in ['setup-3a', 'setup-3b', 'setup-3c']) {
      expect(find.byKey(Key(part)), findsOneWidget);
    }

    for (final label in [
      'Open Google Cloud',
      'Open the Google Drive API',
      'Open Google Auth Platform',
      'Open Audience',
      'Open Data Access',
      'Open Clients',
    ]) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
    }
    expect(opened, [
      SetupLinks.createProject,
      SetupLinks.driveApi,
      SetupLinks.authPlatform,
      SetupLinks.audience,
      SetupLinks.dataAccess,
      SetupLinks.createClient,
    ]);
  });

  testWidgets('a pasted Desktop client is checked, kept, and leads to the sign-in screen', (tester) async {
    final store = MemoryOAuthClientStore();
    await pumpApp(tester, fastServices(auth: await tester.runAsync(() => setupAuth(store: store)) as ConfigurableAuth));
    appState(tester).simulatePlatform(web: false);
    await tester.pumpAndSettle();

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
    expect(find.byKey(const Key('web-origin')), findsOneWidget);
    expect(find.byKey(const Key('setup-client-secret')), findsNothing);
    expect(find.textContaining('Authorized JavaScript origins'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('setup-client-id')), webId);
    await tester.ensureVisible(find.byKey(const Key('setup-save')));
    await tester.tap(find.byKey(const Key('setup-save')));
    await tester.pumpAndSettle();
    expect(store.clients.webClientId, webId);
    expect(find.byType(SignInScreen), findsOneWidget);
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

// The Account view's Firestore section (D75): entering the project ID
// connects, and settings then follow the user through their own Firestore.

import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/firestore/config_sync.dart';
import 'package:alembra/data/firestore/firestore_project.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drive.dart';
import 'fake_firestore.dart';
import 'sign_in_screen_test.dart' show FakeAuth, ada, appState, driveRootOn, pumpApp, settleDrive, showAccount;
import 'test_helpers.dart';

void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
      if (appState(tester).firestoreStatus.state != FirestoreState.connecting) break;
    }
    await tester.pumpAndSettle();
  }

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('firestore-status'))).data!;

  testWidgets('entering the project ID connects, and settings are kept in Firestore', (tester) async {
    final firestore = FakeFirestore();
    final auth = FakeAuth(remembered: ada);
    await pumpApp(
      tester,
      fastServices(
        auth: auth,
        driveRoot: driveRootOn(FakeDrive(), auth),
        configSync: (local, store) => ConfigSync(
          local: local,
          store: store,
          resetLocal: () => local.replaceAll(sampleFirestoreDocuments()),
          pollInterval: const Duration(days: 1),
        ),
        firestoreProject: MemoryFirestoreProjectStore(),
        firestoreHttp: Dio()..httpClientAdapter = firestore,
      ),
    );
    await settleDrive(tester);
    await showAccount(tester);
    expect(status(tester), contains('Enter the Google Cloud project'));
    bool saveEnabled() =>
        tester.widget<FilledButton>(find.byKey(const Key('save-firestore-project'))).onPressed != null;
    expect(saveEnabled(), isFalse, reason: 'nothing typed yet');

    await tester.enterText(find.byKey(const Key('firestore-project')), 'Not A Project');
    await tester.pump();
    expect(saveEnabled(), isTrue);
    await tester.tap(find.byKey(const Key('save-firestore-project')));
    await tester.pumpAndSettle();
    expect(find.textContaining('A project ID has 6 to 30'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('firestore-project')), 'alembra');
    await tester.tap(find.byKey(const Key('save-firestore-project')));
    await settle(tester);
    expect(appState(tester).firestoreStatus.state, FirestoreState.ready);
    expect(status(tester), contains('follow you to every device'));
    expect(firestore.docs.keys, contains('users/${ada.id}/settings/app'));
    expect(find.byKey(const Key('open-firestore')), findsOneWidget);
    expect(saveEnabled(), isFalse, reason: 'the box matches the saved project ID');
    await tester.enterText(find.byKey(const Key('firestore-project')), ' alembra ');
    await tester.pump();
    expect(saveEnabled(), isFalse, reason: 'spaces at either end are no change');
    await tester.enterText(find.byKey(const Key('firestore-project')), 'alembra-2');
    await tester.pump();
    expect(saveEnabled(), isTrue);
    appState(tester).services.configSync!.disconnect();
  });

  testWidgets('without the datastore scope, Allow access is offered', (tester) async {
    final firestore = FakeFirestore()
      ..error = (code: 403, message: 'insufficient scopes', reason: 'ACCESS_TOKEN_SCOPE_INSUFFICIENT');
    final auth = FakeAuth(remembered: ada);
    await pumpApp(
      tester,
      fastServices(
        auth: auth,
        driveRoot: driveRootOn(FakeDrive(), auth),
        configSync: (local, store) =>
            ConfigSync(local: local, store: store, resetLocal: () {}, pollInterval: const Duration(days: 1)),
        firestoreProject: MemoryFirestoreProjectStore('alembra'),
        firestoreHttp: Dio()..httpClientAdapter = firestore,
      ),
    );
    await settleDrive(tester);
    await settle(tester);
    await showAccount(tester);
    expect(appState(tester).firestoreStatus.state, FirestoreState.accessNeeded);
    expect(find.byKey(const Key('allow-firestore')), findsOneWidget);
    appState(tester).services.configSync!.disconnect();
  });

  testWidgets('on the web after a reload, one Allow access connects Drive and Firestore', (tester) async {
    final firestore = FakeFirestore();
    final drive = FakeDrive();
    final auth = FakeAuth(remembered: ada)..token = null; // no token until a click
    await pumpApp(
      tester,
      fastServices(
        auth: auth,
        driveRoot: driveRootOn(drive, auth),
        configSync: (local, store) =>
            ConfigSync(local: local, store: store, resetLocal: () {}, pollInterval: const Duration(days: 1)),
        firestoreProject: MemoryFirestoreProjectStore('alembra'),
        firestoreHttp: Dio()..httpClientAdapter = firestore,
      ),
    );
    await settleDrive(tester);
    await settle(tester);
    await showAccount(tester);
    final state = appState(tester);
    expect(state.driveStatus, DriveStatus.accessNeeded);
    expect(state.firestoreStatus.state, FirestoreState.accessNeeded);
    expect(state.googleAccessNeeded, isTrue);
    expect(find.byKey(const Key('allow-drive')), findsOneWidget);
    expect(find.byKey(const Key('allow-firestore')), findsOneWidget);

    // One click, on either button, allows both.
    await tester.tap(find.byKey(const Key('allow-drive')));
    await tester.pump();
    auth.finish(ada);
    await settleDrive(tester);
    await settle(tester);
    expect(state.driveStatus, DriveStatus.ready);
    expect(state.firestoreStatus.state, FirestoreState.ready);
    expect(state.googleAccessNeeded, isFalse);
    expect(find.byKey(const Key('allow-drive')), findsNothing);
    expect(find.byKey(const Key('allow-firestore')), findsNothing);
    state.services.configSync!.disconnect();
  });

  testWidgets('a different account chosen while allowing access signs out', (tester) async {
    final auth = FakeAuth(remembered: ada)..token = null;
    await pumpApp(
      tester,
      fastServices(
        auth: auth,
        driveRoot: driveRootOn(FakeDrive(), auth),
        configSync: (local, store) =>
            ConfigSync(local: local, store: store, resetLocal: () {}, pollInterval: const Duration(days: 1)),
        firestoreProject: MemoryFirestoreProjectStore('alembra'),
        firestoreHttp: Dio()..httpClientAdapter = FakeFirestore(),
      ),
    );
    await settleDrive(tester);
    await settle(tester);
    await showAccount(tester);
    await tester.tap(find.byKey(const Key('allow-firestore')));
    await tester.pump();
    auth.finish(const GoogleAccount(id: 'other', email: 'bob@example.com', name: 'Bob'));
    await tester.pumpAndSettle();
    expect(appState(tester).account, isNull);
    expect(appState(tester).signInError, contains('Allow access as ${ada.email}'));
  });

  testWidgets("another device's change keeps this device's connection health", (tester) async {
    final firestore = FakeFirestore();
    final auth = FakeAuth(remembered: ada);
    await pumpApp(
      tester,
      fastServices(
        auth: auth,
        driveRoot: driveRootOn(FakeDrive(), auth),
        configSync: (local, store) =>
            ConfigSync(local: local, store: store, resetLocal: () {}, pollInterval: const Duration(days: 1)),
        firestoreProject: MemoryFirestoreProjectStore('alembra'),
        firestoreHttp: Dio()..httpClientAdapter = firestore,
      ),
    );
    await settleDrive(tester);
    await settle(tester);
    final state = appState(tester);
    final before = {for (final m in state.roster) m.id: m.health};
    expect(before.values, everyElement(isNot(anyOf(HealthStatus.unknown, HealthStatus.checking))));

    // Another device changes a setting.
    firestore.docs['users/${ada.id}/settings/app']!['blindModeDefault'] = true;
    await tester.runAsync(() => state.services.configSync!.sync());
    await settle(tester);
    expect(state.config.blindModeDefault, isTrue);
    expect({for (final m in state.roster) m.id: m.health}, before);
    state.services.configSync!.disconnect();
  });

  group('the prompt after sign-in', () {
    Future<FakeFirestore> open(WidgetTester tester, {String project = 'alembra', FakeFirestore? firestore}) async {
      final fake = firestore ?? FakeFirestore();
      final auth = FakeAuth(remembered: ada);
      await pumpApp(
        tester,
        fastServices(
          auth: auth,
          driveRoot: driveRootOn(FakeDrive(), auth),
          configSync: (local, store) =>
              ConfigSync(local: local, store: store, resetLocal: () {}, pollInterval: const Duration(days: 1)),
          firestoreProject: MemoryFirestoreProjectStore(project),
          firestoreHttp: Dio()..httpClientAdapter = fake,
        ),
      );
      await settleDrive(tester);
      await settle(tester);
      return fake;
    }

    final prompt = find.byKey(const Key('firestore-prompt'));

    testWidgets('Firestore not set up in the project is told, and Open Account leads to the fix', (tester) async {
      await open(
        tester,
        firestore: FakeFirestore()
          ..error = (code: 403, message: 'Cloud Firestore API has not been used', reason: 'SERVICE_DISABLED'),
      );
      expect(appState(tester).firestoreStatus.state, FirestoreState.notSetUp);
      expect(prompt, findsOneWidget);
      expect(find.text(FirestorePrompt.message(FirestoreState.notSetUp)), findsOneWidget);

      await tester.tap(find.byKey(const Key('firestore-prompt-open')));
      await tester.pumpAndSettle();
      expect(appState(tester).view, AppView.account);
      expect(find.byKey(const Key('firestore')), findsOneWidget);
      expect(prompt, findsNothing, reason: 'the Account view says it already');
      appState(tester).services.configSync!.disconnect();
    });

    testWidgets('no project ID yet is told too', (tester) async {
      await open(tester, project: '');
      expect(prompt, findsOneWidget);
      expect(find.text(FirestorePrompt.message(FirestoreState.notConfigured)), findsOneWidget);
    });

    testWidgets('dismissed, it stays hidden until a different problem arises', (tester) async {
      final firestore = await open(
        tester,
        firestore: FakeFirestore()
          ..error = (code: 403, message: 'insufficient scopes', reason: 'ACCESS_TOKEN_SCOPE_INSUFFICIENT'),
      );
      expect(find.text(FirestorePrompt.message(FirestoreState.accessNeeded)), findsOneWidget);
      await tester.tap(find.byKey(const Key('firestore-prompt-dismiss')));
      await tester.pumpAndSettle();
      expect(prompt, findsNothing);

      firestore.error = (code: 403, message: 'Cloud Firestore API has not been used', reason: 'SERVICE_DISABLED');
      await tester.runAsync(() => appState(tester).services.configSync!.sync());
      await tester.pumpAndSettle();
      expect(find.text(FirestorePrompt.message(FirestoreState.notSetUp)), findsOneWidget);
      appState(tester).services.configSync!.disconnect();
    });

    testWidgets('connected, offline or under Offline Lock, there is nothing to tell', (tester) async {
      final firestore = await open(tester);
      expect(appState(tester).firestoreStatus.state, FirestoreState.ready);
      expect(prompt, findsNothing);

      firestore.offline = true;
      await tester.runAsync(() => appState(tester).services.configSync!.sync());
      await tester.pumpAndSettle();
      expect(appState(tester).firestoreStatus.state, FirestoreState.offline);
      expect(prompt, findsNothing);
      appState(tester).services.configSync!.disconnect();
    });
  });
}

// The Account view's Firestore section (D75): entering the project ID
// connects, and settings then follow the user through their own Firestore.

import 'package:alembra/data/firestore/config_sync.dart';
import 'package:alembra/data/firestore/firestore_project.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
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

    await tester.enterText(find.byKey(const Key('firestore-project')), 'Not A Project');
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
}

// On the web after a reload, the remembered account's data stays hidden
// until Google confirms the user from a click (docs/GoogleDrive.md, Web; D78).

import 'package:alembra/app.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drive.dart';
import 'sign_in_screen_test.dart' show FakeAuth, ada, appState, driveRootOn, settleDrive;
import 'test_helpers.dart';

Future<FakeAuth> open(WidgetTester tester, {required bool web, String? token}) async {
  final auth = FakeAuth(remembered: ada)..token = token;
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AlembraApp(
      services: fastServices(auth: auth, driveRoot: driveRootOn(FakeDrive(), auth)),
      simulateWeb: web,
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  final screen = find.byKey(const Key('continue-screen'));

  testWidgets('on the web after a reload, nothing is shown until Continue', (tester) async {
    final auth = await open(tester, web: true);
    final state = appState(tester);
    expect(screen, findsOneWidget);
    expect(find.text('Continue as ${ada.name}'), findsOneWidget);
    expect(find.text(ada.email), findsOneWidget);
    // None of the account's consultations is on screen.
    for (final c in state.conversations) {
      expect(find.text(c.displayTitle), findsNothing);
    }
    expect(state.driveStatus, DriveStatus.notConnected, reason: 'nothing syncs before Continue');

    await tester.tap(find.byKey(const Key('continue-as')));
    await tester.pumpAndSettle();
    await settleDrive(tester);
    expect(auth.interactiveCalls, 1);
    expect(screen, findsNothing);
    expect(state.continueRequired, isFalse);
    expect(state.driveStatus, DriveStatus.ready, reason: 'one click also connects Drive');
  });

  testWidgets('Not you? signs out to the sign-in screen', (tester) async {
    await open(tester, web: true);
    await tester.tap(find.byKey(const Key('continue-sign-out')));
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
    expect(find.byKey(const Key('sign-in-with-google')), findsOneWidget);
    expect(appState(tester).account, isNull);
  });

  testWidgets('on the web with a token still valid, the workbench opens', (tester) async {
    await open(tester, web: true, token: 'ya29.good');
    expect(screen, findsNothing);
  });

  testWidgets('desktop renews silently and never asks', (tester) async {
    await open(tester, web: false);
    expect(screen, findsNothing);
    expect(appState(tester).continueRequired, isFalse);
  });
}

// On the web after a reload, the remembered account's data stays hidden
// until Google confirms the user from a click (docs/GoogleDrive.md, Web; D78).

import 'package:alembra/app.dart';
import 'package:alembra/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets('Continue has the focus from the start, so Enter continues', (tester) async {
    final auth = await open(tester, web: true);
    final button = find.byKey(const Key('continue-as'));
    expect(Focus.of(tester.element(find.descendant(of: button, matching: find.byType(Text)).first)).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await settleDrive(tester);
    expect(auth.interactiveCalls, 1);
    expect(screen, findsNothing);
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

  testWidgets('on the web, an expired token asks to re-authorize, and one click renews it', (tester) async {
    final auth = await open(tester, web: true, token: 'ya29.good');
    final state = appState(tester);
    await settleDrive(tester);
    expect(state.driveStatus, DriveStatus.ready);
    expect(find.byKey(const Key('reauth-prompt')), findsNothing);

    // An hour later the token has run out.
    auth.token = null;
    await state.connectDrive();
    await tester.pumpAndSettle();
    expect(state.googleReauthNeeded, isTrue);
    expect(find.byKey(const Key('reauth-prompt')), findsOneWidget);
    expect(find.textContaining('Google requires web apps to re-authorize your sign-in token'), findsOneWidget);

    // The Account view says so too, and its button reads Re-authorize.
    state.setView(AppView.account);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reauth-prompt')), findsNothing, reason: 'the Account view says it itself');
    expect(find.textContaining('re-authorize your sign-in token about every hour'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const Key('allow-drive')), matching: find.text('Re-authorize')),
      findsOneWidget,
    );

    state.setView(AppView.consultation);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('reauth-prompt-go')));
    await tester.pumpAndSettle();
    await settleDrive(tester);
    expect(state.driveStatus, DriveStatus.ready);
    expect(find.byKey(const Key('reauth-prompt')), findsNothing);
  });

  testWidgets('desktop never shows the web re-authorization prompt', (tester) async {
    final auth = await open(tester, web: false, token: 'ya29.good');
    final state = appState(tester);
    await settleDrive(tester);
    auth.token = null;
    await state.connectDrive();
    await tester.pumpAndSettle();
    expect(state.driveStatus, DriveStatus.accessNeeded);
    expect(state.googleReauthNeeded, isFalse);
    expect(find.byKey(const Key('reauth-prompt')), findsNothing);
  });

  group('Ctrl+Q in a browser signs out, to sign in again later or with another account', () {
    Future<void> quit(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await tester.pumpAndSettle();
    }

    testWidgets('with nothing unsaved, straight to the sign-in screen', (tester) async {
      await open(tester, web: true, token: 'ya29.good');
      expect(find.byKey(const Key('sign-in-with-google')), findsNothing);
      await quit(tester);
      expect(appState(tester).account, isNull);
      expect(find.byKey(const Key('sign-in-with-google')), findsOneWidget);
    });

    testWidgets('unsaved changes are listed first: Keep working stays, Discard All & Sign Out signs out', (
      tester,
    ) async {
      await open(tester, web: true, token: 'ya29.good');
      await tester.enterText(find.byKey(const Key('composer')), 'What about Lisbon?');
      await tester.pump();
      await quit(tester);
      expect(find.byKey(const Key('unsaved-changes')), findsOneWidget);
      expect(find.text('Discard All & Sign Out'), findsOneWidget);
      await tester.tap(find.byKey(const Key('unsaved-keep-working')));
      await tester.pumpAndSettle();
      expect(appState(tester).account, isNotNull, reason: 'Keep working stays signed in');

      await quit(tester);
      await tester.tap(find.byKey(const Key('unsaved-discard-all')));
      await tester.pumpAndSettle();
      expect(appState(tester).account, isNull);
      expect(appState(tester).composerDraft, isEmpty);
      expect(find.byKey(const Key('sign-in-with-google')), findsOneWidget);
    });
  });
}

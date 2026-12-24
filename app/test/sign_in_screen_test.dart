// The sign-in screen, the Account view's Google account, and the public
// preview (Consultation C3, D49, G6), with a fake Google sign-in.

import 'dart:async';

import 'package:alembra/app.dart';
import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/sign_in_screen.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';

const ada = GoogleAccount(id: '1234567890', email: 'ada@example.com', name: 'Ada Lovelace');

/// Signs in when [finish] is called, or fails with what it is given.
class FakeAuth implements AuthService {
  FakeAuth({this.remembered, this.available = true});

  GoogleAccount? remembered;
  @override
  final bool available;
  Completer<GoogleAccount>? pending;
  var signOuts = 0;

  @override
  Future<GoogleAccount?> restore() async => remembered;

  @override
  Future<GoogleAccount> signIn() => (pending = Completer<GoogleAccount>()).future;

  void finish([Object result = ada]) {
    if (result is GoogleAccount) {
      remembered = result;
      pending!.complete(result);
    } else {
      pending!.completeError(result);
    }
  }

  @override
  void cancelSignIn() => finish(const SignInException('Signing in was cancelled.', cancelled: true));

  @override
  Future<String?> accessToken({bool interactive = false}) async => null;

  @override
  Future<void> signOut() async {
    signOuts++;
    remembered = null;
  }
}

Future<void> pumpApp(WidgetTester tester, Services services) async {
  tester.view.physicalSize = const Size(1600, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AlembraApp(services: services));
  await tester.pumpAndSettle();
}

AppState appState(WidgetTester tester) => AppScope.of(tester.element(find.byType(Scaffold).first));

Future<void> showAccount(WidgetTester tester) async {
  appState(tester).setView(AppView.account);
  await tester.pumpAndSettle();
}

/// Shows the desktop's version of the screen, on the VM and in Chrome.
void desktop(WidgetTester tester) => appState(tester).simulateWeb = false;

void main() {
  testWidgets('the app opens on the sign-in screen, and signing in opens the workbench', (tester) async {
    final auth = FakeAuth();
    await pumpApp(tester, fastServices(auth: auth));
    desktop(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(Workbench), findsNothing);
    expect(find.bySemanticsLabel('Sign in with Google'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sign-in-with-google')));
    await tester.pump();
    expect(find.text('Finish signing in in your web browser.'), findsOneWidget);
    expect(find.byKey(const Key('cancel-sign-in')), findsOneWidget);

    auth.finish();
    await tester.pumpAndSettle();
    expect(find.byType(Workbench), findsOneWidget);
    await showAccount(tester);
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);
  });

  testWidgets('a failed sign-in says why; a cancelled one does not', (tester) async {
    final auth = FakeAuth();
    await pumpApp(tester, fastServices(auth: auth));
    desktop(tester);
    await tester.tap(find.byKey(const Key('sign-in-with-google')));
    await tester.pump();
    auth.finish(const SignInException('Google cannot be reached. Check the network and try again.'));
    await tester.pumpAndSettle();
    expect(find.text('Google cannot be reached. Check the network and try again.'), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('sign-in-with-google')));
    await tester.pump();
    expect(find.byKey(const Key('sign-in-error')), findsNothing, reason: 'trying again clears the error');
    await tester.tap(find.byKey(const Key('cancel-sign-in')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in-error')), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Finish signing in in your web browser.'), findsNothing);
  });

  testWidgets('on the web, Google’s window is closed to cancel', (tester) async {
    final auth = FakeAuth();
    await pumpApp(tester, fastServices(auth: auth));
    appState(tester).simulateWeb = true;
    await tester.tap(find.byKey(const Key('sign-in-with-google')));
    await tester.pump();
    expect(find.text('Finish signing in in Google’s window.'), findsOneWidget);
    expect(find.byKey(const Key('cancel-sign-in')), findsNothing);
    auth.finish();
    await tester.pumpAndSettle();
    expect(find.byType(Workbench), findsOneWidget);
  });

  testWidgets('the sign-in screen links to the privacy policy and terms', (tester) async {
    final opened = <String>[];
    final previous = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => urlOpener = previous);
    await pumpApp(tester, fastServices(auth: FakeAuth()));
    await tester.tap(find.text('Privacy policy'));
    await tester.tap(find.text('Terms of service'));
    expect(opened, [privacyUrl, termsUrl]);
  });

  testWidgets('once signed in, the app opens straight into the workbench, with no network', (tester) async {
    // The fake never reaches Google: restoring needs only the device.
    await pumpApp(tester, fastServices(auth: FakeAuth(remembered: ada)));
    expect(find.byType(Workbench), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
  });

  testWidgets('signing out asks first, then shows the sign-in screen', (tester) async {
    final auth = FakeAuth(remembered: ada);
    await pumpApp(tester, fastServices(auth: auth));
    await showAccount(tester);

    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out of Google?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.signOuts, 0);

    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-sign-out')));
    await tester.pumpAndSettle();
    expect(auth.signOuts, 1);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('the public preview opens without sign-in, with a banner', (tester) async {
    final auth = FakeAuth(remembered: ada);
    await pumpApp(tester, fastServices(auth: auth, publicPreview: true));
    expect(find.byType(Workbench), findsOneWidget);
    expect(find.byKey(const Key('preview-banner')), findsOneWidget);
    expect(find.text('Preview with sample data. Nothing you do here is saved.'), findsOneWidget);
    await showAccount(tester);
    expect(find.text('ada@example.com'), findsNothing, reason: 'the preview never uses an account');
    expect(find.textContaining('This preview runs without an account'), findsOneWidget);
  });

  testWidgets('a build without Google sign-in opens without an account, and says so', (tester) async {
    await pumpApp(tester, fastServices());
    expect(find.byType(Workbench), findsOneWidget);
    expect(find.byKey(const Key('preview-banner')), findsNothing);
    await showAccount(tester);
    expect(find.textContaining('Google sign-in is not set up in this build'), findsOneWidget);
    expect(find.byKey(const Key('sign-out')), findsNothing);
  });
}

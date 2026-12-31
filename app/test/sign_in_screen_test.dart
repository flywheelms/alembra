// The sign-in screen, the Account view's Google account, and the public
// preview (Consultation C3, D49, G6), with a fake Google sign-in.

import 'dart:async';

import 'package:alembra/app.dart';
import 'package:alembra/data/auth/auth_service.dart';
import 'package:alembra/data/auth/google_oauth.dart';
import 'package:alembra/data/drive/drive_client.dart';
import 'package:alembra/data/drive/drive_root.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/sign_in_screen.dart';
import 'package:alembra/ui/workbench.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_drive.dart';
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
      token ??= 'ya29.good'; // Signing in gives a token for every scope.
      pending!.complete(result);
    } else {
      pending!.completeError(result);
    }
  }

  @override
  void cancelSignIn() {
    if (pending == null || pending!.isCompleted) return;
    finish(const SignInException('Signing in was cancelled.', cancelled: true));
  }

  /// The access token Drive gets; null until a click on the web.
  String? token = 'ya29.good';
  var interactiveCalls = 0;

  @override
  Future<String?> accessToken({bool interactive = false}) async {
    if (interactive) {
      interactiveCalls++;
      token ??= 'ya29.good';
    }
    return token;
  }

  @override
  void dropAccessToken() => token = null;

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

/// Lets Drive's calls finish. On the web dio's answers pass through both
/// real browser events and timers on the test's fake clock, so this lets
/// real time pass and moves the fake clock on, in turn.
Future<void> settleDrive(WidgetTester tester) async {
  bool busy() => const [DriveStatus.connecting, DriveStatus.notConnected].contains(appState(tester).driveStatus);
  for (var i = 0; i < 50 && busy(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 10));
  }
  await tester.pumpAndSettle();
}

DriveRoot driveRootOn(FakeDrive drive, AuthService auth) => DriveRoot(
  DriveClient(auth: auth, http: Dio()..httpClientAdapter = drive, sleep: (_) async {}),
  createdBy: const {'app': 'Alembra test', 'platform': 'test'},
);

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

  testWidgets('a fault in the sign-in plugin is shown, not lost', (tester) async {
    final auth = FakeAuth();
    await pumpApp(tester, fastServices(auth: auth));
    desktop(tester);
    await tester.tap(find.byKey(const Key('sign-in-with-google')));
    await tester.pump();
    auth.finish(UnimplementedError());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in-error')), findsOneWidget);
    expect(find.textContaining('Signing in failed unexpectedly (UnimplementedError)'), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);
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

  testWidgets('the Account view links the privacy policy, the terms and the Google Account', (tester) async {
    final opened = <String>[];
    final previous = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => urlOpener = previous);
    await pumpApp(tester, fastServices(auth: FakeAuth(remembered: ada)));
    await showAccount(tester);
    for (final key in ['account-privacy', 'account-terms', 'account-google-connections']) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key(key)));
    }
    expect(opened, [privacyUrl, termsUrl, googleConnectionsUrl]);
  });

  testWidgets('without an account there is no Google Account access to manage', (tester) async {
    await pumpApp(tester, fastServices(auth: FakeAuth(), publicPreview: true));
    await showAccount(tester);
    expect(find.byKey(const Key('account-privacy')), findsOneWidget);
    expect(find.byKey(const Key('account-google-connections')), findsNothing);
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

  testWidgets('the sign-in screen says why Google is needed, and offers to create an account', (tester) async {
    final opened = <String>[];
    final previous = urlOpener;
    urlOpener = (url) async {
      opened.add(url);
      return true;
    };
    addTearDown(() => urlOpener = previous);
    await pumpApp(tester, fastServices(auth: FakeAuth()));
    expect(find.text('Why sign in with Google?'), findsOneWidget);
    expect(
      find.textContaining("settings, consultations, refinements and training data in your Google account's Datastore"),
      findsOneWidget,
    );
    expect(find.textContaining('the Alembra document database in Firestore'), findsOneWidget);
    expect(find.textContaining('available on every device you sign in on'), findsOneWidget);
    expect(find.textContaining('Signing in gives'), findsNothing);

    await tester.tap(find.byKey(const Key('create-google-account')));
    expect(opened, [createGoogleAccountUrl]);
    expect(find.textContaining('come back and sign in'), findsOneWidget);
  });

  group('Google Drive', () {
    testWidgets('signing in connects to Drive and creates the Alembra folder', (tester) async {
      final drive = FakeDrive();
      final auth = FakeAuth();
      final opened = <String>[];
      final previous = urlOpener;
      urlOpener = (url) async {
        opened.add(url);
        return true;
      };
      addTearDown(() => urlOpener = previous);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      desktop(tester);
      await tester.tap(find.byKey(const Key('sign-in-with-google')));
      await tester.pump();
      auth.finish();
      await tester.pumpAndSettle();
      await settleDrive(tester);

      expect(drive.roots(), hasLength(1));
      expect(appState(tester).driveStatus, DriveStatus.ready);
      await showAccount(tester);
      expect(find.textContaining('Connected.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('open-drive-folder')));
      expect(opened.single, 'https://drive.google.com/drive/folders/${drive.roots().single.id}');
    });

    testWidgets('a remembered account finds its folder when the app opens', (tester) async {
      final drive = FakeDrive();
      final existing = drive.add(name: 'Alembra', appProperties: {'alembraRoot': '1'});
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      expect(appState(tester).driveFolder?.id, existing.id);
      expect(drive.roots(), hasLength(1));
    });

    testWidgets('Skip the Trash is off by default, and each setting says what it means', (tester) async {
      final drive = FakeDrive();
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      await showAccount(tester);
      final state = appState(tester);
      String explanation() => tester.widget<Text>(find.byKey(const Key('skip-trash-explanation'))).data!;
      expect(state.config.skipTrashOnDelete, isFalse);
      expect(explanation(), contains('can be recovered for 30 days'));

      await tester.tap(find.byKey(const Key('skip-trash-on-delete')));
      await tester.pumpAndSettle();
      expect(state.config.skipTrashOnDelete, isTrue);
      expect((await state.services.config.load()).skipTrashOnDelete, isTrue, reason: 'saved');
      expect(explanation(), contains('cannot be recovered from the Trash'));
    });

    testWidgets("Erase this device's copy is off by default, says what it means, and the sign-out dialog warns", (
      tester,
    ) async {
      final drive = FakeDrive();
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      await showAccount(tester);
      final state = appState(tester);
      String explanation() => tester.widget<Text>(find.byKey(const Key('wipe-on-sign-out-explanation'))).data!;
      expect(state.config.wipeLocalCopyOnSignOut, isFalse);
      expect(explanation(), contains('keeps its copy'));

      await tester.ensureVisible(find.byKey(const Key('wipe-on-sign-out')));
      await tester.tap(find.byKey(const Key('wipe-on-sign-out')));
      await tester.pumpAndSettle();
      expect(state.config.wipeLocalCopyOnSignOut, isTrue);
      expect((await state.services.config.load()).wipeLocalCopyOnSignOut, isTrue, reason: 'saved');
      expect(explanation(), contains("erases this device's copy"));

      // Back to the top of the Account view, where Sign out is.
      await tester.drag(find.byKey(const Key('data-protection')), const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sign-out')));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('sign-out-message'))).data,
        contains("This device's copy of your consultations, settings and Model Inventory will be erased"),
      );
    });

    testWidgets('on the web after a reload, Allow access asks Google from a click', (tester) async {
      final drive = FakeDrive();
      final auth = FakeAuth(remembered: ada)..token = null;
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      await showAccount(tester);
      expect(find.text('Google needs you to allow access again.'), findsOneWidget);
      expect(drive.roots(), isEmpty);

      await tester.tap(find.byKey(const Key('allow-drive')));
      await tester.pumpAndSettle();
      await settleDrive(tester);
      expect(auth.interactiveCalls, 1);
      expect(drive.roots(), hasLength(1));
      expect(find.byKey(const Key('open-drive-folder')), findsOneWidget);
    });

    testWidgets('offline, it says so and tries again on request', (tester) async {
      final drive = FakeDrive()..failures.add(null);
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      await showAccount(tester);
      expect(find.text('Google Drive cannot be reached. Check the network.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('retry-drive')));
      await tester.pumpAndSettle();
      await settleDrive(tester);
      expect(appState(tester).driveStatus, DriveStatus.ready);
    });

    testWidgets('under Offline Lock Drive waits, and connects when the lock is lifted', (tester) async {
      final drive = FakeDrive()..failures.add(null);
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      final state = appState(tester);
      state.toggleOfflineLock();
      await tester.pumpAndSettle();
      expect(state.driveStatus, DriveStatus.offlineLock);
      await state.connectDrive();
      expect(state.driveStatus, DriveStatus.offlineLock, reason: 'nothing is sent under the lock');
      final sent = drive.requests.length;

      state.toggleOfflineLock();
      await tester.pumpAndSettle();
      await settleDrive(tester);
      expect(drive.requests.length, greaterThan(sent));
      expect(state.driveStatus, DriveStatus.ready);
    });

    testWidgets('signing out forgets the folder', (tester) async {
      final drive = FakeDrive();
      final auth = FakeAuth(remembered: ada);
      await pumpApp(tester, fastServices(auth: auth, driveRoot: driveRootOn(drive, auth)));
      await settleDrive(tester);
      final state = appState(tester);
      expect(state.driveFolder, isNotNull);
      await state.signOut();
      expect(state.driveFolder, isNull);
      expect(state.driveStatus, DriveStatus.notConnected);
    });
  });

  group('a sign-in a Workspace administrator may have blocked', () {
    final hint = find.byKey(const Key('sign-in-blocked-hint'));

    testWidgets('a closed window or Cancel shows no error, but asks if Google said access is blocked', (tester) async {
      final auth = FakeAuth();
      await pumpApp(tester, fastServices(auth: auth));
      expect(hint, findsNothing);
      await tester.tap(find.byKey(const Key('sign-in-with-google')));
      await tester.pump();
      auth.finish(const SignInException('Signing in was cancelled.', cancelled: true, mayBeBlocked: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign-in-error')), findsNothing);
      expect(hint, findsOneWidget);

      // Trying again hides it until the next failure.
      await tester.tap(find.byKey(const Key('sign-in-with-google')));
      await tester.pump();
      expect(hint, findsNothing);
      auth.finish();
      await tester.pumpAndSettle();
      expect(appState(tester).signInMayBeBlocked, isFalse);
    });

    testWidgets('an administrator\'s block is said, with help on what to ask them', (tester) async {
      final auth = FakeAuth();
      await pumpApp(tester, fastServices(auth: auth));
      await tester.tap(find.byKey(const Key('sign-in-with-google')));
      await tester.pump();
      auth.finish(const SignInException(adminBlocked, mayBeBlocked: true));
      await tester.pumpAndSettle();
      expect(find.text(adminBlocked), findsOneWidget);
      expect(hint, findsOneWidget);

      await tester.tap(find.byKey(const Key('sign-in-blocked-help')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign-in-blocked-help-dialog')), findsOneWidget);
      expect(find.textContaining('Manage third-party app access'), findsOneWidget);
      expect(find.textContaining('another Google account'), findsWidgets);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign-in-blocked-help-dialog')), findsNothing);
    });

    testWidgets('a plain failure, such as no network, offers no administrator help', (tester) async {
      final auth = FakeAuth();
      await pumpApp(tester, fastServices(auth: auth));
      await tester.tap(find.byKey(const Key('sign-in-with-google')));
      await tester.pump();
      auth.finish(const SignInException('Google cannot be reached. Check the network and try again.'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sign-in-error')), findsOneWidget);
      expect(hint, findsNothing);
    });
  });
}

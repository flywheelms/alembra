import 'dart:io';

import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/about_dialog.dart';
import 'package:alembra/ui/links.dart' show privacyUrl, termsUrl;
import 'package:alembra/version.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show pumpApp;

void main() {
  late List<String> opened;
  late bool openerResult;
  String? clipboard;

  setUp(() {
    opened = [];
    openerResult = true;
    clipboard = null;
    urlOpener = (url) async {
      opened.add(url);
      return openerResult;
    };
  });

  Future<void> openAbout(WidgetTester tester) async {
    await pumpApp(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.byKey(const Key('about-logo')));
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
  }

  testWidgets('the Panel 1 logo opens About with what Alembra is, its tagline, version and features', (tester) async {
    await openAbout(tester);
    expect(find.byKey(const Key('about-dialog')), findsOneWidget);
    expect(find.text('The consumer-grade Knowledge Distillation & Refinement Environment'), findsOneWidget);
    expect(find.text('Models change. You retain and build on what you learn.'), findsOneWidget);
    expect(find.text('Version $alembraVersion · UX preview with sample data'), findsOneWidget);
    expect(find.text('Consult multiple models at once'), findsOneWidget);
    expect(find.text('Your accounts, your training data, zero lock-in'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('about-dialog')), findsNothing);
  });

  testWidgets("About's tabs sit side by side and Alt+1 and Alt+2 show them", (tester) async {
    await openAbout(tester);
    expect(find.byTooltip('About (Alt+1)'), findsOneWidget);
    expect(find.byTooltip('Getting started (Alt+2)'), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byKey(const Key('about-tabs')))).index, 1);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
    await tester.pumpAndSettle();
    expect(DefaultTabController.of(tester.element(find.byKey(const Key('about-tabs')))).index, 0);
  });

  testWidgets('About signs out, after asking, and closes itself', (tester) async {
    await openAbout(tester);
    final state = AppScope.of(tester.element(find.byKey(const Key('about-dialog'))));
    expect(state.account, isNotNull);
    await tapVisible(tester, const Key('about-sign-out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(state.account, isNotNull, reason: 'Cancel keeps the account');
    expect(find.byKey(const Key('about-dialog')), findsOneWidget);

    await tapVisible(tester, const Key('about-sign-out'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-sign-out')));
    await tester.pumpAndSettle();
    expect(state.account, isNull);
    expect(find.byKey(const Key('about-dialog')), findsNothing);
  });

  testWidgets('share buttons open email, SMS and LinkedIn links', (tester) async {
    await openAbout(tester);
    for (final key in ['share-email', 'share-sms', 'share-linkedin', 'star-on-github']) {
      await tapVisible(tester, Key(key));
      await tester.pumpAndSettle();
    }
    expect(opened, hasLength(4));
    final email = Uri.parse(opened[0]);
    expect(email.scheme, 'mailto');
    expect(email.queryParameters['body'], shareMessage('app-email'));
    expect(email.queryParameters['body'], endsWith('https://alembra.org/?ref=app-email'));
    expect(email.queryParameters['subject'], contains('Alembra'));
    expect(opened[1], startsWith('sms:?&body='));
    expect(Uri.decodeComponent(opened[1].substring('sms:?&body='.length)), shareMessage('app-sms'));
    expect(Uri.parse(opened[2]).host, 'www.linkedin.com');
    expect(Uri.parse(opened[2]).queryParameters['url'], 'https://alembra.org/?ref=app-linkedin');
    expect(opened[3], repoUrl);
    expect(find.byKey(const Key('about-notice')), findsNothing);
  });

  testWidgets('when no app opens the link, the message is copied instead', (tester) async {
    await openAbout(tester);
    openerResult = false;
    await tapVisible(tester, const Key('share-sms'));
    await tester.pumpAndSettle();
    expect(clipboard, shareMessage('app-sms'));
    expect(find.textContaining('the message was copied'), findsOneWidget);

    await tapVisible(tester, const Key('copy-link'));
    await tester.pumpAndSettle();
    expect(clipboard, 'https://alembra.org/?ref=app-copy');
    expect(find.text('Link copied.'), findsOneWidget);
  });

  testWidgets('Help: About Alembra is in the command palette', (tester) async {
    await pumpApp(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('palette-input')), 'about');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('about-dialog')), findsOneWidget);
  });

  testWidgets("About links Alembra's privacy policy and terms", (tester) async {
    await openAbout(tester);
    await tapVisible(tester, const Key('about-privacy'));
    await tapVisible(tester, const Key('about-terms'));
    expect(opened, [privacyUrl, termsUrl]);
  });

  testWidgets('the command palette opens the privacy policy and terms', (tester) async {
    await pumpApp(tester);
    for (final (query, label) in [('privacy', 'Help: Privacy policy'), ('terms', 'Help: Terms of service')]) {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('palette-input')), query);
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }
    expect(opened, [privacyUrl, termsUrl]);
  });

  test('the default version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version:\s*([^+\s]+)', multiLine: true).firstMatch(pubspec)!.group(1);
    expect(alembraVersion, version);
  });

  test('the share message fits in one SMS-friendly length and carries the link', () {
    for (final ref in ['app-email', 'app-sms']) {
      expect(shareMessage(ref), contains(shareUrl(ref)));
      expect(shareMessage(ref).length, lessThan(280));
    }
  });
}

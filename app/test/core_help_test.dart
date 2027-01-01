import 'package:alembra/app.dart';
import 'package:alembra/data/firestore_schema.dart';
import 'package:alembra/data/mock/mock_firestore.dart';
import 'package:alembra/domain/models.dart';
import 'package:alembra/keymap/keymap.dart';
import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/help/core_help.dart';
import 'package:alembra/ui/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_helpers.dart';
import 'workbench_test.dart' show appStateOf, openView, pumpApp;

/// The core workflow's help dialogs (Discoverability review, F.3): each ?
/// opens its dialog, which Close dismisses.
void main() {
  Future<void> openAndClose(WidgetTester tester, String key, String title) async {
    final button = find.byKey(Key(key));
    expect(button, findsOneWidget, reason: key);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.byKey(Key('$key-close')));
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
  }

  testWidgets('the Consultation header, the Distillation tab and the Refinement tab each have help', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await openAndClose(tester, 'consultation-help', 'How a consultation works');
    await tester.tap(find.byKey(const ValueKey('section-summary')));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'distillation-tab-help', 'How the Distillation works');
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'refinement-help', 'How the Refinement works');
  });

  testWidgets('the Model Library and the Distillation Configuration have help in their headers', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await openView(tester, 'Model Library');
    await openAndClose(tester, 'model-library-help', 'How the Model Library works');
    await openView(tester, 'Distillation Configuration');
    await openAndClose(tester, 'distillation-configuration-help', 'How the Distillation Configuration works');
  });

  testWidgets('Blind Mode, Offline Lock and provider API keys have help in Settings', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1000));
    await tester.tap(find.byTooltip('Settings\nCtrl+Shift+S'));
    await tester.pumpAndSettle();
    final settings = find.descendant(of: find.byType(Dialog), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byKey(const Key('blind-mode-help')), 200, scrollable: settings);
    // Clear of the dialog's Save row at the bottom.
    await tester.drag(settings, const Offset(0, -200));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'blind-mode-help', 'How Blind Mode works');
    await openAndClose(tester, 'offline-lock-help', 'How Offline Lock works');
    await tester.scrollUntilVisible(find.byKey(const Key('api-keys-help')), -200, scrollable: settings);
    await tester.drag(settings, const Offset(0, 200));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'api-keys-help', 'How provider API keys work');
  });

  Future<void> runCommand(WidgetTester tester, String command) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('palette-input')), command);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  testWidgets('every help dialog is a Help: command in the command palette', (tester) async {
    await pumpApp(tester);
    final keymap = Keymap();
    for (final h in helpEntries()) {
      await runCommand(tester, 'Help: ${h.label}');
      final title = tester.widget<HelpTopicsDialog>(find.byType(HelpTopicsDialog)).title;
      // The dialog run by the command, not another whose name contains it.
      final expected = h.dialog(keymap);
      final want = expected is HelpTopicsDialog ? expected.title : null;
      if (want != null) expect(title, want, reason: h.label);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpTopicsDialog), findsNothing);
    }
  });

  testWidgets('the Glossary defines the terms the app uses', (tester) async {
    await pumpApp(tester);
    await runCommand(tester, 'Help: Glossary');
    for (final term in ['Active Roster', 'Distilled Response', 'Model Library', 'Preference Pair', 'Refinement']) {
      expect(
        find.descendant(of: find.byType(HelpTopicsDialog), matching: find.text(term)),
        findsOneWidget,
        reason: term,
      );
    }
  });

  group('Getting started', () {
    Future<MockFirestore> firstSignIn(WidgetTester tester, {MockFirestore? db}) async {
      final firestore =
          db ??
          MockFirestore({...sampleFirestoreDocuments(), FirestorePaths.settings(mockUid): appConfigToDoc(AppConfig())});
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AlembraApp(services: fastServices(firestore: firestore)));
      await tester.pumpAndSettle();
      return firestore;
    }

    testWidgets("is offered each time Alembra opens, until Don't show this again", (tester) async {
      final db = await firstSignIn(tester);
      expect(find.byKey(const Key('getting-started-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('getting-started-close')));
      await tester.pumpAndSettle();
      expect(appStateOf(tester).config.gettingStartedDismissed, isFalse);

      // Close is not Don't show this again: the next time Alembra opens, it is offered again.
      await tester.pumpWidget(const SizedBox());
      await firstSignIn(tester, db: db);
      expect(find.byKey(const Key('getting-started-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('getting-started-dont-show')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('getting-started-dialog')), findsNothing);
      expect(appStateOf(tester).config.gettingStartedDismissed, isTrue);

      await tester.pumpWidget(const SizedBox());
      await firstSignIn(tester, db: db);
      expect(find.byKey(const Key('getting-started-dialog')), findsNothing);
    });

    testWidgets("opened from the palette, it has no Don't show this again", (tester) async {
      await pumpApp(tester);
      await runCommand(tester, 'Help: Getting started');
      expect(find.byKey(const Key('getting-started-dialog')), findsOneWidget);
      expect(find.byKey(const Key('getting-started-dont-show')), findsNothing);
    });

    testWidgets('is not offered to a user who has seen it', (tester) async {
      await pumpApp(tester);
      expect(find.byKey(const Key('getting-started-dialog')), findsNothing);
      await runCommand(tester, 'Help: Getting started');
      expect(find.byKey(const Key('getting-started-dialog')), findsOneWidget);
    });
  });

  testWidgets('the public preview offers Getting started on each visit', (tester) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var visit = 0; visit < 2; visit++) {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(AlembraApp(services: fastServices(publicPreview: true)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('getting-started-dialog')), findsOneWidget, reason: 'visit ${visit + 1}');
      // Nothing is saved in the preview, so there is no Don't show this again.
      expect(find.byKey(const Key('getting-started-dont-show')), findsNothing);
      await tester.tap(find.byKey(const Key('getting-started-close')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('every help dialog links to the Glossary, and Close returns to the help', (tester) async {
    await pumpApp(tester);
    await openAndClose(tester, 'consultation-help', 'How a consultation works');
    await tester.tap(find.byKey(const Key('consultation-help')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-glossary')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('glossary-dialog')), findsOneWidget);
    // The Glossary does not link to itself.
    expect(
      find.descendant(of: find.byKey(const Key('glossary-dialog')), matching: find.byKey(const Key('open-glossary'))),
      findsNothing,
    );
    await tester.tap(find.byKey(const Key('glossary-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('glossary-dialog')), findsNothing);
    expect(find.text('How a consultation works'), findsOneWidget);
  });

  testWidgets('the composer, model details, Dataset, Account and Memory have help where they are', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1400));
    await openAndClose(tester, 'composer-help', 'How the composer works');

    await openView(tester, 'Model Library');
    await tester.tap(find.text('Gemma 3 12B'));
    await tester.pumpAndSettle();
    await openAndClose(tester, 'governance-help', 'How BYOM Governance works');
    await openAndClose(tester, 'parameters-help', "How a model's settings work");

    await openView(tester, 'Dataset');
    await openAndClose(tester, 'dataset-help', 'How the Dataset works');

    await openView(tester, 'Account');
    // Google Drive and Firestore show only with Drive set up; the palette test opens their help.
    await openAndClose(tester, 'knowledge-clouds-help', 'How Knowledge Clouds work');

    appStateOf(tester).setView(AppView.memory);
    await tester.pumpAndSettle();
    await openAndClose(tester, 'memory-help', 'How Long-Term Memory works');
  });

  testWidgets('About Alembra has a Getting started tab', (tester) async {
    await pumpApp(tester);
    await runCommand(tester, 'Help: About Alembra');
    expect(find.byKey(const Key('about-dialog')), findsOneWidget);
    expect(find.byKey(const Key('about-category')), findsOneWidget);
    await tester.tap(find.byKey(const Key('about-tab-getting-started')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const Key('about-getting-started')), matching: find.text('1. Choose your models')),
      findsOneWidget,
    );
  });
}

import 'dart:convert';

import 'package:alembra/state/app_state.dart';
import 'package:alembra/ui/download_refinement.dart';
import 'package:alembra/ui/links.dart';
import 'package:alembra/ui/views/consultation_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workbench_test.dart' show pumpApp;

typedef _Saved = ({String name, Uint8List bytes, String mime, SaveFolder? folder});

void main() {
  final editor = find.byKey(const ValueKey('refinement-editor'));
  final downloadButton = find.byKey(const ValueKey('download-refinement'));
  final dialog = find.byKey(const Key('download-dialog'));
  final confirm = find.byKey(const Key('download-confirm'));

  Future<AppState> openRefinement(WidgetTester tester, {String? text}) async {
    await pumpApp(tester);
    await tester.tap(find.byKey(const ValueKey('section-refinement')));
    await tester.pumpAndSettle();
    if (text != null) {
      await tester.enterText(editor, text);
      await tester.pumpAndSettle();
    }
    return AppScope.of(tester.element(find.byType(ConsultationDetail)));
  }

  Future<void> ctrlS(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
  }

  /// Takes the place of the file system: returns what gets saved.
  List<_Saved> fakeFiles({bool pickable = true, SaveFolder? picks, bool fails = false}) {
    final saved = <_Saved>[];
    final old = (bytesFileSaver, saveFolderPickable, defaultSaveFolder, saveFolderPicker);
    bytesFileSaver = (name, bytes, {required mime, folder}) async {
      if (fails) return null;
      saved.add((name: name, bytes: bytes, mime: mime, folder: folder));
      return '${folder?.label ?? '/home/me/Downloads'}/$name';
    };
    saveFolderPickable = () => pickable;
    defaultSaveFolder = () async => const SaveFolder('/home/me/Downloads', '/home/me/Downloads');
    saveFolderPicker = ({from}) async => picks;
    addTearDown(() {
      bytesFileSaver = old.$1;
      saveFolderPickable = old.$2;
      defaultSaveFolder = old.$3;
      saveFolderPicker = old.$4;
    });
    return saved;
  }

  group('Ctrl+S on the Refinement tab', () {
    testWidgets('saves what is in the editor, while it has the focus', (tester) async {
      final state = await openRefinement(tester, text: 'My own, better answer.');
      await ctrlS(tester);
      final turn = state.selectedTurn!;
      expect(turn.refinement!.text, 'My own, better answer.');
      expect(find.textContaining('Saved: training material'), findsOneWidget);

      // Again, with nothing changed: no second version.
      await ctrlS(tester);
      expect(turn.refinementVersions, hasLength(1));
      expect(find.text('The Refinement is already saved.'), findsOneWidget);
    });

    testWidgets('says why when there is nothing to save, and does nothing on the other tabs', (tester) async {
      final state = await openRefinement(tester);
      await ctrlS(tester);
      expect(state.selectedTurn!.refinement, isNull);
      expect(find.widgetWithText(SnackBar, 'The Refinement is empty.'), findsOneWidget);

      await tester.enterText(editor, 'A draft.');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('section-models')));
      await tester.pumpAndSettle();
      await ctrlS(tester);
      expect(state.selectedTurn!.refinement, isNull, reason: 'the draft is not in view');
    });
  });

  testWidgets('Download sits to the left of Save Refinement, and waits for text', (tester) async {
    await openRefinement(tester);
    expect(tester.widget<OutlinedButton>(downloadButton).onPressed, isNull);
    await tester.enterText(editor, 'A draft.');
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(downloadButton).onPressed, isNotNull);
    expect(
      tester.getTopRight(downloadButton).dx,
      lessThan(tester.getTopLeft(find.byKey(const ValueKey('save-refinement'))).dx),
    );
  });

  testWidgets('downloads the draft as Markdown in the folder chosen, without saving it', (tester) async {
    const work = SaveFolder('/home/me/Work', '/home/me/Work');
    final saved = fakeFiles(picks: work);
    final state = await openRefinement(tester, text: '# Mine\n\nA *draft* — café.');
    await tester.tap(downloadButton);
    await tester.pumpAndSettle();
    final name = tester.widget<TextField>(find.byKey(const Key('download-name'))).controller!;
    expect(name.text, endsWith('Refinement'));
    expect(name.selection, TextSelection(baseOffset: 0, extentOffset: name.text.length));
    expect(find.text('/home/me/Downloads'), findsOneWidget);

    // Characters no file name can have are not taken; an extension typed is
    // not doubled.
    await tester.enterText(find.byKey(const Key('download-name')), 'My: notes/v2.md');
    await tester.tap(find.byKey(const Key('download-choose-folder')));
    await tester.pumpAndSettle();
    expect(find.text('/home/me/Work'), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(saved.single.name, 'My notesv2.md');
    expect(utf8.decode(saved.single.bytes), '# Mine\n\nA *draft* — café.\n');
    expect(saved.single.folder, same(work));
    expect(find.text('Saved /home/me/Work/My notesv2.md.'), findsOneWidget);
    expect(state.selectedTurn!.refinement, isNull, reason: 'downloading is not saving');

    // The folder is offered again, and can go back to Downloads.
    await tester.tap(downloadButton);
    await tester.pumpAndSettle();
    expect(find.text('/home/me/Work'), findsOneWidget);
    await tester.tap(find.byKey(const Key('download-folder-reset')));
    await tester.pumpAndSettle();
    expect(find.text('/home/me/Downloads'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
  });

  testWidgets('downloads a PDF, naming the characters it cannot show; Enter downloads', (tester) async {
    final saved = fakeFiles();
    await openRefinement(tester, text: '# Mine\n\nA draft 🚀.');
    await tester.tap(downloadButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('PDF'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pumpAndSettle();
    expect(find.textContaining('🚀'), findsWidgets);
    expect(find.byKey(const Key('download-missing')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('download-name')), 'Mine');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (var i = 0; i < 20 && saved.isEmpty; i++) {
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    }
    await tester.pumpAndSettle();
    expect(saved.single.name, 'Mine.pdf');
    expect(saved.single.mime, 'application/pdf');
    expect(ascii.decode(saved.single.bytes.take(5).toList()), '%PDF-');
    expect(dialog, findsNothing);
  });

  testWidgets('a file that cannot be saved keeps the dialog; a bad name cannot be used', (tester) async {
    fakeFiles(fails: true);
    await openRefinement(tester, text: 'A draft.');
    await tester.tap(downloadButton);
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(find.textContaining('could not save'), findsOneWidget);
    for (final bad in ['', '.md', 'con', '..']) {
      await tester.enterText(find.byKey(const Key('download-name')), bad);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull, reason: '"$bad"');
    }
  });

  testWidgets('a browser that cannot choose folders says so and offers no button', (tester) async {
    fakeFiles(pickable: false);
    defaultSaveFolder = () async => null;
    await openRefinement(tester, text: 'A draft.');
    await tester.tap(downloadButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('download-choose-folder')), findsNothing);
    expect(find.text('Your browser\'s download folder'), findsOneWidget);
    expect(find.textContaining('Chrome and Edge'), findsOneWidget);
  });

  test('the name offered comes from the consultation and the turn', () {
    expect(refinementFileName('Tax: what/if?', 2), 'Tax what if - Turn 2 Refinement');
    expect(refinementFileName('...', 1), 'Consultation - Turn 1 Refinement');
    expect(refinementFileName('x' * 300, 1).length, lessThan(90));
  });
}

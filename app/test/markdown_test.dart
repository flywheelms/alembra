// Markdown in Alembra (D103): what models are asked for, how answers are
// shown, and the Refinement editor's formatting.

import 'package:alembra/domain/models.dart';
import 'package:alembra/ui/widgets/markdown_editing.dart';
import 'package:alembra/ui/widgets/markdown_view.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

String apply(String text, MarkdownEdit e) => text.replaceRange(e.start, e.end, e.text);

TextSelection sel(int a, [int? b]) => TextSelection(baseOffset: a, extentOffset: b ?? a);

void main() {
  test('Roster models and the Distillation Model are always asked for Markdown', () {
    expect(rosterSystemPrompt(''), markdownInstruction);
    expect(rosterSystemPrompt('Be brief. '), 'Be brief.\n\n$markdownInstruction');
    final message = DistillationContent().systemMessage();
    expect(message, contains(DistillationContent.formatRule));
    // Even a configuration whose sections never mention it.
    final edited = DistillationContent()..texts.updateAll((_, _) => 'Answer.');
    expect(edited.systemMessage(), contains(DistillationContent.formatRule));
  });

  test('only web and email links are opened', () {
    expect(isOpenableLink('https://example.com/a'), isTrue);
    expect(isOpenableLink('http://example.com'), isTrue);
    expect(isOpenableLink('mailto:a@example.com'), isTrue);
    for (final bad in [
      'javascript:alert(1)',
      'file:///etc/passwd',
      'data:text/html,x',
      '/relative',
      'https://',
      null,
    ]) {
      expect(isOpenableLink(bad), isFalse, reason: '$bad');
    }
  });

  group('the Refinement editor\'s formatting', () {
    test('bold wraps the selection, unwraps it, or inserts a placeholder to type over', () {
      const text = 'make this bold';
      final e = wrapSelection(text, sel(10, 14), '**', 'bold text');
      expect(apply(text, e), 'make this **bold**');
      expect(e.selection, sel(12, 16));
      final back = wrapSelection(apply(text, e), e.selection, '**', 'bold text');
      expect(apply(apply(text, e), back), text);
      final empty = wrapSelection('a ', sel(2), '**', 'bold text');
      expect(apply('a ', empty), 'a **bold text**');
      expect(empty.selection, sel(4, 13));
    });

    test('headings, lists and quotes prefix every selected line, and toggle off', () {
      const text = 'one\ntwo\nthree';
      final bullets = prefixLines(text, sel(1, 6), '- ');
      expect(apply(text, bullets), '- one\n- two\nthree');
      expect(apply(apply(text, bullets), prefixLines(apply(text, bullets), sel(0, 11), '- ')), text);
      final numbered = prefixLines(text, sel(0, text.length), '1. ', numbered: true);
      expect(apply(text, numbered), '1. one\n2. two\n3. three');
      final h = prefixLines('### Title', sel(4), '## ', existing: RegExp(r'^#{1,6} '));
      expect(apply('### Title', h), '## Title', reason: 'replaces another heading level');
    });

    test('a code block fences the selected lines, or opens an empty one', () {
      expect(apply('x = 1', fenceCode('x = 1', sel(0, 5))), '```\nx = 1\n```');
      final empty = fenceCode('', sel(0));
      expect(apply('', empty), '```\n\n```');
      expect(empty.selection, sel(4));
    });

    test('links: the address is checked and completed, and inserted as Markdown', () {
      expect(normalizeLink('example.com/page'), 'https://example.com/page');
      expect(normalizeLink('https://example.com'), 'https://example.com');
      expect(normalizeLink('mailto:a@example.com'), 'mailto:a@example.com');
      expect(normalizeLink('javascript:alert(1)'), isNull);
      expect(normalizeLink('not a link'), isNull);
      expect(normalizeLink('localhost'), isNull);
      final e = insertLink('See here.', sel(4, 8), 'here', 'https://example.com/a)b');
      expect(apply('See here.', e), 'See [here](https://example.com/a%29b).');
      expect(
        apply('', insertLink('', sel(0), '', 'https://example.com')),
        '[https://example.com](https://example.com)',
      );
    });
  });

  testWidgets('a selection in an answer runs across paragraphs, lists and headings, and copies', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: MarkdownView('# Madrid\n\nFirst paragraph.\n\n- One item\n- Two item\n\nLast paragraph.')),
      ),
    );
    final from = tester.getTopLeft(find.textContaining('Madrid', findRichText: true)) + const Offset(1, 4);
    final to = tester.getBottomRight(find.textContaining('Last paragraph.', findRichText: true)) - const Offset(1, 4);
    final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await drag.moveTo(to);
    await tester.pump();
    await drag.up();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(
      copied,
      allOf(contains('Madrid'), contains('First paragraph.'), contains('Two item'), contains('Last paragraph')),
    );
  });
}

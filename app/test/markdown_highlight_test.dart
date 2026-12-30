// The Refinement editor's Write mode styles its Markdown as it is typed
// (D107), without changing the text.

import 'package:alembra/ui/widgets/markdown_highlight.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final styles = MarkdownEditorStyles(
    base: const TextStyle(fontSize: 14),
    mark: const TextStyle(color: Color(0xFF888888)),
    headings: [for (var i = 0; i < 6; i++) TextStyle(fontSize: 20.0 - i, fontWeight: FontWeight.w700)],
    bold: const TextStyle(fontWeight: FontWeight.w700),
    italic: const TextStyle(fontStyle: FontStyle.italic),
    code: const TextStyle(fontFamily: 'monospace'),
    listMarker: const TextStyle(color: Color(0xFF0000FF)),
    quote: const TextStyle(fontStyle: FontStyle.italic),
    link: const TextStyle(decoration: TextDecoration.underline),
  );

  String joined(List<InlineSpan> spans) => spans.map((s) => s.toPlainText(includeSemanticsLabels: false)).join();

  /// The style of the span holding [piece], merged down from its parents.
  TextStyle? styleOf(List<InlineSpan> spans, String piece) {
    TextStyle? found;
    void walk(InlineSpan span, TextStyle? inherited) {
      if (span is! TextSpan) return;
      final style = inherited?.merge(span.style) ?? span.style;
      if (span.text == piece) found = style;
      for (final c in span.children ?? const <InlineSpan>[]) {
        walk(c, style);
      }
    }

    for (final s in spans) {
      walk(s, null);
    }
    return found;
  }

  const sample = '''# This should be a Heading 1

some paragraph with **bold**, *italic*, `code` and a [link](https://example.com)

## This should be a Heading 2

* this should be a bullet list
* more bullet list

1. this should be a numbered list
2. more numbered list

> a quote

```
fenced **not bold**
```
---''';

  test('the styled text is exactly the text typed, so the cursor and undo are unchanged', () {
    expect(joined(markdownSpans(sample, styles)), sample);
    for (final text in ['', '#', '**', '* ', '`x', '[a](b', '**a *b* c**', 'a\n\n\nb', '```\nopen fence']) {
      expect(joined(markdownSpans(text, styles)), text, reason: text);
    }
  });

  test('headings are larger and bold, their marks dimmed', () {
    final spans = markdownSpans(sample, styles);
    expect(styleOf(spans, 'This should be a Heading 1')!.fontSize, 20);
    expect(styleOf(spans, 'This should be a Heading 2')!.fontSize, 19);
    expect(styleOf(spans, '# ')!.color, const Color(0xFF888888));
  });

  test('bold, italic, code and links are styled; list and quote markers are colored', () {
    final spans = markdownSpans(sample, styles);
    expect(styleOf(spans, 'bold')!.fontWeight, FontWeight.w700);
    expect(styleOf(spans, 'italic')!.fontStyle, FontStyle.italic);
    expect(styleOf(spans, 'code')!.fontFamily, 'monospace');
    expect(styleOf(spans, 'link')!.decoration, TextDecoration.underline);
    expect(styleOf(spans, '*')!.color, const Color(0xFF0000FF), reason: 'the bullet');
    expect(styleOf(spans, '1.')!.color, const Color(0xFF0000FF));
    expect(styleOf(spans, '> ')!.color, const Color(0xFF0000FF));
  });

  test('inside a fence nothing is styled but the code', () {
    final spans = markdownSpans(sample, styles);
    final fenced = styleOf(spans, 'fenced **not bold**')!;
    expect(fenced.fontFamily, 'monospace');
    expect(fenced.fontWeight, isNull);
  });
}

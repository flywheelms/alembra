import 'dart:convert';
import 'dart:io';

import 'package:alembra/ui/markdown_pdf.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';

final _sample =
    '''
# Refinement ✅ sample

A paragraph with **bold**, *italic*, ***both***, ~~struck~~, `inline code` and a
[link](https://example.com/a), on two lines. An arrow → and ≤, — “quotes”, and ❌.

## Lists

- First item, long enough to wrap onto a second line so that the hanging indent can be checked against its bullet by eye
  - Nested with `code`
    1. Deeper
    2. Deeper still
- [x] Done
- [ ] Not done

9. Nine
10. Ten

    A second paragraph in ten.

> A quote with **bold**.
>
> > A nested quote.
>
> - a list in it

```python
def f(x):
    if x:   # comment
        return "│ box"

```

| Model | Cost | Notes |
|:------|-----:|:-----:|
| One | 1.25 | A rather longer note about this model, which wraps in its column |
| Two with **bold** | 10 | ok |

---

![A chart](https://example.com/c.png) and [not a link](javascript:alert(1)).

<div>raw html</div>

${[for (var i = 0; i < 60; i++) '### Section $i\n\nText of section $i.'].join('\n\n')}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<List<int>> make(String s) async => markdownPdf(s, fonts: await PdfFonts.load(), title: 'Sample');

  /// The number of pages, from the PDF's page objects.
  int pages(List<int> pdf) => RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length;

  test('every kind of Markdown becomes a PDF over as many pages as it needs', () async {
    final pdf = await make(_sample);
    expect(ascii.decode(pdf.take(5).toList()), '%PDF-');
    expect(pages(pdf), greaterThan(2));
    // For looking at by hand: ALEMBRA_PDF_OUT=/some/folder flutter test ….
    final out = Platform.environment['ALEMBRA_PDF_OUT'];
    if (out != null) {
      File('$out/sample.pdf').writeAsBytesSync(pdf);
      final words = [for (var i = 0; i < 2500; i++) 'word$i'].join(' ');
      File('$out/long.pdf').writeAsBytesSync(await make('Before\n\n- $words\n- after\n\n$words\n\nEnd'));
    }
  });

  test('only web and email links are live in the PDF', () async {
    final pdf = latin1.decode(await make('[a](https://example.com/a) [b](javascript:alert) [c](file:///etc)'));
    expect(pdf, contains('https://example.com/a'));
    expect(pdf, isNot(contains('javascript:')));
    expect(pdf, isNot(contains('file:///')));
  });

  test('text longer than a page carries on, in a paragraph, a list, a quote and code', () async {
    final long = [for (var i = 0; i < 2500; i++) 'word$i'].join(' ');
    final code = [for (var i = 0; i < 200; i++) 'line $i'].join('\n');
    for (final s in [long, '- $long', '> $long', '```\n$long\n```', '```\n$code\n```']) {
      expect(pages(await make(s)), greaterThan(2), reason: s.substring(0, 12));
    }
  });

  test('empty list items, tables with no rows and blank text do not fail', () async {
    for (final s in ['- \n- a', '| a | b |\n|---|---|', '   ', '1. ```\n   code\n   ```', '- # heading']) {
      expect(pages(await make(s)), lessThanOrEqualTo(1), reason: s);
    }
  });

  test('a character the fonts claim but cannot draw counts as missing', () async {
    final data = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
    final dejaVu = TtfParser(await rootBundle.load('assets/fonts/DejaVuSans.ttf')).charToGlyphIndexMap;
    final empty = [
      for (final e in TtfParser(data).charToGlyphIndexMap.entries)
        if (e.value == 0 && (dejaVu[e.key] ?? 0) != 0) e.key,
    ];
    expect(empty, isEmpty, reason: 'Roboto would be used for these, and DejaVu Sans never reached');
    expect(dejaVu[0x25A1], isNot(0), reason: 'the box shown for a missing character');
  });

  test('characters no bundled font has are named, each once', () async {
    final fonts = await PdfFonts.load();
    expect(fonts.unsupported('Plain → ≤ ✅ ❌ ⚠️ é ñ Ω Ж\n\ttab'), isEmpty);
    expect(fonts.unsupported('漢字漢 🚀'), {'漢', '字', '🚀'});
    expect(await make('漢字 🚀 `漢`'), isNotEmpty);
  });

  test('Letter in North America, A4 elsewhere', () {
    expect(pageFormatFor('US'), PdfPageFormat.letter);
    expect(pageFormatFor('DE'), PdfPageFormat.a4);
    expect(pageFormatFor(null), PdfPageFormat.a4);
  });
}

/// Markdown as a PDF document: what the Refinement tab's Download saves. The
/// same Markdown as the preview ([MarkdownView]), set in black on white pages.
library;

import 'dart:math' show max;

import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'widgets/markdown_view.dart' show isOpenableLink;

/// The fonts PDFs are set in, bundled with Alembra (assets/fonts) and read
/// when the first PDF is asked for: Roboto, Roboto Mono for code, and DejaVu
/// Sans for the symbols those two lack, such as arrows and box drawing.
class PdfFonts {
  PdfFonts._(this._data);

  static Future<PdfFonts>? _loaded;

  static Future<PdfFonts> load() => _loaded ??= _load().onError((Object e, StackTrace s) {
    _loaded = null;
    Error.throwWithStackTrace(e, s);
  });

  static Future<PdfFonts> _load() async => PdfFonts._({
    for (final f in [
      'Roboto-Regular',
      'Roboto-Bold',
      'Roboto-Italic',
      'Roboto-BoldItalic',
      'RobotoMono-Regular',
      'DejaVuSans',
    ])
      f: await rootBundle.load('assets/fonts/$f.ttf'),
  });

  final Map<String, ByteData> _data;

  pw.Font font(String name) => pw.Font.ttf(_data[name]!);

  late final Set<int> _covered = {
    for (final f in ['Roboto-Regular', 'DejaVuSans']) ...{
      // Glyph 0 is the font's own "no such character" box.
      for (final MapEntry(:key, :value) in TtfParser(_data[f]!).charToGlyphIndexMap.entries)
        if (value != 0) key,
    },
  };

  /// The characters of [text] no bundled font has, such as most emoji and
  /// Chinese, each once. A PDF shows [_missing] in their place.
  Set<String> unsupported(String text) => {
    for (final r in _drawable(text).runes)
      if (!_isCovered(r)) String.fromCharCode(r),
  };

  bool _isCovered(int rune) => rune < 0x20 || _covered.contains(rune);

  /// [text] with every character a bundled font can draw.
  String _clean(String text) {
    final s = _drawable(text);
    if (s.runes.every(_isCovered)) return s;
    return String.fromCharCodes([for (final r in s.runes) _isCovered(r) ? r : _missing]);
  }
}

/// □, for a character the PDF cannot show.
const _missing = 0x25A1;

/// [text] without the invisible characters that only change how an emoji
/// looks, and with the plain tick and cross for the emoji ones the fonts lack.
String _drawable(String text) => text
    .replaceAll(RegExp('[\u200B-\u200D\u2060\uFE0E\uFE0F\uFEFF\u00AD]'), '')
    .replaceAll('\u2705', '\u2714')
    .replaceAll('\u274C', '\u2718')
    .replaceAll('\r\n', '\n')
    .replaceAll('\t', '    ');

/// The paper of the user's country: Letter in North America and the few
/// other countries that use it, A4 everywhere else.
PdfPageFormat pageFormatFor(String? countryCode) =>
    const {'US', 'CA', 'MX', 'PH', 'CL', 'CO', 'VE', 'PR'}.contains(countryCode?.toUpperCase())
    ? PdfPageFormat.letter
    : PdfPageFormat.a4;

/// [markdown] as a PDF's bytes. Throws when a part of it cannot be laid out,
/// such as a table row taller than a page.
Future<Uint8List> markdownPdf(
  String markdown, {
  required PdfFonts fonts,
  required String title,
  PdfPageFormat format = PdfPageFormat.a4,
}) {
  final doc = pw.Document(title: title, creator: 'Alembra', producer: 'Alembra');
  final blocks = _PdfBlocks(fonts).build(markdown);
  doc.addPage(
    pw.MultiPage(
      maxPages: 10000,
      pageFormat: format,
      margin: const pw.EdgeInsets.fromLTRB(60, 56, 60, 44),
      theme: pw.ThemeData.withFont(
        base: fonts.font('Roboto-Regular'),
        bold: fonts.font('Roboto-Bold'),
        italic: fonts.font('Roboto-Italic'),
        boldItalic: fonts.font('Roboto-BoldItalic'),
        fontFallback: [fonts.font('DejaVuSans')],
      ),
      footer: (c) => pw.Container(
        alignment: pw.Alignment.centerRight,
        padding: const pw.EdgeInsets.only(top: 12),
        child: pw.Text(
          '${c.pageNumber} of ${c.pagesCount}',
          style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
        ),
      ),
      build: (_) => blocks,
    ),
  );
  return doc.save();
}

/// Where a block sits: how far in, and inside how many quotes.
typedef _Place = ({double indent, int quotes});

class _PdfBlocks {
  _PdfBlocks(this._fonts) : _mono = _fonts.font('RobotoMono-Regular');

  final PdfFonts _fonts;
  final pw.Font _mono;
  final _out = <pw.Widget>[];

  static const _size = 10.5;
  static const _body = pw.TextStyle(fontSize: _size, lineSpacing: 3.2);
  static const _gap = 8.0;

  /// A paragraph longer than this may not fit on one page, so it is set to
  /// continue on the next, which [pw.Container] cannot.
  static const _long = 1800;

  List<pw.Widget> build(String markdown) {
    final nodes = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
    ).parse(markdown.replaceAll('\r\n', '\n'));
    _blocks(nodes, (indent: 0, quotes: 0));
    return _out;
  }

  static const _blockTags = {
    'p', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'blockquote', 'pre', 'table', 'hr', //
  };

  /// Adds [nodes], with [marker] beside the first of them. Text directly in a
  /// list item, which has no paragraph of its own, is gathered into one.
  void _blocks(List<md.Node> nodes, _Place at, {String? marker, double gap = _gap}) {
    final inline = <md.Node>[];
    var mark = marker;
    String? take() {
      final m = mark;
      mark = null;
      return m;
    }

    void flush() {
      if (inline.any((n) => n is! md.Text || n.text.trim().isNotEmpty)) {
        _text(_spans([...inline], _body), at, marker: take(), gap: gap);
      }
      inline.clear();
    }

    for (final n in nodes) {
      if (n is! md.Element || !_blockTags.contains(n.tag)) {
        inline.add(n);
        continue;
      }
      flush();
      final children = n.children ?? const <md.Node>[];
      if (n.tag != 'p' && mark != null) _text([const pw.TextSpan(text: '')], at, marker: take(), gap: 2);
      switch (n.tag) {
        case 'p':
          _text(_spans(children, _body), at, marker: take(), gap: gap);
        case 'ul' || 'ol':
          _list(n, at);
        case 'blockquote':
          _blocks(children, (indent: at.indent + 14, quotes: at.quotes + 1));
        case 'pre':
          _code(n.textContent, at);
        case 'table':
          _table(n, at);
        case 'hr':
          _out.add(pw.Divider(height: 18, thickness: 0.7, color: PdfColors.grey400));
        default:
          _heading(n, at);
      }
    }
    flush();
    // An empty list item still shows its bullet or number.
    if (mark != null) {
      _text(
        [const pw.TextSpan(text: '')],
        at,
        marker: take(),
        gap: gap,
      );
    }
  }

  void _heading(md.Element n, _Place at) {
    final level = int.parse(n.tag.substring(1));
    final size = const [20.0, 16.0, 13.5, 12.0, 11.0, 10.5][level - 1];
    // Never the last line of a page, away from what it heads.
    _out.add(pw.NewPage(freeSpace: size * 2 + 40));
    if (_out.length > 1) _out.add(pw.SizedBox(height: level <= 2 ? 8 : 4));
    _text(
      _spans(n.children ?? const [], _body.copyWith(fontSize: size, lineSpacing: 2, fontWeight: pw.FontWeight.bold)),
      at,
      gap: level <= 2 ? 7 : 5,
    );
  }

  void _list(md.Element list, _Place at) {
    var number = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    final ordered = list.tag == 'ol';
    final items = (list.children ?? const <md.Node>[]).whereType<md.Element>().toList();
    final last = '${number + items.length - 1}.';
    final inside = (indent: at.indent + (ordered ? max(18.0, 6.0 * last.length + 7) : 16.0), quotes: at.quotes);
    for (final item in items) {
      final children = [...?item.children];
      var marker = ordered ? '${number++}.' : '\u2022';
      final box = _takeCheckbox(children);
      if (box != null) marker = box ? '\u2611' : '\u2610';
      _blocks(children, inside, marker: marker, gap: 4);
    }
    _out.add(pw.SizedBox(height: 4));
  }

  /// Takes a task list item's checkbox out of [children], and says whether it
  /// is ticked; null when there is none.
  bool? _takeCheckbox(List<md.Node> children) {
    for (final (i, n) in children.indexed) {
      if (n is! md.Element) return null;
      if (n.tag == 'input') {
        children.removeAt(i);
        return n.attributes.containsKey('checked');
      }
      if (n.tag == 'p' && n.children != null) return _takeCheckbox(n.children!);
      return null;
    }
    return null;
  }

  /// One paragraph, with the list marker that hangs beside it and the bars of
  /// the quotes it is in.
  void _text(List<pw.InlineSpan> spans, _Place at, {String? marker, double gap = _gap}) {
    final span = pw.TextSpan(style: _body, children: spans);
    final plain = span.toPlainText();
    final text = pw.RichText(text: span, overflow: pw.TextOverflow.span, textDirection: _directionOf(plain));
    final hang = at.indent == 0 || marker == null ? null : pw.Text(marker, style: _body);
    if (at.indent == 0) {
      _out.add(text);
    } else if (plain.length > _long) {
      pw.RichText column(String s) => pw.RichText(
        text: pw.TextSpan(text: s, style: _body),
        overflow: pw.TextOverflow.span,
      );
      const width = 18.0;
      _out.add(
        pw.Partitions(
          children: [
            if (at.indent > width) pw.Partition(width: at.indent - width, child: column(' ')),
            pw.Partition(width: width, child: column(marker ?? ' ')),
            pw.Partition(child: text),
          ],
        ),
      );
    } else {
      _out.add(_barred(text, at, hang: hang, below: gap));
      return;
    }
    _out.add(pw.SizedBox(height: gap));
  }

  /// [child] at its place: indented, with its quotes' bars, and [hang] in the
  /// margin to its left. [below] is inside the bars, so they join up.
  pw.Widget _barred(pw.Widget child, _Place at, {pw.Widget? hang, double below = 0}) {
    final row = pw.Padding(
      padding: pw.EdgeInsets.only(left: at.indent - at.quotes * 14, bottom: below),
      child: hang == null
          ? child
          : pw.Stack(
              overflow: pw.Overflow.visible,
              children: [
                child,
                pw.Positioned(left: -14.0 - (hang is pw.Text ? _extra(hang) : 0), top: 0, child: hang),
              ],
            ),
    );
    var out = row as pw.Widget;
    for (var i = 0; i < at.quotes; i++) {
      out = pw.Container(
        margin: const pw.EdgeInsets.only(left: 2),
        padding: const pw.EdgeInsets.only(left: 10),
        decoration: const pw.BoxDecoration(
          border: pw.Border(left: pw.BorderSide(color: PdfColors.grey400, width: 2)),
        ),
        child: out,
      );
    }
    return out;
  }

  /// How much further left a long number, such as "100.", starts.
  double _extra(pw.Text marker) {
    final n = marker.text.toPlainText().length;
    return n <= 2 ? 0 : (n - 2) * 6.0;
  }

  /// A code block: a shaded line for each of its lines, so a long one runs on
  /// to the next page.
  void _code(String code, _Place at) {
    const style = pw.TextStyle(fontSize: 9, lineSpacing: 1.5);
    final lines = _fonts._clean(code.replaceFirst(RegExp(r'\n$'), '')).split('\n');
    final pieces = [
      for (final line in lines)
        for (var i = 0; i == 0 || i < line.length; i += _long) _slice(line, i, i + _long),
    ];
    for (final (i, line) in pieces.indexed) {
      _out.add(
        _barred(
          pw.Container(
            width: double.infinity,
            color: PdfColors.grey200,
            padding: pw.EdgeInsets.fromLTRB(8, i == 0 ? 6 : 1, 8, i == pieces.length - 1 ? 6 : 1),
            child: pw.Text(
              // Spaces that do not break keep the code's columns.
              line.isEmpty ? '\u00A0' : line.replaceAllMapped(RegExp('^ +| {2,}'), (m) => '\u00A0' * m[0]!.length),
              style: _monoOf(style),
            ),
          ),
          at,
        ),
      );
    }
    _out.add(pw.SizedBox(height: _gap));
  }

  static String _slice(String s, int from, int to) => s.substring(from, to < s.length ? to : s.length);

  void _table(md.Element table, _Place at) {
    final rows = [
      for (final part in (table.children ?? const <md.Node>[]).whereType<md.Element>())
        for (final row in (part.children ?? const <md.Node>[]).whereType<md.Element>())
          (head: part.tag == 'thead', cells: (row.children ?? const <md.Node>[]).whereType<md.Element>().toList()),
    ];
    final columns = rows.fold(0, (n, r) => max(n, r.cells.length));
    if (columns == 0) return;
    // Each column's share of the width follows its longest cell, within
    // limits, so a column of short values stays narrow.
    final widths = {
      for (var c = 0; c < columns; c++)
        c: pw.FlexColumnWidth(
          rows
              .fold(0, (n, r) => c < r.cells.length ? max(n, r.cells[c].textContent.length) : n)
              .clamp(7, 45)
              .toDouble(),
        ),
    };
    final grid = pw.Table(
      columnWidths: widths,
      border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.6),
      children: [
        for (final r in rows)
          pw.TableRow(
            repeat: r.head,
            decoration: r.head ? const pw.BoxDecoration(color: PdfColors.grey200) : null,
            children: [
              for (var c = 0; c < columns; c++)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: c >= r.cells.length
                      ? pw.SizedBox()
                      : pw.RichText(
                          textAlign: switch (r.cells[c].attributes['align']) {
                            'center' => pw.TextAlign.center,
                            'right' => pw.TextAlign.right,
                            _ => pw.TextAlign.left,
                          },
                          textDirection: _directionOf(r.cells[c].textContent),
                          text: pw.TextSpan(
                            children: _spans(
                              r.cells[c].children ?? const [],
                              _body.copyWith(
                                fontSize: 9.5,
                                lineSpacing: 2,
                                fontWeight: r.head ? pw.FontWeight.bold : null,
                              ),
                            ),
                          ),
                        ),
                ),
            ],
          ),
      ],
    );
    _out
      ..add(at.indent == 0 ? grid : _barred(grid, at))
      ..add(pw.SizedBox(height: _gap + 2));
  }

  List<pw.InlineSpan> _spans(List<md.Node> nodes, pw.TextStyle style, {String? href}) => [
    for (final n in nodes) ..._span(n, style, href),
  ];

  Iterable<pw.InlineSpan> _span(md.Node n, pw.TextStyle style, String? href) {
    pw.TextSpan text(String s, [pw.TextStyle? as]) => pw.TextSpan(
      text: _fonts._clean(s),
      style: as ?? style,
      annotation: href == null ? null : pw.AnnotationUrl(href),
    );
    if (n is! md.Element) return [text(n.textContent)];
    final children = n.children ?? const <md.Node>[];
    pw.TextStyle linked() => style.copyWith(color: PdfColors.blue800, decoration: pw.TextDecoration.underline);
    switch (n.tag) {
      case 'strong':
        return _spans(children, style.copyWith(fontWeight: pw.FontWeight.bold), href: href);
      case 'em':
        return _spans(children, style.copyWith(fontStyle: pw.FontStyle.italic), href: href);
      case 'del':
        return _spans(children, style.copyWith(decoration: pw.TextDecoration.lineThrough), href: href);
      case 'code':
        return [
          text(
            n.textContent,
            _monoOf(style).copyWith(
              fontSize: (style.fontSize ?? _size) * 0.92,
              background: const pw.BoxDecoration(color: PdfColors.grey200),
            ),
          ),
        ];
      case 'br':
        return [text('\n')];
      case 'a':
        final to = n.attributes['href'];
        return isOpenableLink(to) ? _spans(children, linked(), href: to) : _spans(children, style, href: href);
      case 'img':
        // As in the preview: an image is not fetched, but links to itself.
        final alt = n.attributes['alt']?.trim() ?? '';
        final src = n.attributes['src'];
        final label = _fonts._clean(alt.isEmpty ? 'Image' : alt);
        return [
          isOpenableLink(src)
              ? pw.TextSpan(text: label, style: linked(), annotation: pw.AnnotationUrl(src!))
              : text(label),
        ];
      default:
        return _spans(children, style, href: href);
    }
  }

  pw.TextStyle _monoOf(pw.TextStyle s) =>
      s.copyWith(font: _mono, fontNormal: _mono, fontBold: _mono, fontItalic: _mono, fontBoldItalic: _mono);

  /// Right to left when the first letter is Hebrew or Arabic.
  static pw.TextDirection _directionOf(String text) {
    final first = RegExp(r'\p{L}', unicode: true).firstMatch(text)?[0]?.runes.first ?? 0;
    return (first >= 0x0590 && first <= 0x08FF) || (first >= 0xFB1D && first <= 0xFEFC)
        ? pw.TextDirection.rtl
        : pw.TextDirection.ltr;
  }
}

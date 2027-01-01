/// Copying and pasting Markdown: a selection in a rendered answer copies as
/// the Markdown it was rendered from, and text pasted into the Refinement
/// joins the list it is pasted into.
library;

final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

/// Parts of Markdown source that are not shown as text when rendered: link
/// and image destinations, HTML tags, entities, code fence lines and link
/// reference definitions.
final _hidden = [
  RegExp(r'\]\([^)\s]*(?:\s+"[^"]*")?\)'),
  RegExp(r'<(?!https?:|mailto:)[^>\n]+>'),
  RegExp(r'&(?:[a-zA-Z]+|#\d+);'),
  RegExp(r'^[ \t]*(?:```|~~~)[^\n]*$', multiLine: true),
  RegExp(r'^[ \t]*\[[^\]\n]+\]:[ \t]*\S+[^\n]*$', multiLine: true),
  // An ordered list's numbers, which are drawn apart from the item's text.
  RegExp(r'^[ \t>]*\d+[.)](?=[ \t])', multiLine: true),
];

/// List numbers in a selection's plain text, drawn apart from each item.
final _selectedNumbers = RegExp(r'^[ \t]*\d+[.)](?=\s|$)', multiLine: true);

/// Markup that may open a line before its text: quote, heading, table and
/// list markers, emphasis, code and link brackets.
final _linePrefix = RegExp(r'^[ \t>#|*+\-_`~\[]*(?:\d+[.)][ \t]+)?[ \t*_`~\[]*$');

const _closing = '*_~`])';
const _punctuation = '.,;:!?…"\'’”)';

/// The Markdown in [source] that renders as [selected], the plain text of a
/// selection in it: whole lines keep their markers (list, heading, quote) and
/// emphasis is kept around the words. When [selected] cannot be found in
/// [source], such as a selection inside a code block, it is returned as it
/// is.
String markdownOfSelection(String source, String selected) {
  final want = [for (final m in _word.allMatches(selected.replaceAll(_selectedNumbers, ''))) m[0]!];
  if (want.isEmpty) return selected;
  final hidden = List<bool>.filled(source.length + 1, false);
  final hiddenEnds = <int, int>{};
  for (final r in _hidden) {
    for (final m in r.allMatches(source)) {
      hiddenEnds[m.start] = m.end;
      for (var i = m.start; i < m.end; i++) {
        hidden[i] = true;
      }
    }
  }
  final words = [
    for (final m in _word.allMatches(source))
      if (!hidden[m.start]) m,
  ];
  // The first and last words may be cut: a selection can start or end
  // inside a word.
  bool matchesAt(int i) {
    final n = want.length;
    if (i + n > words.length) return false;
    for (var k = 0; k < n; k++) {
      final have = words[i + k][0]!;
      final ok = switch (k) {
        _ when n == 1 => have.contains(want[k]),
        0 => have.endsWith(want[k]),
        _ when k == n - 1 => have.startsWith(want[k]),
        _ => have == want[k],
      };
      if (!ok) return false;
    }
    return true;
  }

  final at = Iterable<int>.generate(words.length).where(matchesAt).firstOrNull;
  if (at == null) return selected;
  final first = words[at], last = words[at + want.length - 1];
  final firstWhole = first[0] == want.first || (want.length == 1 && first[0] == want.single);
  final lastWhole = last[0] == want.last;
  var start = firstWhole ? first.start : first.end - want.first.length;
  var end = lastWhole ? last.end : last.start + want.last.length;
  if (want.length == 1 && !firstWhole) {
    start = first.start + first[0]!.indexOf(want.single);
    end = start + want.single.length;
  }

  // Start: the whole line when the selection starts at its first word, so
  // its list, heading or quote marker comes too; else any emphasis opening
  // just before the word.
  if (firstWhole) {
    final lineStart = source.lastIndexOf('\n', start - 1) + 1;
    if (_linePrefix.hasMatch(source.substring(lineStart, start))) {
      start = lineStart;
    } else {
      while (start > 0 && '*_~`['.contains(source[start - 1])) {
        start--;
      }
    }
  }

  // End: the rest of the line when only markup and punctuation are left on
  // it; else what closes the last word's emphasis, code or link, and its
  // punctuation.
  if (lastWhole) {
    var lineEnd = source.indexOf('\n', end);
    if (lineEnd < 0) lineEnd = source.length;
    var rest = false;
    for (var i = end; i < lineEnd; i++) {
      if (!hidden[i] && _word.hasMatch(source[i])) {
        rest = true;
        break;
      }
    }
    if (!rest) {
      end = lineEnd;
    } else {
      while (end < source.length) {
        if (hiddenEnds[end] case final e?) {
          end = e;
        } else if (_closing.contains(source[end]) || _punctuation.contains(source[end])) {
          end++;
        } else {
          break;
        }
      }
    }
  }
  return source.substring(start, end).trimRight();
}

final _bulletItem = RegExp(r'^([ \t]*)([-*+])[ \t]+');
final _numberedItem = RegExp(r'^([ \t]*)(\d+)([.)])[ \t]+');
final _anyItem = RegExp(r'^[ \t]*(?:[-*+]|\d+[.)])[ \t]+');

/// Rendered bullets, as copied from a page or another app, at a line's start.
final _renderedBullet = RegExp(r'^([ \t]*)[•◦▪●‣][ \t]*', multiLine: true);

/// [pasted] adapted to where it goes in Markdown, between [before] and
/// [after] the cursor:
///
/// * Rendered bullets (•) become Markdown list items.
/// * Pasted on a new line just after a list item, or after a bare list
///   marker, each pasted line becomes an item of that list, with its bullet,
///   or numbered on from it. Nested lines keep their indent; headings, tables
///   and code are left as they are.
/// * A list pasted after a paragraph starts on a line of its own, after a
///   blank line, so it is not read as part of the paragraph.
String adaptPastedMarkdown(String pasted, {required String before, String after = ''}) {
  var text = pasted.replaceAll('\r\n', '\n').replaceAllMapped(_renderedBullet, (m) => '${m[1]}- ');
  final lineStart = before.lastIndexOf('\n') + 1;
  final current = before.substring(lineStart);
  final previous = lineStart == 0 ? null : before.substring(before.lastIndexOf('\n', lineStart - 2) + 1, lineStart - 1);
  final bareMarker = RegExp(r'^[ \t]*(?:[-*+]|\d+[.)])[ \t]+$').hasMatch(current);

  // The list being continued: its bullet, or its next number.
  ({String indent, String? bullet, int? number, String delimiter})? list;
  if (bareMarker || (current.isEmpty && previous != null && _anyItem.hasMatch(previous))) {
    final line = bareMarker ? current : previous!;
    if (_bulletItem.firstMatch(line) case final m?) {
      list = (indent: m[1]!, bullet: m[2], number: null, delimiter: '');
    } else if (_numberedItem.firstMatch(line) case final m?) {
      list = (indent: m[1]!, bullet: null, number: int.parse(m[2]!) + 1, delimiter: m[3]!);
    }
  }

  if (list == null) {
    final startsWithItem = _anyItem.hasMatch(text.trimLeft().split('\n').first);
    if (!startsWithItem) return text;
    final trimmed = text.replaceFirst(RegExp(r'^\n+'), '');
    if (current.trim().isNotEmpty) return '\n\n$trimmed';
    if (previous != null && previous.trim().isNotEmpty && !_anyItem.hasMatch(previous)) return '\n$trimmed';
    return trimmed;
  }

  final lines = text.split('\n');
  while (lines.isNotEmpty && lines.first.trim().isEmpty) {
    lines.removeAt(0);
  }
  while (lines.isNotEmpty && lines.last.trim().isEmpty) {
    lines.removeLast();
  }
  var number = list.number;
  var inCode = false;
  final out = <String>[];
  for (final line in lines) {
    final fence = RegExp(r'^[ \t]*(?:```|~~~)').hasMatch(line);
    if (fence) inCode = !inCode;
    final keep =
        inCode ||
        fence ||
        line.trim().isEmpty ||
        line.startsWith(RegExp(r'[ \t]')) ||
        line.startsWith('#') ||
        line.startsWith('|');
    if (keep) {
      // A blank line would end a tight list; indented lines nest.
      if (line.trim().isEmpty && !inCode) continue;
      out.add(!inCode && line.startsWith(RegExp(r'[ \t]')) ? '${list.indent}$line' : line);
      continue;
    }
    final content = line.replaceFirst(_anyItem, '');
    if (out.isEmpty && bareMarker) {
      // The cursor's line already has the marker.
      out.add(content);
    } else if (list.bullet case final b?) {
      out.add('${list.indent}$b $content');
    } else {
      out.add('${list.indent}$number${list.delimiter} $content');
      number = number! + 1;
    }
  }
  return out.join('\n');
}

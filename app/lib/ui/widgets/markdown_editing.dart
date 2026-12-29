/// The Refinement editor's Markdown formatting (D103): each function works
/// out one edit to the text from the current selection, so the editor can
/// apply it as a single, undoable replacement.
library;

import 'package:flutter/services.dart';

/// Replace [start]..[end] with [text], then select [selection] (offsets in
/// the new text).
typedef MarkdownEdit = ({int start, int end, String text, TextSelection selection});

TextSelection _valid(String text, TextSelection s) => s.isValid
    ? TextSelection(baseOffset: s.start.clamp(0, text.length), extentOffset: s.end.clamp(0, text.length))
    : TextSelection.collapsed(offset: text.length);

/// Wraps the selection in [marker] (`**` for bold, `_` for italic, `` ` ``
/// for code), or removes it when the selection is already wrapped. With
/// nothing selected, inserts [placeholder] wrapped, and selects it to type
/// over.
MarkdownEdit wrapSelection(String text, TextSelection selection, String marker, String placeholder) {
  final s = _valid(text, selection);
  final picked = text.substring(s.start, s.end);
  final m = marker.length;
  if (picked.isNotEmpty) {
    // Already wrapped, inside or just outside the selection: unwrap.
    if (picked.length >= 2 * m && picked.startsWith(marker) && picked.endsWith(marker)) {
      final inner = picked.substring(m, picked.length - m);
      return (
        start: s.start,
        end: s.end,
        text: inner,
        selection: TextSelection(baseOffset: s.start, extentOffset: s.start + inner.length),
      );
    }
    if (s.start >= m &&
        s.end + m <= text.length &&
        text.substring(s.start - m, s.start) == marker &&
        text.substring(s.end, s.end + m) == marker) {
      return (
        start: s.start - m,
        end: s.end + m,
        text: picked,
        selection: TextSelection(baseOffset: s.start - m, extentOffset: s.start - m + picked.length),
      );
    }
  }
  final inner = picked.isEmpty ? placeholder : picked;
  return (
    start: s.start,
    end: s.end,
    text: '$marker$inner$marker',
    selection: TextSelection(baseOffset: s.start + m, extentOffset: s.start + m + inner.length),
  );
}

/// The start and end of the whole lines the selection touches.
(int, int) _lines(String text, TextSelection s) {
  final start = s.start == 0 ? 0 : text.lastIndexOf('\n', s.start - 1) + 1;
  final newline = text.indexOf('\n', s.end > s.start && text[s.end - 1] == '\n' ? s.end - 1 : s.end);
  return (start, newline < 0 ? text.length : newline);
}

/// Starts every line the selection touches with [prefix] (`## `, `- `,
/// `> `), numbering them when [numbered] (`1. `, `2. `…); or takes the prefix
/// away when every line already has it. [existing] matches a prefix of the
/// same kind to replace, such as another heading level.
MarkdownEdit prefixLines(
  String text,
  TextSelection selection,
  String prefix, {
  bool numbered = false,
  RegExp? existing,
}) {
  final s = _valid(text, selection);
  final (start, end) = _lines(text, s);
  final lines = text.substring(start, end).split('\n');
  final kind = existing ?? RegExp('^${RegExp.escape(prefix)}');
  final number = RegExp(r'^\d+\. ');
  final has = numbered ? number : kind;
  // Off only when every line has this very prefix; another heading level is
  // replaced.
  final remove = lines.every((l) => numbered ? number.hasMatch(l) : l.startsWith(prefix));
  final changed = [
    for (final (i, l) in lines.indexed)
      remove
          ? l.replaceFirst(has, '')
          : '${numbered ? '${i + 1}. ' : prefix}${l.replaceFirst(numbered ? number : kind, '')}',
  ].join('\n');
  return (
    start: start,
    end: end,
    text: changed,
    selection: TextSelection(baseOffset: start, extentOffset: start + changed.length),
  );
}

/// Fences the lines the selection touches as a code block; with nothing
/// selected on an empty line, inserts an empty block with the cursor inside.
MarkdownEdit fenceCode(String text, TextSelection selection) {
  final s = _valid(text, selection);
  final (start, end) = _lines(text, s);
  final inner = text.substring(start, end);
  return (
    start: start,
    end: end,
    text: '```\n$inner\n```',
    selection: inner.isEmpty
        ? TextSelection.collapsed(offset: start + 4)
        : TextSelection(baseOffset: start + 4, extentOffset: start + 4 + inner.length),
  );
}

/// [url] as a link Alembra can open, adding `https://` to a bare address such
/// as `example.com/page`; null when it cannot be one.
String? normalizeLink(String url) {
  final u = url.trim();
  if (u.isEmpty || u.contains(' ')) return null;
  final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(u) ? u : 'https://$u';
  final uri = Uri.tryParse(withScheme);
  if (uri == null) return null;
  if ((uri.isScheme('http') || uri.isScheme('https')) && uri.host.contains('.')) return withScheme;
  if (uri.isScheme('mailto') && uri.path.contains('@')) return withScheme;
  return null;
}

/// Replaces the selection with a Markdown link to [url], showing [label], or
/// the address itself when [label] is empty.
MarkdownEdit insertLink(String text, TextSelection selection, String label, String url) {
  final s = _valid(text, selection);
  final shown = label.trim().isEmpty ? url : label.trim().replaceAll(']', r'\]');
  final link = '[$shown](${url.replaceAll(')', '%29').replaceAll(' ', '%20')})';
  return (start: s.start, end: s.end, text: link, selection: TextSelection.collapsed(offset: s.start + link.length));
}

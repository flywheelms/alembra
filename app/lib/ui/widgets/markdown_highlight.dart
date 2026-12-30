/// The Refinement editor's Write mode, styled as Markdown while it is typed
/// (D107): headings larger and bold, bold and italic text, code in a
/// monospace font, list markers, quotes and links in color, and the Markdown
/// marks themselves dimmed but kept, as in Obsidian's or VS Code's Markdown
/// editors. Only the style changes, never the text, so the cursor, the
/// selection and undo work exactly as in a plain text field.
library;

import 'package:flutter/material.dart';

/// A text controller that styles its Markdown as it is shown.
class MarkdownEditingController extends TextEditingController {
  MarkdownEditingController({super.text});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    // While an input method composes a word, the plain field shows it with
    // its underline.
    if (withComposing && value.isComposingRangeValid) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    return TextSpan(style: style, children: markdownSpans(text, MarkdownEditorStyles.of(context, style)));
  }
}

/// The styles of the Markdown shown in the editor.
class MarkdownEditorStyles {
  const MarkdownEditorStyles({
    required this.base,
    required this.mark,
    required this.headings,
    required this.bold,
    required this.italic,
    required this.code,
    required this.listMarker,
    required this.quote,
    required this.link,
  });

  factory MarkdownEditorStyles.of(BuildContext context, TextStyle? style) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = style ?? theme.textTheme.bodyMedium ?? const TextStyle();
    final size = base.fontSize ?? 14;
    return MarkdownEditorStyles(
      base: base,
      mark: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.6)),
      headings: [
        for (final scale in const [1.5, 1.3, 1.15, 1.05, 1.0, 1.0])
          TextStyle(fontSize: size * scale, fontWeight: FontWeight.w700),
      ],
      bold: const TextStyle(fontWeight: FontWeight.w700),
      italic: const TextStyle(fontStyle: FontStyle.italic),
      code: TextStyle(
        fontFamily: 'monospace',
        fontFamilyFallback: const ['Menlo', 'Consolas', 'Courier New'],
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      listMarker: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700),
      quote: TextStyle(color: scheme.onSurfaceVariant, fontStyle: FontStyle.italic),
      link: TextStyle(color: scheme.primary, decoration: TextDecoration.underline),
    );
  }

  final TextStyle base;
  final TextStyle mark;

  /// For `#` to `######`.
  final List<TextStyle> headings;
  final TextStyle bold;
  final TextStyle italic;
  final TextStyle code;
  final TextStyle listMarker;
  final TextStyle quote;
  final TextStyle link;
}

final _fence = RegExp(r'^\s{0,3}(```|~~~)');
final _heading = RegExp(r'^(\s{0,3}#{1,6})(\s+|$)');
final _quote = RegExp(r'^(\s{0,3}>\s?)');
final _listItem = RegExp(r'^(\s*(?:[*+-]|\d+[.)]))(\s+)');
final _rule = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');

/// [text] as styled spans, line by line. Their texts, joined, are exactly
/// [text].
List<InlineSpan> markdownSpans(String text, MarkdownEditorStyles s) {
  final spans = <InlineSpan>[];
  var inFence = false;
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_fence.hasMatch(line)) {
      spans.add(TextSpan(text: line, style: s.code.merge(s.mark)));
      inFence = !inFence;
    } else if (inFence) {
      spans.add(TextSpan(text: line, style: s.code));
    } else {
      spans.addAll(_line(line, s));
    }
    if (i < lines.length - 1) spans.add(const TextSpan(text: '\n'));
  }
  return spans;
}

List<InlineSpan> _line(String line, MarkdownEditorStyles s) {
  if (_rule.hasMatch(line)) return [TextSpan(text: line, style: s.mark)];
  if (_heading.firstMatch(line) case final m?) {
    final level = m.group(1)!.trim().length;
    final style = s.headings[level - 1];
    return [TextSpan(text: m.group(0), style: style.merge(s.mark)), ..._inline(line.substring(m.end), s, style)];
  }
  if (_quote.firstMatch(line) case final m?) {
    return [TextSpan(text: m.group(0), style: s.listMarker), ..._inline(line.substring(m.end), s, s.quote)];
  }
  if (_listItem.firstMatch(line) case final m?) {
    return [
      TextSpan(text: m.group(1), style: s.listMarker),
      TextSpan(text: m.group(2)),
      ..._inline(line.substring(m.end), s, null),
    ];
  }
  return _inline(line, s, null);
}

/// Code spans, links, bold and italic, in that order of precedence.
final _inlinePattern = RegExp(
  r'(`+)(.+?)\1' // code
  r'|\[([^\]\n]+)\]\(([^)\s]+)\)' // link
  r'|(\*\*|__)(?=\S)(.+?)(?<=\S)\5' // bold
  r'|(\*|_)(?=\S)(.+?)(?<=\S)\7', // italic
);

List<InlineSpan> _inline(String text, MarkdownEditorStyles s, TextStyle? style) {
  final spans = <InlineSpan>[];
  var at = 0;
  for (final m in _inlinePattern.allMatches(text)) {
    if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start), style: style));
    final within = style ?? const TextStyle();
    if (m.group(1) != null) {
      final tick = m.group(1)!;
      final code = within.merge(s.code);
      spans
        ..add(TextSpan(text: tick, style: code.merge(s.mark)))
        ..add(TextSpan(text: m.group(2), style: code))
        ..add(TextSpan(text: tick, style: code.merge(s.mark)));
    } else if (m.group(3) != null) {
      spans
        ..add(TextSpan(text: '[', style: within.merge(s.mark)))
        ..addAll(_inline(m.group(3)!, s, within.merge(s.link)))
        ..add(TextSpan(text: '](${m.group(4)})', style: within.merge(s.mark)));
    } else {
      final bold = m.group(5) != null;
      final mark = bold ? m.group(5)! : m.group(7)!;
      final inner = within.merge(bold ? s.bold : s.italic);
      spans
        ..add(TextSpan(text: mark, style: inner.merge(s.mark)))
        ..addAll(_inline(bold ? m.group(6)! : m.group(8)!, s, inner))
        ..add(TextSpan(text: mark, style: inner.merge(s.mark)));
    }
    at = m.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at), style: style));
  return spans;
}

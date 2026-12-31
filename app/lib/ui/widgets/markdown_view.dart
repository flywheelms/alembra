/// Markdown as Alembra displays it: model answers, Distillations and the
/// Refinement's preview (D103).
library;

import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../links.dart';

/// Whether [href] is a link Alembra opens: a web page or an email address.
/// Anything else (javascript:, file:, data:, a relative path) is shown but
/// not opened.
bool isOpenableLink(String? href) {
  final uri = Uri.tryParse(href ?? '');
  return uri != null &&
      ((uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty || uri.isScheme('mailto'));
}

/// Opens [href] outside Alembra, in a new browser tab on the web or the
/// default browser on the desktop, when it is a link Alembra opens.
Future<void> openMarkdownLink(String? href) async {
  if (isOpenableLink(href)) await urlOpener(href!);
}

/// Renders [data] as Markdown, selectable as one piece: a selection can
/// run across paragraphs, list items, headings and table cells, so any
/// part of an answer can be copied. Links open outside Alembra (a new
/// browser tab, or the default browser on the desktop). Images are not
/// fetched: a model's answer could otherwise make Alembra load any address,
/// so an image shows as its description and opens as a link instead.
class MarkdownView extends StatelessWidget {
  const MarkdownView(this.data, {super.key, this.style});

  final String data;

  /// The body text style; the theme's bodyMedium with comfortable leading
  /// when null.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = style ?? theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final code = body?.copyWith(fontFamily: 'monospace', fontSize: (body.fontSize ?? 14) * 0.92);
    // One SelectionArea around the whole body, not a SelectableText per
    // block, which would stop each selection at the end of its block.
    return SelectionArea(
      child: MarkdownBody(
        data: data,
        softLineBreak: true,
        onTapLink: (text, href, title) => openMarkdownLink(href),
        imageBuilder: (uri, title, alt) {
          final label = (alt?.trim().isNotEmpty ?? false) ? alt!.trim() : 'Image';
          return Tooltip(
            message: 'Images in answers are not loaded. Opens $uri',
            child: InkWell(
              onTap: () => openMarkdownLink('$uri'),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.image_outlined, size: 16, color: theme.colorScheme.primary),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(label, style: body?.copyWith(color: theme.colorScheme.primary)),
                  ),
                ],
              ),
            ),
          );
        },
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: body,
          listBullet: body,
          tableBody: body,
          a: body?.copyWith(color: theme.colorScheme.primary, decoration: TextDecoration.underline),
          code: code?.copyWith(backgroundColor: theme.colorScheme.surfaceContainerHighest),
          codeblockDecoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(6),
          ),
          blockquoteDecoration: BoxDecoration(
            border: Border(left: BorderSide(color: theme.colorScheme.outline, width: 3)),
          ),
          blockquotePadding: const EdgeInsets.only(left: 12, top: 2, bottom: 2),
          h1: theme.textTheme.titleLarge,
          h2: theme.textTheme.titleMedium,
          h3: theme.textTheme.titleSmall,
        ),
      ),
    );
  }
}

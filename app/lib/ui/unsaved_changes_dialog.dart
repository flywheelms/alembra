/// The dialog listing what is not saved when the app is closed (D118), each
/// change a link that goes to it.
library;

import 'package:flutter/material.dart';

import '../state/app_state.dart';

/// Lists [changes] by area. Each change is a link: following it closes the
/// dialog, keeps the app open and goes to the change. Returns true when the
/// user closes anyway, which only the desktop offers ([canClose]): on the web
/// the browser has already asked, and the user chose to stay.
Future<bool> showUnsavedChangesDialog(
  BuildContext context,
  List<UnsavedChange> changes, {
  required bool canClose,
}) async {
  final close = await showDialog<bool>(
    context: context,
    builder: (_) => UnsavedChangesDialog(changes: changes, canClose: canClose),
  );
  return close ?? false;
}

class UnsavedChangesDialog extends StatelessWidget {
  const UnsavedChangesDialog({super.key, required this.changes, required this.canClose});

  final List<UnsavedChange> changes;
  final bool canClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final n = changes.length;
    return AlertDialog(
      key: const Key('unsaved-changes'),
      title: Row(
        children: [
          Expanded(child: Text(n == 1 ? '1 unsaved change' : '$n unsaved changes')),
          IconButton(
            key: const Key('unsaved-changes-help'),
            tooltip: 'What is saved, and what is not',
            icon: const Icon(Icons.help_outline, size: 20),
            onPressed: () => showDialog<void>(context: context, builder: (_) => const _UnsavedHelp()),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                canClose
                    ? 'These are not saved yet, so closing Alembra can lose them. Open one to save it or discard it.'
                    : 'These are not saved yet, so closing or reloading this tab can lose them. Open one to save it '
                          'or discard it.',
                style: muted,
              ),
              for (final area in UnsavedArea.values)
                if (changes.where((c) => c.area == area).toList() case final inArea when inArea.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    area.label.toUpperCase(),
                    key: ValueKey('unsaved-area-${area.name}'),
                    style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8),
                  ),
                  for (final c in inArea) _ChangeLink(change: c),
                ],
            ],
          ),
        ),
      ),
      actions: [
        if (canClose)
          TextButton(
            key: const Key('unsaved-close-anyway'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Close without saving'),
          ),
        FilledButton(
          key: const Key('unsaved-keep-working'),
          // The safe choice has the focus: Enter keeps Alembra open.
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep working'),
        ),
      ],
    );
  }
}

class _ChangeLink extends StatelessWidget {
  const _ChangeLink({required this.change});

  final UnsavedChange change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: 'Go to it, to save it or discard it',
      child: InkWell(
        key: ValueKey('unsaved-${change.key}'),
        borderRadius: BorderRadius.circular(4),
        onTap: () {
          Navigator.pop(context, false);
          change.open();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.open_in_new, size: 16, color: theme.colorScheme.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      change.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: theme.colorScheme.primary,
                      ),
                    ),
                    if (change.detail.isNotEmpty)
                      Text(
                        change.detail,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnsavedHelp extends StatelessWidget {
  const _UnsavedHelp();

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('unsaved-changes-help-dialog'),
    title: const Text('What is saved, and what is not'),
    content: const SizedBox(
      width: 480,
      child: Text(
        'Alembra saves most changes the moment you make them: consultations and their responses, '
        'Distillations, tags, model settings, datasets and training pipelines. They are kept on this device '
        'and synced to your Google Drive.\n\n'
        'A few things wait for you to save them, so they can be lost when Alembra closes:\n'
        '• a Refinement you have not saved;\n'
        '• a prompt you have typed and not sent;\n'
        '• changes to the Distillation Configuration not saved as a custom version (kept on this device, but '
        'not used until saved);\n'
        '• a model name that could not be used.\n\n'
        'Follow a link to go to it, then save it or discard it.',
      ),
    ),
    actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(context), child: const Text('OK'))],
  );
}

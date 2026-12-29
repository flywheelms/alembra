import 'package:flutter/material.dart';

import '../../domain/models.dart';

/// The files added to a turn (D91), each a chip with its name and size that
/// opens the file. With [onRemove], each chip can be removed, as in the
/// composer before the turn is sent.
class TurnFileChips extends StatelessWidget {
  const TurnFileChips({super.key, required this.files, this.onRemove});

  final List<TurnFile> files;
  final void Function(TurnFile file)? onRemove;

  @override
  Widget build(BuildContext context) {
    final remove = onRemove;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final f in files)
          InputChip(
            key: ValueKey('turn-file-${f.name}'),
            avatar: const Icon(Icons.description_outlined, size: 16),
            label: Text('${f.name} · ${formatBytes(f.size)}'),
            tooltip: 'Open ${f.name}',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            onPressed: () => showTurnFile(context, f),
            onDeleted: remove == null ? null : () => remove(f),
            deleteButtonTooltipMessage: 'Remove ${f.name}',
          ),
      ],
    );
  }
}

/// Shows [file]'s contents, read-only.
Future<void> showTurnFile(BuildContext context, TurnFile file) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('turn-file-dialog'),
    title: Text(file.name),
    content: SizedBox(
      width: 720,
      height: 480,
      child: SingleChildScrollView(
        child: SelectableText(file.text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
      ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  ),
);

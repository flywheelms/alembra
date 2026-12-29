import 'dart:convert';

import 'package:flutter/material.dart';

import '../../domain/models.dart';

/// The files added to a turn (D91, D92), each a chip with its name and size
/// (and a PDF's pages) that opens the file; an image's chip shows the image.
/// With [onRemove], each chip can be removed, as in the composer before the
/// turn is sent.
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
            avatar: switch (f.kind) {
              TurnFileKind.image => ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Image.memory(
                  base64Decode(f.image!),
                  width: 18,
                  height: 18,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined, size: 16),
                ),
              ),
              TurnFileKind.pdf => const Icon(Icons.picture_as_pdf_outlined, size: 16),
              TurnFileKind.text => const Icon(Icons.description_outlined, size: 16),
            },
            label: Text(
              [f.name, if (f.pages case final p?) '$p ${p == 1 ? 'page' : 'pages'}', formatBytes(f.size)].join(' · '),
            ),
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

/// Shows [file] read-only: an image, or a text file's or PDF's text.
Future<void> showTurnFile(BuildContext context, TurnFile file) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('turn-file-dialog'),
    title: Text(file.name),
    content: SizedBox(
      width: 720,
      height: 480,
      child: file.isImage
          ? InteractiveViewer(
              child: Image.memory(
                base64Decode(file.image!),
                key: const Key('turn-file-image'),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Center(child: Text('This image cannot be shown.')),
              ),
            )
          : SingleChildScrollView(
              child: SelectableText(file.text, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
            ),
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
  ),
);

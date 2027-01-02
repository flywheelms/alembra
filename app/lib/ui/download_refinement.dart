/// Download, on the Refinement tab: a copy of what is in the editor as a
/// Markdown or PDF file, in a folder the user chooses.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'links.dart';
import 'markdown_pdf.dart';

/// Asks how to save [text], the Refinement of [turn], and saves it.
Future<void> showDownloadRefinement(BuildContext context, Turn turn, String text) => showDialog<void>(
  context: context,
  builder: (_) => DownloadRefinementDialog(turn: turn, text: text),
);

/// Characters no system allows in every file name, and control characters.
final _notInNames = RegExp(r'[\\/:*?"<>|\x00-\x1F\x7F]');

/// The name offered for the Refinement of turn [number] of a consultation
/// called [title], without its extension: `Title - Turn 2 Refinement`.
String refinementFileName(String title, int number) {
  var t = title.replaceAll(_notInNames, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.characters.length > 60) t = t.characters.take(60).toString().trim();
  t = t.replaceAll(RegExp(r'^\.+|[. ]+$'), '');
  return '${t.isEmpty ? 'Consultation' : t} - Turn $number Refinement';
}

/// [typed] as the file's name without its extension, which the format adds.
String _stem(String typed) =>
    typed.trim().replaceFirst(RegExp(r'\.(md|markdown|pdf)$', caseSensitive: false), '').trim();

/// Why [stem] cannot be a file's name, or null if it can.
String? _nameProblem(String stem) {
  if (stem.isEmpty) return 'Give the file a name.';
  if (stem.startsWith('.') || stem.endsWith('.')) return 'A file name cannot start or end with a period.';
  if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\..*)?$', caseSensitive: false).hasMatch(stem)) {
    return 'Windows keeps this name for itself. Choose another.';
  }
  if (utf8.encode(stem).length > 200) return 'This name is too long.';
  return null;
}

class DownloadRefinementDialog extends StatefulWidget {
  const DownloadRefinementDialog({super.key = const Key('download-dialog'), required this.turn, required this.text});

  final Turn turn;
  final String text;

  @override
  State<DownloadRefinementDialog> createState() => _DownloadRefinementDialogState();
}

class _DownloadRefinementDialogState extends State<DownloadRefinementDialog> {
  late final AppState _state = AppScope.of(context);
  late final _name = TextEditingController();
  bool _started = false;

  late bool _pdf = _state.refinementDownloadsPdf;

  /// The folder picked, and the one used when none is.
  late SaveFolder? _picked = _state.refinementDownloadFolder;
  SaveFolder? _default;
  SaveFolder? get _folder => _picked ?? _default;

  /// The characters a PDF of this text cannot show.
  Set<String> _missing = const {};

  bool _busy = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final c = _state.selectedConversation;
    _name.text = refinementFileName(c?.displayTitle ?? '', _state.turnNumber(widget.turn));
    _name.selection = TextSelection(baseOffset: 0, extentOffset: _name.text.length);
    _name.addListener(() => setState(() {}));
    unawaited(
      defaultSaveFolder().then((f) {
        if (mounted) setState(() => _default = f);
      }),
    );
    if (_pdf) unawaited(_checkCharacters());
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _checkCharacters() async {
    try {
      final missing = (await PdfFonts.load()).unsupported(widget.text);
      if (mounted) setState(() => _missing = missing);
    } catch (_) {
      // Downloading says so if the fonts still cannot be read.
    }
  }

  void _setPdf(bool pdf) {
    setState(() {
      _pdf = pdf;
      _error = null;
    });
    if (pdf) unawaited(_checkCharacters());
  }

  Future<void> _pick() async {
    try {
      final f = await saveFolderPicker(from: _folder);
      if (f != null && mounted) {
        setState(() {
          _picked = f;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'The folder could not be opened. Choose another.');
    }
  }

  Future<void> _download() async {
    final stem = _stem(_name.text);
    if (_busy || _nameProblem(stem) != null) return;
    final country = View.of(context).platformDispatcher.locale.countryCode;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final Uint8List bytes;
    if (_pdf) {
      try {
        // A frame first, so the button shows it is working.
        await WidgetsBinding.instance.endOfFrame;
        bytes = await markdownPdf(
          widget.text,
          fonts: await PdfFonts.load(),
          title: stem,
          format: pageFormatFor(country),
        );
      } catch (_) {
        _fail('This Refinement could not be laid out as a PDF. Nothing was saved; choose Markdown instead.');
        return;
      }
    } else {
      final text = widget.text.trimRight();
      bytes = utf8.encode('$text\n');
    }
    final name = '$stem.${_pdf ? 'pdf' : 'md'}';
    final saved = await bytesFileSaver(
      name,
      bytes,
      mime: _pdf ? 'application/pdf' : 'text/markdown;charset=utf-8',
      folder: _picked,
    );
    if (saved == null) {
      _fail('Alembra could not save $name${_folder == null ? '' : ' in ${_folder!.label}'}. Choose another folder.');
      return;
    }
    _state
      ..refinementDownloadsPdf = _pdf
      ..refinementDownloadFolder = _picked;
    if (mounted) navigator.pop();
    final said = !kIsWeb
        ? 'Saved $saved.'
        : _picked == null
        ? 'Downloaded $saved.'
        : 'Saved $saved in ${_picked!.label}.';
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(key: const Key('download-result'), content: Text(said), duration: const Duration(seconds: 8)),
      );
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final problem = _nameProblem(_stem(_name.text));
    final pickable = saveFolderPickable();
    final folder = _folder?.label ?? 'Your browser\'s download folder';
    final folderHelp = !pickable
        ? 'This browser saves downloads where its own settings say. Chrome and Edge can also save to a folder you '
              'choose.'
        : kIsWeb
        ? 'Your browser asks to allow saving there. It does not allow Downloads, Documents or the Desktop themselves, '
              'but a folder inside them works.'
        : 'A file already in the folder is never replaced: the new one gets a number.';

    return AlertDialog(
      title: const Text('Download the Refinement'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),
              TextField(
                key: const Key('download-name'),
                controller: _name,
                autofocus: true,
                inputFormatters: [FilteringTextInputFormatter.deny(_notInNames)],
                decoration: InputDecoration(
                  labelText: 'File name',
                  suffixText: _pdf ? '.pdf' : '.md',
                  errorText: problem,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _download(),
              ),
              const SizedBox(height: 18),
              Text('Format', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<bool>(
                key: const Key('download-format'),
                segments: const [
                  ButtonSegment(value: false, label: Text('Markdown'), icon: Icon(Icons.notes, size: 16)),
                  ButtonSegment(value: true, label: Text('PDF'), icon: Icon(Icons.picture_as_pdf_outlined, size: 16)),
                ],
                showSelectedIcon: false,
                selected: {_pdf},
                onSelectionChanged: _busy ? null : (s) => _setPdf(s.single),
              ),
              const SizedBox(height: 6),
              Text(
                _pdf
                    ? 'Formatted pages, as in Preview, for reading and printing.'
                    : 'The text exactly as written, for editing in any editor.',
                style: muted,
              ),
              if (_pdf && _missing.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'The PDF shows \u25A1 in place of characters its fonts do not have: ${_missing.take(8).join(' ')}'
                  '${_missing.length > 8 ? ' and ${_missing.length - 8} more' : ''}. Markdown keeps them.',
                  key: const Key('download-missing'),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.tertiary),
                ),
              ],
              const SizedBox(height: 18),
              Text('Save in', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.folder_outlined, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Tooltip(
                      message: folder,
                      child: Text(
                        folder,
                        key: const Key('download-folder'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_picked != null)
                    IconButton(
                      key: const Key('download-folder-reset'),
                      tooltip: 'Use ${kIsWeb ? 'your browser\'s download folder' : 'the Downloads folder'} instead',
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: _busy ? null : () => setState(() => _picked = null),
                    ),
                  if (pickable) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      key: const Key('download-choose-folder'),
                      onPressed: _busy ? null : _pick,
                      child: const Text('Choose folder\u2026'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(folderHelp, style: muted),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  key: const Key('download-error'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton.icon(
          key: const Key('download-confirm'),
          onPressed: problem != null || _busy ? null : _download,
          icon: const Icon(Icons.download, size: 16),
          label: Text(_busy ? 'Saving\u2026' : 'Download'),
        ),
      ],
    );
  }
}

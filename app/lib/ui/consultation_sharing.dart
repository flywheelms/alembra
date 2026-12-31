/// Share and Import for consultations (EP-016, "Pass the Ball"; D66). Share
/// makes the shared file and puts it in Downloads, for the user to send any
/// way they like (D111, D113). Import is a UX preview: it reads and checks
/// the real file, but adds nothing yet. Open details are in Q46.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/consultation_share.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'links.dart';

import 'widgets/common.dart';
import 'widgets/consultation_import_icon.dart';

/// Opens Share for [c], from its row in the Consultation view's Panel 2
/// (D99).
Future<void> showShareConsultation(BuildContext context, Conversation c) => showDialog<void>(
  context: context,
  builder: (_) => ShareConsultationDialog(conversation: c),
);

/// The file name a shared consultation is given:
/// `alembra-consultation_<title>.json`,
/// the title in lowercase words joined by dashes.
String shareFileName(Conversation c) {
  final words = c.displayTitle.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
  var slug = words.replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.length > 40) slug = slug.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
  return 'alembra-consultation_${slug.isEmpty ? 'untitled' : slug}.json';
}

/// What is in the chosen [turns] of a consultation, for the choices in
/// [ShareConsultationDialog].
class ShareContents {
  ShareContents(List<Turn> turns) : this._(turns, turns.length);

  ShareContents._(List<Turn> c, int count)
    : turns = count,
      responses = c.fold(0, (n, t) => n + t.responses.length),
      models = {
        for (final t in c)
          for (final r in t.responses) r.modelId,
      }.length,
      distillations = c.where((t) => t.summary.trim().isNotEmpty).length,
      refinements = c.where((t) => t.refinement != null).length,
      earlierVersions = c.fold(0, (n, t) => n + (t.refinementVersions.length - 1).clamp(0, 1 << 30)),
      _promptChars = c.fold(0, (n, t) => n + t.fullPrompt.length),
      _responseChars = c.fold(0, (n, t) => n + t.responses.fold(0, (m, r) => m + r.text.length)),
      _distillationChars = c.fold(0, (n, t) => n + t.summary.length),
      _refinementChars = c.fold(0, (n, t) => n + (t.refinement?.text.length ?? 0)),
      _earlierChars = c.fold(
        0,
        (n, t) => n + t.refinementVersions.reversed.skip(1).fold(0, (m, r) => m + r.text.length),
      );

  final int turns, responses, models, distillations, refinements, earlierVersions;
  final int _promptChars, _responseChars, _distillationChars, _refinementChars, _earlierChars;

  /// About how large the file is with these choices: the text, plus a little
  /// for the format and the Contribution Record.
  int bytes({required bool responses, required bool distillations, required bool refinements, required bool history}) {
    final text =
        _promptChars +
        (responses ? _responseChars : 0) +
        (distillations ? _distillationChars : 0) +
        (refinements ? _refinementChars * 2 + (history ? _earlierChars : 0) : 0);
    return 2048 + (text * 1.15).round() + turns * 400;
  }
}

/// "48 KB", "1.2 MB".
String _size(int bytes) =>
    bytes < 1024 * 1024 ? '${(bytes / 1024).ceil()} KB' : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';

String _plural(int n, String one, [String? many]) => '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// Share a consultation: what to include, whether model names show, and how
/// to send it (EP-016, D66, D80, D99).
class ShareConsultationDialog extends StatefulWidget {
  const ShareConsultationDialog({super.key = const Key('share-dialog'), required this.conversation});

  final Conversation conversation;

  @override
  State<ShareConsultationDialog> createState() => _ShareConsultationDialogState();
}

class _ShareConsultationDialogState extends State<ShareConsultationDialog> {
  /// The turns to share, by id: every turn to start with.
  late final Set<String> _turns = {for (final t in _c.turns) t.id};
  late final ShareContents _all = ShareContents(_c.turns);
  ShareContents get _in => ShareContents([
    for (final t in _c.turns)
      if (_turns.contains(t.id)) t,
  ]);
  late bool _responses = _all.responses > 0;
  late bool _distillations = _all.distillations > 0;
  late bool _refinements = _all.refinements > 0;
  bool _history = false;
  late bool _tags = _c.tags.isNotEmpty;

  /// Model names are hidden behind Blind Mode labels unless the sharer
  /// chooses to show them (D113).
  bool _blind = true;

  /// Saving or sending; the buttons wait.
  bool _busy = false;

  Conversation get _c => widget.conversation;

  int get _bytes =>
      _in.bytes(responses: _responses, distillations: _distillations, refinements: _refinements, history: _history);

  /// The chosen turns' numbers, such as "turns 1, 2 and 4", for the snack.
  String get _turnsPhrase {
    final n = [
      for (final (i, t) in _c.turns.indexed)
        if (_turns.contains(t.id)) '${i + 1}',
    ];
    if (n.length == _c.turns.length) return n.length == 1 ? 'its turn' : 'all ${n.length} turns';
    return n.length == 1 ? 'turn ${n.single}' : 'turns ${n.take(n.length - 1).join(', ')} and ${n.last}';
  }

  Future<void> _share() async {
    final state = AppScope.of(context);
    final file = shareFileName(_c);
    final account = state.account;
    final text = consultationShareFile(
      _c,
      ShareOptions(
        turnIds: {..._turns},
        responses: _responses,
        distillations: _distillations,
        refinements: _refinements,
        earlierVersions: _history,
        tags: _tags,
        blind: _blind,
      ),
      sharedByName: account?.displayName ?? 'An Alembra user',
      sharedByEmail: account?.email ?? '',
      at: DateTime.now(),
    );
    final messenger = ScaffoldMessenger.maybeOf(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);

    final saved = await textFileSaver(file, text);
    if (!mounted) return;
    if (saved == null) {
      setState(() => _busy = false);
      _tell(messenger, 'Alembra could not save $file. Nothing was shared.', error: true);
      return;
    }
    navigator.pop();
    _tell(messenger, '${kIsWeb ? 'Downloaded $file' : 'Saved $saved'}, with $_turnsPhrase.');
  }

  void _tell(ScaffoldMessengerState? messenger, String message, {bool error = false}) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const Key('share-result'),
        content: Text(message),
        backgroundColor: error ? Theme.of(context).colorScheme.errorContainer : null,
        duration: const Duration(seconds: 8),
      ),
    );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final file = shareFileName(_c);
    final sharer = AppScope.of(context).account?.displayName;
    final chosen = _in;

    Widget heading(String text, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Row(
        children: [
          Text(
            text.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8, color: scheme.onSurfaceVariant),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    );

    Widget include(
      String key,
      String label,
      String detail, {
      required bool value,
      ValueChanged<bool>? onChanged,
      bool indent = false,
    }) => Padding(
      padding: EdgeInsets.only(left: indent ? 32 : 0),
      child: CheckboxListTile(
        key: Key('share-include-$key'),
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        visualDensity: VisualDensity.compact,
        value: value,
        onChanged: onChanged == null ? null : (v) => setState(() => onChanged(v ?? false)),
        title: Text(label),
        subtitle: Text(detail, style: muted),
      ),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 1400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: 'Share a consultation',
              actions: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // What is being shared.
                    Container(
                      key: const Key('share-summary'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.forum_outlined, color: scheme.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_c.displayTitle, style: theme.textTheme.titleMedium),
                                const SizedBox(height: 2),
                                Text(
                                  [
                                    _plural(_all.turns, 'turn'),
                                    '${_plural(_all.responses, 'response')} from ${_plural(_all.models, 'model')}',
                                    if (_c.importedFrom case final from?) 'imported from ${from.name}',
                                  ].join(' · '),
                                  style: muted,
                                ),
                                if (sharer != null) ...[
                                  const SizedBox(height: 2),
                                  Text('Shared by $sharer, with who wrote each turn and Refinement', style: muted),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    heading(
                      'Turns',
                      trailing: Text(
                        key: const Key('share-turn-count'),
                        '${chosen.turns} of ${_all.turns}',
                        style: muted,
                      ),
                    ),
                    _turnList(theme),
                    heading('Include'),
                    include(
                      'prompts',
                      'Prompts and attached files',
                      'Every turn\'s prompt is always included.',
                      value: true,
                    ),
                    include(
                      'responses',
                      'Model responses',
                      chosen.responses == 0
                          ? 'No responses in the chosen turns.'
                          : '${_plural(chosen.responses, 'response')} from ${_plural(chosen.models, 'model')}.',
                      value: _responses && chosen.responses > 0,
                      onChanged: chosen.responses == 0 ? null : (v) => _responses = v,
                    ),
                    include(
                      'distillations',
                      'Distillations',
                      chosen.distillations == 0
                          ? 'No Distillations in the chosen turns.'
                          : '${_plural(chosen.distillations, 'Distillation')}, with the configuration version each used.',
                      value: _distillations && chosen.distillations > 0,
                      onChanged: chosen.distillations == 0 ? null : (v) => _distillations = v,
                    ),
                    include(
                      'refinements',
                      'Your Refinements',
                      chosen.refinements == 0
                          ? 'No Refinements in the chosen turns.'
                          : '${_plural(chosen.refinements, 'Refinement')}, with the Contribution Record.',
                      value: _refinements && chosen.refinements > 0,
                      onChanged: chosen.refinements == 0 ? null : (v) => _refinements = v,
                    ),
                    if (_all.earlierVersions > 0)
                      include(
                        'history',
                        'Earlier Refinement versions',
                        chosen.earlierVersions == 0
                            ? 'No earlier versions in the chosen turns.'
                            : '${_plural(chosen.earlierVersions, 'earlier version')}; otherwise only the latest of each.',
                        value: _refinements && _history && chosen.earlierVersions > 0,
                        onChanged: _refinements && chosen.earlierVersions > 0 ? (v) => _history = v : null,
                        indent: true,
                      ),
                    include(
                      'tags',
                      'Tags',
                      _c.tags.isEmpty ? 'No tags.' : _c.tags.join(', '),
                      value: _tags,
                      onChanged: _c.tags.isEmpty ? null : (v) => _tags = v,
                    ),
                    heading('Model names'),
                    SegmentedButton<bool>(
                      key: const Key('share-model-names'),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: false,
                          label: Text('Show names'),
                          icon: Icon(Icons.visibility_outlined, size: 16),
                        ),
                        ButtonSegment(
                          value: true,
                          label: Text('Blind Mode labels'),
                          icon: Icon(Icons.visibility_off_outlined, size: 16),
                        ),
                      ],
                      selected: {_blind},
                      onSelectionChanged: _responses ? (v) => setState(() => _blind = v.first) : null,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      key: const Key('share-model-names-detail'),
                      _blind
                          ? 'The file names each model Blind contribution - A, B, C…, never the real model.'
                          : 'The recipient sees which model wrote each response.',
                      style: muted,
                    ),
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lock_outline, size: 16, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            key: const Key('share-download-note'),
                            'Download puts the file in your Downloads folder, to send any way you like. It holds '
                            'your prompts and answers, so share it only with people you trust. Once imported, the '
                            'consultation is theirs, to continue and to train their own models on.',
                            style: muted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 14),
              child: Row(
                children: [
                  Icon(Icons.description_outlined, size: 16, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      key: const Key('share-file'),
                      '$file · about ${_size(_bytes)}',
                      style: muted,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('share-confirm'),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Download'),
                    onPressed: _turns.isEmpty || _busy ? null : _share,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Every turn, with a checkbox, under one that picks all or none.
  Widget _turnList(ThemeData theme) {
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final all = _turns.length == _c.turns.length;
    final gaps = !all && _turns.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              CheckboxListTile(
                key: const Key('share-turns-all'),
                dense: true,
                tristate: true,
                controlAffinity: ListTileControlAffinity.leading,
                visualDensity: VisualDensity.compact,
                value: all ? true : (_turns.isEmpty ? false : null),
                onChanged: (_) => setState(() {
                  if (all) {
                    _turns.clear();
                  } else {
                    _turns.addAll([for (final t in _c.turns) t.id]);
                  }
                }),
                title: Text(all ? 'All turns' : (_turns.isEmpty ? 'No turns' : 'Some turns')),
              ),
              const Divider(height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  children: [
                    for (final (i, t) in _c.turns.indexed)
                      CheckboxListTile(
                        key: Key('share-turn-${t.id}'),
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        visualDensity: VisualDensity.compact,
                        value: _turns.contains(t.id),
                        onChanged: (v) => setState(() => v == true ? _turns.add(t.id) : _turns.remove(t.id)),
                        title: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'Turn ${i + 1}  ',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              TextSpan(text: t.prompt.trim().split('\n').first),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            _plural(t.responses.length, 'response'),
                            if (t.summary.trim().isNotEmpty) 'Distillation',
                            if (t.refinement != null) 'Refinement',
                          ].join(' · '),
                          style: muted,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          key: const Key('share-turns-detail'),
          _turns.isEmpty
              ? 'Choose at least one turn to share.'
              : gaps
              ? 'Only the chosen turns are shared, numbered as they are here. Each was asked with the turns before '
                    'it as context; the recipient sees only the ones you share.'
              : 'The whole consultation, as it is now.',
          style: _turns.isEmpty ? muted?.copyWith(color: scheme.error) : muted,
        ),
      ],
    );
  }
}

/// Import, from the Consultation view's Panel 2 header: picks a shared
/// consultation file, checks it, and opens [ImportConsultationDialog] on
/// what it holds, or explains why it cannot be imported. A UX preview for
/// now: the dialog reads the real file, but Import adds nothing yet (EP-016).
Future<void> showImportConsultation(BuildContext context) async {
  final ({String name, String text})? picked;
  try {
    picked = await consultationFilePicker();
  } on FormatException catch (e) {
    if (context.mounted) {
      await _importProblem(context, title: 'This file can\'t be imported', message: e.message);
    }
    return;
  }
  if (picked == null) return;
  final file = picked;
  final SharedConsultation shared;
  try {
    shared = readConsultationShare(file.text);
  } on ConsultationImportException catch (e) {
    if (context.mounted) await _importProblem(context, title: e.problem.title, message: e.message, file: file.name);
    return;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => ImportConsultationDialog(file: file.name, shared: shared),
  );
}

/// Why a file cannot be imported, in a modal dialog: the problem, the file
/// and what to do.
Future<void> _importProblem(BuildContext context, {required String title, required String message, String? file}) =>
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('consultation-import-problem'),
        icon: const SolidTriangle(size: 80, color: AlembraColors.red),
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (file != null) ...[
                Text(file, key: const Key('consultation-import-file'), style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
              ],
              Text(message, key: const Key('consultation-import-message')),
            ],
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Such as *30Dec2026*.
String _day(DateTime t) => '${t.day}${_months[t.month - 1]}${t.year}';

/// "turns 1, 2 and 4".
String _numbers(List<int> n) =>
    n.length == 1 ? 'turn ${n.single}' : 'turns ${n.take(n.length - 1).join(', ')} and ${n.last}';

/// Import a shared consultation: its name, whether its models are named or
/// blind, and what to bring in (EP-016, D80, D114). A UX preview for now:
/// every choice works on the real file, but Import adds nothing yet.
class ImportConsultationDialog extends StatefulWidget {
  const ImportConsultationDialog({super.key = const Key('import-dialog'), required this.file, required this.shared});

  /// The file's name.
  final String file;
  final SharedConsultation shared;

  @override
  State<ImportConsultationDialog> createState() => _ImportConsultationDialogState();
}

class _ImportConsultationDialogState extends State<ImportConsultationDialog> {
  SharedConsultation get _s => widget.shared;
  late final _name = TextEditingController(text: _s.consultation.displayTitle);
  late bool _responses = _s.responses > 0;
  late bool _distillations = _s.distillations > 0;
  late bool _refinements = _s.refinements > 0;
  late bool _tags = _s.tags.isNotEmpty;

  /// Give the models synthesized names (D114); only when the file names them.
  bool _blind = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _trimmed => _name.text.trim();

  /// The model names the imported consultation will show.
  List<String> get _shownModels => _s.blind || !_blind
      ? _s.modelNames
      : [for (final (i, _) in _s.modelNames.indexed) blindContributionName(String.fromCharCode(65 + i % 26))];

  void _import() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final parts = [
      _plural(_s.turns.length, 'turn'),
      if (_responses && _s.responses > 0) _plural(_s.responses, 'response'),
      if (_distillations && _s.distillations > 0) _plural(_s.distillations, 'Distillation'),
      if (_refinements && _s.refinements > 0) _plural(_s.refinements, 'Refinement'),
      if (_tags && _s.tags.isNotEmpty) _plural(_s.tags.length, 'tag'),
    ];
    Navigator.pop(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('import-preview-snack'),
          duration: const Duration(seconds: 8),
          content: Text(
            'UX preview: nothing was imported. "$_trimmed" would be added with ${_join(parts)}'
            '${_blind && !_s.blind ? ', its models blind' : ''}.',
          ),
        ),
      );
  }

  static String _join(List<String> p) => p.length == 1 ? p.single : '${p.take(p.length - 1).join(', ')} and ${p.last}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final c = _s.consultation;
    final all = c.turns.length;
    // A share of only some of their turns says which, as they number them.
    final partial = _s.turnNumbers.isNotEmpty && !_s.turnNumbers.indexed.every((e) => e.$2 == e.$1 + 1);

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8, color: scheme.onSurfaceVariant),
      ),
    );

    Widget include(String key, String label, String detail, {required bool value, ValueChanged<bool>? onChanged}) =>
        CheckboxListTile(
          key: Key('import-include-$key'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          visualDensity: VisualDensity.compact,
          value: value,
          onChanged: onChanged == null ? null : (v) => setState(() => onChanged(v ?? false)),
          title: Text(label),
          subtitle: Text(detail, style: muted),
        );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 1400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: 'Import a consultation',
              actions: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      key: const Key('import-preview-banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer.withValues(alpha: 0.35),
                        border: Border.all(color: scheme.tertiary),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.construction_outlined, size: 18, color: scheme.tertiary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'UX preview: this reads your file, but Import adds nothing yet (EP-016).',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // What the file holds.
                    Container(
                      key: const Key('import-summary'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconTheme.merge(
                            data: IconThemeData(color: scheme.primary),
                            child: const ConsultationImportIcon(),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.displayTitle, style: theme.textTheme.titleMedium),
                                const SizedBox(height: 2),
                                Text(widget.file, key: const Key('import-file'), style: muted),
                                const SizedBox(height: 2),
                                Text(
                                  key: const Key('import-shared-by'),
                                  [
                                    'Shared by ${_s.sharedByName.isEmpty ? 'an Alembra user' : _s.sharedByName}'
                                        '${_s.sharedByEmail.isEmpty ? '' : ' (${_s.sharedByEmail})'}',
                                    if (_s.sharedAt case final at?) _day(at.toLocal()),
                                  ].join(' · '),
                                  style: muted,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  key: const Key('import-holds'),
                                  [
                                    _plural(all, 'turn'),
                                    if (partial) 'their ${_numbers(_s.turnNumbers)}',
                                    '${_plural(_s.responses, 'response')} from ${_plural(_s.modelNames.length, 'model')}',
                                  ].join(' · '),
                                  style: muted,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    heading('Import as'),
                    TextField(
                      key: const Key('import-name'),
                      controller: _name,
                      autofocus: true,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        border: const OutlineInputBorder(),
                        hintText: 'Consultation name',
                        errorText: _trimmed.isEmpty ? 'Give the consultation a name.' : null,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('The name of your imported consultation.', style: muted),
                    heading('Roster model names'),
                    if (_s.blind)
                      Text(
                        key: const Key('import-model-names-detail'),
                        'This file was shared blind: its models are named '
                        '${_s.modelNames.isEmpty ? 'Blind contribution - A, B, C…' : _s.modelNames.join(', ')}. '
                        'The real names are not in the file.',
                        style: muted,
                      )
                    else ...[
                      SegmentedButton<bool>(
                        key: const Key('import-model-names'),
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Keep names'),
                            icon: Icon(Icons.visibility_outlined, size: 16),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Make blind'),
                            icon: Icon(Icons.visibility_off_outlined, size: 16),
                          ),
                        ],
                        selected: {_blind},
                        onSelectionChanged: _responses ? (v) => setState(() => _blind = v.first) : null,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        key: const Key('import-model-names-detail'),
                        _blind
                            ? 'Each model gets a synthesized name, and the real names are not kept: '
                                  '${_shownModels.join(', ')}.'
                            : 'The consultation shows the models by name: ${_shownModels.join(', ')}.',
                        style: muted,
                      ),
                    ],
                    heading('Include'),
                    include(
                      'prompts',
                      'Prompts and attached files',
                      'Every turn\'s prompt is always included.',
                      value: true,
                    ),
                    include(
                      'responses',
                      'Model responses',
                      _s.responses == 0 ? 'Not in this file.' : '${_plural(_s.responses, 'response')}.',
                      value: _responses && _s.responses > 0,
                      onChanged: _s.responses == 0 ? null : (v) => _responses = v,
                    ),
                    include(
                      'distillations',
                      'Distillations',
                      _s.distillations == 0 ? 'Not in this file.' : '${_plural(_s.distillations, 'Distillation')}.',
                      value: _distillations && _s.distillations > 0,
                      onChanged: _s.distillations == 0 ? null : (v) => _distillations = v,
                    ),
                    include(
                      'refinements',
                      'Refinements',
                      _s.refinements == 0
                          ? 'Not in this file.'
                          : '${_plural(_s.refinements, 'Refinement')}, with the Contribution Record.',
                      value: _refinements && _s.refinements > 0,
                      onChanged: _s.refinements == 0 ? null : (v) => _refinements = v,
                    ),
                    include(
                      'tags',
                      'Tags',
                      _s.tags.isEmpty ? 'Not in this file.' : _s.tags.join(', '),
                      value: _tags && _s.tags.isNotEmpty,
                      onChanged: _s.tags.isEmpty ? null : (v) => _tags = v,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Once imported, the consultation is yours, marked as imported from '
                      '${_s.sharedByName.isEmpty ? 'its sharer' : _s.sharedByName}: continue it with your own '
                      'models, change its tags, and train your models on it.',
                      style: muted,
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const Key('import-confirm'),
                    icon: const ConsultationImportIcon(size: 18),
                    label: const Text('Import'),
                    onPressed: _trimmed.isEmpty ? null : _import,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A titled list of points in a [PlannedFeatureDialog]. `**bold**` spans in a
/// point are shown in bold, and `` `code` `` spans in a monospace font.
class PlannedSection {
  const PlannedSection(this.heading, this.points);

  final String heading;
  final List<String> points;
}

/// A dialog for a feature that is planned but not yet built: it says so, and
/// explains what the feature is for.
class PlannedFeatureDialog extends StatelessWidget {
  const PlannedFeatureDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.intro,
    required this.sections,
    this.epic = 'EP-016',
    this.question = 'Q46',
  });

  final String title;

  /// Shown beside the introduction, at 28 px in the primary color.
  final Widget icon;
  final String intro;
  final List<PlannedSection> sections;

  /// The roadmap epic that will build it.
  final String epic;

  /// The open question that holds its undecided details.
  final String question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: title,
              actions: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      key: const Key('not-yet-implemented'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.tertiaryContainer.withValues(alpha: 0.35),
                        border: Border.all(color: scheme.tertiary),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.construction_outlined, color: scheme.tertiary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Not yet implemented. This is planned for a coming release ($epic on the roadmap); '
                              'here is what it will do.',
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                          const SizedBox(width: 8),
                          OpenQuestionBadge(question, tooltip: 'Details still to decide: $question'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconTheme.merge(
                          data: IconThemeData(size: 28, color: scheme.primary),
                          child: icon,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Text(intro, style: theme.textTheme.bodyLarge)),
                      ],
                    ),
                    for (final s in sections) ...[
                      const SizedBox(height: 18),
                      Text(s.heading, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      for (final p in s.points)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(padding: EdgeInsets.only(top: 1), child: Text('•  ')),
                              Expanded(child: Text.rich(_rich(p, theme))),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  key: const Key('planned-close'),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Splits [text] into plain, `**bold**` and `` `code` `` spans.
  static TextSpan _rich(String text, ThemeData theme) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(r'\*\*(.+?)\*\*|`(.+?)`');
    var at = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(
        m.group(1) != null
            ? TextSpan(
                text: m.group(1),
                style: const TextStyle(fontWeight: FontWeight.w600),
              )
            : TextSpan(
                text: m.group(2),
                style: const TextStyle(fontFamily: 'monospace'),
              ),
      );
      at = m.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: theme.textTheme.bodyMedium, children: spans);
  }
}

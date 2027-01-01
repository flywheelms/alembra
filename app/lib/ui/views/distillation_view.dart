import '../brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../keymap/keymap.dart';
import '../../state/app_state.dart';
import '../links.dart';
import '../widgets/common.dart';
import '../help/core_help.dart';

/// The Distillation Configuration view (D70; the specification's § 1.0):
/// Panel 2 shows the configuration's version and a row for each section,
/// Panel 3 edits the selected section.

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Such as *30Dec2026*.
String _day(DateTime t) => '${t.day}${_months[t.month - 1]}${t.year}';

// ── Panel 2: the version and the sections ──────────────────────────────────

class DistillationList extends StatefulWidget {
  const DistillationList({super.key});

  /// The rows' focus node while the view is shown: focusing Panel 2 from the
  /// keyboard lands on it, so the arrow keys work at once.
  static FocusNode? get listFocus => _DistillationListState._shown?._listFocus;

  @override
  State<DistillationList> createState() => _DistillationListState();
}

class _DistillationListState extends State<DistillationList> {
  static _DistillationListState? _shown;

  /// Takes Up and Down: they move the focus through C1–C9 and *Assembled
  /// prompt*, and Panel 3 follows. The focused row is the selected one.
  final _listFocus = FocusNode(debugLabel: 'distillation-list');

  final _rowKeys = <String, GlobalKey>{};

  GlobalKey _rowKey(String row) => _rowKeys.putIfAbsent(row, GlobalKey.new);

  @override
  void initState() {
    super.initState();
    _shown = this;
  }

  @override
  void dispose() {
    if (_shown == this) _shown = null;
    _listFocus.dispose();
    super.dispose();
  }

  /// The rows in order: each section's name, then `assembled`.
  static final _rows = [for (final s in DistillationSection.values) s.name, 'assembled'];

  static String _selectedRow(AppState state) =>
      state.assembledPromptOpen ? 'assembled' : state.distillationSection.name;

  KeyEventResult _onKey(KeyEvent event, AppState state) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed || keys.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final i = _rows.indexOf(_selectedRow(state));
    final int to;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        to = i - 1;
      case LogicalKeyboardKey.arrowDown:
        to = i + 1;
      default:
        return KeyEventResult.ignored;
    }
    if (to < 0 || to >= _rows.length) return KeyEventResult.handled;
    _open(state, _rows[to]);
    // Scrolls just enough to show the row: down to its end, up to its start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _rowKeys[_rows[to]]?.currentContext;
      if (context == null || !context.mounted) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: to > i
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
    return KeyEventResult.handled;
  }

  static void _open(AppState state, String row) => row == 'assembled'
      ? state.openAssembledPrompt()
      : state.selectDistillationSection(DistillationSection.values.byName(row));

  /// A click opens the row and puts the keyboard focus on it.
  void _click(AppState state, String row) {
    _open(state, row);
    _listFocus.requestFocus();
  }

  /// The keyboard focus ring, on the selected row while the rows have focus.
  BoxDecoration? _ring(AppState state, String row) => _listFocus.hasFocus && row == _selectedRow(state)
      ? BoxDecoration(border: Border.all(color: Theme.of(context).colorScheme.primary))
      : null;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final unsaved = state.unsavedDistillationSections;
    final shown = state.distillationShownVersion;
    return Column(
      children: [
        PanelHeader(
          title: 'Distillation Configuration',
          subtitle: 'How the Distillation Model writes',
          actions: [
            Tooltip(
              message: 'Import a configuration file as a new custom version',
              child: TextButton(
                key: const Key('distillation-import'),
                style: _headerButton,
                onPressed: () => _importDistillation(context),
                child: const Text('Import'),
              ),
            ),
            Tooltip(
              message: shown.isStandard
                  ? 'Export a custom version to share it; standard versions come with Alembra'
                  : 'Export ${shown.label} to a file, to share it',
              child: TextButton(
                key: const Key('distillation-export'),
                style: _headerButton,
                onPressed: shown.isStandard ? null : () => _exportDistillation(context, shown),
                child: const Text('Export'),
              ),
            ),
          ],
          help: distillationConfigurationHelp(state.keymap),
        ),
        Expanded(
          child: ListView(
            children: [
              const _DefaultPicker(),
              const Divider(height: 1),
              const _VersionBlock(),
              Focus(
                key: const Key('distillation-list-focus'),
                focusNode: _listFocus,
                onFocusChange: (_) => setState(() {}),
                onKeyEvent: (_, event) => _onKey(event, state),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final group in DistillationGroup.values) ...[
                      _GroupHeader(group.label),
                      for (final s in DistillationSection.values.where((s) => s.group == group))
                        Container(
                          key: _rowKey(s.name),
                          decoration: _ring(state, s.name),
                          child: _SectionRow(
                            section: s,
                            unsaved: unsaved.contains(s),
                            onTap: () => _click(state, s.name),
                          ),
                        ),
                    ],
                    const Divider(height: 16),
                    Container(
                      key: _rowKey('assembled'),
                      decoration: _ring(state, 'assembled'),
                      child: ListTile(
                        key: const Key('distillation-row-assembled'),
                        dense: true,
                        selected: state.assembledPromptOpen,
                        leading: const Icon(Icons.receipt_long_outlined, size: 18),
                        title: const Text('Assembled prompt'),
                        subtitle: const Text('What the model is sent, for the selected turn'),
                        onTap: () => _click(state, 'assembled'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Saves the draft as a new custom version, or says why it cannot be saved.
Future<void> saveDistillation(BuildContext context) async {
  final state = AppScope.of(context);
  final error = await state.saveDistillation();
  if (!context.mounted) return;
  showMockSnack(
    context,
    error ??
        'Saved ${state.distillationShownVersion.describedAs}. '
            'To use it for new turns, pick it in Default for new turns.',
  );
}

class _VersionBlock extends StatelessWidget {
  const _VersionBlock();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final config = state.distillationConfig;
    final current = config.current;
    final shown = state.distillationShownVersion;
    final unsaved = state.unsavedDistillationSections.length;
    final problem = state.distillationSaveProblem;
    final newer = config.newerStandard;
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    List<DropdownMenuItem<String?>> versionItems(String keyPrefix, {String? skip}) => [
      for (final v in [...config.customs.reversed, ...config.standards.reversed])
        if (v.id != skip)
          DropdownMenuItem(
            key: ValueKey('$keyPrefix-${v.id}'),
            value: v.id,
            child: Text(v.describedAs, overflow: TextOverflow.ellipsis),
          ),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        border: Border.all(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _KindBadge(standard: shown.isStandard),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  shown.label,
                  key: const Key('distillation-version-label'),
                  style: theme.textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!shown.isStandard)
                IconButton(
                  key: const Key('distillation-version-rename'),
                  tooltip: 'Rename',
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                  onPressed: () => _renameDistillation(context, shown),
                ),
            ],
          ),
          // Where the version comes from: Alembra, or the version it was edited from.
          if (shown.isStandard)
            Text('Comes with Alembra', key: const Key('distillation-version-origin'), style: muted)
          else if (shown.basedOn case final from?)
            Text(
              'From ${distillationVersionTitle(from) ?? from}',
              key: const Key('distillation-version-origin'),
              style: muted,
            ),
          if (!shown.isStandard)
            Text('Saved ${_day(shown.savedAt)}', key: const Key('distillation-version-saved'), style: muted),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('Version', style: muted),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String?>(
                  key: const Key('distillation-version-picker'),
                  isExpanded: true,
                  isDense: true,
                  value: shown.id,
                  items: versionItems('distillation-version'),
                  onChanged: (id) => _changeShownVersion(context, id),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text('Compare', style: muted),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButton<String?>(
                  key: const Key('distillation-compare'),
                  isExpanded: true,
                  isDense: true,
                  value: state.comparedDistillationVersion,
                  hint: const Text('With another version…'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Not comparing')),
                    ...versionItems('distillation-compare', skip: config.draft == null ? shown.id : null),
                  ],
                  onChanged: state.compareDistillationWith,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (newer != null && shown.id == current.id)
            Padding(
              key: const Key('distillation-newer-standard'),
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  Text(
                    '${newer.label} is available; ${current.label} comes from '
                    '${config.standardOf(current)?.label ?? 'an older version'}.',
                    style: muted,
                  ),
                  TextButton(
                    key: const Key('distillation-compare-newer'),
                    onPressed: () => state.compareDistillationWith(newer.id),
                    child: const Text('Compare'),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              shown.isStandard
                  ? 'Standard configurations are read-only.\nEdit the configuration to create a new configuration.'
                  : 'Save keeps your edits as the next custom version.',
              key: const Key('distillation-version-help'),
              style: muted,
            ),
          ),
          if (unsaved > 0)
            Text(
              'Unsaved changes in ${countOf(unsaved, 'section')}',
              key: const Key('distillation-unsaved'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
            ),
          // Save lives here, where the changes are counted, not in the header.
          if (unsaved > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Tooltip(
                    message: state.keymap.hint('Save as a new custom version', AppShortcut.saveDistillation),
                    child: FilledButton.icon(
                      key: const Key('distillation-save-button'),
                      onPressed: problem == null ? () => saveDistillation(context) : null,
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text('Save as Custom ${config.nextCustomNumber}'),
                    ),
                  ),
                  Tooltip(
                    message: 'Discard unsaved edits in $unsaved ${unsaved == 1 ? 'section' : 'sections'}; asks first',
                    child: TextButton.icon(
                      key: const Key('distillation-discard-button'),
                      onPressed: () => _confirmDiscard(context, unsaved),
                      icon: const Icon(Icons.undo, size: 16),
                      label: const Text('Discard changes'),
                    ),
                  ),
                ],
              ),
            ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(padding: EdgeInsets.only(top: 2), child: SolidTriangle(size: 12)),
                  const SizedBox(width: 6),
                  Expanded(child: Text(problem, style: theme.textTheme.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The version new turns use, at the top of Panel 2 where it is always seen,
/// and changed in one pick: *Standard (latest)*, which follows each new
/// standard version, or any other version. Below it, the version block edits.
class _DefaultPicker extends StatelessWidget {
  const _DefaultPicker();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final config = state.distillationConfig;
    final latest = config.latestStandard;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'DEFAULT FOR NEW TURNS',
            style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8, color: theme.colorScheme.onSurfaceVariant),
          ),
          DropdownButton<String?>(
            key: const Key('distillation-default-picker'),
            isExpanded: true,
            // A version pinned to the latest standard shows as Standard (latest).
            value: config.pinned == latest.id ? null : config.pinned,
            style: theme.textTheme.titleSmall,
            items: [
              DropdownMenuItem(
                key: const ValueKey('distillation-default-latest'),
                value: null,
                child: Text('Standard (latest) · ${latest.id}', overflow: TextOverflow.ellipsis),
              ),
              for (final v in [...config.customs.reversed, ...config.standards.reversed])
                if (v.id != latest.id)
                  DropdownMenuItem(
                    key: ValueKey('distillation-default-${v.id}'),
                    value: v.id,
                    child: Text(v.describedAs, overflow: TextOverflow.ellipsis),
                  ),
            ],
            onChanged: (id) => _changeDefault(context, id),
          ),
        ],
      ),
    );
  }
}

/// Makes [id] the default for new turns, or *Standard (latest)* when null.
/// Unsaved changes keep the version they edit.
Future<void> _changeDefault(BuildContext context, String? id) async {
  final state = AppScope.of(context);
  if (id == state.distillationConfig.pinned) return;
  await state.useDistillationVersion(id);
}

/// Shows version [id] to read and edit. Unsaved changes to the version shown
/// are discarded, after asking.
Future<void> _changeShownVersion(BuildContext context, String? id) async {
  final state = AppScope.of(context);
  if (id == null || id == state.distillationShownVersion.id) return;
  final unsaved = state.unsavedDistillationSections.length;
  if (unsaved > 0) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Open ${distillationVersionTitle(id)}?'),
        content: Text(
          'The unsaved changes in ${countOf(unsaved, 'section')} are lost. Save them first to keep them as a custom version.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
          FilledButton(
            key: const Key('distillation-version-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard and open'),
          ),
        ],
      ),
    );
    if (ok != true) return;
  }
  state.viewDistillationVersion(id);
}

/// Labeled buttons small enough for Panel 2's header.
final _headerButton = TextButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 8),
  minimumSize: const Size(0, 32),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
);

/// Saves version [v] as a file another Alembra user can import (D108).
/// Asks for the name to export it as first.
Future<void> _exportDistillation(BuildContext context, DistillationVersion v) async {
  final messenger = ScaffoldMessenger.of(context);
  final config = AppScope.of(context).distillationConfig;
  final account = AppScope.of(context).account;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      key: const Key('distillation-export-dialog'),
      title: 'Export ${v.label}',
      label: 'Export as',
      initial: v.name ?? 'custom-${v.number}',
      confirm: 'Export',
      preview: (name) => 'Downloads ${distillationExportFileName(name)}',
    ),
  );
  if (name == null) return;
  final where = await textFileSaver(
    distillationExportFileName(name),
    config.exportFile(
      v,
      name: name,
      sharedByName: account?.displayName,
      sharedByEmail: account?.email,
      at: DateTime.now(),
    ),
  );
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(where == null ? 'Could not save the file.' : 'Exported ${v.label} to $where.')),
    );
}

/// Asks for a new name for custom version [v]; names are unique among
/// custom versions.
Future<void> _renameDistillation(BuildContext context, DistillationVersion v) async {
  final state = AppScope.of(context);
  final title = distillationVersionTitle(v.id)!;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      key: const Key('distillation-rename-dialog'),
      title: 'Rename $title',
      label: 'Name',
      initial: v.name ?? 'custom-${v.number}',
      confirm: 'Rename',
      taken: (name) => state.distillationConfig.customNameTaken(name, except: v.id)
          ? 'A custom version is already named $name.'
          : null,
      preview: (name) => 'Shown as $title · $name',
    ),
  );
  if (name != null) await state.renameDistillationVersion(v.id, name);
}

/// Asks for the name a configuration is exported, imported or renamed as: letters,
/// digits or dashes, at least three. A name [taken] says is in use turns the
/// field red. The confirm button stays disabled until the name is valid.
class _NameDialog extends StatefulWidget {
  const _NameDialog({
    super.key,
    required this.title,
    required this.label,
    required this.initial,
    required this.confirm,
    this.taken,
    this.preview,
    this.warning,
    this.about = const [],
  });

  final String title;
  final String label;
  final String initial;
  final String confirm;

  /// Why [name] is already in use, or null when it is free.
  final String? Function(String name)? taken;

  /// A line under the field for a valid name, such as the file it downloads.
  final String Function(String name)? preview;

  final String? warning;

  /// Lines above the field, such as the file and who shared it, each with
  /// its key.
  final List<(Key, String)> about;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _text => _name.text;

  String? get _error {
    if (!isDistillationExportName(_text)) {
      return _text.isEmpty ? null : 'Use letters, numbers and dashes; at least 3.';
    }
    return widget.taken?.call(_text);
  }

  bool get _valid => isDistillationExportName(_text) && widget.taken?.call(_text) == null;

  void _submit() {
    if (_valid) Navigator.pop(context, _text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (key, line) in widget.about)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line, key: key, style: theme.textTheme.bodySmall),
              ),
            if (widget.about.isNotEmpty) const SizedBox(height: 8),
            TextField(
              key: const Key('distillation-name-field'),
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.label,
                helperText: 'Letters, numbers and dashes; at least 3.',
                errorText: _error,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 12),
            Text(
              _valid ? widget.preview?.call(_text) ?? '' : '',
              key: const Key('distillation-name-preview'),
              style: theme.textTheme.bodySmall,
            ),
            if (widget.warning case final w?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(w, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('distillation-name-confirm'),
          onPressed: _valid ? _submit : null,
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}

/// Picks a configuration file and imports it as a new custom version (D108).
Future<void> _importDistillation(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final state = AppScope.of(context);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  final ({String name, String text})? file;
  try {
    file = await configurationFilePicker();
  } on FormatException catch (e) {
    if (context.mounted) await _importProblem(context, title: "This file can't be imported", message: e.message);
    return;
  }
  if (file == null || !context.mounted) return;
  final config = state.distillationConfig;
  final DistillationImport read;
  try {
    read = config.readImport(file.text);
  } on FormatException catch (e) {
    await _importProblem(
      context,
      title: e is DistillationImportException ? e.problem.title : "This file can't be imported",
      file: file.name,
      message: e.message,
    );
    return;
  }
  if (!context.mounted) return;
  if (read.existing case final same?) {
    await _importProblem(
      context,
      title: DistillationImportProblem.duplicate.title,
      file: file.name,
      message:
          'The contents of this file are identical to your ${same.describedAs}, so it was not imported again. '
          'Every section and setting is the same; only the export name is different in this import.',
      open: same,
    );
    return;
  }
  if (!context.mounted) return;
  final unsaved = state.unsavedDistillationSections.length;
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _NameDialog(
      key: const Key('distillation-import-dialog'),
      title: 'Import a configuration',
      label: 'Import as',
      initial: distillationNameFrom(read.exportedAs),
      confirm: 'Import',
      taken: (name) => config.customNameTaken(name) ? 'A custom version is already named $name.' : null,
      preview: (name) => 'Adds Custom ${config.nextCustomNumber} · $name',
      about: [
        (const Key('distillation-import-from-file'), file!.name),
        if (read.sharedByName != null || read.sharedByEmail != null)
          (
            const Key('distillation-import-shared-by'),
            [
              'Shared by ${read.sharedByName ?? read.sharedByEmail}'
                  '${read.sharedByName != null && read.sharedByEmail != null ? ' (${read.sharedByEmail})' : ''}',
              if (read.sharedAt case final at?) _day(at.toLocal()),
            ].join(' · '),
          ),
      ],
      warning: unsaved == 0
          ? null
          : 'Importing opens it: the unsaved changes in ${countOf(unsaved, 'section')} are discarded.',
    ),
  );
  if (name == null) return;
  final v = await state.addDistillationImport(read, name);
  say('Imported as ${v.describedAs}.');
}

/// Says, in a dialog, why [file] cannot be imported. With [open], the
/// version it duplicates, the dialog offers to open that version.
Future<void> _importProblem(
  BuildContext context, {
  required String title,
  required String message,
  String? file,
  DistillationVersion? open,
}) async {
  final openIt = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('distillation-import-problem'),
      icon: const SolidTriangle(size: 80, color: AlembraColors.red),
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (file != null) ...[
              Text(file, key: const Key('distillation-import-file'), style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
            ],
            Text(message, key: const Key('distillation-import-message')),
          ],
        ),
      ),
      actions: [
        if (open != null)
          TextButton(
            key: const Key('distillation-import-open'),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Open ${open.label}'),
          ),
        FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('OK')),
      ],
    ),
  );
  if (openIt == true && open != null && context.mounted) await _changeShownVersion(context, open.id);
}

/// Asks before discarding the unsaved changes in [sections] sections.
Future<void> _confirmDiscard(BuildContext context, int sections) async {
  final state = AppScope.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Discard your changes?'),
      content: Text('The unsaved changes in ${countOf(sections, 'section')} are lost.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep editing')),
        FilledButton(
          key: const Key('distillation-discard-confirm'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  if (ok == true) state.discardDistillationDraft();
}

/// Tells a standard version (comes with Alembra) from a custom one (yours)
/// at a glance (D106).
class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.standard});

  final bool standard;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = standard ? scheme.secondary : scheme.primary;
    return Tooltip(
      message: standard ? 'Comes with Alembra: read-only' : 'Yours: saved from your edits',
      child: Container(
        key: Key(standard ? 'distillation-kind-standard' : 'distillation-kind-custom'),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          standard ? 'STANDARD' : 'CUSTOM',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, letterSpacing: 0.6),
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
      child: Text(
        label.toUpperCase(),
        style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8, color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({required this.section, required this.unsaved, required this.onTap});

  final DistillationSection section;
  final bool unsaved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final shown = state.distillationShown;
    final compared = state.comparedDistillation;
    final String status;
    if (compared != null) {
      status = shown.sameSection(compared, section)
          ? 'Same as ${distillationVersionTitle(state.comparedDistillationVersion)}'
          : 'Changed since ${distillationVersionTitle(state.comparedDistillationVersion)}';
    } else {
      status = shown.sameSection(DistillationContent(), section) ? 'Default' : 'Customized';
    }
    final problem = shown.problemIn(section);
    // The whole row says what its number means.
    return Tooltip(
      key: ValueKey('distillation-number-${section.name}'),
      message: section.numberMeaning,
      waitDuration: const Duration(milliseconds: 400),
      child: ListTile(
        key: ValueKey('distillation-row-${section.name}'),
        dense: true,
        selected: !state.assembledPromptOpen && state.distillationSection == section,
        leading: SizedBox(
          width: 26,
          child: Text(section.number, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
        ),
        title: Text(section.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Text(status),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (problem != null)
              Tooltip(
                message: problem,
                child: SolidTriangle(key: ValueKey('distillation-problem-${section.name}'), size: 12),
              ),
            if (unsaved)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: 'Unsaved changes',
                  child: Icon(
                    Icons.circle,
                    key: ValueKey('distillation-unsaved-${section.name}'),
                    size: 8,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}

// ── Panel 3: the section editor ────────────────────────────────────────────

class DistillationDetail extends StatelessWidget {
  const DistillationDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.assembledPromptOpen) return const _AssembledPrompt();
    final s = state.distillationSection;
    final shown = state.distillationShown;
    final theme = Theme.of(context);
    final compared = state.comparedDistillation;
    final problem = shown.problemIn(s);
    return Column(
      key: ValueKey('distillation-editor-${s.name}'),
      children: [
        PanelHeader(
          title: s.label,
          titleWidget: Tooltip(
            key: const Key('distillation-editor-number'),
            message: s.numberMeaning,
            child: Text(
              s.label.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w600),
            ),
          ),
          subtitle: state.distillationShownVersion.label,
          actions: [
            Tooltip(
              message: 'Put back this section\'s default, as an unsaved edit you can still discard',
              child: TextButton(
                key: const Key('distillation-reset-section'),
                onPressed: shown.sameSection(DistillationContent(), s)
                    ? null
                    : () => state.editDistillation((c) => c.resetSection(s)),
                child: const Text('Reset section to default'),
              ),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: const Key('distillation-purpose'),
                  tilePadding: EdgeInsets.zero,
                  title: Text('Purpose', style: theme.textTheme.titleSmall),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.purpose),
                    const SizedBox(height: 6),
                    Text('Prevents: ${s.prevents}', style: theme.textTheme.bodySmall),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      const SolidTriangle(size: 12),
                      const SizedBox(width: 6),
                      Expanded(child: Text(problem)),
                    ],
                  ),
                ),
              switch (s) {
                DistillationSection.profile => _ProfileEditor(content: shown, readOnly: false),
                DistillationSection.runtime => _RuntimeEditor(content: shown, readOnly: false),
                _ => _PromptSectionEditor(
                  key: ValueKey('${s.name}-${state.distillationShownVersion.id}'),
                  section: s,
                  content: shown,
                  compared: compared,
                  comparedLabel: state.comparedDistillationVersion,
                  readOnly: false,
                ),
              },
            ],
          ),
        ),
      ],
    );
  }
}

class _PromptSectionEditor extends StatefulWidget {
  const _PromptSectionEditor({
    super.key,
    required this.section,
    required this.content,
    required this.readOnly,
    this.compared,
    this.comparedLabel,
  });

  final DistillationSection section;
  final DistillationContent content;
  final DistillationContent? compared;
  final String? comparedLabel;
  final bool readOnly;

  @override
  State<_PromptSectionEditor> createState() => _PromptSectionEditorState();
}

class _PromptSectionEditorState extends State<_PromptSectionEditor> {
  late final TextEditingController _text = TextEditingController(text: _source);

  String get _source => widget.content.texts[widget.section] ?? '';

  @override
  void didUpdateWidget(_PromptSectionEditor old) {
    super.didUpdateWidget(old);
    // A reset or a discard changes the text from outside the editor.
    if (_source != _text.text) _text.value = TextEditingValue(text: _source);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final s = widget.section;
    final mono = theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', height: 1.45);
    final editor = TextField(
      key: const Key('distillation-section-text'),
      controller: _text,
      readOnly: widget.readOnly,
      minLines: 16,
      maxLines: null,
      style: mono,
      decoration: InputDecoration(
        border: const OutlineInputBorder(),
        isDense: true,
        labelText: widget.readOnly ? 'Markdown (read-only)' : 'Markdown',
      ),
      onChanged: (v) => state.editDistillation((c) => c.texts[s] = v),
    );
    final compared = widget.compared;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s == DistillationSection.verification) ...[
          _EnumPicker<VerificationMode>(
            key: const Key('distillation-verification-mode'),
            label: 'Verification mode',
            value: widget.content.verificationMode,
            values: VerificationMode.values,
            labelOf: (m) => m.label,
            enabledOf: (m) => m.available,
            note: 'Grounding and tools come with Long-Term Memory and the cloud Gateway; never under Offline Lock.',
            onChanged: widget.readOnly ? null : (m) => state.editDistillation((c) => c.verificationMode = m),
          ),
          const SizedBox(height: 12),
        ],
        if (s == DistillationSection.inputContract) ...[
          _EnumPicker<OverflowPolicy>(
            key: const Key('distillation-overflow'),
            label: 'When the input is too long for the model',
            value: widget.content.overflow,
            values: OverflowPolicy.values,
            labelOf: (o) => o.label,
            enabledOf: (o) => o.available,
            note: 'Blind labels and isolation of the responses are always on.',
            onChanged: widget.readOnly ? null : (o) => state.editDistillation((c) => c.overflow = o),
          ),
          const SizedBox(height: 12),
        ],
        if (compared == null)
          editor
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      distillationVersionTitle(widget.comparedLabel) ?? 'Version ${widget.comparedLabel}',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    Container(
                      key: const Key('distillation-compared-text'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.dividerColor),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: SelectableText(compared.texts[s] ?? '', style: mono),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.readOnly
                          ? distillationVersionTitle(state.viewedDistillationVersion) ?? 'Version'
                          : 'This version',
                      style: theme.textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    editor,
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _EnumPicker<T> extends StatelessWidget {
  const _EnumPicker({
    super.key,
    required this.label,
    required this.value,
    required this.values,
    required this.labelOf,
    required this.enabledOf,
    required this.onChanged,
    this.note,
  });

  final String label;
  final T value;
  final List<T> values;
  final String Function(T) labelOf;
  final bool Function(T) enabledOf;
  final ValueChanged<T>? onChanged;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelLarge),
        DropdownButton<T>(
          value: value,
          isDense: true,
          items: [
            for (final v in values)
              DropdownMenuItem(
                value: v,
                enabled: enabledOf(v),
                child: Text(enabledOf(v) ? labelOf(v) : '${labelOf(v)} (planned)'),
              ),
          ],
          onChanged: onChanged == null ? null : (v) => v == null ? null : onChanged!(v),
        ),
        if (note != null) Text(note!, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _ProfileEditor extends StatelessWidget {
  const _ProfileEditor({required this.content, required this.readOnly});

  final DistillationContent content;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final config = state.distillationConfig;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SyncedField(
          key: ValueKey('distillation-name-${state.viewedDistillationVersion}'),
          fieldKey: const Key('distillation-name'),
          label: 'Name',
          text: content.name,
          readOnly: readOnly,
          onChanged: (v) => state.editDistillation((c) => c.name = v),
        ),
        const SizedBox(height: 12),
        _SyncedField(
          key: ValueKey('distillation-description-${state.viewedDistillationVersion}'),
          fieldKey: const Key('distillation-description'),
          label: 'Description',
          text: content.description,
          readOnly: readOnly,
          maxLines: 3,
          onChanged: (v) => state.editDistillation((c) => c.description = v),
        ),
        const SizedBox(height: 16),
        InfoRow(
          'In use',
          config.followsLatestStandard ? 'Standard (latest) · ${config.current.id}' : config.current.describedAs,
        ),
        InfoRow('Standard versions', '${config.standards.length}: come with Alembra, read-only, numbered 1.0, 1.1, …'),
        InfoRow('Custom versions', '${config.customs.length}: yours, numbered Custom 1, 2, …; every one is kept'),
        const InfoRow('Versioning', 'Save keeps your edits as the next custom version, which new turns then use'),
        const InfoRow('Applies to', 'Whichever model distills a turn; each turn records the version it used'),
      ],
    );
  }
}

class _SyncedField extends StatefulWidget {
  const _SyncedField({
    super.key,
    required this.fieldKey,
    required this.label,
    required this.text,
    required this.readOnly,
    required this.onChanged,
    this.maxLines = 1,
  });

  final Key fieldKey;
  final String label;
  final String text;
  final bool readOnly;
  final int maxLines;
  final ValueChanged<String> onChanged;

  @override
  State<_SyncedField> createState() => _SyncedFieldState();
}

class _SyncedFieldState extends State<_SyncedField> {
  late final TextEditingController _c = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(_SyncedField old) {
    super.didUpdateWidget(old);
    if (widget.text != _c.text) _c.value = TextEditingValue(text: widget.text);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: widget.fieldKey,
    controller: _c,
    readOnly: widget.readOnly,
    maxLines: widget.maxLines,
    decoration: InputDecoration(labelText: widget.label, border: const OutlineInputBorder(), isDense: true),
    onChanged: widget.onChanged,
  );
}

class _RuntimeEditor extends StatelessWidget {
  const _RuntimeEditor({required this.content, required this.readOnly});

  final DistillationContent content;
  final bool readOnly;

  static const _budgets = [2048, 3072, 4096, 6144, 8192];
  static const _timeouts = [30, 60, 120, 180, 300, 600];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    void edit(void Function(DistillationContent c) f) => readOnly ? null : state.editDistillation(f);
    Widget slider(
      String label,
      double value,
      double min,
      double max,
      int divisions,
      String key,
      String help,
      void Function(double) set,
    ) => Row(
      children: [
        SizedBox(
          width: 150,
          child: Tooltip(
            message: help,
            child: Text(label, key: Key('$key-label')),
          ),
        ),
        Expanded(
          child: Slider(
            key: Key(key),
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: value.toStringAsFixed(2),
            onChanged: readOnly ? null : (v) => edit((c) => set((v * 100).round() / 100)),
          ),
        ),
        SizedBox(width: 40, child: Text(value.toStringAsFixed(2), textAlign: TextAlign.end)),
      ],
    );
    Widget choice<T>(
      String label,
      T value,
      List<T> values,
      String Function(T) show,
      String key,
      void Function(T) set,
    ) => Row(
      children: [
        SizedBox(width: 150, child: Text(label)),
        DropdownButton<T>(
          key: Key(key),
          value: value,
          isDense: true,
          items: [for (final v in values) DropdownMenuItem(value: v, child: Text(show(v)))],
          onChanged: readOnly ? null : (v) => v == null ? null : edit((c) => set(v)),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Applied to every Distillation', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        slider(
          'Temperature',
          content.temperature,
          0,
          1,
          20,
          'distillation-temperature',
          'Lower keeps the Distillation close to the responses; higher lets it vary its wording.',
          (v) {
            state.editDistillation((c) => c.temperature = v);
          },
        ),
        slider(
          'Top P',
          content.topP,
          0.1,
          1,
          18,
          'distillation-top-p',
          'The model picks only among the likeliest next words, whose chances add up to this share. Lower is more predictable.',
          (v) {
            state.editDistillation((c) => c.topP = v);
          },
        ),
        choice(
          'Output budget',
          _budgets.contains(content.maxOutputTokens) ? content.maxOutputTokens : 6144,
          _budgets,
          (v) => '$v tokens',
          'distillation-budget',
          (v) => state.editDistillation((c) => c.maxOutputTokens = v),
        ),
        choice(
          'Timeout',
          _timeouts.contains(content.timeoutSeconds) ? content.timeoutSeconds : 180,
          _timeouts,
          (v) => v < 120 ? '$v seconds' : '${v ~/ 60} minutes',
          'distillation-timeout',
          (v) => state.editDistillation((c) => c.timeoutSeconds = v),
        ),
        const SizedBox(height: 16),
        Text('Planned', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Row(
          children: [
            const SizedBox(width: 150, child: Text('Reasoning')),
            DropdownButton<ReasoningPolicy>(
              value: content.reasoning,
              isDense: true,
              items: [for (final r in ReasoningPolicy.values) DropdownMenuItem(value: r, child: Text(r.label))],
              onChanged: null,
            ),
          ],
        ),
        const SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Two-pass mode'),
          subtitle: Text('Audit first, then synthesize in a second call: recommended for 12B models'),
          value: false,
          onChanged: null,
        ),
        const SizedBox(height: 12),
        Text('Recommended by model tier', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        const InfoRow('OpenRouter Models', 'Temperature 0.15, output budget 8192 tokens'),
        const InfoRow('~24B on device', 'Temperature 0.15, output budget 4096–6144 tokens'),
        const InfoRow('~12B on device', 'Temperature 0.10–0.15, output budget 3072–4096 tokens; two passes'),
        const SizedBox(height: 8),
        Text(
          'Self-Judge: when the Distillation Model also answered the turn, the Distillation tab shows a Self-Judge '
          'badge.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _AssembledPrompt extends StatelessWidget {
  const _AssembledPrompt();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final request = state.assembledDistillationPrompt(state.distillationShown);
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace', height: 1.45);
    Widget block(String title, String text, String key) => Section(
      title: title,
      child: SelectableText(text, key: Key(key), style: mono),
    );
    return Column(
      key: const Key('distillation-assembled'),
      children: [
        PanelHeader(
          title: 'Assembled prompt',
          subtitle: state.selectedTurn == null ? 'A sample turn' : 'The selected turn',
        ),
        Expanded(
          child: DetailBody(
            children: [
              Text(
                'Temperature ${request.temperature.toStringAsFixed(2)} · top P ${request.topP.toStringAsFixed(2)} · '
                'output budget ${request.maxOutputTokens} tokens · about ${request.estimatedInputTokens} input tokens',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              block('System message', request.systemMessage, 'distillation-system-message'),
              block('User message', request.userMessage, 'distillation-user-message'),
            ],
          ),
        ),
      ],
    );
  }
}

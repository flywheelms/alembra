import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../keymap/keymap.dart';
import '../state/app_state.dart';
import 'widgets/common.dart';

export '../keymap/keymap.dart';

/// Appends the shortcut's current key to [text], as VS Code does in tooltips and
/// menus: `New conversation (Ctrl+N)`. Follows the user's own keys.
String keyHint(BuildContext context, String text, AppShortcut shortcut) =>
    AppScope.of(context).keymap.hint(text, shortcut);

/// Opens the Keyboard Shortcuts list (Settings > Keyboard shortcuts, `Ctrl+K Ctrl+S`).
Future<void> showKeyboardShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(state: AppScope.of(context), child: const KeyboardShortcutsDialog()),
);

class KeyboardShortcutsDialog extends StatefulWidget {
  const KeyboardShortcutsDialog({super.key});

  @override
  State<KeyboardShortcutsDialog> createState() => _KeyboardShortcutsDialogState();
}

class _KeyboardShortcutsDialogState extends State<KeyboardShortcutsDialog> {
  String _query = '';
  String? _notice;

  bool _matches(Keymap keymap, AppShortcut s) {
    final q = _query.toLowerCase();
    return q.isEmpty ||
        s.action.toLowerCase().contains(q) ||
        s.description.toLowerCase().contains(q) ||
        keymap.label(s).toLowerCase().contains(q) ||
        s.command.toLowerCase().contains(q) ||
        (s.vsCodeAction?.toLowerCase().contains(q) ?? false);
  }

  Future<void> _copyJson(Keymap keymap) async {
    await Clipboard.setData(ClipboardData(text: keymap.toVsCodeJson()));
    setState(() => _notice = 'Copied your changes as VS Code keybindings.json.');
  }

  Future<void> _import(AppState state) async {
    final result = await showDialog<KeybindingsImport>(context: context, builder: (_) => const _ImportDialog());
    if (result == null) return;
    await state.setKeymap(result.keymap);
    setState(() {
      _notice = [
        'Imported ${result.applied} keybinding(s).',
        if (result.ignoredCommands.isNotEmpty)
          'Skipped ${result.ignoredCommands.length} VS Code command(s) Alembra does not have.',
        if (result.unsupportedKeys.isNotEmpty) 'Skipped unsupported keys: ${result.unsupportedKeys.join(', ')}.',
      ].join(' ');
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keymap = state.keymap;
    final theme = Theme.of(context);
    final shown = AppShortcut.values.where((s) => _matches(keymap, s)).toList();
    final conflicted = keymap.conflicted;
    return Dialog(
      key: const Key('shortcuts-dialog'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820, maxHeight: 760),
        child: Column(
          children: [
            PanelHeader(
              title: 'Keyboard Shortcuts',
              subtitle: 'Standard VS Code keys for power users',
              actions: [
                IconButton(
                  key: const Key('import-keybindings'),
                  tooltip: 'Import VS Code keybindings.json',
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  onPressed: () => _import(state),
                ),
                IconButton(
                  tooltip: 'Copy your changes as VS Code keybindings.json',
                  icon: const Icon(Icons.copy_all_outlined, size: 18),
                  onPressed: keymap.overrides.isEmpty ? null : () => _copyJson(keymap),
                ),
                IconButton(
                  key: const Key('reset-all-keybindings'),
                  tooltip: 'Reset all shortcuts to the defaults',
                  icon: const Icon(Icons.restart_alt, size: 18),
                  onPressed: keymap.overrides.isEmpty ? null : () => state.setKeymap(Keymap.defaults),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search by action, key, or VS Code command',
                  prefixIcon: Icon(Icons.search, size: 18),
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Wrap(
                spacing: 16,
                children: [
                  _Legend(icon: Icons.code, text: 'Same key as VS Code', color: theme.colorScheme.primary),
                  _Legend(icon: Icons.edit, text: 'Changed by you', color: theme.colorScheme.secondary),
                  _Legend(icon: Icons.warning_amber, text: 'Key used twice', color: theme.colorScheme.error),
                  _Legend(
                    icon: Icons.public,
                    text: 'Your browser may take this key',
                    color: theme.colorScheme.tertiary,
                  ),
                ],
              ),
            ),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Text(_notice!, key: const Key('shortcuts-notice'), style: theme.textTheme.bodySmall),
              ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                key: const Key('shortcuts-list'),
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final category in ShortcutCategory.values)
                    if (shown.any((s) => s.category == category)) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: Text(
                          category.label.toUpperCase(),
                          style: theme.textTheme.labelMedium?.copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w600),
                        ),
                      ),
                      for (final s in shown.where((s) => s.category == category))
                        _ShortcutRow(s, keymap: keymap, conflicted: conflicted.contains(s)),
                    ],
                  if (shown.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No matching shortcuts')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.icon, required this.text, required this.color});

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color),
      const SizedBox(width: 4),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

enum _RowAction { change, add, remove, reset }

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow(this.shortcut, {required this.keymap, required this.conflicted});

  final AppShortcut shortcut;
  final Keymap keymap;
  final bool conflicted;

  Future<void> _run(BuildContext context, _RowAction action) async {
    final state = AppScope.of(context);
    final current = [for (final b in keymap.of(shortcut).nonNulls) b.vsCode];
    switch (action) {
      case _RowAction.change || _RowAction.add:
        final binding = await showKeyRecorder(context, shortcut);
        if (binding == null) return;
        final keys = action == _RowAction.change ? [binding.vsCode] : [...current, binding.vsCode];
        await state.setKeymap(state.keymap.withKeys(shortcut, keys.toSet().toList()));
      case _RowAction.remove:
        await state.setKeymap(keymap.withKeys(shortcut, const []));
      case _RowAction.reset:
        await state.setKeymap(keymap.withKeys(shortcut, shortcut.defaultKeys));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final bound = keymap.of(shortcut).nonNulls.toList();
    final customized = keymap.isCustomized(shortcut);
    final editable = !shortcut.indexed;
    return KeyedSubtree(
      key: Key('shortcut-${shortcut.name}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 230,
              child: bound.isEmpty
                  ? Text('Unassigned', style: muted?.copyWith(fontStyle: FontStyle.italic))
                  : shortcut.indexed && bound.length > 2
                  ? Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        KeyCaps(bound.first),
                        Text('…', style: muted),
                        KeyCaps(bound.last),
                      ],
                    )
                  : Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final (i, b) in bound.indexed) ...[if (i > 0) Text('or', style: muted), KeyCaps(b)],
                      ],
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(shortcut.action, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(shortcut.description, style: muted),
                  Text(
                    shortcut.vsCodeAction == null
                        ? 'Alembra command: ${shortcut.command}'
                        : 'VS Code: ${shortcut.vsCodeAction}',
                    style: muted?.copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
            SizedBox(
              width: 112,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (conflicted)
                    Tooltip(
                      message: 'Another shortcut uses the same key; your change wins.',
                      child: Icon(Icons.warning_amber, size: 16, color: theme.colorScheme.error),
                    ),
                  if (customized)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: 'Changed by you. Default: ${Keymap.defaults.label(shortcut)}',
                        child: Icon(Icons.edit, size: 16, color: theme.colorScheme.secondary),
                      ),
                    ),
                  if (shortcut.vsCodeAction != null && !customized)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: 'Same key as VS Code',
                        child: Icon(Icons.code, size: 16, color: theme.colorScheme.primary),
                      ),
                    ),
                  if (shortcut.browserMayCapture)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: 'In a browser tab, Chrome may take this key (Q22). Use the command palette instead.',
                        child: Icon(Icons.public, size: 16, color: theme.colorScheme.tertiary),
                      ),
                    ),
                  if (shortcut.desktopOnly)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Tooltip(
                        message: 'Desktop app only. In a browser, close the tab instead (Ctrl+W).',
                        child: Icon(Icons.desktop_windows_outlined, size: 16, color: theme.colorScheme.tertiary),
                      ),
                    ),
                  PopupMenuButton<_RowAction>(
                    key: Key('shortcut-menu-${shortcut.name}'),
                    tooltip: 'Change this shortcut',
                    icon: const Icon(Icons.more_vert, size: 18),
                    onSelected: (a) => _run(context, a),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: _RowAction.change,
                        enabled: editable,
                        child: const Text('Change keybinding…'),
                      ),
                      PopupMenuItem(value: _RowAction.add, enabled: editable, child: const Text('Add keybinding…')),
                      PopupMenuItem(
                        value: _RowAction.remove,
                        enabled: bound.isNotEmpty,
                        child: const Text('Remove keybinding'),
                      ),
                      PopupMenuItem(
                        value: _RowAction.reset,
                        enabled: customized,
                        child: const Text('Reset to default'),
                      ),
                    ],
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

/// Opens the key recorder for [shortcut] and returns the recorded key, or null.
Future<KeyBinding?> showKeyRecorder(BuildContext context, AppShortcut shortcut) => showDialog<KeyBinding>(
  context: context,
  builder: (_) => AppScope(
    state: AppScope.of(context),
    child: _KeyRecorder(shortcut: shortcut),
  ),
);

/// Records a key or two-key chord, as VS Code's "Press desired key combination
/// and then press Enter".
class _KeyRecorder extends StatefulWidget {
  const _KeyRecorder({required this.shortcut});

  final AppShortcut shortcut;

  @override
  State<_KeyRecorder> createState() => _KeyRecorderState();
}

class _KeyRecorderState extends State<_KeyRecorder> {
  final _strokes = <KeyStroke>[];

  KeyBinding? get _binding => _strokes.isEmpty ? null : KeyBinding(List.of(_strokes));

  /// Keys without Ctrl, Alt, or Super would steal typing, except function keys and Escape.
  bool get _typingSafe {
    if (_strokes.isEmpty) return false;
    final first = _strokes.first;
    if (first.hasModifier) return true;
    final name = first.vsCode;
    return name == 'escape' || RegExp(r'^f\d+$').hasMatch(name);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final stroke = KeyStroke.fromEvent(event);
    if (stroke == null) return KeyEventResult.handled;
    final plain = !stroke.hasModifier && !stroke.shift;
    if (plain && stroke.key == LogicalKeyboardKey.enter && _strokes.isNotEmpty) {
      if (_typingSafe) Navigator.pop(context, _binding);
      return KeyEventResult.handled;
    }
    // As in VS Code, Escape always cancels; Escape itself can be bound by import.
    if (plain && stroke.key == LogicalKeyboardKey.escape) {
      Navigator.pop(context);
      return KeyEventResult.handled;
    }
    setState(() {
      if (_strokes.length == 2) _strokes.clear();
      _strokes.add(stroke);
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keymap = AppScope.of(context).keymap;
    final binding = _binding;
    final others = binding == null ? const <AppShortcut>[] : keymap.usersOf(binding, except: widget.shortcut);
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: AlertDialog(
        key: const Key('key-recorder'),
        title: Text(widget.shortcut.action),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Press the keys you want, then press Enter. For a chord, press two keys in a row. '
                'Escape cancels.',
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  border: Border.all(color: theme.colorScheme.primary),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: binding == null
                    ? Text('Waiting for keys…', style: TextStyle(color: theme.colorScheme.onSurfaceVariant))
                    : KeyCaps(binding),
              ),
              const SizedBox(height: 10),
              if (binding != null && !_typingSafe)
                Text(
                  'Start with Ctrl, Alt, or Super (or use a function key) so the shortcut does not take over typing.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              if (others.isNotEmpty)
                Text(
                  'Also used by: ${others.map((s) => s.action).join(', ')}. Your change will win.',
                  style: TextStyle(color: theme.colorScheme.tertiary),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: _typingSafe ? () => Navigator.pop(context, binding) : null,
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// Pastes and imports a VS Code `keybindings.json`.
class _ImportDialog extends StatefulWidget {
  const _ImportDialog();

  @override
  State<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends State<_ImportDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      Navigator.pop(context, Keymap.importVsCode(_text.text));
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    key: const Key('import-dialog'),
    title: const Text('Import VS Code keybindings.json'),
    content: SizedBox(
      width: 560,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Paste the contents of your VS Code keybindings.json (on Linux: ~/.config/Code/User/keybindings.json). '
            'Keys for VS Code commands that Alembra also has are applied on top of the defaults, replacing your '
            'current Alembra changes. Other commands and "when" clauses are skipped.',
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('import-text'),
            controller: _text,
            minLines: 8,
            maxLines: 14,
            style: const TextStyle(fontSize: 12),
            decoration: InputDecoration(
              hintText: '[\n  { "key": "ctrl+alt+p", "command": "workbench.action.showCommands" }\n]',
              border: const OutlineInputBorder(),
              errorText: _error,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(key: const Key('import-submit'), onPressed: _submit, child: const Text('Import')),
    ],
  );
}

/// Draws a keybinding such as `Ctrl+Shift+P` or `Ctrl+K Ctrl+S` as key caps.
class KeyCaps extends StatelessWidget {
  const KeyCaps(this.binding, {super.key});

  final KeyBinding binding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget cap(String k) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(k, style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    );
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final stroke in binding.strokes)
          Wrap(
            spacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (i, k) in stroke.parts.indexed) ...[if (i > 0) const Text('+'), cap(k)],
            ],
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'about_dialog.dart';
import 'consultation_sharing.dart';
import 'links.dart';
import 'keyboard_shortcuts.dart';
import 'views/account_view.dart';
import 'widgets/common.dart';
import 'help/core_help.dart';

class _Command {
  const _Command(this.label, this.run, {this.shortcut, this.detail});

  final String label;
  final AppShortcut? shortcut;
  final String? detail;
  final void Function(BuildContext context, AppState state) run;
}

/// Runs a shortcut's action, as the workbench does when its key is pressed.
typedef ShortcutRunner = void Function(AppShortcut shortcut);

/// Returns the entries that match [query].
typedef _CommandSource = List<_Command> Function(AppState state, String query, ShortcutRunner? run);

/// Opens the command palette (VS Code: Show All Commands). [run] performs
/// shortcut actions, so every shortcut is also a command.
Future<void> showCommandPalette(BuildContext context, {ShortcutRunner? run}) =>
    _showPalette(context, hint: 'Type a command', source: _allCommands, run: run);

/// Opens Go to Conversation (VS Code: Quick Open).
Future<void> showQuickOpen(BuildContext context) =>
    _showPalette(context, hint: 'Go to conversation by title', source: _conversations);

/// Opens recently used conversations (VS Code: Ctrl+Tab). The previous
/// conversation is highlighted; pressing the shortcut again moves down, and
/// releasing the modifier keys opens the highlighted one.
Future<void> showRecentConversations(BuildContext context) => _showPalette(
  context,
  hint: 'Recent conversations',
  source: _recent,
  cycleWith: AppShortcut.recentConversations,
  initialHighlight: 1,
);

/// Opens Search Consultations (VS Code: Find in Files).
Future<void> showSearchHistory(BuildContext context) =>
    _showPalette(context, hint: 'Search prompts and responses', source: _searchHistory);

Future<void> _showPalette(
  BuildContext context, {
  required String hint,
  required _CommandSource source,
  AppShortcut? cycleWith,
  int initialHighlight = 0,
  ShortcutRunner? run,
}) => showDialog<void>(
  context: context,
  barrierColor: Colors.black26,
  builder: (_) => AppScope(
    state: AppScope.of(context),
    child: _CommandPalette(
      hostContext: context,
      hint: hint,
      source: source,
      cycleWith: cycleWith,
      initialHighlight: initialHighlight,
      run: run,
    ),
  ),
);

bool _has(String text, String q) => text.toLowerCase().contains(q);

/// Palette label for a shortcut's action, e.g. `Consultation: Next response`.
String _labelFor(AppShortcut s) => switch (s.category) {
  ShortcutCategory.general => s.action,
  ShortcutCategory.views => 'View: ${s.action}',
  ShortcutCategory.consultation => 'Consultation: ${s.action}',
  ShortcutCategory.window => 'Window: ${s.action}',
};

/// Every shortcut action is a command (docs/UX_Layout.md, guideline 3), plus
/// commands that have no key.
List<_Command> _allCommands(AppState state, String q, ShortcutRunner? run) {
  return [
    for (final v in [...state.visibleViews, AppView.account])
      if (v != AppView.consultation && v != AppView.roster && v != AppView.distillation)
        _Command('View: Show ${v.label}', (_, s) {
          if (s.view != v) s.setView(v);
        }),
    if (run != null)
      for (final s in AppShortcut.values)
        if (s != AppShortcut.commandPalette && !s.handledByComposer && !s.indexed)
          _Command(_labelFor(s), (_, _) => run(s), shortcut: s),
    for (final t in LlmType.values) _Command('Model Library: Manage ${t.label} models', (_, s) => s.manageCategory(t)),
    _Command('Model Library: Run Local Device Doctor', (_, s) => s.openDoctor()),
    for (final d in DistillationSection.values)
      _Command('Distillation Configuration: Open ${d.label}', (_, s) => s.openDistillationConfiguration(section: d)),
    _Command('Distillation Configuration: Show assembled prompt', (_, s) {
      s.openDistillationConfiguration();
      s.openAssembledPrompt();
    }),
    _Command('Consultation: Share', (ctx, s) {
      final c = s.shownConversation;
      if (c != null && c.turns.isNotEmpty) showShareConsultation(ctx, c);
    }),
    _Command('Consultation: Import', (ctx, _) => showImportConsultation(ctx)),
    _Command('Toggle Blind Mode', (_, s) => s.toggleBlindMode()),
    _Command('Toggle Offline Lock', (_, s) => s.toggleOfflineLock()),
    _Command('Training: Train now', (_, s) => s.trainNow()),
    for (final h in helpEntries())
      _Command('Help: ${h.label}', (ctx, s) => showDialog<void>(context: ctx, builder: (_) => h.dialog(s.keymap))),
    _Command('Help: About Alembra', (ctx, _) => showAboutAlembra(ctx)),
    _Command('Help: Privacy policy', (_, _) => urlOpener(privacyUrl)),
    _Command('Help: Terms of service', (_, _) => urlOpener(termsUrl)),
    if (state.account != null) _Command('Account: Sign out of Google', (ctx, _) => confirmSignOut(ctx)),
    if (state.uxReview) _Command('Account: Initial Setup', (_, s) => s.showInitialSetup()),
    if (state.services.sampleData != null) _Command('Reset sample data', _confirmResetSampleData),
  ].where((c) => _has(c.label, q)).toList();
}

/// Review build: forgets every change after the user confirms.
Future<void> _confirmResetSampleData(BuildContext context, AppState state) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('confirm-reset-sample-data'),
      title: const Text('Reset sample data?'),
      content: const SizedBox(
        width: 420,
        child: Text(
          'Forget every change to settings, the Model Library and this device (Ollama\'s models and version, '
          'the Hugging Face token, simulated results), and start again from the sample data.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('reset-sample-data'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Reset'),
        ),
      ],
    ),
  );
  if (!(ok ?? false)) return;
  await state.resetSampleData();
  if (context.mounted) showMockSnack(context, 'Sample data reset.');
}

void _openConversation(AppState s, String id) {
  if (s.view != AppView.consultation) s.setView(AppView.consultation);
  s.selectConversation(id);
}

List<_Command> _conversations(AppState state, String q, ShortcutRunner? _) => [
  for (final c in state.conversations)
    if (_has(c.displayTitle, q))
      _Command(c.displayTitle, (_, s) => _openConversation(s, c.id), detail: '${c.turns.length} turn(s)'),
];

List<_Command> _recent(AppState state, String q, ShortcutRunner? _) => [
  for (final c in state.recentConversations)
    if (_has(c.displayTitle, q))
      _Command(
        c.displayTitle,
        (_, s) => _openConversation(s, c.id),
        detail: c.id == state.selectedConversationId ? 'Current' : '${c.turns.length} turn(s)',
      ),
];

/// A short excerpt of [text] around the first match of [q].
String _snippet(String text, String q) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ');
  final i = flat.toLowerCase().indexOf(q);
  if (i < 0) return flat.length > 90 ? '${flat.substring(0, 90)}…' : flat;
  final start = (i - 30).clamp(0, flat.length);
  final end = (i + q.length + 60).clamp(0, flat.length);
  return '${start > 0 ? '…' : ''}${flat.substring(start, end)}${end < flat.length ? '…' : ''}';
}

List<_Command> _searchHistory(AppState state, String q, ShortcutRunner? _) {
  if (q.length < 2) return const [];
  return [
    for (final c in state.conversations)
      for (final t in c.turns) ...[
        if (_has(t.prompt, q))
          _Command(_snippet(t.prompt, q), (_, s) {
            if (s.view != AppView.consultation) s.setView(AppView.consultation);
            s.selectTurn(c.id, t.id);
          }, detail: '${c.displayTitle} · prompt'),
        for (final (i, r) in t.responses.indexed)
          if (_has(r.text, q))
            _Command(
              _snippet(r.text, q),
              (_, s) {
                if (s.view != AppView.consultation) s.setView(AppView.consultation);
                s.selectTurn(c.id, t.id);
                s.selectResponse(i);
              },
              detail:
                  '${c.displayTitle} · '
                  '${state.blindMode ? 'Response ${r.blindLabel}' : (state.modelById(r.modelId)?.name ?? r.modelId)}',
            ),
      ],
  ];
}

class _CommandPalette extends StatefulWidget {
  const _CommandPalette({
    required this.hostContext,
    required this.hint,
    required this.source,
    this.cycleWith,
    this.initialHighlight = 0,
    this.run,
  });

  final BuildContext hostContext;
  final String hint;
  final _CommandSource source;
  final AppShortcut? cycleWith;
  final int initialHighlight;
  final ShortcutRunner? run;

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final _query = TextEditingController();
  late int _highlight = widget.initialHighlight;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (widget.cycleWith != null) {
      HardwareKeyboard.instance.addHandler(_onHardwareKey);
      // If the modifier was already released before the list appeared, open at once.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final k = HardwareKeyboard.instance;
        if (mounted && _cyclesWithModifier && !k.isControlPressed && !k.isAltPressed && !k.isMetaPressed) {
          final state = AppScope.of(context);
          final current = _matches(state);
          if (current.isNotEmpty) _run(current[_highlight.clamp(0, current.length - 1)], state);
        }
      });
    }
  }

  @override
  void dispose() {
    if (widget.cycleWith != null) HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _query.dispose();
    super.dispose();
  }

  /// Opens the highlighted entry once every modifier is released, as VS Code's Ctrl+Tab does.
  bool _onHardwareKey(KeyEvent event) {
    final k = HardwareKeyboard.instance;
    if (event is KeyUpEvent && !k.isControlPressed && !k.isAltPressed && !k.isMetaPressed && _cyclesWithModifier) {
      final state = AppScope.of(context);
      final current = _matches(state);
      if (current.isNotEmpty) _run(current[_highlight.clamp(0, current.length - 1)], state);
    }
    return false;
  }

  /// True when the cycling shortcut uses a modifier, so releasing it means "open".
  bool get _cyclesWithModifier =>
      widget.cycleWith != null &&
      (AppScope.of(context).keymap.first(widget.cycleWith!)?.strokes.first.hasModifier ?? false);

  List<_Command> _matches(AppState state) => widget.source(state, _query.text.toLowerCase(), widget.run);

  void _run(_Command c, AppState state) {
    if (_done) return;
    _done = true;
    Navigator.pop(context);
    c.run(widget.hostContext, state);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final keymap = state.keymap;
    final matches = _matches(state);
    final highlight = matches.isEmpty ? 0 : _highlight.clamp(0, matches.length - 1);
    void move(int delta) {
      if (matches.isEmpty) return;
      setState(() => _highlight = (highlight + delta) % matches.length);
    }

    final cycleKeys = [
      if (widget.cycleWith != null)
        for (final b in keymap.of(widget.cycleWith!).nonNulls)
          if (!b.isChord) b.strokes.first,
    ];

    return Align(
      alignment: const Alignment(0, -0.75),
      child: Material(
        elevation: 12,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 600,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
                  for (final k in cycleKeys) ...{
                    k.activator: () => move(1),
                    KeyStroke(k.key, ctrl: k.ctrl, shift: true, alt: k.alt, meta: k.meta).activator: () => move(-1),
                  },
                },
                child: TextField(
                  key: const Key('palette-input'),
                  controller: _query,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    prefixIcon: const Icon(Icons.chevron_right),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() => _highlight = 0),
                  // Re-filter from the current text: Enter can arrive before the list rebuilds.
                  onSubmitted: (_) {
                    final current = _matches(state);
                    if (current.isNotEmpty) _run(current[_highlight.clamp(0, current.length - 1)], state);
                  },
                ),
              ),
              const Divider(height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 400),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < matches.length; i++)
                      ListTile(
                        dense: true,
                        selected: i == highlight,
                        title: Text(matches[i].label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: matches[i].detail == null ? null : Text(matches[i].detail!),
                        trailing: switch (matches[i].shortcut) {
                          final s? when keymap.first(s) != null => KeyCaps(keymap.first(s)!),
                          _ => null,
                        },
                        onTap: () => _run(matches[i], state),
                      ),
                    if (matches.isEmpty)
                      ListTile(
                        dense: true,
                        title: Text(
                          widget.source == _searchHistory && _query.text.length < 2
                              ? 'Type at least 2 characters to search'
                              : 'No matches',
                        ),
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

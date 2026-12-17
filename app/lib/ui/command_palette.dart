import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import 'settings_dialog.dart';

class _Command {
  const _Command(this.label, this.run, {this.shortcut});

  final String label;
  final String? shortcut;
  final void Function(BuildContext context, AppState state) run;
}

/// Opens the command palette (proposed refinement, Q20).
Future<void> showCommandPalette(BuildContext context) => showDialog<void>(
  context: context,
  barrierColor: Colors.black26,
  builder: (_) => AppScope(
    state: AppScope.of(context),
    child: _CommandPalette(hostContext: context),
  ),
);

class _CommandPalette extends StatefulWidget {
  const _CommandPalette({required this.hostContext});

  final BuildContext hostContext;

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final _query = TextEditingController();
  int _highlight = 0;

  List<_Command> _commands(AppState state) => [
    for (final v in [...state.visibleViews, if (state.showAccount) AppView.account])
      _Command('View: ${v.label}', (_, s) {
        if (s.view != v) s.setView(v);
      }),
    _Command('Consultation: New conversation', (_, s) => s.newConversation()),
    _Command('Consultation: Toggle Tabbed / Split-Grid View', (_, s) => s.toggleLayout()),
    _Command('Consultation: Mark current response as Winner', (_, s) => s.toggleWinner(), shortcut: 'Alt+W'),
    _Command('Toggle Blind Mode', (_, s) => s.toggleBlindMode()),
    _Command('Toggle Offline Lock', (_, s) => s.toggleOfflineLock()),
    _Command('Toggle side panel', (_, s) => s.toggleSidePanel(), shortcut: 'Ctrl+B'),
    _Command('Training: Train now', (_, s) => s.trainNow()),
    _Command('Open Settings', (ctx, _) => showSettingsDialog(ctx)),
  ];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final q = _query.text.toLowerCase();
    final matches = _commands(state).where((c) => c.label.toLowerCase().contains(q)).toList();
    final highlight = matches.isEmpty ? 0 : _highlight.clamp(0, matches.length - 1);

    void run(_Command c) {
      Navigator.pop(context);
      c.run(widget.hostContext, state);
    }

    return Align(
      alignment: const Alignment(0, -0.75),
      child: Material(
        elevation: 12,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                      setState(() => _highlight = (highlight + 1).clamp(0, matches.length - 1)),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                      setState(() => _highlight = (highlight - 1).clamp(0, matches.length - 1)),
                },
                child: TextField(
                  controller: _query,
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Type a command',
                    prefixIcon: Icon(Icons.chevron_right),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() => _highlight = 0),
                  onSubmitted: (_) => matches.isEmpty ? null : run(matches[highlight]),
                ),
              ),
              const Divider(height: 1),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < matches.length; i++)
                      ListTile(
                        dense: true,
                        selected: i == highlight,
                        title: Text(matches[i].label),
                        trailing: matches[i].shortcut == null ? null : Text(matches[i].shortcut!),
                        onTap: () => run(matches[i]),
                      ),
                    if (matches.isEmpty) const ListTile(dense: true, title: Text('No matching commands')),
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

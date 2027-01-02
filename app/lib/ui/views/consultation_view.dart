import 'dart:async';
import 'dart:math' show min;

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../platform/insert_text.dart';
import '../../platform/paste_image.dart';
import '../../platform/paste_text.dart';
import '../../platform/pick_files.dart';
import '../../platform/speech_input.dart';
import '../../state/app_state.dart';
import '../../state/edit_history.dart';
import '../consultation_stages.dart';
import '../brand.dart';
import '../connection_health.dart';
import '../keyboard_shortcuts.dart';
import '../voice_input.dart';
import '../workbench.dart';
import '../consultation_sharing.dart';
import '../delete_turn.dart';
import '../download_refinement.dart';
import '../widgets/markdown_clipboard.dart';
import '../widgets/markdown_editing.dart';
import '../widgets/markdown_highlight.dart';
import '../widgets/markdown_view.dart';
import '../widgets/common.dart';
import '../widgets/consultation_import_icon.dart';
import '../widgets/distillation_icon.dart';
import '../widgets/refinement_icon.dart';
import '../widgets/turn_files.dart';
import 'add_on_device_model.dart' show showAddOnDeviceModel;
import '../help/core_help.dart';
import '../help/more_help.dart';

// ── Panel 2: Consultations as a conversation tree ──────────────────

class ConversationTree extends StatefulWidget {
  const ConversationTree({super.key});

  /// The list's focus node while the tree is shown: focusing Panel 2 from
  /// the keyboard lands on it, so the arrow keys work at once.
  static FocusNode? get listFocus => _ConversationTreeState._shown?._listFocus;

  @override
  State<ConversationTree> createState() => _ConversationTreeState();
}

class _ConversationTreeState extends State<ConversationTree> {
  final _collapsed = <String>{};

  static _ConversationTreeState? _shown;

  /// Takes the arrow keys: Up and Down move the focus through the rows
  /// shown, opening a turn in Panel 3 and leaving Panel 3 as it is on a
  /// consultation (Down onto an expanded one goes on to its first turn); Left collapses the focused row's consultation, Right
  /// expands it, and Enter or Space opens the row.
  final _listFocus = FocusNode(debugLabel: 'consultation-list');

  /// The row with the keyboard focus: `c:<consultation>` or
  /// `t:<consultation>:<turn>`. Null follows the selection.
  String? _cursor;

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

  /// The rows shown, in order: each consultation, then its turns unless
  /// it is collapsed.
  List<String> _rows(List<Conversation> shown) => [
    for (final c in shown) ...[
      'c:${c.id}',
      if (!_collapsed.contains(c.id))
        for (final t in c.turns) 't:${c.id}:${t.id}',
    ],
  ];

  /// The focused row: [_cursor] while it is shown, otherwise the selected
  /// turn, its consultation, or the first row.
  String? _focusedRow(AppState state, List<String> rows) {
    if (rows.contains(_cursor)) return _cursor;
    final c = state.selectedConversationId;
    final turn = 't:$c:${state.selectedTurnId}';
    if (rows.contains(turn)) return turn;
    if (rows.contains('c:$c')) return 'c:$c';
    return rows.firstOrNull;
  }

  static String _consultationOf(String row) => row.split(':')[1];

  KeyEventResult _onKey(FocusNode node, KeyEvent event, AppState state, List<Conversation> shown) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed || keys.isShiftPressed) {
      return KeyEventResult.ignored;
    }
    final rows = _rows(shown);
    final row = _focusedRow(state, rows);
    if (row == null) return KeyEventResult.ignored;
    final i = rows.indexOf(row);
    final cid = _consultationOf(row);
    // Scrolls just enough to show the row: down to its end, up to its start.
    // Moving onto a turn opens it in Panel 3; onto a consultation, Panel 3
    // keeps what it shows.
    void focus(String r, {bool down = false, bool open = true}) {
      setState(() => _cursor = r);
      final to = r.split(':');
      if (open && to.first == 't') state.selectTurn(to[1], to[2]);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final context = _rowKeys[r]?.currentContext;
        if (context == null || !context.mounted) return;
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: down
              ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
              : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      });
    }

    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        if (i > 0) focus(rows[i - 1]);
      case LogicalKeyboardKey.arrowDown:
        if (i < rows.length - 1) {
          // Down onto an expanded consultation goes on to its first turn.
          final next = rows[i + 1];
          final skip =
              next.startsWith('c:') && i + 2 < rows.length && rows[i + 2].startsWith('t:${_consultationOf(next)}:');
          focus(skip ? rows[i + 2] : next, down: true);
        }
      case LogicalKeyboardKey.arrowLeft:
        setState(() => _collapsed.add(cid));
        focus('c:$cid', open: false);
      case LogicalKeyboardKey.arrowRight:
        setState(() => _collapsed.remove(cid));
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space:
        final parts = row.split(':');
        parts.first == 't' ? state.selectTurn(cid, parts[2]) : state.selectConversation(cid);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// A click puts the keyboard focus on the row clicked.
  void _focusRow(String row) {
    setState(() => _cursor = row);
    _listFocus.requestFocus();
  }

  /// The keyboard focus ring, on the focused row while the list has focus.
  BoxDecoration? _ring(String row, String? focused) => _listFocus.hasFocus && row == focused
      ? BoxDecoration(border: Border.all(color: Theme.of(context).colorScheme.primary))
      : null;

  static const _icons = {
    CollaborationTab.active: Icons.forum_outlined,
    CollaborationTab.pinned: Icons.push_pin_outlined,
    CollaborationTab.archived: Icons.archive_outlined,
  };

  static const _empty = {
    CollaborationTab.active: 'No consultations yet. Start one with the button above.',
    CollaborationTab.pinned: 'Nothing pinned. Pin a consultation to keep it here.',
    CollaborationTab.archived: 'Nothing archived.',
  };

  Future<void> _confirmDelete(AppState state, Conversation c) async {
    final withData = await showDialog<bool>(
      context: context,
      builder: (context) => _DeleteConsultationDialog(consultation: c),
    );
    if (withData == null) return;
    withData ? state.deleteConsultation(c.id) : state.removeConsultation(c.id);
  }

  Widget _action(String key, String tooltip, IconData icon, VoidCallback onPressed) => IconButton(
    key: Key(key),
    tooltip: tooltip,
    icon: Icon(icon, size: 16),
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    onPressed: onPressed,
  );

  /// One consultation in the list: its row, then its turns unless collapsed.
  /// In Pinned, a handle at the row's start drags it to another place.
  Widget _item(AppState state, Conversation c, int index, String? focused, {bool reorderable = false}) => Column(
    key: ValueKey('consultation-${c.id}'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        key: _rowKey('c:${c.id}'),
        decoration: _ring('c:${c.id}', focused),
        child: Row(
          key: ValueKey('consultation-row-${c.id}'),
          children: [
            if (reorderable)
              ReorderableDragStartListener(
                index: index,
                child: Tooltip(
                  message: 'Drag to reorder',
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      key: Key('drag-${c.id}'),
                      padding: const EdgeInsets.only(left: 4),
                      child: const Icon(Icons.drag_indicator, size: 16),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: InkWell(
                onTap: () {
                  setState(() => _collapsed.contains(c.id) ? _collapsed.remove(c.id) : _collapsed.add(c.id));
                  _focusRow('c:${c.id}');
                },
                onDoubleTap: () => state.selectConversation(c.id),
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, right: 2, top: 2, bottom: 2),
                  child: Row(
                    children: [
                      Icon(_collapsed.contains(c.id) ? Icons.chevron_right : Icons.expand_more, size: 18),
                      const Icon(Icons.forum_outlined, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          c.displayTitle,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: c.id == state.selectedConversationId ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (c.pinnedOrder != null || state.canPinOrArchive(c))
              c.pinnedOrder == null
                  ? _action('pin-${c.id}', 'Pin', Icons.push_pin_outlined, () => state.togglePin(c.id))
                  : _action('unpin-${c.id}', 'Unpin', Icons.push_pin, () => state.togglePin(c.id)),
            // Right of the pin: Share passes on the whole consultation, not one
            // turn, so it sits on the consultation's row (D99).
            if (c.turns.isNotEmpty)
              _action(
                'share-${c.id}',
                'Share this consultation',
                Icons.share_outlined,
                () => showShareConsultation(context, c),
              ),
            // Then its dataset, to review it and edit its tags (D79, D100). The
            // same glyph as the Dataset view's.
            if (c.turns.isNotEmpty)
              _action(
                'dataset-${c.id}',
                'Review this consultation\'s dataset and tags',
                Icons.dataset_outlined,
                () => state.openDatasetFor(c.id),
              ),
            // Right of the pin; archived ones have it after Restore.
            if (!c.isArchived)
              _action('delete-${c.id}', 'Delete', Icons.delete_outline, () => _confirmDelete(state, c)),
            if (state.canPinOrArchive(c))
              _action('archive-${c.id}', 'Archive', Icons.archive_outlined, () => state.archiveConsultation(c.id))
            else if (c.isArchived) ...[
              _action('restore-${c.id}', 'Restore', Icons.unarchive_outlined, () => state.restoreConsultation(c.id)),
              _action('delete-${c.id}', 'Delete', Icons.delete_outline, () => _confirmDelete(state, c)),
            ],
            const SizedBox(width: 2),
          ],
        ),
      ),
      if (!_collapsed.contains(c.id))
        for (final t in c.turns)
          Container(
            key: _rowKey('t:${c.id}:${t.id}'),
            decoration: _ring('t:${c.id}:${t.id}', focused),
            child: ListTile(
              dense: true,
              selected: t.id == state.selectedTurnId,
              contentPadding: const EdgeInsets.only(left: 40, right: 10),
              title: Text(t.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  countOf(t.responses.length, 'response'),
                  if (t.refinement != null) 'refined',
                  formatAgo(t.createdAt),
                ].join(' · '),
              ),
              trailing: t.refinement != null
                  ? const Tooltip(message: 'Refinement saved', child: RefinementIcon(size: 16, saved: true))
                  : null,
              onTap: () {
                state.selectTurn(c.id, t.id);
                _focusRow('t:${c.id}:${t.id}');
              },
            ),
          ),
      if (!_collapsed.contains(c.id) && c.turns.isEmpty)
        const Padding(
          padding: EdgeInsets.only(left: 40, bottom: 8),
          child: Text('No turns yet', style: TextStyle(fontStyle: FontStyle.italic)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final tab = state.collaborationTab;
    final shown = state.consultationsIn(tab);
    final focused = _focusedRow(state, _rows(shown));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              PanelHeader(
                title: 'Consultations',
                subtitle: 'One prompt, many models',
                actions: [
                  IconButton(
                    key: const Key('import-consultation'),
                    tooltip: 'Import a consultation',
                    icon: const ConsultationImportIcon(size: 18),
                    onPressed: () => showImportConsultation(context),
                  ),
                  // Consultations start in Active or Pinned, not in Archived.
                  if (state.canStartConsultation)
                    IconButton(
                      key: const Key('new-consultation'),
                      tooltip: keyHint(context, 'New conversation', AppShortcut.newConversation),
                      icon: const Icon(Icons.add_comment_outlined, size: 18),
                      onPressed: state.newConversation,
                    ),
                ],
              ),
              Expanded(
                child: Focus(
                  focusNode: _listFocus,
                  onFocusChange: (_) => setState(() {}),
                  onKeyEvent: (node, event) => _onKey(node, event, state, shown),
                  child: shown.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            switch ((tab, state.keymap.first(AppShortcut.newConversation))) {
                              // Names the key, following the user's own keymap.
                              (CollaborationTab.active, final key?) =>
                                'No consultations yet. Start one with the button above or ${key.label}.',
                              _ => _empty[tab]!,
                            },
                            key: const Key('collaboration-empty'),
                            style: const TextStyle(fontStyle: FontStyle.italic),
                          ),
                        )
                      : tab == CollaborationTab.pinned
                      // Only Pinned can be reordered, by the handle at each
                      // row's start; Active and Archived follow the last turn.
                      ? ReorderableListView.builder(
                          key: const Key('pinned-list'),
                          buildDefaultDragHandles: false,
                          itemCount: shown.length,
                          onReorderItem: state.reorderPinned,
                          itemBuilder: (context, i) => _item(state, shown[i], i, focused, reorderable: true),
                        )
                      : ListView(children: [for (final (i, c) in shown.indexed) _item(state, c, i, focused)]),
                ),
              ),
            ],
          ),
        ),
        _Rail(
          tabs: [
            for (final t in CollaborationTab.values)
              _RailTab(
                key: ValueKey('collaboration-tab-${t.name}'),
                icon: Icon(_icons[t]!, size: 18),
                label: t.label,
                tooltip: state.keymap.hintBelowAt(
                  switch (t) {
                    CollaborationTab.active => 'Consultations that are neither pinned nor archived',
                    CollaborationTab.pinned => 'The consultations you pinned',
                    CollaborationTab.archived => 'Archived consultations: restore one to continue it, or delete it',
                  },
                  AppShortcut.tabAtIndex,
                  t.index,
                ),
                selected: tab == t,
                onTap: () => state.showCollaborationTab(t),
              ),
          ],
        ),
      ],
    );
  }
}

/// A column of vertical tabs on a panel's right edge (D38): Panel 2's
/// Active, Pinned and Archived, and Panel 3's Models, Distillation and Refinement.
class _Rail extends StatelessWidget {
  const _Rail({required this.tabs});

  final List<Widget> tabs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(left: BorderSide(color: theme.dividerColor)),
      ),
      // Scrolls when the window is too short for its tabs.
      child: SingleChildScrollView(child: Column(children: tabs)),
    );
  }
}

/// One vertical tab: an icon over a label turned on its side.
class _RailTab extends StatelessWidget {
  const _RailTab({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  /// An [Icon] or a drawn icon, 18 logical pixels square.
  final Widget icon;
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Tooltip(
      message: tooltip,
      preferBelow: false,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: selected ? scheme.surface : null,
            border: Border(
              left: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 2),
              bottom: BorderSide(color: theme.dividerColor),
            ),
          ),
          child: Column(
            children: [
              icon,
              const SizedBox(height: 8),
              RotatedBox(
                quarterTurns: 1,
                child: Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w600 : FontWeight.normal)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Panel 3: responses, Active Roster row, prompt composer ──────────────────

/// Panel 3's heading: the consultation's description. A text box with the
/// hint "New consultation" until it has one; then the description, as
/// headings show, with a pencil to its right to edit it.
class _ConsultationTitle extends StatefulWidget {
  const _ConsultationTitle();

  @override
  State<_ConsultationTitle> createState() => _ConsultationTitleState();
}

class _ConsultationTitleState extends State<_ConsultationTitle> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  /// Editing a description the consultation already has (after the pencil).
  bool _editing = false;
  String? _conversationId;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) _commit(leaving: true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The error a name another consultation has shows, as it is typed.
  String? get _taken {
    final state = AppScope.of(context);
    final text = _controller.text.trim();
    return state.consultationNameTaken(text, except: state.selectedConversation?.id)
        ? 'A consultation is already named $text.'
        : null;
  }

  /// Names the consultation. A name another consultation has is refused:
  /// Enter keeps the field open on the error; leaving it keeps the old name.
  void _commit({bool leaving = false}) {
    final state = AppScope.of(context);
    if (_taken != null && !leaving) {
      _focus.requestFocus();
      return;
    }
    if (_taken == null) state.describeConsultation(_controller.text);
    setState(() => _editing = false);
  }

  void _startEditing(String title) {
    setState(() {
      _editing = true;
      _controller.text = title;
      _controller.selection = TextSelection(baseOffset: 0, extentOffset: title.length);
    });
    _focus.requestFocus();
  }

  void _cancel() {
    setState(() => _editing = false);
    _controller.clear();
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final c = state.selectedConversation;
    // Another consultation: leave any edit of the previous one.
    if (c?.id != _conversationId) {
      _conversationId = c?.id;
      _editing = false;
      _controller.clear();
    }
    final title = c?.title.trim() ?? '';
    final style = theme.textTheme.labelMedium?.copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w600);

    // Named or not, the heading is its text with a pencil right after it; an
    // unnamed consultation shows "New consultation" in its place.
    if (!_editing) {
      final named = title.isNotEmpty;
      return Row(
        children: [
          Flexible(
            child: GestureDetector(
              onTap: () => _startEditing(title),
              child: Text(
                (named ? title : Conversation.newConversationTitle).toUpperCase(),
                key: Key(named ? 'consultation-title' : 'consultation-title-placeholder'),
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
          ),
          IconButton(
            key: Key(named ? 'edit-consultation-title' : 'consultation-title-pencil'),
            tooltip: named ? 'Edit description' : 'Name this consultation',
            icon: const Icon(Icons.edit_outlined, size: 16),
            visualDensity: VisualDensity.compact,
            onPressed: () => _startEditing(title),
          ),
        ],
      );
    }
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: TextField(
        key: const Key('consultation-title-field'),
        controller: _controller,
        focusNode: _focus,
        style: theme.textTheme.bodyMedium,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: Conversation.newConversationTitle,
          errorText: _taken,
          isDense: true,
          border: OutlineInputBorder(borderSide: BorderSide(color: theme.dividerColor)),
          enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: theme.dividerColor)),
          contentPadding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        ),
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        onTapOutside: (_) => _focus.unfocus(),
      ),
    );
  }
}

class ConsultationDetail extends StatelessWidget {
  const ConsultationDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.shownConversation == null) return const _NoConsultation();
    final turn = state.selectedTurn;
    return Column(
      children: [
        PanelHeader(
          title: state.selectedConversation?.displayTitle ?? Conversation.newConversationTitle,
          titleWidget: const _ConsultationTitle(),
          actions: [
            // Deletes the selected turn with its data (D97).
            IconButton(
              key: const Key('delete-selected-turn'),
              tooltip: 'Delete this turn and its data',
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: switch ((state.shownConversation, turn)) {
                (final c?, final t?) when c.turns.contains(t) => () => confirmDeleteTurn(
                  context,
                  state,
                  c,
                  t,
                  c.turns.indexOf(t) + 1,
                ),
                _ => null,
              },
            ),
            IconButton(
              tooltip: state.blindMode ? 'Blind Mode on: show model names' : 'Blind Mode off: hide model names',
              isSelected: state.blindMode,
              icon: const Icon(Icons.visibility, size: 18),
              selectedIcon: const Icon(Icons.visibility_off, size: 18),
              onPressed: state.toggleBlindMode,
            ),
            SegmentedButton<ResponseLayout>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                ButtonSegment(
                  value: ResponseLayout.tabbed,
                  icon: const Icon(Icons.tab, size: 16),
                  tooltip: keyHint(context, 'Tabbed View', AppShortcut.toggleLayout),
                ),
                ButtonSegment(
                  value: ResponseLayout.grid,
                  icon: const Icon(Icons.grid_view, size: 16),
                  tooltip: keyHint(context, 'Split-Grid View', AppShortcut.toggleLayout),
                ),
              ],
              selected: {state.layout},
              onSelectionChanged: (s) => state.setLayout(s.first),
            ),
          ],
          help: consultationHelp(state.keymap),
        ),
        Expanded(
          child: turn == null
              ? const EmptyState(
                  icon: Icons.forum_outlined,
                  message:
                      'Type a prompt below to consult your Active Roster.\n'
                      'Each model\'s response gets a tab under Models; Distillation and Refinement have their own tabs.',
                )
              : _TurnView(turn: turn),
        ),
        const _NextDistillationRow(),
        const _ActiveRosterRow(),
        const _Composer(),
      ],
    );
  }
}

/// Panel 3 when Panel 2's tab does not list the selected consultation, or
/// none is selected: it says so, and offers a new one, except in Archived.
class _NoConsultation extends StatelessWidget {
  const _NoConsultation();

  static const message = 'No consultation selected.\nChoose one in the list, or start a new one.';
  static const archivedMessage = 'No consultation selected.\nChoose one in the list.';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final canStart = state.canStartConsultation;
    return Column(
      key: const Key('no-consultation'),
      children: [
        PanelHeader(title: 'Consultation', subtitle: 'Ask your Model Roster', help: consultationHelp(state.keymap)),
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmptyState(icon: Icons.forum_outlined, message: canStart ? message : archivedMessage),
                if (canStart)
                  FilledButton.icon(
                    key: const Key('no-consultation-new'),
                    onPressed: state.newConversation,
                    icon: const Icon(Icons.add_comment_outlined, size: 16),
                    label: Text(keyHint(context, 'New consultation', AppShortcut.newConversation)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TurnView extends StatelessWidget {
  const _TurnView({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.person_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(turn.prompt, style: theme.textTheme.bodyLarge),
                    if (turn.files.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TurnFileChips(key: const Key('turn-files'), files: turn.files),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: switch (state.section) {
                  ConsultationSection.models =>
                    state.layout == ResponseLayout.tabbed ? _TabbedResponses(turn: turn) : _GridResponses(turn: turn),
                  ConsultationSection.summary => _SummaryBody(turn: turn),
                  ConsultationSection.refinement => _RefinementBody(key: ValueKey('refinement-${turn.id}'), turn: turn),
                },
              ),
              _SectionRail(turn: turn),
            ],
          ),
        ),
      ],
    );
  }
}

/// The vertical tabs on the right of the Consultation panel (D38): Models,
/// Distillation and Refinement. They keep the models apart from the Distillation and the
/// Refinement. A new prompt opens on Models.
class _SectionRail extends StatelessWidget {
  const _SectionRail({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final models = modelsStage(turn, interrupted: state.responseInterrupted),
        distillation = distillationStage(
          turn,
          stalled: state.distillationStalled(turn),
          interrupted: state.responseInterrupted,
        );
    return _Rail(
      tabs: [
        for (final s in ConsultationSection.values)
          _RailTab(
            key: ValueKey('section-${s.name}'),
            // White before the step starts, amber while it works, green once
            // complete; the Refinement is the user's, always amber.
            icon: switch (s) {
              ConsultationSection.models => Icon(
                Icons.hub_outlined,
                key: ValueKey('section-models-${models.name}'),
                size: 18,
                color: models.color(scheme),
              ),
              ConsultationSection.summary => KeyedSubtree(
                key: ValueKey('section-summary-${distillation.name}'),
                child: DistillationIcon(size: 18, color: distillation.color(scheme)),
              ),
              ConsultationSection.refinement => const RefinementIcon(size: 18, saved: true),
            },
            label: s.label,
            selected: state.section == s,
            tooltip: state.keymap.hintBelowAt(
              switch (s) {
                ConsultationSection.models => 'Each model\'s response, in tabs or Split-Grid View',
                ConsultationSection.summary => 'The Distillation Model\'s analysis of the responses',
                ConsultationSection.refinement =>
                  'Your own answer, refined with your own knowledge and judgment: it trains in place of the Distillation',
              },
              AppShortcut.tabAtIndex,
              s.index,
            ),
            onTap: () => state.selectSection(s),
          ),
      ],
    );
  }
}

class _TabbedResponses extends StatelessWidget {
  const _TabbedResponses({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final n = turn.responses.length;
    final index = state.activeResponseIndex.clamp(0, n - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 38,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.dividerColor)),
          ),
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (var i = 0; i < n; i++) _ResponseTab(response: turn.responses[i], index: i, selected: i == index),
            ],
          ),
        ),
        Expanded(child: _ResponseBody(response: turn.responses[index])),
      ],
    );
  }
}

/// The Distillation tab: the Turn Distillation (D68). Its header picks the
/// turn's Distillation Model from every healthy model in the Model Library
/// (D67) and the configuration version, *Latest* first (D69). The Distilled
/// Response comes first; how it was distilled (O1–O5) folds away below it.
class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final done = turn.summary.isNotEmpty;
    final parts = done ? TurnDistillationParts.parse(turn.summary) : null;
    final stalled = state.distillationStalled(turn);
    final text = switch (turn.summaryStatus) {
      _ when parts != null => parts.distilledResponse,
      _ when stalled =>
        'Not distilled: the Distillation did not finish, because it failed, timed out or was interrupted by a '
            'reload. Distill now runs it again.',
      ResponseStatus.waiting => 'The Distillation Model analyzes the responses once they have all arrived.',
      ResponseStatus.streaming => 'Analyzing…',
      ResponseStatus.error => turn.summaryError ?? 'The Distillation Model could not distill this turn.',
      _ => 'No analysis: the responses were stopped before the Distillation Model ran.',
    };
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.5);
    final used = turn.summaryTemplateVersion;
    return Column(
      key: const ValueKey('summary-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsetsDirectional.only(start: 2, end: 10, top: 2, bottom: 2),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              const Padding(padding: EdgeInsetsDirectional.only(start: 10, end: 8), child: DistillationIcon(size: 16)),
              Text('Distillation Model', style: theme.textTheme.labelMedium),
              const SizedBox(width: 8),
              // Of the width the pickers and the Spacer below share: the
              // model 60, the configuration 32 and the Spacer 58 parts.
              Flexible(flex: 60, child: DistillationModelPicker(turn: turn)),
              const SizedBox(width: 12),
              Text('Configuration', style: theme.textTheme.labelMedium),
              const SizedBox(width: 8),
              Flexible(flex: 32, child: DistillationVersionPicker(turn: turn)),
              // The Distillation glyph opens the version this turn used in
              // the Distillation Configuration view.
              IconButton(
                key: const Key('open-distillation-settings'),
                tooltip: switch (distillationVersionTitle(used)) {
                  final v? => 'Open $v in the Distillation Configuration',
                  null => 'Open the Distillation Configuration',
                },
                visualDensity: VisualDensity.compact,
                iconSize: 16,
                icon: const DistillationIcon(size: 16),
                onPressed: () => state.openDistillationConfiguration(version: distillationVersionId(used)),
              ),
              const SizedBox(width: 4),
              if (isSelfJudge(turn))
                const Tooltip(
                  message:
                      'The Distillation Model also answered this turn: it judges its own response among the others',
                  child: Chip(
                    key: Key('self-judge-badge'),
                    label: Text('Self-Judge'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              const Spacer(flex: 58),
              const OpenQuestionBadge('Q38', tooltip: 'When the Distillation Model runs: Q38'),
              const SizedBox(width: 4),
              distillationTabHelp(),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (parts != null)
                  MarkdownView(text, key: const Key('distilled-response'), style: body)
                else
                  SelectableText(text, key: const Key('distilled-response'), style: body),
                if (!stalled && turn.summaryStatus == ResponseStatus.error) ...[
                  const SizedBox(height: 12),
                  DistillationFixes(turn: turn),
                ],
                if (stalled) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Tooltip(
                      message:
                          'Distill the responses that arrived, with this turn\'s Distillation Model and configuration',
                      child: FilledButton.icon(
                        key: const Key('distill-now'),
                        onPressed: () => state.distillNow(turn),
                        icon: const DistillationIcon(size: 16),
                        label: const Text('Distill now'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (turn.summaryStatus == ResponseStatus.done && turn.summaryTokens != null)
          Container(
            key: const Key('distillation-details'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: theme.dividerColor)),
            ),
            child: Text(
              tokenDetails(
                turn.summaryTokens!,
                window: turn.summaryContextWindow,
                promptTokens: turn.summaryPromptTokens,
              ),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall,
            ),
          ),
      ],
    );
  }
}

/// Asks for a link's address and the text to show (D103).
class _LinkDialog extends StatefulWidget {
  const _LinkDialog({required this.label});

  final String label;

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _label = TextEditingController(text: widget.label);
  final _url = TextEditingController();

  @override
  void initState() {
    super.initState();
    _url.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _label.dispose();
    _url.dispose();
    super.dispose();
  }

  void _insert() {
    final url = normalizeLink(_url.text);
    if (url != null) Navigator.pop(context, (_label.text, url));
  }

  @override
  Widget build(BuildContext context) {
    final url = normalizeLink(_url.text);
    return AlertDialog(
      title: const Text('Insert a link'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('link-url'),
              controller: _url,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Address',
                hintText: 'https://example.com/page',
                helperText: 'A web page or mailto: link. Links open in your browser.',
                errorText: _url.text.trim().isNotEmpty && url == null ? 'A web address or mailto: link' : null,
              ),
              onSubmitted: (_) => _insert(),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('link-label'),
              controller: _label,
              decoration: const InputDecoration(labelText: 'Text to show', hintText: 'The address, when empty'),
              onSubmitted: (_) => _insert(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('link-insert'),
          onPressed: url == null ? null : _insert,
          child: const Text('Insert'),
        ),
      ],
    );
  }
}

/// An answer's token line (D102): what the model wrote and, once finished,
/// the context window it ran with and how it was used, what it read plus
/// what it wrote: `Wrote 1,267 tokens · Context window 32,768 tokens: read
/// 3,264 + wrote 1,267 = 4,531 used (14%)`. The split is left out when the
/// model did not report what it read, and the window when its size is not
/// known.
String tokenDetails(int tokens, {int? window, int? promptTokens}) {
  String grouped(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => ',');
  final wrote = 'Wrote ${grouped(tokens)} tokens';
  if (window == null || window <= 0) return wrote;
  final size = '$wrote · Context window ${grouped(window)} tokens';
  if (promptTokens == null) return size;
  final used = promptTokens + tokens;
  return '$size: read ${grouped(promptTokens)} + wrote ${grouped(tokens)} = ${grouped(used)} used '
      '(${(used * 100 / window).round()}%)';
}

/// One-click fixes for a failed Distillation (D90): a larger context window
/// for its model when the GPU has room, another model that can hold the
/// turn, trying again, or the Models view when no model can distill.
class DistillationFixes extends StatelessWidget {
  const DistillationFixes({super.key, required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final failure = turn.summaryFailure ?? DistillationFailure.other;
    final model = turn.summaryModelId == null ? null : state.modelById(turn.summaryModelId!);
    final window = model == null || failure != DistillationFailure.overflow
        ? null
        : state.distillationContextWindowFor(model, turn);
    final others = switch (failure) {
      DistillationFailure.overflow ||
      DistillationFailure.timeout ||
      DistillationFailure.other => state.otherDistillationModelsFor(turn).take(3).toList(),
      _ => const <RosterModel>[],
    };
    final actions = <Widget>[
      if (window != null)
        FilledButton.tonal(
          key: const Key('distillation-fix-context'),
          onPressed: () => state.enlargeContextWindowAndDistill(turn),
          child: Text('Use a $window-token context window for ${model!.name}'),
        ),
      if (failure == DistillationFailure.timeout || failure == DistillationFailure.other)
        FilledButton.tonal(
          key: const Key('distillation-fix-retry'),
          onPressed: () => state.retryDistillation(turn),
          child: const Text('Try again'),
        ),
      for (final m in others)
        OutlinedButton(
          key: ValueKey('distillation-fix-model-${m.id}'),
          onPressed: () => state.setDistillationModel(turn, m.id),
          child: Text('Distill with ${m.name}'),
        ),
      if (failure == DistillationFailure.noModel)
        FilledButton.tonal(
          key: const Key('distillation-fix-models'),
          onPressed: () => state.setView(AppView.roster),
          child: const Text('Open Models'),
        ),
      if (failure == DistillationFailure.overflow)
        OutlinedButton(
          key: const Key('distillation-fix-configuration'),
          onPressed: () => state.openDistillationConfiguration(section: DistillationSection.runtime),
          child: const Text('Open the Distillation Configuration'),
        ),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Wrap(key: const Key('distillation-fixes'), spacing: 8, runSpacing: 8, children: actions),
    );
  }
}

/// Picks the configuration version that distills a turn (D69, D106): the
/// version in use (*Standard (latest)* unless another is chosen), or any
/// other standard or custom version. The turn records the version it used.
class DistillationVersionPicker extends StatelessWidget {
  const DistillationVersionPicker({super.key, this.turn});

  /// The turn it picks for; null picks for the next turn, above the Model Roster.
  final Turn? turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final config = state.config.distillation;
    final turn = this.turn;
    final current = config.current;
    final picked = turn == null ? state.nextDistillationVersion : state.distillationVersionPickedFor(turn);
    // A version this device does not have, such as a newer standard one.
    final unknown = picked != null && config.version(picked) == null ? picked : null;
    final caveat = turn == null ? null : state.distillationVersionCaveat(turn);
    final inUse = config.followsLatestStandard ? 'Standard (latest) · ${current.id}' : '${current.label} · default';
    final others = [...config.customs.reversed, ...config.standards.reversed].where((v) => v.id != current.id);
    return Tooltip(
      message: [
        if (picked == null)
          'The default version: ${current.describedAs}'
        else if (config.version(picked) case final v?)
          '${v.describedAs}; the default is ${current.label}',
        ?caveat,
      ].join('\n'),
      child: DropdownButton<String?>(
        key: Key(turn == null ? 'next-distillation-version-picker' : 'distillation-version-dropdown'),
        value: picked,
        isDense: true,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        style: theme.textTheme.bodyMedium,
        items: [
          DropdownMenuItem(value: null, child: Text(inUse, overflow: TextOverflow.ellipsis)),
          for (final v in others)
            DropdownMenuItem(
              key: ValueKey('distillation-version-option-${v.id}'),
              value: v.id,
              child: Text(v.label, overflow: TextOverflow.ellipsis),
            ),
          if (unknown != null)
            DropdownMenuItem(
              key: const ValueKey('distillation-version-option-unknown'),
              value: unknown,
              enabled: false,
              child: Text(distillationVersionMissingLabel(unknown), overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (id) => turn == null ? state.setNextDistillationVersion(id) : state.setDistillationVersion(turn, id),
      ),
    );
  }
}

/// Picks a turn's Distillation Model: any model in the Model Library whose
/// health is a solid circle (healthy). Picking another model distills the turn
/// again, and becomes the Distillation Model of the turns after it. The turn
/// records the model that distilled it, so a model no longer healthy, or no
/// longer in the Model Library, is still shown for the turns it distilled.
class DistillationModelPicker extends StatelessWidget {
  const DistillationModelPicker({super.key, this.turn});

  /// The turn it picks for; null picks for the next turn, above the Model Roster.
  final Turn? turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final candidates = state.distillationCandidates;
    final turn = this.turn;
    final current = turn?.summaryModelId ?? state.distillationModel?.id;
    final unavailable = current != null && !candidates.any((m) => m.id == current);
    DropdownMenuItem<String> item(String id, String name, {bool enabled = true}) => DropdownMenuItem(
      key: ValueKey('distillation-option-$id'),
      value: id,
      enabled: enabled,
      child: Text(name, overflow: TextOverflow.ellipsis),
    );
    return Tooltip(
      message: candidates.isEmpty
          ? 'No model in the Model Library is healthy and has a large enough context window'
          : turn == null
          ? 'The model that distills your next prompt\'s answers: any healthy model in the Model Library whose '
                'context window can hold a Distillation'
          : 'Any healthy model in the Model Library whose context window can hold a Distillation can distill '
                'this turn',
      child: DropdownButton<String>(
        key: Key(turn == null ? 'next-distillation-model-picker' : 'distillation-model-picker'),
        value: current,
        isDense: true,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        style: theme.textTheme.bodyMedium,
        hint: const Text('None suitable'),
        items: [
          for (final m in candidates) item(m.id, m.name),
          if (unavailable) item(current, '${state.modelById(current)?.name ?? current} (unavailable)', enabled: false),
        ],
        onChanged: candidates.isEmpty
            ? null
            : (id) => switch ((id, turn)) {
                (null, _) => null,
                (final id?, null) => state.setNextDistillationModel(id),
                (final id?, final t?) => state.setDistillationModel(t, id),
              },
      ),
    );
  }
}

/// Saves what is in the selected turn's Refinement editor, for the Save
/// Refinement button and its shortcut. Says why when there is nothing to save
/// or it cannot be training material.
void saveRefinement(BuildContext context) {
  final state = AppScope.of(context);
  final t = state.selectedTurn;
  if (t == null) return;
  final saved = t.refinement?.text;
  final text = state.refinementDrafts[t.id] ?? saved ?? '';
  final problem = saved != null && text.trim() == saved
      ? 'The Refinement is already saved.'
      : state.saveRefinement(text);
  if (problem != null) showMockSnack(context, problem);
}

/// The Refinement tab: the user's own answer, refined with their own knowledge
/// and judgment. **Copy the current Distillation** inserts this turn's
/// Distillation at the cursor (D96), greyed out until there is one. Once an
/// earlier turn has a Distillation or a saved Refinement, it reads **Copy
/// Refinement**, beside an outlined drop-down of turns, starting on *Current
/// Turn - …* once its Distillation is complete; an earlier turn gives its
/// saved Refinement, *Turn n - …*, or its Distillation when it has none,
/// labelled *Turn n Distillation - …* (D98).
/// A saved Refinement becomes training material in place of the Distillation
/// (D81); for now it qualifies
/// unless it is identical to a response or to the Distillation (Q37).
class _RefinementBody extends StatefulWidget {
  const _RefinementBody({super.key, required this.turn});

  final Turn turn;

  @override
  State<_RefinementBody> createState() => _RefinementBodyState();
}

class _RefinementBodyState extends State<_RefinementBody> {
  late final MarkdownEditingController _controller;
  final _editorFocus = FocusNode();

  /// The turn whose answer is copied in, or null for the first choice.
  String? _source;

  /// Write (the Markdown source, styled as it is typed), Split (the source
  /// beside its preview) or Preview (D103, D107).
  RefinementEditorMode get _mode => AppScope.of(context).refinementEditorMode;
  set _mode(RefinementEditorMode m) => AppScope.of(context).refinementEditorMode = m;

  /// What the Refinement can copy in, one entry per turn, the latest first
  /// (D96, D98): this turn's Distillation once complete, then each earlier
  /// turn's saved Refinement, or its Distillation when it has none.
  static List<({String key, String label, String text})> _sources(AppState state, Turn t) {
    final distilled = state.distillationsFor(t).toSet();
    final refined = state.refinementsFor(t).toSet();
    final turns = {...distilled, ...refined}.toList()
      ..sort((a, b) => state.turnNumber(b).compareTo(state.turnNumber(a)));
    String prompt(Turn x) => x.prompt.replaceAll('\n', ' ');
    return [
      for (final x in turns)
        (
          key: x.id,
          label: x == t
              ? 'Current Turn - ${prompt(x)}'
              : 'Turn ${state.turnNumber(x)}${refined.contains(x) ? '' : ' Distillation'} - ${prompt(x)}',
          text: refined.contains(x) ? x.refinement!.text : TurnDistillationParts.parse(x.summary).distilledResponse,
        ),
    ];
  }

  late final AppState _state = AppScope.of(context);

  /// Starts from the turn's unsaved text when there is some, so leaving the
  /// tab to copy from a response or the Distillation and coming back keeps
  /// it; otherwise from its saved Refinement.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final t = widget.turn;
    _controller = MarkdownEditingController(text: _state.refinementDrafts[t.id] ?? t.refinement?.text ?? '');
    _discards = _state.unsavedDiscards;
    _history = _state.refinementHistories.putIfAbsent(t.id, () => EditHistory(_controller.value));
    // The text kept for the turn is the history's latest step: carry on from
    // it, so Ctrl+Z takes back edits made before leaving the tab.
    if (_history.current.text != _controller.text) _history.record(_controller.value);
    _controller.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusWhereLeft());
  }

  /// Arriving at the tab, by mouse or shortcut, puts the focus in the Write
  /// editor at the cursor's last place in this turn (the end, the first
  /// time). Preview has no editor, so it leaves the focus alone.
  Future<void> _focusWhereLeft() async {
    if (!mounted || _mode == RefinementEditorMode.preview) return;
    final length = _controller.text.length;
    final last = _state.refinementSelections[widget.turn.id];
    final at = last != null && last.isValid && last.end <= length ? last : TextSelection.collapsed(offset: length);
    _editorFocus.requestFocus();
    // Focusing selects all of the text on the web and the desktop: put the
    // cursor back once it has.
    await SchedulerBinding.instance.endOfFrame;
    if (mounted) _controller.selection = at;
  }

  bool _started = false;

  /// The turn's undo history, kept in AppState so it outlives this editor.
  late EditHistory _history;

  /// [AppState.unsavedDiscards] when the text was last in step with it.
  int _discards = 0;

  /// Set while an undo or redo changes the text, so it is not recorded as an
  /// edit.
  bool _replaying = false;

  /// Takes back the last edit (Ctrl+Z), or puts back the last one taken back
  /// (Ctrl+Shift+Z, Ctrl+Y). Alembra keeps this history itself, on the web
  /// and the desktop alike: the text field's own history is lost whenever the
  /// field is rebuilt, and on the web whenever it loses the focus.
  void _step({required bool back}) {
    final value = back ? _history.undo() : _history.redo();
    if (value == null) return;
    _replaying = true;
    _controller.value = value;
    _replaying = false;
  }

  void _changed() {
    final t = widget.turn;
    final text = _controller.text;
    if (!_replaying) _history.record(_controller.value);
    if (_editorFocus.hasFocus && _controller.selection.isValid) {
      _state.refinementSelections[t.id] = _controller.selection;
    }
    if (text == (t.refinement?.text ?? '')) {
      _state.refinementDrafts.remove(t.id);
    } else {
      _state.refinementDrafts[t.id] = text;
    }
    setState(() {});
  }

  /// Stops the web's paste listener ([listenForPastedText]).
  void Function()? _stopPasteListening;

  @override
  void initState() {
    super.initState();
    // The web pastes through the browser's paste event; the desktop through
    // the paste action the editor is wrapped in.
    _stopPasteListening = listenForPastedText(() => mounted && _editorFocus.hasFocus, _paste);
  }

  @override
  void dispose() {
    _stopPasteListening?.call();
    _controller.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  /// Pastes [text] at the cursor, in place of any selection, as Markdown that
  /// fits where it lands ([adaptPastedMarkdown]): lines pasted into a list
  /// carry on its bullets or numbers, and a list pasted after a paragraph
  /// starts on a line of its own. Ctrl+Z takes it back in one step.
  Future<void> _paste(String text) => _apply((all, s) {
    final adapted = adaptPastedMarkdown(text, before: all.substring(0, s.start), after: all.substring(s.end));
    return (
      start: s.start,
      end: s.end,
      text: adapted,
      selection: TextSelection.collapsed(offset: s.start + adapted.length),
    );
  });

  /// Pastes what the clipboard holds as text ([_paste]).
  Future<void> _pasteClipboard() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text != null && text.isNotEmpty && mounted) await _paste(text);
  }

  /// Applies [edit], worked out from the text and the selection, as one
  /// replacement, then selects what it says. Ctrl+Z takes it back like any
  /// edit, through the turn's own undo history ([EditHistory]). In Preview it
  /// switches to Split first.
  Future<void> _apply(MarkdownEdit Function(String text, TextSelection selection) edit) async {
    if (_mode == RefinementEditorMode.preview) {
      setState(() => _mode = RefinementEditorMode.split);
      await SchedulerBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final before = _controller.selection;
    final cursor = before.isValid ? before : TextSelection.collapsed(offset: _controller.text.length);
    // Focusing the editor again selects all of it on the web and the desktop:
    // put the selection back first.
    _editorFocus.requestFocus();
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted) return;
    final e = edit(_controller.text, cursor);
    // The edit is a step of its own, apart from typing before or after it.
    _history.seal();
    _controller.selection = TextSelection(baseOffset: e.start, extentOffset: e.end);
    if (kIsWeb) {
      await SchedulerBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
      if (insertTextNatively(e.text)) {
        await SchedulerBinding.instance.endOfFrame;
        if (mounted && e.selection.end <= _controller.text.length) _controller.selection = e.selection;
        _history.seal();
        return;
      }
    }
    final value = _controller.value;
    final start = min(e.start, value.text.length);
    final end = min(e.end, value.text.length);
    _controller.value = TextEditingValue(text: value.text.replaceRange(start, end, e.text), selection: e.selection);
    _history.seal();
  }

  /// Asks for a link's address and text, the selection being the text, then
  /// inserts it as Markdown.
  Future<void> _link() async {
    final sel = _controller.selection;
    final picked = sel.isValid && !sel.isCollapsed ? sel.textInside(_controller.text) : '';
    final link = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _LinkDialog(label: picked),
    );
    if (link == null || !mounted) return;
    await _apply((text, s) => insertLink(text, s, link.$1, link.$2));
  }

  Widget _toolbar(ThemeData theme) {
    Widget button(String key, String tooltip, IconData icon, VoidCallback onPressed) => IconButton(
      key: ValueKey(key),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      icon: Icon(icon),
      onPressed: onPressed,
    );
    return Container(
      key: const ValueKey('refinement-toolbar'),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Narrow: the formatting buttons scroll, and the modes show only icons.
          final labels = box.maxWidth >= 720;
          ButtonSegment<RefinementEditorMode> segment(RefinementEditorMode m, String label, IconData icon) =>
              ButtonSegment(
                value: m,
                label: labels ? Text(label) : null,
                tooltip: labels ? null : label,
                icon: Icon(icon, size: 16),
              );
          return Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      button(
                        'md-bold',
                        'Bold',
                        Icons.format_bold,
                        () => _apply((t, s) => wrapSelection(t, s, '**', 'bold text')),
                      ),
                      button(
                        'md-italic',
                        'Italic',
                        Icons.format_italic,
                        () => _apply((t, s) => wrapSelection(t, s, '_', 'italic text')),
                      ),
                      button(
                        'md-heading',
                        'Heading',
                        Icons.title,
                        () => _apply((t, s) => prefixLines(t, s, '## ', existing: RegExp(r'^#{1,6} '))),
                      ),
                      button(
                        'md-bullets',
                        'Bulleted list',
                        Icons.format_list_bulleted,
                        () => _apply((t, s) => prefixLines(t, s, '- ')),
                      ),
                      button(
                        'md-numbers',
                        'Numbered list',
                        Icons.format_list_numbered,
                        () => _apply((t, s) => prefixLines(t, s, '1. ', numbered: true)),
                      ),
                      button('md-quote', 'Quote', Icons.format_quote, () => _apply((t, s) => prefixLines(t, s, '> '))),
                      button(
                        'md-code',
                        'Inline code',
                        Icons.code,
                        () => _apply((t, s) => wrapSelection(t, s, '`', 'code')),
                      ),
                      button('md-codeblock', 'Code block', Icons.data_object, () => _apply(fenceCode)),
                      button('md-link', 'Link', Icons.link, _link),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<RefinementEditorMode>(
                key: const ValueKey('refinement-mode'),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                showSelectedIcon: false,
                segments: [
                  segment(RefinementEditorMode.write, 'Write', Icons.edit_outlined),
                  segment(RefinementEditorMode.split, 'Split', Icons.vertical_split_outlined),
                  segment(RefinementEditorMode.preview, 'Preview', Icons.visibility_outlined),
                ],
                selected: {_mode},
                onSelectionChanged: (m) => setState(() => _mode = m.single),
              ),
              const SizedBox(width: 4),
              refinementHelp(AppScope.of(context).keymap),
            ],
          );
        },
      ),
    );
  }

  Widget _preview(ThemeData theme) => Container(
    key: const ValueKey('refinement-preview'),
    decoration: BoxDecoration(
      border: Border.all(color: theme.dividerColor),
      borderRadius: BorderRadius.circular(4),
    ),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: _controller.text.trim().isEmpty
          ? Text('Nothing to preview yet.', style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor))
          : MarkdownView(_controller.text),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final t = widget.turn;
    // Discard All put the saved Refinement back: show it.
    if (state.unsavedDiscards != _discards) {
      _discards = state.unsavedDiscards;
      final saved = t.refinement?.text ?? '';
      if (_controller.text != saved) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.text = saved;
        });
      }
    }
    final sources = _sources(state, t);
    final from = sources.where((x) => x.key == _source).firstOrNull ?? sources.firstOrNull;
    // A drop-down once there is more to copy than this turn's Distillation.
    final choose = sources.any((x) => x.key != t.id);
    final saved = t.refinement;
    final isSaved = saved != null && saved.text == _controller.text.trim();
    final error = state.validateRefinement(_controller.text);
    final pairCount = state.pairs.where((p) => p.turnId == t.id).length;
    final status = isSaved
        ? 'Saved: training material, with $pairCount Preference Pairs.'
        : error ?? 'Unsaved changes. Saving makes this Refinement training material.';
    return Column(
      key: const ValueKey('refinement-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              RefinementIcon(size: 18, saved: t.refinement != null),
              const SizedBox(width: 6),
              Tooltip(
                message: from == null
                    ? 'Available once this turn\'s Distillation is complete'
                    : 'Insert it at the cursor, to refine it',
                child: TextButton(
                  key: const ValueKey('copy-into-refinement'),
                  onPressed: from == null ? null : () => _paste(from.text),
                  child: Text(choose ? 'Copy Refinement' : 'Copy the current Distillation'),
                ),
              ),
              if (choose) ...[
                const SizedBox(width: 4),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 370),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.outline),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                        child: DropdownButton<String>(
                          key: const ValueKey('copy-source'),
                          value: from!.key,
                          isDense: true,
                          isExpanded: true,
                          underline: const SizedBox(),
                          items: [
                            for (final x in sources)
                              DropdownMenuItem(
                                value: x.key,
                                child: Text(x.label, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (key) => setState(() => _source = key),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        _toolbar(theme),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode != RefinementEditorMode.preview)
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: {
                        for (final mod in const [(control: true, meta: false), (control: false, meta: true)]) ...{
                          SingleActivator(LogicalKeyboardKey.keyZ, control: mod.control, meta: mod.meta): () =>
                              _step(back: true),
                          SingleActivator(
                            LogicalKeyboardKey.keyZ,
                            control: mod.control,
                            meta: mod.meta,
                            shift: true,
                          ): () =>
                              _step(back: false),
                        },
                        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => _step(back: false),
                      },
                      // The desktop's Ctrl+V; the web pastes through the
                      // browser's paste event instead ([listenForPastedText]).
                      child: Actions(
                        actions: {
                          if (!kIsWeb)
                            PasteTextIntent: CallbackAction<PasteTextIntent>(onInvoke: (_) => _pasteClipboard()),
                        },
                        child: TextField(
                          key: const ValueKey('refinement-editor'),
                          controller: _controller,
                          focusNode: _editorFocus,
                          contextMenuBuilder: (context, editable) => AdaptiveTextSelectionToolbar.buttonItems(
                            anchors: editable.contextMenuAnchors,
                            buttonItems: [
                              for (final item in editable.contextMenuButtonItems)
                                item.type == ContextMenuButtonType.paste
                                    ? item.copyWith(
                                        onPressed: () {
                                          editable.hideToolbar();
                                          _pasteClipboard();
                                        },
                                      )
                                    : item,
                            ],
                          ),
                          expands: true,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                          decoration: const InputDecoration(
                            hintText: 'Refined with your own knowledge and judgment.',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (_mode == RefinementEditorMode.split) const SizedBox(width: 12),
                if (_mode != RefinementEditorMode.write) Expanded(child: _preview(theme)),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  status,
                  key: const ValueKey('refinement-status'),
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
              if (saved != null)
                TextButton(
                  key: const ValueKey('discard-refinement'),
                  onPressed: () {
                    state.discardRefinement();
                    _controller.clear();
                  },
                  child: const Text('Discard'),
                ),
              const SizedBox(width: 6),
              Tooltip(
                message: _controller.text.trim().isEmpty
                    ? 'Available once the Refinement has text'
                    : 'Save a copy of what is in the editor as a Markdown or PDF file',
                child: OutlinedButton.icon(
                  key: const ValueKey('download-refinement'),
                  onPressed: _controller.text.trim().isEmpty
                      ? null
                      : () => showDownloadRefinement(context, t, _controller.text),
                  icon: const Icon(Icons.download, size: 16),
                  label: const Text('Download'),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: state.keymap.hint(
                  isSaved ? 'The Refinement is saved' : error ?? 'Save it as training material',
                  AppShortcut.save,
                ),
                child: FilledButton.icon(
                  key: const ValueKey('save-refinement'),
                  onPressed: error != null || isSaved ? null : () => saveRefinement(context),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Save Refinement'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ResponseTab extends StatelessWidget {
  const _ResponseTab({required this.response, required this.index, required this.selected});

  final ModelResponse response;
  final int index;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final key = index < 9 ? state.keymap.of(AppShortcut.responseAtIndex).elementAtOrNull(index) : null;
    return Tooltip(
      message: key == null ? 'Response ${index + 1}' : 'Response ${index + 1} ($key)',
      child: InkWell(
        onTap: () => state.selectResponse(index),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? scheme.surface : scheme.surfaceContainerLow,
            border: Border(top: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 2)),
          ),
          child: Row(
            children: [
              _StatusIcon(response: response),
              const SizedBox(width: 6),
              Text(state.responseLabel(response)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.response});

  final ModelResponse response;

  /// White while the response waits its turn, amber while the model writes
  /// it, green once it is complete; a square, in the error color, when it
  /// failed (D40).
  @override
  Widget build(BuildContext context) {
    final stage = responseStage(response, interrupted: AppScope.of(context).responseInterrupted(response));
    final color = stage.color(Theme.of(context).colorScheme);
    return switch (stage) {
      ConsultationStage.idle => Icon(
        Icons.circle_outlined,
        key: const ValueKey('response-waiting'),
        size: 12,
        color: color,
      ),
      ConsultationStage.working => Icon(Icons.circle, key: const ValueKey('response-working'), size: 12, color: color),
      ConsultationStage.complete => Icon(Icons.circle, key: const ValueKey('response-done'), size: 12, color: color),
      ConsultationStage.failed => Icon(Icons.square, key: const ValueKey('response-error'), size: 12, color: color),
    };
  }
}

/// A failed response in plain words, with one-click fixes (step A11, D90):
/// *Try again* for every model, and for an On Device model the fix its
/// failure calls for.
class ResponseFailureCard extends StatelessWidget {
  const ResponseFailureCard({super.key, required this.response});

  final ModelResponse response;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final m = state.modelById(response.modelId);
    final name = state.responseLabel(response);
    final onDevice = m != null && m.llmType == LlmType.onDevice;
    final failure = response.failure ?? ResponseFailure.other;
    final (title, explanation) = switch (failure) {
      ResponseFailure.outOfMemory => (
        'Not enough GPU memory',
        onDevice
            ? '$name needs about ${(state.estimatedVramOf(m) ?? m.vramGb ?? 0).toStringAsFixed(1)} GB at a context '
                  'window of ${m.contextWindow} tokens'
                  '${state.gpuTotalGb == null ? '' : ', and the GPU has ${state.gpuTotalGb!.round()} GB'}. '
                  'A shorter context window or a smaller quantization needs less.'
            : '$name ran out of memory.',
      ),
      ResponseFailure.timeout => (
        'No answer in time',
        '$name did not start answering in time. Ollama may be stopped or busy loading another model, '
            'or the machine may be under heavy load.',
      ),
      ResponseFailure.template => (
        'The answer did not stop cleanly',
        "$name's answer ran on past its end, so its chat template looks wrong. "
            'The smoke test checks this; a GGUF from another quantizer may fix it.',
      ),
      ResponseFailure.other => ('$name failed', 'The response could not be completed.'),
    };

    void openDetails() {
      state.setView(AppView.roster);
      state.selectModel(m!.id);
    }

    final lower = onDevice ? state.lowerContextWindowFor(m) : null;
    final repo = onDevice ? RegExp(r'^hf\.co/([^:]+)').firstMatch(m.providerModelId ?? '')?.group(1) : null;
    final turn = state.turnOf(response);
    final actions = <Widget>[
      if (turn != null && state.canRetryResponse(response))
        FilledButton.tonal(
          key: const Key('failure-retry'),
          onPressed: () => state.retryResponse(turn, response),
          child: const Text('Try again'),
        ),
      if (onDevice)
        ...switch (failure) {
          ResponseFailure.outOfMemory => [
            OutlinedButton(
              key: const Key('failure-lower-context'),
              onPressed: lower == null
                  ? null
                  : () {
                      state.setContextWindow(m, lower);
                      showMockSnack(context, '${m.name}: context window lowered to $lower tokens.');
                    },
              child: Text(lower == null ? 'Lower the context window' : 'Lower the context window to $lower'),
            ),
            OutlinedButton(
              key: const Key('failure-smaller-quantization'),
              onPressed: state.offlineLock ? null : () => showAddOnDeviceModel(context, repoId: repo),
              child: const Text('Choose a smaller quantization'),
            ),
          ],
          ResponseFailure.timeout => [
            OutlinedButton(
              key: const Key('failure-doctor'),
              onPressed: () => state.openDoctor(),
              child: const Text('Run the Local Device Doctor'),
            ),
          ],
          ResponseFailure.template => [
            OutlinedButton(
              key: const Key('failure-smoke-test'),
              onPressed: () {
                openDetails();
                unawaited(state.runSmokeTest(m));
              },
              child: const Text('Run the smoke test'),
            ),
          ],
          ResponseFailure.other => [
            OutlinedButton(
              key: const Key('failure-doctor'),
              onPressed: () => state.openDoctor(),
              child: const Text('Run the Local Device Doctor'),
            ),
          ],
        },
    ];

    return Container(
      key: ValueKey('failure-${failure.name}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.square, size: 12),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            ],
          ),
          const SizedBox(height: 6),
          Text(explanation),
          if (response.errorDetail case final detail?) ...[
            const SizedBox(height: 6),
            SelectableText(
              '${onDevice ? 'Ollama said' : 'The provider said'}: $detail',
              key: const Key('failure-detail'),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (actions.isNotEmpty) ...[const SizedBox(height: 10), Wrap(spacing: 8, runSpacing: 8, children: actions)],
        ],
      ),
    );
  }
}

class _ResponseBody extends StatelessWidget {
  const _ResponseBody({super.key, required this.response, this.compact = false});

  final ModelResponse response;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final latency = response.latency == null ? '—' : '${response.latency!.inMilliseconds} ms';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (compact)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: theme.colorScheme.surfaceContainerLow,
            child: Row(
              children: [
                _StatusIcon(response: response),
                const SizedBox(width: 6),
                Expanded(child: Text(state.responseLabel(response), overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 10 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (response.status == ResponseStatus.error) ...[
                  ResponseFailureCard(response: response),
                  if (response.text.isNotEmpty) const SizedBox(height: 12),
                ],
                if (response.text.isNotEmpty)
                  MarkdownView(response.text, key: const ValueKey('response-markdown'))
                else if (response.status != ResponseStatus.error)
                  SelectableText('Waiting for first token…', style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.dividerColor)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'First token $latency · ${tokenDetails(
                    response.tokens,
                    // Only a finished answer has its window and what it read.
                    window: response.status == ResponseStatus.done ? response.provenance?.contextWindow ?? state.modelById(response.modelId)?.contextWindow : null,
                    promptTokens: response.status == ResponseStatus.done ? response.promptTokens : null,
                  )}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GridResponses extends StatelessWidget {
  const _GridResponses({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final cells = <Widget>[
      for (var i = 0; i < turn.responses.length; i++)
        _ResponseBody(key: ValueKey('grid-cell-$i'), response: turn.responses[i], compact: true),
    ];
    final n = cells.length;
    final columns = n <= 3 ? n : (n <= 6 ? 3 : 4);
    final rows = (n / columns).ceil();
    final theme = Theme.of(context);
    return Column(
      children: [
        for (var r = 0; r < rows; r++)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++)
                  Expanded(
                    child: r * columns + c < n
                        ? Container(
                            decoration: BoxDecoration(
                              border: Border(
                                right: BorderSide(color: theme.dividerColor),
                                bottom: BorderSide(color: theme.dividerColor),
                              ),
                            ),
                            child: cells[r * columns + c],
                          )
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Above the Model Roster: the Distillation Model and the configuration
/// version that will distill the next prompt's answers (D67, D69). Each turn
/// records what distilled it; its Distillation tab can change that turn alone.
class _NextDistillationRow extends StatelessWidget {
  const _NextDistillationRow();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final label = theme.textTheme.labelMedium;
    return Container(
      key: const Key('next-distillation-row'),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          // Like the Model Roster link below it: the glyph and label open the
          // Distillation Configuration view.
          Tooltip(
            message: keyHint(context, AppView.distillation.label, AppShortcut.showDistillation),
            child: InkWell(
              key: const Key('next-distillation-link'),
              onTap: () => state.openDistillationConfiguration(),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DistillationIcon(size: 16, color: label?.color),
                    const SizedBox(width: 6),
                    Text('Distillation Model', style: label),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 3,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: const DistillationModelPicker(),
            ),
          ),
          const SizedBox(width: 20),
          Text('Configuration', style: label),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: const DistillationVersionPicker(),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _ActiveRosterRow extends StatelessWidget {
  const _ActiveRosterRow();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    // The divider above is the Distillation row's: the two rows are one block.
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
      child: Row(
        children: [
          // The Model Library glyph from the activity bar and its label form one
          // click target that does the same as that glyph in Panel 1. The label
          // says Model Roster: the filled chips already show which are active.
          Tooltip(
            message: keyHint(context, AppView.roster.label, AppShortcut.showRoster),
            child: InkWell(
              key: const Key('active-roster-link'),
              onTap: () => state.setView(AppView.roster),
              borderRadius: BorderRadius.circular(4),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hub_outlined, size: 16, color: theme.textTheme.labelMedium?.color),
                    const SizedBox(width: 6),
                    Text('Model Roster', style: theme.textTheme.labelMedium),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Only models checked in the Model Library appear here.
                  for (final m in state.rosterBar)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _RosterChip(model: m),
                    ),
                  if (state.rosterBar.isEmpty)
                    Text(
                      'Check models in the Roster column of the Model Library to add them here',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RosterChip extends StatelessWidget {
  const _RosterChip({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final type = model.llmType;
    final blocked = state.blockedByOfflineLock(model);
    final selected = model.active && !blocked;
    // Selected: solid fill in the type's color. Unselected: a 1.5 px outline
    // and icon in the type's outline color around an off-white label.
    final muted = Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38);
    final foreground = blocked ? muted : (selected ? type.selectedForegroundColor : AlembraColors.offWhite);
    final iconColor = blocked ? muted : (selected ? type.selectedForegroundColor : type.outlineColor);
    // An unreachable model keeps its selection (the user's choice) and gets a
    // monochrome error badge in the label's color.
    final unreachable = !blocked && model.health == HealthStatus.unreachable;
    return Tooltip(
      message: blocked
          ? 'Blocked by Offline Lock'
          : unreachable
          ? unreachableTooltip(model.name)
          : '${type.label} · ${model.provider} · ${model.governance.label}',
      child: FilterChip(
        avatar: Icon(blocked ? Icons.lock : type.icon, size: 15, color: iconColor),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(model.name),
            if (unreachable) ...[
              const SizedBox(width: 6),
              Icon(Icons.square, key: ValueKey('unreachable-badge-${model.id}'), size: 15, color: foreground),
            ],
          ],
        ),
        labelStyle: TextStyle(color: foreground),
        selected: selected,
        showCheckmark: false,
        selectedColor: type.fillColor,
        backgroundColor: Colors.transparent,
        disabledColor: Colors.transparent,
        side: BorderSide(color: selected ? type.fillColor : iconColor, width: 1.5),
        onSelected: blocked ? null : (_) => toggleActiveChecked(context, model),
        // A third less space above and below the label than the compact
        // default (5 px instead of 7.5 px); the width is unchanged.
        visualDensity: const VisualDensity(horizontal: -2, vertical: -4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7.5),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer();

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _controller = TextEditingController();
  late final _voice = VoiceInput(_controller);

  /// The AppState of the latest build, for pastes that arrive between builds.
  AppState? _state;

  /// Stops the web's paste listener.
  late final void Function() _stopPasteListening;

  @override
  void initState() {
    super.initState();
    // Consult follows the prompt's length as it is typed or dictated.
    _controller.addListener(_promptChanged);
    // On the web, pasted images arrive with the browser's paste event (D94).
    _stopPasteListening = listenForPastedImages(
      () => mounted && (WorkbenchFocus.maybeOf(context)?.composer.hasFocus ?? false),
      (images) {
        if (_state case final state? when mounted) _pasteImages(state, images);
      },
    );
  }

  /// Starts from the prompt typed before leaving the view, when there is one.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _drafts = AppScope.of(context);
    _discards = _drafts.unsavedDiscards;
    final draft = _drafts.composerDraft;
    if (draft.isNotEmpty) _controller.text = draft;
  }

  /// [AppState.unsavedDiscards] when the prompt was last in step with it.
  int _discards = 0;

  bool _started = false;
  late AppState _drafts;

  bool _longEnough = false;

  void _promptChanged() {
    if (_started) _drafts.composerDraft = _controller.text;
    final longEnough = _controller.text.trim().length >= AppState.minPromptLength;
    if (longEnough != _longEnough) setState(() => _longEnough = longEnough);
  }

  @override
  void dispose() {
    _stopPasteListening();
    _voice.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggleVoice(AppState state) {
    if (_voice.active) {
      _voice.stop();
      return;
    }
    _voice.start(
      Duration(seconds: state.config.voiceInputSeconds),
      onError: (message) {
        if (mounted) showMockSnack(context, message);
      },
    );
    // Keep the cursor in the prompt, so the user can edit while dictating.
    WorkbenchFocus.maybeOf(context)?.composer.requestFocus();
  }

  /// Picks files for the next turn and adds them, saying why any was left out.
  Future<void> _addFiles(AppState state) => _takeFiles(state, () => pickFiles(limit: AppState.maxPdfBytes), const []);

  /// Adds pasted [images] to the next turn (D94), as PNG when they are not
  /// PNG, JPEG or GIF. False when none is an image.
  Future<bool> _pasteImages(AppState state, List<Uint8List> images) async {
    final now = DateTime.now();
    final named = [for (final (i, b) in images.indexed) await pastedImage(b, pastedImageName(now, i))];
    final read = [...named.nonNulls];
    if (read.isEmpty) return false;
    await _takeFiles(state, () async => read, [
      if (read.length < named.length) 'An image on the clipboard could not be read.',
    ]);
    return true;
  }

  /// The paste shortcut on the desktop (D94): text on the clipboard pastes
  /// as text; otherwise an image on it is added to the turn.
  Future<bool> _pasteFromClipboard(AppState state) async {
    final text = await Clipboard.getData(Clipboard.kTextPlain);
    if (text?.text?.isNotEmpty ?? false) return false;
    final image = await clipboardImage();
    return image != null && await _pasteImages(state, [image]);
  }

  /// Files are being dragged over the composer.
  bool _dragging = false;

  /// Adds files dropped onto the composer; a folder is left out.
  Future<void> _dropFiles(AppState state, List<DropItem> items) {
    final folders = [
      for (final i in items)
        if (i is DropItemDirectory) '${i.name} is a folder; drop the files in it instead.',
    ];
    return _takeFiles(
      state,
      () => readFiles([...items.where((i) => i is! DropItemDirectory)], limit: AppState.maxPdfBytes),
      folders,
    );
  }

  /// Adds the files [read] returns to the next turn, saying why any was left
  /// out, after [problems] found earlier.
  Future<void> _takeFiles(
    AppState state,
    Future<List<(String, List<int>)>> Function() read,
    List<String> problems,
  ) async {
    final List<(String, List<int>)> files;
    try {
      files = await read();
    } catch (e) {
      if (mounted) showMockSnack(context, 'The files could not be opened: $e');
      return;
    }
    final added = files.isEmpty ? const <String>[] : await state.addPendingFiles(files);
    if (!mounted) return;
    final all = [...problems, ...added];
    if (all.isNotEmpty) showMockSnack(context, all.join('\n'));
    if (files.isNotEmpty) WorkbenchFocus.maybeOf(context)?.composer.requestFocus();
  }

  /// True while Consult checks the Active Roster's connections.
  bool _checking = false;

  /// Checks the connection of every model the prompt goes to, asks about any
  /// that are unreachable, then sends.
  Future<void> _send(AppState state) async {
    if (_checking) return;
    // Consult turns voice input off; what it heard stays in the prompt.
    _voice.stop();
    final invalid = state.validatePrompt(_controller.text);
    if (invalid != null) {
      showMockSnack(context, invalid);
      return;
    }
    setState(() => _checking = true);
    final go = await confirmConsult(context);
    if (!mounted) return;
    setState(() => _checking = false);
    if (!go) return;
    final error = state.sendPrompt(_controller.text);
    if (error != null) {
      showMockSnack(context, error);
    } else {
      _controller.clear();
    }
  }

  /// Puts the prompt Stop handed back into the composer, ahead of anything
  /// typed since.
  void _takeReturnedPrompt(AppState state) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final prompt = state.takeReturnedPrompt();
      if (prompt == null) return;
      final typed = _controller.text.trim();
      _controller.text = typed.isEmpty ? prompt : '$prompt\n\n$typed';
      _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
      WorkbenchFocus.maybeOf(context)?.composer.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = _state = AppScope.of(context);
    if (state.hasReturnedPrompt) _takeReturnedPrompt(state);
    // Discard All cleared the unsent prompt.
    if (state.unsavedDiscards != _discards) {
      _discards = state.unsavedDiscards;
      if (_controller.text.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.clear();
        });
      }
    }
    final count = state.consultRoster.length;
    final reachable = count - state.unreachableInConsultRoster.length;
    if (_voice.active && speechUsesCloud && state.offlineLock) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _voice.stop());
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // One line when the On Device models must share the GPU (step A10).
          if (state.onDeviceModelsTakeTurns)
            Padding(
              key: const Key('gpu-turns-warning'),
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const SolidTriangle(size: 12),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      onDeviceTakeTurnsMessage,
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Adds context to the turn (D91): files to reference, for now.
              PopupMenuButton<void>(
                key: const Key('add-context'),
                tooltip: 'Add context to this turn',
                icon: const Icon(Icons.add),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    key: const Key('add-files'),
                    onTap: () => _addFiles(state),
                    child: const ListTile(
                      leading: Icon(Icons.attach_file),
                      title: Text('Add files…'),
                      subtitle: Text('Text, PDF and image files for the models to reference'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
              composerHelp(state.keymap),
              const SizedBox(width: 4),
              Expanded(
                child: DropTarget(
                  key: const Key('composer-drop'),
                  onDragEntered: (_) => setState(() => _dragging = true),
                  onDragExited: (_) => setState(() => _dragging = false),
                  onDragDone: (details) {
                    setState(() => _dragging = false);
                    _dropFiles(state, details.files);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.blindToPendingImages case final blind when blind.isNotEmpty)
                        Padding(
                          key: const Key('blind-to-images'),
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(
                            children: [
                              const SolidTriangle(size: 12),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${listOfNames([for (final m in blind) state.consultRoster.contains(m) ? m.name : '${m.name} (the Distillation Model)'])} cannot see images, so '
                                  '${blind.length == 1 ? 'it gets' : 'they get'} only their names.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (state.pendingFiles.isNotEmpty) ...[
                        TextFieldTapRegion(
                          child: TurnFileChips(
                            key: const Key('pending-files'),
                            files: state.pendingFiles,
                            onRemove: state.removePendingFile,
                          ),
                        ),
                        const SizedBox(height: 3),
                      ],
                      CallbackShortcuts(
                        bindings: {
                          for (final b in state.keymap.of(AppShortcut.sendPrompt).nonNulls)
                            if (!b.isChord) b.strokes.first.activator: () => _send(state),
                        },
                        child: Actions(
                          actions: {PasteTextIntent: _PasteImageAction(() => _pasteFromClipboard(state))},
                          child: TextField(
                            focusNode: WorkbenchFocus.maybeOf(context)?.composer,
                            key: const Key('composer'),
                            controller: _controller,
                            minLines: 1,
                            maxLines: 6,
                            decoration: InputDecoration(
                              // What is missing before Consult can be used, else
                              // who the prompt goes to.
                              hintText: _dragging
                                  ? 'Drop files to add them to this turn'
                                  : state.consultBlocker ??
                                        [
                                          count == reachable
                                              ? 'Consult with your Active Roster (${countOf(count, 'model')})…'
                                              : 'Consult with your Active Roster ($reachable of $count reachable)…',
                                          if (state.keymap.first(AppShortcut.sendPrompt) case final k?) '   $k to send',
                                        ].join(),
                              border: const OutlineInputBorder(),
                              // Files dragged over the composer can be dropped (D91).
                              enabledBorder: _dragging
                                  ? OutlineInputBorder(
                                      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2),
                                    )
                                  : null,
                              isDense: true,
                              suffixIcon: ListenableBuilder(
                                listenable: _voice,
                                builder: (context, _) =>
                                    _VoiceButton(voice: _voice, onPressed: () => _toggleVoice(state)),
                              ),
                              prefixIcon: IconButton(
                                tooltip: state.ragEnabled
                                    ? 'Long-Term Memory retrieval on (Release 27.3)'
                                    : 'Long-Term Memory retrieval off',
                                icon: Icon(state.ragEnabled ? Icons.psychology : Icons.psychology_outlined, size: 20),
                                onPressed: state.toggleRag,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IntrinsicWidth(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Stop withdraws the turn Consult sent, until its
                    // Distillation has finished.
                    Tooltip(
                      message: state.stoppableTurn != null
                          ? keyHint(context, 'Stop every model and return the prompt', AppShortcut.stopResponses)
                          : 'Stop works after Consult, until the Distillation is complete',
                      child: OutlinedButton.icon(
                        key: const Key('stop-consultation'),
                        onPressed: state.stoppableTurn == null ? null : state.stopConsultation,
                        icon: const Icon(Icons.stop_circle_outlined, size: 16),
                        label: const Text('Stop'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _consultButton(state),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _consultButton(AppState state) => Tooltip(
    message:
        state.consultBlocker ??
        (_longEnough
            ? keyHint(context, 'Send to the Active Roster', AppShortcut.sendPrompt)
            : 'Type at least ${AppState.minPromptLength} characters.'),
    child: FilledButton.icon(
      key: const Key('send'),
      onPressed: _checking || state.consultBlocker != null || !_longEnough ? null : () => _send(state),
      icon: Icon(_checking ? Icons.hourglass_top : Icons.send, size: 16),
      label: Text(_checking ? 'Checking…' : 'Consult'),
    ),
  );
}

/// The microphone at the right end of the prompt composer (D39). While voice
/// input is on, a ring around it counts down to when it turns off.
class _VoiceButton extends StatelessWidget {
  const _VoiceButton({required this.voice, required this.onPressed});

  final VoiceInput voice;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final blocked = speechUsesCloud && state.offlineLock;
    final seconds = state.config.voiceInputSeconds;
    final String tooltip;
    if (voice.active) {
      tooltip = 'Stop voice input (turns off in ${voice.secondsLeft} s, or when you Consult)';
    } else if (!speechAvailable) {
      tooltip = 'This browser has no speech recognition';
    } else if (blocked) {
      tooltip = 'Voice input is off under Offline Lock: the browser may send audio to its speech service';
    } else {
      tooltip = [
        'Voice input: edit as you speak; it turns off after $seconds s or when you Consult',
        if (speechSimulated) ' (simulated in the desktop preview)',
      ].join();
    }
    return IconButton(
      key: const Key('voice-input'),
      tooltip: tooltip,
      isSelected: voice.active,
      onPressed: voice.active || (speechAvailable && !blocked) ? onPressed : null,
      icon: const Icon(Icons.mic_none, size: 20),
      selectedIcon: SizedBox.square(
        dimension: 26,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: CircularProgressIndicator(
                key: const Key('voice-countdown'),
                value: voice.remaining,
                strokeWidth: 2,
                color: scheme.primary,
              ),
            ),
            Icon(Icons.mic, size: 18, color: scheme.primary),
          ],
        ),
      ),
    );
  }
}

/// Confirms deleting a consultation (Panel 2's delete icon): from Alembra's
/// lists, keeping its data, or with its data when the box is checked. Pops
/// with true for "with its data", false for "lists only", null to cancel.
class _DeleteConsultationDialog extends StatefulWidget {
  const _DeleteConsultationDialog({required this.consultation});

  final Conversation consultation;

  @override
  State<_DeleteConsultationDialog> createState() => _DeleteConsultationDialogState();
}

class _DeleteConsultationDialogState extends State<_DeleteConsultationDialog> {
  bool _withData = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = AppScope.of(context);
    final c = widget.consultation;
    final turns = countOf(c.turns.length, 'turn');
    final afterwards = !state.usesDrive
        ? 'This cannot be undone.'
        : state.config.skipTrashOnDelete
        ? 'It is deleted from Google Drive at once, skipping the Trash, and cannot be recovered.'
        : 'Its folder goes to Google Drive\'s Trash, where it can be recovered for 30 days.';
    final refined = c.turns.where((t) => t.refinement != null).length;
    return AlertDialog(
      key: const Key('delete-consultation-dialog'),
      title: Text('Delete “${c.displayTitle}”?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              c.turns.isEmpty
                  ? 'It has no turns yet, so there is nothing to keep.'
                  : 'It leaves every list in Alembra, on every device. Its data ($turns'
                        '${refined == 0 ? '' : ', ${countOf(refined, 'Refinement')} and their Preference Pairs'}) is kept '
                        'in your Preference Store, still counts as training data, and stays in the Dataset view.',
            ),
            if (c.turns.isNotEmpty) ...[
              const SizedBox(height: 12),
              CheckboxListTile(
                key: const Key('delete-consultation-data'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _withData,
                onChanged: (v) => setState(() => _withData = v ?? false),
                title: const Text('Also delete its data'),
                subtitle: Text(
                  state.usesDrive
                      ? 'Its $turns, Refinements and Preference Pairs are erased from this device now, '
                            'and from your other devices when they next sync. $afterwards'
                      : 'Its $turns, Refinements and Preference Pairs are erased. $afterwards',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-delete-consultation'),
          style: _withData
              ? FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.pop(context, _withData),
          child: Text(_withData ? 'Delete with its data' : 'Delete'),
        ),
      ],
    );
  }
}

/// Ctrl+V or Cmd+V in the composer on the desktop (D94): [paste] adds an
/// image from the clipboard when it holds no text; otherwise the prompt's own
/// paste runs. The web pastes through the browser's paste event instead.
class _PasteImageAction extends ContextAction<PasteTextIntent> {
  _PasteImageAction(this.paste);

  final Future<bool> Function() paste;

  @override
  Object? invoke(PasteTextIntent intent, [BuildContext? context]) {
    final pasteText = callingAction;
    paste().then((pasted) {
      if (!pasted) pasteText?.invoke(intent);
    });
    return null;
  }
}

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../connection_health.dart';
import '../keyboard_shortcuts.dart';
import '../workbench.dart';
import '../widgets/common.dart';

// ── Panel 2: Prompt History as a conversation tree ─────────────────────────

class ConversationTree extends StatefulWidget {
  const ConversationTree({super.key});

  @override
  State<ConversationTree> createState() => _ConversationTreeState();
}

class _ConversationTreeState extends State<ConversationTree> {
  final _collapsed = <String>{};

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return Column(
      children: [
        PanelHeader(
          title: 'Prompt History',
          actions: [
            const OpenQuestionBadge('Q4', tooltip: 'How turns carry history forward is open: Q4'),
            IconButton(
              tooltip: keyHint(context, 'New conversation', AppShortcut.newConversation),
              icon: const Icon(Icons.add_comment_outlined, size: 18),
              onPressed: state.newConversation,
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              for (final c in state.conversations) ...[
                InkWell(
                  onTap: () =>
                      setState(() => _collapsed.contains(c.id) ? _collapsed.remove(c.id) : _collapsed.add(c.id)),
                  onDoubleTap: () => state.selectConversation(c.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Row(
                      children: [
                        Icon(_collapsed.contains(c.id) ? Icons.chevron_right : Icons.expand_more, size: 18),
                        const Icon(Icons.forum_outlined, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            c.title,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: c.id == state.selectedConversationId ? FontWeight.w600 : FontWeight.normal,
                            ),
                          ),
                        ),
                        Text('${c.turns.length}', style: theme.textTheme.labelSmall),
                      ],
                    ),
                  ),
                ),
                if (!_collapsed.contains(c.id))
                  for (final t in c.turns)
                    ListTile(
                      dense: true,
                      selected: t.id == state.selectedTurnId,
                      contentPadding: const EdgeInsets.only(left: 40, right: 10),
                      title: Text(t.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${t.responses.where((r) => r.winner).length} winner(s) · ${formatAgo(t.createdAt)}',
                      ),
                      trailing: t.noneAcceptable
                          ? const Icon(Icons.block, size: 14)
                          : t.responses.any((r) => r.winner)
                          ? Icon(Icons.star, size: 14, color: Colors.amber.shade600)
                          : null,
                      onTap: () => state.selectTurn(c.id, t.id),
                    ),
                if (!_collapsed.contains(c.id) && c.turns.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(left: 40, bottom: 8),
                    child: Text('No turns yet', style: TextStyle(fontStyle: FontStyle.italic)),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ── Panel 3: responses, Active Roster row, prompt composer ──────────────────

class ConsultationDetail extends StatelessWidget {
  const ConsultationDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final turn = state.selectedTurn;
    return Column(
      children: [
        PanelHeader(
          title: state.selectedConversation?.title ?? 'Roster Consultation',
          actions: [
            if (state.isStreaming)
              Tooltip(
                message: keyHint(context, 'Stop responses', AppShortcut.stopResponses),
                child: TextButton.icon(
                  onPressed: state.stopStreaming,
                  icon: const Icon(Icons.stop_circle_outlined, size: 16),
                  label: const Text('Stop'),
                ),
              ),
            if (turn != null) ...[
              Tooltip(
                message: 'Record that no response is acceptable',
                child: TextButton.icon(
                  onPressed: state.markNoneAcceptable,
                  icon: Icon(turn.noneAcceptable ? Icons.block : Icons.block_outlined, size: 16),
                  label: const Text('None acceptable'),
                ),
              ),
              const OpenQuestionBadge('Q3', tooltip: 'Multi-Winner pairing and "none acceptable" are open: Q3'),
              const SizedBox(width: 8),
            ],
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
        ),
        Expanded(
          child: turn == null
              ? const EmptyState(
                  icon: Icons.forum_outlined,
                  message:
                      'Type a prompt below to consult your Active Roster.\n'
                      'Responses appear here as tabs, or side by side in Split-Grid View.',
                )
              : _TurnView(turn: turn),
        ),
        const _ActiveRosterRow(),
        const _Composer(),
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
              Expanded(child: SelectableText(turn.prompt, style: theme.textTheme.bodyLarge)),
            ],
          ),
        ),
        if (turn.noneAcceptable)
          MaterialBanner(
            content: const Text('Marked as "none acceptable". No Preference Pairs are recorded for this turn.'),
            actions: [TextButton(onPressed: state.markNoneAcceptable, child: const Text('Undo'))],
          ),
        Expanded(
          child: state.layout == ResponseLayout.tabbed ? _TabbedResponses(turn: turn) : _GridResponses(turn: turn),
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
    final index = state.activeResponseIndex.clamp(0, turn.responses.length - 1);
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
              for (var i = 0; i < turn.responses.length; i++)
                _ResponseTab(response: turn.responses[i], index: i, selected: i == index),
            ],
          ),
        ),
        Expanded(
          child: _ResponseBody(response: turn.responses[index], index: index),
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
              if (response.winner) ...[
                const SizedBox(width: 6),
                Icon(Icons.star, size: 15, color: Colors.amber.shade600),
              ],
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

  @override
  Widget build(BuildContext context) => switch (response.status) {
    ResponseStatus.waiting ||
    ResponseStatus.streaming => const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 2)),
    ResponseStatus.done => const Icon(Icons.check_circle_outline, size: 14),
    ResponseStatus.error => const Icon(Icons.error_outline, size: 14),
  };
}

class _ResponseBody extends StatelessWidget {
  const _ResponseBody({required this.response, required this.index, this.compact = false});

  final ModelResponse response;
  final int index;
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
                if (response.winner) Icon(Icons.star, size: 15, color: Colors.amber.shade600),
              ],
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(compact ? 10 : 16),
            child: SelectableText(
              response.text.isEmpty ? 'Waiting for first token…' : response.text,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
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
                  'First token $latency · ${response.tokens} tokens',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall,
                ),
              ),
              Tooltip(
                message: keyHint(context, response.winner ? 'Unmark Winner' : 'Mark Winner', AppShortcut.markWinner),
                child: response.winner
                    ? FilledButton.tonalIcon(
                        onPressed: () => state.toggleWinner(index),
                        icon: const Icon(Icons.star, size: 16),
                        label: const Text('Winner'),
                      )
                    : OutlinedButton.icon(
                        onPressed: response.status == ResponseStatus.done ? () => state.toggleWinner(index) : null,
                        icon: const Icon(Icons.star_border, size: 16),
                        label: Text(compact ? 'Winner' : 'Mark Winner'),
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
    final n = turn.responses.length;
    final columns = n <= 3 ? n : 2;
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
                            child: _ResponseBody(
                              response: turn.responses[r * columns + c],
                              index: r * columns + c,
                              compact: true,
                            ),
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

class _ActiveRosterRow extends StatelessWidget {
  const _ActiveRosterRow();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          // The Model Inventory glyph from the activity bar and its label form one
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
                  // Only models checked in the Model Inventory appear here.
                  for (final m in state.rosterBar)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _RosterChip(model: m),
                    ),
                  if (state.rosterBar.isEmpty)
                    Text(
                      'Check models in the Roster column of the Model Inventory to add them here',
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
    final blocked = state.offlineLock && type == LlmType.frontier;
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
              SolidTriangle(key: ValueKey('unreachable-badge-${model.id}'), size: 15, color: foreground),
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
        visualDensity: VisualDensity.compact,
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

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// True while Consult checks the Active Roster's connections.
  bool _checking = false;

  /// Checks the connection of every model the prompt goes to, asks about any
  /// that are unreachable, then sends.
  Future<void> _send(AppState state) async {
    if (_checking) return;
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final count = state.consultRoster.length;
    final reachable = count - state.unreachableInConsultRoster.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: CallbackShortcuts(
              bindings: {
                for (final b in state.keymap.of(AppShortcut.sendPrompt).nonNulls)
                  if (!b.isChord) b.strokes.first.activator: () => _send(state),
              },
              child: TextField(
                focusNode: WorkbenchFocus.maybeOf(context)?.composer,
                key: const Key('composer'),
                controller: _controller,
                minLines: 1,
                maxLines: 6,
                decoration: InputDecoration(
                  hintText: [
                    count == reachable
                        ? 'Ask your Active Roster ($count models)…'
                        : 'Ask your Active Roster ($reachable of $count reachable)…',
                    if (state.keymap.first(AppShortcut.sendPrompt) case final k?) '   $k to send',
                  ].join(),
                  border: const OutlineInputBorder(),
                  isDense: true,
                  prefixIcon: Tooltip(
                    message: state.ragEnabled
                        ? 'Long-Term Memory retrieval on (Release 27.3)'
                        : 'Long-Term Memory retrieval off',
                    child: IconButton(
                      icon: Icon(state.ragEnabled ? Icons.psychology : Icons.psychology_outlined, size: 20),
                      onPressed: state.toggleRag,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: keyHint(context, 'Send to the Active Roster', AppShortcut.sendPrompt),
            child: FilledButton.icon(
              key: const Key('send'),
              onPressed: _checking ? null : () => _send(state),
              icon: Icon(_checking ? Icons.hourglass_top : Icons.send, size: 16),
              label: Text(_checking ? 'Checking…' : 'Consult'),
            ),
          ),
        ],
      ),
    );
  }
}

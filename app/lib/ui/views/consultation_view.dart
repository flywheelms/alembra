import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../platform/speech_input.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../connection_health.dart';
import '../keyboard_shortcuts.dart';
import '../voice_input.dart';
import '../workbench.dart';
import '../widgets/common.dart';
import 'add_on_device_model.dart' show showAddOnDeviceModel;

// ── Panel 2: Collaboration History as a conversation tree ──────────────────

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
          title: 'Collaboration History',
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
                            c.displayTitle,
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
                        [
                          '${t.responses.where((r) => r.winner).length} winner(s)',
                          if (t.refinedWinner != null) 'refined',
                          formatAgo(t.createdAt),
                        ].join(' · '),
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
      if (!_focus.hasFocus && _editing) _commit();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    final state = AppScope.of(context);
    state.describeConsultation(_controller.text);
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

    if (title.isNotEmpty && !_editing) {
      return Row(
        children: [
          Flexible(
            child: Text(
              title.toUpperCase(),
              key: const Key('consultation-title'),
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          IconButton(
            key: const Key('edit-consultation-title'),
            tooltip: 'Edit description',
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
        decoration: const InputDecoration(
          hintText: Conversation.newConversationTitle,
          isDense: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(vertical: 8),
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
    final turn = state.selectedTurn;
    return Column(
      children: [
        PanelHeader(
          title: state.selectedConversation?.displayTitle ?? Conversation.newConversationTitle,
          titleWidget: const _ConsultationTitle(),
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
                      'Each model\'s response gets a tab under Models; Summary and Refinement have their own tabs.',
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
/// Summary and Refinement. They keep the models apart from the Summary and the
/// Refinement. A new prompt opens on Models.
class _SectionRail extends StatelessWidget {
  const _SectionRail({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    bool running(ResponseStatus s) => s == ResponseStatus.waiting || s == ResponseStatus.streaming;
    return Container(
      width: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        border: Border(left: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        children: [
          for (final s in ConsultationSection.values)
            _SectionTab(
              section: s,
              selected: state.section == s,
              tooltip: switch (s) {
                ConsultationSection.models => 'Each model\'s response, in tabs or Split-Grid View',
                ConsultationSection.summary => 'The Consultation LLM\'s analysis of the responses',
                ConsultationSection.refinement =>
                  'Highlight elements from the best answers and refine them with your own knowledge and judgment: the only training material',
              },
              busy: switch (s) {
                ConsultationSection.models => turn.responses.any((r) => running(r.status)),
                ConsultationSection.summary => turn.summaryStatus == ResponseStatus.streaming,
                ConsultationSection.refinement => false,
              },
              marked: s == ConsultationSection.refinement && turn.refinedWinner != null,
              onTap: () => state.selectSection(s),
            ),
        ],
      ),
    );
  }
}

class _SectionTab extends StatelessWidget {
  const _SectionTab({
    required this.section,
    required this.selected,
    required this.tooltip,
    required this.busy,
    required this.marked,
    required this.onTap,
  });

  final ConsultationSection section;
  final bool selected;
  final String tooltip;
  final bool busy;

  /// Shows the Winner color: a Refinement is saved.
  final bool marked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final icon = switch (section) {
      ConsultationSection.models => Icons.hub_outlined,
      ConsultationSection.summary => Icons.insights_outlined,
      ConsultationSection.refinement => Icons.edit_note,
    };
    return Tooltip(
      message: tooltip,
      preferBelow: false,
      child: InkWell(
        key: ValueKey('section-${section.name}'),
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
              if (busy)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Icon(icon, size: 18, color: marked ? Colors.amber.shade600 : null),
              const SizedBox(height: 8),
              RotatedBox(
                quarterTurns: 1,
                child: Text(
                  section.label,
                  style: TextStyle(fontWeight: selected ? FontWeight.w600 : FontWeight.normal),
                ),
              ),
            ],
          ),
        ),
      ),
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
        Expanded(
          child: _ResponseBody(response: turn.responses[index], index: index),
        ),
      ],
    );
  }
}

/// The Summary tab: the Consultation LLM's analysis of the responses.
class _SummaryBody extends StatelessWidget {
  const _SummaryBody({required this.turn});

  final Turn turn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final text = switch (turn.summaryStatus) {
      _ when turn.summary.isNotEmpty => turn.summary,
      ResponseStatus.waiting => 'The Consultation LLM analyzes the responses once they have all arrived.',
      ResponseStatus.streaming => 'Analyzing…',
      _ => 'No analysis: the responses were stopped before the Consultation LLM ran.',
    };
    return Column(
      key: const ValueKey('summary-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              const Icon(Icons.insights_outlined, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Consultation LLM: analysis of ${turn.responses.length} responses',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const OpenQuestionBadge('Q38', tooltip: 'Which model is the Consultation LLM, and when it runs: Q38'),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(text, style: theme.textTheme.bodyMedium?.copyWith(height: 1.5)),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: theme.dividerColor)),
          ),
          child: Text(
            'Model output: never training material. Highlight the elements you agree with to build your Refinement.',
            style: theme.textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}

/// The Refinement tab: the user highlights elements from the best answers and refines them. Only a saved Refinement, a
/// Refined Winner, becomes training material (D28); any edit qualifies (Q37).
class _RefinementBody extends StatefulWidget {
  const _RefinementBody({super.key, required this.turn});

  final Turn turn;

  @override
  State<_RefinementBody> createState() => _RefinementBodyState();
}

class _RefinementBodyState extends State<_RefinementBody> {
  late final TextEditingController _controller;

  /// The Winner being refined.
  String? _baseModelId;

  @override
  void initState() {
    super.initState();
    final t = widget.turn;
    final saved = t.refinement;
    final winner = t.responses.where((r) => r.winner).firstOrNull;
    _baseModelId = saved?.baseModelId ?? winner?.modelId;
    _controller = TextEditingController(text: saved?.text ?? winner?.text ?? '');
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _startFrom(ModelResponse winner) {
    _baseModelId = winner.modelId;
    _controller.text = winner.text;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final t = widget.turn;
    final winners = t.responses.where((r) => r.winner).toList();
    final base = winners.where((r) => r.modelId == _baseModelId).firstOrNull;
    final saved = t.refinement;
    final isSaved = saved != null && saved.text == _controller.text.trim() && saved.baseModelId == _baseModelId;
    final error = state.validateRefinement(_controller.text, _baseModelId);
    final pairCount = state.pairs.where((p) => p.turnId == t.id).length;
    final status = isSaved && t.refinedWinner != null
        ? 'Saved: a Refined Winner with $pairCount Preference Pairs.'
        : error ?? 'Unsaved changes. Saving makes this a Refined Winner: training material.';
    return Column(
      key: const ValueKey('refinement-body'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          color: theme.colorScheme.surfaceContainerLow,
          child: Row(
            children: [
              const Icon(Icons.edit_note, size: 18),
              const SizedBox(width: 6),
              if (winners.isEmpty)
                const Expanded(
                  child: Text('Refinement: mark the best answers as Winners, then highlight elements in them'),
                )
              else ...[
                const Text('Starting from'),
                const SizedBox(width: 8),
                Flexible(
                  child: DropdownButton<String>(
                    key: const ValueKey('refinement-base'),
                    value: base?.modelId,
                    hint: const Text('Choose a Winner'),
                    isDense: true,
                    isExpanded: true,
                    underline: const SizedBox(),
                    items: [
                      for (final w in winners)
                        DropdownMenuItem(
                          value: w.modelId,
                          child: Text(state.responseLabel(w), overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (id) => setState(() => _baseModelId = id),
                  ),
                ),
                const SizedBox(width: 8),
                Tooltip(
                  message: 'Replace your text with the chosen Winner\'s',
                  child: TextButton(
                    onPressed: base == null ? null : () => _startFrom(base),
                    child: const Text('Start from Winner'),
                  ),
                ),
              ],
              const OpenQuestionBadge('Q37', tooltip: 'For now any edit qualifies; stricter criteria come later: Q37'),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              key: const ValueKey('refinement-editor'),
              controller: _controller,
              expands: true,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              decoration: const InputDecoration(
                hintText:
                    'Highlight elements from the best answers and refine them with your own knowledge and judgment: correct them, add what only you know.',
                border: OutlineInputBorder(),
              ),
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
                    if (base != null) _startFrom(base);
                  },
                  child: const Text('Discard'),
                ),
              const SizedBox(width: 6),
              FilledButton.icon(
                key: const ValueKey('save-refinement'),
                onPressed: error != null || isSaved
                    ? null
                    : () {
                        final e = state.saveRefinement(_controller.text, _baseModelId);
                        if (e != null) showMockSnack(context, e);
                      },
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Save Refinement'),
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
    // The same monochrome shapes as connection status (D19): a solid circle
    // when the response is complete, a solid square when it failed (D40).
    ResponseStatus.done => const Icon(Icons.circle, key: ValueKey('response-done'), size: 12),
    ResponseStatus.error => const Icon(Icons.square, key: ValueKey('response-error'), size: 12),
  };
}

/// A failed response in plain words, with quick actions for an On Device
/// model (step A11).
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
    final actions = <Widget>[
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (response.status == ResponseStatus.error) ...[
                  ResponseFailureCard(response: response),
                  if (response.text.isNotEmpty) const SizedBox(height: 12),
                ],
                if (response.text.isNotEmpty || response.status != ResponseStatus.error)
                  SelectableText(
                    response.text.isEmpty ? 'Waiting for first token…' : response.text,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                  ),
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
    final cells = <Widget>[
      for (var i = 0; i < turn.responses.length; i++)
        _ResponseBody(response: turn.responses[i], index: i, compact: true),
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

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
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
                            ? 'Consult with your Active Roster ($count models)…'
                            : 'Consult with your Active Roster ($reachable of $count reachable)…',
                        if (state.keymap.first(AppShortcut.sendPrompt) case final k?) '   $k to send',
                      ].join(),
                      border: const OutlineInputBorder(),
                      isDense: true,
                      suffixIcon: ListenableBuilder(
                        listenable: _voice,
                        builder: (context, _) => _VoiceButton(voice: _voice, onPressed: () => _toggleVoice(state)),
                      ),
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
        ],
      ),
    );
  }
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

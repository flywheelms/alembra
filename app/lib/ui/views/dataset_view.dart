import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../links.dart';
import '../widgets/common.dart';
import '../widgets/refinement_icon.dart';
import '../widgets/turn_files.dart';

// ── Panel 2: datasets, one per consultation ────────────────────────────────

/// Dataset Panel 2: one dataset per consultation with turns, searchable by
/// description, tags or import source, as its Search drop-down picks (D79, D83). Opened from a consultation, the
/// search holds its description and lists only it.
class DatasetList extends StatefulWidget {
  const DatasetList({super.key});

  @override
  State<DatasetList> createState() => _DatasetListState();
}

class _DatasetListState extends State<DatasetList> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // The search follows the state, which a consultation can fill.
    if (_search.text != state.datasetSearch) {
      _search.value = TextEditingValue(
        text: state.datasetSearch,
        selection: TextSelection.collapsed(offset: state.datasetSearch.length),
      );
    }
    final shown = state.datasetConsultations;
    final selected = state.datasetConsultation;
    return Column(
      children: [
        PanelHeader(
          title: 'Dataset',
          subtitle: 'By consultation',
          actions: [
            Tooltip(
              message: 'Save the consultations listed here as one JSONL file, to keep or share',
              child: TextButton.icon(
                key: const Key('dataset-export-listed'),
                onPressed: shown.isEmpty ? null : () => _exportConsultations(context, state, shown.length),
                icon: const Icon(Icons.file_download_outlined, size: 16),
                label: const Text('Export JSONL'),
              ),
            ),
          ],
        ),
        // Row 1: what the search matches.
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 0),
          child: Row(
            children: [
              Text('Search:', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButton<DatasetSearchField>(
                  key: const Key('dataset-search-field'),
                  value: state.datasetSearchField,
                  isExpanded: true,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final f in DatasetSearchField.values)
                      DropdownMenuItem(value: f, key: ValueKey('dataset-search-field-${f.name}'), child: Text(f.label)),
                  ],
                  onChanged: (f) {
                    if (f != null) state.setDatasetSearchField(f);
                  },
                ),
              ),
            ],
          ),
        ),
        // Row 2: the search itself.
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          child: TextField(
            key: const Key('dataset-search'),
            controller: _search,
            decoration: InputDecoration(
              hintText: state.datasetSearchField.hint,
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: state.datasetSearch.isEmpty
                  ? null
                  : IconButton(
                      key: const Key('dataset-search-clear'),
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => state.setDatasetSearch(''),
                    ),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
            onChanged: state.setDatasetSearch,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${shown.length} of ${countOf(state.datasetTotal, 'Consultation')}',
              key: const Key('dataset-count'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        Expanded(
          child: shown.isEmpty
              ? const EmptyState(icon: Icons.dataset_outlined, message: 'No consultations match.')
              : ListView(
                  children: [
                    for (final c in shown)
                      ListTile(
                        key: ValueKey('dataset-row-${c.id}'),
                        dense: true,
                        selected: c.id == selected?.id,
                        leading: const Icon(Icons.forum_outlined, size: 18),
                        title: Text(c.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            if (c.isRemoved) 'Deleted from Consultations',
                            countOf(c.turns.length, 'turn'),
                            countOf(c.turns.expand(state.pairsOf).length, 'pair'),
                            if (c.tags.isNotEmpty) c.tags.join(', '),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => state.selectDataset(c.id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Saves the consultations Panel 2 lists as one JSONL file, and says where.
/// Panel 3 saves [only] its consultation the same way.
Future<void> _exportConsultations(BuildContext context, AppState state, int count, {Conversation? only}) async {
  final name = AppState.datasetExportName(DateTime.now(), only: only);
  final where = await textFileSaver(name, state.datasetExportJsonl(only: only));
  if (!context.mounted) return;
  final what = countOf(count, 'consultation');
  showMockSnack(
    context,
    where == null
        ? 'Could not save the file.'
        : where == name
        ? 'Exported $what as $name.'
        : 'Exported $what to $where.',
  );
}

// ── Panel 3: one consultation's dataset ────────────────────────────────────

/// Confirms deleting the consultation's dataset: its turns and all their data,
/// on every device. While the consultation is still listed in the
/// Consultations view, it warns that it leaves that view too.
Future<void> _confirmDeleteDataset(BuildContext context, AppState state, Conversation c) async {
  final theme = Theme.of(context);
  final tab = CollaborationTab.values.where((t) => t.lists(c)).firstOrNull;
  final afterwards = !state.usesDrive
      ? 'This cannot be undone.'
      : state.config.skipTrashOnDelete
      ? 'It is deleted from Google Drive at once, skipping the Trash, and cannot be recovered.'
      : 'Its folder goes to Google Drive\'s Trash, where it can be recovered for 30 days.';
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      key: const Key('dataset-delete-dialog'),
      title: Text('Delete the dataset of “${c.displayTitle}”?'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Its ${countOf(c.turns.length, 'turn')}, with their responses, Distillations, Refinements and '
              'Preference Pairs, are deleted on every device. $afterwards',
            ),
            if (tab != null) ...[
              const SizedBox(height: 12),
              Row(
                key: const Key('dataset-delete-warning'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, size: 20, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'The consultation is also deleted from the Consultations view: it leaves the ${tab.label} '
                      'tab and your consultation history.',
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('dataset-delete-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: theme.colorScheme.error,
            foregroundColor: theme.colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (go == true) state.deleteDataset(c.id);
}

/// Dataset Panel 3: the consultation's tags first, the main thing done here,
/// then its data turn by turn, each turn with everything in it and a way to
/// delete it (D79).
class DatasetDetail extends StatelessWidget {
  const DatasetDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = state.datasetConsultation;
    return Column(
      children: [
        PanelHeader(
          title: c?.displayTitle ?? 'Dataset',
          subtitle: c == null ? null : 'Dataset',
          actions: [
            if (c != null)
              Tooltip(
                message: c.isRemoved
                    ? 'It was deleted from the Consultations view; its data is kept here as training data.'
                    : 'Show it in the Consultation view',
                child: TextButton.icon(
                  key: const Key('dataset-open-consultation'),
                  onPressed: c.isRemoved
                      ? null
                      : () {
                          state.setView(AppView.consultation);
                          state.selectConversation(c.id);
                        },
                  icon: const Icon(Icons.forum_outlined, size: 16),
                  label: const Text('Open consultation'),
                ),
              ),
            if (c != null)
              TextButton.icon(
                key: const Key('dataset-delete'),
                onPressed: () => _confirmDeleteDataset(context, state, c),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete'),
              ),
            if (c != null)
              Tooltip(
                message: 'Save this consultation as a JSONL file, to keep or share',
                child: TextButton.icon(
                  key: const Key('dataset-export-one'),
                  onPressed: () => _exportConsultations(context, state, 1, only: c),
                  icon: const Icon(Icons.file_download_outlined, size: 16),
                  label: const Text('Export JSONL'),
                ),
              ),
          ],
        ),
        Expanded(
          child: c == null
              ? const EmptyState(icon: Icons.dataset_outlined, message: 'Select a consultation.')
              : DetailBody(
                  key: ValueKey('dataset-${c.id}'),
                  children: [
                    if (c.isRemoved)
                      Padding(
                        key: const Key('dataset-removed-note'),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Deleted from the Consultations view. Its data is kept as training data until you '
                                'delete it here.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    _Tags(consultation: c),
                    for (final (i, t) in c.turns.indexed) _TurnData(consultation: c, turn: t, number: i + 1),
                  ],
                ),
        ),
      ],
    );
  }
}

/// The consultation's tags: each can be deleted, and a field adds one, with
/// the tags of other consultations offered.
class _Tags extends StatefulWidget {
  const _Tags({required this.consultation});

  final Conversation consultation;

  @override
  State<_Tags> createState() => _TagsState();
}

class _TagsState extends State<_Tags> {
  final _field = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add(AppState state, String tag) {
    state.addConsultationTag(widget.consultation.id, tag);
    _field.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = widget.consultation;
    final suggestions = state.allConsultationTags.where((t) => !c.tags.contains(t)).take(12).toList();
    return Section(
      key: const Key('dataset-tags'),
      title: 'Tags',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (c.tags.isEmpty)
            Text('No tags yet. Tags find this consultation in search.', style: Theme.of(context).textTheme.bodySmall)
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in c.tags)
                  InputChip(
                    key: ValueKey('tag-$t'),
                    label: Text(t),
                    onDeleted: () => state.removeConsultationTag(c.id, t),
                    deleteButtonTooltipMessage: 'Delete tag',
                  ),
              ],
            ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('add-tag'),
            controller: _field,
            focusNode: _focus,
            decoration: const InputDecoration(
              hintText: 'Add a tag, then press Enter',
              prefixIcon: Icon(Icons.sell_outlined, size: 18),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) => _add(state, v),
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in suggestions)
                  ActionChip(
                    key: ValueKey('suggest-$t'),
                    avatar: const Icon(Icons.add, size: 14),
                    label: Text(t),
                    tooltip: 'Add this tag',
                    onPressed: () => _add(state, t),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Everything in one turn: the prompt, each response, the Distillation, the
/// Refinement and its Preference Pairs, with Delete turn.
class _TurnData extends StatelessWidget {
  const _TurnData({required this.consultation, required this.turn, required this.number});

  final Conversation consultation;
  final Turn turn;
  final int number;

  Future<void> _confirmDelete(BuildContext context, AppState state) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete turn $number?'),
        content: const Text(
          'Its prompt, responses, Distillation, Refinement and Preference Pairs are deleted on every device, '
          'and the consultation no longer shows it. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('delete-turn-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (go == true) state.deleteTurn(consultation.id, turn.id);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final label = theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final distilled = turn.summary.trim().isEmpty ? '' : TurnDistillationParts.parse(turn.summary).distilledResponse;
    final refinement = turn.refinement;
    final pairs = state.pairsOf(turn);
    Widget block(String title, Widget child, {Widget? icon, Widget? action}) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ?icon,
              if (icon != null) const SizedBox(width: 6),
              Text(title, style: label),
              if (action != null) ...[const SizedBox(width: 12), action],
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
    return Section(
      key: ValueKey('dataset-turn-${turn.id}'),
      title: 'Turn $number · ${formatAgo(turn.createdAt)}',
      trailing: IconButton(
        key: ValueKey('delete-turn-${turn.id}'),
        tooltip: 'Delete this turn and its data',
        icon: const Icon(Icons.delete_outline, size: 18),
        onPressed: () => _confirmDelete(context, state),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Prompt', style: label),
          const SizedBox(height: 4),
          SelectableText(turn.prompt),
          if (turn.files.isNotEmpty) ...[const SizedBox(height: 6), TurnFileChips(files: turn.files)],
          for (final r in turn.responses)
            block(
              'Response · ${state.modelById(r.modelId)?.name ?? r.modelId}'
              '${r.status == ResponseStatus.error ? ' · failed' : ''}',
              r.text.trim().isEmpty ? Text('No answer.', style: muted) : SelectableText(r.text),
              icon: const Icon(Icons.smart_toy_outlined, size: 14),
            ),
          block(
            [
              'Distillation',
              if (turn.summaryModelId case final id?) state.modelById(id)?.name ?? id,
              if (distillationVersionLabel(turn.summaryTemplateVersion) case final v?) 'Configuration $v',
            ].join(' · '),
            distilled.trim().isEmpty ? Text('No Distillation.', style: muted) : SelectableText(distilled),
          ),
          block(
            'Refinement',
            refinement == null ? Text('No Refinement saved.', style: muted) : SelectableText(refinement.text),
            icon: RefinementIcon(size: 14, saved: refinement != null),
          ),
          block(
            'Preference Pairs',
            action: pairs.isEmpty
                ? null
                : TextButton.icon(
                    key: ValueKey('approve-all-${turn.id}'),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: pairs.every((p) => p.status == PairStatus.approved)
                        ? null
                        : () => state.approveAllPairs(turn),
                    icon: const Icon(Icons.done_all, size: 16),
                    label: const Text('Approve all'),
                  ),
            pairs.isEmpty
                ? Text(
                    'None: pairs come from a saved Refinement, or else a Distillation by a training-eligible model.',
                    style: muted,
                  )
                : Column(children: [for (final p in pairs) _PairRow(pair: p)]),
          ),
        ],
      ),
    );
  }
}

/// One Preference Pair of a turn: its rejected side's model and status, with
/// Approve, Exclude and Delete.
class _PairRow extends StatelessWidget {
  const _PairRow({required this.pair});

  final PreferencePair pair;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = pair;
    return Row(
      key: ValueKey('pair-${p.id}'),
      children: [
        switch (p.status) {
          PairStatus.pending => const Icon(Icons.pending_outlined, size: 18),
          PairStatus.approved => const Icon(Icons.check_circle, size: 18),
          PairStatus.excluded => const Icon(Icons.remove_circle_outline, size: 18),
        },
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${p.source == PairSource.refinement ? 'Your Refinement' : 'Distillation'} › '
            '${state.modelById(p.rejectedModelId)?.name ?? p.rejectedModelId}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
        TextButton(
          key: ValueKey('approve-${p.id}'),
          onPressed: p.status == PairStatus.approved ? null : () => state.setPairStatus(p, PairStatus.approved),
          child: const Text('Approve'),
        ),
        TextButton(
          key: ValueKey('exclude-${p.id}'),
          onPressed: p.status == PairStatus.excluded ? null : () => state.setPairStatus(p, PairStatus.excluded),
          child: const Text('Exclude'),
        ),
        IconButton(
          tooltip: 'Delete this pair',
          icon: const Icon(Icons.delete_outline, size: 16),
          onPressed: () => state.deletePair(p),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

const _tagOptions = ['architecture', 'writing', 'code', 'strategy', 'style'];

// ── Panel 2: Preference Pairs ──────────────────────────────────────────────

class PairList extends StatelessWidget {
  const PairList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pairs = state.filteredPairs;
    return Column(
      children: [
        const PanelHeader(title: 'Dataset', subtitle: 'Preference Pairs'),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'Search prompts or tags',
              prefixIcon: Icon(Icons.search, size: 18),
              isDense: true,
              border: OutlineInputBorder(),
            ),
            onChanged: state.setPairSearch,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final f in PairFilter.values)
                Padding(
                  padding: EdgeInsets.zero,
                  child: ChoiceChip(
                    label: Text(f.name[0].toUpperCase() + f.name.substring(1)),
                    selected: state.pairFilter == f,
                    onSelected: (_) => state.setPairFilter(f),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: pairs.isEmpty
              ? const EmptyState(icon: Icons.dataset_outlined, message: 'No pairs match.')
              : ListView(
                  children: [
                    for (final p in pairs)
                      ListTile(
                        dense: true,
                        selected: p.id == state.selectedPairId,
                        leading: _StatusIcon(p.status),
                        title: Text(p.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${state.modelById(p.winnerModelId)?.name ?? p.winnerModelId} › '
                          '${state.modelById(p.loserModelId)?.name ?? p.loserModelId}',
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => state.selectPair(p.id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon(this.status);

  final PairStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    PairStatus.pending => const Icon(Icons.pending_outlined, size: 18),
    PairStatus.approved => Icon(Icons.check_circle, size: 18, color: Colors.green.shade400),
    PairStatus.excluded => const Icon(Icons.remove_circle_outline, size: 18, color: Colors.redAccent),
  };
}

// ── Panel 3: pair review and curation ──────────────────────────────────────

class PairDetail extends StatelessWidget {
  const PairDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final p = state.selectedPair;
    final pending = state.pairs.where((x) => x.status == PairStatus.pending).length;
    final readiness = (state.approvedPairCount / state.trainEveryNPairs).clamp(0.0, 1.0);
    return Column(
      children: [
        PanelHeader(
          title: 'Training Data Review',
          actions: [
            const ReleaseBadge('27.1'),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () async {
                final n = await state.exportApproved();
                if (context.mounted) showMockSnack(context, 'Exported $n approved pairs as JSONL (mock).');
              },
              icon: const Icon(Icons.file_download_outlined, size: 16),
              label: const Text('Export JSONL'),
            ),
          ],
        ),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: 'Dataset readiness',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${state.approvedPairCount} approved · $pending pending · ${state.pairs.length} total'),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: readiness),
                    const SizedBox(height: 4),
                    Text(
                      'Next automatic training run at ${state.trainEveryNPairs} approved pairs',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (p == null)
                const EmptyState(icon: Icons.dataset_outlined, message: 'Select a Preference Pair.')
              else ...[
                Section(
                  title: 'Prompt',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => state.setPairStatus(p, PairStatus.approved),
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Approve'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: () => state.setPairStatus(p, PairStatus.excluded),
                        icon: const Icon(Icons.remove_circle_outline, size: 16),
                        label: const Text('Exclude'),
                      ),
                      IconButton(
                        tooltip: 'Delete',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => state.deletePair(p),
                      ),
                    ],
                  ),
                  child: SelectableText(p.prompt),
                ),
                LayoutBuilder(
                  builder: (context, c) {
                    final winner = _ResponseCard(
                      key: ValueKey('${p.id}-winner'),
                      title: 'Winner · ${state.modelById(p.winnerModelId)?.name ?? p.winnerModelId}',
                      text: p.winner,
                      winner: true,
                    );
                    final loser = _ResponseCard(
                      key: ValueKey('${p.id}-loser'),
                      title: 'Loser · ${state.modelById(p.loserModelId)?.name ?? p.loserModelId}',
                      text: p.loser,
                      winner: false,
                    );
                    return c.maxWidth > 700
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: winner),
                              const SizedBox(width: 12),
                              Expanded(child: loser),
                            ],
                          )
                        : Column(children: [winner, loser]);
                  },
                ),
                Section(
                  title: 'Tags',
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in _tagOptions)
                        FilterChip(
                          label: Text(t),
                          selected: p.tags.contains(t),
                          onSelected: (_) => state.toggleTag(p, t),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ResponseCard extends StatelessWidget {
  const _ResponseCard({super.key, required this.title, required this.text, required this.winner});

  final String title;
  final String text;
  final bool winner;

  @override
  Widget build(BuildContext context) => Section(
    title: title,
    trailing: Icon(winner ? Icons.star : Icons.star_border, size: 16, color: winner ? Colors.amber.shade600 : null),
    child: TextFormField(
      initialValue: text,
      minLines: 3,
      maxLines: 10,
      decoration: const InputDecoration(border: OutlineInputBorder(), helperText: 'Editable before training'),
    ),
  );
}

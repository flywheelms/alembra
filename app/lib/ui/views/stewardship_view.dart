import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../help/more_help.dart';

// ── Panel 2: review queue ──────────────────────────────────────────────────

class StewardQueue extends StatelessWidget {
  const StewardQueue({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        PanelHeader(
          title: 'Review Queue',
          subtitle: '${state.stewardQueue.where((s) => s.decision == StewardDecision.pending).length} pending',
        ),
        Expanded(
          child: ListView(
            children: [
              for (final s in state.stewardQueue)
                ListTile(
                  dense: true,
                  selected: s.id == state.selectedStewardItemId,
                  leading: Icon(switch (s.decision) {
                    StewardDecision.pending => Icons.pending_outlined,
                    StewardDecision.approved => Icons.check_circle_outline,
                    StewardDecision.rejected => Icons.cancel_outlined,
                  }, size: 18),
                  title: Text(s.prompt, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${s.submitter} · ${s.role}'),
                  onTap: () => state.selectStewardItem(s.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Panel 3: redaction preview and decision ────────────────────────────────

class StewardDetail extends StatelessWidget {
  const StewardDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final s = state.selectedStewardItem;
    return Column(
      children: [
        PanelHeader(
          title: 'Data Steward Review',
          subtitle: 'Shared Knowledge Cloud (proposed guardrail, Q35)',
          help: stewardshipHelp(),
          actions: [
            const ReleaseBadge('27.4'),
            if (s != null) ...[
              const SizedBox(width: 8),
              Tooltip(
                message: 'The Shared Knowledge Cloud may train on this Refinement',
                child: FilledButton.tonalIcon(
                  onPressed: () => state.decide(s, StewardDecision.approved),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Approve for shared training'),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Keep this Refinement out of shared training',
                child: OutlinedButton.icon(
                  onPressed: () => state.decide(s, StewardDecision.rejected),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Reject'),
                ),
              ),
            ],
          ],
        ),
        Expanded(
          child: s == null
              ? const EmptyState(icon: Icons.verified_user_outlined, message: 'Select an item to review.')
              : DetailBody(
                  children: [
                    Section(
                      title: 'Submitted by',
                      child: Column(
                        children: [
                          InfoRow('Submitter', s.submitter),
                          InfoRow('Role', s.role),
                          InfoRow('Vote weight', s.role == 'Principal' ? '3×' : (s.role == 'Associate' ? '1×' : '2×')),
                          InfoRow('Decision', s.decision.name),
                        ],
                      ),
                    ),
                    Section(
                      title: 'Prompt (after redaction)',
                      child: _Redacted(text: s.prompt, redactions: s.redactions),
                    ),
                    Section(
                      title: 'Refinement (after redaction)',
                      child: _Redacted(text: s.refinement, redactions: s.redactions),
                    ),
                    Section(
                      title: 'Automated PII / entity redaction',
                      child: s.redactions.isEmpty
                          ? const Text('Nothing detected.')
                          : Wrap(spacing: 6, children: [for (final r in s.redactions) Chip(label: Text(r))]),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _Redacted extends StatelessWidget {
  const _Redacted({required this.text, required this.redactions});

  final String text;
  final List<String> redactions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spans = <InlineSpan>[];
    var rest = text;
    while (rest.isNotEmpty) {
      final hits = redactions.map((r) => (r, rest.indexOf(r))).where((h) => h.$2 >= 0).toList()
        ..sort((a, b) => a.$2.compareTo(b.$2));
      if (hits.isEmpty) {
        spans.add(TextSpan(text: rest));
        break;
      }
      final (word, at) = hits.first;
      spans.add(TextSpan(text: rest.substring(0, at)));
      spans.add(
        TextSpan(
          text: '[REDACTED]',
          style: TextStyle(backgroundColor: scheme.errorContainer, color: scheme.onErrorContainer),
        ),
      );
      rest = rest.substring(at + word.length);
    }
    return SelectableText.rich(TextSpan(style: DefaultTextStyle.of(context).style, children: spans));
  }
}

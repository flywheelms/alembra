import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../help/more_help.dart';

IconData _iconFor(MemorySourceKind k) => switch (k) {
  MemorySourceKind.consultations => Icons.forum_outlined,
  MemorySourceKind.geminiTakeout => Icons.cloud_download_outlined,
  MemorySourceKind.claudeExport => Icons.cloud_download_outlined,
  MemorySourceKind.documents => Icons.description_outlined,
};

// ── Panel 2: memory sources ────────────────────────────────────────────────

class MemorySourceList extends StatelessWidget {
  const MemorySourceList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        PanelHeader(
          title: 'Memory Sources',
          subtitle: 'History to recall',
          actions: [
            PopupMenuButton<MemorySourceKind>(
              tooltip: 'Import history',
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              onSelected: (k) => state.importHistory(k, switch (k) {
                MemorySourceKind.geminiTakeout => 'Gemini Takeout (imported)',
                MemorySourceKind.claudeExport => 'Claude export (imported)',
                _ => 'Documents (imported)',
              }),
              itemBuilder: (_) => const [
                PopupMenuItem(value: MemorySourceKind.geminiTakeout, child: Text('Import Gemini (Google Takeout)')),
                PopupMenuItem(value: MemorySourceKind.claudeExport, child: Text('Import Claude data export')),
                PopupMenuItem(value: MemorySourceKind.documents, child: Text('Add documents')),
              ],
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              for (final m in state.memorySources)
                ListTile(
                  dense: true,
                  selected: m.id == state.selectedMemorySourceId,
                  leading: Icon(_iconFor(m.kind), size: 18),
                  title: Text(m.name),
                  subtitle: Text('${m.items} items · indexed ${formatAgo(m.lastIndexed)}'),
                  trailing: Tooltip(
                    message: m.enabled
                        ? 'Included in Long-Term Memory retrieval. Turn off to leave it out.'
                        : 'Left out of Long-Term Memory retrieval. Turn on to include it.',
                    child: Switch(
                      key: Key('memory-source-switch-${m.id}'),
                      value: m.enabled,
                      onChanged: (_) => state.toggleMemorySource(m),
                    ),
                  ),
                  onTap: () => state.selectMemorySource(m.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Panel 3: source details, RAG, Re-Hydration ─────────────────────────────

class MemoryDetail extends StatelessWidget {
  const MemoryDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = state.selectedMemorySource;
    return Column(
      children: [
        PanelHeader(
          title: 'Long-Term Memory',
          subtitle: 'Past answers added to prompts',
          help: memoryHelp(),
          actions: const [ReleaseBadge('27.3')],
        ),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: 'Retrieval',
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use Long-Term Memory in consultations'),
                  subtitle: const Text('Retrieved context is cited inline in responses'),
                  value: state.ragEnabled,
                  onChanged: (_) => state.toggleRag(),
                ),
              ),
              if (m != null)
                Section(
                  title: m.name,
                  child: Column(
                    children: [
                      InfoRow('Items indexed', '${m.items}'),
                      InfoRow('Last indexed', formatAgo(m.lastIndexed)),
                      InfoRow('Included in retrieval', m.enabled ? 'Yes' : 'No'),
                      InfoRow('PII scrubbing', 'Applied before indexing'),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Tooltip(
                          message: 'Read this source again and rebuild its part of the index, to pick up what changed',
                          child: OutlinedButton.icon(
                            onPressed: () => showMockSnack(context, 'Re-indexing ${m.name} (mock).'),
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Re-index'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Section(
                title: 'Base Model Re-Hydration',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New open-weight base models for your Knowledge Cloud. Re-Hydration replays your approved '
                      'Refinements onto the new base model on cloud GPU compute.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    for (final r in state.baseModelFeed)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.new_releases_outlined),
                        title: Text(r.name),
                        subtitle: Text('${r.parameters} · ${r.vramGb} GB VRAM · released ${formatAgo(r.released)}'),
                        trailing: state.rehydratingModel == r.name
                            ? const Chip(label: Text('Scheduled tonight'))
                            : Tooltip(
                                message:
                                    'Train this new base model on your approved Refinements, overnight on cloud GPUs',
                                child: OutlinedButton(
                                  onPressed: () => state.rehydrate(r),
                                  child: const Text('Re-hydrate'),
                                ),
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

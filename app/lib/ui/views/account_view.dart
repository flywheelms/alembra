import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

// ── Panel 2: account sections ──────────────────────────────────────────────

class AccountList extends StatelessWidget {
  const AccountList({super.key});

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const PanelHeader(title: 'Account'),
      Expanded(
        child: ListView(
          children: const [
            ListTile(dense: true, leading: Icon(Icons.business, size: 18), title: Text('Organization')),
            ListTile(dense: true, leading: Icon(Icons.sync, size: 18), title: Text('Sync status')),
            ListTile(dense: true, leading: Icon(Icons.groups_outlined, size: 18), title: Text('Published Team LLMs')),
          ],
        ),
      ),
    ],
  );
}

// ── Panel 3: AlembraTeam account details ───────────────────────────────────

class AccountDetail extends StatelessWidget {
  const AccountDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final team = state.roster.where((m) => m.llmType == LlmType.sharedCloud);
    final pending = state.pairs.where((p) => p.status == PairStatus.pending).length;
    return Column(
      children: [
        const PanelHeader(title: 'Account', subtitle: 'AlembraTeam', actions: [ReleaseBadge('27.4')]),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: 'Organization',
                child: Column(
                  children: [
                    const InfoRow('Organization', 'Acme Consulting (sample)'),
                    const InfoRow('Signed in as', 'you@example.com'),
                    InfoRow('Role', state.config.isDataSteward ? 'Data Steward' : 'Member'),
                    InfoRow('AlembraEnterprise endpoint', state.config.gatewayUrl),
                  ],
                ),
              ),
              Section(
                title: 'Sync status',
                child: Column(
                  children: [
                    InfoRow('Preference Pairs awaiting upload', '$pending'),
                    const InfoRow('Last sync', '2 minutes ago'),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => showMockSnack(context, 'Synced with AlembraEnterprise (mock).'),
                        icon: const Icon(Icons.sync, size: 16),
                        label: const Text('Sync now'),
                      ),
                    ),
                  ],
                ),
              ),
              Section(
                title: 'Published Team LLMs',
                child: Column(
                  children: [
                    for (final m in team)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.groups_outlined),
                        title: Text(m.name),
                        subtitle: Text(m.provider),
                        trailing: Text(m.active ? 'In Active Roster' : 'Available'),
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

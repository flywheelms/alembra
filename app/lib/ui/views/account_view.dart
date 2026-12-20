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
            ListTile(
              dense: true,
              leading: Icon(Icons.person_outline, size: 18),
              title: Text('Personal Knowledge Cloud'),
            ),
            ListTile(
              dense: true,
              leading: Icon(Icons.groups_outlined, size: 18),
              title: Text('Shared Knowledge Clouds'),
            ),
          ],
        ),
      ),
    ],
  );
}

// ── Panel 3: Knowledge Cloud connections and memberships ───────────────────

class AccountDetail extends StatelessWidget {
  const AccountDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final personal = state.roster.where((m) => m.llmType == LlmType.personalKnowledgeCloud);
    final shared = state.roster.where((m) => m.llmType == LlmType.sharedKnowledgeCloud);
    return Column(
      children: [
        const PanelHeader(
          title: 'Account',
          subtitle: 'Knowledge Cloud connections and memberships',
          actions: [ReleaseBadge('27.2')],
        ),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: 'Personal Knowledge Cloud',
                trailing: const OpenQuestionBadge('Q31', tooltip: 'What the Alembra-hosted option is: Q31'),
                child: Column(
                  children: [
                    const InfoRow('Runs in', 'Your own Google Cloud account (sample project)'),
                    InfoRow('Gateway', state.config.gatewayUrl),
                    const InfoRow('Signed in as', 'you@example.com'),
                    for (final m in personal) InfoRow('Knowledge Cloud LLM', m.name),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            showMockSnack(context, 'Deploying to Google Cloud is planned for 27.2 (mock).'),
                        icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                        label: const Text('Deploy to Google Cloud'),
                      ),
                    ),
                  ],
                ),
              ),
              Section(
                title: 'Shared Knowledge Clouds',
                trailing: const OpenQuestionBadge('Q35', tooltip: 'Membership and guardrails are open: Q35'),
                child: Column(
                  children: [
                    const InfoRow('Organization', 'Acme Consulting (sample)'),
                    InfoRow('Role', state.config.isDataSteward ? 'Data Steward' : 'Member'),
                    for (final m in shared)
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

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
              leading: Icon(Icons.account_circle_outlined, size: 18),
              title: Text('Google account'),
            ),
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
              const _GoogleAccountSection(),
              Section(
                title: 'Personal Knowledge Cloud',
                trailing: const OpenQuestionBadge('Q31', tooltip: 'What the Alembra-hosted option is: Q31'),
                child: Column(
                  children: [
                    const InfoRow('Runs in', 'Your own Google Cloud account (sample project)'),
                    InfoRow('Gateway', state.config.gatewayUrl),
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

/// The Google account signed in on this device (D49), with Sign out.
class _GoogleAccountSection extends StatelessWidget {
  const _GoogleAccountSection();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final account = state.account;
    return Section(
      title: 'Google account',
      child: switch (account) {
        final account? => Row(
          key: const Key('google-account'),
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                account.displayName.characters.first.toUpperCase(),
                style: TextStyle(color: theme.colorScheme.onPrimaryContainer),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(account.displayName, style: theme.textTheme.titleSmall),
                  Text(account.email, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            OutlinedButton.icon(
              key: const Key('sign-out'),
              onPressed: () => confirmSignOut(context),
              icon: const Icon(Icons.logout, size: 16),
              label: const Text('Sign out'),
            ),
          ],
        ),
        null => Text(
          key: const Key('no-google-account'),
          state.services.publicPreview
              ? 'This preview runs without an account, on sample data, and saves nothing.'
              : 'Google sign-in is not set up in this build, so it runs without an account.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      },
    );
  }
}

/// Asks before signing out, and warns when changes have not reached Drive.
Future<void> confirmSignOut(BuildContext context) async {
  final state = AppScope.of(context);
  final pending = state.pendingUploads;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sign out of Google?'),
      content: Text(
        pending == 0
            ? 'Alembra will ask you to sign in again before you can use it.'
            : '$pending ${pending == 1 ? 'change has' : 'changes have'} not been saved to Google Drive yet, '
                  'and will be lost if you sign out now.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-sign-out'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (ok ?? false) await state.signOut();
}

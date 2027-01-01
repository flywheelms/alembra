import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/firestore/config_sync.dart';
import '../../data/firestore/firestore_project.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../links.dart';
import '../widgets/common.dart';
import '../help/more_help.dart';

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
            ListTile(dense: true, leading: Icon(Icons.add_to_drive_outlined, size: 18), title: Text('Google Drive')),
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
            ListTile(dense: true, leading: Icon(Icons.policy_outlined, size: 18), title: Text('Privacy and terms')),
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
              if (state.account != null && state.services.driveRoot != null) ...[
                const _GoogleDriveSection(),
                const _FirestoreSection(),
                const _DataProtectionSection(),
              ],
              Section(
                title: 'Personal Knowledge Cloud',
                titleAction: knowledgeCloudsHelp(),
                trailing: const OpenQuestionBadge('Q31', tooltip: 'What the Alembra-hosted option is: Q31'),
                child: Column(
                  children: [
                    const InfoRow('Runs in', 'Your own Google Cloud account (sample project)'),
                    InfoRow('Gateway', state.config.gatewayUrl),
                    for (final m in personal) InfoRow('Knowledge Cloud LLM', m.name),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Tooltip(
                        message: 'Set up your Personal Knowledge Cloud in your own Google Cloud account (planned)',
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              showMockSnack(context, 'Deploying to Google Cloud is planned for 27.2 (mock).'),
                          icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                          label: const Text('Deploy to Google Cloud'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Section(
                title: 'Shared Knowledge Clouds',
                titleAction: knowledgeCloudsHelp(key: 'shared-knowledge-clouds-help'),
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
              const _PrivacySection(),
            ],
          ),
        ),
      ],
    );
  }
}

/// Alembra's privacy policy and terms, and, when signed in, where to see or
/// remove Alembra's access to the Google account.
class _PrivacySection extends StatelessWidget {
  const _PrivacySection();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final signedIn = AppScope.of(context).account != null;
    return Section(
      title: 'Privacy and terms',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Alembra keeps your work on this device and in your own Google Drive. The Alembra project receives '
            'none of it.',
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('account-privacy'),
                onPressed: () => urlOpener(privacyUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Privacy policy'),
              ),
              OutlinedButton.icon(
                key: const Key('account-terms'),
                onPressed: () => urlOpener(termsUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('Terms of service'),
              ),
              if (signedIn)
                Tooltip(
                  message: 'Opens your Google Account in the browser, where you can see or remove Alembra\'s access',
                  child: OutlinedButton.icon(
                    key: const Key('account-google-connections'),
                    onPressed: () => urlOpener(googleConnectionsUrl),
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: const Text('Manage access in your Google Account'),
                  ),
                ),
            ],
          ),
        ],
      ),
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
        null => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              key: const Key('no-google-account'),
              state.services.publicPreview
                  ? 'This preview runs without an account, on sample data, and saves nothing.'
                  : 'Not signed in: this is the non-functional UX review, on sample data, and nothing is saved.',
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (state.uxReview) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const Key('account-initial-setup'),
                onPressed: state.showInitialSetup,
                icon: const Icon(Icons.settings_suggest_outlined, size: 16),
                label: const Text('Initial Setup'),
              ),
            ],
          ],
        ),
      },
    );
  }
}

/// Firestore in the user's own Google Cloud project, where settings and the
/// Model Library are kept so they follow the user to every device (D75).
class _FirestoreSection extends StatefulWidget {
  const _FirestoreSection();

  @override
  State<_FirestoreSection> createState() => _FirestoreSectionState();
}

class _FirestoreSectionState extends State<_FirestoreSection> {
  late final _project = TextEditingController(text: AppScope.of(context).firestoreProjectId);
  String? _error;

  @override
  void dispose() {
    _project.dispose();
    super.dispose();
  }

  /// Whether the box differs from the saved project ID: Save needs a change.
  bool _changed(AppState state) => _project.text.trim() != state.firestoreProjectId;

  void _save(AppState state) {
    if (!_changed(state)) return;
    final error = checkProjectId(_project.text);
    setState(() => _error = error);
    if (error == null) unawaited(state.setFirestoreProject(_project.text));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final project = state.firestoreProjectId;
    final status = state.firestoreStatus;
    // The web's hourly re-authorization, not a missing permission.
    final reauth = state.googleReauthNeeded && status.tokenExpired;
    final (IconData icon, String text) = switch (status.state) {
      FirestoreState.notConfigured => (
        Icons.settings_outlined,
        'Enter the Google Cloud project where you turned on Firestore. Until then, your settings and '
            'Model Library stay on this device.',
      ),
      FirestoreState.connecting => (Icons.sync, 'Connecting to Firestore…'),
      FirestoreState.ready => (
        Icons.cloud_done_outlined,
        'Connected. Your settings and Model Library follow you to every device.',
      ),
      FirestoreState.accessNeeded when reauth => (Icons.key_outlined, reauthMessage),
      FirestoreState.accessNeeded => (Icons.key_outlined, 'Allow Alembra to use Firestore in your project.'),
      FirestoreState.notSetUp => (Icons.error_outline, status.message ?? 'Firestore is not set up in this project.'),
      FirestoreState.offline => (Icons.wifi_off, 'Firestore cannot be reached. Check the network.'),
      FirestoreState.offlineLock => (Icons.lock, 'Waiting: Offline Lock is on.'),
      FirestoreState.failed => (Icons.error_outline, status.message ?? 'Firestore could not be used.'),
    };
    final bad = status.state == FirestoreState.notSetUp || status.state == FirestoreState.failed;
    final color = bad ? theme.colorScheme.error : null;
    String console(String page) =>
        'https://console.cloud.google.com/$page${project.isEmpty ? '' : '?project=$project'}';
    return Section(
      title: 'Firestore',
      titleAction: firestoreHelp(),
      child: Column(
        key: const Key('firestore'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  key: const Key('firestore-status'),
                  style: TextStyle(color: color),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('firestore-project'),
                  controller: _project,
                  decoration: InputDecoration(
                    labelText: 'Google Cloud project ID',
                    hintText: 'alembra-12345',
                    helperText: "Your project's ID, not its name, as the Google Cloud console shows it.",
                    helperMaxLines: 2,
                    errorText: _error,
                    errorMaxLines: 3,
                    isDense: true,
                  ),
                  onSubmitted: (_) => _save(state),
                ),
              ),
              const SizedBox(width: 8),
              ListenableBuilder(
                listenable: _project,
                builder: (context, _) => FilledButton(
                  key: const Key('save-firestore-project'),
                  onPressed: _changed(state) ? () => _save(state) : null,
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (status.state == FirestoreState.accessNeeded)
                FilledButton.icon(
                  key: const Key('allow-firestore'),
                  // One click allows Drive and Firestore together.
                  onPressed: state.allowGoogleAccess,
                  icon: const Icon(Icons.key_outlined, size: 16),
                  label: Text(reauth ? 'Re-authorize' : 'Allow access'),
                ),
              if (status.state case FirestoreState.offline || FirestoreState.failed || FirestoreState.notSetUp)
                OutlinedButton.icon(
                  key: const Key('retry-firestore'),
                  onPressed: state.connectFirestore,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Try again'),
                ),
              if (status.state case FirestoreState.notConfigured || FirestoreState.notSetUp) ...[
                OutlinedButton.icon(
                  onPressed: () => urlOpener(console('apis/library/firestore.googleapis.com')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('1. Turn on the API'),
                ),
                OutlinedButton.icon(
                  onPressed: () => urlOpener(console('firestore')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('2. Create the database'),
                ),
                OutlinedButton.icon(
                  onPressed: () => urlOpener(console('auth/scopes')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('3. Add the datastore scope'),
                ),
              ],
              if (status.state == FirestoreState.ready)
                OutlinedButton.icon(
                  key: const Key('open-firestore'),
                  onPressed: () => urlOpener(console('firestore/databases/-default-/data')),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open in Google Cloud'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings that tighten how the user's data is handled, each off by
/// default and each saying what it means in either position (D72, D74).
class _DataProtectionSection extends StatelessWidget {
  const _DataProtectionSection();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final config = state.config;
    return Section(
      title: 'Data protection',
      child: Column(
        key: const Key('data-protection'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Each setting is off by default. Turn them on for data that must be tightly controlled.'),
          const SizedBox(height: 4),
          _Setting(
            key: const Key('skip-trash-on-delete'),
            explanationKey: const Key('skip-trash-explanation'),
            value: config.skipTrashOnDelete,
            onChanged: state.setSkipTrashOnDelete,
            title: 'Skip the Trash when deleting',
            explanation: config.skipTrashOnDelete
                ? 'A consultation you delete with its data is deleted from Google Drive at once. '
                      'It cannot be recovered from the Trash.'
                : 'A consultation you delete with its data goes to Google Drive\'s Trash, '
                      'where it can be recovered for 30 days.',
          ),
          _Setting(
            key: const Key('wipe-on-sign-out'),
            explanationKey: const Key('wipe-on-sign-out-explanation'),
            value: config.wipeLocalCopyOnSignOut,
            onChanged: state.setWipeLocalCopyOnSignOut,
            title: "Erase this device's copy when signing out",
            explanation: config.wipeLocalCopyOnSignOut
                ? "Signing out erases this device's copy of your consultations, settings and Model Library. "
                      'Signing in again downloads them from Google Drive and Firestore.'
                : 'This device keeps its copy of your consultations, settings and Model Library after you sign out, '
                      'so signing in again opens them at once.',
          ),
        ],
      ),
    );
  }
}

class _Setting extends StatelessWidget {
  const _Setting({
    super.key,
    required this.explanationKey,
    required this.value,
    required this.onChanged,
    required this.title,
    required this.explanation,
  });

  final Key explanationKey;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String explanation;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    dense: true,
    value: value,
    onChanged: onChanged,
    title: Text(title),
    subtitle: Text(explanation, key: explanationKey),
  );
}

/// Asks before signing out, and warns when changes have not reached Drive.
/// [beforeSignOut] runs once the user confirms, before signing out: About
/// Alembra closes itself there.
Future<void> confirmSignOut(BuildContext context, {VoidCallback? beforeSignOut}) async {
  final state = AppScope.of(context);
  final pending = state.pendingUploads;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Sign out of Google?'),
      content: Text(
        [
          if (pending == 0)
            'Alembra will ask you to sign in again before you can use it.'
          else
            '$pending ${pending == 1 ? 'change has' : 'changes have'} not been saved to Google Drive yet, '
                'and will be lost if you sign out now.',
          if (state.config.wipeLocalCopyOnSignOut)
            "This device's copy of your consultations, settings and Model Library will be erased. "
                'Signing in again downloads them from Google Drive and Firestore.',
        ].join('\n\n'),
        key: const Key('sign-out-message'),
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
  if (!(ok ?? false)) return;
  beforeSignOut?.call();
  await state.signOut();
}

/// The `Alembra` folder in the user's Google Drive (G1), where every
/// consultation is kept (D50).
class _GoogleDriveSection extends StatelessWidget {
  const _GoogleDriveSection();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final folder = state.driveFolder;
    final reauth = state.googleReauthNeeded;
    final (IconData icon, String text) = switch (state.driveStatus) {
      DriveStatus.notConnected => (Icons.cloud_off_outlined, 'Not connected yet.'),
      DriveStatus.connecting => (Icons.sync, 'Connecting to Google Drive…'),
      DriveStatus.ready => (Icons.cloud_done_outlined, 'Connected. Your consultations are kept in the folder below.'),
      DriveStatus.accessNeeded when reauth => (Icons.key_outlined, reauthMessage),
      DriveStatus.accessNeeded => (Icons.key_outlined, 'Google needs you to allow access again.'),
      DriveStatus.offline => (Icons.wifi_off, 'Google Drive cannot be reached. Check the network.'),
      DriveStatus.offlineLock => (Icons.lock, 'Waiting: Offline Lock is on.'),
      DriveStatus.failed => (Icons.error_outline, state.driveError ?? 'Google Drive could not be used.'),
    };
    final color = state.driveStatus == DriveStatus.failed ? theme.colorScheme.error : null;
    return Section(
      title: 'Google Drive',
      titleAction: driveHelp(),
      child: Column(
        key: const Key('google-drive'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  key: const Key('drive-status'),
                  style: TextStyle(color: color),
                ),
              ),
            ],
          ),
          if (folder != null && state.driveStatus == DriveStatus.ready) ...[
            const SizedBox(height: 8),
            InfoRow('Folder', folder.name),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (folder?.webViewLink case final link? when state.driveStatus == DriveStatus.ready)
                OutlinedButton.icon(
                  key: const Key('open-drive-folder'),
                  onPressed: () => urlOpener(link),
                  icon: const Icon(Icons.open_in_new, size: 16),
                  label: const Text('Open in Google Drive'),
                ),
              if (state.driveStatus == DriveStatus.accessNeeded)
                FilledButton.icon(
                  key: const Key('allow-drive'),
                  // One click allows Drive and Firestore together.
                  onPressed: state.allowGoogleAccess,
                  icon: const Icon(Icons.key_outlined, size: 16),
                  label: Text(reauth ? 'Re-authorize' : 'Allow access'),
                ),
              if (state.driveStatus case DriveStatus.offline || DriveStatus.failed || DriveStatus.notConnected)
                OutlinedButton.icon(
                  key: const Key('retry-drive'),
                  onPressed: state.connectDrive,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Try again'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What the Account view says when, on the web, Google's sign-in token ran
/// out: Google's hourly re-authorization, a security precaution for web apps.
const reauthMessage =
    'For security, Google requires web apps to re-authorize your sign-in token about every hour. '
    'Re-authorize to keep syncing; one click covers Google Drive and Firestore.';

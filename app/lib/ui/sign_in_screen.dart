import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import 'brand.dart';
import 'links.dart';

/// Shown before the workbench until the user signs in with Google, the only
/// account Alembra needs (D49). Once signed in, the app opens straight into
/// the workbench, with no network and under Offline Lock.
class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AlembraMark(size: 96),
                const SizedBox(height: 16),
                Text('Alembra', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 24),
                Text('Why sign in with Google?', key: const Key('why-google'), style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Text(
                  'Alembra needs somewhere to save your work, and it has no server of its own. It saves your '
                  "settings, consultations, refinements and training data in your Google account's Datastore.",
                  key: const Key('why-google-where'),
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: 8),
                Text(
                  'Alembra only has access to specific resources, such as the Alembra top-level folder in your '
                  'Google Drive and the Alembra document database in Firestore.',
                  key: const Key('why-google-access'),
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: 8),
                Text(
                  'Your data is secured in the Google Datastore and available on every device you sign in on.',
                  key: const Key('why-google-devices'),
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: 24),
                Semantics(
                  button: true,
                  enabled: !state.signingIn,
                  label: 'Sign in with Google',
                  excludeSemantics: true,
                  child: Opacity(
                    opacity: state.signingIn ? 0.5 : 1,
                    child: InkWell(
                      key: const Key('sign-in-with-google'),
                      // Focused from the start: Enter signs in.
                      autofocus: true,
                      borderRadius: BorderRadius.circular(20),
                      onTap: state.signingIn ? null : state.signIn,
                      child: Image.asset('assets/google/sign_in_with_google.png', width: 180, height: 40),
                    ),
                  ),
                ),
                if (!state.signingIn) ...[
                  const SizedBox(height: 16),
                  Text('No Google account?', style: muted),
                  TextButton(
                    key: const Key('create-google-account'),
                    onPressed: () => urlOpener(createGoogleAccountUrl),
                    child: const Text('Create a Google account'),
                  ),
                  Text(
                    'Google opens in your browser. When your account is ready, come back and sign in.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
                if (state.signingIn) ...[
                  const SizedBox(height: 20),
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(height: 12),
                  Text(
                    state.onWeb ? 'Finish signing in in Google’s window.' : 'Finish signing in in your web browser.',
                    style: muted,
                  ),
                  if (!state.onWeb)
                    TextButton(
                      key: const Key('cancel-sign-in'),
                      onPressed: state.cancelSignIn,
                      child: const Text('Cancel'),
                    ),
                ],
                if (state.signInError case final error?) ...[
                  const SizedBox(height: 20),
                  Text(
                    error,
                    key: const Key('sign-in-error'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                  ),
                ],
                if (state.signInMayBeBlocked && !state.signingIn) const SignInBlockedHint(),
                const SizedBox(height: 32),
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(onPressed: () => urlOpener(privacyUrl), child: const Text('Privacy policy')),
                    TextButton(onPressed: () => urlOpener(termsUrl), child: const Text('Terms of service')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Google's page for creating an account. A free Google account includes
/// 15 GB of Drive storage, where Alembra keeps the user's consultations.
const createGoogleAccountUrl = 'https://accounts.google.com/signup';

/// A thin band across the top of the workbench when no one is signed in:
/// the public preview at alembra.org/preview (G6), and the non-functional UX
/// review chosen on Initial Setup. Both run on sample data and save nothing.
class PreviewBanner extends StatelessWidget {
  const PreviewBanner({super.key, this.message = previewMessage, this.action});

  static const previewMessage = 'Preview with sample data. Nothing you do here is saved.';
  static const uxReviewMessage = 'Non-functional UX review: not signed in, sample data, and nothing is saved.';

  final String message;

  /// A button at the end, such as Initial Setup.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      key: const Key('preview-banner'),
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined, size: 16, color: scheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: scheme.onSecondaryContainer, fontSize: 12)),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Shown on the web after a reload, before the workbench, while the browser
/// remembers the account but has no token: nothing of the account is shown
/// until Google confirms the user from a click (**Continue as …**), not even
/// offline. Desktop renews its token silently and never shows it.
class ContinueScreen extends StatelessWidget {
  const ContinueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final account = state.account!;
    final name = account.name?.trim();
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              key: const Key('continue-screen'),
              mainAxisSize: MainAxisSize.min,
              children: [
                const AlembraMark(size: 96),
                const SizedBox(height: 16),
                Text('Alembra', style: theme.textTheme.headlineMedium),
                const SizedBox(height: 24),
                Text(
                  'Confirm it is you with Google to open your consultations in this browser.',
                  textAlign: TextAlign.center,
                  style: muted,
                ),
                const SizedBox(height: 20),
                Tooltip(
                  message: 'Google confirms it is you, then your consultations open. Press Enter.',
                  child: FilledButton.icon(
                    key: const Key('continue-as'),
                    // Focused from the start: Enter continues.
                    autofocus: true,
                    onPressed: state.signingIn ? null : state.continueAsAccount,
                    icon: const Icon(Icons.login, size: 18),
                    label: Text('Continue as ${name == null || name.isEmpty ? account.email : name}'),
                  ),
                ),
                const SizedBox(height: 6),
                Text(account.email, key: const Key('continue-email'), style: theme.textTheme.bodySmall),
                if (state.signingIn) ...[
                  const SizedBox(height: 16),
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(height: 8),
                  Text('Finish in Google’s window.', style: muted),
                ],
                if (state.signInError case final error?) ...[
                  const SizedBox(height: 16),
                  Text(
                    error,
                    key: const Key('continue-error'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                  ),
                ],
                if (state.signInMayBeBlocked && !state.signingIn) const SignInBlockedHint(),
                const SizedBox(height: 16),
                TextButton(
                  key: const Key('continue-sign-out'),
                  onPressed: state.signingIn ? null : state.signOut,
                  child: const Text('Not you? Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Under Sign in with Google (or Continue) after a sign-in that a Google
/// Workspace administrator's block may explain: Google often shows its
/// "Access blocked" page without telling the app, so a closed window, Cancel
/// or a timeout may be one. A ? opens what to ask the administrator.
class SignInBlockedHint extends StatelessWidget {
  const SignInBlockedHint({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              'Did Google say access is blocked? Your Google Workspace administrator may not allow Alembra.',
              key: const Key('sign-in-blocked-hint'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          IconButton(
            key: const Key('sign-in-blocked-help'),
            tooltip: 'Signing in with a work account: what to ask your administrator',
            icon: const Icon(Icons.help_outline, size: 18),
            onPressed: () => showDialog<void>(context: context, builder: (_) => const SignInBlockedHelp()),
          ),
        ],
      ),
    );
  }
}

/// What to do when a work account's sign-in is blocked, with the client ID
/// the administrator needs.
class SignInBlockedHelp extends StatelessWidget {
  const SignInBlockedHelp({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final id = state.signInClientId;
    final body = theme.textTheme.bodyMedium;
    return AlertDialog(
      key: const Key('sign-in-blocked-help-dialog'),
      title: const Text('Signing in with a work account'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Alembra works with personal Google accounts and with work accounts that a Google Workspace '
                'administrator manages. An administrator can block apps like Alembra; Google then shows '
                '"Access blocked" or "admin_policy_enforced" and Alembra cannot sign in.',
                style: body,
              ),
              const SizedBox(height: 12),
              Text('What you can do', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                '• Ask your administrator to allow Alembra. In the Google Admin console: Security, then Access and '
                'data control, then API controls, then Manage third-party app access. They add Alembra by its '
                'OAuth client ID, below, and allow it Google Drive and Cloud Datastore (Firestore), which Alembra '
                'needs both of.\n'
                '• Or sign in with another Google account, such as a personal one.',
                style: body,
              ),
              const SizedBox(height: 12),
              Text('Other reasons Google may refuse', style: theme.textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(
                '• Google Drive for apps is turned off for your organization: Alembra cannot keep your work in '
                'Drive until the administrator turns it on.\n'
                '• This copy of Alembra is still being tested, and only accounts added as testers can sign in.\n'
                '• Your browser blocked Google\'s sign-in window: allow pop-ups for this site.\n'
                '• You unticked one of the two permissions on Google\'s screen: sign in again and allow both.',
                style: body,
              ),
              if (id != null) ...[
                const SizedBox(height: 12),
                Text("This copy of Alembra's OAuth client ID", style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        id,
                        key: const Key('sign-in-client-id'),
                        style: body?.copyWith(fontFamily: 'monospace', fontSize: 12),
                      ),
                    ),
                    IconButton(
                      key: const Key('sign-in-copy-client-id'),
                      tooltip: 'Copy the client ID, to send to your administrator',
                      icon: const Icon(Icons.copy, size: 18),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: id));
                        ScaffoldMessenger.maybeOf(
                          context,
                        )?.showSnackBar(const SnackBar(content: Text('Client ID copied.')));
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [FilledButton(autofocus: true, onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    );
  }
}

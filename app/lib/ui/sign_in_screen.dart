import 'package:flutter/material.dart';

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
                Text(
                  'Sign in with your Google account. Alembra keeps your consultations in a folder it '
                  'creates in your Google Drive, and cannot see any of your other files.',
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
                      borderRadius: BorderRadius.circular(20),
                      onTap: state.signingIn ? null : state.signIn,
                      child: Image.asset('assets/google/sign_in_with_google.png', width: 180, height: 40),
                    ),
                  ),
                ),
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

/// Alembra's privacy policy and terms of service, which Google's consent
/// screen also links to.
const privacyUrl = 'https://alembra.org/privacy.html';
const termsUrl = 'https://alembra.org/terms.html';

/// A thin band across the top of the public preview at alembra.org/app: it
/// runs on sample data, with no sign-in, and saves nothing (G6).
class PreviewBanner extends StatelessWidget {
  const PreviewBanner({super.key});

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
              child: Text(
                'Preview with sample data. Nothing you do here is saved.',
                style: TextStyle(color: scheme.onSecondaryContainer, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

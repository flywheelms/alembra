import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/auth/auth_service.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'links.dart';

/// Shown when this copy of Alembra cannot sign in with Google yet, because
/// it was built without an OAuth client. It walks the user through creating
/// one in their own Google Cloud project and pasting it in, after which the
/// sign-in screen follows. **Non-functional UX Review** is the only way into
/// the workbench without signing in.
class InitialSetupScreen extends StatefulWidget {
  const InitialSetupScreen({super.key});

  @override
  State<InitialSetupScreen> createState() => _InitialSetupScreenState();
}

/// Google Cloud console pages for each step.
abstract final class SetupLinks {
  static const createProject = 'https://console.cloud.google.com/projectcreate';
  static const driveApi = 'https://console.cloud.google.com/apis/library/drive.googleapis.com';
  static const authPlatform = 'https://console.cloud.google.com/auth/overview';
  static const createClient = 'https://console.cloud.google.com/auth/clients/create';
}

/// The scopes to add under Data access, as the console names them.
const setupScopes = [
  'openid',
  'https://www.googleapis.com/auth/userinfo.email',
  'https://www.googleapis.com/auth/userinfo.profile',
  GoogleScopes.driveFile,
];

class _InitialSetupScreenState extends State<InitialSetupScreen> {
  final _clientId = TextEditingController();
  final _secret = TextEditingController();
  String? _idError;
  String? _secretError;
  String? _saveError;
  var _saving = false;

  @override
  void dispose() {
    _clientId.dispose();
    _secret.dispose();
    super.dispose();
  }

  /// The address the web app is served from, which the Web client must allow.
  static String webOrigin() {
    try {
      return Uri.base.origin;
    } on StateError {
      return 'http://localhost:8484';
    }
  }

  Future<void> _save(AppState state) async {
    final web = state.onWeb;
    setState(() {
      _idError = checkClientId(_clientId.text);
      _secretError = web ? null : checkClientSecret(_secret.text);
      _saveError = null;
    });
    if (_idError != null || _secretError != null) return;
    final current = state.oauthSetup!.config;
    final clients = web
        ? GoogleOAuthConfig(
            webClientId: _clientId.text,
            desktopClientId: current.desktopClientId,
            desktopClientSecret: current.desktopClientSecret,
          )
        : GoogleOAuthConfig(
            webClientId: current.webClientId,
            desktopClientId: _clientId.text,
            desktopClientSecret: _secret.text,
          );
    setState(() => _saving = true);
    try {
      await state.saveOAuthClients(clients);
    } on Object catch (e) {
      if (mounted) setState(() => _saveError = 'Alembra could not keep the client on this device: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final web = state.onWeb;
    final canSave = state.oauthSetup != null;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Center(child: AlembraMark(size: 72)),
                const SizedBox(height: 12),
                Center(child: Text('Initial Setup', style: theme.textTheme.headlineMedium)),
                const SizedBox(height: 20),
                Text(
                  'Alembra signs you in with Google and saves your work in your own Google Drive. To sign in, '
                  'this copy of Alembra needs an OAuth client: a few lines of configuration from a Google Cloud '
                  'project. It was built without one, so set one up once, in your own Google Cloud project. It is '
                  'free and takes about ten minutes.',
                  style: muted,
                ),
                const SizedBox(height: 20),
                _Step(
                  number: 1,
                  title: 'Create a Google Cloud project',
                  body:
                      'Sign in to the Google Cloud console with your Google account and create a project, '
                      'for example named Alembra.',
                  link: ('Open Google Cloud', SetupLinks.createProject),
                ),
                _Step(
                  number: 2,
                  title: 'Turn on the Google Drive API',
                  body:
                      'In that project, enable the Google Drive API. Alembra keeps its folder in your Drive through it.',
                  link: ('Open the Google Drive API', SetupLinks.driveApi),
                ),
                _Step(
                  number: 3,
                  title: 'Set up Google sign-in for the project',
                  body:
                      'In Google Auth Platform, give the app a name (Alembra) and your email address, choose '
                      'External as the audience, and add your own Google account as a test user. Under Data access, '
                      'add these scopes:',
                  link: ('Open Google Auth Platform', SetupLinks.authPlatform),
                  extra: Column(children: [for (final s in setupScopes) _Copyable(s)]),
                ),
                _Step(
                  number: 4,
                  title: 'Create an OAuth client',
                  body: web
                      ? 'Under Clients, create a client of the type Web application, and add this address under '
                            'Authorized JavaScript origins:'
                      : 'Under Clients, create a client of the type Desktop app. Google then shows its client ID '
                            'and client secret.',
                  link: ('Open Clients', SetupLinks.createClient),
                  extra: web ? _Copyable(webOrigin(), key: const Key('web-origin')) : null,
                ),
                _Step(
                  number: 5,
                  title: 'Paste the client here',
                  body: web
                      ? 'It is kept in this browser only.'
                      : 'It is kept on this computer only: the ID in Alembra\'s settings, and the secret in your '
                            'system\'s credential store.',
                  extra: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      TextField(
                        key: const Key('setup-client-id'),
                        controller: _clientId,
                        enabled: canSave && !_saving,
                        decoration: InputDecoration(
                          labelText: 'Client ID',
                          hintText: '1234567890-abc123.apps.googleusercontent.com',
                          errorText: _idError,
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (!web) ...[
                        const SizedBox(height: 12),
                        TextField(
                          key: const Key('setup-client-secret'),
                          controller: _secret,
                          enabled: canSave && !_saving,
                          obscureText: true,
                          decoration: InputDecoration(
                            labelText: 'Client secret',
                            errorText: _secretError,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      FilledButton(
                        key: const Key('setup-save'),
                        onPressed: canSave && !_saving ? () => _save(state) : null,
                        child: const Text('Save and continue'),
                      ),
                      if (_saveError case final error?) ...[
                        const SizedBox(height: 8),
                        Text(error, style: TextStyle(color: theme.colorScheme.error)),
                      ],
                    ],
                  ),
                ),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('For developers', style: theme.textTheme.titleSmall),
                  children: [
                    Text(
                      'Instead of pasting the client, you can build Alembra with it. Clients given to the build '
                      'are used in place of ones pasted here:',
                      style: muted,
                    ),
                    const SizedBox(height: 8),
                    _Copyable(
                      web
                          ? '--dart-define=ALEMBRA_GOOGLE_WEB_CLIENT_ID=...'
                          : '--dart-define=ALEMBRA_GOOGLE_DESKTOP_CLIENT_ID=... '
                                '--dart-define=ALEMBRA_GOOGLE_DESKTOP_CLIENT_SECRET=...',
                    ),
                  ],
                ),
                const Divider(height: 40),
                Text('Just want to look around?', style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(
                  'The UX review opens Alembra on sample data without signing in. It is not functional: nothing '
                  'is saved, and nothing connects to Google.',
                  style: muted,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('start-ux-review'),
                  onPressed: state.startUxReview,
                  icon: const Icon(Icons.visibility_outlined, size: 18),
                  label: const Text('Non-functional UX Review'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.number, required this.title, required this.body, this.link, this.extra});

  final int number;
  final String title;
  final String body;
  final (String, String)? link;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: theme.colorScheme.primaryContainer,
            child: Text('$number', style: TextStyle(fontSize: 13, color: theme.colorScheme.onPrimaryContainer)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(body, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ?extra,
                if (link case (final label, final url))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: EdgeInsets.zero),
                      onPressed: () => urlOpener(url),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(label),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A value to paste into the Google Cloud console, with a copy button.
class _Copyable extends StatelessWidget {
  const _Copyable(this.value, {super.key});

  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          ),
          IconButton(
            tooltip: 'Copy',
            icon: const Icon(Icons.copy, size: 16),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: value));
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(const SnackBar(content: Text('Copied.'), duration: Duration(seconds: 2)));
            },
          ),
        ],
      ),
    );
  }
}

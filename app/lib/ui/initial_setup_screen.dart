import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/auth/auth_service.dart';
import '../data/firestore/firestore_project.dart';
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
  static const firestoreApi = 'https://console.cloud.google.com/apis/library/firestore.googleapis.com';
  static const firestore = 'https://console.cloud.google.com/firestore';
  static const authPlatform = 'https://console.cloud.google.com/auth/overview';
  static const audience = 'https://console.cloud.google.com/auth/audience';
  static const dataAccess = 'https://console.cloud.google.com/auth/scopes';
  static const branding = 'https://console.cloud.google.com/auth/branding';
  static const createClient = 'https://console.cloud.google.com/auth/clients/create';
}

/// The scopes to add under Data access, as the console names them.
const setupScopes = [
  'openid',
  'https://www.googleapis.com/auth/userinfo.email',
  'https://www.googleapis.com/auth/userinfo.profile',
  GoogleScopes.driveFile,
  GoogleScopes.datastore,
];

/// [setupScopes] as one line, for the console's **Manually add scopes** box.
final setupScopesLine = setupScopes.join(', ');

class _InitialSetupScreenState extends State<InitialSetupScreen> {
  final _project = TextEditingController();
  var _projectShown = false;
  final _clientId = TextEditingController();
  final _secret = TextEditingController();
  String? _projectError;
  String? _idError;
  String? _secretError;
  String? _saveError;
  var _saving = false;

  /// Asking Google whether it knows the client.
  var _checking = false;

  /// Google did not accept the client, so **Save anyway** is offered: a
  /// client created minutes ago may be unknown to Google for a while.
  var _unverified = false;

  /// Whether the user set up a Google Cloud project for Alembra on another
  /// device, so only this device's client is missing; null until they say.
  bool? _anotherDevice;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A project ID kept earlier, as when setup is opened again.
    if (_projectShown) return;
    _projectShown = true;
    _project.text = AppScope.of(context).firestoreProjectId;
  }

  @override
  void dispose() {
    _project.dispose();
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

  /// Checks the pasted client, by its form and then with Google, and keeps
  /// it. [checked] skips Google's check (**Save anyway**).
  Future<void> _save(AppState state, {bool checked = false}) async {
    final web = state.onWeb;
    // The whole file from Download JSON fills both fields.
    // The file also names the project, whose Firestore holds the settings.
    if (projectIdFromClientJson(_clientId.text) case final project?) _project.text = project;
    if (parseClientJson(_clientId.text) case final file?) {
      final id = web ? file.webClientId : file.desktopClientId;
      if (id.isEmpty) {
        setState(() {
          _idError = web
              ? 'This file is for a Desktop app client. On the web, create a Web application client.'
              : 'This file is for a Web application client. On the desktop, create a Desktop app client.';
          _unverified = false;
        });
        return;
      }
      _clientId.text = id;
      if (!web) _secret.text = file.desktopClientSecret;
    }
    setState(() {
      _projectError = checkProjectId(_project.text);
      _idError = checkClientId(_clientId.text);
      _secretError = web ? null : checkClientSecret(_secret.text);
      _saveError = null;
      _unverified = false;
    });
    if (_projectError != null || _idError != null || _secretError != null) return;
    if (!checked) {
      setState(() => _checking = true);
      final result = await state.services.clientChecker.check(
        id: _clientId.text.trim(),
        secret: web ? null : _secret.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _checking = false;
        switch (result) {
          case ClientCheck.unknownClient:
            _idError =
                'Google does not recognize this client ID. Check that you copied all of it, from the client '
                'you created in step ${_anotherDevice == true ? 1 : 5}. If you created it just now, Google can take from a few minutes to a '
                'few hours to recognize it.';
            _unverified = true;
          case ClientCheck.wrongSecret:
            _secretError =
                'Google does not accept this secret for this client ID. Copy the secret again, from the same '
                'client.';
            _unverified = true;
          case ClientCheck.ok || ClientCheck.unreachable:
            break;
        }
      });
      if (_unverified) return;
    }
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
      await state.setFirestoreProject(_project.text);
      await state.saveOAuthClients(clients);
    } on Object catch (e) {
      if (mounted) setState(() => _saveError = 'Alembra could not keep the client on this device: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// The step that creates the client this device signs in with: step 5 the
  /// first time, step 1 when the project was set up on another device.
  Widget _clientStep(int number, {required bool web, required bool anotherDevice}) => _Step(
    number: number,
    title: 'Create an OAuth client',
    body: web
        ? 'The client lets this web page sign you in with your project.'
        : 'The client lets this desktop app sign you in with your project.',
    extra: _Part(
      key: const Key('setup-client'),
      link: ('Open Clients', SetupLinks.createClient),
      actions: [
        if (anotherDevice)
          'Check that the project picker at the top shows the project you set up on your other device.',
        web
            ? 'For **Application type**, choose **Web application**.'
            : 'For **Application type**, choose **Desktop app**.',
        'For **Name**, paste the name below. Only you see it, in the console.',
        if (web)
          'Under **Authorized JavaScript origins**, click **Add URI** and paste this address, where '
              'Alembra runs:',
        'Leave **Use this client for an AI-powered agent** unchecked: you sign in to Alembra yourself.',
        'Click **Create**.',
        web
            ? 'Google shows the new client. Copy its **Client ID** for step ${number + 1}.'
            : 'Google shows the new client. Copy its **Client ID** and **Client secret** for step ${number + 1} '
                  'now, or click **Download JSON**: Google may not show the secret again.',
      ],
      extras: {
        (anotherDevice ? 2 : 1): const _Copyable('Alembra', key: Key('client-name')),
        if (web) (anotherDevice ? 3 : 2): _Copyable(webOrigin(), key: const Key('web-origin')),
      },
      note:
          'Google says a new client can take from 5 minutes to a few hours to work. If signing in '
          'fails at first, wait a little and try again.',
    ),
  );

  /// The step that takes the pasted client and keeps it.
  Widget _pasteStep(int number, AppState state, {required bool web, required bool canSave}) {
    final theme = Theme.of(context);
    return _Step(
      number: number,
      title: 'Paste the project ID and the client here',
      body: [
        web
            ? 'Alembra checks the client with Google, then keeps both in this browser only.'
            : "Alembra checks the client with Google, then keeps both on this computer only: the IDs in Alembra's "
                  "settings, and the secret in your system's credential store.",
        "When you sign in, Alembra connects to the project's Firestore. If something is missing, "
            'Account → Firestore says what.',
      ].join(' '),
      extra: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          TextField(
            key: const Key('setup-project'),
            controller: _project,
            enabled: canSave && !_saving && !_checking,
            decoration: InputDecoration(
              labelText: 'Google Cloud project ID',
              hintText: 'alembra-12345',
              helperText: _anotherDevice == true
                  ? 'The same project as on your other device: its Account view shows the ID under Firestore.'
                  : 'Shown on the Google Cloud console\'s home page, and in its address bar after ?project=.',
              helperMaxLines: 2,
              errorMaxLines: 3,
              errorText: _projectError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('setup-client-id'),
            controller: _clientId,
            enabled: canSave && !_saving && !_checking,
            onChanged: (_) => setState(() => _unverified = false),
            decoration: InputDecoration(
              labelText: 'Client ID',
              hintText: '1234567890-abc123.apps.googleusercontent.com',
              helperText: 'Or paste the whole JSON file you downloaded.',
              errorMaxLines: 4,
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
              enabled: canSave && !_saving && !_checking,
              onChanged: (_) => setState(() => _unverified = false),
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'Client secret',
                helperText:
                    'From the client you just created. Alembra keeps it only in this device\'s credential store.',
                helperMaxLines: 2,
                errorMaxLines: 3,
                errorText: _secretError,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            children: [
              FilledButton(
                key: const Key('setup-save'),
                onPressed: canSave && !_saving && !_checking ? () => _save(state) : null,
                child: Text(_checking ? 'Checking with Google…' : 'Save and continue'),
              ),
              if (_unverified)
                TextButton(
                  key: const Key('setup-save-anyway'),
                  onPressed: _saving ? null : () => _save(state, checked: true),
                  child: const Text('Save anyway'),
                ),
            ],
          ),
          if (_saveError case final error?) ...[
            const SizedBox(height: 8),
            Text(error, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ],
      ),
    );
  }

  /// The first question: a first device, or one more for a project already
  /// set up. Neither can be told from here: this browser or computer has
  /// nothing of the other, and cannot sign in to look.
  Widget _choosePath(ThemeData theme, bool web) {
    final device = web ? 'browser' : 'computer';
    Widget option(String key, IconData icon, String title, String detail, bool another) => Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        key: Key(key),
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(detail),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() => _anotherDevice = another),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Have you set up Alembra before?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        option(
          'setup-another-device',
          Icons.devices_outlined,
          'Yes, on another device',
          'Add this $device to the Google Cloud project you set up there. About two minutes.',
          true,
        ),
        option(
          'setup-first-device',
          Icons.add_circle_outline,
          'No, this is my first time',
          'Create a Google Cloud project for Alembra, turn on Firestore, and set up Google sign-in. About fifteen minutes.',
          false,
        ),
      ],
    );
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
                Center(
                  child: Text(
                    _anotherDevice == true ? 'Add this ${web ? 'browser' : 'computer'}' : 'Initial Setup',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Alembra signs you in with Google and saves your work in your own Google Drive. To sign in, '
                  'this copy of Alembra needs an OAuth client: a few lines of configuration from a Google Cloud '
                  'project. It was built without one, so it uses one from your own Google Cloud project, which is '
                  'free.',
                  style: muted,
                ),
                const SizedBox(height: 20),
                if (_anotherDevice == null)
                  _choosePath(theme, web)
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _anotherDevice!
                              ? 'Adding this ${web ? 'browser' : 'computer'} to the Google Cloud project you set up '
                                    'on another device.'
                              : 'Setting up Alembra for the first time.',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      TextButton(
                        key: const Key('setup-change-path'),
                        onPressed: () => setState(() => _anotherDevice = null),
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                if (_anotherDevice == false) ...[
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
                    title: 'Turn on Firestore',
                    body:
                        'Firestore keeps your settings and Model Library, so they follow you to every device. '
                        'The first database in a project is free, and Alembra uses a tiny part of its free quota.',
                    extra: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Part(
                          key: const Key('setup-3a'),
                          label: 'a',
                          title: 'Turn on the Cloud Firestore API',
                          actions: const [
                            'Check that the project picker at the top shows the project from step 1.',
                            'Click **Enable**. Google confirms with **Enabled APIs: Firestore API**.',
                          ],
                          link: ('Open the Cloud Firestore API', SetupLinks.firestoreApi),
                        ),
                        _Part(
                          key: const Key('setup-3b'),
                          label: 'b',
                          title: 'Create the database',
                          actions: const [
                            'Click **Create database**.',
                            'For **Database ID**, leave **(default)**.',
                            'For **Select your edition**, choose **Standard Edition**. Ignore **Need to access '
                                'Firestore using Datastore APIs?**',
                            'For **Security rules**, choose **Restrictive**.',
                            'Leave **Enable real-time updates** as it is.',
                            'For **Location type**, choose **Multi-region**, and a multi-region near you, such as '
                                '**nam5 (United States)**. You cannot change it later.',
                            'Leave **Show disaster recovery settings** and **Show encryption options** closed.',
                            'Click **Create Database**.',
                          ],
                          note:
                              'The page does not ask for a mode: Standard Edition makes the Native mode database '
                              "Alembra needs. Restrictive rules block only Firebase's app libraries; Alembra uses "
                              'your own Google sign-in.',
                          link: ('Open Firestore', SetupLinks.firestore),
                        ),
                      ],
                    ),
                  ),
                  _Step(
                    number: 4,
                    title: 'Set up Google sign-in for the project',
                    body:
                        'Four short parts in Google Auth Platform. Check that the project picker at the top of the '
                        'console shows the project from step 1.',
                    extra: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Part(
                          key: const Key('setup-4a'),
                          label: 'a',
                          title: 'Describe the app',
                          actions: const [
                            'Click **Get started**.',
                            'App information: for **App name**, paste the name below. For **User support email**, '
                                'choose your email address. Click **Next**.',
                            'Audience: choose **External**. Click **Next**.',
                            'Contact information: type your email address. Click **Next**.',
                            'Finish: agree to the Google API Services User Data Policy, then click **Continue** and '
                                '**Create**.',
                          ],
                          extras: const {1: _Copyable('Alembra')},
                          note: 'If you see an overview instead of Get started, this part is already done.',
                          link: ('Open Google Auth Platform', SetupLinks.authPlatform),
                        ),
                        _Part(
                          key: const Key('setup-4b'),
                          label: 'b',
                          title: 'Add yourself as a test user',
                          actions: const [
                            'Under **Test users**, click **Add users**.',
                            'Type the email address of the Google account you will sign in to Alembra with. Click '
                                '**Save**.',
                          ],
                          note:
                              'While the app is in Testing, only its test users can sign in, so leave it in Testing: '
                              'there is nothing to publish.',
                          link: ('Open Audience', SetupLinks.audience),
                        ),
                        _Part(
                          key: const Key('setup-4c'),
                          label: 'c',
                          title: 'Add the scopes Alembra asks for',
                          actions: const [
                            'Click **Add or remove scopes**.',
                            'At the bottom of the panel, paste the line below into **Manually add scopes**, and click '
                                '**Add to table**.',
                            'Click **Update**, then **Save** at the bottom of the page.',
                          ],
                          extras: {1: _Copyable(setupScopesLine, key: const Key('setup-scopes'))},
                          note:
                              'Your identity, only the files Alembra creates in your Drive, and Firestore in this '
                              'project. Google counts the Firestore scope as sensitive, but while the app is in '
                              'Testing, Google does not need to review it.',
                          link: ('Open Data Access', SetupLinks.dataAccess),
                        ),
                        _Part(
                          key: const Key('setup-4d'),
                          label: 'd',
                          title: "Link Alembra's privacy policy and terms",
                          actions: const [
                            'Under **App domain**, for **Application home page**, paste:',
                            'For **Application privacy policy link**, paste:',
                            'For **Application terms of service link**, paste:',
                            'Under **Authorized domains**, click **Add domain** and paste:',
                            'Click **Save** at the bottom of the page.',
                          ],
                          extras: const {
                            0: _Copyable('https://alembra.org'),
                            1: _Copyable(privacyUrl, key: Key('setup-privacy')),
                            2: _Copyable(termsUrl, key: Key('setup-terms')),
                            3: _Copyable('alembra.org'),
                          },
                          note:
                              "Google's sign-in page then links to them, instead of saying the app gave Google no "
                              'privacy policy or terms. They say what Alembra does with your data: it keeps it on your '
                              'device and in your own Google Drive.',
                          link: ('Open Branding', SetupLinks.branding),
                        ),
                      ],
                    ),
                  ),
                  _clientStep(5, web: web, anotherDevice: false),
                  _pasteStep(6, state, web: web, canSave: canSave),
                ],
                if (_anotherDevice == true) ...[
                  Text(
                    'Your project already has the Google Drive API and Firestore on, and Google sign-in set up with '
                    'you as a test user, so only this ${web ? 'browser' : 'computer'} needs a client of its own.',
                    style: muted,
                  ),
                  const SizedBox(height: 16),
                  _clientStep(1, web: web, anotherDevice: true),
                  _pasteStep(2, state, web: web, canSave: canSave),
                  Text(
                    'If Google then refuses to sign you in, a part of the project may be missing: choose Change and '
                    'follow the first-time steps, skipping what is already done.',
                    style: muted,
                  ),
                  const SizedBox(height: 8),
                ],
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

/// One part of a step: what to click in the console, in order, with the
/// console's own labels in bold (`**label**`).
class _Part extends StatelessWidget {
  const _Part({super.key, this.label, this.title, required this.actions, this.extras = const {}, this.note, this.link});

  /// Without [title], the part is drawn without its box, as a step's body.
  final String? label;
  final String? title;
  final List<String> actions;

  /// Values to copy, each under the action whose index it is keyed by.
  final Map<int, Widget> extras;
  final String? note;
  final (String, String)? link;

  /// [text] with each `**label**` in bold.
  static List<TextSpan> spans(String text) => [
    for (final (i, piece) in text.split('**').indexed)
      TextSpan(
        text: piece,
        style: i.isOdd ? const TextStyle(fontWeight: FontWeight.w600) : null,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Container(
      margin: EdgeInsets.only(top: title == null ? 0 : 10),
      padding: title == null ? EdgeInsets.zero : const EdgeInsets.fromLTRB(14, 10, 14, 4),
      decoration: BoxDecoration(
        border: title == null ? null : Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title case final title?) Text('$label.  $title', style: theme.textTheme.titleSmall),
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
          for (final (i, action) in actions.indexed) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 22, child: Text('${i + 1}.', style: muted)),
                  Expanded(
                    child: Text.rich(TextSpan(children: spans(action)), style: muted),
                  ),
                ],
              ),
            ),
            if (extras[i] case final extra?) Padding(padding: const EdgeInsets.only(left: 22, bottom: 8), child: extra),
          ],
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6),
              child: Text(note, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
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

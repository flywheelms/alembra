import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import '../version.dart';
import 'brand.dart';
import 'help/core_help.dart' show gettingStartedTopics;
import 'links.dart';
import 'views/account_view.dart' show confirmSignOut;
import 'widgets/common.dart';

// Tests set urlOpener through this library.
export 'links.dart' show urlOpener;

const _tagline = 'Models change. You retain and build on what you learn.';

/// What Alembra is (docs/Naming.md, Category).
const _category = 'The consumer-grade Knowledge Distillation & Refinement Environment';

/// Where share links send people: the web site (decision D13).
const websiteUrl = 'https://alembra.org';

/// The source code, for Star on GitHub.
const repoUrl = 'https://github.com/flywheelms/alembra';

/// The web site link for one share channel. The `ref` tag records where the
/// link was shared from, for analytics once alembra.org has them
/// (decision D14).
String shareUrl(String ref) => '$websiteUrl/?ref=$ref';

/// The message people share. Short enough for SMS, and it carries the link.
String shareMessage(String ref) =>
    "I'm trying Alembra, the consumer-grade Knowledge Distillation & Refinement Environment: several AI models answer, my model "
    'distills the best of them, and I refine that into knowledge that trains an AI model of my own. Free and source-available: '
    '${shareUrl(ref)}';

/// Share links for each channel.
abstract final class ShareLinks {
  static String email() => Uri(
    scheme: 'mailto',
    query: _query({
      'subject': 'Try Alembra, the consumer-grade Knowledge Distillation & Refinement Environment',
      'body': shareMessage('app-email'),
    }),
  ).toString();

  // `sms:?&body=` works on both iOS and Android.
  static String sms() => 'sms:?&body=${Uri.encodeComponent(shareMessage('app-sms'))}';

  static String linkedIn() =>
      'https://www.linkedin.com/sharing/share-offsite/?url=${Uri.encodeComponent(shareUrl('app-linkedin'))}';

  static String _query(Map<String, String> params) =>
      params.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
}

/// Opens About Alembra (the logo at the top of Panel 1, or Help: About Alembra).
Future<void> showAboutAlembra(BuildContext context, {int tab = 0}) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(
    state: AppScope.of(context),
    child: AboutAlembraDialog(initialTab: tab),
  ),
);

class AboutAlembraDialog extends StatefulWidget {
  const AboutAlembraDialog({super.key, this.initialTab = 0});

  /// 0 for About, 1 for Getting started.
  final int initialTab;

  @override
  State<AboutAlembraDialog> createState() => _AboutAlembraDialogState();
}

class _AboutAlembraDialogState extends State<AboutAlembraDialog> {
  String? _notice;

  /// Opens [url]; if no app handles it, copies [fallback] and says so.
  Future<void> _share(String channel, String url, {required String fallback}) async {
    final opened = await urlOpener(url);
    if (opened) {
      setState(() => _notice = null);
      return;
    }
    await Clipboard.setData(ClipboardData(text: fallback));
    setState(() => _notice = 'No $channel app found, so the message was copied. Paste it wherever you like.');
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: shareUrl('app-copy')));
    setState(() => _notice = 'Link copied.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: TabShortcuts(
        autofocus: true,
        child: Dialog(
          key: const Key('about-dialog'),
          // A smaller margin above and below than Material's 24 px, so the share
          // buttons show in full in the default 800 px tall window.
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600, maxHeight: 800),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PanelHeader(
                  title: 'About Alembra',
                  actions: [
                    if (AppScope.of(context).account case final account?)
                      Tooltip(
                        message: 'Signed in as ${account.email}. Sign out of Google on this device',
                        child: TextButton.icon(
                          key: const Key('about-sign-out'),
                          onPressed: () => confirmSignOut(context, beforeSignOut: () => Navigator.of(context).pop()),
                          icon: const Icon(Icons.logout, size: 16),
                          label: const Text('Sign out'),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const HorizontalTabBar(
                  key: Key('about-tabs'),
                  tabs: [
                    Tab(key: Key('about-tab-about'), text: 'About'),
                    Tab(key: Key('about-tab-getting-started'), text: 'Getting started'),
                  ],
                ),
                Flexible(
                  child: TabBarView(
                    children: [
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const AlembraMark(size: 72),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Alembra',
                                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _category,
                                        key: const Key('about-category'),
                                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _tagline,
                                        key: const Key('about-tagline'),
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'Version $alembraVersion · UX preview with sample data',
                                        key: const Key('about-version'),
                                        style: muted,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            const _Feature(
                              icon: Icons.forum_outlined,
                              title: 'Consult multiple models at once',
                              body:
                                  'Ask OpenRouter Models, On Device Knowledge Cloud, and Knowledge Cloud models the same question, and let the '
                                  'Distillation Model compare their answers.',
                            ),
                            const _Feature(
                              icon: Icons.star_outline,
                              title: 'Your Refinements become training data',
                              body:
                                  'Build on the Distillation and the answers, or start from scratch, and refine them with your own '
                                  'knowledge and judgment. Only your Refinements are training material.',
                            ),
                            const _Feature(
                              icon: Icons.model_training,
                              title: 'Your own model keeps learning',
                              body:
                                  'Your Knowledge Cloud continually trains your own hosted model on your Refinements, '
                                  'so it answers more like you.',
                            ),
                            const _Feature(
                              icon: Icons.lock_outline,
                              title: 'Your accounts, your training data, zero lock-in',
                              body:
                                  'Runs in your own cloud account and is source-available (BSL 1.1). '
                                  'Your data moves with you to each new base model.',
                            ),
                            const Divider(height: 24),
                            Text(
                              'Know someone who would like this?',
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Tooltip(
                                  message: 'Share alembra.org by email',
                                  child: FilledButton.icon(
                                    key: const Key('share-email'),
                                    onPressed: () =>
                                        _share('email', ShareLinks.email(), fallback: shareMessage('app-email')),
                                    icon: const Icon(Icons.email_outlined, size: 18),
                                    label: const Text('Email'),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Share alembra.org by text message',
                                  child: FilledButton.icon(
                                    key: const Key('share-sms'),
                                    onPressed: () =>
                                        _share('messaging', ShareLinks.sms(), fallback: shareMessage('app-sms')),
                                    icon: const Icon(Icons.sms_outlined, size: 18),
                                    label: const Text('Text message'),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Share alembra.org on LinkedIn',
                                  child: FilledButton.icon(
                                    key: const Key('share-linkedin'),
                                    onPressed: () =>
                                        _share('browser', ShareLinks.linkedIn(), fallback: shareUrl('app-linkedin')),
                                    icon: const Icon(Icons.work_outline, size: 18),
                                    label: const Text('LinkedIn'),
                                  ),
                                ),
                                Tooltip(
                                  message: 'Copy the link to alembra.org',
                                  child: OutlinedButton.icon(
                                    key: const Key('copy-link'),
                                    onPressed: _copyLink,
                                    icon: const Icon(Icons.link, size: 18),
                                    label: const Text('Copy link'),
                                  ),
                                ),
                              ],
                            ),
                            if (_notice != null) ...[
                              const SizedBox(height: 8),
                              Text(_notice!, key: const Key('about-notice'), style: muted),
                            ],
                          ],
                        ),
                      ),
                      ListView(
                        key: const Key('about-getting-started'),
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                        children: [
                          for (final (heading, body) in gettingStartedTopics(AppScope.of(context).keymap)) ...[
                            Text(heading, style: theme.textTheme.titleSmall),
                            const SizedBox(height: 4),
                            Text(body, style: theme.textTheme.bodyMedium),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      TextButton.icon(
                        key: const Key('star-on-github'),
                        onPressed: () => _share('browser', repoUrl, fallback: repoUrl),
                        icon: const Icon(Icons.star_border, size: 18),
                        label: const Text('Star on GitHub'),
                      ),
                      const Spacer(),
                      TextButton(
                        key: const Key('about-privacy'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () => urlOpener(privacyUrl),
                        child: const Text('Privacy'),
                      ),
                      TextButton(
                        key: const Key('about-terms'),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () => urlOpener(termsUrl),
                        child: const Text('Terms'),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text('BSL 1.1 · Source-available', overflow: TextOverflow.ellipsis, style: muted),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  const _Feature({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(body, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

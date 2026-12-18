import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'keyboard_shortcuts.dart';
import 'widgets/common.dart';

/// Opens the Settings modal for the current Alembra version (docs/UX_Layout.md).
/// Each version has its own Settings; switch versions from the status bar.
Future<void> showSettingsDialog(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(state: AppScope.of(context), child: const SettingsDialog()),
);

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late AppConfig _draft;
  late final TextEditingController _gateway;
  final _keys = <String, TextEditingController>{
    'Anthropic': TextEditingController(),
    'Google': TextEditingController(),
    'OpenAI': TextEditingController(),
  };
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _draft = AppScope.of(context).config.copy();
    _gateway = TextEditingController(text: _draft.gatewayUrl);
    _initialized = true;
  }

  @override
  void dispose() {
    _gateway.dispose();
    for (final c in _keys.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Column(
          children: [
            PanelHeader(
              title: '${state.config.product.label} Settings',
              subtitle: 'App-wide settings for ${state.config.product.label} (stored in Firestore)',
              actions: [
                const OpenQuestionBadge('Q18', tooltip: 'Modal vs. view is open: Q18'),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Section(
                    title: 'Gateway',
                    child: TextField(
                      controller: _gateway,
                      decoration: InputDecoration(
                        labelText: 'Gateway URL',
                        helperText: _draft.product == ProductConfig.alembraPro
                            ? 'Your AlembraPro backend: localhost or a remote GPU server'
                            : 'Your organization\'s AlembraEnterprise endpoint',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Section(
                    title: 'Frontier provider API keys',
                    child: Column(
                      children: [
                        Text(
                          'Keys are sent to the Gateway and stored only there, never in Firestore or this client.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        for (final e in _keys.entries)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: TextField(
                              controller: e.value,
                              obscureText: true,
                              decoration: InputDecoration(
                                labelText: '${e.key} API key',
                                hintText: 'Stored on the Gateway',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Section(
                    title: 'Keyboard shortcuts',
                    child: ListTile(
                      key: const Key('open-shortcuts'),
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.keyboard),
                      title: Text('Show keyboard shortcuts (${AppShortcut.values.length})'),
                      subtitle: Text(
                        'Alembra uses standard VS Code keys for power users. '
                        '${state.keymap.label(AppShortcut.keyboardShortcuts)} opens this list from anywhere.',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showKeyboardShortcuts(context),
                    ),
                  ),
                  Section(
                    title: 'Appearance & behavior',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SegmentedButton<ThemeChoice>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeChoice.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto),
                            ),
                            ButtonSegment(value: ThemeChoice.light, label: Text('Light'), icon: Icon(Icons.light_mode)),
                            ButtonSegment(value: ThemeChoice.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode)),
                          ],
                          selected: {_draft.theme},
                          onSelectionChanged: (s) => setState(() => _draft.theme = s.first),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Start new sessions in Blind Mode'),
                          value: _draft.blindModeDefault,
                          onChanged: (v) => setState(() => _draft.blindModeDefault = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Offline Lock'),
                          subtitle: const Text('Block all external network calls (frontier models unavailable)'),
                          value: state.offlineLock,
                          onChanged: (_) => setState(state.toggleOfflineLock),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () {
                      _draft.gatewayUrl = _gateway.text.trim();
                      // Shortcuts and zoom save as they change; keep changes made while Settings was open.
                      _draft.keybindings = state.config.keybindings;
                      _draft.zoomLevel = state.config.zoomLevel;
                      state.saveConfig(_draft);
                      Navigator.pop(context);
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

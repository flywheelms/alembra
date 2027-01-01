import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'keyboard_shortcuts.dart';
import 'widgets/common.dart';
import 'help/core_help.dart';
import 'help/more_help.dart';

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
  late AppState _state;

  /// The fields as this dialog edits them.
  late AppConfig _draft;

  /// The saved values the draft started from, so a change from another
  /// device can replace the fields the user has not touched.
  late AppConfig _base;
  late final TextEditingController _gateway;
  late final TextEditingController _localModelGateway;
  late final TextEditingController _cloudBudget;
  final _keys = <String, TextEditingController>{
    'Anthropic': TextEditingController(),
    'Google': TextEditingController(),
    'Meta': TextEditingController(),
    'Mistral': TextEditingController(),
    'OpenAI': TextEditingController(),
  };
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _state = AppScope.of(context)..addListener(_follow);
    _draft = _state.config.copy();
    _base = _state.config.copy();
    _gateway = TextEditingController(text: _draft.gatewayUrl);
    _localModelGateway = TextEditingController(text: _draft.localModelGatewayUrl);
    _cloudBudget = TextEditingController(text: _budgetText(_draft.cloudBudget));
    _initialized = true;
  }

  /// Shows a change saved elsewhere, such as on another device (D75), in
  /// every field the user has not edited since it was last shown.
  void _follow() {
    final live = _state.config;
    if (!mounted) return;
    setState(() {
      if (_draft.blindModeDefault == _base.blindModeDefault) _draft.blindModeDefault = live.blindModeDefault;
      if (_draft.voiceInputSeconds == _base.voiceInputSeconds) _draft.voiceInputSeconds = live.voiceInputSeconds;
      if (_gateway.text == _base.gatewayUrl) _gateway.text = live.gatewayUrl;
      if (_localModelGateway.text == _base.localModelGatewayUrl) _localModelGateway.text = live.localModelGatewayUrl;
      if (_cloudBudget.text == _budgetText(_base.cloudBudget)) _cloudBudget.text = _budgetText(live.cloudBudget);
      _base = live.copy();
    });
  }

  @override
  void dispose() {
    _state.removeListener(_follow);
    _gateway.dispose();
    _localModelGateway.dispose();
    _cloudBudget.dispose();
    for (final c in _keys.values) {
      c.dispose();
    }
    super.dispose();
  }

  static String _budgetText(double? budget) => switch (budget) {
    null => '',
    final b when b == b.roundToDouble() => b.round().toString(),
    final b => b.toStringAsFixed(2),
  };

  /// The cloud budget as typed: null when empty, NaN when it is not an amount.
  double? get _typedBudget {
    final text = _cloudBudget.text.trim().replaceAll(RegExp(r'[\$,]'), '');
    if (text.isEmpty) return null;
    final value = double.tryParse(text);
    return value == null || value < 0 ? double.nan : value;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final budget = _typedBudget;
    final budgetValid = budget == null || !budget.isNaN;
    final cost = state.cloudCost;
    final over = budgetValid && (cost?.exceeds(budget) ?? false);
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Column(
          children: [
            PanelHeader(
              title: 'Alembra Settings',
              subtitle: 'App-wide settings (stored in Firestore)',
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
                      decoration: const InputDecoration(
                        labelText: 'Gateway URL',
                        helperText:
                            'Your Knowledge Cloud\'s Gateway: in your own Google Cloud account, or Alembra-hosted',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Section(
                    title: 'Local Model Gateway',
                    child: TextField(
                      key: const Key('local-model-gateway-url'),
                      controller: _localModelGateway,
                      decoration: const InputDecoration(
                        labelText: 'Local Model Gateway URL',
                        helperText:
                            'Runs On Device Knowledge Cloud models on this machine. The desktop app starts it; '
                            'on the web, install it once',
                        helperMaxLines: 2,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Section(
                    title: 'Personal Knowledge Cloud',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextField(
                          key: const Key('cloud-budget'),
                          controller: _cloudBudget,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Cloud budget',
                            prefixText: '\$ ',
                            suffixText: 'a month',
                            helperText:
                                'What you plan to spend each month in your Google Cloud account. Leave it empty for '
                                'no budget',
                            helperMaxLines: 2,
                            errorText: budgetValid ? null : 'Enter an amount in dollars, such as 80',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        if (cost != null) ...[
                          const SizedBox(height: 8),
                          Text.rich(
                            key: const Key('cloud-cost-in-settings'),
                            TextSpan(
                              text: 'This month so far: ',
                              children: [
                                TextSpan(
                                  text: formatDollars(cost.monthToDate),
                                  style: over
                                      ? const TextStyle(color: AlembraColors.red, fontWeight: FontWeight.w600)
                                      : null,
                                ),
                                if (budgetValid && budget != null) TextSpan(text: ' of ${formatDollars(budget)}'),
                                if (over) const TextSpan(text: ', over budget'),
                              ],
                            ),
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                  Section(
                    title: 'Frontier provider API keys',
                    titleAction: apiKeysHelp(),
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
                    title: 'Behavior',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile(
                          key: const Key('blind-mode-default'),
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              const Flexible(child: Text('Start new consultations in Blind Mode')),
                              const SizedBox(width: 4),
                              blindModeHelp(),
                            ],
                          ),
                          subtitle: const Text(
                            'Model names stay hidden until you reveal them, so you judge answers on their merits.',
                          ),
                          value: _draft.blindModeDefault,
                          onChanged: (v) => setState(() => _draft.blindModeDefault = v),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              const Flexible(child: Text('Offline Lock')),
                              const SizedBox(width: 4),
                              offlineLockHelp(),
                            ],
                          ),
                          subtitle: const Text(
                            'Block all external network calls: only On Device Knowledge Cloud models can be consulted',
                          ),
                          value: state.offlineLock,
                          onChanged: (_) => setState(state.toggleOfflineLock),
                        ),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Voice input turns off after'),
                          subtitle: const Text('The microphone in the prompt composer; Consult also turns it off'),
                          trailing: DropdownButton<int>(
                            key: const Key('voice-seconds'),
                            value: _draft.voiceInputSeconds,
                            underline: const SizedBox(),
                            items: [
                              for (final s in {
                                ...AppConfig.voiceInputChoices,
                                _draft.voiceInputSeconds,
                              }.toList()..sort())
                                DropdownMenuItem(value: s, child: Text('$s seconds')),
                            ],
                            onChanged: (v) => setState(() => _draft.voiceInputSeconds = v!),
                          ),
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
                    key: const Key('settings-save'),
                    onPressed: !budgetValid
                        ? null
                        : () {
                            // Only this dialog's fields: everything else keeps
                            // what was saved while it was open, here or on
                            // another device.
                            state.saveConfig(
                              state.config.copy()
                                ..blindModeDefault = _draft.blindModeDefault
                                ..voiceInputSeconds = _draft.voiceInputSeconds
                                ..cloudBudget = budget
                                ..gatewayUrl = _gateway.text.trim()
                                ..localModelGatewayUrl = _localModelGateway.text.trim(),
                            );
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

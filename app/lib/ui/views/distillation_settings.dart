import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';

/// Panel 3 in the Model Inventory view: the Distillation Model settings page,
/// opened from Panel 2's header (D67). Any healthy model in the Model
/// Inventory can be the Distillation Model, picked for each turn in the
/// Distillation tab of a consultation; these settings apply to whichever model
/// it is. Saving a change takes a new version, which each turn records.
class DistillationSettingsPage extends StatefulWidget {
  const DistillationSettingsPage({super.key});

  @override
  State<DistillationSettingsPage> createState() => _DistillationSettingsPageState();
}

class _DistillationSettingsPageState extends State<DistillationSettingsPage> {
  late final TextEditingController _instructions;
  double? _temperature;

  @override
  void initState() {
    super.initState();
    _instructions = TextEditingController();
    _instructions.addListener(() => setState(() {}));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The saved settings fill the form once; after that the form is the draft.
    if (_temperature == null) _load(AppScope.of(context).config.distillation);
  }

  void _load(DistillationSettings settings) {
    _instructions.text = settings.instructions;
    _temperature = settings.temperature;
  }

  @override
  void dispose() {
    _instructions.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final saved = state.config.distillation;
    final temperature = _temperature ?? saved.temperature;
    final changed = _instructions.text.trim() != saved.instructions || temperature != saved.temperature;
    final isDefault =
        _instructions.text.trim() == DistillationSettings.defaultInstructions &&
        temperature == DistillationSettings.defaultTemperature;
    final next = state.distillationModel;
    final candidates = state.distillationCandidates;
    return Column(
      key: const Key('distillation-settings'),
      children: [
        PanelHeader(
          title: 'Distillation Model settings',
          subtitle: 'Version ${saved.version}',
          actions: [
            TextButton(
              key: const Key('distillation-reset'),
              onPressed: isDefault ? null : () => setState(() => _load(DistillationSettings(version: saved.version))),
              child: const Text('Use the defaults'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              key: const Key('distillation-save'),
              onPressed: changed
                  ? () => state.saveDistillationSettings(instructions: _instructions.text, temperature: temperature)
                  : null,
              child: const Text('Save'),
            ),
          ],
        ),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: 'Any model can distill',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'The Distillation Model compares the responses to a prompt and distills the best elements of '
                      'each, for you to refine with your own knowledge and judgment. Any model in the Model '
                      'Inventory whose health is a solid circle can be the Distillation Model. Pick it for each turn '
                      'in the Distillation tab of a consultation; these settings apply to whichever model you pick.',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 10),
                    InfoRow('Next turn', next?.name ?? 'None: no model is healthy'),
                    InfoRow('Healthy models', candidates.isEmpty ? 'None' : candidates.map((m) => m.name).join(', ')),
                    const SizedBox(height: 6),
                    Text(
                      'Each turn records the model that distilled it and the version of these settings it used, '
                      'as part of the consultation\'s history.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Section(
                title: 'Instructions',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sent with every Distillation in place of the model\'s own system prompt. The model sees each '
                      'response only by its blind label, so it can never reveal which model wrote what.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('distillation-instructions'),
                      controller: _instructions,
                      minLines: 8,
                      maxLines: 20,
                      style: theme.textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', height: 1.4),
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true),
                    ),
                  ],
                ),
              ),
              Section(
                title: 'Temperature',
                trailing: Text(temperature.toStringAsFixed(1), style: theme.textTheme.labelLarge),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Used in place of the model\'s own temperature. Lower keeps the Distillation close to what the '
                      'responses say.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    Slider(
                      key: const Key('distillation-temperature'),
                      value: temperature,
                      max: 1,
                      divisions: 10,
                      label: temperature.toStringAsFixed(1),
                      onChanged: (v) => setState(() => _temperature = (v * 10).round() / 10),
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

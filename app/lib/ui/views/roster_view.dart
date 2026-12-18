import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../connection_health.dart';
import '../widgets/common.dart';

// ── Panel 2: list of LLMs ──────────────────────────────────────────────────

class RosterList extends StatelessWidget {
  const RosterList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final isPro = state.config.product == ProductConfig.alembraPro;
    return Column(
      children: [
        PanelHeader(
          title: 'Model Inventory',
          actions: [
            if (isPro)
              IconButton(
                tooltip: 'Pull a local model (Ollama)',
                icon: const Icon(Icons.download_outlined, size: 18),
                onPressed: () => _pullDialog(context),
              ),
            IconButton(
              tooltip: 'Add a model',
              icon: const Icon(Icons.add, size: 18),
              onPressed: () => _addDialog(context),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              for (final (i, type) in _visibleTypes(state).indexed) ...[
                // The first header also heads the Roster column of checkboxes.
                _TypeHeader(type, rosterColumnLabel: i == 0),
                for (final m in state.availableRoster.where((m) => m.llmType == type)) _RosterTile(model: m),
              ],
              for (final e in state.pullProgress.entries)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.downloading, size: 18),
                  title: Text('Pulling ${e.key}'),
                  subtitle: LinearProgressIndicator(value: e.value),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _addDialog(BuildContext context) async {
    final state = AppScope.of(context);
    final name = TextEditingController();
    final provider = TextEditingController(text: 'Anthropic via LiteLLM');
    var llmType = LlmType.frontier;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add a model'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<LlmType>(
                  segments: [
                    for (final t in LlmType.values)
                      if (state.config.product == ProductConfig.alembraPro ||
                          (t != LlmType.onDevice && t != LlmType.personalCloud))
                        ButtonSegment(value: t, label: Text(t.label)),
                  ],
                  selected: {llmType},
                  onSelectionChanged: (s) => setState(() => llmType = s.first),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Model name'),
                ),
                TextField(
                  controller: provider,
                  decoration: const InputDecoration(labelText: 'Provider / route'),
                ),
                const SizedBox(height: 8),
                const Text('Frontier models default to RAG-only (see Q5).', style: TextStyle(fontSize: 12)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (name.text.trim().isNotEmpty) state.addModel(name.text.trim(), llmType, provider.text.trim());
                Navigator.pop(ctx);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pullDialog(BuildContext context) async {
    final state = AppScope.of(context);
    final name = TextEditingController(text: 'llama4:8b');
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pull a local model'),
        content: SizedBox(
          width: 380,
          child: TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Ollama model tag', helperText: 'Pulled through the Gateway'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              state.pullModel(name.text.trim());
              Navigator.pop(ctx);
            },
            child: const Text('Pull'),
          ),
        ],
      ),
    );
  }
}

/// The `LLM_type` sections that have models in this configuration.
List<LlmType> _visibleTypes(AppState state) => [
  for (final t in LlmType.values)
    if (state.availableRoster.any((m) => m.llmType == t)) t,
];

/// Width of the Roster column: the checkboxes, and its label above them.
const _rosterColumnWidth = 64.0;

/// A Model Inventory section header: the `LLM_type`'s icon and a bold label
/// over a rule, both in the type's outline color, so each section stands out.
/// The rule stops short of the Roster column; the first header labels it.
class _TypeHeader extends StatelessWidget {
  const _TypeHeader(this.type, {this.rosterColumnLabel = false});

  final LlmType type;
  final bool rosterColumnLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(type.icon, size: 16, color: type.outlineColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.label,
                  style: Theme.of(
                    context,
                  ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: AlembraColors.offWhite),
                ),
                const SizedBox(height: 4),
                DecoratedBox(
                  key: ValueKey('roster-header-rule-${type.name}'),
                  decoration: BoxDecoration(color: type.outlineColor, borderRadius: BorderRadius.circular(1.5)),
                  child: const SizedBox(height: 3, width: double.infinity),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: _rosterColumnWidth,
            child: rosterColumnLabel
                ? Tooltip(
                    message: 'Checked models appear in the Model Roster above the message box',
                    // One line always: shrinks rather than wraps if a font runs wide.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Roster',
                        key: const Key('roster-column-label'),
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    ),
  );
}

class _RosterTile extends StatelessWidget {
  const _RosterTile({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListTile(
      dense: true,
      selected: model.id == state.selectedModelId,
      // The health dot lines up under the section header's label (12 + 16 icon
      // + 8), level with the model name.
      contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 12),
      minLeadingWidth: 0,
      horizontalTitleGap: 10,
      titleAlignment: ListTileTitleAlignment.titleHeight,
      leading: _HealthDot(model.health),
      title: Text(model.name),
      // An unreachable or offline model says so, and when it was checked.
      subtitle: switch (model.health) {
        HealthStatus.unreachable || HealthStatus.offline => Tooltip(
          message: model.health == HealthStatus.offline ? offlineTooltip(model.name) : unreachableTooltip(model.name),
          child: Text(
            [
              model.health == HealthStatus.offline ? 'Offline' : 'Unreachable',
              if (model.healthCheckedAt case final t?) formatAgo(t),
            ].join(' · '),
            style: const TextStyle(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _ => Text(model.provider, overflow: TextOverflow.ellipsis),
      },
      // The Roster column. Checked: shown in the Model Roster. An offline
      // model cannot be checked. Same width and right edge as the header's
      // Roster label, so the two line up.
      trailing: SizedBox(
        width: _rosterColumnWidth,
        child: Center(
          child: Tooltip(
            message: model.health == HealthStatus.offline ? offlineTooltip(model.name) : 'In the Model Roster',
            child: Checkbox(
              key: ValueKey('roster-check-${model.id}'),
              value: model.inRosterBar,
              onChanged: model.health == HealthStatus.offline ? null : (_) => toggleBarChecked(context, model),
            ),
          ),
        ),
      ),
      onTap: () => state.selectModel(model.id),
    );
  }
}

class _HealthDot extends StatelessWidget {
  const _HealthDot(this.health);

  static const _size = 18.0;

  final HealthStatus health;

  @override
  Widget build(BuildContext context) => switch (health) {
    // Status is monochrome: each state has its own shape, never a color (green
    // and red would read as Local Emerald and Frontier Coral). Online is a
    // solid circle, unreachable a solid triangle, offline an empty circle.
    HealthStatus.healthy => const Icon(Icons.circle, size: _size),
    HealthStatus.unreachable => const SolidTriangle(key: ValueKey('health-unreachable'), size: _size),
    HealthStatus.offline => const Icon(Icons.circle_outlined, size: _size),
    // Not checked yet: the startup check is already running.
    HealthStatus.checking || HealthStatus.unknown => const SizedBox.square(
      dimension: _size,
      child: Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)),
    ),
  };
}

// ── Panel 3: details and per-model settings ────────────────────────────────

class RosterDetail extends StatelessWidget {
  const RosterDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = state.selectedModel;
    if (m == null) return const EmptyState(icon: Icons.hub_outlined, message: 'Select a model.');
    return Column(
      children: [
        PanelHeader(
          title: m.name,
          subtitle: m.llmType.label,
          actions: [
            TextButton.icon(
              onPressed: m.health == HealthStatus.checking ? null : () => state.checkHealth(m),
              icon: const Icon(Icons.monitor_heart_outlined, size: 16),
              label: const Text('Test connection'),
            ),
          ],
        ),
        Expanded(
          child: _ModelSettings(key: ValueKey(m.id), model: m),
        ),
      ],
    );
  }
}

class _ModelSettings extends StatefulWidget {
  const _ModelSettings({super.key, required this.model});

  final RosterModel model;

  @override
  State<_ModelSettings> createState() => _ModelSettingsState();
}

class _ModelSettingsState extends State<_ModelSettings> {
  late final _systemPrompt = TextEditingController(text: widget.model.systemPrompt);

  @override
  void dispose() {
    _systemPrompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = widget.model;
    final healthText = switch (m.health) {
      HealthStatus.healthy => 'Healthy',
      HealthStatus.unreachable => 'Unreachable — check the provider key on the Gateway',
      HealthStatus.offline => 'Offline — the model is not running; start it, then test the connection',
      HealthStatus.checking => 'Checking…',
      HealthStatus.unknown => 'Not tested',
    };
    const contextOptions = [4096, 8192, 32768, 128000, 200000, 1000000];
    return DetailBody(
      children: [
        Section(
          title: 'Overview',
          child: Column(
            children: [
              InfoRow('Provider / route', m.provider),
              InfoRow('Connection', healthText),
              if (m.quantization != null) InfoRow('Quantization', m.quantization!),
              if (m.vramGb != null) InfoRow('VRAM footprint', '${m.vramGb!.toStringAsFixed(1)} GB of 24 GB'),
              if (m.costPer1kTokens > 0)
                InfoRow('Estimated cost', '\$${m.costPer1kTokens.toStringAsFixed(3)} / 1k tokens'),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('In the Model Roster'),
                subtitle: Text(
                  m.health == HealthStatus.offline
                      ? 'Offline models cannot be added'
                      : 'Shown above the message box; select its chip there to consult it',
                ),
                value: m.inRosterBar,
                onChanged: m.health == HealthStatus.offline ? null : (_) => toggleBarChecked(context, m),
              ),
            ],
          ),
        ),
        Section(
          title: 'BYOM Governance',
          trailing: m.llmType == LlmType.frontier ? const OpenQuestionBadge('Q5') : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<Governance>(
                segments: [for (final g in Governance.values) ButtonSegment(value: g, label: Text(g.label))],
                selected: {m.governance},
                onSelectionChanged: (s) => state.updateModel(m, (x) => x.governance = s.first),
              ),
              const SizedBox(height: 6),
              Text(
                m.governance == Governance.trainingEligible
                    ? 'Winning responses from this model may be used to train your models.'
                    : 'Responses are archived for Long-Term Memory only and never used for weight training.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Section(
          title: 'Parameters',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Temperature: ${m.temperature.toStringAsFixed(2)}'),
              Slider(
                value: m.temperature,
                max: 2,
                divisions: 40,
                onChanged: (v) => state.updateModel(m, (x) => x.temperature = v),
              ),
              DropdownButtonFormField<int>(
                initialValue: contextOptions.contains(m.contextWindow) ? m.contextWindow : contextOptions.first,
                decoration: const InputDecoration(labelText: 'Context window (tokens)', border: OutlineInputBorder()),
                items: [for (final c in contextOptions) DropdownMenuItem(value: c, child: Text('$c'))],
                onChanged: (v) => state.updateModel(m, (x) => x.contextWindow = v ?? x.contextWindow),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _systemPrompt,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(labelText: 'System prompt', border: OutlineInputBorder()),
                onChanged: (v) => state.updateModel(m, (x) => x.systemPrompt = v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

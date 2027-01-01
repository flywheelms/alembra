import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../widgets/common.dart';
import 'add_on_device_model.dart';
import 'downloads.dart';
import 'local_device_doctor.dart';

/// Panel 3 in the Model Library view: the management page of one model
/// category. Each category needs different information to add a model, so
/// each has its own page; all of them list the category's models, each of
/// which opens its details or can be removed (docs/UX_Layout.md, D33).
class CategoryManager extends StatelessWidget {
  const CategoryManager({super.key, required this.type});

  final LlmType type;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final models = state.roster.where((m) => m.llmType == type).toList();
    return Column(
      children: [
        PanelHeader(title: 'Manage ${type.label}', subtitle: _subtitle(type), actions: [ReleaseBadge(_release(type))]),
        Expanded(
          child: DetailBody(
            children: [
              switch (type) {
                LlmType.frontierSaas => const _AddFrontierModel(),
                LlmType.onDevice => const _PullOnDeviceModel(),
                LlmType.personalKnowledgeCloud => const _ConnectPersonalCloud(),
                LlmType.sharedKnowledgeCloud => const _JoinSharedCloud(),
              },
              Section(
                title: 'Your ${type.label} models',
                child: models.isEmpty
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Text('None yet.', style: Theme.of(context).textTheme.bodySmall),
                      )
                    : Column(children: [for (final m in models) _ManagedModelTile(model: m)]),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static String _subtitle(LlmType type) => switch (type) {
    LlmType.frontierSaas => 'Hosted models through your own provider accounts',
    LlmType.onDevice => 'Open-weight models on this machine, through Ollama',
    LlmType.personalKnowledgeCloud => 'Your own hosted LLM, continually trained on your Refinements',
    LlmType.sharedKnowledgeCloud => "Your team's or organization's hosted LLM",
  };

  static String _release(LlmType type) => switch (type) {
    LlmType.frontierSaas || LlmType.onDevice => '27.1',
    LlmType.personalKnowledgeCloud => '27.2',
    LlmType.sharedKnowledgeCloud => '27.4',
  };
}

/// One of the category's models: opens its details, or removes it.
class _ManagedModelTile extends StatelessWidget {
  const _ManagedModelTile({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListTile(
      key: ValueKey('managed-${model.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(model.llmType.icon, color: model.llmType.outlineColor),
      title: Text(model.name),
      subtitle: Text(
        state.isOnOtherDevice(model)
            ? 'Not on this device · ${model.deviceName ?? 'another device'}'
            : state.isMissingFromOllama(model)
            ? 'Not in Ollama on this device'
            : [model.provider, ?model.quantization, ?state.onDeviceSizes(model)].join(' · '),
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        key: ValueKey('remove-${model.id}'),
        tooltip: 'Remove ${model.name} from the Model Library',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => confirmRemoveModel(context, model),
      ),
      onTap: () => state.selectModel(model.id),
    );
  }
}

/// Asks before removing [m] from the Model Library, warning first if it is
/// being trained. Removing an On Device model whose weights are on this device
/// deletes them from Ollama too, and the dialog says how much space that frees:
/// the Model Library mirrors Ollama, so weights left behind would add the
/// model again.
Future<void> confirmRemoveModel(BuildContext context, RosterModel m) async {
  final state = AppScope.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AppScope(
      state: state,
      child: _RemoveModelDialog(model: m),
    ),
  );
  if (confirmed != true) return;
  if (m.llmType != LlmType.onDevice) {
    state.removeModel(m.id);
    return;
  }
  final deletes = state.removeDeletesWeights(m);
  final size = state.sizeOnDisk(m);
  final error = await state.removeOnDeviceModel(m.id);
  final freed = size != null ? ', freeing ${formatGb(size)}' : '';
  messenger?.showSnackBar(
    SnackBar(
      content: Text(error ?? (deletes ? 'Removed ${m.name} and deleted its weights$freed.' : 'Removed ${m.name}.')),
    ),
  );
}

/// Pops true to remove the model, or null to cancel.
class _RemoveModelDialog extends StatelessWidget {
  const _RemoveModelDialog({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final m = model;
    final onDevice = m.llmType == LlmType.onDevice;
    final deletes = onDevice && state.removeDeletesWeights(m);
    final blocked = onDevice ? state.whyCannotRemove(m) : null;
    final size = state.sizeOnDisk(m);
    final sharing = onDevice ? state.sharingWeights(m) : const <RosterModel>[];
    final weights = !onDevice
        ? null
        : blocked != null
        ? 'Not available: $blocked'
        : deletes
        ? '${size == null ? 'Deletes' : 'Frees ${formatGb(size)} by deleting'} its weights from Ollama on this device, '
              'for every program that uses Ollama, not only Alembra.'
        : state.isOnOtherDevice(m)
        ? 'Its weights stay on ${m.deviceName ?? 'the other device'}, where Alembra adds it again the next time it '
              'runs there unless they are deleted.'
        : sharing.isNotEmpty
        ? 'Its weights stay in Ollama: ${sharing.first.name} uses them.'
        : 'Its weights are no longer in Ollama on this device.';
    return AlertDialog(
      key: const Key('remove-model-dialog'),
      title: Text('Remove ${m.name}?'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.trainingMode != TrainingMode.off) ...[
              Row(
                key: const Key('remove-training-warning'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(padding: EdgeInsets.only(top: 3), child: SolidTriangle(size: 14)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      m.trainingMode == TrainingMode.continuous
                          ? '${m.name} is being trained continuously. Removing it stops its training.'
                          : '${m.name} is trained periodically (${m.trainingSchedule.label}). '
                                'Removing it stops its training.',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'It leaves the Model Library, the Model Roster and the Active Roster. '
              'Past consultations keep its responses, and your Refinements are not affected.',
            ),
            if (weights != null) ...[
              const SizedBox(height: 12),
              Text(weights, key: const Key('remove-weights'), style: theme.textTheme.bodyMedium),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-remove'),
          onPressed: blocked == null ? () => Navigator.pop(context, true) : null,
          child: Text(deletes ? 'Remove and delete' : 'Remove'),
        ),
      ],
    );
  }
}

// ── Frontier Models ──────────────────────────────────────────────────────────

class _AddFrontierModel extends StatefulWidget {
  const _AddFrontierModel();

  @override
  State<_AddFrontierModel> createState() => _AddFrontierModelState();
}

class _AddFrontierModelState extends State<_AddFrontierModel> {
  static const _providers = ['Anthropic', 'Google', 'Meta', 'OpenAI', 'Mistral', 'Other (LiteLLM)'];
  var _provider = _providers.first;
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _add() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final route = _provider == 'Other (LiteLLM)' ? 'LiteLLM' : '$_provider via LiteLLM';
    AppScope.of(context).addModel(name, LlmType.frontierSaas, route);
  }

  @override
  Widget build(BuildContext context) => Section(
    title: 'Add a Frontier Model',
    trailing: const OpenQuestionBadge('Q5', tooltip: 'Frontier terms of service and training eligibility: Q5'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: const Key('frontier-provider'),
          initialValue: _provider,
          decoration: const InputDecoration(labelText: 'Provider', border: OutlineInputBorder()),
          items: [for (final p in _providers) DropdownMenuItem(value: p, child: Text(p))],
          onChanged: (v) => setState(() => _provider = v ?? _provider),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const Key('frontier-model-name'),
          controller: _name,
          decoration: const InputDecoration(
            labelText: 'Model name',
            hintText: 'As your provider names it',
            helperText: "The model ID from your provider's API documentation, such as gpt-5 or claude-opus-5-5.",
            helperMaxLines: 2,
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 8),
        Text(
          "The provider's API key stays on your Gateway, never in the app. "
          'New Frontier Models start as RAG-only.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('add-frontier'),
          onPressed: _add,
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add model'),
        ),
      ],
    ),
  );
}

// ── On Device Knowledge Cloud ──────────────────────────────────────────────────────────────

class _PullOnDeviceModel extends StatelessWidget {
  const _PullOnDeviceModel();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Nothing can be added while the Local Model Gateway or Ollama is down (A3).
    final blocker = state.deviceBlocker;
    return Section(
      title: 'Add an On Device Knowledge Cloud model',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (blocker != null) ...[
            DeviceBlockerLine(key: const Key('manage-device-blocker'), check: blocker),
            const SizedBox(height: 8),
          ],
          Text(
            'Choose from models recommended for this machine, search Hugging Face, or pull from the Ollama catalog.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('add-on-device'),
                onPressed: blocker == null ? () => showAddOnDeviceModel(context) : null,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add model'),
              ),
              OutlinedButton.icon(
                key: const Key('open-doctor'),
                onPressed: state.openDoctor,
                icon: const Icon(Icons.health_and_safety_outlined, size: 16),
                label: const Text('Run Local Device Doctor'),
              ),
            ],
          ),
          for (final job in state.pulls.values) ...[const SizedBox(height: 12), DownloadTile(job: job)],
          for (final failure in state.failedPulls.values) ...[
            const SizedBox(height: 12),
            FailedDownloadTile(failure: failure),
          ],
          const SizedBox(height: 12),
          _GpuMemory(lines: state.gpuMemoryLines),
        ],
      ),
    );
  }
}

/// The **GPU memory** heading and its lines: the GPU's memory, and what the
/// On Device models would use if all were loaded at once.
class _GpuMemory extends StatelessWidget {
  const _GpuMemory({required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('gpu-memory'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('GPU memory', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: theme.textTheme.bodyMedium),
                Expanded(child: Text(line, style: theme.textTheme.bodyMedium)),
              ],
            ),
          ),
      ],
    );
  }
}

// ── Personal Knowledge Cloud ───────────────────────────────────────────────

class _ConnectPersonalCloud extends StatefulWidget {
  const _ConnectPersonalCloud();

  @override
  State<_ConnectPersonalCloud> createState() => _ConnectPersonalCloudState();
}

class _ConnectPersonalCloudState extends State<_ConnectPersonalCloud> {
  final _name = TextEditingController(text: 'Alembra Personal');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _connect() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    AppScope.of(
      context,
    ).addModel(name, LlmType.personalKnowledgeCloud, 'Personal Knowledge Cloud (vLLM on Google Cloud)');
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Section(
      title: 'Your Personal Knowledge Cloud',
      trailing: const OpenQuestionBadge('Q31', tooltip: 'What the Alembra-hosted option is: Q31'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const InfoRow('Runs in', 'Your own Google Cloud account (sample project)'),
          InfoRow('Gateway', state.config.gatewayUrl),
          const SizedBox(height: 8),
          TextField(
            key: const Key('personal-cloud-name'),
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Knowledge Cloud LLM name',
              helperText: 'How it appears in your Model Library',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _connect(),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('connect-personal-cloud'),
                onPressed: _connect,
                icon: const Icon(Icons.link, size: 16),
                label: const Text('Connect'),
              ),
              Tooltip(
                message: 'Set up your Personal Knowledge Cloud in your own Google Cloud account (planned)',
                child: OutlinedButton.icon(
                  onPressed: () => showMockSnack(context, 'Deploying to Google Cloud is planned for 27.2 (mock).'),
                  icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                  label: const Text('Deploy to Google Cloud'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Shared Knowledge Cloud ─────────────────────────────────────────────────

class _JoinSharedCloud extends StatefulWidget {
  const _JoinSharedCloud();

  @override
  State<_JoinSharedCloud> createState() => _JoinSharedCloudState();
}

class _JoinSharedCloudState extends State<_JoinSharedCloud> {
  final _invite = TextEditingController();

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  void _join() {
    final code = _invite.text.trim();
    if (code.isEmpty) return;
    AppScope.of(context).addModel('Shared LLM ($code)', LlmType.sharedKnowledgeCloud, 'Shared Knowledge Cloud (vLLM)');
    _invite.clear();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Section(
      title: 'Join a Shared Knowledge Cloud',
      trailing: const OpenQuestionBadge('Q35', tooltip: 'Membership and guardrails are open: Q35'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('shared-invite'),
            controller: _invite,
            decoration: const InputDecoration(
              labelText: 'Invite code',
              helperText: "From your team's or organization's Knowledge Cloud administrator",
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _join(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('join-shared-cloud'),
            onPressed: _join,
            icon: const Icon(Icons.group_add_outlined, size: 16),
            label: const Text('Join'),
          ),
          if (state.config.isDataSteward) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => showMockSnack(context, 'Managing members is open (Q35, mock).'),
              icon: const Icon(Icons.manage_accounts_outlined, size: 16),
              label: const Text('Manage members'),
            ),
          ],
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../widgets/common.dart';
import 'add_on_device_model.dart';
import 'downloads.dart';
import 'local_device_doctor.dart';

/// Panel 3 in the Model Inventory view: the management page of one model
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
              if (type == LlmType.onDevice && state.notInInventory.isNotEmpty) const _ImportFromOllama(),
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
        state.isOnOtherDevice(model) ? 'Not on this device · ${model.deviceName ?? 'another device'}' : model.provider,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        key: ValueKey('remove-${model.id}'),
        tooltip: 'Remove ${model.name} from the Model Inventory',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => confirmRemoveModel(context, model),
      ),
      onTap: () => state.selectModel(model.id),
    );
  }
}

/// Asks before removing [m] from the Model Inventory, warning first if it is
/// being trained. An On Device model also asks whether to delete its weights,
/// showing the disk space each choice frees (step A8).
Future<void> confirmRemoveModel(BuildContext context, RosterModel m) async {
  final state = AppScope.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final deleteWeights = await showDialog<bool>(
    context: context,
    builder: (_) => AppScope(
      state: state,
      child: _RemoveModelDialog(model: m),
    ),
  );
  if (deleteWeights == null) return;
  if (m.llmType != LlmType.onDevice) {
    state.removeModel(m.id);
    return;
  }
  final size = state.sizeOnDisk(m);
  final error = await state.removeOnDeviceModel(m.id, deleteWeights: deleteWeights);
  final freed = deleteWeights && size != null ? ', freeing ${formatGb(size)}' : '';
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        error ??
            (deleteWeights
                ? 'Removed ${m.name} and deleted its weights$freed.'
                : 'Removed ${m.name}. Its weights stay in Ollama, under Already in Ollama.'),
      ),
    ),
  );
}

/// Pops true to delete the weights as well, false to remove the entry only,
/// or null to cancel.
class _RemoveModelDialog extends StatefulWidget {
  const _RemoveModelDialog({required this.model});

  final RosterModel model;

  @override
  State<_RemoveModelDialog> createState() => _RemoveModelDialogState();
}

class _RemoveModelDialogState extends State<_RemoveModelDialog> {
  bool _deleteWeights = false;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final m = widget.model;
    final onDevice = m.llmType == LlmType.onDevice;
    final whyStay = onDevice ? state.whyWeightsStay(m) : null;
    final size = state.sizeOnDisk(m);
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
                          : '${m.name} is trained in batches (${m.batchSchedule.label.toLowerCase()}). '
                                'Removing it stops its training.',
                      style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            const Text(
              'It leaves the Model Inventory, the Model Roster and the Active Roster. '
              'Past consultations keep its responses, and your Refinements are not affected.',
            ),
            if (onDevice) ...[
              const SizedBox(height: 12),
              RadioGroup<bool>(
                groupValue: _deleteWeights,
                onChanged: (v) => setState(() => _deleteWeights = v ?? false),
                child: Column(
                  children: [
                    RadioListTile<bool>(
                      key: const Key('remove-alembra-only'),
                      value: false,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Remove from Alembra only'),
                      subtitle: Text(
                        state.isOnOtherDevice(m)
                            ? 'Frees no disk space here. Its weights stay on ${m.deviceName ?? 'the other device'}.'
                            : 'Frees no disk space. Its weights stay in Ollama, so it can be added again '
                                  'from Already in Ollama.',
                      ),
                    ),
                    RadioListTile<bool>(
                      key: const Key('remove-delete-weights'),
                      value: true,
                      enabled: whyStay == null,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Remove and delete the weights'),
                      subtitle: Text(
                        whyStay != null
                            ? 'Not available: $whyStay'
                            : size == null
                            ? 'Deletes its weights from Ollama on this device.'
                            : 'Frees ${formatGb(size)} by deleting its weights from Ollama on this device.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-remove'),
          onPressed: () => Navigator.pop(context, _deleteWeights && whyStay == null),
          child: Text(_deleteWeights ? 'Remove and delete' : 'Remove'),
        ),
      ],
    );
  }
}

// ── Frontier SaaS ──────────────────────────────────────────────────────────

class _AddFrontierModel extends StatefulWidget {
  const _AddFrontierModel();

  @override
  State<_AddFrontierModel> createState() => _AddFrontierModelState();
}

class _AddFrontierModelState extends State<_AddFrontierModel> {
  static const _providers = ['Anthropic', 'Google', 'OpenAI', 'Mistral', 'Other (LiteLLM)'];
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
    title: 'Add a Frontier SaaS model',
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
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _add(),
        ),
        const SizedBox(height: 8),
        Text(
          "The provider's API key stays on your Gateway, never in the app. "
          'New Frontier SaaS models start as RAG-only.',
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
    final gpu = state.roster
        .where((m) => m.llmType == LlmType.onDevice && !state.isOnOtherDevice(m))
        .fold<double>(0, (sum, m) => sum + (m.vramGb ?? 0));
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
            'Choose from models recommended for this machine, search Hugging Face, or pull from the Ollama library.',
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
          const SizedBox(height: 12),
          InfoRow('GPU memory', '${gpu.toStringAsFixed(1)} GB for your On Device Knowledge Cloud models'),
        ],
      ),
    );
  }
}

/// Models already in this device's Ollama but not in the Model Inventory,
/// such as models pulled outside Alembra, each with **Add** (step A6).
class _ImportFromOllama extends StatelessWidget {
  const _ImportFromOllama();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final models = state.notInInventory;
    return Section(
      key: const Key('import-from-ollama'),
      title: 'Models Already in Ollama',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            models.length == 1
                ? 'This model is already downloaded in Ollama on this device, but not in the Model Inventory. '
                      'Add it to the Model Inventory to make it available to consult.'
                : 'These models are already downloaded in Ollama on this device, but not in the Model Inventory. '
                      'Add one (or more) to the Model Inventory to make it available to consult.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          for (final i in models)
            ListTile(
              key: ValueKey('importable-${i.providerModelId}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.inventory_2_outlined, size: 20),
              title: Text(i.providerModelId),
              subtitle: Text(
                [
                  formatGb(i.sizeBytes),
                  ?i.quantization,
                  if (i.parameterSize case final p?) '$p parameters',
                  'added to Ollama ${formatAgo(i.modifiedAt)}',
                ].join(' · '),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.tonalIcon(
                    key: ValueKey('import-${i.providerModelId}'),
                    onPressed: state.deviceBlocker == null ? () => state.importInstalled(i) : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add'),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: ValueKey('delete-installed-${i.providerModelId}'),
                    tooltip: 'Delete ${i.providerModelId} from this device',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: state.deviceBlocker == null ? () => _confirmDeleteInstalled(context, i) : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Asks before deleting [i]'s weights from Ollama on this device, then says
/// what happened.
Future<void> _confirmDeleteInstalled(BuildContext context, InstalledModel i) async {
  final state = AppScope.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final id = i.providerModelId;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('delete-installed-dialog'),
      title: Text('Delete $id from this device?'),
      content: SizedBox(
        width: 520,
        child: Text(
          'Frees ${formatGb(i.sizeBytes)} by deleting its weights from Ollama on this device, '
          'for every program that uses Ollama, not only Alembra. To use it again, download it again.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('confirm-delete-installed'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  final error = await state.deleteInstalled(i);
  messenger?.showSnackBar(
    SnackBar(content: Text(error ?? 'Deleted $id from this device, freeing ${formatGb(i.sizeBytes)}.')),
  );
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
              helperText: 'How it appears in your Model Inventory',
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
              OutlinedButton.icon(
                onPressed: () => showMockSnack(context, 'Deploying to Google Cloud is planned for 27.2 (mock).'),
                icon: const Icon(Icons.cloud_upload_outlined, size: 16),
                label: const Text('Deploy to Google Cloud'),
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

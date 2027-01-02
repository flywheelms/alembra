import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'keyboard_shortcuts.dart';
import 'settings_dialog.dart';
import 'status_bar.dart';
import 'views/downloads.dart';
import 'views/roster_view.dart' show TrainingIndicator;
import 'widgets/common.dart';
import 'help/core_help.dart';

/// Opens the details dialog of the status bar item [id]: what it shows now,
/// and any management or configuration it offers (docs/UX_Layout.md, D34).
/// Clicking the item in the status bar opens it, and so does choosing the item
/// in the Alembra status bar dialog.
Future<void> showStatusItem(BuildContext context, String id) {
  // What is loaded changes as Ollama unloads idle models: list it again.
  if (id == 'gpu') AppScope.of(context).refreshLoaded();
  if (id == 'gateway') AppScope.of(context).refreshLocalModelGateway();
  return showDialog<void>(
    context: context,
    builder: (_) => StatusItemDialog(id: id),
  );
}

/// Closes every dialog, to show a view or a management page behind them.
void _closeDialogs(BuildContext context) => Navigator.of(context).popUntil((r) => r is! PopupRoute);

class StatusItemDialog extends StatelessWidget {
  const StatusItemDialog({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    // Rebuilt from the same description as the status bar, so it stays live.
    final e = statusEntries(state).firstWhere((e) => e.id == id);
    return Dialog(
      key: ValueKey('status-item-$id'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: e.name,
              subtitle: e.shown ? e.text : 'Not shown in the status bar now',
              actions: [
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(e.icon, size: 20, color: e.iconColor),
                        const SizedBox(width: 8),
                        Expanded(child: Text(e.text, style: theme.textTheme.titleSmall)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      e.description,
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    ..._controls(context, state),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _controls(BuildContext context, AppState state) => switch (id) {
    'gateway' => _gateway(context, state),
    'gpu' => _gpu(context, state),
    'downloads' => [
      for (final job in state.pulls.values) DownloadTile(job: job, padding: const EdgeInsets.only(bottom: 8)),
      for (final failure in state.failedPulls.values)
        FailedDownloadTile(failure: failure, padding: const EdgeInsets.only(bottom: 8)),
    ],
    'training' => _training(context, state),
    'unreachable' => _unreachable(context, state),
    'offline-lock' => _offlineLock(context, state),
    'blind-mode' => _blindMode(context, state),
    'cost' => _cost(context, state),
    'cloud-cost' => _cloudCost(context, state),
    'zoom' => _zoom(context, state),
    'chord' => _chord(context, state),
    'pairs' => _pairs(context, state),
    _ => const [],
  };

  static Widget _actions(List<Widget> buttons) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
  );

  List<Widget> _gateway(BuildContext context, AppState state) {
    final check = state.localModelGatewayCheck;
    final keys = [
      for (final k in state.providerKeys)
        if (k.isSet) k.label,
    ];
    return [
      InfoRow('Status', check?.message ?? 'Checking…'),
      InfoRow('URL', state.localModelGatewayUrl.isEmpty ? 'Not set' : state.localModelGatewayUrl),
      if (state.localModelGateway case final info?) ...[
        InfoRow('Computer', info.deviceName),
        InfoRow('Version', info.version),
        InfoRow('Hosted model keys', keys.isEmpty ? 'None set' : keys.join(', ')),
      ],
      const InfoRow('Keys are kept', 'Only by the Local Model Gateway, never in the app'),
      InfoRow('Knowledge Cloud Gateway', 'Planned, not used yet (${state.config.gatewayUrl})'),
      _actions([
        OutlinedButton.icon(
          key: const Key('gateway-check'),
          onPressed: state.refreshLocalModelGateway,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Check again'),
        ),
        OutlinedButton.icon(
          key: const Key('gateway-doctor'),
          onPressed: () {
            _closeDialogs(context);
            state.openDoctor(focus: DoctorCheckIds.localModelGateway);
          },
          icon: const Icon(Icons.health_and_safety_outlined, size: 16),
          label: const Text('Open Local Device Doctor'),
        ),
        OutlinedButton.icon(
          key: const Key('gateway-settings'),
          onPressed: () {
            // Opened from the navigator's context: this dialog's own context goes away.
            final host = Navigator.of(context).context;
            _closeDialogs(context);
            showSettingsDialog(host);
          },
          icon: const Icon(Icons.settings_outlined, size: 16),
          label: const Text('Change in Settings'),
        ),
      ]),
    ];
  }

  List<Widget> _gpu(BuildContext context, AppState state) {
    final loaded = state.loadedHere;
    final theme = Theme.of(context);
    String nameOf(String id) =>
        state.roster
            .where((m) => m.llmType == LlmType.onDevice && !state.isOnOtherDevice(m) && m.providerModelId == id)
            .firstOrNull
            ?.name ??
        id;
    String expiry(DateTime? at) {
      if (at == null) return 'kept loaded';
      final left = at.difference(DateTime.now());
      if (left.inMinutes < 1) return 'unloads within a minute';
      return 'unloads in ${left.inMinutes} min if idle';
    }

    return [
      Text('Loaded now', style: theme.textTheme.titleSmall),
      const SizedBox(height: 4),
      if (loaded == null)
        const Text('What is loaded cannot be listed: the Local Model Gateway or Ollama is not running.')
      else if (loaded.isEmpty)
        const Text('No model is loaded.')
      else
        for (final l in loaded)
          ListTile(
            key: ValueKey('loaded-${l.providerModelId}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(nameOf(l.providerModelId)),
            subtitle: Text('${l.vramGb.toStringAsFixed(1)} GB · ${expiry(l.expiresAt)}'),
            trailing: OutlinedButton(
              key: ValueKey('unload-${l.providerModelId}'),
              onPressed: () => state.unloadProviderModel(l.providerModelId),
              child: const Text('Unload'),
            ),
          ),
      if (loaded != null)
        InfoRow(
          'In use',
          '${state.residentVramGb.toStringAsFixed(1)} GB'
              '${state.gpuTotalGb == null ? '' : ' of ${state.gpuTotalGb!.round()} GB'}',
        ),
      const SizedBox(height: 8),
      InfoRow('Active Roster needs', '${state.consultRosterVramGb.toStringAsFixed(1)} GB together'),
      if (state.onDeviceModelsTakeTurns) const Text(onDeviceTakeTurnsMessage, key: Key('gpu-dialog-turns')),
      _actions([
        OutlinedButton.icon(
          key: const Key('gpu-manage'),
          onPressed: () {
            _closeDialogs(context);
            state.manageCategory(LlmType.onDevice);
          },
          icon: const Icon(Icons.tune, size: 16),
          label: const Text('Manage On Device Knowledge Cloud models'),
        ),
        OutlinedButton.icon(
          key: const Key('gpu-doctor'),
          onPressed: () {
            _closeDialogs(context);
            state.openDoctor();
          },
          icon: const Icon(Icons.health_and_safety_outlined, size: 16),
          label: const Text('Run Local Device Doctor'),
        ),
      ]),
    ];
  }

  List<Widget> _training(BuildContext context, AppState state) => [
    if (state.training) ...[LinearProgressIndicator(value: state.trainingProgress), const SizedBox(height: 8)],
    Text('Models being trained', style: Theme.of(context).textTheme.titleSmall),
    const SizedBox(height: 4),
    if (state.trainingModels.isEmpty)
      const Text('None. Every Consultation is still captured, so any model can be trained later.'),
    for (final m in state.trainingModels)
      ListTile(
        key: ValueKey('training-model-${m.id}'),
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: TrainingIndicator(model: m, size: 18),
        title: Text(m.name),
        subtitle: Text('${m.llmType.label} · ${m.trainingLabel}'),
        onTap: () {
          _closeDialogs(context);
          state.openPipelineFor(m);
        },
      ),
    const SizedBox(height: 8),
    InfoRow('Serving', state.activeCheckpoint?.version ?? 'No checkpoint yet'),
    InfoRow('Approved pairs', '${state.approvedPairCount}'),
    _actions([
      FilledButton.icon(
        key: const Key('training-train-now'),
        onPressed: state.training ? null : state.trainNow,
        icon: const Icon(Icons.play_arrow, size: 16),
        label: const Text('Train now'),
      ),
      OutlinedButton.icon(
        key: const Key('training-open'),
        onPressed: () {
          _closeDialogs(context);
          state.setView(AppView.training);
        },
        icon: const Icon(Icons.model_training, size: 16),
        label: const Text('Open Training Pipelines'),
      ),
    ]),
  ];

  List<Widget> _unreachable(BuildContext context, AppState state) {
    final down = state.unreachableInConsultRoster;
    return [
      if (down.isEmpty) const Text('All Active Roster models are reachable.'),
      for (final m in down)
        ListTile(
          key: ValueKey('unreachable-${m.id}'),
          contentPadding: EdgeInsets.zero,
          title: Text(m.name),
          subtitle: Text(m.provider),
          trailing: Wrap(
            spacing: 4,
            children: [
              IconButton(
                tooltip: 'Test connection',
                icon: const Icon(Icons.monitor_heart_outlined),
                onPressed: () => state.checkHealth(m),
              ),
              IconButton(
                key: ValueKey('unreachable-remove-${m.id}'),
                tooltip: 'Remove from the Active Roster',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => state.deactivate([m]),
              ),
            ],
          ),
        ),
      _actions([
        OutlinedButton.icon(
          key: const Key('unreachable-open-library'),
          onPressed: () {
            _closeDialogs(context);
            if (state.view != AppView.roster) state.setView(AppView.roster);
          },
          icon: const Icon(Icons.hub_outlined, size: 16),
          label: const Text('Open the Model Library'),
        ),
      ]),
    ];
  }

  List<Widget> _offlineLock(BuildContext context, AppState state) {
    final blocked = state.activeRoster.where(state.blockedByOfflineLock).toList();
    return [
      SwitchListTile(
        key: const Key('offline-lock-switch'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Offline Lock'),
        subtitle: const Text('Only On Device Knowledge Cloud models can be consulted while it is on'),
        value: state.offlineLock,
        onChanged: (_) => state.toggleOfflineLock(),
      ),
      if (blocked.isNotEmpty)
        Text(
          '${state.offlineLock ? 'Blocking' : 'Would block'}: ${blocked.map((m) => m.name).join(', ')}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ];
  }

  List<Widget> _blindMode(BuildContext context, AppState state) => [
    Align(alignment: AlignmentDirectional.centerEnd, child: blindModeHelp()),
    SwitchListTile(
      key: const Key('blind-mode-switch'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Blind Mode for this consultation'),
      subtitle: const Text('Responses are labeled A, B, C until you reveal them'),
      value: state.blindMode,
      onChanged: (_) => state.toggleBlindMode(),
    ),
    SwitchListTile(
      key: const Key('blind-mode-default'),
      contentPadding: EdgeInsets.zero,
      title: const Text('On for every new consultation'),
      subtitle: const Text('New consultations start with model names hidden. Change it here or in Settings.'),
      value: state.config.blindModeDefault,
      onChanged: (v) => state.saveConfig(state.config.copy()..blindModeDefault = v),
    ),
  ];

  List<Widget> _cost(BuildContext context, AppState state) {
    final paid = state.activeRoster.where((m) => m.costPer1kTokens > 0).toList();
    return [
      InfoRow('This session', '\$${state.consultationCost.toStringAsFixed(3)}'),
      for (final m in paid) InfoRow(m.name, '\$${m.costPer1kTokens.toStringAsFixed(3)} / 1k tokens'),
      if (state.distillationModel case final d?)
        InfoRow(
          'Distillation Model: ${d.name}',
          d.costPer1kTokens > 0 ? '\$${d.costPer1kTokens.toStringAsFixed(3)} / 1k tokens' : 'No per-token cost',
        ),
      const InfoRow('On Device Knowledge Cloud', 'Free'),
      const InfoRow('Personal and Shared Knowledge Clouds', 'Billed by your cloud account; see Cloud cost'),
    ];
  }

  List<Widget> _cloudCost(BuildContext context, AppState state) {
    final cost = state.cloudCost;
    final budget = state.config.cloudBudget;
    final over = state.overCloudBudget;
    return [
      InfoRow(
        'This month so far',
        cost == null ? 'Not known yet' : formatDollars(cost.monthToDate),
        key: const Key('cloud-cost-month'),
        valueColor: over ? AlembraColors.red : null,
      ),
      InfoRow('Cloud budget', budget == null ? 'Not set' : '${formatDollars(budget)} a month'),
      if (cost != null && budget != null && budget > 0)
        InfoRow(
          over ? 'Over budget by' : 'Left this month',
          over
              ? '${formatDollars(cost.monthToDate - budget)} (${(cost.monthToDate * 100 / budget).round()}% of budget)'
              : '${formatDollars(budget - cost.monthToDate)} (${(cost.monthToDate * 100 / budget).round()}% used)',
          valueColor: over ? AlembraColors.red : null,
        ),
      if (cost != null) InfoRow('Updated', TimeOfDay.fromDateTime(cost.asOf).format(context)),
      if (state.cloudCostError case final error?) InfoRow('Last update failed', error),
      if (state.offlineLock) const InfoRow('Offline Lock', 'On: the cost is not updated until it is off'),
      _actions([
        OutlinedButton.icon(
          key: const Key('cloud-budget-settings'),
          onPressed: () {
            // Opened from the navigator's context: this dialog's own context goes away.
            final host = Navigator.of(context).context;
            _closeDialogs(context);
            showSettingsDialog(host);
          },
          icon: const Icon(Icons.settings_outlined, size: 16),
          label: Text(budget == null ? 'Set a budget in Settings' : 'Change the budget in Settings'),
        ),
        OutlinedButton.icon(
          key: const Key('cloud-cost-refresh'),
          onPressed: state.offlineLock ? null : state.refreshCloudCost,
          icon: const Icon(Icons.refresh, size: 16),
          label: const Text('Update now'),
        ),
      ]),
    ];
  }

  List<Widget> _zoom(BuildContext context, AppState state) => [
    Row(
      children: [
        IconButton.outlined(
          key: const Key('zoom-out'),
          tooltip: state.keymap.hint('Zoom out', AppShortcut.zoomOut),
          onPressed: state.config.zoomLevel > AppState.minZoomLevel ? () => state.zoomBy(-1) : null,
          icon: const Icon(Icons.zoom_out),
        ),
        SizedBox(width: 72, child: Text('${(state.zoomFactor * 100).round()}%', textAlign: TextAlign.center)),
        IconButton.outlined(
          key: const Key('zoom-in'),
          tooltip: state.keymap.hint('Zoom in', AppShortcut.zoomIn),
          onPressed: state.config.zoomLevel < AppState.maxZoomLevel ? () => state.zoomBy(1) : null,
          icon: const Icon(Icons.zoom_in),
        ),
        const SizedBox(width: 12),
        TextButton(
          key: const Key('zoom-reset'),
          onPressed: state.config.zoomLevel == 0 ? null : state.resetZoom,
          child: const Text('Reset to 100%'),
        ),
      ],
    ),
  ];

  List<Widget> _chord(BuildContext context, AppState state) => [
    _actions([
      OutlinedButton.icon(
        key: const Key('chord-shortcuts'),
        onPressed: () {
          // Opened from the navigator's context: this dialog's own context goes away.
          final host = Navigator.of(context).context;
          _closeDialogs(context);
          showKeyboardShortcuts(host);
        },
        icon: const Icon(Icons.keyboard, size: 16),
        label: const Text('Show keyboard shortcuts'),
      ),
    ]),
  ];

  List<Widget> _pairs(BuildContext context, AppState state) => [
    InfoRow('Approved', '${state.approvedPairCount}'),
    InfoRow('All Preference Pairs', '${state.pairs.length}'),
    _actions([
      OutlinedButton.icon(
        key: const Key('pairs-open'),
        onPressed: () {
          _closeDialogs(context);
          state.setView(AppView.dataset);
        },
        icon: const Icon(Icons.dataset_outlined, size: 16),
        label: const Text('Open the Dataset'),
      ),
      OutlinedButton.icon(
        key: const Key('pairs-export'),
        onPressed: () async {
          final r = await state.exportApproved();
          if (context.mounted) showMockSnack(context, exportedMessage(r));
        },
        icon: const Icon(Icons.download_outlined, size: 16),
        label: const Text('Export approved (JSONL)'),
      ),
    ]),
  ];
}

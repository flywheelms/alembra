import 'package:flutter/material.dart';

import '../data/repositories.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'brand.dart';
import 'keyboard_shortcuts.dart';
import 'status_item_dialog.dart';
import 'widgets/common.dart';

/// Panel 4: the status bar (docs/UX_Layout.md).
class StatusBar extends StatelessWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final entries = statusEntries(state);

    return Container(
      height: 26,
      width: double.infinity,
      alignment: Alignment.centerLeft,
      color: state.offlineLock ? scheme.tertiaryContainer : scheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: DefaultTextStyle.merge(
        style: TextStyle(
          fontSize: 12,
          color: state.offlineLock ? scheme.onTertiaryContainer : scheme.onPrimaryContainer,
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const _AlembraItem(),
              for (final e in entries)
                if (e.shown)
                  _Item(
                    key: e.barKey,
                    icon: e.icon,
                    iconColor: e.iconColor,
                    textColor: e.textColor,
                    text: e.text,
                    tooltip: e.tooltip == null ? '${e.name} details' : '${e.tooltip} · click for details',
                    onTap: () => showStatusItem(context, e.id),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One status bar item, described once so the bar and the details dialog
/// always agree.
class StatusEntry {
  const StatusEntry({
    required this.id,
    required this.icon,
    required this.name,
    required this.text,
    required this.description,
    this.shown = true,
    this.tooltip,
    this.iconColor,
    this.textColor,
    this.barKey,
  });

  final String id;
  final IconData icon;

  /// What the item is, such as "Offline Lock".
  final String name;

  /// The item's current text in the status bar.
  final String text;

  /// What the item shows and what clicking it does.
  final String description;

  /// Whether the item is in the status bar now. Some items appear only when
  /// they have something to say.
  final bool shown;

  /// A short hover summary in the status bar. Clicking any item opens its
  /// details dialog (status_item_dialog.dart).
  final String? tooltip;
  final Color? iconColor;

  /// The item's text color when it must stand out, such as a cost over budget.
  final Color? textColor;
  final Key? barKey;
}

/// Every status bar item after "Alembra", in status bar order.
List<StatusEntry> statusEntries(AppState state) {
  final onDevice = state.consultRoster.where((m) => m.llmType == LlmType.onDevice).toList();
  final vram = onDevice.fold<double>(0, (sum, m) => sum + (m.vramGb ?? 0));
  final down = state.unreachableInConsultRoster;
  final gateway = state.localModelGatewayCheck;
  final pulls = state.pulls.values;
  final pullTotal = pulls.fold<int>(0, (sum, j) => sum + j.totalBytes);
  final pullDone = pulls.fold<int>(0, (sum, j) => sum + j.completedBytes);
  final pullPercent = pullTotal == 0 ? 0 : (pullDone * 100 / pullTotal).floor();
  return [
    StatusEntry(
      id: 'gateway',
      barKey: const Key('gateway-status'),
      icon: gateway?.status == CheckStatus.fail ? Icons.link_off : Icons.link,
      name: 'Local Model Gateway',
      text:
          'Local Model Gateway: ${switch (gateway) {
            null => 'checking…',
            DoctorCheck(status: CheckStatus.fail) when state.localModelGateway != null => 'out of date',
            DoctorCheck(status: CheckStatus.fail) => 'not reachable',
            _ => state.localModelGatewayUrl,
          }}',
      description:
          'The Local Model Gateway on your computer. It runs On Device models, sends each request for an OpenRouter '
          'Model to OpenRouter or directly to its provider, and keeps your hosted model keys.',
      tooltip: gateway?.message ?? 'Checking the Local Model Gateway',
    ),
    StatusEntry(
      id: 'sync',
      barKey: const Key('sync-status'),
      shown: state.syncStatus.connected || state.syncStatus.pending > 0 || state.syncStatus.error != null,
      icon: state.syncStatus.error != null ? Icons.cloud_off_outlined : Icons.cloud_done_outlined,
      name: 'Google Drive',
      text: switch (state.syncStatus) {
        SyncStatus(firstSync: (final done, final total)) => 'Drive: downloading $done of $total',
        SyncStatus(paused: true, :final pending) =>
          'Drive: waiting for Offline Lock${pending > 0 ? ' ($pending)' : ''}',
        SyncStatus(error: _?, :final pending) => 'Drive: not synced${pending > 0 ? ' ($pending waiting)' : ''}',
        SyncStatus(pending: final n) when n > 0 => 'Drive: $n ${n == 1 ? 'change' : 'changes'} waiting',
        _ => 'Drive: synced',
      },
      description:
          'Your consultations, Refinements and Preference Pairs are kept in the Alembra folder in your own Google Drive. '
          'Every change is saved on this device at once and uploaded in order; changes from your other devices are '
          'read every 15 seconds. Offline, or under Offline Lock, changes wait on this device and upload later.',
      tooltip: state.syncStatus.error ?? 'Saved to your Google Drive',
    ),
    StatusEntry(
      id: 'gpu',
      barKey: const Key('gpu-status'),
      shown: onDevice.isNotEmpty || (state.loadedHere?.isNotEmpty ?? false),
      icon: Icons.memory,
      name: 'GPU memory',
      text: state.loadedHere == null
          ? 'GPU ${vram.toStringAsFixed(1)} GB'
          : 'GPU ${state.residentVramGb.toStringAsFixed(1)}'
                '${state.gpuTotalGb == null ? ' GB' : ' / ${state.gpuTotalGb!.round()} GB'}',
      description:
          'GPU memory on your own machine in use by loaded On Device Knowledge Cloud models, as Ollama reports it, '
          'out of what the GPU has. Shown while a model is loaded or an On Device Knowledge Cloud model is active. '
          'Its details list what is loaded, each with Unload. When the Active Roster needs more than the GPU has, '
          'Ollama swaps models in and out and responses slow down.',
      tooltip: 'GPU memory in use by On Device Knowledge Cloud models',
    ),
    StatusEntry(
      id: 'downloads',
      barKey: const Key('downloads-status'),
      shown: pulls.isNotEmpty,
      icon: Icons.downloading,
      name: 'Downloads',
      text: pulls.isEmpty
          ? 'No downloads'
          : 'Downloading ${pulls.length} ${pulls.length == 1 ? 'model' : 'models'} · $pullPercent%',
      description:
          'On Device Knowledge Cloud models being downloaded into Ollama. Shown only while a download runs, so you '
          'can keep consulting. Each download can be cancelled here; Ollama keeps what it has and resumes the next time.',
      tooltip: 'On Device Knowledge Cloud models being downloaded',
    ),
    StatusEntry(
      id: 'training',
      icon: Icons.model_training,
      name: 'Knowledge Cloud training',
      text: state.training
          ? 'Training ${(state.trainingProgress * 100).round()}%'
          : switch (state.trainingModels.length) {
              0 => 'No models training',
              1 => '1 model training',
              final n => '$n models training',
            },
      description:
          'Which Knowledge Cloud models are being trained, continuously or in batches, and the progress of the '
          'current run. Consultations are captured whether or not any model is being trained.',
      tooltip: 'Knowledge Cloud models being trained',
    ),
    StatusEntry(
      id: 'unreachable',
      barKey: const Key('unreachable-status'),
      shown: down.isNotEmpty,
      icon: Icons.square,
      name: 'Unreachable models',
      text: down.isEmpty
          ? 'All Active Roster models reachable'
          : '${down.length} ${down.length == 1 ? 'model' : 'models'} unreachable',
      description: 'Active Roster models whose provider cannot be reached. Shown only while there is at least one.',
      tooltip: 'Active Roster models that cannot be reached',
    ),
    StatusEntry(
      id: 'offline-lock',
      icon: state.offlineLock ? Icons.lock : Icons.lock_open,
      name: 'Offline Lock',
      text: state.offlineLock ? 'Offline Lock ON' : 'Offline Lock off',
      description:
          'Blocks all external network calls, so only On Device Knowledge Cloud models can be consulted. '
          'The status bar changes color while it is on.',
      tooltip: 'Offline Lock blocks all external network calls',
    ),
    StatusEntry(
      id: 'blind-mode',
      icon: state.blindMode ? Icons.visibility_off : Icons.visibility,
      name: 'Blind Mode',
      text: state.blindMode ? 'Blind Mode ON' : 'Blind Mode off',
      description:
          'Hides model names while you review the responses and refine them, so brand does not bias the training data.',
      tooltip: 'Blind Mode hides model names',
    ),
    StatusEntry(
      id: 'cost',
      icon: Icons.payments_outlined,
      name: 'Session cost',
      text: 'Session cost ${formatSessionCost(state.consultationCost)}',
      description:
          'The cost of the consultations in this session: OpenRouter Models and the Distillation Model. Through '
          'OpenRouter it is what OpenRouter charged; reached directly, it is estimated from the price and the tokens used. '
          'On Device Knowledge Cloud models cost nothing; Personal and Shared Knowledge Cloud compute is billed by your cloud '
          'account (see Cloud cost).',
      tooltip: 'Cost of consultations in this session',
    ),
    _cloudCostEntry(state),
    StatusEntry(
      id: 'zoom',
      barKey: const Key('zoom-indicator'),
      shown: state.config.zoomLevel != 0,
      icon: Icons.zoom_in,
      name: 'Zoom',
      text: 'Zoom ${(state.zoomFactor * 100).round()}%',
      description:
          'The window zoom. Shown only when it is not 100%. '
          '${state.keymap.hint('Zoom in', AppShortcut.zoomIn)}; ${state.keymap.hint('zoom out', AppShortcut.zoomOut)}; '
          '${state.keymap.hint('reset', AppShortcut.zoomReset)}.',
      tooltip: 'Window zoom',
    ),
    StatusEntry(
      id: 'chord',
      shown: state.pendingChord != null,
      icon: Icons.keyboard,
      name: 'Keyboard chord',
      text: state.pendingChord == null
          ? 'Not waiting for a key'
          : '(${state.pendingChord}) was pressed. Waiting for second key of chord…',
      description:
          'Shown after the first key of a two-key shortcut, such as Ctrl+K Ctrl+S, until the second key is pressed.',
    ),
    StatusEntry(
      id: 'pairs',
      icon: Icons.dataset_outlined,
      name: 'Approved pairs',
      text: '${state.approvedPairCount} approved pairs',
      description:
          'Preference Pairs approved for training. Each pair\'s chosen side is your saved Refinement or, without '
          'one, the turn\'s Distillation. An OpenRouter Model\'s answer is never the chosen side.',
      tooltip: 'Preference Pairs approved for training',
    ),
  ];
}

/// The Personal Knowledge Cloud's Google Cloud cost this month, against the
/// cloud budget in Settings: red once the budget is exceeded.
StatusEntry _cloudCostEntry(AppState state) {
  final cost = state.cloudCost;
  final budget = state.config.cloudBudget;
  final over = state.overCloudBudget;
  return StatusEntry(
    id: 'cloud-cost',
    barKey: const Key('cloud-cost-status'),
    shown: state.hasPersonalKnowledgeCloud && (cost != null || budget != null),
    icon: Icons.cloud_outlined,
    iconColor: over ? AlembraColors.red : null,
    textColor: over ? AlembraColors.red : null,
    name: 'Cloud cost',
    text: switch ((cost, budget)) {
      (final c?, final b?) => 'Cloud ${formatDollars(c.monthToDate)} / ${formatDollars(b)}',
      (final c?, null) => 'Cloud ${formatDollars(c.monthToDate)} this month',
      (null, final b?) => 'Cloud budget ${formatDollars(b)}',
      (null, null) => 'Cloud cost not known yet',
    },
    description:
        'What your Personal Knowledge Cloud has cost in your Google Cloud account this month, against the cloud '
        'budget you set in Settings. Updated every 5 minutes while Alembra is open, and when its window comes back '
        'to the front. The amount turns red once it is over the budget. Google reports billing some hours late, so '
        'your Gateway adds its own estimate of the compute used since.',
    tooltip: over ? 'Over your cloud budget this month' : 'Google Cloud cost this month',
  );
}

/// First status bar item: the word "Alembra". Clicking it opens a dialog
/// that explains every status bar item.
class _AlembraItem extends StatelessWidget {
  const _AlembraItem();

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Status bar details',
      child: InkWell(
        key: const Key('alembra-status'),
        onTap: () => showDialog<void>(context: context, builder: (_) => const StatusDetailsDialog()),
        child: const SizedBox(
          height: 26,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: Text('Alembra', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
        ),
      ),
    );
  }
}

/// Details of every status bar item: its current value and what it does.
class StatusDetailsDialog extends StatelessWidget {
  const StatusDetailsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final entries = statusEntries(state);
    return Dialog(
      key: const Key('status-details-dialog'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PanelHeader(
              title: 'Status bar',
              subtitle: 'Choose an item for details and settings',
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
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in entries)
                      ListTile(
                        key: ValueKey('status-detail-${e.id}'),
                        // Every item opens its own details dialog, over this one.
                        onTap: () => showStatusItem(context, e.id),
                        trailing: const Icon(Icons.chevron_right),
                        leading: Icon(e.icon, size: 20, color: e.iconColor),
                        title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.shown ? 'Now: ${e.text}' : 'Not shown now · ${e.text}'),
                            const SizedBox(height: 2),
                            Text(e.description, style: muted),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    super.key,
    required this.icon,
    required this.text,
    this.tooltip,
    this.onTap,
    this.iconColor,
    this.textColor,
  });

  final IconData icon;
  final String text;
  final String? tooltip;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Icon(icon, size: 13, color: iconColor ?? style.color),
          const SizedBox(width: 4),
          Text(
            text,
            style: textColor == null ? null : TextStyle(color: textColor, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    final body = onTap == null
        ? child
        : InkWell(
            onTap: onTap,
            child: SizedBox(height: 26, child: child),
          );
    return tooltip == null ? body : Tooltip(message: tooltip, child: body);
  }
}

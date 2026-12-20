import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'keyboard_shortcuts.dart';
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
                    text: e.text,
                    tooltip: e.tooltip,
                    onTap: e.onTap,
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
    this.onTap,
    this.iconColor,
    this.barKey,
  });

  final String id;
  final IconData icon;

  /// What the item is, such as "Gateway".
  final String name;

  /// The item's current text in the status bar.
  final String text;

  /// What the item shows and what clicking it does.
  final String description;

  /// Whether the item is in the status bar now. Some items appear only when
  /// they have something to say.
  final bool shown;
  final String? tooltip;
  final VoidCallback? onTap;
  final Color? iconColor;
  final Key? barKey;
}

/// Every status bar item after "Alembra", in status bar order.
List<StatusEntry> statusEntries(AppState state) {
  final onDevice = state.consultRoster.where((m) => m.llmType == LlmType.onDevice).toList();
  final vram = onDevice.fold<double>(0, (sum, m) => sum + (m.vramGb ?? 0));
  final down = state.unreachableInConsultRoster;
  return [
    StatusEntry(
      id: 'gateway',
      icon: state.gatewayConnected ? Icons.link : Icons.link_off,
      name: 'Gateway',
      text: state.gatewayConnected ? 'Gateway: ${state.config.gatewayUrl}' : 'Gateway: disconnected',
      description:
          'The connection to the Gateway, which sends every model request to its provider and keeps API keys. '
          'In this preview, clicking it simulates a disconnect.',
      tooltip: 'Click to simulate a Gateway disconnect',
      onTap: state.toggleGateway,
    ),
    StatusEntry(
      id: 'gpu',
      shown: onDevice.isNotEmpty,
      icon: Icons.memory,
      name: 'GPU memory',
      text: 'GPU ${vram.toStringAsFixed(1)} GB',
      description:
          'GPU memory on your own machine needed by the On Device models in the Active Roster. '
          'Shown only when an On Device model is active. If it exceeds your GPU, models swap in and out of '
          'memory and responses slow down.',
      tooltip: 'GPU memory needed by active On Device models',
    ),
    StatusEntry(
      id: 'training',
      icon: Icons.model_training,
      name: 'Knowledge Cloud training',
      text: state.training ? 'Training ${(state.trainingProgress * 100).round()}%' : 'Training idle',
      description:
          'Continual Training in your Knowledge Cloud: idle, or the progress of the current run on cloud GPU '
          'compute. Click to open the Knowledge Cloud Training view.',
      tooltip: 'Open the Knowledge Cloud Training view',
      onTap: () => state.setView(AppView.training),
    ),
    StatusEntry(
      id: 'unreachable',
      barKey: const Key('unreachable-status'),
      shown: down.isNotEmpty,
      icon: Icons.warning_amber,
      name: 'Unreachable models',
      text: down.isEmpty
          ? 'All Active Roster models reachable'
          : '${down.length} ${down.length == 1 ? 'model' : 'models'} unreachable',
      description:
          'Active Roster models whose provider cannot be reached. Shown only while there is at least one. '
          'Click to open the Model Inventory.',
      tooltip: 'Show the Model Inventory',
      onTap: () {
        if (state.view != AppView.roster) state.setView(AppView.roster);
      },
    ),
    StatusEntry(
      id: 'offline-lock',
      icon: state.offlineLock ? Icons.lock : Icons.lock_open,
      name: 'Offline Lock',
      text: state.offlineLock ? 'Offline Lock ON' : 'Offline Lock off',
      description:
          'Blocks all external network calls, so only On Device models can be consulted. '
          'The status bar changes color while it is on. Click to turn it on or off.',
      tooltip: 'Toggle Offline Lock (blocks all external network calls)',
      onTap: state.toggleOfflineLock,
    ),
    StatusEntry(
      id: 'blind-mode',
      icon: state.blindMode ? Icons.visibility_off : Icons.visibility,
      name: 'Blind Mode',
      text: state.blindMode ? 'Blind Mode ON' : 'Blind Mode off',
      description:
          'Hides model names while you pick Winners, so brand does not bias the training data. '
          'Click to turn it on or off.',
      tooltip: 'Toggle Blind Mode (hide model names while picking Winners)',
      onTap: state.toggleBlindMode,
    ),
    StatusEntry(
      id: 'cost',
      icon: Icons.payments_outlined,
      name: 'Session cost',
      text: 'Session cost \$${state.consultationCost.toStringAsFixed(3)}',
      description:
          'The estimated cost of the consultations in this session: Frontier SaaS models and the Consultation LLM. '
          'On Device models cost nothing; Knowledge Cloud compute is billed by your cloud account.',
      tooltip: 'Estimated cost of consultations in this session',
    ),
    StatusEntry(
      id: 'zoom',
      barKey: const Key('zoom-indicator'),
      shown: state.config.zoomLevel != 0,
      icon: Icons.zoom_in,
      name: 'Zoom',
      text: 'Zoom ${(state.zoomFactor * 100).round()}%',
      description:
          'The window zoom. Shown only when it is not 100%. Click to reset it. '
          '${state.keymap.hint('Zoom in', AppShortcut.zoomIn)}; ${state.keymap.hint('zoom out', AppShortcut.zoomOut)}.',
      tooltip: state.keymap.hint('Reset zoom', AppShortcut.zoomReset),
      onTap: state.resetZoom,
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
          'Preference Pairs approved for training. Every pair comes from a Refined Winner: a selected answer is '
          'never training material without your edit. Click to open the Dataset view.',
      tooltip: 'Open the Dataset view',
      onTap: () => state.setView(AppView.dataset),
    ),
  ];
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
              subtitle: 'What each item shows',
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
  const _Item({super.key, required this.icon, required this.text, this.tooltip, this.onTap, this.iconColor});

  final IconData icon;
  final String text;
  final String? tooltip;
  final VoidCallback? onTap;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Icon(icon, size: 13, color: iconColor ?? style.color),
          const SizedBox(width: 4),
          Text(text),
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

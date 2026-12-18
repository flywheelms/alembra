import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'keyboard_shortcuts.dart';
import 'roadmap_dialog.dart';

/// Panel 4: the status bar (docs/UX_Layout.md).
class StatusBar extends StatelessWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isPro = state.config.product == ProductConfig.alembraPro;
    final vram = state.activeRoster
        .where((m) => m.llmType == LlmType.onDevice)
        .fold<double>(0, (sum, m) => sum + (m.vramGb ?? 0));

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
              const _ProductSwitcher(),
              _Item(
                icon: state.gatewayConnected ? Icons.circle : Icons.circle_outlined,
                iconColor: state.gatewayConnected ? Colors.greenAccent.shade400 : Colors.redAccent,
                text: state.gatewayConnected ? 'Gateway: ${state.config.gatewayUrl}' : 'Gateway: disconnected',
                tooltip: 'Click to simulate a Gateway disconnect',
                onTap: state.toggleGateway,
              ),
              if (isPro)
                _Item(
                  icon: vram > 24 ? Icons.warning_amber : Icons.memory,
                  iconColor: vram > 24 ? Colors.orangeAccent : null,
                  text: 'GPU ${vram.toStringAsFixed(1)} / 24 GB${vram > 24 ? ' — over budget, models will swap' : ''}',
                  tooltip: 'GPU memory needed by active local models',
                ),
              if (isPro)
                _Item(
                  icon: Icons.model_training,
                  text: state.training ? 'Training ${(state.trainingProgress * 100).round()}%' : 'Training idle',
                  tooltip: 'Open the Training view',
                  onTap: () => state.setView(AppView.training),
                ),
              if (state.unreachableInConsultRoster case final down when down.isNotEmpty)
                _Item(
                  key: const Key('unreachable-status'),
                  icon: Icons.warning_amber,
                  text: '${down.length} ${down.length == 1 ? 'model' : 'models'} unreachable',
                  tooltip: 'Show the Model Roster',
                  onTap: () {
                    if (state.view != AppView.roster) state.setView(AppView.roster);
                  },
                ),
              _Item(
                icon: state.offlineLock ? Icons.lock : Icons.lock_open,
                text: state.offlineLock ? 'Offline Lock ON' : 'Offline Lock off',
                tooltip: 'Toggle Offline Lock (blocks all external network calls)',
                onTap: state.toggleOfflineLock,
              ),
              _Item(
                icon: state.blindMode ? Icons.visibility_off : Icons.visibility,
                text: state.blindMode ? 'Blind Mode ON' : 'Blind Mode off',
                tooltip: 'Toggle Blind Mode (hide model names while picking Winners)',
                onTap: state.toggleBlindMode,
              ),
              _Item(
                icon: Icons.payments_outlined,
                text: 'Session cost \$${state.consultationCost.toStringAsFixed(3)}',
                tooltip: 'Estimated frontier API cost of consultations in this session',
              ),
              if (state.config.zoomLevel != 0)
                _Item(
                  key: const Key('zoom-indicator'),
                  icon: Icons.zoom_in,
                  text: 'Zoom ${(state.zoomFactor * 100).round()}%',
                  tooltip: state.keymap.hint('Reset zoom', AppShortcut.zoomReset),
                  onTap: state.resetZoom,
                ),
              if (state.pendingChord != null)
                _Item(
                  icon: Icons.keyboard,
                  text: '(${state.pendingChord}) was pressed. Waiting for second key of chord…',
                ),
              _Item(
                icon: Icons.dataset_outlined,
                text: '${state.approvedPairCount} approved pairs',
                tooltip: 'Open the Dataset view',
                onTap: () => state.setView(AppView.dataset),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// First status bar item: a drop-down of the Alembra versions. Each version has
/// its own Settings. Unimplemented versions open a Product Roadmap dialog and
/// leave the app unchanged.
class _ProductSwitcher extends StatelessWidget {
  const _ProductSwitcher();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final current = state.config.product;
    final style = DefaultTextStyle.of(context).style;
    return PopupMenuButton<ProductConfig>(
      key: const Key('product-switcher'),
      tooltip: 'Alembra version',
      position: PopupMenuPosition.over,
      initialValue: current,
      constraints: const BoxConstraints(minWidth: 280, maxWidth: 480),
      onSelected: (product) {
        if (product == current) return;
        if (!product.isImplemented) {
          showRoadmapDialog(context, product);
          return;
        }
        state.saveConfig(state.config.copy()..product = product);
      },
      itemBuilder: (_) => [
        for (final p in ProductConfig.values)
          PopupMenuItem(
            value: p,
            child: Row(
              children: [
                SizedBox(width: 24, child: p == current ? const Icon(Icons.check, size: 16) : null),
                Expanded(child: Text(p.label, overflow: TextOverflow.ellipsis)),
                if (!p.isImplemented)
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Text(
                      'Roadmap ${p.release}',
                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
      ],
      child: SizedBox(
        height: 26,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Icon(Icons.hub_outlined, size: 13, color: style.color),
              const SizedBox(width: 4),
              Text(current.label, style: const TextStyle(fontWeight: FontWeight.w600)),
              Icon(Icons.arrow_drop_down, size: 16, color: style.color),
            ],
          ),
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

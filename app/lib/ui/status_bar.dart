import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';

/// Panel 4: the status bar (docs/UX_Layout.md).
class StatusBar extends StatelessWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isPro = state.config.product == ProductConfig.alembraPro;
    final vram = state.activeRoster
        .where((m) => m.source == ModelSource.local)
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
              _Item(
                icon: state.gatewayConnected ? Icons.circle : Icons.circle_outlined,
                iconColor: state.gatewayConnected ? Colors.greenAccent.shade400 : Colors.redAccent,
                text: state.gatewayConnected ? 'Gateway: ${state.config.gatewayUrl}' : 'Gateway: disconnected',
                tooltip: 'Click to simulate a Gateway disconnect',
                onTap: state.toggleGateway,
              ),
              _Item(
                icon: Icons.hub_outlined,
                text: state.config.product.label,
                tooltip: 'Product configuration (Settings)',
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

class _Item extends StatelessWidget {
  const _Item({required this.icon, required this.text, this.tooltip, this.onTap, this.iconColor});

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

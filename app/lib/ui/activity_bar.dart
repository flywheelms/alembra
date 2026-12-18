import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'keyboard_shortcuts.dart';
import 'settings_dialog.dart';

/// Panel 1: the activity bar (docs/UX_Layout.md).
class ActivityBar extends StatelessWidget {
  const ActivityBar({super.key});

  static IconData iconFor(AppView v) => switch (v) {
    AppView.roster => Icons.groups_2_outlined,
    AppView.consultation => Icons.forum_outlined,
    AppView.dataset => Icons.dataset_outlined,
    AppView.training => Icons.model_training,
    AppView.memory => Icons.psychology_outlined,
    AppView.stewardship => Icons.verified_user_outlined,
    AppView.account => Icons.account_circle_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 52,
      color: scheme.surfaceContainerLowest,
      child: Column(
        children: [
          const SizedBox(height: 6),
          for (final v in state.visibleViews) _Glyph(view: v),
          const Spacer(),
          if (state.showAccount) const _Glyph(view: AppView.account),
          _GlyphButton(
            icon: Icons.settings_outlined,
            tooltip: keyHint(context, 'Settings', AppShortcut.openSettings),
            selected: false,
            onTap: () => showSettingsDialog(context),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph({required this.view});

  final AppView view;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return _GlyphButton(
      icon: ActivityBar.iconFor(view),
      tooltip:
          '${switch (view) {
            AppView.consultation => keyHint(context, view.label, AppShortcut.showConsultation),
            AppView.roster => keyHint(context, view.label, AppShortcut.showRoster),
            _ => view.label,
          }}  · Release ${view.release}',
      selected: state.view == view,
      onTap: () => state.setView(view),
    );
  }
}

class _GlyphButton extends StatelessWidget {
  const _GlyphButton({required this.icon, required this.tooltip, required this.selected, required this.onTap});

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: selected ? scheme.primary : Colors.transparent, width: 2)),
          ),
          child: Center(child: Icon(icon, size: 26, color: selected ? scheme.onSurface : scheme.onSurfaceVariant)),
        ),
      ),
    );
  }
}

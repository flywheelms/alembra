import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'about_dialog.dart';
import 'brand.dart';
import 'keyboard_shortcuts.dart';
import 'settings_dialog.dart';
import 'widgets/distillation_icon.dart';

/// Panel 1: the activity bar (docs/UX_Layout.md).
class ActivityBar extends StatelessWidget {
  const ActivityBar({super.key});

  /// The glyph for [v]: a Material icon, or Alembra's own Distillation icon.
  static Widget iconFor(AppView v, {double size = 26, Color? color}) => switch (v) {
    AppView.distillation => DistillationIcon(size: size, color: color),
    _ => Icon(
      switch (v) {
        AppView.roster => Icons.hub_outlined,
        AppView.consultation => Icons.forum_outlined,
        AppView.dataset => Icons.dataset_outlined,
        AppView.training => Icons.model_training,
        AppView.memory => Icons.psychology_outlined,
        AppView.stewardship => Icons.verified_user_outlined,
        AppView.account || AppView.distillation => Icons.account_circle_outlined,
      },
      size: size,
      color: color,
    ),
  };

  /// The shortcut that opens [v], shown on the second line of its tooltip.
  static AppShortcut? shortcutFor(AppView v) => switch (v) {
    AppView.roster => AppShortcut.showRoster,
    AppView.consultation => AppShortcut.showConsultation,
    AppView.distillation => AppShortcut.showDistillation,
    AppView.dataset => AppShortcut.showDataset,
    AppView.training => AppShortcut.showTraining,
    AppView.account => AppShortcut.showAccount,
    AppView.memory || AppView.stewardship => null,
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
          const _Logo(),
          for (final v in state.visibleViews) _Glyph(view: v),
          const Spacer(),
          const _Glyph(view: AppView.account),
          _GlyphButton(
            glyph: (color) => Icon(Icons.settings_outlined, size: 26, color: color),
            tooltip: AppScope.of(context).keymap.hintBelow('Settings', AppShortcut.openSettings),
            selected: false,
            onTap: () => showSettingsDialog(context),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// The mark at the top of Panel 1; opens About Alembra.
class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'About Alembra',
    waitDuration: const Duration(milliseconds: 400),
    child: InkWell(
      key: const Key('about-logo'),
      onTap: () => showAboutAlembra(context),
      child: const SizedBox(height: 56, width: 52, child: Center(child: AlembraMark(size: 32))),
    ),
  );
}

class _Glyph extends StatelessWidget {
  const _Glyph({required this.view});

  final AppView view;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return _GlyphButton(
      glyph: (color) => ActivityBar.iconFor(view, color: color),
      tooltip: switch (ActivityBar.shortcutFor(view)) {
        final s? => state.keymap.hintBelow('${view.label} · Release ${view.release}', s),
        null => '${view.label} · Release ${view.release}',
      },
      selected: state.view == view,
      onTap: () => state.setView(view),
    );
  }
}

class _GlyphButton extends StatelessWidget {
  const _GlyphButton({required this.glyph, required this.tooltip, required this.selected, required this.onTap});

  final Widget Function(Color color) glyph;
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
          // The active view: Memory Amber bar, icon and faint fill.
          decoration: BoxDecoration(
            color: selected ? AlembraColors.memory.withValues(alpha: 0.12) : null,
            border: Border(left: BorderSide(color: selected ? AlembraColors.memory : Colors.transparent, width: 2)),
          ),
          child: Center(child: glyph(selected ? AlembraColors.memory : scheme.onSurfaceVariant)),
        ),
      ),
    );
  }
}

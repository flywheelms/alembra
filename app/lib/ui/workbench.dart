import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_state.dart';
import 'activity_bar.dart';
import 'command_palette.dart';
import 'status_bar.dart';
import 'views/account_view.dart';
import 'views/consultation_view.dart';
import 'views/dataset_view.dart';
import 'views/memory_view.dart';
import 'views/roster_view.dart';
import 'views/stewardship_view.dart';
import 'views/training_view.dart';

/// Below this width, Panel 2 becomes an overlay instead of a column (Q21).
const narrowBreakpoint = 840.0;

/// The VS Code–style workbench: Panels 1–4 (docs/UX_Layout.md).
class Workbench extends StatefulWidget {
  const Workbench({super.key});

  @override
  State<Workbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<Workbench> {
  double _sideWidth = 300;

  static (Widget, Widget) _panelsFor(AppView v) => switch (v) {
    AppView.roster => (const RosterList(), const RosterDetail()),
    AppView.consultation => (const ConversationTree(), const ConsultationDetail()),
    AppView.dataset => (const PairList(), const PairDetail()),
    AppView.training => (const CheckpointList(), const TrainingDetail()),
    AppView.memory => (const MemorySourceList(), const MemoryDetail()),
    AppView.stewardship => (const StewardQueue(), const StewardDetail()),
    AppView.account => (const AccountList(), const AccountDetail()),
  };

  Map<ShortcutActivator, VoidCallback> _shortcuts(AppState state) => {
    const SingleActivator(LogicalKeyboardKey.keyP, control: true, shift: true): () => showCommandPalette(context),
    const SingleActivator(LogicalKeyboardKey.f1): () => showCommandPalette(context),
    const SingleActivator(LogicalKeyboardKey.keyB, control: true): state.toggleSidePanel,
    const SingleActivator(LogicalKeyboardKey.keyW, alt: true): () {
      if (state.view == AppView.consultation) state.toggleWinner();
    },
    for (var i = 1; i <= 9; i++)
      SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i - 1), alt: true): () {
        if (state.view == AppView.consultation) state.selectResponse(i - 1);
      },
  };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final (side, detail) = _panelsFor(state.view);

    return CallbackShortcuts(
      bindings: _shortcuts(state),
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < narrowBreakpoint;
                    final sidePanel = SizedBox(
                      width: narrow ? 300 : _sideWidth,
                      child: Material(
                        color: theme.colorScheme.surfaceContainerLow,
                        child: KeyedSubtree(key: ValueKey('side-${state.view}'), child: side),
                      ),
                    );
                    final detailPanel = KeyedSubtree(key: ValueKey('detail-${state.view}'), child: detail);

                    if (narrow) {
                      return Row(
                        children: [
                          const ActivityBar(),
                          Expanded(
                            child: Stack(
                              children: [
                                Positioned.fill(child: detailPanel),
                                if (state.sidePanelVisible) ...[
                                  Positioned.fill(
                                    child: GestureDetector(
                                      onTap: state.toggleSidePanel,
                                      child: const ColoredBox(color: Colors.black38),
                                    ),
                                  ),
                                  Positioned(
                                    top: 0,
                                    bottom: 0,
                                    left: 0,
                                    child: Material(elevation: 8, child: sidePanel),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        const ActivityBar(),
                        if (state.sidePanelVisible) ...[
                          sidePanel,
                          _Splitter(onDrag: (dx) => setState(() => _sideWidth = (_sideWidth + dx).clamp(200, 520))),
                        ] else
                          VerticalDivider(width: 1, color: theme.dividerColor),
                        Expanded(child: detailPanel),
                      ],
                    );
                  },
                ),
              ),
              const StatusBar(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draggable divider between Panels 2 and 3.
class _Splitter extends StatelessWidget {
  const _Splitter({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
      child: SizedBox(
        width: 5,
        child: Center(child: VerticalDivider(width: 1, color: Theme.of(context).dividerColor)),
      ),
    ),
  );
}

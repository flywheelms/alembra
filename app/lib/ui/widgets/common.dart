import 'package:flutter/material.dart';

import '../keyboard_shortcuts.dart';
import '../help/core_help.dart' show glossaryDialog;
import '../../domain/models.dart';
import '../../state/app_state.dart';

/// Which workbench panel a subtree is in, by the shortcut that focuses it:
/// set by the workbench around Panels 2 and 3, so their headers can show it.
class PanelSlot extends InheritedWidget {
  const PanelSlot({super.key, required this.number, required this.focus, required super.child});

  final int number;
  final AppShortcut focus;

  static PanelSlot? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PanelSlot>();

  @override
  bool updateShouldNotify(PanelSlot old) => number != old.number || focus != old.focus;
}

/// Header row used at the top of Panels 2 and 3.
class PanelHeader extends StatelessWidget {
  const PanelHeader({
    super.key,
    required this.title,
    this.titleWidget,
    this.subtitle,
    this.actions = const [],
    this.help,
  });

  final String title;

  /// Shown in place of [title] when given, such as an editable heading.
  final Widget? titleWidget;

  /// One line of helper text beside the title; its tooltip shows it whole
  /// when the panel is too narrow for it.
  final String? subtitle;
  final List<Widget> actions;

  /// The panel's ? button, a [HelpButton]: always last in the row, so every
  /// header puts help in the same place (docs/UX_Layout.md).
  final HelpButton? help;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slot = PanelSlot.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Expanded(
            // The title takes the width it needs (at most 60% when there is
            // a subtitle) and the subtitle takes the rest, so no gap opens
            // between a short title's subtitle and the header's buttons.
            child: LayoutBuilder(
              builder: (context, constraints) {
                final heading =
                    titleWidget ??
                    Text(
                      title.toUpperCase(),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(letterSpacing: 0.8, fontWeight: FontWeight.w600),
                    );
                if (subtitle == null) return Row(children: [Flexible(child: heading)]);
                return Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
                      child: heading,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Tooltip(
                        message: subtitle!,
                        waitDuration: const Duration(milliseconds: 400),
                        child: Text(
                          subtitle!,
                          key: const Key('panel-header-subtitle'),
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          ...actions,
          ?help,
        ],
      ),
    );
    return Container(
      height: 44,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: slot == null
          ? row
          // Hovering the header's empty space shows the shortcut that focuses
          // this panel; its buttons and title keep their own hover.
          : Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: Tooltip(
                    key: ValueKey('panel-${slot.number}-header-hint'),
                    message: keyHint(context, 'Focus Panel ${slot.number}', slot.focus),
                    child: const SizedBox.expand(),
                  ),
                ),
                row,
              ],
            ),
    );
  }
}

/// A ? beside a section heading that opens [dialog].
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.tooltip, required this.dialog});

  final String tooltip;
  final Widget dialog;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
    icon: const Icon(Icons.help_outline, size: 18),
    onPressed: () => showDialog<void>(context: context, builder: (_) => dialog),
  );
}

/// A thorough explanation, topic by topic, with Close.
class HelpTopicsDialog extends StatelessWidget {
  const HelpTopicsDialog({
    super.key,
    required this.title,
    required this.topics,
    required this.closeKey,
    this.leadingActions = const [],
  });

  final String title;
  final List<(String, String)> topics;
  final Key closeKey;

  /// Actions before the Glossary and Close, such as Don't show this again.
  final List<Widget> leadingActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (heading, body) in topics) ...[
                Text(heading, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(body, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
      actions: [
        ...leadingActions,
        // Every help dialog links to the Glossary, which opens over it, so
        // Close goes back to the help.
        if (key != const Key('glossary-dialog'))
          TextButton.icon(
            key: const Key('open-glossary'),
            onPressed: () => showDialog<void>(context: context, builder: (_) => glossaryDialog()),
            icon: const Icon(Icons.menu_book_outlined, size: 16),
            label: const Text('Glossary'),
          ),
        FilledButton(key: closeKey, onPressed: () => Navigator.pop(context), child: const Text('Close')),
      ],
    );
  }
}

/// Small pill showing the planned release of a feature.
class ReleaseBadge extends StatelessWidget {
  const ReleaseBadge(this.release, {super.key});

  final String release;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Text(
        'Release $release',
        style: TextStyle(fontSize: 11, color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Marks a control whose behavior depends on an open question.
class OpenQuestionBadge extends StatelessWidget {
  const OpenQuestionBadge(this.question, {super.key, this.tooltip});

  final String question;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip ?? 'Behavior pending open question $question',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: scheme.tertiary),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          question,
          style: TextStyle(fontSize: 11, color: scheme.tertiary, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

/// A titled card section inside Panel 3.
class Section extends StatelessWidget {
  const Section({super.key, required this.title, required this.child, this.trailing, this.titleAction});

  final String title;
  final Widget child;
  final Widget? trailing;

  /// A small action immediately right of the title, such as a help button.
  final Widget? titleAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: theme.dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (titleAction == null)
                  Expanded(child: Text(title, style: theme.textTheme.titleSmall))
                else ...[
                  Flexible(child: Text(title, style: theme.textTheme.titleSmall)),
                  const SizedBox(width: 2),
                  titleAction!,
                  const Spacer(),
                ],
                ?trailing,
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

/// A label/value row.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.valueColor});

  final String label;
  final String value;

  /// The value's color when it must stand out, such as a cost over budget.
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: valueColor == null
                  ? theme.textTheme.bodyMedium
                  : theme.textTheme.bodyMedium?.copyWith(color: valueColor, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Centered placeholder for an empty panel.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: color),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scrollable padded body for Panel 3.
class DetailBody extends StatelessWidget {
  const DetailBody({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: children);
}

void showMockSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
}

/// What exporting the approved Preference Pairs did. Pairs on sample
/// responses are never training material, so they are left out.
String exportedMessage(({int exported, int sampleLeftOut}) r) {
  final pairs = r.exported == 1 ? '1 approved pair' : '${r.exported} approved pairs';
  if (r.sampleLeftOut == 0) return 'Exported $pairs as JSONL.';
  final sample = r.sampleLeftOut == 1 ? '1 pair' : '${r.sampleLeftOut} pairs';
  return 'Exported $pairs as JSONL. Left out $sample on sample answers, which are never training material.';
}

/// `1 response`, `2 responses`: a count with its noun, singular for one.
String countOf(int n, String noun, [String? plural]) => '$n ${n == 1 ? noun : plural ?? '${noun}s'}';

String formatAgo(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes}m ago';
  if (d.inDays < 1) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// A solid triangle: the monochrome "warning" status glyph (usable, with a
/// caveat; D40). Errors use a solid square, [Icons.square]. Like [Icon], it
/// takes the ambient icon color unless [color] is given.
class SolidTriangle extends StatelessWidget {
  const SolidTriangle({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  // Centered at its own size, so a parent that stretches it (an AlertDialog's
  // icon slot does) cannot blow it up to the parent's width.
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _TrianglePainter(color ?? IconTheme.of(context).color ?? Theme.of(context).colorScheme.onSurface),
      ),
    ),
  );
}

class _TrianglePainter extends CustomPainter {
  _TrianglePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Inset like a Material icon's live area, so it lines up with circles.
    final inset = size.width * 0.12;
    final w = size.width - 2 * inset;
    final h = w * 0.87;
    final top = (size.height - h) / 2;
    canvas.drawPath(
      Path()
        ..moveTo(size.width / 2, top)
        ..lineTo(inset + w, top + h)
        ..lineTo(inset, top + h)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_TrianglePainter old) => old.color != color;
}

/// Shown when the Active Roster's On Device models need more GPU memory
/// together than the GPU has (step A10).
const onDeviceTakeTurnsMessage = 'These models will take turns on the GPU, so answers will be slower.';

/// Horizontal tabs, as Alembra shows them everywhere (docs/UX_Layout.md):
/// left-aligned and side by side, like the response tabs, each reached with
/// Alt and its number (the keymap's **Show response or tab 1–9**), which its
/// tooltip names. Put it, with the tabs' views, under a [DefaultTabController]
/// and a [TabShortcuts].
class HorizontalTabBar extends StatelessWidget implements PreferredSizeWidget {
  const HorizontalTabBar({super.key, required this.tabs, this.labelColor});

  final List<Tab> tabs;
  final Color? labelColor;

  @override
  Size get preferredSize => const Size.fromHeight(kTextTabBarHeight);

  @override
  Widget build(BuildContext context) {
    final keys = AppScope.of(context).keymap.of(AppShortcut.responseAtIndex);
    return TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      labelColor: labelColor,
      tabs: [
        for (final (i, tab) in tabs.indexed)
          Tooltip(
            message: switch (keys.elementAtOrNull(i)) {
              final key? => '${tab.text} ($key)',
              null => tab.text ?? '',
            },
            child: tab,
          ),
      ],
    );
  }
}

/// Alt and a number shows that tab of the [DefaultTabController] above:
/// while the focus is within [child] (a dialog's tabs), and, for tabs in
/// Panel 3, from anywhere in the workbench, which asks [TabShortcuts.shown]
/// when the Consultation view's response tabs are not showing.
class TabShortcuts extends StatefulWidget {
  const TabShortcuts({super.key, this.autofocus = false, required this.child});

  /// Puts the focus within [child] when nothing there has it yet: for a
  /// dialog, whose focus otherwise rests above its tabs.
  final bool autofocus;

  final Widget child;

  /// The tabs most recently shown that are still on screen, or null.
  static TabController? get shown => _shown.lastOrNull;
  static final _shown = <TabController>[];

  /// Shows tab [index] of [shown]; false when there is no such tab.
  static bool show(int index) {
    final c = shown;
    if (c == null || index >= c.length) return false;
    c.animateTo(index);
    return true;
  }

  @override
  State<TabShortcuts> createState() => _TabShortcutsState();
}

class _TabShortcutsState extends State<TabShortcuts> {
  TabController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final c = DefaultTabController.of(context);
    if (c == _controller) return;
    if (_controller case final old?) TabShortcuts._shown.remove(old);
    TabShortcuts._shown.add(_controller = c);
  }

  @override
  void dispose() {
    if (_controller case final c?) TabShortcuts._shown.remove(c);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = DefaultTabController.of(context);
    final keys = AppScope.of(context).keymap.of(AppShortcut.responseAtIndex);
    return CallbackShortcuts(
      bindings: {
        for (final (i, key) in keys.indexed)
          if (key != null && !key.isChord && i < c.length) key.strokes.first.activator: () => c.animateTo(i),
      },
      child: widget.autofocus ? Focus(autofocus: true, child: widget.child) : widget.child,
    );
  }
}

/// A price per token as dollars per million tokens, such as `$0.05`.
String perMillionTokens(double perToken) {
  final d = perToken * 1000000;
  return '\$${d >= 1 && d == d.roundToDouble() ? d.round() : d.toStringAsFixed(2)}';
}

/// What [m] costs per token, or null when it has no known price.
String? modelRate(RosterModel m) => switch ((m.promptPrice, m.completionPrice)) {
  (0, 0) => 'Free',
  (final i?, final o?) => '${perMillionTokens(i)} in, ${perMillionTokens(o)} out per 1M tokens',
  _ => m.costPer1kTokens > 0 ? '\$${m.costPer1kTokens.toStringAsFixed(3)} / 1k tokens' : null,
};

/// A session's cost: one open-weight answer can cost a hundredth of a cent,
/// so an amount under a cent shows more digits.
String formatSessionCost(double cost) => '\$${cost.toStringAsFixed(cost > 0 && cost < 0.01 ? 5 : 3)}';

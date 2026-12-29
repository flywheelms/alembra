import 'dart:math';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../widgets/common.dart';
import 'roster_view.dart' show TrainingIndicator;

// Training Pipelines (D84): one pipeline per trained model, the specification
// of its continuous or periodic training. Panel 2 lists the trained models by
// location, as Models Panel 1 does, without Frontier Models, which are never
// trained; Panel 3 edits the selected model's pipeline.

// ── Panel 2: the models being trained ──────────────────────────────────────

class PipelineList extends StatelessWidget {
  const PipelineList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final selected = state.selectedPipeline;
    final muted = Theme.of(context).textTheme.bodySmall;
    return Column(
      children: [
        const PanelHeader(title: 'Training Pipelines'),
        Expanded(
          child: ListView(
            children: [
              for (final type in AppState.pipelineLocations) ...[
                _LocationHeader(type),
                for (final m in state.trainingModels.where((m) => m.llmType == type))
                  ListTile(
                    key: ValueKey('pipeline-${m.id}'),
                    dense: true,
                    contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 12),
                    selected: m.id == selected?.id,
                    title: Row(
                      children: [
                        Flexible(child: Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        const SizedBox(width: 8),
                        TrainingIndicator(model: m),
                      ],
                    ),
                    onTap: () => state.selectPipeline(m.id),
                  ),
                if (!state.trainingModels.any((m) => m.llmType == type))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 36, end: 12, bottom: 6),
                    child: Text('No model trained here', style: muted),
                  ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: Text(
                  'A model gets a Training Pipeline when its training is set to Continuous or Periodic '
                  'in the Models view.',
                  style: muted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A location heading, as in Models Panel 1: its glyph, name and color rule.
class _LocationHeader extends StatelessWidget {
  const _LocationHeader(this.type);

  final LlmType type;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      key: ValueKey('pipeline-location-${type.name}'),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(type.icon, size: 16, color: type.outlineColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                DecoratedBox(
                  decoration: BoxDecoration(color: type.outlineColor, borderRadius: BorderRadius.circular(1.5)),
                  child: const SizedBox(height: 3, width: double.infinity),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// ── Panel 3: the selected model's Training Pipeline ───────────────────────

class PipelineDetail extends StatelessWidget {
  const PipelineDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = state.selectedPipeline;
    if (m == null) {
      return const EmptyState(
        icon: Icons.model_training,
        message:
            'No model is being trained. Set a Knowledge Cloud model\'s training to Continuous or Periodic '
            'in the Models view to give it a Training Pipeline.',
      );
    }
    final runningHere = state.training && state.trainingModelId == m.id;
    return Column(
      children: [
        PanelHeader(
          title: m.name,
          subtitle: 'Training Pipeline',
          actions: [
            const ReleaseBadge('27.2'),
            const SizedBox(width: 8),
            if (runningHere)
              OutlinedButton.icon(
                key: const Key('pipeline-cancel'),
                onPressed: state.cancelTraining,
                icon: const Icon(Icons.stop, size: 16),
                label: const Text('Cancel'),
              )
            else
              FilledButton.icon(
                key: const Key('pipeline-train-now'),
                onPressed: state.training ? null : () => state.trainNow(m),
                icon: const Icon(Icons.play_arrow, size: 16),
                label: const Text('Train now'),
              ),
          ],
        ),
        Expanded(
          child: DetailBody(
            key: ValueKey('pipeline-detail-${m.id}'),
            children: [
              Section(
                title: 'Target model',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [InfoRow('Model', m.name), InfoRow('Location', m.llmType.label)],
                ),
              ),
              Section(
                title: 'Type of training',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SegmentedButton<TrainingMode>(
                      key: const Key('pipeline-type'),
                      segments: const [
                        ButtonSegment(
                          value: TrainingMode.continuous,
                          label: Text('Continuous'),
                          icon: Icon(Icons.all_inclusive),
                        ),
                        ButtonSegment(
                          value: TrainingMode.periodic,
                          label: Text('Periodic'),
                          icon: Icon(Icons.event_repeat),
                        ),
                      ],
                      selected: {m.trainingMode},
                      onSelectionChanged: (s) => state.setTrainingMode(m, s.first),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      m.trainingMode == TrainingMode.continuous
                          ? 'Trained continually, as new approved data arrives.'
                          : 'Trained on a schedule, on the data approved since its last run.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              if (m.trainingMode == TrainingMode.periodic)
                Section(
                  title: 'Schedule',
                  child: RecurrenceEditor(
                    key: ValueKey('pipeline-schedule-${m.id}'),
                    rule: m.trainingSchedule,
                    onChanged: (r) => state.setTrainingSchedule(m, r),
                  ),
                ),
              Section(
                title: 'Data',
                child: _DataTags(model: m),
              ),
              Section(
                title: 'Last training run',
                child: _LastRun(model: m),
              ),
              if (runningHere || (state.losses.isNotEmpty && !state.training)) const _RunProgress(),
              const _Checkpoints(),
            ],
          ),
        ),
      ],
    );
  }
}

/// The tags that select a pipeline's data: All, or one or more tags chosen
/// from those the data carries.
class _DataTags extends StatelessWidget {
  const _DataTags({required this.model});

  final RosterModel model;

  static const _all = '\u0000all';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = model;
    final chosen = m.trainingTags;
    final available = [
      for (final t in state.allConsultationTags)
        if (!chosen.contains(t)) t,
    ];
    final turns = state.pipelineTurns(m).length;
    final muted = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text('Tags:'),
            const SizedBox(width: 8),
            DropdownButton<String>(
              key: const Key('pipeline-tags'),
              value: chosen.isEmpty ? _all : null,
              hint: const Text('Add a tag'),
              items: [
                const DropdownMenuItem(value: _all, child: Text('All')),
                for (final t in available) DropdownMenuItem(value: t, key: ValueKey('pipeline-tag-$t'), child: Text(t)),
              ],
              onChanged: (v) {
                if (v == null) return;
                state.setTrainingTags(m, v == _all ? [] : [...chosen, v]);
              },
            ),
          ],
        ),
        if (chosen.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final t in chosen)
                  InputChip(
                    key: ValueKey('pipeline-chosen-tag-$t'),
                    label: Text(t),
                    onDeleted: () => state.setTrainingTags(m, [...chosen.where((x) => x != t)]),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Text(
          '${chosen.isEmpty ? 'All data' : 'Consultations tagged ${chosen.length == 1 ? chosen.single : 'with any of these'}'}: '
          '${countOf(turns, 'turn')} with approved Preference Pairs.'
          '${available.isEmpty && chosen.isEmpty ? ' No consultation has a tag yet; add tags in the Dataset view.' : ''}',
          key: const Key('pipeline-data-count'),
          style: muted,
        ),
      ],
    );
  }
}

class _LastRun extends StatelessWidget {
  const _LastRun({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final run = model.lastTrainingRun;
    final next = model.trainingMode == TrainingMode.periodic ? model.trainingSchedule.nextAfter(DateTime.now()) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('Date', run == null ? 'Never trained' : formatDateTime(run.at)),
        if (run != null) ...[
          InfoRow('Oldest turn data', run.oldestTurnAt == null ? 'No turn data' : formatDateTime(run.oldestTurnAt!)),
          InfoRow('Newest turn data', run.newestTurnAt == null ? 'No turn data' : formatDateTime(run.newestTurnAt!)),
        ],
        if (model.trainingMode == TrainingMode.periodic)
          InfoRow('Next run', next == null ? 'The schedule has ended' : formatDateTime(next)),
      ],
    );
  }
}

/// The current or last run's phases and loss curve.
class _RunProgress extends StatelessWidget {
  const _RunProgress();

  static const _phases = [
    'Unload inference weights from Ollama',
    'QLoRA SFT on (prompt, refinement)',
    'DPO on (prompt, chosen, rejected)',
    'Pre-promotion Eval Gate',
    'Export merged GGUF and reload into Ollama',
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final phase = state.training
        ? min((state.trainingProgress * _phases.length).floor(), _phases.length - 1)
        : _phases.length;
    return Section(
      title: state.training ? 'Training in progress — ${(state.trainingProgress * 100).round()}%' : 'Run complete',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _phases.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  Icon(
                    i < phase
                        ? Icons.check_circle
                        : i == phase
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    size: 16,
                    color: i <= phase ? theme.colorScheme.primary : null,
                  ),
                  const SizedBox(width: 8),
                  Text(_phases[i]),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text('Loss', style: theme.textTheme.labelMedium),
          const SizedBox(height: 4),
          SizedBox(
            height: 160,
            width: double.infinity,
            child: CustomPaint(
              painter: _LossChartPainter(
                losses: state.losses,
                steps: AppState.trainingSteps,
                line: theme.colorScheme.primary,
                grid: theme.dividerColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Checkpoints and the Eval Gate of the selected one, with rollback.
class _Checkpoints extends StatelessWidget {
  const _Checkpoints();

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final selected = state.selectedCheckpoint;
    final active = state.activeCheckpoint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Section(
          title: 'Checkpoints',
          child: Column(
            children: [
              for (final c in state.checkpoints)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  selected: c.version == state.selectedCheckpointVersion,
                  leading: Icon(c.passedGate ? Icons.verified_outlined : Icons.gpp_bad_outlined, size: 18),
                  title: Text(c.active ? '${c.version} · active' : c.version),
                  subtitle: Text(
                    '${c.baseModel} · score ${c.evalScore.toStringAsFixed(2)} · ${formatAgo(c.createdAt)}',
                  ),
                  onTap: () => state.selectCheckpoint(c.version),
                ),
            ],
          ),
        ),
        if (selected != null)
          Section(
            title: 'Eval Gate · ${selected.version}',
            trailing: const OpenQuestionBadge('Q8', tooltip: 'Eval Gate contents are open: Q8'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow('Base model', selected.baseModel),
                InfoRow('Trained on', '${selected.pairCount} pairs'),
                InfoRow('Held-out win rate', selected.evalScore.toStringAsFixed(2)),
                if (active != null && active != selected)
                  InfoRow('Active model (${active.version})', active.evalScore.toStringAsFixed(2)),
                InfoRow('Gate result', selected.passedGate ? 'Passed' : 'Failed — not promoted'),
                const SizedBox(height: 8),
                if (!selected.active)
                  OutlinedButton.icon(
                    onPressed: selected.passedGate ? () => state.rollbackTo(selected) : null,
                    icon: const Icon(Icons.restore, size: 16),
                    label: Text('Make ${selected.version} active (rollback)'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

// ── The schedule, as Google Calendar's recurring event sets it ─────────────

/// Edits a [RecurrenceRule] the way Google Calendar edits a recurring event:
/// a start date and time, a drop-down of presets (Daily, Weekly on Monday,
/// Monthly on the fourth Monday, Annually on December 28, Every weekday
/// (Monday to Friday)) and Custom…, which opens the Custom recurrence dialog.
class RecurrenceEditor extends StatelessWidget {
  const RecurrenceEditor({super.key, required this.rule, required this.onChanged});

  final RecurrenceRule rule;
  final ValueChanged<RecurrenceRule> onChanged;

  static const _custom = -1;

  @override
  Widget build(BuildContext context) {
    final presets = RecurrenceRule.presets(rule.start);
    final matched = presets.indexWhere(rule.sameRepeat);
    // A custom rule is listed too, as Google Calendar lists it.
    final current = matched >= 0 ? matched : presets.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Starts'),
            OutlinedButton.icon(
              key: const Key('schedule-start-date'),
              icon: const Icon(Icons.calendar_today_outlined, size: 16),
              label: Text(formatDate(rule.start)),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: rule.start,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (d == null) return;
                onChanged(_reanchor(rule, DateTime(d.year, d.month, d.day, rule.start.hour, rule.start.minute)));
              },
            ),
            OutlinedButton.icon(
              key: const Key('schedule-start-time'),
              icon: const Icon(Icons.schedule, size: 16),
              label: Text(formatTime(rule.start)),
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(rule.start));
                if (t == null) return;
                final s = rule.start;
                onChanged(rule.copyWith(start: DateTime(s.year, s.month, s.day, t.hour, t.minute)));
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButton<int>(
          key: const Key('schedule-repeat'),
          value: current,
          items: [
            for (final (i, p) in presets.indexed)
              DropdownMenuItem(value: i, key: ValueKey('schedule-preset-$i'), child: Text(p.repeatLabel)),
            if (matched < 0) DropdownMenuItem(value: presets.length, child: Text(rule.repeatLabel)),
            const DropdownMenuItem(value: _custom, key: ValueKey('schedule-custom'), child: Text('Custom…')),
          ],
          onChanged: (i) async {
            if (i == null || i == current) return;
            if (i == _custom) {
              final r = await showDialog<RecurrenceRule>(
                context: context,
                builder: (_) => CustomRecurrenceDialog(rule: rule),
              );
              if (r != null) onChanged(r);
              return;
            }
            if (i < presets.length) onChanged(presets[i]);
          },
        ),
        const SizedBox(height: 4),
        Text(rule.label, key: const Key('schedule-label'), style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  /// [r] moved to start at [start]. A weekly rule on just the old start's
  /// weekday follows the new start's weekday, as in Google Calendar.
  static RecurrenceRule _reanchor(RecurrenceRule r, DateTime start) {
    final followDay = r.unit == RepeatUnit.week && r.weekdays.length == 1 && r.weekdays.single == r.start.weekday;
    return r.copyWith(start: start, weekdays: followDay ? {start.weekday} : null);
  }
}

/// Google Calendar's Custom recurrence dialog: Repeat every N day / week /
/// month / year; Repeat on (weekday circles, weekly); the monthly day; Ends
/// Never, On a date, or After N occurrences.
class CustomRecurrenceDialog extends StatefulWidget {
  const CustomRecurrenceDialog({super.key, required this.rule});

  final RecurrenceRule rule;

  @override
  State<CustomRecurrenceDialog> createState() => _CustomRecurrenceDialogState();
}

class _CustomRecurrenceDialogState extends State<CustomRecurrenceDialog> {
  late RecurrenceRule r = widget.rule;
  late final _interval = TextEditingController(text: '${widget.rule.interval}');
  late final _count = TextEditingController(text: '${widget.rule.count}');

  @override
  void dispose() {
    _interval.dispose();
    _count.dispose();
    super.dispose();
  }

  // Sunday first, as Google Calendar shows them.
  static const _days = [
    (DateTime.sunday, 'S'),
    (DateTime.monday, 'M'),
    (DateTime.tuesday, 'T'),
    (DateTime.wednesday, 'W'),
    (DateTime.thursday, 'T'),
    (DateTime.friday, 'F'),
    (DateTime.saturday, 'S'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final until = r.until ?? DateTime(r.start.year, r.start.month + 3, r.start.day);
    return AlertDialog(
      key: const Key('custom-recurrence'),
      title: const Text('Custom recurrence'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text('Repeat every'),
                const SizedBox(width: 12),
                SizedBox(
                  width: 56,
                  child: TextField(
                    key: const Key('custom-interval'),
                    controller: _interval,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                    onChanged: (v) => setState(() => r = r.copyWith(interval: (int.tryParse(v) ?? 1).clamp(1, 999))),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<RepeatUnit>(
                  key: const Key('custom-unit'),
                  value: r.unit,
                  items: [
                    for (final u in RepeatUnit.values)
                      DropdownMenuItem(
                        value: u,
                        key: ValueKey('custom-unit-${u.name}'),
                        child: Text(u.label(r.interval)),
                      ),
                  ],
                  onChanged: (u) => setState(() => r = r.copyWith(unit: u)),
                ),
              ],
            ),
            if (r.unit == RepeatUnit.week) ...[
              const SizedBox(height: 16),
              const Text('Repeat on'),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final (day, letter) in _days)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _DayCircle(
                        key: ValueKey('custom-day-$day'),
                        letter: letter,
                        tooltip: weekdayNames[day - 1],
                        on: r.weekdays.contains(day),
                        onTap: () => setState(() {
                          final days = {...r.weekdays};
                          // At least one day stays on, as in Google Calendar.
                          if (days.contains(day) && days.length > 1) {
                            days.remove(day);
                          } else {
                            days.add(day);
                          }
                          r = r.copyWith(weekdays: days);
                        }),
                      ),
                    ),
                ],
              ),
            ],
            if (r.unit == RepeatUnit.month) ...[
              const SizedBox(height: 16),
              DropdownButton<MonthlyBy>(
                key: const Key('custom-monthly'),
                value: r.monthlyBy,
                items: [
                  for (final by in MonthlyBy.values)
                    DropdownMenuItem(
                      value: by,
                      child: Text('Monthly on ${RecurrenceRule.monthlyDayLabel(r.start, by)}'),
                    ),
                ],
                onChanged: (by) => setState(() => r = r.copyWith(monthlyBy: by)),
              ),
            ],
            const SizedBox(height: 16),
            const Text('Ends'),
            RadioGroup<RepeatEnd>(
              groupValue: r.end,
              onChanged: (e) => setState(() => r = r.copyWith(end: e, until: e == RepeatEnd.onDate ? until : null)),
              child: Column(
                children: [
                  const RadioListTile(
                    key: Key('custom-end-never'),
                    value: RepeatEnd.never,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('Never'),
                  ),
                  RadioListTile(
                    key: const Key('custom-end-on'),
                    value: RepeatEnd.onDate,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Row(
                      children: [
                        const SizedBox(width: 72, child: Text('On')),
                        OutlinedButton(
                          key: const Key('custom-until'),
                          onPressed: r.end != RepeatEnd.onDate
                              ? null
                              : () async {
                                  final d = await showDatePicker(
                                    context: context,
                                    initialDate: until,
                                    firstDate: r.start,
                                    lastDate: DateTime(2100),
                                  );
                                  if (d != null) setState(() => r = r.copyWith(until: d));
                                },
                          child: Text(formatDate(until)),
                        ),
                      ],
                    ),
                  ),
                  RadioListTile(
                    key: const Key('custom-end-after'),
                    value: RepeatEnd.afterCount,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Row(
                      children: [
                        const SizedBox(width: 72, child: Text('After')),
                        SizedBox(
                          width: 56,
                          child: TextField(
                            key: const Key('custom-count'),
                            controller: _count,
                            enabled: r.end == RepeatEnd.afterCount,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                            onChanged: (v) =>
                                setState(() => r = r.copyWith(count: (int.tryParse(v) ?? 1).clamp(1, 999))),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text('occurrences'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(r.label, key: const Key('custom-summary'), style: theme.textTheme.bodySmall),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const Key('custom-done'),
          onPressed: () => Navigator.pop(context, r),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// A weekday letter in a circle, filled when the schedule runs that day.
class _DayCircle extends StatelessWidget {
  const _DayCircle({super.key, required this.letter, required this.tooltip, required this.on, required this.onTap});

  final String letter;
  final String tooltip;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        selected: on,
        label: tooltip,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: on ? scheme.primary : scheme.surfaceContainerHighest,
            ),
            child: Text(
              letter,
              style: TextStyle(color: on ? scheme.onPrimary : scheme.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

class _LossChartPainter extends CustomPainter {
  _LossChartPainter({required this.losses, required this.steps, required this.line, required this.grid});

  final List<double> losses;
  final int steps;
  final Color line;
  final Color grid;
  static const maxLoss = 2.6;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    if (losses.length < 2) return;
    final path = Path();
    for (var i = 0; i < losses.length; i++) {
      final x = size.width * i / (steps - 1);
      final y = size.height * (1 - losses[i] / maxLoss);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_LossChartPainter old) => old.losses.length != losses.length || old.line != line;
}

import 'dart:math';

import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import '../widgets/common.dart';

// ── Panel 2: checkpoints ───────────────────────────────────────────────────

class CheckpointList extends StatelessWidget {
  const CheckpointList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        const PanelHeader(title: 'Checkpoints'),
        Expanded(
          child: ListView(
            children: [
              for (final c in state.checkpoints)
                ListTile(
                  dense: true,
                  selected: c.version == state.selectedCheckpointVersion,
                  leading: Icon(
                    c.passedGate ? Icons.verified_outlined : Icons.gpp_bad_outlined,
                    size: 18,
                    color: c.passedGate ? Colors.green.shade400 : Colors.redAccent,
                  ),
                  title: Row(
                    children: [
                      Text(c.version),
                      if (c.active) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text('active', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ],
                  ),
                  subtitle: Text(
                    '${c.baseModel} · score ${c.evalScore.toStringAsFixed(2)} · ${formatAgo(c.createdAt)}',
                  ),
                  onTap: () => state.selectCheckpoint(c.version),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Panel 3: training controls, live progress, Eval Gate ───────────────────

class TrainingDetail extends StatelessWidget {
  const TrainingDetail({super.key});

  static const _phases = [
    'Unload inference weights from Ollama',
    'QLoRA SFT on (prompt, winner)',
    'DPO on (prompt, winner, loser)',
    'Pre-promotion Eval Gate',
    'Export merged GGUF and reload into Ollama',
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final phase = state.training ? min((state.trainingProgress * _phases.length).floor(), _phases.length - 1) : -1;
    final selected = state.selectedCheckpoint;
    final active = state.activeCheckpoint;

    return Column(
      children: [
        PanelHeader(
          title: 'Overnight Distillation',
          actions: [
            const ReleaseBadge('27.2'),
            const SizedBox(width: 8),
            if (state.training)
              OutlinedButton.icon(
                onPressed: state.cancelTraining,
                icon: const Icon(Icons.stop, size: 16),
                label: const Text('Cancel'),
              )
            else
              FilledButton.icon(
                onPressed: state.trainNow,
                icon: const Icon(Icons.play_arrow, size: 16),
                label: const Text('Train now'),
              ),
          ],
        ),
        Expanded(
          child: DetailBody(
            children: [
              Section(
                title: state.training
                    ? 'Training in progress — ${(state.trainingProgress * 100).round()}%'
                    : 'Idle — ${state.approvedPairCount} approved pairs ready',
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
                    if (state.losses.isEmpty)
                      Text('Press "Train now" to see a simulated run.', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Section(
                title: 'Schedule',
                child: Column(
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Train overnight when idle'),
                      subtitle: const Text('Thermal- and power-aware; pauses if the GPU is needed for inference'),
                      value: state.scheduleOvernight,
                      onChanged: state.setScheduleOvernight,
                    ),
                    Row(
                      children: [
                        const Expanded(child: Text('Also train automatically every')),
                        DropdownButton<int>(
                          value: state.trainEveryNPairs,
                          items: [
                            for (final n in [100, 250, 500, 1000])
                              DropdownMenuItem(value: n, child: Text('$n approved pairs')),
                          ],
                          onChanged: (v) => state.setTrainEveryNPairs(v ?? state.trainEveryNPairs),
                        ),
                      ],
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
          ),
        ),
      ],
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

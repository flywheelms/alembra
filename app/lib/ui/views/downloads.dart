import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import 'local_device_doctor.dart' show CheckShape;

/// A download in progress: its name, a progress bar, percent, size, speed,
/// time left and **Cancel** (step A5). Used in Panel 2, the On Device
/// management page and the status bar's details.
class DownloadTile extends StatelessWidget {
  const DownloadTile({super.key, required this.job, this.padding = EdgeInsets.zero});

  final PullJob job;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      key: ValueKey('download-${job.label}'),
      padding: padding,
      child: Row(
        children: [
          const Icon(Icons.downloading, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Downloading ${job.label}', overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: job.phase == PullPhase.starting ? null : job.fraction),
                const SizedBox(height: 2),
                Text(
                  formatPullDetails(job),
                  key: ValueKey('download-details-${job.label}'),
                  style: theme.textTheme.bodySmall,
                  maxLines: 2,
                ),
              ],
            ),
          ),
          IconButton(
            key: ValueKey('cancel-download-${job.label}'),
            tooltip: 'Cancel download',
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => confirmCancelDownload(context, job),
          ),
        ],
      ),
    );
  }
}

/// A download that did not finish: its name, why, **Try again** and
/// **Dismiss**. Shown wherever downloads in progress are.
class FailedDownloadTile extends StatelessWidget {
  const FailedDownloadTile({super.key, required this.failure, this.padding = EdgeInsets.zero});

  final FailedPull failure;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final label = failure.label;
    return Padding(
      key: ValueKey('failed-download-$label'),
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Status by shape (D40): a solid square is an error.
          const Padding(padding: EdgeInsets.only(top: 3), child: CheckShape(CheckStatus.fail, size: 14)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Could not download $label', overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                SelectableText(
                  failure.message,
                  key: ValueKey('failed-download-message-$label'),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: ValueKey('retry-download-$label'),
                      onPressed: () => state.retryPull(label),
                      child: const Text('Try again'),
                    ),
                    TextButton(
                      key: ValueKey('dismiss-download-$label'),
                      onPressed: () => state.dismissFailedPull(label),
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks before cancelling [job], saying that Ollama keeps what it has
/// downloaded and resumes from there the next time, also after a restart
/// (confirmed in step B1 with Ollama 0.32.1).
Future<void> confirmCancelDownload(BuildContext context, PullJob job) async {
  final state = AppScope.of(context);
  final kept = job.totalBytes > 0 && job.completedBytes > 0
      ? ' (${formatGb(job.completedBytes)} of ${formatGb(job.totalBytes)})'
      : '';
  final cancel = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('confirm-cancel-download'),
      title: Text('Cancel downloading ${job.label}?'),
      content: Text(
        'Ollama keeps what it has downloaded so far$kept and resumes from there the next time you download '
        'this model, even after Ollama or this computer restarts.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep downloading')),
        FilledButton(
          key: const Key('cancel-download'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Cancel download'),
        ),
      ],
    ),
  );
  if (cancel == true) await state.cancelPull(job.label);
}

/// Shown in a just-downloaded model's details: the smoke test's result, then
/// **Add to the Model Roster** and **Add to the Active Roster** (step A5).
class InstallOffer extends StatelessWidget {
  const InstallOffer({super.key, required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final test = state.smokeTests[model.id];
    final passed = test?.passed ?? false;

    Future<void> accept({required bool active}) async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      final added = await state.acceptInstallOffer(model.id, active: active);
      if (!added) {
        messenger?.showSnackBar(SnackBar(content: Text('${model.name} could not be reached, so it was not added.')));
      }
    }

    return Container(
      key: const Key('install-offer'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Downloaded and added to the Model Library', style: theme.textTheme.titleSmall)),
              IconButton(
                key: const Key('dismiss-install-offer'),
                tooltip: 'Dismiss',
                icon: const Icon(Icons.close, size: 16),
                onPressed: () => state.dismissInstallOffer(model.id),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            key: const Key('smoke-test'),
            children: [
              if (test == null)
                const SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 2))
              else
                CheckShape(passed ? CheckStatus.pass : CheckStatus.fail, size: 12),
              const SizedBox(width: 8),
              Expanded(child: Text(_smokeTestText(test))),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (test != null && !passed)
                OutlinedButton.icon(
                  key: const Key('smoke-test-again'),
                  onPressed: () => unawaited(state.runSmokeTest(model)),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Test again'),
                ),
              Tooltip(
                message: 'Show it as a chip above the composer, ready to select',
                child: OutlinedButton(
                  key: const Key('offer-model-roster'),
                  onPressed: passed ? () => accept(active: false) : null,
                  child: const Text('Add to the Model Roster'),
                ),
              ),
              Tooltip(
                message: 'Show it above the composer, selected: it answers your next prompt',
                child: FilledButton(
                  key: const Key('offer-active-roster'),
                  onPressed: passed ? () => accept(active: true) : null,
                  child: const Text('Add to the Active Roster'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _smokeTestText(ValidationResult? test) {
  if (test == null) return 'Running a short test prompt…';
  if (!test.passed) return 'The test prompt failed: ${test.error ?? 'the answer did not stream or stop cleanly'}.';
  return [
    'The test prompt answered',
    if (test.tokensPerSecond case final t?) '${t.toStringAsFixed(1)} tokens/s',
    if (test.timeToFirstToken case final t?) 'first token in ${t.inMilliseconds} ms',
  ].join(' · ');
}

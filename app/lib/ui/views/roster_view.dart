import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../brand.dart';
import '../connection_health.dart';
import '../widgets/common.dart';
import '../widgets/training_data_toggle.dart';
import 'add_on_device_model.dart' show FitBadge;
import 'category_manager.dart';
import 'downloads.dart';
import 'local_device_doctor.dart';
import '../help/core_help.dart';
import '../help/more_help.dart';

// ── Panel 2: list of LLMs ──────────────────────────────────────────────────

class RosterList extends StatelessWidget {
  const RosterList({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      children: [
        // No add button here: each category is managed from its own header,
        // because each needs different information (docs/UX_Layout.md). The
        // Distillation Configuration is reached from Panel 1 (D121).
        PanelHeader(title: 'Model Library', subtitle: 'Every model you can consult', help: modelLibraryHelp()),
        Expanded(
          child: ListView(
            children: [
              // Every category is always shown, so an empty one can still be managed.
              for (final (i, type) in LlmType.values.indexed) ...[
                // The first header also heads the Roster column of checkboxes.
                _TypeHeader(type, rosterColumnLabel: i == 0),
                // What keeps this device's On Device models offline (A3).
                if (type == LlmType.onDevice && state.deviceBlocker != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(start: 36, end: 12, bottom: 4),
                    child: DeviceBlockerLine(key: const Key('library-device-blocker'), check: state.deviceBlocker!),
                  ),
                for (final m in state.roster.where((m) => m.llmType == type)) _RosterTile(model: m),
                if (type == LlmType.onDevice)
                  for (final job in state.pulls.values)
                    DownloadTile(
                      job: job,
                      padding: const EdgeInsetsDirectional.only(start: 36, end: 4, top: 4, bottom: 4),
                    ),
                if (type == LlmType.onDevice)
                  for (final failure in state.failedPulls.values)
                    FailedDownloadTile(
                      failure: failure,
                      padding: const EdgeInsetsDirectional.only(start: 36, end: 4, top: 4, bottom: 4),
                    ),
                if (!state.roster.any((m) => m.llmType == type) &&
                    !(type == LlmType.onDevice && (state.pulls.isNotEmpty || state.failedPulls.isNotEmpty))) ...[
                  _EmptyCategoryTile(type),
                  if (type == LlmType.onDevice) const _EmptyDoctorTile(),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// What an empty category invites the user to do; it opens the category's management page.
String emptyCategoryAction(LlmType type) => switch (type) {
  LlmType.frontierSaas => 'Add an OpenRouter Model',
  LlmType.personalKnowledgeCloud => 'Connect a Personal Knowledge Cloud',
  LlmType.onDevice => 'Pull an On Device Knowledge Cloud model',
  LlmType.sharedKnowledgeCloud => 'Join a Shared Knowledge Cloud',
};

/// What an empty category is for, under its invitation, when that is not
/// plain from the name.
String? emptyCategoryHelp(LlmType type) => switch (type) {
  LlmType.frontierSaas =>
    'No OpenRouter Models in your Library yet. They include frontier models such as Claude, Gemini, GPT and '
        'Muse, and hundreds of open-weight models that are powerful, cost-effective alternatives. A frontier model '
        'is reached with your own key for its provider when you have one, so your credits pay for it; the rest go '
        'through OpenRouter with one key.',
  _ => null,
};

class _EmptyCategoryTile extends StatelessWidget {
  const _EmptyCategoryTile(this.type);

  final LlmType type;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('empty-category-${type.name}'),
    dense: true,
    contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 12),
    title: Text(
      emptyCategoryAction(type),
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
    ),
    subtitle: switch (emptyCategoryHelp(type)) {
      final help? => Text(help, key: ValueKey('empty-category-help-${type.name}')),
      null => null,
    },
    onTap: () => AppScope.of(context).manageCategory(type),
  );
}

/// The empty On Device section also offers the Local Device Doctor, which
/// checks that this machine can run models before the first pull.
class _EmptyDoctorTile extends StatelessWidget {
  const _EmptyDoctorTile();

  @override
  Widget build(BuildContext context) => ListTile(
    key: const Key('empty-doctor'),
    dense: true,
    contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 12),
    title: Text(
      'Run the Local Device Doctor',
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
    ),
    onTap: AppScope.of(context).openDoctor,
  );
}

TextStyle? _headerLabelStyle(BuildContext context) =>
    Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700, color: AlembraColors.offWhite);

/// The narrowest Panel 2 that shows every category name in full beside its
/// Manage button and the Roster column, measured in the app's own font.
double libraryPanelWidth(BuildContext context) {
  final style = _headerLabelStyle(context);
  final scaler = MediaQuery.textScalerOf(context);
  final label = LlmType.values
      .map((t) {
        final painter = TextPainter(
          text: TextSpan(text: t.label, style: style),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final width = painter.width;
        painter.dispose();
        return width;
      })
      .reduce((a, b) => a > b ? a : b);
  // Header padding (12 + 12), icon and gap (16 + 8), Manage button, gap (8),
  // Roster column, and a little slack.
  return (label + 12 + 12 + 16 + 8 + _manageButtonWidth + 8 + _rosterColumnWidth + 4).ceilToDouble();
}

/// Width of a category header's Manage button.
const _manageButtonWidth = 40.0;

/// Width of the Roster column: the checkboxes, and its label above them.
const _rosterColumnWidth = 64.0;

/// A Model Library section header: the `LLM_type`'s icon and a bold label
/// over a rule, both in the type's outline color, so each section stands out.
/// The icon stays: with the color, it is how a category is recognized, here and
/// on the Model Roster chips. The Manage button sits at the end of the label.
/// The rule stops short of the Roster column; the first header labels it.
class _TypeHeader extends StatelessWidget {
  const _TypeHeader(this.type, {this.rosterColumnLabel = false});

  final LlmType type;
  final bool rosterColumnLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        type.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _headerLabelStyle(context),
                      ),
                    ),
                    _ManageButton(type),
                  ],
                ),
                const SizedBox(height: 4),
                DecoratedBox(
                  key: ValueKey('roster-header-rule-${type.name}'),
                  decoration: BoxDecoration(color: type.outlineColor, borderRadius: BorderRadius.circular(1.5)),
                  child: const SizedBox(height: 3, width: double.infinity),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: _rosterColumnWidth,
            child: rosterColumnLabel
                ? Tooltip(
                    message: 'Checked models appear in the Model Roster above the message box',
                    // One line always: shrinks rather than wraps if a font runs wide.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Roster',
                        key: const Key('roster-column-label'),
                        maxLines: 1,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontStyle: FontStyle.italic,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : null,
          ),
        ],
      ),
    ),
  );
}

/// Opens the category's management page in Panel 3: add, change and remove its models.
class _ManageButton extends StatelessWidget {
  const _ManageButton(this.type);

  final LlmType type;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final managing = state.managedCategory == type;
    return SizedBox(
      width: _manageButtonWidth,
      child: IconButton(
        key: ValueKey('manage-${type.name}'),
        tooltip: 'Manage ${type.label} models',
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        iconSize: 18,
        isSelected: managing,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        selectedIcon: Icon(Icons.tune, color: Theme.of(context).colorScheme.primary),
        icon: const Icon(Icons.tune),
        onPressed: () => state.manageCategory(type),
      ),
    );
  }
}

class _RosterTile extends StatelessWidget {
  const _RosterTile({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ListTile(
      dense: true,
      selected: state.managedCategory == null && model.id == state.selectedModelId,
      // The health dot lines up under the section header's label (12 + 16 icon
      // + 8), level with the model name.
      contentPadding: const EdgeInsetsDirectional.only(start: 36, end: 12),
      minLeadingWidth: 0,
      horizontalTitleGap: 10,
      titleAlignment: ListTileTitleAlignment.titleHeight,
      leading: _HealthDot(model.health),
      title: Row(
        children: [
          Flexible(child: Text(model.name, overflow: TextOverflow.ellipsis)),
          if (model.isTraining) ...[const SizedBox(width: 6), TrainingIndicator(model: model)],
        ],
      ),
      // An unreachable or offline model says so, and when it was checked. A
      // model on another device names that device (D42).
      subtitle: switch (model.health) {
        _ when state.isOnOtherDevice(model) => Tooltip(
          message: notOnThisDeviceMessage(model),
          child: Text(
            'Not on this device · ${model.deviceName ?? 'another device'}',
            key: ValueKey('not-here-${model.id}'),
            style: const TextStyle(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        _ when state.isMissingFromOllama(model) => Tooltip(
          message: notInOllamaMessage(model),
          child: Text(
            'Not in Ollama on this device',
            key: ValueKey('not-in-ollama-${model.id}'),
            style: const TextStyle(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        HealthStatus.unreachable || HealthStatus.offline => Tooltip(
          message: model.health == HealthStatus.offline ? offlineTooltip(model.name) : unreachableTooltip(model.name),
          child: Text(
            [
              model.health == HealthStatus.offline ? 'Offline' : 'Unreachable',
              if (model.healthCheckedAt case final t?) formatAgo(t),
            ].join(' · '),
            style: const TextStyle(fontWeight: FontWeight.w600),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        // An On Device model shows its size on disk and the GPU memory it needs.
        _ => Text(state.onDeviceSizes(model) ?? model.provider, overflow: TextOverflow.ellipsis),
      },
      // The Roster column. Checked: shown in the Model Roster. An offline
      // model cannot be checked. Same width and right edge as the header's
      // Roster label, so the two line up.
      trailing: SizedBox(
        width: _rosterColumnWidth,
        child: Center(
          child: Tooltip(
            message: model.health == HealthStatus.offline ? offlineTooltip(model.name) : 'In the Model Roster',
            child: Checkbox(
              key: ValueKey('roster-check-${model.id}'),
              value: model.inRosterBar,
              onChanged: model.health == HealthStatus.offline ? null : (_) => toggleBarChecked(context, model),
            ),
          ),
        ),
      ),
      onTap: () => state.selectModel(model.id),
    );
  }
}

/// Why a model on another device cannot be used here (D42).
String notOnThisDeviceMessage(RosterModel m) =>
    "${m.name}'s weights are on ${m.deviceName ?? 'another device'}. Install it here to use it on this machine.";

/// An On Device model's details (step A7): its editable name, where it came
/// from, its file, device and memory, and how long Ollama keeps it loaded.
class _OnDeviceDetails extends StatefulWidget {
  const _OnDeviceDetails({required this.model});

  final RosterModel model;

  @override
  State<_OnDeviceDetails> createState() => _OnDeviceDetailsState();
}

class _OnDeviceDetailsState extends State<_OnDeviceDetails> {
  late final _name = TextEditingController(text: widget.model.name);
  String? _nameError;

  /// Starts from a name typed earlier that could not be used, when there is
  /// one, so it is not lost and its problem still shows.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final state = AppScope.of(context);
    _discards = state.unsavedDiscards;
    if (state.unsavedModelNames[widget.model.id] case final typed?) {
      _name.text = typed;
      _nameError = state.modelNameError(widget.model, typed);
    }
  }

  bool _started = false;

  /// [AppState.unsavedDiscards] when the name was last in step with it.
  int _discards = 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = widget.model;
    // Discard All put the model's name back.
    if (state.unsavedDiscards != _discards) {
      _discards = state.unsavedDiscards;
      if (_name.text != m.name) {
        _nameError = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _name.text = m.name;
        });
      }
    }
    final here = state.localModelGateway?.deviceId;
    final keepAlive = m.keepAlive ?? RosterModel.defaultKeepAlive;
    return Section(
      title: 'On Device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('model-name'),
            controller: _name,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: 'Shown in the Model Roster and on its responses',
              border: const OutlineInputBorder(),
              isDense: true,
              errorText: _nameError,
            ),
            // Saved as it is typed, whenever the name can be used.
            onChanged: (v) {
              final error = state.modelNameError(m, v);
              setState(() => _nameError = error);
              if (error == null) {
                state.unsavedModelNames.remove(m.id);
                state.renameModel(m, v);
              } else {
                state.unsavedModelNames[m.id] = v;
              }
            },
          ),
          const SizedBox(height: 12),
          InfoRow('Source', m.source?.label ?? ModelSource.imported.label),
          if (m.providerModelId case final id?) InfoRow('Ollama name', id, key: const Key('detail-provider-model-id')),
          InfoRow('Quantization', m.quantization ?? 'Unknown'),
          InfoRow('Size on disk', m.fileSizeBytes == null ? 'Unknown' : formatGb(m.fileSizeBytes!)),
          InfoRow('License', m.license == null ? 'Unknown' : licenseLabel(m.license!)),
          InfoRow(
            'Device',
            m.deviceId == null || m.deviceId == here
                ? '${state.localModelGateway?.deviceName ?? m.deviceName ?? 'Unknown'} (this device)'
                : m.deviceName ?? m.deviceId!,
          ),
          if (m.fileSizeBytes == null && m.vramGb != null)
            InfoRow('GPU memory', '${m.vramGb!.toStringAsFixed(1)} GB on your GPU'),
          const SizedBox(height: 8),
          _LoadControls(model: m),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: const Key('keep-alive'),
            initialValue: keepAlive,
            decoration: const InputDecoration(
              labelText: 'Keep loaded when idle',
              helperText: 'How long Ollama keeps the model in memory after an answer',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final (value, label) in _keepAliveOptions) DropdownMenuItem(value: value, child: Text(label)),
              if (!_keepAliveOptions.any((o) => o.$1 == keepAlive))
                DropdownMenuItem(value: keepAlive, child: Text(keepAlive)),
            ],
            onChanged: (v) {
              if (v != null) state.updateModel(m, (x) => x.keepAlive = v);
            },
          ),
        ],
      ),
    );
  }
}

/// The license of an On Device model beside its BYOM Governance, with a
/// reminder when it may restrict training on the model's outputs or models
/// derived from it (step A12). A warning while the model is training-eligible.
class _LicenseReminder extends StatelessWidget {
  const _LicenseReminder({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reminder = licenseReminder(model.license);
    final eligible = model.governance == Governance.trainingEligible;
    return Column(
      key: const Key('license-governance'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('License', model.license == null ? 'Unknown' : licenseLabel(model.license!)),
        if (reminder != null)
          Row(
            key: const Key('license-reminder'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: eligible
                    ? const SolidTriangle(key: Key('license-warning'), size: 12)
                    : const Icon(Icons.info_outline, size: 14),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  eligible ? reminder : '$reminder RAG-only keeps its answers out of training.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Whether an On Device model is in GPU memory now, with **Load now** and
/// **Unload now** (step A10).
class _LoadControls extends StatelessWidget {
  const _LoadControls({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final loaded = state.loadedOf(model);
    final busy = state.loadingModels.contains(model.id);
    final canRun =
        !state.isOnOtherDevice(model) &&
        !state.isMissingFromOllama(model) &&
        state.deviceBlocker == null &&
        state.loadedHere != null;
    return Row(
      key: const Key('load-controls'),
      children: [
        SizedBox(width: 150, child: Text('In GPU memory', style: Theme.of(context).textTheme.bodySmall)),
        Expanded(
          child: Text(
            !canRun
                ? 'Unknown'
                : loaded == null
                ? 'Not loaded'
                : 'Loaded · ${loaded.vramGb.toStringAsFixed(1)} GB',
            key: const Key('load-state'),
          ),
        ),
        if (busy)
          const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
        else if (loaded == null)
          Tooltip(
            message: 'Load it into GPU memory now, so its next answer starts without waiting',
            child: OutlinedButton(
              key: const Key('load-now'),
              onPressed: canRun ? () => state.setLoaded(model, load: true) : null,
              child: const Text('Load now'),
            ),
          )
        else
          Tooltip(
            message: 'Free its GPU memory now; it loads again the next time it is consulted',
            child: OutlinedButton(
              key: const Key('unload-now'),
              onPressed: canRun ? () => state.setLoaded(model, load: false) : null,
              child: const Text('Unload now'),
            ),
          ),
      ],
    );
  }
}

/// The latest smoke test of an On Device model, marked with its time
/// (step A9): its checks, metrics and capabilities.
class _TestResults extends StatelessWidget {
  const _TestResults({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final test = state.smokeTests[model.id];
    final running = state.smokeTesting.contains(model.id);
    Widget check(String label, bool ok, {bool ran = true}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          CheckShape(!ran ? CheckStatus.skipped : (ok ? CheckStatus.pass : CheckStatus.fail), size: 12),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
    String ms(Duration? d) => d == null ? '—' : '${d.inMilliseconds} ms';
    // Same conditions as Load now: this device holds the weights and can run them.
    final canTest = !state.isOnOtherDevice(model) && !state.isMissingFromOllama(model) && state.deviceBlocker == null;
    return Section(
      key: const Key('test-results'),
      title: 'Test results',
      // Loads the model if it is not loaded, tests it, and leaves it loaded
      // as Keep loaded when idle says.
      trailing: OutlinedButton(
        key: const Key('run-test'),
        onPressed: canTest && !running ? () => state.testModel(model) : null,
        child: const Text('Test'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (running)
            const Row(
              children: [
                SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 8),
                Text('Running a short test prompt…'),
              ],
            )
          else if (test == null)
            Text(
              state.isOnOtherDevice(model)
                  ? 'It can be tested on ${model.deviceName ?? 'the device that holds its weights'}.'
                  : 'Not tested yet. Test loads the model if it is not loaded, sends it a short test prompt, '
                        'and leaves it loaded as Keep loaded when idle says.',
              style: theme.textTheme.bodySmall,
            )
          else ...[
            Row(
              key: const Key('test-summary'),
              children: [
                CheckShape(test.passed ? CheckStatus.pass : CheckStatus.fail, size: 14),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${test.passed ? 'Passed' : 'Failed'} · tested ${formatAgo(test.checkedAt)} '
                    '(${_clockTime(test.checkedAt)})',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            if (test.error case final e?) ...[const SizedBox(height: 6), Text(e, key: const Key('test-error'))],
            const SizedBox(height: 8),
            check('In Ollama', test.present),
            check('Streams its answer', test.streamed, ran: test.present),
            check('Stops cleanly (chat template)', test.cleanStop, ran: test.present),
            check('Complete answer', test.complete, ran: test.present),
            if (test.present) ...[
              const SizedBox(height: 8),
              InfoRow('Load time', ms(test.loadTime)),
              InfoRow('Time to first token', ms(test.timeToFirstToken)),
              InfoRow(
                'Tokens per second',
                test.tokensPerSecond == null ? '—' : test.tokensPerSecond!.toStringAsFixed(1),
              ),
              InfoRow(
                'GPU memory in use',
                test.residentVramGb == null ? '—' : '${test.residentVramGb!.toStringAsFixed(1)} GB',
              ),
              const SizedBox(height: 8),
              Wrap(
                key: const Key('test-capabilities'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in const ['completion', 'tools', 'vision', 'thinking'])
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: CheckShape(
                        test.capabilities.contains(c) ? CheckStatus.pass : CheckStatus.skipped,
                        size: 10,
                      ),
                      label: Text(_capabilityLabel(c)),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

String _capabilityLabel(String c) => switch (c) {
  'completion' => 'Chat',
  'tools' => 'Tools',
  'vision' => 'Vision',
  'thinking' => 'Thinking',
  _ => c,
};

String _clockTime(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Ollama `keep_alive` values offered for an On Device model.
const _keepAliveOptions = [
  ('5m', "5 minutes (Ollama's default)"),
  ('30m', '30 minutes'),
  ('-1', 'Keep loaded'),
  ('0', 'Unload after each answer'),
];

/// The estimated GPU memory at the model's context window, with its fit
/// badge; it follows the context window as it changes (step A7).
class _VramEstimate extends StatelessWidget {
  const _VramEstimate({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final size = model.fileSizeBytes!;
    final gb = state.estimatedVramOf(model)!;
    final kv = state.kvBytesPerTokenOf(model);
    final hw = state.hardwareHere;
    return Row(
      key: const Key('vram-estimate'),
      children: [
        Expanded(
          child: Text(
            'About ${gb.toStringAsFixed(1)} GB of GPU memory at this context window'
            '${hw == null || usableGpuMemoryGb(hw) <= 0 ? '' : ', of ${usableGpuMemoryGb(hw).round()} GB'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        if (hw != null) FitBadge(fitFor(size, hw, contextWindow: model.contextWindow, kvBytesPerToken: kv)),
      ],
    );
  }
}

/// Installs a model whose weights are on another device on this one (D42).
class _NotOnThisDevice extends StatelessWidget {
  const _NotOnThisDevice({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final progress = state.pulls[model.name]?.fraction;
    return Section(
      title: 'Not on this device',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(notOnThisDeviceMessage(model)),
          const SizedBox(height: 4),
          Text(
            'It gets its own entry for this device, with the same settings; the entry for '
            '${model.deviceName ?? 'the other device'} stays.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (state.deviceBlocker case final blocker?) ...[
            DeviceBlockerLine(check: blocker),
            const SizedBox(height: 8),
          ],
          if (progress != null)
            LinearProgressIndicator(value: progress)
          else
            FilledButton.icon(
              key: const Key('install-here'),
              // A download leaves the machine, so Offline Lock blocks it too.
              onPressed: state.deviceBlocker == null && !state.offlineLock && model.providerModelId != null
                  ? () => state.installHere(model)
                  : null,
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Install here'),
            ),
        ],
      ),
    );
  }
}

/// Why [m] is offline: its weights left Ollama on this device.
String notInOllamaMessage(RosterModel m) =>
    '${m.name} is no longer in Ollama on this device: its weights were deleted outside Alembra. '
    'Download it again to consult it.';

/// Downloads again a model whose weights left Ollama outside Alembra, keeping
/// its entry and settings.
class _NotInOllama extends StatelessWidget {
  const _NotInOllama({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final progress = state.pulls[model.name]?.fraction;
    return Section(
      key: const Key('not-in-ollama'),
      title: 'Not in Ollama',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(notInOllamaMessage(model)),
          const SizedBox(height: 4),
          Text(
            'It keeps its settings. Remove it if you no longer want it.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (progress != null)
            LinearProgressIndicator(value: progress)
          else
            FilledButton.icon(
              key: const Key('download-again'),
              // A download leaves the machine, so Offline Lock blocks it too.
              onPressed: state.deviceBlocker == null && !state.offlineLock ? () => state.downloadAgain(model) : null,
              icon: const Icon(Icons.download_outlined, size: 16),
              label: Text(
                model.fileSizeBytes == null ? 'Download again' : 'Download again (${formatGb(model.fileSizeBytes!)})',
              ),
            ),
        ],
      ),
    );
  }
}

class _HealthDot extends StatelessWidget {
  const _HealthDot(this.health);

  static const _size = 18.0;

  final HealthStatus health;

  @override
  Widget build(BuildContext context) => switch (health) {
    // Status is monochrome: each state has its own shape, never a color (green
    // and red would read as Local Emerald and Frontier Coral). Online is a
    // solid circle, unreachable a solid square, offline an empty circle (D40).
    HealthStatus.healthy => const Icon(Icons.circle, size: _size),
    HealthStatus.unreachable => const Icon(Icons.square, key: ValueKey('health-unreachable'), size: _size),
    HealthStatus.offline => const Icon(Icons.circle_outlined, size: _size),
    // Not checked yet: the startup check is already running.
    HealthStatus.checking || HealthStatus.unknown => const SizedBox.square(
      dimension: _size,
      child: Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)),
    ),
  };
}

/// Shows that a Knowledge Cloud model is being trained, and how: an infinity
/// glyph for continuous training, a repeating-calendar glyph for periodic.
/// Monochrome, like every status glyph (D19).
class TrainingIndicator extends StatelessWidget {
  const TrainingIndicator({super.key, required this.model, this.size = 15});

  final RosterModel model;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Training: ${model.trainingLabel}',
    child: Icon(
      model.trainingMode == TrainingMode.continuous ? Icons.all_inclusive : Icons.event_repeat,
      key: ValueKey('training-${model.id}'),
      size: size,
      semanticLabel: 'Training: ${model.trainingLabel}',
    ),
  );
}

/// Whether, and how, a model is trained. Capture does not depend on it.
class _TrainingSettings extends StatelessWidget {
  const _TrainingSettings({required this.model});

  final RosterModel model;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = model;
    final muted = Theme.of(context).textTheme.bodySmall;
    if (!m.llmType.isKnowledgeCloud) {
      return Text(
        'OpenRouter Models are not trained. Their responses are still captured with every Consultation, '
        'for analytics and as training data for your Knowledge Clouds.',
        style: muted,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<TrainingMode>(
          key: const Key('training-mode'),
          segments: [
            for (final t in TrainingMode.values)
              ButtonSegment(
                value: t,
                label: Text(t.label),
                icon: switch (t) {
                  TrainingMode.off => const Icon(Icons.pause_circle_outline),
                  TrainingMode.continuous => const Icon(Icons.all_inclusive),
                  TrainingMode.periodic => const Icon(Icons.event_repeat),
                },
              ),
          ],
          selected: {m.trainingMode},
          onSelectionChanged: (s) => state.setTrainingMode(m, s.first),
        ),
        const SizedBox(height: 6),
        Text(
          switch (m.trainingMode) {
            TrainingMode.off => 'Not being trained. Every Consultation is still captured, so it can be trained later.',
            TrainingMode.continuous => 'Trained continually as new approved data arrives.',
            TrainingMode.periodic => 'Trained periodically: ${m.trainingSchedule.label}.',
          },
          key: const Key('training-summary'),
          style: muted,
        ),
        if (m.isTraining) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('open-training-pipeline'),
            onPressed: () => state.openPipelineFor(m),
            icon: const Icon(Icons.model_training, size: 16),
            label: const Text('Open its Training Pipeline'),
          ),
        ],
      ],
    );
  }
}

// ── Panel 3: details and per-model settings ────────────────────────────────

class RosterDetail extends StatelessWidget {
  const RosterDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.doctorOpen) return const LocalDeviceDoctor();
    if (state.managedCategory case final type?) return CategoryManager(key: ValueKey(type), type: type);
    final m = state.selectedModel;
    if (m == null) {
      return const EmptyState(
        icon: Icons.hub_outlined,
        message: 'Select a model, or choose Manage on a category to add one.',
      );
    }
    return Column(
      children: [
        PanelHeader(
          title: m.name,
          subtitle: m.llmType.label,
          actions: [
            Tooltip(
              message: m.llmType == LlmType.onDevice
                  ? 'Check that it is reachable, and run a short test prompt to measure its load time, speed and GPU memory'
                  : 'Check that Alembra can reach it through the Gateway',
              child: TextButton.icon(
                key: const Key('test-connection'),
                onPressed: m.health == HealthStatus.checking || state.smokeTesting.contains(m.id)
                    ? null
                    : () => state.testModel(m),
                icon: const Icon(Icons.monitor_heart_outlined, size: 16),
                label: const Text('Test connection'),
              ),
            ),
          ],
        ),
        Expanded(
          child: _ModelSettings(key: ValueKey(m.id), model: m),
        ),
      ],
    );
  }
}

/// How a hosted model is reached now (D124), asked of the Local Model Gateway
/// when the details open.
class _HostedRouteRow extends StatefulWidget {
  const _HostedRouteRow({required this.openRouterId});

  final String openRouterId;

  @override
  State<_HostedRouteRow> createState() => _HostedRouteRowState();
}

class _HostedRouteRowState extends State<_HostedRouteRow> {
  /// Asked once: the state notifies again when the answer comes.
  bool _asked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    final state = AppScope.of(context);
    if (state.providerKeys.isEmpty) state.refreshProviderKeys();
    state.hostedRouteFor(widget.openRouterId);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final route = state.hostedRoutes[widget.openRouterId];
    final detail = switch (route) {
      HostedRoute(kind: HostedRouteKind.openrouter, :final note?) => note,
      HostedRoute(kind: HostedRouteKind.none, :final reason?) => reason,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow(
          'Reached',
          route == null
              ? 'Not known: the Local Model Gateway has not said'
              : hostedRouteLabel(route, state.providerKeys),
          key: const Key('hosted-route'),
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(detail, key: const Key('hosted-route-detail'), style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

class _ModelSettings extends StatefulWidget {
  const _ModelSettings({super.key, required this.model});

  final RosterModel model;

  @override
  State<_ModelSettings> createState() => _ModelSettingsState();
}

class _ModelSettingsState extends State<_ModelSettings> {
  late final _systemPrompt = TextEditingController(text: widget.model.systemPrompt);

  @override
  void dispose() {
    _systemPrompt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final m = widget.model;
    final healthText = switch (m.health) {
      HealthStatus.healthy => 'Healthy',
      HealthStatus.unreachable => 'Unreachable — check the provider key on the Gateway',
      HealthStatus.offline => 'Offline — the model is not running; start it, then test the connection',
      HealthStatus.checking => 'Checking…',
      HealthStatus.unknown => 'Not tested',
    };
    final contextOptions = state.contextWindowOptionsFor(m);
    final largest = state.largestContextWindowFor(m);
    return DetailBody(
      children: [
        if (state.installOffers.contains(m.id)) ...[InstallOffer(model: m), const SizedBox(height: 16)],
        if (state.isOnOtherDevice(m)) _NotOnThisDevice(model: m),
        if (state.isMissingFromOllama(m)) _NotInOllama(model: m),
        Section(
          title: 'Overview',
          child: Column(
            children: [
              InfoRow(m.openRouterId == null ? 'Provider / route' : 'Maker', m.provider),
              if (m.llmType == LlmType.frontierSaas && m.providerModelId != null)
                InfoRow('Model ID', m.providerModelId!),
              if (m.openRouterId case final id?) _HostedRouteRow(openRouterId: id),
              InfoRow(
                'Connection',
                state.isOnOtherDevice(m)
                    ? 'Not on this device'
                    : state.isMissingFromOllama(m)
                    ? 'Not in Ollama on this device'
                    : healthText,
              ),
              if (modelRate(m) case final rate?) InfoRow('Price', rate),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('In the Model Roster'),
                subtitle: Text(
                  m.health == HealthStatus.offline
                      ? 'Offline models cannot be added'
                      : 'Shown above the message box; select its chip there to consult it',
                ),
                value: m.inRosterBar,
                onChanged: m.health == HealthStatus.offline ? null : (_) => toggleBarChecked(context, m),
              ),
            ],
          ),
        ),
        if (m.llmType == LlmType.onDevice) ...[_OnDeviceDetails(model: m), _TestResults(model: m)],
        Section(
          title: 'Training',
          trailing: const OpenQuestionBadge('Q43', tooltip: 'Training modes and schedules: Q43'),
          child: _TrainingSettings(model: m),
        ),
        Section(
          title: 'BYOM Governance',
          titleAction: governanceHelp(),
          trailing: m.llmType == LlmType.frontierSaas ? const OpenQuestionBadge('Q5') : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TrainingDataToggle(
                governance: m.governance,
                hosted: m.llmType == LlmType.frontierSaas,
                onChanged: (g) => state.updateModel(m, (x) => x.governance = g),
              ),
              if (m.llmType == LlmType.onDevice) ...[const SizedBox(height: 10), _LicenseReminder(model: m)],
            ],
          ),
        ),
        Section(
          title: 'Parameters',
          titleAction: parametersHelp(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Temperature: ${m.temperature.toStringAsFixed(2)}'),
              Text(
                'Lower is focused and repeatable; higher is more varied.',
                key: const Key('temperature-helper'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              Slider(
                value: m.temperature,
                max: 2,
                divisions: 40,
                onChanged: (v) => state.updateModel(m, (x) => x.temperature = v),
              ),
              // A hosted model's window is the model's own: it cannot be changed from here.
              if (m.llmType == LlmType.frontierSaas) ...[
                InfoRow('Context window', '${m.contextWindow} tokens', key: const Key('context-window-fixed')),
                Text(
                  "How much text the model reads at once. Set by the model, from OpenRouter's catalog when it was "
                  'added; 8192 is assumed for a model the catalog did not list.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ] else
                DropdownButtonFormField<int>(
                  // Rebuilt when the window changes elsewhere, such as fitting the GPU.
                  key: ValueKey('context-window-${m.id}-${m.contextWindow}'),
                  initialValue: m.contextWindow,
                  decoration: InputDecoration(
                    labelText: 'Context window (tokens)',
                    helperText:
                        'How much text the model reads at once. Larger uses more GPU memory; '
                        'Fit the GPU picks the largest that fits.',
                    helperMaxLines: 2,
                    border: const OutlineInputBorder(),
                  ),
                  items: [for (final c in contextOptions) DropdownMenuItem(value: c, child: Text('$c'))],
                  onChanged: (v) {
                    if (v != null) state.setContextWindow(m, v);
                  },
                ),
              if (largest != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        m.contextWindowChosen
                            ? 'Chosen by you. The largest that fits the GPU is $largest tokens.'
                            : 'The largest that fits the GPU, set when the model is put to work.',
                        key: const Key('context-window-note'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (m.contextWindowChosen)
                      Tooltip(
                        message: 'Use the largest context window that fits your GPU memory',
                        child: TextButton(
                          key: const Key('use-largest-context-window'),
                          onPressed: () => state.useLargestContextWindow(m),
                          child: const Text('Fit the GPU'),
                        ),
                      ),
                  ],
                ),
              ],
              if (m.llmType == LlmType.onDevice && m.fileSizeBytes != null) ...[
                const SizedBox(height: 6),
                _VramEstimate(model: m),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _systemPrompt,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'System prompt',
                  helperText: 'Instructions sent before every prompt to this model.',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => state.updateModel(m, (x) => x.systemPrompt = v),
              ),
            ],
          ),
        ),
        Section(
          title: 'Manage',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => state.manageCategory(m.llmType),
                icon: const Icon(Icons.tune, size: 16),
                label: Text('Manage ${m.llmType.label} models'),
              ),
              OutlinedButton.icon(
                key: const Key('remove-model'),
                onPressed: () => confirmRemoveModel(context, m),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Remove from Model Library'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'local_device_doctor.dart';
import '../help/more_help.dart';

/// Opens the **Add On Device Knowledge Cloud model** dialog: Recommended,
/// Search Hugging Face, and Ollama catalog (docs/HuggingFace_Integration.md, §3).
/// The state is looked up once: the page that opened the dialog may be gone
/// before the dialog finishes closing.
///
/// With [repoId], it opens on that Hugging Face repository's quantizations,
/// as when choosing a smaller one for a model that ran out of memory.
Future<void> showAddOnDeviceModel(BuildContext context, {String? repoId}) {
  final state = AppScope.of(context);
  return showDialog<void>(
    context: context,
    builder: (_) => AppScope(
      state: state,
      child: AddOnDeviceModelDialog(repoId: repoId),
    ),
  );
}

/// The fit badge's shape (D40): fits a circle, tight a triangle, too large a
/// square; no GPU a triangle. In the text color, never a status color (G5).
CheckStatus _fitShape(FitStatus f) => switch (f) {
  FitStatus.fits => CheckStatus.pass,
  FitStatus.tight || FitStatus.noGpu => CheckStatus.warn,
  FitStatus.tooLarge => CheckStatus.fail,
};

/// A VRAM fit badge: shape and label, explained in its tooltip.
class FitBadge extends StatelessWidget {
  const FitBadge(this.fit, {super.key});

  final FitStatus fit;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: fit.description,
    child: Row(
      key: ValueKey('fit-${fit.name}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        CheckShape(_fitShape(fit), size: 12),
        const SizedBox(width: 6),
        Text(fit.label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class AddOnDeviceModelDialog extends StatefulWidget {
  const AddOnDeviceModelDialog({super.key, this.repoId});

  /// A Hugging Face repository to open on, or null for the tabs.
  final String? repoId;

  @override
  State<AddOnDeviceModelDialog> createState() => _AddOnDeviceModelDialogState();
}

class _AddOnDeviceModelDialogState extends State<AddOnDeviceModelDialog> {
  HardwareProfile? _hardware;

  /// The model whose quantizations are shown, in place of the tabs.
  HfModel? _chosen;

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_loadHardware());
    if (widget.repoId case final repo?) unawaited(_open(repo));
  }

  /// Opens [repoId]'s quantizations, when Hugging Face finds it.
  Future<void> _open(String repoId) async {
    try {
      final hits = await AppScope.of(context).services.onDevice.search(repoId);
      final model = hits.where((m) => m.repoId == repoId).firstOrNull;
      if (mounted && model != null) setState(() => _chosen = model);
    } catch (_) {
      // The tabs stay, so the user can search.
    }
  }

  Future<void> _loadHardware() async {
    try {
      final hw = await AppScope.of(context).services.onDevice.hardwareProfile();
      if (mounted) setState(() => _hardware = hw);
    } catch (_) {
      // Without the hardware profile, models show no fit badge.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gpu = _hardware;
    return Dialog(
      key: const Key('add-model-dialog'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 640),
        child: DefaultTabController(
          length: 3,
          child: TabShortcuts(
            autofocus: true,
            child: Column(
              children: [
                PanelHeader(
                  title: 'Add On Device Knowledge Cloud model',
                  subtitle: gpu == null
                      ? null
                      : gpu.gpuName == null
                      ? 'No GPU · ${gpu.ramGb.round()} GB RAM'
                      : '${gpu.gpuName} · ${usableGpuMemoryGb(gpu).round()} GB',
                  actions: [
                    addOnDeviceHelp(),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                if (_chosen case final chosen?)
                  Expanded(
                    child: _ModelFiles(model: chosen, hardware: gpu, onBack: () => setState(() => _chosen = null)),
                  )
                else ...[
                  HorizontalTabBar(
                    labelColor: theme.colorScheme.primary,
                    tabs: const [
                      Tab(key: Key('tab-recommended'), text: 'Recommended'),
                      Tab(key: Key('tab-search'), text: 'Search Hugging Face'),
                      Tab(key: Key('tab-ollama'), text: 'Ollama catalog'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _Recommended(hardware: gpu, onChoose: (m) => setState(() => _chosen = m)),
                        _Search(onChoose: (m) => setState(() => _chosen = m)),
                        const _OllamaCatalog(),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown in place of anything that needs the network while Offline Lock is on.
class _OfflineLockBanner extends StatelessWidget {
  const _OfflineLockBanner({required this.what});

  final String what;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        key: const Key('offline-lock-banner'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Offline Lock is on, so $what. Models already on this device keep working. '
                'Turn Offline Lock off in the status bar to download models.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tab 1: curated models from trusted quantizers, those that fit first.
/// Models too large for the GPU, and those already in the Model Library on
/// this device, are left out and counted below the list.
class _Recommended extends StatefulWidget {
  const _Recommended({required this.hardware, required this.onChoose});

  final HardwareProfile? hardware;
  final ValueChanged<HfModel> onChoose;

  @override
  State<_Recommended> createState() => _RecommendedState();
}

class _RecommendedState extends State<_Recommended> {
  /// Each recommended model with the size of its default quantization.
  List<(HfModel, GgufFile?)>? _models;
  bool _locked = false;
  bool? _lockedFor;

  Future<void> _load() async {
    final service = AppScope.of(context).services.onDevice;
    try {
      final models = await service.recommended();
      final files = await Future.wait(models.map((m) => service.files(m.repoId)));
      if (!mounted) return;
      setState(() {
        _locked = false;
        _models = [for (final (i, m) in models.indexed) (m, defaultFile(files[i]))];
      });
    } on OfflineLockedException {
      if (mounted) setState(() => _locked = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Load, and load again when Offline Lock changes.
    if (_lockedFor != state.offlineLock) {
      _lockedFor = state.offlineLock;
      _models = null;
      unawaited(_load());
    }
    if (state.offlineLock || _locked) return const _OfflineLockBanner(what: 'Hugging Face cannot be reached');
    final models = _models;
    if (models == null) return const Center(child: CircularProgressIndicator());
    final hw = widget.hardware;
    final have = state.onDeviceRepoIds;
    final owned = models.where((e) => have.contains(e.$1.repoId.toLowerCase())).length;
    final tooLarge = models
        .where((e) => !have.contains(e.$1.repoId.toLowerCase()) && _fit(e.$2, hw) == FitStatus.tooLarge)
        .length;
    final shown = [
      for (final e in models)
        if (!have.contains(e.$1.repoId.toLowerCase()) && _fit(e.$2, hw) != FitStatus.tooLarge) e,
    ]..sort((a, b) => (_fit(a.$2, hw)?.index ?? 0).compareTo(_fit(b.$2, hw)?.index ?? 0));
    final hidden = [
      if (owned > 0) '$owned already in your Model Library',
      if (tooLarge > 0) '$tooLarge too large for this GPU',
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Popular open-weight models from trusted quantizers that fit this machine.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (m, file) in shown)
          _ModelTile(
            model: m,
            details: [
              ?m.specialty,
              licenseLabel(m.license),
              if (file != null) '${formatGb(file.sizeBytes)} (${file.quantization})',
            ],
            fit: _fit(file, hw),
            onTap: () => widget.onChoose(m),
          ),
        if (shown.isEmpty)
          Padding(
            key: const Key('recommended-empty'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No more recommendations for this machine. Search Hugging Face or the Ollama catalog for others.',
            ),
          ),
        if (hidden.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Not shown: ${hidden.join(', ')}.',
              key: const Key('recommended-hidden'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  /// [file]'s fit on [hw]; null when either is unknown, so nothing is hidden.
  static FitStatus? _fit(GgufFile? file, HardwareProfile? hw) =>
      hw == null || file == null ? null : fitFor(file.sizeBytes, hw);
}

/// The quantization a model is offered in by default: `Q4_K_M` when present
/// (docs/HuggingFace_Integration.md, §3), else the first single file.
GgufFile? defaultFile(List<GgufFile> files) {
  final single = files.where((f) => !f.split);
  return single.where((f) => f.quantization == 'Q4_K_M').firstOrNull ?? single.firstOrNull;
}

/// Tab 2: GGUF-only search of Hugging Face, most downloaded first.
class _Search extends StatefulWidget {
  const _Search({required this.onChoose});

  final ValueChanged<HfModel> onChoose;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _query = TextEditingController();
  List<HfModel>? _results;
  bool _searching = false;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    if (q.isEmpty) {
      setState(() => _results = null);
      return;
    }
    setState(() => _searching = true);
    try {
      final results = await AppScope.of(context).services.onDevice.search(q);
      if (mounted && _query.text.trim() == q) setState(() => _results = results);
    } on OfflineLockedException {
      // The banner below replaces the results.
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final results = _results;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            key: const Key('hf-search'),
            controller: _query,
            enabled: !state.offlineLock,
            autofocus: true,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search, size: 18),
              hintText: 'Search GGUF models on Hugging Face',
              helperText: 'For example: llama 8b instruct, or qwen coder',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : null,
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), _search);
            },
            onSubmitted: (_) {
              _debounce?.cancel();
              _search();
            },
          ),
        ),
        Expanded(
          child: state.offlineLock
              ? const _OfflineLockBanner(what: 'Hugging Face cannot be searched')
              : results == null
              ? Center(
                  child: Text(
                    'Every result is a GGUF repository that Ollama can run.',
                    style: theme.textTheme.bodySmall,
                  ),
                )
              : results.isEmpty
              ? Center(child: Text('No GGUF models match.', style: theme.textTheme.bodyMedium))
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final m in results)
                      _ModelTile(
                        model: m,
                        details: [
                          m.author,
                          '${formatCount(m.downloads)} downloads',
                          'updated ${formatAgo(m.lastModified)}',
                          licenseLabel(m.license),
                        ],
                        onTap: () => widget.onChoose(m),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ModelTile extends StatelessWidget {
  const _ModelTile({required this.model, required this.details, required this.onTap, this.fit});

  final HfModel model;
  final List<String> details;
  final FitStatus? fit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey('hf-${model.repoId}'),
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: Text(repoDisplayName(model.repoId)),
    subtitle: Text(details.join(' · ')),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (fit case final f?) FitBadge(f),
        const SizedBox(width: 4),
        const Icon(Icons.chevron_right, size: 18),
      ],
    ),
    onTap: onTap,
  );
}

/// A chosen repository's quantizations, each with its size and fit badge.
/// Split files cannot be chosen yet (step A4).
class _ModelFiles extends StatefulWidget {
  const _ModelFiles({required this.model, required this.hardware, required this.onBack});

  final HfModel model;
  final HardwareProfile? hardware;
  final VoidCallback onBack;

  @override
  State<_ModelFiles> createState() => _ModelFilesState();
}

class _ModelFilesState extends State<_ModelFiles> {
  List<GgufFile>? _files;
  bool _locked = false;
  GgufFile? _selected;
  bool _started = false;

  /// The display name the model is added under; generated from the
  /// repository and quantization until the user edits it.
  final _name = TextEditingController();
  bool _nameEdited = false;

  /// Set once the download starts, while the dialog closes.
  bool _submitted = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final files = await AppScope.of(context).services.onDevice.files(widget.model.repoId);
      if (!mounted) return;
      setState(() => _files = files);
      if (defaultFile(files) case final f?) {
        _select(f);
        // A repository can list dozens of quantizations: show the one chosen.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final chosen = _selectedTile.currentContext;
          if (chosen != null && chosen.mounted) Scrollable.ensureVisible(chosen, alignment: 0.4);
        });
      }
    } on OfflineLockedException {
      if (mounted) setState(() => _locked = true);
    }
  }

  String _generatedName(GgufFile f) => '${repoDisplayName(widget.model.repoId)} (${f.quantization})';

  /// The default quantization's row, scrolled into view once listed.
  final _selectedTile = GlobalKey();

  void _select(GgufFile f) {
    setState(() {
      _selected = f;
      if (!_nameEdited) _name.text = _generatedName(f);
    });
  }

  /// Why the name cannot be used, or null.
  String? _nameError(AppState state) {
    if (_submitted) return null;
    final name = _name.text.trim();
    if (name.isEmpty) return 'Give the model a name.';
    if (state.roster.any((m) => m.name == name)) return 'A model named $name is already in the Model Library.';
    if (state.pulls.containsKey(name)) return '$name is already downloading.';
    return null;
  }

  void _download(GgufFile f) {
    final state = AppScope.of(context);
    final m = widget.model;
    setState(() => _submitted = true);
    state.pullModel(
      'hf.co/${m.repoId}:${f.quantization}',
      name: _name.text.trim(),
      source: ModelSource.huggingFace,
      quantization: f.quantization,
      license: m.license,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final m = widget.model;
    final files = _files;
    final hw = widget.hardware;
    final selected = _selected;
    // Pre-flight (step A5): free disk space blocks; Too large only warns.
    final noRoom = selected != null && hw != null && !enoughDiskFor(selected.sizeBytes, hw);
    final tooLarge = selected != null && hw != null && fitFor(selected.sizeBytes, hw) == FitStatus.tooLarge;
    final nameError = selected == null ? null : _nameError(state);
    final canDownload =
        selected != null &&
        !_submitted &&
        !noRoom &&
        nameError == null &&
        state.deviceBlocker == null &&
        !state.offlineLock;
    final available = !(state.offlineLock || _locked) && files != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: IconButton(
            key: const Key('hf-back'),
            tooltip: 'Back',
            icon: const Icon(Icons.arrow_back, size: 18),
            onPressed: widget.onBack,
          ),
          title: Text(repoDisplayName(m.repoId), style: theme.textTheme.titleMedium),
          subtitle: Text(
            [
              m.repoId,
              '${formatCount(m.downloads)} downloads',
              'updated ${formatAgo(m.lastModified)}',
              licenseLabel(m.license),
            ].join(' · '),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: state.offlineLock || _locked
              ? const _OfflineLockBanner(what: 'its files cannot be listed')
              : files == null
              ? const Center(child: CircularProgressIndicator())
              : RadioGroup<GgufFile>(
                  groupValue: selected,
                  onChanged: (f) {
                    if (f != null) _select(f);
                  },
                  // Every row is built, so the chosen one can be scrolled to.
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: Column(
                      children: [
                        for (final f in files)
                          KeyedSubtree(
                            key: f == defaultFile(files) ? _selectedTile : null,
                            child: ListTile(
                              key: ValueKey('quant-${f.quantization}'),
                              enabled: !f.split,
                              selected: f == selected,
                              leading: Radio<GgufFile>(value: f, enabled: !f.split),
                              title: Text(f.quantization),
                              subtitle: Text(
                                f.split ? '${formatGb(f.sizeBytes)} · split into parts' : formatGb(f.sizeBytes),
                              ),
                              trailing: f.split
                                  ? Tooltip(
                                      message: 'Split GGUF files cannot be downloaded through Ollama yet.',
                                      child: Text(
                                        'Not supported yet',
                                        key: ValueKey('split-${f.quantization}'),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    )
                                  : hw == null
                                  ? null
                                  : FitBadge(fitFor(f.sizeBytes, hw)),
                              onTap: f.split ? null : () => _select(f),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        const Divider(height: 1),
        if (available && selected != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('install-name'),
              controller: _name,
              decoration: InputDecoration(
                labelText: 'Name in the Model Library',
                helperText: 'Shown in tabs and the Model Roster; you can rename it later.',
                border: const OutlineInputBorder(),
                isDense: true,
                errorText: nameError,
                suffixIcon: _nameEdited
                    ? IconButton(
                        key: const Key('install-name-reset'),
                        tooltip: 'Use the generated name',
                        icon: const Icon(Icons.undo, size: 16),
                        onPressed: () => setState(() {
                          _nameEdited = false;
                          _name.text = _generatedName(selected);
                        }),
                      )
                    : null,
              ),
              onChanged: (_) => setState(() => _nameEdited = true),
            ),
          ),
          if (noRoom)
            _PreflightLine(
              key: const Key('preflight-disk'),
              status: CheckStatus.fail,
              text:
                  'Not enough disk space: it needs ${diskNeededGb(selected.sizeBytes).toStringAsFixed(1)} GB '
                  '(its size plus 10%), and ${hw.diskFreeGb.toStringAsFixed(1)} GB is free. Free some space, '
                  'or choose a smaller quantization.',
            )
          else if (tooLarge)
            const _PreflightLine(
              key: Key('preflight-too-large'),
              status: CheckStatus.warn,
              text:
                  'Too large for this GPU: Ollama will run part of it in system memory, so its answers will be much '
                  'slower. You can still download it.',
            ),
        ],
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected == null
                      ? 'Choose a quantization.'
                      : '${selected.quantization} · ${formatGb(selected.sizeBytes)}'
                            '${hw == null ? '' : ' · ${hw.diskFreeGb.toStringAsFixed(0)} GB free on disk'}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              FilledButton.icon(
                key: const Key('download-and-add'),
                onPressed: canDownload ? () => _download(selected) : null,
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Download and add'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A pre-flight result above **Download and add**.
class _PreflightLine extends StatelessWidget {
  const _PreflightLine({super.key, required this.status, required this.text});

  final CheckStatus status;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 3), child: CheckShape(status, size: 12)),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
      ],
    ),
  );
}

/// Tab 3: models from the Ollama catalog, by tag; it has no search API.
class _OllamaCatalog extends StatefulWidget {
  const _OllamaCatalog();

  @override
  State<_OllamaCatalog> createState() => _OllamaCatalogState();
}

class _OllamaCatalogState extends State<_OllamaCatalog> {
  static const _suggestions = ['qwen3-coder:30b', 'gemma3:12b', 'llama4:8b'];
  final _tag = TextEditingController();

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _pull() {
    final tag = _tag.text.trim();
    if (tag.isEmpty || AppScope.of(context).pulls.containsKey(tag)) return;
    AppScope.of(context).pullModel(tag);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    if (state.offlineLock) return const _OfflineLockBanner(what: 'models cannot be downloaded');
    final ready = state.deviceBlocker == null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          key: const Key('ollama-tag'),
          controller: _tag,
          enabled: ready,
          decoration: const InputDecoration(
            labelText: 'Ollama model tag',
            helperText: 'A tag from ollama.com/library, such as gemma3:12b',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _pull(),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final s in _suggestions) ActionChip(label: Text(s), onPressed: ready ? () => _tag.text = s : null),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('pull-on-device'),
            onPressed: ready ? _pull : null,
            icon: const Icon(Icons.download_outlined, size: 16),
            label: const Text('Pull model'),
          ),
        ),
      ],
    );
  }
}

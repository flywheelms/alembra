import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import 'local_device_doctor.dart';

/// Opens the **Add On Device Knowledge Cloud model** dialog: Recommended,
/// Search Hugging Face, and Ollama library (docs/HuggingFace_Integration.md, §3).
Future<void> showAddOnDeviceModel(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => AppScope(state: AppScope.of(context), child: const AddOnDeviceModelDialog()),
);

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
  const AddOnDeviceModelDialog({super.key});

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
                TabBar(
                  labelColor: theme.colorScheme.primary,
                  tabs: const [
                    Tab(key: Key('tab-recommended'), text: 'Recommended'),
                    Tab(key: Key('tab-search'), text: 'Search Hugging Face'),
                    Tab(key: Key('tab-ollama'), text: 'Ollama library'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _Recommended(hardware: gpu, onChoose: (m) => setState(() => _chosen = m)),
                      _Search(onChoose: (m) => setState(() => _chosen = m)),
                      const _OllamaLibrary(),
                    ],
                  ),
                ),
              ],
            ],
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
    final sorted = [...models]
      ..sort((a, b) {
        if (hw == null || a.$2 == null || b.$2 == null) return 0;
        return fitFor(a.$2!.sizeBytes, hw).index.compareTo(fitFor(b.$2!.sizeBytes, hw).index);
      });
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Popular open-weight models from trusted quantizers, sized for this machine.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (m, file) in sorted)
          _ModelTile(
            model: m,
            details: [
              ?m.specialty,
              licenseLabel(m.license),
              if (file != null) '${formatGb(file.sizeBytes)} (${file.quantization})',
            ],
            fit: hw == null || file == null ? null : fitFor(file.sizeBytes, hw),
            onTap: () => widget.onChoose(m),
          ),
      ],
    );
  }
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
      if (mounted) setState(() => _files = files);
    } on OfflineLockedException {
      if (mounted) setState(() => _locked = true);
    }
  }

  void _download(GgufFile f) {
    final state = AppScope.of(context);
    final m = widget.model;
    state.pullModel(
      'hf.co/${m.repoId}:${f.quantization}',
      name: '${repoDisplayName(m.repoId)} (${f.quantization})',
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
                  onChanged: (f) => setState(() => _selected = f),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    children: [
                      for (final f in files)
                        ListTile(
                          key: ValueKey('quant-${f.quantization}'),
                          enabled: !f.split,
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
                          onTap: f.split ? null : () => setState(() => _selected = f),
                        ),
                    ],
                  ),
                ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  selected == null
                      ? 'Choose a quantization.'
                      : '${selected.quantization} · ${formatGb(selected.sizeBytes)}',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              FilledButton.icon(
                key: const Key('download-and-add'),
                onPressed: selected == null || state.deviceBlocker != null || state.offlineLock
                    ? null
                    : () => _download(selected),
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

/// Tab 3: models from the Ollama library, by tag; it has no search API.
class _OllamaLibrary extends StatefulWidget {
  const _OllamaLibrary();

  @override
  State<_OllamaLibrary> createState() => _OllamaLibraryState();
}

class _OllamaLibraryState extends State<_OllamaLibrary> {
  static const _suggestions = ['qwen3-coder:30b', 'gemma3:12b', 'llama4:8b'];
  final _tag = TextEditingController();

  @override
  void dispose() {
    _tag.dispose();
    super.dispose();
  }

  void _pull() {
    final tag = _tag.text.trim();
    if (tag.isEmpty) return;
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

import 'package:flutter/material.dart';

import '../../data/openrouter_catalog.dart';
import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../links.dart';
import '../settings_dialog.dart';
import '../widgets/common.dart';
import '../widgets/training_data_toggle.dart';

/// A maker the Add a Frontier Model dialog onboards from: its chip, its
/// prefix in OpenRouter's catalog, and the provider whose own key reaches its
/// models directly (D124).
class FrontierPreset {
  const FrontierPreset({required this.family, this.maker, this.slug, this.keyProvider});

  /// The chip's label, such as Claude.
  final String family;

  /// The maker, such as Anthropic; null for another maker on OpenRouter.
  final String? maker;

  /// Its models' ID prefix in OpenRouter's catalog, such as `anthropic`.
  final String? slug;

  /// The provider whose key reaches its models directly, such as
  /// `anthropic`; null when they are reached only through OpenRouter.
  final String? keyProvider;
}

/// The makers offered, in the order of their chips.
const frontierPresets = [
  FrontierPreset(family: 'Claude', maker: 'Anthropic', slug: 'anthropic', keyProvider: 'anthropic'),
  FrontierPreset(family: 'Gemini', maker: 'Google', slug: 'google', keyProvider: 'google'),
  FrontierPreset(family: 'GPT', maker: 'OpenAI', slug: 'openai', keyProvider: 'openai'),
  FrontierPreset(family: 'Muse', maker: 'Meta', slug: 'meta'),
  FrontierPreset(family: 'Mistral', maker: 'Mistral', slug: 'mistralai', keyProvider: 'mistral'),
  FrontierPreset(family: 'Other'),
];

/// Opens the **Add a Frontier Model** dialog. The state is looked up once:
/// the page that opened the dialog is gone once the model is added.
Future<void> showAddFrontierModel(BuildContext context) {
  final state = AppScope.of(context);
  return showDialog<void>(
    context: context,
    builder: (_) => AppScope(state: state, child: const AddFrontierModelDialog()),
  );
}

/// `1M`, `128K`: a context length in tokens.
String _tokens(int n) =>
    n >= 1000000 ? '${(n / 1000000).toStringAsFixed(n % 1000000 == 0 ? 0 : 1)}M' : '${(n / 1000).round()}K';

/// `$4`, `$0.07`: a price per million tokens.
/// What the catalog says about [m], in one line.
String openRouterFacts(OpenRouterModel m) => [
  if (m.contextLength case final c?) '${_tokens(c)} tokens of context',
  if ((m.promptPrice, m.completionPrice) case (final i?, final o?))
    '${perMillionTokens(i)} in, ${perMillionTokens(o)} out per 1M tokens',
].join(' · ');

/// Onboards one frontier model: pick its provider and Alembra lists that
/// provider's models from OpenRouter's catalog, newest first, with the newest
/// chosen; choose whether its responses may be training data; add it.
class AddFrontierModelDialog extends StatefulWidget {
  const AddFrontierModelDialog({super.key});

  @override
  State<AddFrontierModelDialog> createState() => _AddFrontierModelDialogState();
}

class _AddFrontierModelDialogState extends State<AddFrontierModelDialog> {
  var _preset = frontierPresets.first;
  final _name = TextEditingController();
  final _modelId = TextEditingController();
  final _idFocus = FocusNode();
  final _confirmFocus = FocusNode();
  var _governance = Governance.ragOnly;

  /// OpenRouter's catalog, once loaded; [_failed] when it could not be.
  List<OpenRouterModel>? _catalog;
  bool _failed = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AppScope.of(context).refreshProviderKeys();
    _load();
  }

  /// Asks how the model named now would be reached.
  void _askRoute() {
    final id = _modelId.text.trim();
    if (id.contains('/')) AppScope.of(context).hostedRouteFor(id);
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final all = await AppScope.of(context).services.openRouter.models();
      if (!mounted) return;
      setState(() => _catalog = all);
      _choose(_preset);
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
      _focusAfterBuild(_idFocus);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _modelId.dispose();
    _idFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  /// The chosen provider's frontier models in the catalog, newest first.
  List<OpenRouterModel> get _listed => switch ((_catalog, _preset.slug)) {
    (final all?, final slug?) => openRouterModelsOf(all, slug, openWeight: false),
    _ => const [],
  };

  OpenRouterModel? get _selected => _listed.where((m) => m.id == _modelId.text.trim()).firstOrNull;

  /// Chooses [p], with its newest model, so Add model is all that is left.
  void _choose(FrontierPreset p) {
    setState(() => _preset = p);
    final newest = _listed.firstOrNull;
    _pick(newest);
    _focusAfterBuild(newest == null ? _idFocus : _confirmFocus);
  }

  /// Focuses [node] once the frame is built: Add model can take the focus
  /// only once it is enabled.
  void _focusAfterBuild(FocusNode node) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) node.requestFocus();
  });

  void _pick(OpenRouterModel? m) {
    setState(() {
      _modelId.text = m?.id ?? '';
      _name.text = m?.shortName ?? '';
    });
    _askRoute();
  }

  /// The maker of the model named now, as the Library shows it.
  String get _maker {
    final id = _modelId.text.trim();
    return _preset.maker ??
        _catalog?.where((m) => m.id == id).firstOrNull?.maker ??
        (id.contains('/') ? id.split('/').first : 'OpenRouter');
  }

  String get _displayName => _name.text.trim().isEmpty ? _modelId.text.trim() : _name.text.trim();

  /// The model already in the Library with this route and ID, if any.
  RosterModel? _existing(AppState state) {
    final id = _modelId.text.trim();
    return state.roster
        .where((m) => m.llmType == LlmType.frontierSaas && !m.openWeight && (m.providerModelId ?? m.name) == id)
        .firstOrNull;
  }

  void _add(AppState state) {
    final id = _modelId.text.trim();
    if (id.isEmpty || _existing(state) != null) return;
    final listed = _catalog?.where((m) => m.id == id).firstOrNull;
    state.addModel(
      _displayName,
      LlmType.frontierSaas,
      _maker,
      providerModelId: id,
      promptPrice: listed?.promptPrice,
      completionPrice: listed?.completionPrice,
      contextLength: listed?.contextLength,
      governance: _governance,
    );
    Navigator.of(context).pop();
  }

  Widget _catalogPicker(ThemeData theme) {
    final small = theme.textTheme.bodySmall;
    if (_preset.slug == null) return const SizedBox.shrink();
    if (_failed) {
      return Row(
        key: const Key('frontier-catalog-failed'),
        children: [
          Expanded(
            child: Text(
              "Couldn't reach OpenRouter for its list of models. Enter the Model ID yourself, or try again.",
              style: small,
            ),
          ),
          TextButton(key: const Key('frontier-catalog-retry'), onPressed: _load, child: const Text('Try again')),
        ],
      );
    }
    if (_catalog == null) {
      return Column(
        key: const Key('frontier-catalog-loading'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Loading the latest models from OpenRouter…', style: small),
          const SizedBox(height: 6),
          const LinearProgressIndicator(),
        ],
      );
    }
    final listed = _listed;
    if (listed.isEmpty) {
      return Text(
        'OpenRouter lists no ${_preset.maker} frontier models now. Enter the Model ID yourself.',
        key: const Key('frontier-catalog-empty'),
        style: small,
      );
    }
    final selected = _selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KeyedSubtree(
          key: const Key('frontier-openrouter-model'),
          child: DropdownButtonFormField<String>(
            // Shows the model the Model ID names, whichever way it was chosen.
            key: ValueKey('frontier-openrouter-model-${_preset.family}-${selected?.id}'),
            initialValue: selected?.id,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: '${_preset.maker} models on OpenRouter',
              helperText: 'Newest first. Another model? Enter its Model ID below.',
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final m in listed)
                DropdownMenuItem(
                  value: m.id,
                  child: Text(m.shortName, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (id) {
              _pick(listed.where((m) => m.id == id).firstOrNull);
              _confirmFocus.requestFocus();
            },
          ),
        ),
        if (selected != null && openRouterFacts(selected).isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(openRouterFacts(selected), key: const Key('frontier-model-facts'), style: small),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final existing = _existing(state);
    final ready = _modelId.text.trim().isNotEmpty && existing == null;
    return Dialog(
      key: const Key('add-frontier-dialog'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 800),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                children: [
                  Expanded(child: Text('Add a Frontier Model', style: theme.textTheme.titleMedium)),
                  const OpenQuestionBadge('Q5', tooltip: 'Frontier terms of service and training eligibility: Q5'),
                  IconButton(
                    key: const Key('add-frontier-close'),
                    tooltip: 'Close (Esc)',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('Pick a provider; Alembra suggests its newest model from OpenRouter.', style: small),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Section(
                      title: 'Model',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final p in frontierPresets)
                                Tooltip(
                                  message: p.maker == null
                                      ? "Another maker's model, through OpenRouter"
                                      : '${p.family}, from ${p.maker}',
                                  child: ChoiceChip(
                                    key: ValueKey('frontier-preset-${p.family}'),
                                    label: Text(p.family),
                                    selected: p == _preset,
                                    onSelected: (_) => _choose(p),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _catalogPicker(theme),
                          const SizedBox(height: 14),
                          TextField(
                            key: const Key('frontier-model-id'),
                            controller: _modelId,
                            focusNode: _idFocus,
                            decoration: InputDecoration(
                              labelText: 'Model ID',
                              hintText: 'provider/model',
                              helperText: _preset.slug == null
                                  ? "Another maker's model, by its ID on OpenRouter, such as x-ai/grok-5."
                                  : 'Its ID on OpenRouter, such as ${_preset.slug}/<model>.',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) {
                              setState(() {});
                              _askRoute();
                            },
                            onSubmitted: (_) => _add(state),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            key: const Key('frontier-display-name'),
                            controller: _name,
                            decoration: const InputDecoration(
                              labelText: 'Display name',
                              helperText: 'How Alembra shows it; the Model ID when empty.',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => _add(state),
                          ),
                          if (existing != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${existing.name} is already in your Library with this Model ID.',
                              key: const Key('frontier-already-added'),
                              style: small?.copyWith(color: theme.colorScheme.error),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Section(
                      title: "How it's reached",
                      child: _HowReached(preset: _preset, openRouterId: _modelId.text.trim(), onKeysChanged: _askRoute),
                    ),
                    Section(
                      title: 'Training',
                      child: TrainingDataToggle(
                        governance: _governance,
                        hosted: true,
                        onChanged: (g) => setState(() => _governance = g),
                      ),
                    ),
                    Text("You can change this later in the model's details, under BYOM Governance.", style: small),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: ready
                        ? 'Add ${_displayName.isEmpty ? 'it' : _displayName} to your Library (Enter)'
                        : existing != null
                        ? 'Already in your Library'
                        : 'Enter its Model ID first',
                    child: FilledButton.icon(
                      key: const Key('add-frontier-confirm'),
                      focusNode: _confirmFocus,
                      onPressed: ready ? () => _add(state) : null,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('Add model'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// How the model named in the dialog would be reached, and the keys that
/// change it (D124).
class _HowReached extends StatelessWidget {
  const _HowReached({required this.preset, required this.openRouterId, required this.onKeysChanged});

  final FrontierPreset preset;
  final String openRouterId;

  /// Asks again once Settings closes, where keys may have changed.
  final VoidCallback onKeysChanged;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final small = Theme.of(context).textTheme.bodySmall;
    final key = preset.keyProvider == null ? null : state.providerKey(preset.keyProvider!);
    final label = key?.label ?? preset.maker ?? 'its maker';
    final route = state.hostedRoutes[openRouterId];
    final text = switch (route) {
      _ when !openRouterId.contains('/') => 'Choose a model to see how it will be reached.',
      null when state.providerKeys.isEmpty =>
        'Start your Local Model Gateway to set keys: it reaches hosted models for you.',
      null => 'Finding how it will be reached…',
      HostedRoute(kind: HostedRouteKind.direct) =>
        'Directly, with your $label key, so your $label credits pay for its answers.',
      HostedRoute(kind: HostedRouteKind.openrouter, :final note?) => 'Through OpenRouter: $note.',
      HostedRoute(kind: HostedRouteKind.openrouter) when preset.keyProvider != null =>
        'Through OpenRouter. Add your $label key to reach it directly, so your $label credits pay for it.',
      HostedRoute(kind: HostedRouteKind.openrouter) => 'Through OpenRouter, with your OpenRouter key.',
      HostedRoute(:final reason) => reason ?? 'No key reaches it yet.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, key: const Key('frontier-route'), style: small),
        const SizedBox(height: 4),
        Text('Keys are kept only on your Local Model Gateway, never in Alembra or Firestore.', style: small),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            if (key != null && !key.isSet && key.keyUrl.isNotEmpty)
              TextButton.icon(
                key: const Key('frontier-get-key'),
                onPressed: () => urlOpener(key.keyUrl),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text('Get your ${key.label} key'),
              ),
            TextButton.icon(
              key: const Key('frontier-enter-key'),
              onPressed: () async {
                await showSettingsDialog(context);
                onKeysChanged();
              },
              icon: const Icon(Icons.key, size: 16),
              label: const Text('Set keys in Settings'),
            ),
          ],
        ),
      ],
    );
  }
}

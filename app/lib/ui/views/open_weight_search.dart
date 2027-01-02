import 'package:flutter/material.dart';

import '../../data/openrouter_catalog.dart';
import '../../domain/models.dart';
import '../../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/connect_openrouter_prompt.dart';
import 'add_frontier_model.dart' show openRouterFacts;

/// Finds an open-weight model in OpenRouter's catalog and adds it: a search
/// box; OpenRouter's use-case shortlists and orders, applied by OpenRouter;
/// and filters for what it reads and writes, the parameters and route it
/// supports, its context, price, maker and tier, applied here. Another model
/// can be added by its ID (docs/UX_Layout.md).
class OpenWeightSearch extends StatefulWidget {
  const OpenWeightSearch({super.key});

  @override
  State<OpenWeightSearch> createState() => _OpenWeightSearchState();
}

const _inputs = {'image': 'Images', 'audio': 'Audio', 'file': 'Files', 'video': 'Video'};
const _outputs = {
  'text': 'Text',
  'image': 'Images',
  'audio': 'Audio',
  'speech': 'Speech',
  'transcription': 'Transcription',
  'embeddings': 'Embeddings',
  'rerank': 'Rerank',
  'decisions': 'Decisions',
  'video': 'Video',
};
const _endpoints = {
  OpenRouterModel.chatEndpoint: 'Chat completions',
  '/api/v1/embeddings': 'Embeddings',
  '/api/v1/rerank': 'Rerank',
  '/api/v1/images': 'Images',
  '/api/v1/audio/speech': 'Audio speech',
  '/api/v1/audio/transcriptions': 'Audio transcriptions',
  '/api/v1/batches': 'Batches',
};
const _parameters = {
  'tools': 'Tool calling',
  'structured_outputs': 'Structured outputs',
  'reasoning': 'Reasoning',
  'temperature': 'Temperature',
};
const _contexts = {32768: '32K+', 131072: '128K+', 262144: '256K+', 1000000: '1M+'};
final _prices = <double, String>{0.0: 'Free', 0.5: r'Up to $0.50', 2.0: r'Up to $2', 10.0: r'Up to $10'};
const _variants = {
  'free': ':free, rate-limited at no cost',
  'batch': ':batch, discounted and asynchronous',
  'tee': ':tee, in a trusted execution environment',
};

/// The column of Add buttons at the left of the results, and its gap to them.
const _addWidth = 112.0;
const _addGap = 16.0;

/// How many results are shown at first, and added by Show more.
const _page = 25;

class _OpenWeightSearchState extends State<OpenWeightSearch> {
  final _text = TextEditingController();
  final _manualId = TextEditingController();
  String? _category;
  String _sort = 'most-popular';
  var _filter = const OpenRouterFilter();
  List<OpenRouterModel>? _results;
  bool _failed = false;
  int _shown = _page;

  /// The last query asked, so an older answer arriving late is ignored.
  int _asked = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked == 0) _fetch();
  }

  @override
  void dispose() {
    _text.dispose();
    _manualId.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final asked = ++_asked;
    setState(() {
      _failed = false;
      _results = null;
    });
    try {
      final list = await AppScope.of(context).services.openRouter.models(category: _category, sort: _sort);
      if (mounted && asked == _asked) setState(() => _results = list);
    } catch (_) {
      if (mounted && asked == _asked) setState(() => _failed = true);
    }
  }

  void _set(OpenRouterFilter f) => setState(() {
    _filter = f;
    _shown = _page;
  });

  void _clear() {
    _text.clear();
    final refetch = _category != null || _sort != 'most-popular';
    setState(() {
      _filter = const OpenRouterFilter();
      _category = null;
      _sort = 'most-popular';
      _shown = _page;
    });
    if (refetch) _fetch();
  }

  bool get _filtered =>
      _text.text.isNotEmpty ||
      _category != null ||
      _sort != 'most-popular' ||
      _filter.inputs.isNotEmpty ||
      _filter.output != 'text' ||
      _filter.parameters.isNotEmpty ||
      _filter.endpoint != OpenRouterModel.chatEndpoint ||
      _filter.minContext != null ||
      _filter.maxPrice != null ||
      _filter.maker != null ||
      _filter.variants.isNotEmpty;

  RosterModel? _inLibrary(AppState state, String id) => state.roster
      .where((m) => m.llmType == LlmType.frontierSaas && m.openWeight && (m.providerModelId ?? m.name) == id)
      .firstOrNull;

  void _add(
    AppState state, {
    required String id,
    required String name,
    required String maker,
    OpenRouterModel? listed,
  }) {
    if (id.isEmpty || _inLibrary(state, id) != null) return;
    state.addModel(
      name,
      LlmType.frontierSaas,
      maker,
      providerModelId: id,
      openWeight: true,
      promptPrice: listed?.promptPrice,
      completionPrice: listed?.completionPrice,
      contextLength: listed?.contextLength,
    );
  }

  void _addManual(AppState state) {
    final id = _manualId.text.trim();
    if (!id.contains('/')) return;
    final known = _results?.where((m) => m.id == id).firstOrNull;
    _add(state, id: id, name: known?.shortName ?? id, maker: known?.maker ?? id.split('/').first, listed: known);
  }

  Widget _dropdown<T>({
    required String key,
    required String label,
    required T value,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
    double width = 200,
    String? tooltip,
  }) => SizedBox(
    width: width,
    child: Tooltip(
      message: tooltip ?? label,
      child: DropdownButtonFormField<T>(
        key: Key(key),
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        items: [
          for (final e in options.entries)
            DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => onChanged(v as T),
      ),
    ),
  );

  Widget _chips(String label, Map<String, String> options, Set<String> selected, ValueChanged<Set<String>> onChanged) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(width: 74, child: Text(label, style: theme.textTheme.labelMedium)),
          for (final e in options.entries)
            FilterChip(
              key: Key('ow-chip-${e.key}'),
              label: Text(e.value.split(',').first),
              tooltip: e.value,
              selected: selected.contains(e.key),
              onSelected: (on) => onChanged(on ? {...selected, e.key} : ({...selected}..remove(e.key))),
            ),
        ],
      ),
    );
  }

  Widget _result(AppState state, OpenRouterModel m) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final existing = _inLibrary(state, m.id);
    final capabilities = [
      for (final e in _parameters.entries)
        if (e.key != 'temperature' && m.supportedParameters.contains(e.key)) e.value,
      for (final e in _inputs.entries)
        if (m.inputModalities.contains(e.key)) 'Reads ${e.value.toLowerCase()}',
      if (!m.textOnly) 'Writes ${m.outputModalities.join(', ')}',
    ];
    return ListTile(
      key: ValueKey('ow-result-${m.id}'),
      contentPadding: EdgeInsets.zero,
      // One width for Add and Added, so every model's text lines up.
      horizontalTitleGap: _addGap,
      // A compact theme would narrow the gap, and the count above would not line up.
      visualDensity: VisualDensity(vertical: theme.visualDensity.vertical),
      titleAlignment: ListTileTitleAlignment.center,
      leading: SizedBox(
        width: _addWidth,
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: Tooltip(
            message: existing != null
                ? 'Already in your Library as ${existing.name}'
                : !m.chat
                ? 'Alembra consults chat models that answer in text'
                : 'Add ${m.shortName} to your Library',
            child: OutlinedButton.icon(
              key: ValueKey('ow-add-${m.id}'),
              onPressed: existing == null && m.chat
                  ? () => _add(state, id: m.id, name: m.shortName, maker: m.maker, listed: m)
                  : null,
              icon: Icon(existing == null ? Icons.add : Icons.check, size: 16),
              label: Text(existing == null ? 'Add' : 'Added'),
            ),
          ),
        ),
      ),
      title: Text(m.shortName),
      subtitle: Text(
        [
          '${m.id} · ${m.maker}',
          if (openRouterFacts(m).isNotEmpty) openRouterFacts(m),
          if (capabilities.isNotEmpty) capabilities.join(' · '),
        ].join('\n'),
        style: small,
      ),
      isThreeLine: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final all = _results;
    final open = all?.where((m) => m.openWeight && !m.isAlias).toList() ?? const <OpenRouterModel>[];
    final makers = {for (final m in open) m.maker}.toList()..sort();
    final matches = [
      for (final m in open)
        if (_filter.matches(m)) m,
    ];
    return Section(
      title: 'Find an Open-weight Model',
      trailing: const OpenQuestionBadge('Q5', tooltip: 'Frontier terms of service and training eligibility: Q5'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ConnectOpenRouterPrompt(),
          TextField(
            key: const Key('ow-search'),
            controller: _text,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Search by name, ID or description, such as qwen coder',
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: _text.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear the search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _text.clear();
                        _set(_filter.copyWith(text: ''));
                      },
                    ),
            ),
            onChanged: (v) => _set(_filter.copyWith(text: v)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            children: [
              _dropdown<String?>(
                key: 'ow-category',
                label: 'Use case',
                tooltip: "OpenRouter's top 20 models for a use case, by the past week's token usage",
                value: _category,
                options: {null: 'Any', ...openRouterCategories},
                onChanged: (v) {
                  setState(() => _category = v);
                  _fetch();
                },
              ),
              _dropdown<String>(
                key: 'ow-sort',
                label: 'Sort by',
                width: 250,
                tooltip: 'Ordered by OpenRouter, including its benchmark scores',
                value: _sort,
                options: openRouterSorts,
                onChanged: (v) {
                  setState(() => _sort = v);
                  _fetch();
                },
              ),
              _dropdown<String?>(
                key: 'ow-maker',
                label: 'Maker',
                value: makers.contains(_filter.maker) ? _filter.maker : null,
                options: {null: 'Any', for (final k in makers) k: k},
                onChanged: (v) => _set(_filter.copyWith(maker: () => v)),
              ),
              _dropdown<int?>(
                key: 'ow-context',
                label: 'Context',
                width: 140,
                tooltip: 'The least context window, in tokens',
                value: _filter.minContext,
                options: {null: 'Any', ..._contexts},
                onChanged: (v) => _set(_filter.copyWith(minContext: () => v)),
              ),
              _dropdown<double?>(
                key: 'ow-price',
                label: 'Price per 1M input tokens',
                tooltip: 'The most it may cost per million input tokens; Free includes the :free tier',
                value: _filter.maxPrice,
                options: {null: 'Any', ..._prices},
                onChanged: (v) => _set(
                  _filter.copyWith(
                    maxPrice: () => v,
                    variants: v == 0 ? {..._filter.variants, 'free'} : _filter.variants,
                  ),
                ),
              ),
              _dropdown<String?>(
                key: 'ow-output',
                label: 'Output',
                width: 160,
                value: _filter.output,
                options: {null: 'Any', ..._outputs},
                onChanged: (v) => _set(_filter.copyWith(output: () => v)),
              ),
              _dropdown<String?>(
                key: 'ow-endpoint',
                label: 'API endpoint',
                value: _filter.endpoint,
                options: {null: 'Any', ..._endpoints},
                onChanged: (v) => _set(_filter.copyWith(endpoint: () => v)),
              ),
            ],
          ),
          // Clear filters sits beside the chips, where the filters are, once
          // any is set.
          Row(
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _chips('Reads', _inputs, _filter.inputs, (s) => _set(_filter.copyWith(inputs: s))),
                    _chips('Supports', _parameters, _filter.parameters, (s) => _set(_filter.copyWith(parameters: s))),
                    _chips('Tiers', _variants, _filter.variants, (s) => _set(_filter.copyWith(variants: s))),
                  ],
                ),
              ),
              if (_filtered) ...[
                const SizedBox(width: 56),
                Tooltip(
                  message: 'Clears the search text, use case, order and every filter',
                  child: OutlinedButton.icon(
                    key: const Key('ow-clear'),
                    onPressed: _clear,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text('Clear filters'),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (_failed)
            Row(
              key: const Key('ow-failed'),
              children: [
                Expanded(
                  child: Text(
                    "Couldn't reach OpenRouter for its list of models. Enter a Model ID below, or try again.",
                    style: small,
                  ),
                ),
                TextButton(key: const Key('ow-retry'), onPressed: _fetch, child: const Text('Try again')),
              ],
            )
          else if (all == null)
            Column(
              key: const Key('ow-loading'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Searching OpenRouter…', style: small),
                const SizedBox(height: 6),
                const LinearProgressIndicator(),
              ],
            )
          else ...[
            Padding(
              // Above the models' text, past the Add buttons.
              padding: EdgeInsetsDirectional.only(start: matches.isEmpty ? 0 : _addWidth + _addGap),
              child: Text(
                [
                  '${matches.length} of ${open.length} open-weight models',
                  if (_category != null)
                    "from OpenRouter's top 20 for ${openRouterCategories[_category]} by the past week's usage",
                ].join(' '),
                key: const Key('ow-count'),
                style: small,
              ),
            ),
            if (matches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No open-weight model matches. Loosen a filter, or clear them.', style: small),
              )
            else
              for (final m in matches.take(_shown)) _result(state, m),
            if (matches.length > _shown)
              TextButton(
                key: const Key('ow-more'),
                onPressed: () => setState(() => _shown += _page),
                child: Text('Show ${(matches.length - _shown).clamp(0, _page)} more'),
              ),
          ],
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('ow-manual-id'),
                  controller: _manualId,
                  decoration: const InputDecoration(
                    labelText: 'Another model? Its Model ID',
                    hintText: 'maker/model, such as deepseek/deepseek-r1',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _addManual(state),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('add-open-weight'),
                onPressed: _manualId.text.trim().contains('/') && _inLibrary(state, _manualId.text.trim()) == null
                    ? () => _addManual(state)
                    : null,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Add model'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Open-weight models are reached through OpenRouter, with the key kept by your Local Model Gateway. '
            "Answers from new OpenRouter Models are not used for training until you allow it in the model's BYOM "
            'Governance.',
            style: small,
          ),
        ],
      ),
    );
  }
}

/// Sample data for the UX review build. All names and content are fictional.
library;

import '../../domain/consultation.dart';
import '../../domain/models.dart';
import 'mock_on_device.dart';

final _now = DateTime(2026, 12, 17, 9, 30);

/// What the mock Gateway's connection check reports; every other model is online.
const mockHealth = {
  'openai-gpt': HealthStatus.unreachable,
  'team-llm': HealthStatus.unreachable,
  'llama-8b': HealthStatus.offline,
};

/// The sample Model Library covers every combination of connection, Model
/// Roster (checked in the Roster column), and Active Roster (selected in the
/// Model Roster):
///
/// | Model                    | Connection  | In the bar | Selected |
/// | Claude, Qwen, Personal   | online      | yes        | yes      |
/// | Gemini                   | online      | yes        | no       |
/// | GPT                      | unreachable | yes        | yes      |
/// | Acme Shared LLM          | unreachable | yes        | no       |
/// | Gemma 3 12B              | online      | no         | no       |
/// | Llama 4 8B               | offline     | no (cannot be checked) | no |
///
/// Training (D36): Alembra Personal v7 continuous; Gemma 3 12B (On Device)
/// batch, nightly; Acme Shared LLM batch, weekly; Qwen3 Coder and Llama 4 8B
/// are plain On Device models, not training.
/// The ids of the sample OpenRouter Models, which only the public preview
/// and the tests keep (`ReviewSampleData.useRealData`).
final sampleOpenRouterModelIds = {
  for (final m in mockRoster())
    if (m.llmType == LlmType.frontierSaas) m.id,
};

List<RosterModel> mockRoster() => [
  RosterModel(
    id: 'qwen-coder',
    name: 'Qwen3 Coder 30B',
    provider: 'Ollama',
    llmType: LlmType.onDevice,
    quantization: 'Q4_K_M',
    vramGb: 18.6,
    contextWindow: 32768,
    inRosterBar: true,
    active: true,
    source: ModelSource.huggingFace,
    providerModelId: 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M',
    fileSizeBytes: 18556688736,
    license: 'apache-2.0',
    deviceId: mockDeviceId,
    deviceName: mockDeviceName,
  ),
  RosterModel(
    id: 'alembra-personal',
    name: 'Alembra Personal v7',
    provider: 'Personal Knowledge Cloud (llama-server on Google Cloud)',
    llmType: LlmType.personalKnowledgeCloud,
    inRosterBar: true,
    active: true,
    systemPrompt: 'You are my personal assistant, trained on my Refinements.',
    trainingMode: TrainingMode.continuous,
    lastTrainingRun: TrainingRun(
      at: DateTime(2026, 12, 27, 2),
      oldestTurnAt: DateTime(2026, 12, 20, 9, 14),
      newestTurnAt: DateTime(2026, 12, 26, 18, 42),
    ),
  ),
  RosterModel(
    id: 'gemma-12b',
    name: 'Gemma 3 12B',
    provider: 'Ollama',
    llmType: LlmType.onDevice,
    quantization: 'Q5_K_M',
    vramGb: 9.8,
    trainingMode: TrainingMode.periodic,
    source: ModelSource.huggingFace,
    providerModelId: 'hf.co/bartowski/google_gemma-3-12b-it-GGUF:Q5_K_M',
    fileSizeBytes: 8445000000,
    license: 'gemma',
    keepAlive: '30m',
    deviceId: mockDeviceId,
    deviceName: mockDeviceName,
  ),
  RosterModel(
    id: 'llama-8b',
    name: 'Llama 4 8B',
    provider: 'Ollama',
    llmType: LlmType.onDevice,
    quantization: 'Q4_K_M',
    vramGb: 5.6,
    source: ModelSource.ollamaCatalog,
    providerModelId: 'llama4:8b',
    fileSizeBytes: 4920000000,
    license: 'llama4',
    deviceId: mockDeviceId,
    deviceName: mockDeviceName,
  ),
  // Installed on the user's laptop: not on this device (D42).
  RosterModel(
    id: 'mistral-small',
    name: 'Mistral Small 3.2 24B',
    provider: 'Ollama',
    llmType: LlmType.onDevice,
    quantization: 'Q4_K_M',
    vramGb: 14.4,
    contextWindow: 32768,
    source: ModelSource.huggingFace,
    providerModelId: 'hf.co/unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF:Q4_K_M',
    fileSizeBytes: 14400000000,
    license: 'apache-2.0',
    deviceId: mockLaptopId,
    deviceName: mockLaptopName,
  ),
  RosterModel(
    id: 'claude',
    name: 'Claude',
    provider: 'Anthropic via LiteLLM',
    llmType: LlmType.frontierSaas,
    governance: Governance.ragOnly,
    contextWindow: 200000,
    inRosterBar: true,
    active: true,
    costPer1kTokens: 0.015,
  ),
  RosterModel(
    id: 'gemini',
    name: 'Gemini',
    provider: 'Google via LiteLLM',
    llmType: LlmType.frontierSaas,
    governance: Governance.ragOnly,
    contextWindow: 1000000,
    inRosterBar: true,
    costPer1kTokens: 0.010,
  ),
  RosterModel(
    id: 'openai-gpt',
    name: 'GPT',
    provider: 'OpenAI via LiteLLM',
    llmType: LlmType.frontierSaas,
    governance: Governance.ragOnly,
    contextWindow: 128000,
    inRosterBar: true,
    active: true,
    costPer1kTokens: 0.012,
  ),
  RosterModel(
    id: 'meta-muse',
    name: 'Muse',
    provider: 'Meta via LiteLLM',
    llmType: LlmType.frontierSaas,
    governance: Governance.ragOnly,
    contextWindow: 256000,
    inRosterBar: true,
    costPer1kTokens: 0.004,
  ),
  RosterModel(
    id: 'team-llm',
    name: 'Acme Shared LLM 2026.12',
    provider: 'Acme Shared Knowledge Cloud (vLLM)',
    llmType: LlmType.sharedKnowledgeCloud,
    contextWindow: 32768,
    inRosterBar: true,
    trainingMode: TrainingMode.periodic,
    // Weekly on Sunday at 3:00 AM.
    trainingSchedule: RecurrenceRule(start: DateTime(2027, 1, 3, 3), unit: RepeatUnit.week),
  ),
];

const _responses = <String, String>{
  'qwen-coder':
      'Here is a focused approach. First, isolate the repository interface so the UI never talks to storage directly. '
      'Second, add a mock implementation for review builds. Third, wire the real Gateway client behind the same '
      'interface once the backend exists. This keeps the web and desktop builds identical and makes testing trivial.',
  'alembra-personal':
      'Based on how you usually decide these things: keep it simple, ship the interface first, and defer the backend. '
      'You have preferred small, reviewable steps in past consultations, so I would split this into three pull '
      'requests: interfaces, mocks, then the Gateway client.',
  'gemma-12b':
      'A good pattern is the repository pattern. Define abstract classes, implement them twice (mock and real), and '
      'inject the right one at startup. Flutter does not need a heavy dependency injection framework for this.',
  'claude':
      'I would separate this into three layers. The domain layer holds plain models with no Flutter imports. The data '
      'layer defines interfaces and their implementations. The UI layer depends only on interfaces. The main '
      'trade-off is a little more boilerplate up front in exchange for a client that runs unchanged against a '
      'local backend or a Knowledge Cloud in your own cloud account.',
  'gemini':
      'Consider these options: (1) a repository per aggregate, (2) a single facade service, or (3) a command bus. For '
      'an app of this size, option 1 is the clearest. It also maps well onto your Gateway API, where each '
      'repository corresponds to one group of endpoints.',
  'openai-gpt':
      'Use the repository pattern with constructor injection. Keep mocks in a separate folder so they can be excluded '
      'from production builds, and add widget tests that run against the mocks.',
  'meta-muse':
      'Start with the interfaces and a mock for each, so the whole UI can be built and tested before any backend '
      'exists. Then swap in real implementations one at a time behind the same interfaces, and keep the mocks for '
      'tests and the public preview.',
  'team-llm':
      'Following our team standard: interfaces in lib/data, mocks under lib/data/mock, and one ChangeNotifier per '
      'feature. Document each interface with the Gateway endpoint it will call.',
};

String mockResponseFor(RosterModel model, String prompt) =>
    _responses[model.id] ?? 'This is a mock response from ${model.name}.';

/// The mock Distillation Model's Turn Distillation of [responses], keyed by
/// blind label, in the Output Contract's sections (O1–O7, D68). It names
/// responses only by label, so it is safe in Blind Mode.
String mockSummaryFor(String prompt, Map<String, String> responses) {
  if (responses.isEmpty) return 'No responses to analyze yet.';
  String firstSentence(String t) {
    final end = t.indexOf('. ');
    return end < 0 ? t : t.substring(0, end + 1);
  }

  int words(String t) => t.trim().isEmpty ? 0 : t.trim().split(RegExp(r'\s+')).length;
  final labels = responses.keys.toList();
  final n = labels.length;
  final longest = responses.entries.reduce((a, b) => words(b.value) > words(a.value) ? b : a).key;
  return [
    '<!-- O1 -->\n## Scope and Caveats',
    '- **What the prompt asks:** ${prompt.length > 120 ? '${prompt.substring(0, 120)}…' : prompt}\n'
        '- **Responses audited:** $n (${labels.map((l) => 'Response $l').join(', ')}); 0 failed\n'
        '- **Verification mode:** Self-Contained\n'
        '- **Material caveats:** Sample Distillation: the sample Gateway does not read the responses closely.',
    '<!-- O2 -->\n## Agreements',
    '| # | Claim or recommendation | Responses aligned | Strength | Correlated blind spot risk | Notes |\n'
        '| :--- | :--- | :--- | :--- | :--- | :--- |\n'
        '| A1 | The broad approach | ${labels.join(', ')} ($n/$n) | ${n == 1 ? 'Unanimous' : 'Strong'} | Medium | '
        'They differ in detail and emphasis. |',
    '<!-- O3 -->\n## Disagreements',
    'No material disagreements.',
    '<!-- O4 -->\n## Audit of Each Response',
    for (final e in responses.entries)
      '### Response ${e.key}\n'
          '- **Bias:** None found\n- **Misinformation:** None found\n- **Hallucination:** None found\n'
          '- **Other issues:** None found\n'
          '- **Contributions carried into the Distilled Response:** ${firstSentence(e.value)} (${words(e.value)} words)',
    '<!-- O5 -->\n## Verification Gaps',
    'None.',
    '<!-- O6 -->\n## Distilled Response',
    '${firstSentence(responses[longest]!)} Build on these elements, or write your own answer, in the Refinement tab: '
        'your Refinement becomes training material in place of this Distillation.',
    '<!-- O7 -->\n## Telemetry',
    '```yaml\nschema_version: "1.0"\nverification_mode: self_contained\nresponses_audited: $n\nresponses_failed: 0\n'
        'overall_confidence: medium\n```',
  ].join('\n\n');
}

/// Sample Refinements: turn id to the user's own answer.
final _refinements = <String, String>{
  't1':
      'I would separate this into three layers. The domain layer holds plain models with no Flutter imports. The data '
      'layer defines repository interfaces, with a mock implementation for review builds and a Gateway '
      'implementation later. The UI layer depends only on those interfaces. Ship it as three small pull '
      'requests: interfaces, mocks, then the Gateway client.',
  't3':
      'Outline: 1. Where we are (revenue, utilization, pipeline). 2. What changed this quarter. 3. Three priorities for '
      'next quarter, each with an owner and a measure. 4. Risks and what we will do about them. 5. Decisions '
      'needed from the partners.',
};

List<Conversation> mockConversations() {
  final roster = {for (final m in mockRoster()) m.id: m};
  ModelResponse done(String modelId, String label) => ModelResponse(modelId: modelId, blindLabel: label)
    ..provenance = ResponseProvenance.of(roster[modelId]!)
    ..text = _responses[modelId]!
    ..status = ResponseStatus.done
    ..tokens = _responses[modelId]!.split(' ').length
    ..latency = Duration(milliseconds: 600 + label.codeUnitAt(0) * 9)
    // Sample text, never training material (Consultation K10).
    ..sample = true;

  final conversations = [
    Conversation(
      id: 'c1',
      createdAt: _now.subtract(const Duration(hours: 2)),
      title: 'Structuring the Flutter data layer',
      turns: [
        Turn(
          id: 't1',
          prompt: 'How should I structure the data layer of a Flutter app that must run on desktop and web?',
          createdAt: _now.subtract(const Duration(hours: 2)),
          responses: [done('qwen-coder', 'A'), done('alembra-personal', 'B'), done('claude', 'C'), done('gemini', 'D')],
        ),
        Turn(
          id: 't2',
          prompt: 'Which of those approaches is easiest to test?',
          createdAt: _now.subtract(const Duration(hours: 1, minutes: 50)),
          responses: [done('qwen-coder', 'A'), done('claude', 'B'), done('gemini', 'C')],
        ),
      ],
    ),
    Conversation(
      id: 'c2',
      createdAt: _now.subtract(const Duration(days: 1)),
      title: 'Quarterly strategy memo outline',
      turns: [
        Turn(
          id: 't3',
          prompt: 'Draft an outline for a quarterly strategy memo for a 30-person consultancy.',
          createdAt: _now.subtract(const Duration(days: 1)),
          responses: [done('alembra-personal', 'A'), done('claude', 'B'), done('gemini', 'C')],
        ),
      ],
    ),
    Conversation(
      id: 'c3',
      createdAt: _now.subtract(const Duration(days: 3)),
      title: 'Explain DPO to an executive',
      turns: [
        Turn(
          id: 't4',
          prompt: 'Explain Direct Preference Optimization to a non-technical executive in three sentences.',
          createdAt: _now.subtract(const Duration(days: 3)),
          responses: [done('gemma-12b', 'A'), done('claude', 'B')],
        ),
      ],
    ),
  ];
  for (final c in conversations) {
    for (final t in c.turns) {
      t.summary = mockSummaryFor(t.prompt, {for (final r in t.responses) r.blindLabel: r.text});
      t.summaryStatus = ResponseStatus.done;
      t.summaryModelId = 'alembra-personal';
      t.summaryGovernance = Governance.trainingEligible;
      t.summaryTemplateVersion = '1.0';
      if (_refinements[t.id] case final text?) {
        t.addRefinementVersion(text, savedAt: t.createdAt.add(const Duration(minutes: 4)));
      }
    }
    final last = c.turns.last;
    c.updatedAt = last.refinement?.savedAt ?? last.createdAt;
  }
  return conversations;
}

List<PreferencePair> mockPairs() {
  final pairs = <PreferencePair>[];
  var n = 0;
  for (final c in mockConversations()) {
    for (final t in c.turns) {
      // A saved Refinement, else the Distillation, is training material (D81).
      for (final p in preferencePairsFor(t)) {
        n++;
        p
          ..status = n % 4 == 0 ? PairStatus.excluded : (n % 3 == 0 ? PairStatus.pending : PairStatus.approved)
          ..tags.add(n.isEven ? 'architecture' : 'writing');
        pairs.add(p);
      }
    }
  }
  return pairs;
}

List<Checkpoint> mockCheckpoints() => [
  Checkpoint(
    version: 'v7',
    baseModel: 'Qwen3 8B',
    createdAt: _now.subtract(const Duration(days: 1)),
    pairCount: 1240,
    evalScore: 0.71,
    passedGate: true,
    active: true,
  ),
  Checkpoint(
    version: 'v6',
    baseModel: 'Qwen3 8B',
    createdAt: _now.subtract(const Duration(days: 4)),
    pairCount: 990,
    evalScore: 0.66,
    passedGate: true,
  ),
  Checkpoint(
    version: 'v5-rejected',
    baseModel: 'Qwen3 8B',
    createdAt: _now.subtract(const Duration(days: 6)),
    pairCount: 870,
    evalScore: 0.52,
    passedGate: false,
  ),
  Checkpoint(
    version: 'v4',
    baseModel: 'Llama 3.1 8B',
    createdAt: _now.subtract(const Duration(days: 12)),
    pairCount: 740,
    evalScore: 0.61,
    passedGate: true,
  ),
];

List<MemorySource> mockMemorySources() => [
  MemorySource(
    id: 'm1',
    name: 'Roster Consultations',
    kind: MemorySourceKind.consultations,
    items: 3412,
    lastIndexed: _now.subtract(const Duration(minutes: 5)),
  ),
  MemorySource(
    id: 'm2',
    name: 'Gemini Takeout (2025)',
    kind: MemorySourceKind.geminiTakeout,
    items: 1870,
    lastIndexed: _now.subtract(const Duration(days: 20)),
  ),
  MemorySource(
    id: 'm3',
    name: 'Claude export',
    kind: MemorySourceKind.claudeExport,
    items: 960,
    lastIndexed: _now.subtract(const Duration(days: 20)),
  ),
  MemorySource(
    id: 'm4',
    name: 'Project documents',
    kind: MemorySourceKind.documents,
    items: 214,
    lastIndexed: _now.subtract(const Duration(days: 2)),
    enabled: false,
  ),
];

List<BaseModelRelease> mockBaseModelFeed() => [
  BaseModelRelease(
    name: 'Qwen4 14B',
    parameters: '14B',
    vramGb: 21.5,
    released: _now.subtract(const Duration(days: 2)),
  ),
  BaseModelRelease(
    name: 'Gemma 4 12B',
    parameters: '12B',
    vramGb: 19.0,
    released: _now.subtract(const Duration(days: 9)),
  ),
  BaseModelRelease(
    name: 'Llama 4 8B',
    parameters: '8B',
    vramGb: 14.2,
    released: _now.subtract(const Duration(days: 30)),
  ),
];

List<StewardItem> mockStewardQueue() => [
  StewardItem(
    id: 's1',
    submitter: 'J. Rivera',
    role: 'Principal',
    prompt: 'Summarize the risks in the Northwind Logistics migration plan.',
    refinement:
        'The main risks for Northwind Logistics are the cut-over weekend, data quality in the legacy ERP, '
        'and the dependency on Dana Lee approving the vendor contract by March.',
    redactions: ['Northwind Logistics', 'Dana Lee'],
  ),
  StewardItem(
    id: 's2',
    submitter: 'P. Chen',
    role: 'Associate',
    prompt: 'Write a status update template for weekly client reports.',
    refinement:
        'Status: green, amber, or red. Highlights: three bullets. Risks: owner and date for each. '
        'Next steps: what happens before the next report.',
    redactions: [],
  ),
  StewardItem(
    id: 's3',
    submitter: 'A. Okafor',
    role: 'Senior Consultant',
    prompt: 'Draft an email to Contoso about the delayed deliverable.',
    refinement:
        'Hi team at Contoso, the analysis deliverable will move to Friday, 14 March, because the source '
        'data arrived late. Call me at 555-0142 if this affects your board meeting.',
    redactions: ['Contoso', '555-0142'],
  ),
];

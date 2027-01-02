/// A mock Local Model Gateway for the UX review build: a Linux workstation with an
/// RTX 4090, Ollama holding four models (one of them not in the Model
/// Library), and a small Hugging Face catalog.
library;

import 'dart:convert';
import '../../domain/models.dart';
import '../../version.dart';
import '../repositories.dart';

/// The sample machine: the device id stored on its On Device models (G2).
const mockDeviceId = 'dev-7f3a';
const mockDeviceName = 'workstation';

/// The user's other machine, which holds one sample model (D42).
const mockLaptopId = 'dev-2b91';
const mockLaptopName = 'laptop';

/// The sample machines, whose On Device models a real device does not keep.
const sampleDeviceIds = {mockDeviceId, mockLaptopId};

const _gb = 1000 * 1000 * 1000;

/// Bytes per parameter of each GGUF quantization, near what common repositories ship.
const _bytesPerParam = {'IQ4_XS': 0.55, 'Q4_K_M': 0.60, 'Q5_K_M': 0.71, 'Q6_K': 0.82, 'Q8_0': 1.06};

/// Hugging Face splits files larger than this into parts.
const _splitAboveBytes = 50 * _gb;

class _Repo {
  const _Repo(this.model, this.billions);

  final HfModel model;
  final double billions;
}

final _catalog = [
  _Repo(
    HfModel(
      repoId: 'unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF',
      downloads: 412000,
      lastModified: DateTime(2026, 11, 28),
      license: 'apache-2.0',
      specialty: 'Coding',
    ),
    30.5,
  ),
  _Repo(
    HfModel(
      repoId: 'bartowski/google_gemma-3-12b-it-GGUF',
      downloads: 298000,
      lastModified: DateTime(2026, 10, 3),
      license: 'gemma',
      specialty: 'General chat and images',
    ),
    11.8,
  ),
  _Repo(
    HfModel(
      repoId: 'unsloth/phi-4-GGUF',
      downloads: 187000,
      lastModified: DateTime(2026, 9, 14),
      license: 'mit',
      specialty: 'Reasoning',
    ),
    14.7,
  ),
  _Repo(
    HfModel(
      repoId: 'bartowski/Meta-Llama-3.1-8B-Instruct-GGUF',
      downloads: 655000,
      lastModified: DateTime(2026, 6, 20),
      license: 'llama3.1',
      specialty: 'Fast general chat',
    ),
    8.0,
  ),
  _Repo(
    HfModel(
      repoId: 'unsloth/Mistral-Small-3.2-24B-Instruct-2506-GGUF',
      downloads: 143000,
      lastModified: DateTime(2026, 8, 2),
      license: 'apache-2.0',
      specialty: 'Long documents',
    ),
    24.0,
  ),
  // Search results only.
  _Repo(
    HfModel(
      repoId: 'bartowski/Llama-3.3-70B-Instruct-GGUF',
      downloads: 221000,
      lastModified: DateTime(2026, 5, 11),
      license: 'llama3.3',
    ),
    70.6,
  ),
  _Repo(
    HfModel(
      repoId: 'unsloth/DeepSeek-R1-Distill-Qwen-14B-GGUF',
      downloads: 176000,
      lastModified: DateTime(2026, 4, 2),
      license: 'mit',
    ),
    14.8,
  ),
  _Repo(
    HfModel(
      repoId: 'TheBloke/Mistral-7B-Instruct-v0.2-GGUF',
      downloads: 98000,
      lastModified: DateTime(2025, 2, 9),
      license: 'apache-2.0',
    ),
    7.2,
  ),
  _Repo(
    HfModel(
      repoId: 'codefan42/Qwen3-Coder-30B-merged-GGUF',
      downloads: 640,
      lastModified: DateTime(2026, 12, 1),
      license: 'other',
    ),
    30.5,
  ),
];

/// The sample machine's Ollama public key.
const mockOllamaPublicKey = 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTheAlembraUxPreviewOnly0123456789';

/// Starts the mock Local Model Gateway, as the desktop app would start its bundled copy.
class MockLocalModelGatewayLauncher implements LocalModelGatewayLauncher {
  MockLocalModelGatewayLauncher(this.service, {this.stepInterval = const Duration(milliseconds: 400)});

  final MockOnDeviceService service;
  final Duration stepInterval;

  /// The mock can always start it, so reviewers see the desktop flow in any build.
  @override
  bool get canStart => true;

  /// The sample one keeps whatever state the reviewer simulates.
  @override
  bool get startsWithApp => false;

  @override
  Future<String?> start() async {
    await Future<void>.delayed(stepInterval);
    service.localModelGatewayState = LocalModelGatewayState.running;
    return null;
  }

  @override
  Future<void> stop() async {}
}

/// The sample machine's Ollama models when the app starts.
List<InstalledModel> mockInstalledModels() => [
  InstalledModel(
    providerModelId: 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M',
    sizeBytes: 18556688736,
    modifiedAt: DateTime(2026, 12, 2),
    quantization: 'Q4_K_M',
    parameterSize: '30.5B',
    family: 'qwen3moe',
    kvBytesPerToken: 98304,
    maxContextWindow: 262144,
  ),
  InstalledModel(
    providerModelId: 'hf.co/bartowski/google_gemma-3-12b-it-GGUF:Q5_K_M',
    sizeBytes: 8445000000,
    modifiedAt: DateTime(2026, 11, 19),
    quantization: 'Q5_K_M',
    parameterSize: '11.8B',
    family: 'gemma3',
    kvBytesPerToken: 131072,
    maxContextWindow: 131072,
    capabilities: {'completion', 'vision'},
  ),
  InstalledModel(
    providerModelId: 'llama4:8b',
    sizeBytes: 4920000000,
    modifiedAt: DateTime(2026, 10, 30),
    quantization: 'Q4_K_M',
    parameterSize: '8.0B',
    family: 'llama',
    kvBytesPerToken: 131072,
    maxContextWindow: 131072,
  ),
  // Installed outside Alembra, so not in the Model Library (step A6).
  InstalledModel(
    providerModelId: 'phi4:14b',
    sizeBytes: 9100000000,
    modifiedAt: DateTime(2026, 9, 25),
    quantization: 'Q4_K_M',
    parameterSize: '14.7B',
    family: 'phi3',
    kvBytesPerToken: 204800,
    maxContextWindow: 16384,
  ),
];

/// Simulates the Local Model Gateway. Change [checkStatus] to review each Local
/// Device Doctor state.
class MockOnDeviceService implements OnDeviceService, DoctorSimulator {
  MockOnDeviceService({this.stepInterval = const Duration(milliseconds: 140), DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Duration stepInterval;
  final DateTime Function() _clock;

  final List<InstalledModel> installed = mockInstalledModels();

  /// Called after every change to what a real machine would keep (Ollama's
  /// models and version, the token, simulated results), so the review build
  /// can save it.
  void Function()? onChanged;

  void _changed() => onChanged?.call();
  late final List<LoadedModel> _loaded = _sampleLoaded();

  /// Qwen3 Coder is loaded, and unloads after Ollama's idle time.
  List<LoadedModel> _sampleLoaded() => [
    LoadedModel(
      providerModelId: 'hf.co/unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF:Q4_K_M',
      vramGb: 19.8,
      expiresAt: _idleExpiry(),
    ),
  ];

  /// The result of each Local Device Doctor check.
  final Map<String, CheckStatus> checkStatus = _sampleCheckStatus();

  /// Every check passes; the optional Hugging Face token is not set.
  static Map<String, CheckStatus> _sampleCheckStatus() => {
    for (final id in DoctorCheckIds.all) id: CheckStatus.pass,
    DoctorCheckIds.hfToken: CheckStatus.skipped,
  };

  bool offlineLock = false;

  LocalModelGatewayState _localModelGatewayState = LocalModelGatewayState.running;

  @override
  LocalModelGatewayState get localModelGatewayState => _localModelGatewayState;

  @override
  set localModelGatewayState(LocalModelGatewayState state) {
    _localModelGatewayState = state;
    _changed();
  }

  @override
  void simulateCheck(String checkId, CheckStatus status) {
    checkStatus[checkId] = status;
    _changed();
  }

  @override
  CheckStatus simulatedStatus(String checkId) => checkStatus[checkId] ?? CheckStatus.pass;

  /// The sample machine runs Ollama 0.12.3; 0.13.1 is the latest release.
  String _ollamaInstalled = ollamaOlder;
  static const ollamaOlder = '0.12.3';
  static const ollamaLatest = '0.13.1';

  String get ollamaInstalled => _ollamaInstalled;

  set ollamaInstalled(String version) {
    _ollamaInstalled = version;
    _changed();
  }

  @override
  bool get ollamaUpdateAvailable => ollamaInstalled != ollamaLatest;

  @override
  set ollamaUpdateAvailable(bool available) => ollamaInstalled = available ? ollamaOlder : ollamaLatest;

  bool _refuseOllamaUpdate = false;

  @override
  bool get refuseOllamaUpdate => _refuseOllamaUpdate;

  @override
  set refuseOllamaUpdate(bool refuse) {
    _refuseOllamaUpdate = refuse;
    _changed();
  }

  bool _failSmokeTest = false;

  @override
  bool get failSmokeTest => _failSmokeTest;

  @override
  set failSmokeTest(bool fail) {
    _failSmokeTest = fail;
    _changed();
  }

  ResponseFailure? _onDeviceFailure;

  @override
  ResponseFailure? get onDeviceFailure => _onDeviceFailure;

  @override
  set onDeviceFailure(ResponseFailure? failure) {
    _onDeviceFailure = failure;
    _changed();
  }

  /// What a real machine would keep, for the review build to save.
  Map<String, Object?> toJson() => {
    'installed': [
      for (final m in installed)
        {
          'providerModelId': m.providerModelId,
          'sizeBytes': m.sizeBytes,
          'modifiedAt': m.modifiedAt.toIso8601String(),
          'quantization': m.quantization,
          'parameterSize': m.parameterSize,
          'family': m.family,
          'kvBytesPerToken': m.kvBytesPerToken,
          'maxContextWindow': m.maxContextWindow,
          'capabilities': [...m.capabilities],
        },
    ],
    'checkStatus': {for (final e in checkStatus.entries) e.key: e.value.name},
    'ollamaInstalled': _ollamaInstalled,
    'refuseOllamaUpdate': _refuseOllamaUpdate,
    'failSmokeTest': _failSmokeTest,
    'onDeviceFailure': _onDeviceFailure?.name,
    'localModelGatewayState': _localModelGatewayState.name,
  };

  /// Restores what [toJson] saved. Anything missing or unreadable keeps its
  /// sample value.
  void restore(Map<String, Object?> json) {
    if (json['installed'] case final List<Object?> list) {
      installed
        ..clear()
        ..addAll([
          for (final m in list.cast<Map<String, Object?>>())
            InstalledModel(
              providerModelId: m['providerModelId']! as String,
              sizeBytes: m['sizeBytes']! as int,
              modifiedAt: DateTime.parse(m['modifiedAt']! as String),
              quantization: m['quantization'] as String?,
              parameterSize: m['parameterSize'] as String?,
              family: m['family'] as String?,
              kvBytesPerToken: m['kvBytesPerToken'] as int?,
              maxContextWindow: m['maxContextWindow'] as int?,
              capabilities: {...(m['capabilities'] as List? ?? const []).cast<String>()},
            ),
        ]);
    }
    if (json['checkStatus'] case final Map<String, Object?> statuses) {
      for (final e in statuses.entries) {
        final status = CheckStatus.values.asNameMap()[e.value];
        if (status != null) checkStatus[e.key] = status;
      }
    }
    if (json['ollamaInstalled'] case final String v) _ollamaInstalled = v;
    if (json['refuseOllamaUpdate'] case final bool v) _refuseOllamaUpdate = v;
    if (json['failSmokeTest'] case final bool v) _failSmokeTest = v;
    _onDeviceFailure = ResponseFailure.values.asNameMap()[json['onDeviceFailure']];
    final state = LocalModelGatewayState.values.asNameMap()[json['localModelGatewayState']];
    if (state != null) _localModelGatewayState = state;
  }

  /// Back to the sample machine.
  void resetToSample() {
    installed
      ..clear()
      ..addAll(mockInstalledModels());
    _loaded
      ..clear()
      ..addAll(_sampleLoaded());
    checkStatus
      ..clear()
      ..addAll(_sampleCheckStatus());
    offlineLock = false;
    partialDownloads.clear();
    _ollamaInstalled = ollamaOlder;
    _refuseOllamaUpdate = false;
    _failSmokeTest = false;
    _onDeviceFailure = null;
    _localModelGatewayState = LocalModelGatewayState.running;
    _changed();
  }

  /// Every request fails while the Local Model Gateway is not running.
  void _requireRunning() {
    switch (localModelGatewayState) {
      case LocalModelGatewayState.running:
        return;
      case LocalModelGatewayState.stopped:
        throw const LocalModelGatewayUnreachableException();
      case LocalModelGatewayState.localNetworkDenied:
        throw const LocalModelGatewayUnreachableException(localNetworkDenied: true);
    }
  }

  static const _hardware = HardwareProfile(
    os: 'linux',
    arch: 'x86_64',
    cpuCores: 16,
    ramGb: 64,
    diskFreeGb: 412,
    gpuName: 'NVIDIA GeForce RTX 4090',
    vramTotalGb: 24,
    vramFreeGb: 24,
  );

  Future<void> _tick([int steps = 1]) => Future<void>.delayed(stepInterval * steps);

  void _requireOnline(String what) {
    if (offlineLock) throw OfflineLockedException(what);
  }

  @override
  Future<LocalModelGatewayInfo> status() async {
    _requireRunning();
    return const LocalModelGatewayInfo(
      version: alembraVersion,
      api: localModelGatewayApi,
      deviceId: mockDeviceId,
      deviceName: mockDeviceName,
    );
  }

  @override
  Future<HardwareProfile> hardwareProfile() async {
    _requireRunning();
    final used = _loaded.fold<double>(0, (sum, m) => sum + m.vramGb);
    return HardwareProfile(
      os: _hardware.os,
      arch: _hardware.arch,
      cpuCores: _hardware.cpuCores,
      ramGb: _hardware.ramGb,
      // The Doctor simulator's disk results, so the download pre-flight can be reviewed.
      diskFreeGb: switch (checkStatus[DoctorCheckIds.disk]) {
        CheckStatus.fail || CheckStatus.warn => 6,
        _ => _hardware.diskFreeGb,
      },
      gpuName: _hardware.gpuName,
      vramTotalGb: _hardware.vramTotalGb,
      vramFreeGb: (_hardware.vramTotalGb! - used).clamp(0, _hardware.vramTotalGb!),
    );
  }

  @override
  Future<List<InstalledModel>> listInstalled() async {
    _requireRunning();
    return List.of(installed);
  }

  @override
  Future<List<DoctorCheck>> runDoctor() async {
    _requireRunning();
    await _tick(4);
    return [for (final id in DoctorCheckIds.all) _check(id)];
  }

  @override
  Future<DoctorCheck> recheck(String checkId) async {
    _requireRunning();
    await _tick(2);
    return _check(checkId);
  }

  DoctorCheck _check(String id) {
    var status = checkStatus[id] ?? CheckStatus.pass;
    if (id == DoctorCheckIds.huggingFace && offlineLock) status = CheckStatus.skipped;
    final (label, measured, message, fix) = switch ((id, status)) {
      (DoctorCheckIds.os, _) => ('Operating system and CPU', 'Linux x86_64 · 16 cores · AVX2', 'Supported.', null),
      (DoctorCheckIds.gpu, CheckStatus.fail) => (
        'GPU and memory',
        'No supported GPU · 64 GB RAM',
        'Models will run on the CPU, which is much slower.',
        Remediations.installGpuDriver,
      ),
      (DoctorCheckIds.gpu, CheckStatus.warn) => (
        'GPU and memory',
        'NVIDIA GeForce RTX 4090 · driver 535 · 24 GB',
        'The NVIDIA driver is older than Ollama recommends.',
        Remediations.installGpuDriver,
      ),
      (DoctorCheckIds.gpu, _) => ('GPU and memory', 'NVIDIA GeForce RTX 4090 · CUDA 12.8 · 24 GB', 'Ready.', null),
      (DoctorCheckIds.disk, CheckStatus.fail || CheckStatus.warn) => (
        'Disk space',
        '6 GB free in ~/.ollama/models',
        'Not enough space for most models. Free some space or move the model folder (OLLAMA_MODELS).',
        Remediations.diskPath,
      ),
      (DoctorCheckIds.disk, _) => ('Disk space', '412 GB free in ~/.ollama/models', 'Plenty of space.', null),
      (DoctorCheckIds.ollama, CheckStatus.fail) => (
        'Ollama',
        'Not running',
        'Ollama $ollamaInstalled is installed but not running.',
        Remediations.startOllama,
      ),
      (DoctorCheckIds.ollama, CheckStatus.warn) => (
        'Ollama',
        '$ollamaInstalled · listening on 0.0.0.0:11434',
        'Ollama accepts connections from your network. Bind it to 127.0.0.1 unless you mean to share it.',
        Remediations.bindLoopback,
      ),
      (DoctorCheckIds.ollama, _) => (
        'Ollama',
        '$ollamaInstalled · running on 127.0.0.1:11434',
        switch ((offlineLock, ollamaUpdateAvailable)) {
          (true, _) => 'Ready. Not checked for updates: Offline Lock is on.',
          (false, true) => 'Ready. Ollama $ollamaLatest is available.',
          (false, false) => 'Ready. Up to date.',
        },
        null,
      ),
      (DoctorCheckIds.huggingFace, CheckStatus.skipped) => (
        'Hugging Face Hub',
        'Not checked',
        'Offline Lock is on.',
        null,
      ),
      (DoctorCheckIds.huggingFace, CheckStatus.fail || CheckStatus.warn) => (
        'Hugging Face Hub',
        'Not reachable',
        'Check your network connection. Installed models keep working.',
        null,
      ),
      (DoctorCheckIds.huggingFace, _) => ('Hugging Face Hub', 'Reachable · 84 ms', 'Ready.', null),
      (DoctorCheckIds.hfToken, CheckStatus.pass) => (
        'Hugging Face token',
        'Set · validated',
        'Gated models can be downloaded.',
        Remediations.setHfToken,
      ),
      (DoctorCheckIds.hfToken, CheckStatus.fail || CheckStatus.warn) => (
        'Hugging Face token',
        'Rejected by Hugging Face',
        'The token is invalid or expired. Set a new one.',
        Remediations.setHfToken,
      ),
      (DoctorCheckIds.hfToken, _) => (
        'Hugging Face token',
        'Not set (optional)',
        'Only needed for gated models.',
        Remediations.setHfToken,
      ),
      (DoctorCheckIds.hfSshKey, CheckStatus.pass) => (
        'Ollama key for private repositories',
        'Found ~/.ollama/id_ed25519.pub',
        'Add it to your Hugging Face account to pull private repositories.',
        Remediations.copySshKey,
      ),
      (DoctorCheckIds.hfSshKey, _) => (
        'Ollama key for private repositories',
        'Not found (optional)',
        'Ollama creates it the first time it runs. Only needed for private repositories.',
        null,
      ),
      _ => (id, '', '', null),
    };
    // Finding the latest release leaves the machine, so not under Offline Lock.
    final update = id == DoctorCheckIds.ollama && ollamaUpdateAvailable && !offlineLock ? ollamaLatest : null;
    return DoctorCheck(
      id: id,
      label: label,
      status: status,
      measured: measured,
      message: message,
      remediationId: fix,
      updateVersion: update,
    );
  }

  @override
  Future<List<HfModel>> recommended() async {
    _requireRunning();
    _requireOnline('Hugging Face');
    return [
      for (final r in _catalog)
        if (r.model.specialty != null) r.model,
    ];
  }

  @override
  Future<List<HfModel>> search(String query, {int limit = 20}) async {
    _requireRunning();
    _requireOnline('Hugging Face search');
    await _tick(2);
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final hits = [
      for (final r in _catalog)
        if (words.every(r.model.repoId.toLowerCase().contains)) r.model,
    ]..sort((a, b) => b.downloads.compareTo(a.downloads));
    return hits.take(limit).toList();
  }

  @override
  Future<List<GgufFile>> files(String repoId) async {
    _requireRunning();
    _requireOnline('Hugging Face');
    final repo = _catalog.where((r) => r.model.repoId == repoId).firstOrNull;
    if (repo == null) return const [];
    final base = repo.model.name.replaceAll(RegExp(r'-GGUF$'), '');
    return [
      for (final e in _bytesPerParam.entries)
        () {
          final size = (repo.billions * e.value * _gb).round();
          final split = size > _splitAboveBytes;
          return GgufFile(
            fileName: split ? '$base-${e.key}-00001-of-00002.gguf' : '$base-${e.key}.gguf',
            quantization: e.key,
            sizeBytes: size,
            split: split,
          );
        }(),
    ];
  }

  /// The size of [providerModelId], from the catalog when it is a Hugging Face model.
  int _sizeOf(String providerModelId) {
    final m = RegExp(r'^hf\.co/([^:]+):(.+)$').firstMatch(providerModelId);
    if (m != null) {
      final repo = _catalog.where((r) => r.model.repoId == m.group(1)).firstOrNull;
      final perParam = _bytesPerParam[m.group(2)];
      if (repo != null && perParam != null) return (repo.billions * perParam * _gb).round();
    }
    return 5 * _gb;
  }

  /// What a cancelled download left, by model: Ollama keeps the partial
  /// download and resumes it on the next pull, also after a restart (step B1).
  final Map<String, int> partialDownloads = {};

  /// When set, a download stops with this error after its first progress
  /// report, as Ollama's own failures arrive (for tests and review).
  String? failPullsWith;

  @override
  Stream<PullProgress> pull(String providerModelId) async* {
    _requireRunning();
    // Every download leaves the machine: Hugging Face and the Ollama catalog.
    _requireOnline('Downloads');
    final total = _sizeOf(providerModelId);
    yield const PullProgress(phase: PullPhase.starting);
    await _tick();
    const steps = 80;
    final step = total ~/ steps;
    var done = partialDownloads[providerModelId] ?? 0;
    while (done < total) {
      done = (done + step).clamp(0, total);
      // Kept before each report, so cancelling leaves it for the next pull.
      partialDownloads[providerModelId] = done;
      yield PullProgress(phase: PullPhase.downloading, completedBytes: done, totalBytes: total);
      if (failPullsWith case final message?) throw LocalModelGatewayException(message);
      await _tick();
    }
    partialDownloads.remove(providerModelId);
    yield PullProgress(phase: PullPhase.verifying, completedBytes: total, totalBytes: total);
    await _tick();
    final quant = RegExp(r':([A-Z0-9_]+)$').firstMatch(providerModelId)?.group(1);
    installed
      ..removeWhere((m) => m.providerModelId == providerModelId)
      ..add(
        InstalledModel(providerModelId: providerModelId, sizeBytes: total, modifiedAt: _clock(), quantization: quant),
      );
    _changed();
    yield PullProgress(phase: PullPhase.done, completedBytes: total, totalBytes: total);
  }

  @override
  Future<void> remove(String providerModelId) async {
    _requireRunning();
    installed.removeWhere((m) => m.providerModelId == providerModelId);
    _loaded.removeWhere((m) => m.providerModelId == providerModelId);
    _changed();
  }

  @override
  Future<ValidationResult> validate(String providerModelId, {String? keepAlive}) async {
    _requireRunning();
    await _tick(6);
    final model = installed.where((m) => m.providerModelId == providerModelId).firstOrNull;
    if (model == null) {
      return ValidationResult(checkedAt: _clock(), present: false, error: 'The model is not in Ollama.');
    }
    final gb = model.sizeBytes / _gb;
    // Loaded if it was not; either way it stays loaded as [keepAlive] says
    // from now, as Ollama counts idle time from the last request.
    _loaded
      ..removeWhere((m) => m.providerModelId == providerModelId)
      ..add(LoadedModel(providerModelId: providerModelId, vramGb: gb * 1.07, expiresAt: _idleExpiry(keepAlive)));
    final capabilities = switch (model.family) {
      'qwen3moe' => {'completion', 'tools'},
      'gemma3' => {'completion', 'vision'},
      _ => {'completion'},
    };
    if (_failSmokeTest) {
      return ValidationResult(
        checkedAt: _clock(),
        present: true,
        streamed: true,
        loadTime: Duration(milliseconds: (gb * 210).round()),
        timeToFirstToken: Duration(milliseconds: 90 + (gb * 12).round()),
        capabilities: capabilities,
        error:
            'The answer did not stop at the end of the reply, so the chat template may be wrong. '
            'Try a GGUF from another quantizer.',
      );
    }
    return ValidationResult(
      checkedAt: _clock(),
      present: true,
      streamed: true,
      cleanStop: true,
      complete: true,
      loadTime: Duration(milliseconds: (gb * 210).round()),
      timeToFirstToken: Duration(milliseconds: 90 + (gb * 12).round()),
      tokensPerSecond: double.parse((1400 / (gb + 4)).toStringAsFixed(1)),
      residentVramGb: double.parse((gb * 1.07).toStringAsFixed(1)),
      capabilities: capabilities,
    );
  }

  @override
  Future<List<LoadedModel>> loaded() async {
    _requireRunning();
    return List.of(_loaded);
  }

  @override
  Future<void> load(String providerModelId, {String? keepAlive}) async {
    _requireRunning();
    final model = installed.where((m) => m.providerModelId == providerModelId).firstOrNull;
    if (model == null) throw StateError('$providerModelId is not in Ollama');
    await _tick(3);
    if (!_loaded.any((m) => m.providerModelId == providerModelId)) {
      _loaded.add(
        LoadedModel(
          providerModelId: providerModelId,
          vramGb: model.sizeBytes / _gb * 1.07,
          expiresAt: _idleExpiry(keepAlive),
        ),
      );
    }
  }

  /// When Ollama unloads an idle model: after [keepAlive] (`30m`), never
  /// (`-1`), or at its default of five minutes.
  DateTime? _idleExpiry([String? keepAlive]) => switch (keepAlive) {
    '-1' => null,
    final k? when RegExp(r'^\d+m$').hasMatch(k) => _clock().add(
      Duration(minutes: int.parse(k.substring(0, k.length - 1))),
    ),
    _ => _clock().add(const Duration(minutes: 5)),
  };

  /// A sample PDF's text: the strings its pages show (`(…) Tj`). Not a PDF
  /// reader; enough for the review build and tests (D92).
  @override
  Future<(String, int)> documentText(List<int> bytes) async {
    _requireRunning();
    final raw = latin1.decode(bytes, allowInvalid: true);
    if (!raw.startsWith('%PDF')) {
      throw const LocalModelGatewayException('It could not be read as a PDF.', statusCode: 422);
    }
    final text = RegExp(r'\((.*?)\)\s*Tj').allMatches(raw).map((m) => m.group(1)!).join('\n\n');
    return (text, '/Type/Page/'.allMatches(raw).length + '/Type /Page\n'.allMatches(raw).length);
  }

  @override
  Future<void> unload(String providerModelId) async {
    _requireRunning();
    _loaded.removeWhere((m) => m.providerModelId == providerModelId);
  }

  @override
  Future<void> startOllama() async {
    _requireRunning();
    await _tick(3);
    if (checkStatus[DoctorCheckIds.ollama] == CheckStatus.fail) checkStatus[DoctorCheckIds.ollama] = CheckStatus.pass;
    _changed();
  }

  @override
  Stream<OllamaUpdateProgress> updateOllama() async* {
    _requireRunning();
    _requireOnline('Updating Ollama');
    if (!ollamaUpdateAvailable) return;
    // Ollama keeps running while the release downloads.
    const total = 1650000000;
    const steps = 10;
    for (var i = 0; i <= steps; i++) {
      yield OllamaUpdateProgress(
        phase: OllamaUpdatePhase.downloading,
        completedBytes: total * i ~/ steps,
        totalBytes: total,
      );
      await _tick();
    }
    yield const OllamaUpdateProgress(phase: OllamaUpdatePhase.stopping);
    await _tick(2);
    yield const OllamaUpdateProgress(phase: OllamaUpdatePhase.installing);
    await _tick(3);
    if (refuseOllamaUpdate) {
      checkStatus[DoctorCheckIds.ollama] = CheckStatus.pass;
      _changed();
      throw OllamaUpdateException(
        'Permission to install was not given, so Ollama is still $ollamaInstalled. It is running again.',
      );
    }
    yield const OllamaUpdateProgress(phase: OllamaUpdatePhase.starting);
    await _tick(2);
    // Started again, even if it was stopped before.
    checkStatus[DoctorCheckIds.ollama] = CheckStatus.pass;
    ollamaInstalled = ollamaLatest;
    yield const OllamaUpdateProgress(phase: OllamaUpdatePhase.done);
  }

  // ── Hosted models (D124) ──────────────────────────────────────────────────

  static const _providers = [
    ('openrouter', 'OpenRouter', 'https://openrouter.ai/settings/keys', null),
    ('anthropic', 'Anthropic', 'https://console.anthropic.com/settings/keys', 'anthropic'),
    ('openai', 'OpenAI', 'https://platform.openai.com/api-keys', 'openai'),
    ('google', 'Google', 'https://aistudio.google.com/apikey', 'google'),
    ('mistral', 'Mistral', 'https://console.mistral.ai/api-keys', 'mistralai'),
  ];

  /// Whether each provider's key is `set` or `rejected`; the keys themselves
  /// are not kept, as the Local Model Gateway never returns them.
  final providerKeyStatus = <String, String>{};

  @override
  Future<List<ProviderKey>> providerKeys() async {
    _requireRunning();
    return [
      for (final (id, label, url, _) in _providers)
        ProviderKey(id: id, label: label, keyUrl: url, status: providerKeyStatus[id]),
    ];
  }

  @override
  Future<bool> setProviderKey(String provider, String key) async {
    _requireRunning();
    final label = _providers.firstWhere((p) => p.$1 == provider).$2;
    if (key.trim().isEmpty) {
      providerKeyStatus.remove(provider);
      return false;
    }
    _requireOnline('Checking the key with $label');
    await _tick(2);
    // The sample provider accepts any key long enough without "bad" in it.
    final accepted = key.trim().length >= 8 && !key.contains('bad');
    if (accepted) {
      providerKeyStatus[provider] = 'set';
    } else if (providerKeyStatus[provider] != 'set') {
      providerKeyStatus[provider] = 'rejected';
    }
    return accepted;
  }

  /// How the sample OpenRouter connection ends after [openRouterPollsToEnd]
  /// asks: `connected` (the default), `failed`, or `waiting` to never end.
  String openRouterConnectOutcome = 'connected';
  int openRouterPollsToEnd = 2;
  final _connectPolls = <String, int>{};

  @override
  Future<({String url, String state})> connectOpenRouter() async {
    _requireRunning();
    _requireOnline('Connecting OpenRouter');
    final state = 'sample-${_connectPolls.length + 1}';
    _connectPolls[state] = 0;
    // The sample has no OpenRouter account to approve, so it opens the page
    // that describes the flow.
    return (url: 'https://openrouter.ai/docs/guides/overview/auth/oauth', state: state);
  }

  @override
  Future<OpenRouterConnectProgress> openRouterConnectProgress(String state) async {
    _requireRunning();
    final polls = _connectPolls[state];
    if (polls == null) return const OpenRouterConnectProgress('unknown', 'This connection was not started here.');
    _connectPolls[state] = polls + 1;
    if (polls + 1 < openRouterPollsToEnd || openRouterConnectOutcome == 'waiting') {
      return const OpenRouterConnectProgress('waiting');
    }
    if (openRouterConnectOutcome == 'failed') {
      return const OpenRouterConnectProgress('failed', 'OpenRouter was not approved, so no key was made.');
    }
    providerKeyStatus['openrouter'] = 'set';
    return const OpenRouterConnectProgress('connected');
  }

  @override
  Future<HostedRoute> hostedRoute(String openRouterId) async {
    _requireRunning();
    _requireOnline('Finding how to reach $openRouterId');
    final prefix = openRouterId.split('/').first;
    final provider = _providers.where((p) => p.$4 == prefix).firstOrNull;
    if (provider != null && providerKeyStatus[provider.$1] == 'set') {
      final name = openRouterId.split('/').last;
      return HostedRoute(
        kind: HostedRouteKind.direct,
        provider: provider.$1,
        model: provider.$1 == 'anthropic' ? name.replaceAll('.', '-') : name,
      );
    }
    if (providerKeyStatus['openrouter'] == 'set') {
      return HostedRoute(kind: HostedRouteKind.openrouter, provider: provider?.$1, model: openRouterId);
    }
    return HostedRoute(
      kind: HostedRouteKind.none,
      provider: provider?.$1,
      reason: provider == null
          ? 'Connect OpenRouter to reach this model.'
          : 'Add your ${provider.$2} key to use your ${provider.$2} credits, or connect OpenRouter.',
    );
  }

  @override
  Stream<CompletionEvent> hostedChat(
    String openRouterId,
    List<ChatMessage> messages, {
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
  }) async* {
    if (offlineLock) {
      throw const CompletionException(ResponseFailure.other, 'Offline Lock is on, so hosted models are not reached.');
    }
    final route = await hostedRoute(openRouterId);
    if (route.kind == HostedRouteKind.none) throw CompletionException(ResponseFailure.other, route.reason!);
    final via = route.kind == HostedRouteKind.direct ? 'directly as ${route.model}' : 'through OpenRouter';
    for (final word in 'A sample answer from $openRouterId, reached $via.'.split(' ')) {
      await _tick();
      yield CompletionText('$word ');
    }
    yield const CompletionUsage(promptTokens: 12, tokens: 10, tokensPerSecond: 80, duration: Duration(seconds: 1));
  }

  @override
  Future<bool> setHfToken(String token) async {
    _requireRunning();
    if (token.isEmpty) {
      checkStatus[DoctorCheckIds.hfToken] = CheckStatus.skipped;
      _changed();
      return false;
    }
    _requireOnline('Validating the token with Hugging Face');
    await _tick(2);
    // Hugging Face tokens start with hf_; the mock accepts any long enough.
    final valid = token.startsWith('hf_') && token.length >= 20;
    checkStatus[DoctorCheckIds.hfToken] = valid ? CheckStatus.pass : CheckStatus.fail;
    _changed();
    return valid;
  }

  @override
  Future<String?> ollamaPublicKey() async {
    _requireRunning();
    return checkStatus[DoctorCheckIds.hfSshKey] == CheckStatus.pass ? mockOllamaPublicKey : null;
  }

  @override
  Future<void> setOfflineLock(bool on) async {
    // Kept even while the Local Model Gateway is down, so it starts locked.
    offlineLock = on;
  }
}

/// Domain types for On Device Knowledge Cloud models: what the Local Model Gateway
/// reports about this machine, its Ollama models, and Hugging Face
/// (SDLC/3-Construction/OnDeviceModel_TaskList.md, step A1).
library;

/// Thrown when Offline Lock blocks a request that would leave the machine,
/// such as a Hugging Face search.
class OfflineLockedException implements Exception {
  const OfflineLockedException(this.what);

  final String what;

  @override
  String toString() => 'Offline Lock blocks $what';
}

/// Thrown when the Local Model Gateway cannot be reached.
class LocalModelGatewayUnreachableException implements Exception {
  const LocalModelGatewayUnreachableException({this.localNetworkDenied = false});

  /// In a browser: the user refused the browser's permission for alembra.org
  /// to reach a local address (Chrome's Local Network Access), so the request
  /// never left the page.
  final bool localNetworkDenied;

  @override
  String toString() => localNetworkDenied
      ? 'The browser blocked access to the Local Model Gateway'
      : 'The Local Model Gateway is not reachable';
}

/// The Local Model Gateway answered, but could not do what was asked, such as
/// a pull of a model that does not exist or Ollama not running. [message] is
/// the Local Model Gateway's explanation, written for the user.
class LocalModelGatewayException implements Exception {
  const LocalModelGatewayException(this.message, {this.statusCode});

  final String message;

  /// The HTTP status, or null for an error reported inside a stream.
  final int? statusCode;

  @override
  String toString() => message;
}

/// Where an On Device Knowledge Cloud model came from.
enum ModelSource {
  /// Pulled by tag from the Ollama library (`ollama.com/library`).
  ollamaLibrary,

  /// Pulled from a Hugging Face GGUF repository (`hf.co/{owner}/{repo}:{quant}`).
  huggingFace,

  /// Already in Ollama, added to the Model Inventory without a pull.
  imported,
}

extension ModelSourceLabel on ModelSource {
  String get label => switch (this) {
    ModelSource.ollamaLibrary => 'Ollama library',
    ModelSource.huggingFace => 'Hugging Face',
    ModelSource.imported => 'Imported from Ollama',
  };
}

/// The Local Model Gateway the client is connected to, and the machine it runs on.
/// On web and desktop alike, "this device" is that machine (G2).
class LocalModelGatewayInfo {
  const LocalModelGatewayInfo({required this.version, required this.deviceId, required this.deviceName, this.api = 0});

  final String version;

  /// The interface it offers (`localModelGatewayApi` in version.dart). 0 when
  /// it reports none: a Local Model Gateway from before step C2.
  final int api;

  /// A stable id for the machine, stored on each On Device model it installs.
  final String deviceId;

  /// The machine's name, shown to the user, such as `workstation`.
  final String deviceName;
}

/// This machine's hardware, as the Local Model Gateway measures it.
class HardwareProfile {
  const HardwareProfile({
    required this.os,
    required this.arch,
    required this.cpuCores,
    required this.ramGb,
    required this.diskFreeGb,
    this.gpuName,
    this.vramTotalGb,
    this.vramFreeGb,
    this.unifiedMemory = false,
  });

  /// `linux`, `macos` or `windows`.
  final String os;

  /// `x86_64` or `arm64`.
  final String arch;
  final int cpuCores;
  final double ramGb;

  /// Free space where Ollama stores its models.
  final double diskFreeGb;

  /// Null when there is no usable GPU; models then run in system RAM.
  final String? gpuName;
  final double? vramTotalGb;
  final double? vramFreeGb;

  /// Apple silicon: the GPU shares system memory.
  final bool unifiedMemory;

  /// Memory a model can use on the GPU: VRAM, or unified memory, or none.
  double get gpuMemoryGb => unifiedMemory ? ramGb : (vramTotalGb ?? 0);
}

/// A model in Ollama on this machine, whether or not it is in the Model Inventory.
class InstalledModel {
  const InstalledModel({
    required this.providerModelId,
    required this.sizeBytes,
    required this.modifiedAt,
    this.quantization,
    this.parameterSize,
    this.family,
    this.kvBytesPerToken,
    this.maxContextWindow,
    this.capabilities = const {},
  });

  /// The exact Ollama name, such as `gemma3:12b` or `hf.co/unsloth/…:Q4_K_M`.
  final String providerModelId;
  final int sizeBytes;
  final DateTime modifiedAt;
  final String? quantization;

  /// Such as `30.5B`.
  final String? parameterSize;
  final String? family;

  /// KV cache per token of context, from the model's architecture in Ollama
  /// `/api/show` (layers × KV heads × head size × 2 × 2 bytes); null when
  /// not known.
  final int? kvBytesPerToken;

  /// The longest context the model was trained for, from `context_length` in
  /// Ollama `/api/show`; null when not known.
  final int? maxContextWindow;

  /// From Ollama `/api/show`: `completion`, `vision`, `tools`, `thinking`.
  final Set<String> capabilities;
}

/// The result of one Local Device Doctor check. Shapes follow D40: pass is a
/// solid circle, warn a solid triangle, fail a solid square, skipped an empty
/// circle.
enum CheckStatus { pass, warn, fail, skipped }

/// The Local Device Doctor's checks, run by the Local Model Gateway. The client
/// checks the Local Model Gateway itself before any of these (step A2).
abstract final class DoctorCheckIds {
  /// Checked by the client itself, before the others, which all run through
  /// the Local Model Gateway. Not in [all].
  static const localModelGateway = 'localModelGateway';
  static const os = 'os';
  static const gpu = 'gpu';
  static const disk = 'disk';
  static const ollama = 'ollama';
  static const huggingFace = 'huggingFace';
  static const hfToken = 'hfToken';
  static const hfSshKey = 'hfSshKey';

  static const all = [os, gpu, disk, ollama, huggingFace, hfToken, hfSshKey];

  static String label(String id) => switch (id) {
    localModelGateway => 'Local Model Gateway',
    os => 'Operating system and CPU',
    gpu => 'GPU and memory',
    disk => 'Disk space',
    ollama => 'Ollama',
    huggingFace => 'Hugging Face Hub',
    hfToken => 'Hugging Face token',
    hfSshKey => 'Ollama key for private repositories',
    _ => id,
  };
}

/// The fixes a Doctor check can offer ([DoctorCheck.remediationId]). None runs
/// a shell command silently: the Local Model Gateway starts programs it owns, and
/// everything else is a copyable command or a link.
abstract final class Remediations {
  /// Desktop: the app starts its bundled Local Model Gateway.
  static const startLocalModelGateway = 'startLocalModelGateway';

  /// Web: install the Local Model Gateway once.
  static const installLocalModelGateway = 'installLocalModelGateway';

  /// The Local Model Gateway and the client offer different interfaces: one of
  /// them needs updating ([LocalModelGatewayMismatch]).
  static const updateLocalModelGateway = 'updateLocalModelGateway';

  /// Web: the browser refused alembra.org access to a local address.
  static const allowLocalNetwork = 'allowLocalNetwork';

  /// No Local Model Gateway URL is set.
  static const setLocalModelGatewayUrl = 'setLocalModelGatewayUrl';
  static const startOllama = 'startOllama';
  static const installOllama = 'installOllama';
  static const bindLoopback = 'bindLoopback';
  static const installGpuDriver = 'installGpuDriver';
  static const diskPath = 'diskPath';
  static const setHfToken = 'setHfToken';
  static const copySshKey = 'copySshKey';
}

class DoctorCheck {
  const DoctorCheck({
    required this.id,
    required this.label,
    required this.status,
    required this.measured,
    required this.message,
    this.remediationId,
    this.updateVersion,
  });

  /// One of [DoctorCheckIds].
  final String id;
  final String label;
  final CheckStatus status;

  /// What was measured, such as `NVIDIA GeForce RTX 4090 · 24 GB`.
  final String measured;

  /// What the result means, or what to do about it.
  final String message;

  /// Which fix the client offers, such as `startOllama`; null when none is needed.
  final String? remediationId;

  /// A newer release than the one installed, such as `0.13.1`, offered
  /// whatever the status. Only the Ollama check sets it, from Ollama's latest
  /// GitHub release; null when up to date, or not checked under Offline Lock.
  final String? updateVersion;
}

/// A Hugging Face repository of GGUF files.
class HfModel {
  const HfModel({
    required this.repoId,
    required this.downloads,
    required this.lastModified,
    required this.license,
    this.specialty,
  });

  /// `{owner}/{repo}`.
  final String repoId;
  final int downloads;
  final DateTime lastModified;

  /// The license as Hugging Face reports it: an SPDX id such as `apache-2.0`,
  /// or a name such as `gemma`, `llama3.1` or `other`.
  final String license;

  /// What a recommended model is good at, such as `Coding`; null in search results.
  final String? specialty;

  String get author => repoId.split('/').first;
  String get name => repoId.split('/').last;
}

/// One quantization of a GGUF repository.
class GgufFile {
  const GgufFile({required this.fileName, required this.quantization, required this.sizeBytes, this.split = false});

  final String fileName;

  /// Such as `Q4_K_M`.
  final String quantization;

  /// For a split file, the size of all its parts.
  final int sizeBytes;

  /// Split into parts (`*-00001-of-0000N.gguf`), which Ollama may not pull (step A4).
  final bool split;
}

enum PullPhase { starting, downloading, verifying, done }

/// Progress of a pull. Cancelling the stream's subscription cancels the pull.
class PullProgress {
  const PullProgress({required this.phase, this.completedBytes = 0, this.totalBytes = 0});

  final PullPhase phase;
  final int completedBytes;
  final int totalBytes;

  /// From 0 to 1; 0 until the size is known.
  double get fraction => phase == PullPhase.done
      ? 1
      : totalBytes == 0
      ? 0
      : completedBytes / totalBytes;
}

/// The steps of updating Ollama, in order. Ollama keeps running while the
/// release downloads (step B2).
enum OllamaUpdatePhase { downloading, stopping, installing, starting, done }

/// Progress of an Ollama update by the Local Model Gateway.
class OllamaUpdateProgress {
  const OllamaUpdateProgress({required this.phase, this.completedBytes = 0, this.totalBytes = 0});

  final OllamaUpdatePhase phase;
  final int completedBytes;
  final int totalBytes;

  /// From 0 to 1 while downloading; null when the step's length is unknown.
  double? get fraction => phase == OllamaUpdatePhase.downloading && totalBytes > 0 ? completedBytes / totalBytes : null;
}

/// An Ollama update that did not finish. Ollama is back on the version it had.
class OllamaUpdateException implements Exception {
  const OllamaUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The result of testing a model end to end (step A9).
class ValidationResult {
  const ValidationResult({
    required this.checkedAt,
    required this.present,
    this.streamed = false,
    this.cleanStop = false,
    this.complete = false,
    this.loadTime,
    this.timeToFirstToken,
    this.tokensPerSecond,
    this.residentVramGb,
    this.capabilities = const {},
    this.error,
  });

  final DateTime checkedAt;

  /// The model is in Ollama.
  final bool present;

  /// The test prompt's answer streamed.
  final bool streamed;

  /// The answer ended cleanly, so the chat template works.
  final bool cleanStop;

  /// The answer is the whole expected answer, not cut off.
  final bool complete;
  final Duration? loadTime;
  final Duration? timeToFirstToken;
  final double? tokensPerSecond;
  final double? residentVramGb;

  /// From Ollama: `completion`, `tools`, `vision`, `thinking`.
  final Set<String> capabilities;
  final String? error;

  bool get passed => present && streamed && cleanStop && complete && error == null;
}

/// A model loaded in memory now.
class LoadedModel {
  const LoadedModel({required this.providerModelId, required this.vramGb, this.expiresAt});

  final String providerModelId;
  final double vramGb;

  /// When Ollama unloads it if idle; null when kept loaded.
  final DateTime? expiresAt;
}

/// Whether a model fits this machine's GPU (G5). Shown in the text color
/// with D40's shapes: fits a solid circle, tight a solid triangle, too large
/// a solid square; with no GPU, a triangle.
enum FitStatus { fits, tight, tooLarge, noGpu }

extension FitStatusLabel on FitStatus {
  String get label => switch (this) {
    FitStatus.fits => 'Fits GPU',
    FitStatus.tight => 'Tight fit',
    FitStatus.tooLarge => 'Too large',
    FitStatus.noGpu => 'No GPU: runs on the CPU',
  };

  /// What the badge means, for its tooltip.
  String get description => switch (this) {
    FitStatus.fits => 'Fits in GPU memory with room to spare.',
    FitStatus.tight => 'Just fits in GPU memory; a longer context window may not.',
    FitStatus.tooLarge =>
      'Larger than GPU memory: Ollama splits it between the GPU and the CPU, which works but is slow.',
    FitStatus.noGpu => 'There is no usable GPU, so it runs on the CPU, which is slow.',
  };
}

const _gb = 1000 * 1000 * 1000;

/// The context window at which the KV cache is about 20% of the file.
const referenceContextWindow = 8192;

/// Estimated memory a model needs to run (docs/HuggingFace_Integration.md, §4).
///
/// When the model's [kvBytesPerToken] is known: the file, plus runtime
/// buffers (10% of the file, at least 1.5 GB), plus the KV cache for
/// [contextWindow] tokens. Otherwise the heuristic: the file plus a KV cache
/// of about 20% of the file, at least 1.5 GB, at [referenceContextWindow]
/// tokens, growing in proportion to a longer context window.
double estimatedVramGb(int fileSizeBytes, {int contextWindow = referenceContextWindow, int? kvBytesPerToken}) {
  final file = fileSizeBytes / _gb;
  if (kvBytesPerToken != null) {
    final buffers = file * 0.1;
    return file + (buffers < 1.5 ? 1.5 : buffers) + kvBytesPerToken * contextWindow / _gb;
  }
  final cache = file * 0.2;
  final scale = contextWindow > referenceContextWindow ? contextWindow / referenceContextWindow : 1.0;
  return file + (cache < 1.5 ? 1.5 : cache) * scale;
}

/// GPU memory a model can use on [hw]. Apple silicon shares system memory,
/// of which the GPU can use about three quarters.
double usableGpuMemoryGb(HardwareProfile hw) => hw.unifiedMemory ? hw.ramGb * 0.75 : (hw.vramTotalGb ?? 0);

/// Whether a file of [fileSizeBytes] fits [hw]'s GPU. Compared with the whole
/// GPU, not what is free now: Ollama unloads idle models when another is
/// needed (several models at once are step A10's warning).
FitStatus fitFor(
  int fileSizeBytes,
  HardwareProfile hw, {
  int contextWindow = referenceContextWindow,
  int? kvBytesPerToken,
}) {
  final gpu = usableGpuMemoryGb(hw);
  if (gpu <= 0) return FitStatus.noGpu;
  final ratio = estimatedVramGb(fileSizeBytes, contextWindow: contextWindow, kvBytesPerToken: kvBytesPerToken) / gpu;
  if (ratio < 0.85) return FitStatus.fits;
  if (ratio <= 1.0) return FitStatus.tight;
  return FitStatus.tooLarge;
}

/// A size in gigabytes for display, such as `18.3 GB`.
String formatGb(int bytes) => '${(bytes / _gb).toStringAsFixed(1)} GB';

/// A download count for display, such as `412k` or `1.2M`.
String formatCount(int n) => n >= 1000000
    ? '${(n / 1000000).toStringAsFixed(1)}M'
    : n >= 1000
    ? '${(n / 1000).round()}k'
    : '$n';

/// A license as people know it, from Hugging Face's id.
String licenseLabel(String license) => switch (license.toLowerCase()) {
  'apache-2.0' => 'Apache 2.0',
  'mit' => 'MIT',
  'gemma' => 'Gemma',
  'other' => 'Other',
  final l when l.startsWith('llama') => 'Llama ${l.substring(5)}'.trim(),
  final l => l,
};

/// A repository's name for display: `Qwen3-Coder-30B-A3B-Instruct-GGUF`
/// becomes `Qwen3 Coder 30B A3B Instruct`.
String repoDisplayName(String repoId) => repoId
    .split('/')
    .last
    .replaceAll(RegExp(r'-GGUF$', caseSensitive: false), '')
    .split(RegExp(r'[-_]'))
    .where((w) => w.isNotEmpty)
    .map((w) {
      // Sizes read as in model names: 12b becomes 12B.
      final size = RegExp(r'^(\d+(?:\.\d+)?)b$').firstMatch(w);
      if (size != null) return '${size.group(1)}B';
      return w[0].toUpperCase() + w.substring(1);
    })
    .join(' ');

/// Free disk space a download of [sizeBytes] needs: its size plus 10%, for
/// Ollama's temporary files (step A5).
double diskNeededGb(int sizeBytes) => sizeBytes * 1.1 / _gb;

/// Whether [hw] has room to download a file of [sizeBytes].
bool enoughDiskFor(int sizeBytes, HardwareProfile hw) => diskNeededGb(sizeBytes) <= hw.diskFreeGb;

/// A download running now, as Panel 2 and the status bar show it (step A5).
/// A download that did not finish: kept in the list with why, until it is
/// tried again or dismissed, so a failure is never silent.
class FailedPull {
  const FailedPull({required this.label, required this.providerModelId, required this.message});

  final String label;
  final String providerModelId;

  /// Why, in plain words ([explainPullFailure]).
  final String message;
}

/// Explains a download failure reported by the Local Model Gateway or Ollama.
String explainPullFailure(Object error) {
  final raw = '$error'.trim();
  if (raw.contains('no Location header in response')) {
    // The Local Model Gateway finishes such pulls itself; this is when it could not.
    final gateway = RegExp(r'finishing it from Hugging Face failed too: (.*)\)$').firstMatch(raw)?.group(1);
    return 'Ollama could not finish: Hugging Face served one of the model\'s small files in a way this Ollama '
        'release does not handle (a known Ollama problem, ollama/ollama#20912)'
        '${gateway == null ? '' : ', and the Local Model Gateway could not finish it either: $gateway'}. What was '
        'downloaded is kept, so trying again only fetches the rest.';
  }
  return raw.isEmpty ? 'The download did not finish.' : raw;
}

class PullJob {
  PullJob({required this.label, required this.providerModelId});

  /// The display name the model is added under.
  final String label;
  final String providerModelId;
  PullPhase phase = PullPhase.starting;
  int completedBytes = 0;
  int totalBytes = 0;

  /// Measured from the first progress report of this download, so a resumed
  /// download does not count the part it already had.
  double? bytesPerSecond;
  DateTime? _since;
  int _sinceBytes = 0;

  double get fraction => phase == PullPhase.done
      ? 1
      : totalBytes == 0
      ? 0
      : completedBytes / totalBytes;

  /// Time left at the current speed; null until it is known.
  Duration? get eta {
    final speed = bytesPerSecond;
    if (speed == null || speed <= 0 || totalBytes == 0) return null;
    return Duration(seconds: ((totalBytes - completedBytes) / speed).ceil());
  }

  /// Records a progress report received at [now].
  void report(PullProgress p, DateTime now) {
    phase = p.phase;
    if (p.phase != PullPhase.downloading) return;
    totalBytes = p.totalBytes;
    completedBytes = p.completedBytes;
    final since = _since;
    if (since == null) {
      _since = now;
      _sinceBytes = p.completedBytes;
      return;
    }
    final seconds = now.difference(since).inMicroseconds / 1e6;
    if (seconds > 0) bytesPerSecond = (p.completedBytes - _sinceBytes) / seconds;
  }
}

/// A download speed for display, such as `112 MB/s`.
String formatSpeed(double bytesPerSecond) {
  final mb = bytesPerSecond / 1e6;
  return mb >= 1000 ? '${(mb / 1000).toStringAsFixed(1)} GB/s' : '${mb.round()} MB/s';
}

/// Time left for display, such as `40 s left`, `3 min left` or `1 h 5 min left`.
String formatEta(Duration d) {
  if (d.inSeconds < 60) return '${d.inSeconds} s left';
  if (d.inMinutes < 60) return '${(d.inSeconds / 60).ceil()} min left';
  return '${d.inHours} h ${d.inMinutes % 60} min left';
}

/// A download's progress for display: percent, size, speed and time left.
String formatPullDetails(PullJob job) {
  if (job.phase == PullPhase.starting) return 'Starting…';
  if (job.phase == PullPhase.verifying) return 'Verifying…';
  return [
    '${(job.fraction * 100).floor()}%',
    if (job.totalBytes > 0) '${formatGb(job.completedBytes)} of ${formatGb(job.totalBytes)}',
    if (job.bytesPerSecond case final s?) formatSpeed(s),
    if (job.eta case final e?) formatEta(e),
  ].join(' · ');
}

/// How a model's license treats training on its outputs and models derived
/// from it (step A12; docs/LicenseConsiderations.md, "Licenses of On Device
/// models").
enum ModelLicenseTerms {
  /// Such as Apache 2.0 or MIT: no conditions on training with its outputs.
  permissive,

  /// The Llama 2 and Llama 3 licenses: its outputs may not be used to improve
  /// other large language models.
  noTrainingOtherModels,

  /// Llama 3.1 and later: a shared model built with it or its outputs must be
  /// named "Llama…" and show "Built with Llama".
  llamaAttribution,

  /// The Gemma Terms of Use: a model trained on its outputs is a Gemma model
  /// derivative and carries Gemma's terms and use restrictions.
  gemmaDerivative,

  /// Unknown, `other`, or a license Alembra does not recognize.
  unknown,
}

ModelLicenseTerms licenseTerms(String? license) {
  final l = (license ?? '').toLowerCase();
  return switch (l) {
    'apache-2.0' || 'mit' || 'bsd-2-clause' || 'bsd-3-clause' => ModelLicenseTerms.permissive,
    'llama2' || 'llama3' => ModelLicenseTerms.noTrainingOtherModels,
    _ when l.startsWith('llama') => ModelLicenseTerms.llamaAttribution,
    'gemma' => ModelLicenseTerms.gemmaDerivative,
    _ => ModelLicenseTerms.unknown,
  };
}

/// A reminder for the BYOM Governance toggle when [license] may restrict
/// training on the model's outputs or models derived from it; null for a
/// permissive license. Not legal advice: it points to the license.
String? licenseReminder(String? license) => switch (licenseTerms(license)) {
  ModelLicenseTerms.permissive => null,
  ModelLicenseTerms.noTrainingOtherModels =>
    'This license does not allow using the model\'s outputs to improve other large language models, so its '
        'answers should not train your Knowledge Cloud models. Read the license before making it training-eligible.',
  ModelLicenseTerms.llamaAttribution =>
    'This license allows training on the model\'s outputs, but a model built with them that you share must have a '
        'name beginning with "Llama" and show "Built with Llama". Read the license before training on its answers.',
  ModelLicenseTerms.gemmaDerivative =>
    'Under the Gemma Terms of Use, a model trained on Gemma\'s outputs is a Gemma model derivative: it carries '
        'Gemma\'s terms and use restrictions. Read the terms before training on its answers.',
  ModelLicenseTerms.unknown =>
    'Alembra does not recognize this license. Check the model card for limits on training with the model\'s '
        'outputs or on derivative models before training on its answers.',
};

/// The Hugging Face repository, lowercased, that an Ollama name such as
/// `hf.co/unsloth/phi-4-GGUF:Q4_K_M` was pulled from; null for other names.
/// Ollama also accepts `huggingface.co/…`.
String? hfRepoOf(String? providerModelId) {
  final match = RegExp(
    r'^(?:hf\.co|huggingface\.co)/([^/:]+/[^/:]+)',
    caseSensitive: false,
  ).firstMatch(providerModelId ?? '');
  return match?.group(1)!.toLowerCase();
}

/// A Local Model Gateway whose interface is not the one the client needs
/// ([LocalModelGatewayInfo.api]). The client explains how to bring the two in
/// step, which depends on where the Local Model Gateway came from.
class LocalModelGatewayMismatch {
  const LocalModelGatewayMismatch({
    required this.info,
    required this.needed,
    required this.url,
    required this.startedByApp,
    required this.builtFromSource,
  });

  final LocalModelGatewayInfo info;

  /// The interface the client needs.
  final int needed;

  final String url;

  /// The desktop app started it from its own bundle.
  final bool startedByApp;

  /// The app was built from source, so it does not know its own version and
  /// bundles whatever gateway/dist held when it was built.
  final bool builtFromSource;

  /// Older than the client needs: it lacks routes, so On Device models cannot
  /// answer. Otherwise it is newer than the client, which then needs updating.
  bool get gatewayOutOfDate => info.api < needed;

  /// Tells one mismatch from another, so each is explained once.
  String get key => '$url|${info.version}|${info.api}|$needed';
}

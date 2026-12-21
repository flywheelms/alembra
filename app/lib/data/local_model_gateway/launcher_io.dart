import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../repositories.dart';
import 'http_on_device_service.dart';

/// The folder and program name the Linux build bundles the Local Model
/// Gateway under, in the bundle's `lib/` (app/linux/CMakeLists.txt).
const bundledLocalModelGatewayName = 'alembra-local-model-gateway';

/// The line the Local Model Gateway prints once it listens, followed by its
/// URL (gateway/alembra_gateway/settings.py, `LISTENING_PREFIX`).
const listeningPrefix = 'ALEMBRA_LOCAL_MODEL_GATEWAY_URL=';

/// The Local Model Gateway bundled with this desktop build, or null when the
/// build has none. `ALEMBRA_LOCAL_MODEL_GATEWAY` names another program to
/// start instead, such as `gateway/.venv/bin/alembra-gateway` while developing.
LocalModelGatewayLauncher? bundledLocalModelGatewayLauncher() {
  final override = Platform.environment['ALEMBRA_LOCAL_MODEL_GATEWAY'] ?? '';
  final exe = override.isNotEmpty
      ? override
      : [
          File(Platform.resolvedExecutable).parent.path,
          'lib',
          bundledLocalModelGatewayName,
          bundledLocalModelGatewayName + (Platform.isWindows ? '.exe' : ''),
        ].join(Platform.pathSeparator);
  if (!File(exe).existsSync()) return null;
  return BundledLocalModelGatewayLauncher(exe, logFile: _logFile());
}

/// `~/.local/state/alembra/local-model-gateway.log`, beside the app's own logs.
File? _logFile() {
  final env = Platform.environment;
  final state = env['XDG_STATE_HOME'] ?? (env['HOME'] == null ? null : '${env['HOME']}/.local/state');
  if (state == null) return null;
  return File('$state/alembra/local-model-gateway.log');
}

/// Starts the Local Model Gateway as a child of this app (step B7): on port
/// [port], or a free one if it is taken, as the Local Model Gateway reports.
/// It exits when the app does, even if the app is killed (`--parent-pid`).
class BundledLocalModelGatewayLauncher implements LocalModelGatewayLauncher {
  BundledLocalModelGatewayLauncher(
    this.executable, {
    this.port = 4001,
    this.logFile,
    this.startTimeout = const Duration(seconds: 30),
  });

  final String executable;
  final int port;
  final File? logFile;
  final Duration startTimeout;

  Process? _process;
  String? _url;

  /// The URL the running copy answers at; null when none was started.
  String? get url => _process == null ? null : _url;

  @override
  bool get canStart => true;

  @override
  bool get startsWithApp => true;

  @override
  Future<String?> start() async {
    final running = url;
    if (running != null && await HttpOnDeviceService.answers(running)) return running;
    await stop();

    IOSink? log;
    try {
      logFile?.parent.createSync(recursive: true);
      log = logFile?.openWrite(mode: FileMode.append);
    } on FileSystemException {
      log = null;
    }
    final process = await Process.start(executable, [
      '--device',
      '--port',
      '$port',
      '--port-fallback',
      '--parent-pid',
      '$pid',
    ]);
    _process = process;

    final listening = Completer<String>();
    final lastErrors = <String>[];
    Future<void> lines(Stream<List<int>> s, {required bool errors}) =>
        s.transform(utf8.decoder).transform(const LineSplitter()).forEach((line) {
          log?.writeln(line);
          if (errors) {
            lastErrors.add(line);
            if (lastErrors.length > 5) lastErrors.removeAt(0);
          } else if (!listening.isCompleted && line.startsWith(listeningPrefix)) {
            listening.complete(line.substring(listeningPrefix.length).trim());
          }
        });
    final output = Future.wait([lines(process.stdout, errors: false), lines(process.stderr, errors: true)]);
    unawaited(
      process.exitCode.then((code) async {
        if (identical(_process, process)) _process = null;
        // Its last words explain why it stopped.
        await output.timeout(const Duration(seconds: 2), onTimeout: () => []);
        if (!listening.isCompleted) {
          final why = lastErrors.isEmpty ? '' : ': ${lastErrors.last}';
          listening.completeError(StateError('The Local Model Gateway stopped (exit code $code)$why'));
        }
        await log?.close();
      }),
    );

    try {
      final url = await listening.future.timeout(startTimeout);
      final deadline = DateTime.now().add(startTimeout);
      while (DateTime.now().isBefore(deadline)) {
        if (await HttpOnDeviceService.answers(url)) return _url = url;
        if (!identical(_process, process)) break;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      throw StateError('The Local Model Gateway did not answer at $url');
    } on TimeoutException {
      await stop();
      throw StateError('The Local Model Gateway did not start within ${startTimeout.inSeconds} seconds');
    } catch (_) {
      await stop();
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    final process = _process;
    _process = null;
    _url = null;
    if (process == null) return;
    process.kill();
    await process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../repositories.dart';
import 'http_on_device_service.dart';

/// The folder and program name the desktop builds bundle the Local Model
/// Gateway under (see [bundledLocalModelGatewayPath]).
const bundledLocalModelGatewayName = 'alembra-local-model-gateway';

/// The line the Local Model Gateway prints once it listens, followed by its
/// URL (gateway/alembra_gateway/settings.py, `LISTENING_PREFIX`).
const listeningPrefix = 'ALEMBRA_LOCAL_MODEL_GATEWAY_URL=';

/// Where a desktop build whose program is [executable] bundles the Local Model
/// Gateway: in `lib/` beside the program on Linux (app/linux/CMakeLists.txt)
/// and Windows (app/windows/CMakeLists.txt), and in the app's
/// `Contents/Resources` on macOS (assembled in CI, .github/workflows/app.yml).
String bundledLocalModelGatewayPath(String executable, {required String os}) {
  final sep = os == 'windows' ? r'\' : '/';
  String parent(String path) => path.substring(0, path.lastIndexOf(sep));
  final dir = parent(executable);
  final name = bundledLocalModelGatewayName;
  return switch (os) {
    'macos' => [parent(dir), 'Resources', name, name].join(sep),
    'windows' => [dir, 'lib', name, '$name.exe'].join(sep),
    _ => [dir, 'lib', name, name].join(sep),
  };
}

/// The Local Model Gateway bundled with this desktop build, or null when the
/// build has none. `ALEMBRA_LOCAL_MODEL_GATEWAY` names another program to
/// start instead, such as `gateway/.venv/bin/alembra-gateway` while developing.
LocalModelGatewayLauncher? bundledLocalModelGatewayLauncher() {
  final override = Platform.environment['ALEMBRA_LOCAL_MODEL_GATEWAY'] ?? '';
  final exe = override.isNotEmpty
      ? override
      : bundledLocalModelGatewayPath(Platform.resolvedExecutable, os: Platform.operatingSystem);
  if (!File(exe).existsSync()) return null;
  return BundledLocalModelGatewayLauncher(
    exe,
    logFile: localModelGatewayLogFile(Platform.environment, os: Platform.operatingSystem),
  );
}

/// Where the Local Model Gateway the app starts writes its log, beside the
/// app's own: `~/.local/state/alembra` on Linux, `~/Library/Logs/Alembra` on
/// macOS, `%LOCALAPPDATA%\Alembra\logs` on Windows. Null when the folder is
/// unknown.
File? localModelGatewayLogFile(Map<String, String> env, {required String os}) {
  const log = 'local-model-gateway.log';
  switch (os) {
    case 'windows':
      final local = env['LOCALAPPDATA'];
      return local == null ? null : File('$local\\Alembra\\logs\\$log');
    case 'macos':
      final home = env['HOME'];
      return home == null ? null : File('$home/Library/Logs/Alembra/$log');
    default:
      final state = env['XDG_STATE_HOME'] ?? (env['HOME'] == null ? null : '${env['HOME']}/.local/state');
      return state == null ? null : File('$state/alembra/$log');
  }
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

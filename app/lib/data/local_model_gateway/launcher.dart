import '../repositories.dart';

export 'launcher_io.dart' if (dart.library.js_interop) 'launcher_web.dart';

/// The launcher when this build has no Local Model Gateway to start: the web
/// app, and desktop builds made without one (`flutter run`). The Doctor then
/// says how to install or start one.
class UnbundledLocalModelGatewayLauncher implements LocalModelGatewayLauncher {
  const UnbundledLocalModelGatewayLauncher();

  @override
  bool get canStart => false;

  @override
  bool get startsWithApp => false;

  @override
  Future<String?> start() => Future.error(UnsupportedError('This build does not include the Local Model Gateway.'));

  @override
  Future<void> stop() async {}
}

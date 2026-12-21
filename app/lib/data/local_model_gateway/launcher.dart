import '../repositories.dart';

/// The launcher until the desktop app bundles the Local Model Gateway (step
/// B7): it cannot start one, so the Doctor says how to start it instead.
class UnbundledLocalModelGatewayLauncher implements LocalModelGatewayLauncher {
  const UnbundledLocalModelGatewayLauncher();

  @override
  bool get canStart => false;

  @override
  Future<void> start() => Future.error(UnsupportedError('This build does not include the Local Model Gateway.'));
}

/// The app version shown in About. CI sets it from the git tag with
/// `--dart-define=ALEMBRA_VERSION=...`; the default matches pubspec.yaml
/// (a test keeps them in step).
const alembraVersion = String.fromEnvironment('ALEMBRA_VERSION', defaultValue: '0.1.0');

/// This build's version when it knows it: CI sets it for every release. A build
/// made from source with `flutter build` or `flutter run` does not, and then
/// [alembraVersion] is only pubspec.yaml's default, so it is not compared.
const String? knownAlembraVersion = bool.hasEnvironment('ALEMBRA_VERSION') ? alembraVersion : null;

/// The Local Model Gateway interface this client needs: the `api` that
/// `GET /api/v1/device` reports. Raise it with `API` in
/// gateway/alembra_gateway/__init__.py. Unlike the version, it is known in
/// every build, so it also tells a build from source that the Local Model
/// Gateway it bundles is out of date.
const localModelGatewayApi = 1;

/// The release a version belongs to: `0.2.0` for `v0.2.0`, `0.2.0-5-g1a2b3c4`
/// (a build after that tag) or `0.2.0+3`.
String releaseOf(String version) => version.trim().replaceFirst(RegExp('^v'), '').split(RegExp('[-+]')).first;

/// Whether the client and the Local Model Gateway are in step: one version
/// number for both (step B7), compared by release.
bool sameRelease(String a, String b) => releaseOf(a) == releaseOf(b);

/// The app version shown in About. CI sets it from the git tag with
/// `--dart-define=ALEMBRA_VERSION=...`; the default matches pubspec.yaml
/// (a test keeps them in step).
const alembraVersion = String.fromEnvironment('ALEMBRA_VERSION', defaultValue: '0.1.0');

/// The release a version belongs to: `0.2.0` for `v0.2.0`, `0.2.0-5-g1a2b3c4`
/// (a build after that tag) or `0.2.0+3`.
String releaseOf(String version) => version.trim().replaceFirst(RegExp('^v'), '').split(RegExp('[-+]')).first;

/// Whether the client and the Local Model Gateway are in step: one version
/// number for both (step B7), compared by release.
bool sameRelease(String a, String b) => releaseOf(a) == releaseOf(b);

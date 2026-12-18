/// The app version shown in About. CI sets it from the git tag with
/// `--dart-define=ALEMBRA_VERSION=...`; the default matches pubspec.yaml
/// (a test keeps them in step).
const alembraVersion = String.fromEnvironment('ALEMBRA_VERSION', defaultValue: '0.1.0');

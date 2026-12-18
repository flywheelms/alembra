import 'dart:io';

/// Opens [url] with the desktop's default handler. Returns false when no app
/// handles it (for example `sms:` on most desktops), so callers can fall back.
Future<bool> openUrl(String url) async {
  try {
    if (Platform.isLinux) return (await Process.run('xdg-open', [url])).exitCode == 0;
    if (Platform.isMacOS) return (await Process.run('open', [url])).exitCode == 0;
    if (Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
      return true;
    }
  } on ProcessException {
    // No opener installed.
  }
  return false;
}

/// Opening links from the UI.
library;

import '../platform/open_url.dart' as platform;
import '../platform/pick_files.dart' as picker;
import '../platform/save_file.dart' as files;

/// Opens a link in the user's default app (web page, mailto:, sms:). Tests
/// replace it.
Future<bool> Function(String url) urlOpener = platform.openUrl;

/// Saves an exported text file: a browser download, or a file in the
/// desktop's Downloads folder. Returns where it went, or null. Tests replace it.
Future<String?> Function(String name, String text) textFileSaver = files.saveTextFile;

/// Picks and reads a shared configuration file (its name and text), or null
/// when the user cancels. Tests replace it.
Future<({String name, String text})?> Function() configurationFilePicker = () =>
    picker.pickTextFile(label: 'Alembra Distillation Configuration', extensions: const ['json']);

/// Alembra's privacy policy and terms of service on alembra.org, which
/// Google's consent screen also links to (Initial Setup, step 3d).
const privacyUrl = 'https://alembra.org/privacy.html';
const termsUrl = 'https://alembra.org/terms.html';

/// Where the user sees and removes the apps that can use their Google
/// account, Alembra among them; the privacy policy points there too.
const googleConnectionsUrl = 'https://myaccount.google.com/connections';

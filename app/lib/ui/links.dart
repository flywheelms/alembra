/// Opening links from the UI.
library;

import 'dart:typed_data';

import '../platform/open_url.dart' as platform;
import '../platform/pick_files.dart' as picker;
import '../platform/save_file.dart' as files;
import '../platform/save_folder.dart';

export '../platform/save_folder.dart' show SaveFolder;

/// Opens a link in the user's default app (web page, mailto:, sms:). Tests
/// replace it.
Future<bool> Function(String url) urlOpener = platform.openUrl;

/// Saves an exported text file: a browser download, or a file in the
/// desktop's Downloads folder. Returns where it went, or null. Tests replace it.
Future<String?> Function(String name, String text) textFileSaver = files.saveTextFile;

/// Saves an exported file of any kind into a folder the user chose, or where
/// [textFileSaver] does when it is null. Returns where it went, or null. Tests
/// replace it.
Future<String?> Function(String name, Uint8List bytes, {required String mime, SaveFolder? folder}) bytesFileSaver =
    files.saveBytesFile;

/// Whether the user can choose a folder to save into: always on the desktop,
/// and in the browsers that allow it. Tests replace it.
bool Function() saveFolderPickable = () => files.canPickSaveFolder;

/// The folder files are saved in unless the user picks another; null in a
/// browser, whose own settings say. Tests replace it.
Future<SaveFolder?> Function() defaultSaveFolder = files.defaultSaveFolder;

/// Asks for a folder to save into, or null when the user cancels. Tests
/// replace it.
Future<SaveFolder?> Function({SaveFolder? from}) saveFolderPicker = files.pickSaveFolder;

/// Picks and reads a shared configuration file (its name and text), or null
/// when the user cancels. Tests replace it.
Future<({String name, String text})?> Function() configurationFilePicker = () =>
    picker.pickTextFile(label: 'Alembra Distillation Configuration', extensions: const ['json']);

/// Picks and reads a shared consultation file (its name and text), or null
/// when the user cancels. Tests replace it.
Future<({String name, String text})?> Function() consultationFilePicker = () => picker.pickTextFile(
  label: 'Alembra consultation',
  extensions: const ['json'],
  limit: 64 << 20,
  tooLarge: 'is too large: Alembra imports consultation files up to 64 MB.',
);

/// Alembra's privacy policy and terms of service on alembra.org, which
/// Google's consent screen also links to (Initial Setup, step 3d).
const privacyUrl = 'https://alembra.org/privacy.html';
const termsUrl = 'https://alembra.org/terms.html';

/// Where the user sees and removes the apps that can use their Google
/// account, Alembra among them; the privacy policy points there too.
const googleConnectionsUrl = 'https://myaccount.google.com/connections';

import 'dart:ui' show AppExitType;

import 'package:flutter/services.dart';

const _channel = MethodChannel('alembra/window');

/// Enters or leaves full screen. Implemented by the Linux runner
/// (linux/runner/my_application.cc); does nothing where no runner handles it.
Future<void> toggleFullScreen() async {
  try {
    await _channel.invokeMethod<bool>('toggleFullScreen');
  } on MissingPluginException {
    // Not available on this platform (or in tests).
  } on PlatformException {
    // The window refused; leave it as it is.
  }
}

/// Quits the desktop app (Ctrl+Q, VS Code workbench.action.quit). Asks the
/// engine to exit, so the app may still cancel the exit.
Future<void> quitApp() async {
  try {
    await ServicesBinding.instance.exitApplication(AppExitType.cancelable);
  } on MissingPluginException {
    // Not available on this platform (or in tests).
  }
}

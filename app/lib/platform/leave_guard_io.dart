/// Does nothing on the desktop, where closing the window asks the app first
/// (AppLifecycleListener.onExitRequested). Returns a function that stops it.
void Function() guardLeaving({required bool Function() hasUnsaved, required void Function() stayed}) => () {};

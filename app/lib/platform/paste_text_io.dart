/// The desktop pastes through Flutter's paste action, which reads the
/// clipboard itself, so there is nothing to listen for.
void Function() listenForPastedText(bool Function() active, void Function(String text) take) => () {};

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show SingleActivator;

/// One key name in VS Code's `keybindings.json` format, its Flutter key, and its label.
class _KeyName {
  const _KeyName(this.vsCode, this.key, this.label);

  final String vsCode;
  final LogicalKeyboardKey key;
  final String label;
}

final List<_KeyName> _keyNames = [
  for (var i = 0; i < 26; i++)
    _KeyName(
      String.fromCharCode(0x61 + i),
      LogicalKeyboardKey(LogicalKeyboardKey.keyA.keyId + i),
      String.fromCharCode(0x41 + i),
    ),
  for (var i = 0; i < 10; i++) _KeyName('$i', LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + i), '$i'),
  for (final (i, k) in const [
    LogicalKeyboardKey.f1,
    LogicalKeyboardKey.f2,
    LogicalKeyboardKey.f3,
    LogicalKeyboardKey.f4,
    LogicalKeyboardKey.f5,
    LogicalKeyboardKey.f6,
    LogicalKeyboardKey.f7,
    LogicalKeyboardKey.f8,
    LogicalKeyboardKey.f9,
    LogicalKeyboardKey.f10,
    LogicalKeyboardKey.f11,
    LogicalKeyboardKey.f12,
  ].indexed)
    _KeyName('f${i + 1}', k, 'F${i + 1}'),
  for (final (i, k) in const [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ].indexed)
    _KeyName('numpad$i', k, 'NumPad$i'),
  const _KeyName('numpad_add', LogicalKeyboardKey.numpadAdd, 'NumPad Add'),
  const _KeyName('numpad_subtract', LogicalKeyboardKey.numpadSubtract, 'NumPad Subtract'),
  const _KeyName('numpad_multiply', LogicalKeyboardKey.numpadMultiply, 'NumPad Multiply'),
  const _KeyName('numpad_divide', LogicalKeyboardKey.numpadDivide, 'NumPad Divide'),
  const _KeyName('numpad_decimal', LogicalKeyboardKey.numpadDecimal, 'NumPad Decimal'),
  const _KeyName('escape', LogicalKeyboardKey.escape, 'Escape'),
  const _KeyName('enter', LogicalKeyboardKey.enter, 'Enter'),
  const _KeyName('tab', LogicalKeyboardKey.tab, 'Tab'),
  const _KeyName('space', LogicalKeyboardKey.space, 'Space'),
  const _KeyName('backspace', LogicalKeyboardKey.backspace, 'Backspace'),
  const _KeyName('delete', LogicalKeyboardKey.delete, 'Delete'),
  const _KeyName('insert', LogicalKeyboardKey.insert, 'Insert'),
  const _KeyName('home', LogicalKeyboardKey.home, 'Home'),
  const _KeyName('end', LogicalKeyboardKey.end, 'End'),
  const _KeyName('pageup', LogicalKeyboardKey.pageUp, 'PageUp'),
  const _KeyName('pagedown', LogicalKeyboardKey.pageDown, 'PageDown'),
  const _KeyName('up', LogicalKeyboardKey.arrowUp, 'Up'),
  const _KeyName('down', LogicalKeyboardKey.arrowDown, 'Down'),
  const _KeyName('left', LogicalKeyboardKey.arrowLeft, 'Left'),
  const _KeyName('right', LogicalKeyboardKey.arrowRight, 'Right'),
  const _KeyName(',', LogicalKeyboardKey.comma, ','),
  const _KeyName('.', LogicalKeyboardKey.period, '.'),
  const _KeyName('/', LogicalKeyboardKey.slash, '/'),
  const _KeyName('\\', LogicalKeyboardKey.backslash, '\\'),
  const _KeyName(';', LogicalKeyboardKey.semicolon, ';'),
  const _KeyName("'", LogicalKeyboardKey.quote, "'"),
  const _KeyName('[', LogicalKeyboardKey.bracketLeft, '['),
  const _KeyName(']', LogicalKeyboardKey.bracketRight, ']'),
  const _KeyName('-', LogicalKeyboardKey.minus, '-'),
  const _KeyName('=', LogicalKeyboardKey.equal, '='),
  const _KeyName('`', LogicalKeyboardKey.backquote, '`'),
];

final Map<String, _KeyName> _byVsCode = {for (final k in _keyNames) k.vsCode: k};
final Map<LogicalKeyboardKey, _KeyName> _byKey = {for (final k in _keyNames) k.key: k};

final _modifierKeys = <LogicalKeyboardKey>{
  LogicalKeyboardKey.control,
  LogicalKeyboardKey.controlLeft,
  LogicalKeyboardKey.controlRight,
  LogicalKeyboardKey.shift,
  LogicalKeyboardKey.shiftLeft,
  LogicalKeyboardKey.shiftRight,
  LogicalKeyboardKey.alt,
  LogicalKeyboardKey.altLeft,
  LogicalKeyboardKey.altRight,
  LogicalKeyboardKey.meta,
  LogicalKeyboardKey.metaLeft,
  LogicalKeyboardKey.metaRight,
};

/// One key press with modifiers, such as `Ctrl+Shift+P`.
class KeyStroke {
  const KeyStroke(this.key, {this.ctrl = false, this.shift = false, this.alt = false, this.meta = false});

  final LogicalKeyboardKey key;
  final bool ctrl;
  final bool shift;
  final bool alt;
  final bool meta;

  bool get hasModifier => ctrl || alt || meta;

  static const _digits = [
    LogicalKeyboardKey.digit0,
    LogicalKeyboardKey.digit1,
    LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3,
    LogicalKeyboardKey.digit4,
    LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6,
    LogicalKeyboardKey.digit7,
    LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  static const _numpadDigits = [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  /// The same stroke with the numeric keypad's digit, for a stroke with a
  /// top-row digit (`Ctrl+Alt+2` gives `Ctrl+Alt+NumPad2`); null otherwise. The
  /// keypad sends its own keys, so a digit shortcut accepts both.
  KeyStroke? get numpadTwin {
    final i = _digits.indexOf(key);
    return i < 0 ? null : KeyStroke(_numpadDigits[i], ctrl: ctrl, shift: shift, alt: alt, meta: meta);
  }

  SingleActivator get activator => ctrl && alt
      ? _CtrlAltActivator(key, shift: shift, meta: meta)
      : SingleActivator(key, control: ctrl, shift: shift, alt: alt, meta: meta);

  /// The parts as shown on key caps: `['Ctrl', 'Shift', 'P']`.
  List<String> get parts => [
    if (ctrl) 'Ctrl',
    if (shift) 'Shift',
    if (alt) 'Alt',
    if (meta) 'Super',
    _byKey[key]?.label ?? key.keyLabel,
  ];

  String get label => parts.join('+');

  /// VS Code `keybindings.json` form: `ctrl+shift+p`.
  String get vsCode => [
    if (ctrl) 'ctrl',
    if (shift) 'shift',
    if (alt) 'alt',
    if (meta) 'meta',
    _byKey[key]?.vsCode ?? key.keyLabel.toLowerCase(),
  ].join('+');

  /// Parses one VS Code key press such as `ctrl+shift+p`, or returns null.
  static KeyStroke? parse(String text) {
    final s = text.trim().toLowerCase();
    if (s.isEmpty) return null;
    var ctrl = false, shift = false, alt = false, meta = false;
    var rest = s;
    while (true) {
      final i = rest.indexOf('+');
      // A trailing "+" on its own is not a key name Alembra supports.
      if (i <= 0 || i == rest.length - 1) break;
      final mod = rest.substring(0, i);
      switch (mod) {
        case 'ctrl':
          ctrl = true;
        case 'shift':
          shift = true;
        case 'alt':
          alt = true;
        case 'meta' || 'cmd' || 'win' || 'super':
          meta = true;
        default:
          return null;
      }
      rest = rest.substring(i + 1);
    }
    final name = _byVsCode[rest];
    if (name == null) return null;
    return KeyStroke(name.key, ctrl: ctrl, shift: shift, alt: alt, meta: meta);
  }

  /// The stroke for a key-down [event] using the current modifier state, or null
  /// for a modifier on its own or an unsupported key.
  static KeyStroke? fromEvent(KeyEvent event) {
    if (_modifierKeys.contains(event.logicalKey)) return null;
    if (!_byKey.containsKey(event.logicalKey)) return null;
    final k = HardwareKeyboard.instance;
    return KeyStroke(
      event.logicalKey,
      ctrl: k.isControlPressed,
      shift: k.isShiftPressed,
      alt: k.isAltPressed,
      meta: k.isMetaPressed,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KeyStroke &&
      other.key == key &&
      other.ctrl == ctrl &&
      other.shift == shift &&
      other.alt == alt &&
      other.meta == meta;

  @override
  int get hashCode => Object.hash(key, ctrl, shift, alt, meta);

  @override
  String toString() => label;
}

/// A keybinding: one key press, or a two-key chord such as `Ctrl+K Ctrl+S`.
class KeyBinding {
  const KeyBinding(this.strokes) : assert(strokes.length == 1 || strokes.length == 2);

  final List<KeyStroke> strokes;

  bool get isChord => strokes.length == 2;

  String get label => strokes.map((s) => s.label).join(' ');

  String get vsCode => strokes.map((s) => s.vsCode).join(' ');

  /// Parses `ctrl+k ctrl+s` or `f1`, or returns null.
  static KeyBinding? parse(String text) {
    final parts = text.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.length > 2) return null;
    final strokes = <KeyStroke>[];
    for (final p in parts) {
      final s = KeyStroke.parse(p);
      if (s == null) return null;
      strokes.add(s);
    }
    return KeyBinding(strokes);
  }

  @override
  bool operator ==(Object other) =>
      other is KeyBinding &&
      other.strokes.length == strokes.length &&
      Iterable.generate(strokes.length).every((i) => other.strokes[i] == strokes[i]);

  @override
  int get hashCode => Object.hashAll(strokes);

  @override
  String toString() => label;
}

/// A Ctrl+Alt shortcut that leaves AltGr alone. Windows reports AltGr as Ctrl
/// with the right Alt, so AltGr+2, which types `@` on many European layouts,
/// would otherwise run Ctrl+Alt+2 instead of typing. On Windows a Ctrl+Alt
/// shortcut therefore takes the left Alt only.
class _CtrlAltActivator extends SingleActivator {
  const _CtrlAltActivator(super.trigger, {super.shift, super.meta}) : super(control: true, alt: true);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      super.accepts(event, state) &&
      !(defaultTargetPlatform == TargetPlatform.windows &&
          state.logicalKeysPressed.contains(LogicalKeyboardKey.altRight));
}

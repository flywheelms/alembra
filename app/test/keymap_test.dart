import 'package:alembra/keymap/keymap.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every default key parses and formats back to VS Code form', () {
    for (final s in AppShortcut.values) {
      for (final k in s.defaultKeys) {
        final b = KeyBinding.parse(k);
        expect(b, isNotNull, reason: '${s.name}: $k');
        expect(b!.vsCode, k, reason: s.name);
      }
    }
  });

  test('default keys never collide and never take over typing', () {
    expect(Keymap.defaults.conflicted, isEmpty);
    for (final s in AppShortcut.values) {
      for (final b in Keymap.defaults.of(s).nonNulls) {
        final first = b.strokes.first;
        final safe = first.hasModifier || first.vsCode == 'escape' || RegExp(r'^f\d+$').hasMatch(first.vsCode);
        expect(safe, isTrue, reason: '${s.name}: $b');
      }
    }
  });

  test('Quit is Ctrl+Q, as in VS Code; in a browser it signs out', () {
    expect(Keymap.defaults.label(AppShortcut.quit), 'Ctrl+Q');
    expect(AppShortcut.quit.command, 'workbench.action.quit');
    expect(AppShortcut.quit.description, contains('signed out to the Google sign-in page'));
  });

  test('keys saved for Next and Previous response carry over to the vertical-tab shortcuts', () {
    final k = Keymap({
      'nextResponse': ['ctrl+alt+pagedown'],
      'previousResponse': [],
    });
    expect(k.label(AppShortcut.nextTab), 'Ctrl+Alt+PageDown');
    expect(k.label(AppShortcut.previousTab), 'Unassigned');
  });

  test('keys saved for Save Distillation Configuration carry over to Save', () {
    final k = Keymap({
      'saveDistillation': ['ctrl+alt+s'],
    });
    expect(k.label(AppShortcut.save), 'Ctrl+Alt+S');
    expect(Keymap.defaults.label(AppShortcut.save), 'Ctrl+S');
  });

  test('labels and hints', () {
    final k = Keymap.defaults;
    expect(k.label(AppShortcut.commandPalette), 'Ctrl+Shift+P or F1');
    expect(k.label(AppShortcut.responseAtIndex), 'Alt+1 … Alt+9');
    expect(k.label(AppShortcut.keyboardShortcuts), 'Ctrl+K Ctrl+S');
    expect(k.hint('New conversation', AppShortcut.newConversation), 'New conversation (Ctrl+N)');
    expect(k.withKeys(AppShortcut.newConversation, const []).hint('New', AppShortcut.newConversation), 'New');
  });

  test('parses VS Code key names', () {
    expect(KeyStroke.parse('ctrl+shift+='), const KeyStroke(LogicalKeyboardKey.equal, ctrl: true, shift: true));
    expect(KeyStroke.parse('cmd+k'), const KeyStroke(LogicalKeyboardKey.keyK, meta: true));
    expect(KeyStroke.parse('ctrl+numpad_add')?.label, 'Ctrl+NumPad Add');
    expect(KeyStroke.parse('hyper+x'), isNull);
    expect(KeyStroke.parse('ctrl+oem_8'), isNull);
    expect(KeyBinding.parse('ctrl+k ctrl+s')?.isChord, isTrue);
    expect(KeyBinding.parse('a b c'), isNull);
  });

  test('withKeys stores changes and drops them when back to defaults', () {
    final changed = Keymap.defaults.withKeys(AppShortcut.quickOpen, ['ctrl+e']);
    expect(changed.isCustomized(AppShortcut.quickOpen), isTrue);
    expect(changed.label(AppShortcut.quickOpen), 'Ctrl+E');
    final back = changed.withKeys(AppShortcut.quickOpen, AppShortcut.quickOpen.defaultKeys);
    expect(back.overrides, isEmpty);
  });

  test('user keys are bound after defaults so they win a conflict', () {
    final k = Keymap.defaults.withKeys(AppShortcut.quickOpen, ['ctrl+n']);
    expect(k.conflicted, {AppShortcut.quickOpen, AppShortcut.newConversation});
    expect(k.bindingOrder.last, AppShortcut.quickOpen);
  });

  test('imports a VS Code keybindings.json with comments and trailing commas', () {
    const json = '''
// Place your key bindings in this file to override the defaults
[
  { "key": "ctrl+alt+p", "command": "workbench.action.showCommands" },
  /* drop F1 */
  { "key": "f1", "command": "-workbench.action.showCommands" },
  { "key": "ctrl+e", "command": "workbench.action.quickOpen", "when": "!inQuickOpen" },
  { "key": "alt+0", "command": "workbench.action.openEditorAtIndex9" },
  { "key": "ctrl+shift+h", "command": "workbench.view.search" },
  { "key": "ctrl+alt+w", "command": "alembra.consultation.stop" },
  { "key": "ctrl+d", "command": "editor.action.addSelectionToNextFindMatch" },
  { "key": "ctrl+oem_8", "command": "workbench.action.zoomIn" },
]
''';
    final result = Keymap.importVsCode(json);
    final k = result.keymap;
    expect(result.applied, 6);
    expect(result.ignoredCommands, ['editor.action.addSelectionToNextFindMatch']);
    expect(result.unsupportedKeys, ['ctrl+oem_8']);
    expect(k.label(AppShortcut.commandPalette), 'Ctrl+Shift+P or Ctrl+Alt+P');
    expect(k.label(AppShortcut.quickOpen), 'Ctrl+P or Ctrl+E');
    expect(k.of(AppShortcut.responseAtIndex)[8]?.label, 'Alt+0');
    expect(k.label(AppShortcut.searchHistory), 'Ctrl+Shift+F or Ctrl+Shift+H');
    expect(k.label(AppShortcut.stopResponses), 'Escape or Ctrl+Alt+W');
  });

  test('rejects text that is not a keybindings array', () {
    expect(() => Keymap.importVsCode('{"key": "x"}'), throwsFormatException);
    expect(() => Keymap.importVsCode('not json'), throwsFormatException);
  });

  test('export and import round-trip the user changes', () {
    final k = Keymap.defaults
        .withKeys(AppShortcut.commandPalette, ['ctrl+alt+p'])
        .withKeys(AppShortcut.newConversation, const [])
        .withKeys(AppShortcut.responseAtIndex, [
          'alt+1',
          'alt+2',
          'alt+3',
          '',
          'alt+5',
          'alt+6',
          'alt+7',
          'alt+8',
          'alt+0',
        ])
        .withKeys(AppShortcut.keyboardShortcuts, ['ctrl+k ctrl+k']);
    final again = Keymap.importVsCode(k.toVsCodeJson()).keymap;
    expect(again.overrides, k.overrides);
  });

  test('maps VS Code command ids, aliases and indexed commands', () {
    expect(AppShortcut.forCommand('workbench.action.findInFiles'), (AppShortcut.searchHistory, null));
    expect(AppShortcut.forCommand('workbench.view.search'), (AppShortcut.searchHistory, null));
    expect(AppShortcut.forCommand('workbench.action.openEditorAtIndex3'), (AppShortcut.responseAtIndex, 2));
    expect(AppShortcut.forCommand('workbench.action.openEditorAtIndex12'), isNull);
    expect(AppShortcut.forCommand('git.commit'), isNull);
  });

  test('in the browser, tooltips show a key that Chrome does not keep', () {
    final desktop = Keymap(const {}, false);
    final web = Keymap(const {}, true);
    expect(desktop.hintBelow('C', AppShortcut.showConsultation), 'C\nCtrl+Shift+C');
    expect(web.hintBelow('C', AppShortcut.showConsultation), 'C\nCtrl+Shift+O');
    expect(desktop.hint('T', AppShortcut.showTraining), 'T (Ctrl+Shift+T)');
    expect(web.hint('T', AppShortcut.showTraining), 'T (Ctrl+Shift+R)');
    // Chrome opens a new window on Ctrl+N; Ctrl+Alt+N, VS Code for the Web's key, reaches the app.
    expect(desktop.hint('New conversation', AppShortcut.newConversation), 'New conversation (Ctrl+N)');
    expect(web.hint('New conversation', AppShortcut.newConversation), 'New conversation (Ctrl+Alt+N)');
    // Other shortcuts are unchanged.
    expect(web.hintBelow('M', AppShortcut.showRoster), 'M\nCtrl+Shift+M');
    // A user's own keys: the first key Chrome does not keep, else the first.
    expect(
      web.withKeys(AppShortcut.showTraining, ['ctrl+shift+t', 'ctrl+alt+t']).first(AppShortcut.showTraining).toString(),
      'Ctrl+Alt+T',
    );
    expect(
      web.withKeys(AppShortcut.showTraining, ['ctrl+shift+t']).first(AppShortcut.showTraining).toString(),
      'Ctrl+Shift+T',
    );
  });
}

import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'key_binding.dart';

export 'key_binding.dart';

/// Groups shown in the Keyboard Shortcuts list.
enum ShortcutCategory {
  general('General'),
  views('Views & focus'),
  consultation('Consultation'),
  window('Window');

  const ShortcutCategory(this.label);

  final String label;
}

/// Every keyboard shortcut in Alembra: the single registry (docs/UX_Layout.md,
/// "Keyboard Shortcuts").
///
/// Rules:
/// * Use the VS Code default key (Linux/Windows) for the analogous action, with
///   the same VS Code command id, so a VS Code `keybindings.json` imports cleanly.
/// * Never give a VS Code key a different meaning. Alembra-only actions use keys
///   VS Code leaves free and an `alembra.*` command id.
/// * The workbench binds shortcuts with an exhaustive switch over this enum, so a
///   new entry does not compile until it has a handler.
enum AppShortcut {
  commandPalette(
    category: ShortcutCategory.general,
    action: 'Show all commands',
    description: 'Open the command palette and run any command by name.',
    defaultKeys: ['ctrl+shift+p', 'f1'],
    command: 'workbench.action.showCommands',
    vsCodeAction: 'Show All Commands',
  ),
  quickOpen(
    category: ShortcutCategory.general,
    action: 'Go to conversation',
    description: 'Jump to a consultation by typing part of its title.',
    defaultKeys: ['ctrl+p'],
    command: 'workbench.action.quickOpen',
    vsCodeAction: 'Go to File (Quick Open)',
  ),
  recentConversations(
    category: ShortcutCategory.general,
    action: 'Recent conversations',
    description: 'Switch to a recently used conversation. Hold Ctrl and press Tab again to move down; release to open.',
    defaultKeys: ['ctrl+tab'],
    command: 'workbench.action.quickOpenPreviousRecentlyUsedEditorInGroup',
    vsCodeAction: 'Quick Open Previous Recently Used Editor',
    browserMayCapture: true,
  ),
  searchHistory(
    category: ShortcutCategory.general,
    action: 'Search Consultations',
    description: 'Search the prompts and responses of every conversation.',
    defaultKeys: ['ctrl+shift+f'],
    command: 'workbench.action.findInFiles',
    aliases: ['workbench.view.search'],
    vsCodeAction: 'Search: Find in Files',
  ),
  openSettings(
    category: ShortcutCategory.general,
    action: 'Open Settings',
    description: 'Open the Settings of the current Alembra version.',
    defaultKeys: ['ctrl+shift+s', 'ctrl+,'],
    command: 'workbench.action.openSettings',
    vsCodeAction: 'Open Settings',
  ),
  keyboardShortcuts(
    category: ShortcutCategory.general,
    action: 'Show keyboard shortcuts',
    description: 'Open this list of keyboard shortcuts.',
    defaultKeys: ['ctrl+k ctrl+s'],
    command: 'workbench.action.openGlobalKeybindings',
    vsCodeAction: 'Keyboard Shortcuts',
  ),
  save(
    category: ShortcutCategory.general,
    action: 'Save',
    description:
        'On the Refinement tab, save the Refinement; in the Distillation Configuration, save your changes as a new version.',
    defaultKeys: ['ctrl+s'],
    command: 'workbench.action.files.save',
    vsCodeAction: 'Save',
    browserMayCapture: true,
  ),
  toggleSidePanel(
    category: ShortcutCategory.views,
    action: 'Show or hide Panel 2',
    description: 'Toggle the list panel next to the activity bar.',
    defaultKeys: ['ctrl+b'],
    command: 'workbench.action.toggleSidebarVisibility',
    vsCodeAction: 'Toggle Primary Side Bar Visibility',
  ),
  focusSidePanel(
    category: ShortcutCategory.views,
    action: 'Focus Panel 2',
    description: 'Move keyboard focus to the list panel, opening it if hidden.',
    // Ctrl and the panel's number. VS Code's Ctrl+0 is left out, so the keypad's
    // Ctrl+NumPad0 keeps its own job, Reset zoom.
    defaultKeys: ['ctrl+2'],
    command: 'workbench.action.focusSideBar',
    browserMayCapture: true,
  ),
  focusDetail(
    category: ShortcutCategory.views,
    action: 'Focus Panel 3',
    description: 'Move keyboard focus to the details panel (the prompt composer in Consultation).',
    // Ctrl and the panel's number; Ctrl+1 is kept free for Panel 1.
    defaultKeys: ['ctrl+3'],
    command: 'workbench.action.focusFirstEditorGroup',
    browserMayCapture: true,
  ),
  showConsultation(
    category: ShortcutCategory.views,
    action: 'Show Consultation',
    description: 'Open the Consultation view and its list of consultations.',
    // C, then O, the second letter of cOnsultation; E is VS Code's Explorer.
    defaultKeys: ['ctrl+shift+c', 'ctrl+shift+o', 'ctrl+shift+e'],
    command: 'workbench.view.explorer',
    vsCodeAction: 'Show Explorer',
    // Chrome keeps Ctrl+Shift+C for its DevTools; Ctrl+Shift+O still works.
    browserMayCapture: true,
    browserKeeps: ['ctrl+shift+c'],
  ),
  showDistillation(
    category: ShortcutCategory.views,
    action: 'Show Distillation Configuration',
    description: 'Open the Distillation Configuration: its versions and its sections.',
    // G as in Source Control: versions you save and compare. Ctrl+Shift+L is
    // VS Code's Select All Occurrences, so it is not used.
    defaultKeys: ['ctrl+shift+g'],
    command: 'workbench.view.scm',
    vsCodeAction: 'Show Source Control',
    browserMayCapture: true,
  ),
  showRoster(
    category: ShortcutCategory.views,
    action: 'Show Model Library',
    description: 'Open the Model Library to add and configure models.',
    defaultKeys: ['ctrl+shift+m', 'ctrl+shift+x'],
    command: 'workbench.view.extensions',
    vsCodeAction: 'Show Extensions',
  ),
  showDataset(
    category: ShortcutCategory.views,
    action: 'Show Dataset',
    description: 'Open the Dataset view to review and curate captured responses.',
    defaultKeys: ['ctrl+shift+d'],
    command: 'alembra.view.dataset',
  ),
  showTraining(
    category: ShortcutCategory.views,
    action: 'Show Training Pipelines',
    description: 'Open the Training Pipelines view.',
    // T, then R, the second letter of tRaining.
    defaultKeys: ['ctrl+shift+t', 'ctrl+shift+r'],
    command: 'alembra.view.training',
    // Chrome keeps Ctrl+Shift+T to reopen a closed tab; Ctrl+Shift+R still
    // works in the browser.
    browserMayCapture: true,
    browserKeeps: ['ctrl+shift+t'],
  ),
  showAccount(
    category: ShortcutCategory.views,
    action: 'Show Account',
    description: 'Open the Account view: your Google account and Knowledge Cloud connections.',
    defaultKeys: ['ctrl+shift+a'],
    command: 'alembra.view.account',
    // Chrome may keep Ctrl+Shift+A for its tab search.
    browserMayCapture: true,
  ),
  newConversation(
    category: ShortcutCategory.consultation,
    action: 'New conversation',
    description: 'Start a new conversation in the Consultation view.',
    // Chrome keeps Ctrl+N for a new window. Ctrl+Alt+N is VS Code for the
    // Web's key for the same command, and reaches the app in a browser tab.
    defaultKeys: ['ctrl+n', 'ctrl+alt+n'],
    command: 'workbench.action.files.newUntitledFile',
    vsCodeAction: 'New Untitled Text File',
    browserMayCapture: true,
    browserKeeps: ['ctrl+n'],
  ),
  sendPrompt(
    category: ShortcutCategory.consultation,
    action: 'Send prompt',
    description: 'Send the prompt in the composer to every model in the Active Roster.',
    defaultKeys: ['ctrl+enter'],
    command: 'alembra.consultation.send',
    handledByComposer: true,
  ),
  stopResponses(
    category: ShortcutCategory.consultation,
    action: 'Stop',
    description: 'Stop every model working on the prompt just sent, and return the prompt to the composer.',
    defaultKeys: ['escape'],
    command: 'alembra.consultation.stop',
  ),
  responseAtIndex(
    category: ShortcutCategory.consultation,
    action: 'Show response or tab 1–9',
    description:
        'Show the response in that tab position; elsewhere, the horizontal tab in that position, such as the tabs of '
        'Manage OpenRouter Models, About Alembra and Add On Device Knowledge Cloud model.',
    defaultKeys: ['alt+1', 'alt+2', 'alt+3', 'alt+4', 'alt+5', 'alt+6', 'alt+7', 'alt+8', 'alt+9'],
    command: 'workbench.action.openEditorAtIndex',
    vsCodeAction: 'Open Editor at Index',
    browserMayCapture: true,
    indexed: true,
  ),
  nextTab(
    category: ShortcutCategory.views,
    action: 'Next vertical tab',
    description:
        'Show the next vertical tab of the panel with focus, wrapping around: Active, Pinned and Archived in Panel 2, '
        'Models, Distillation and Refinement in Panel 3.',
    defaultKeys: ['ctrl+pagedown'],
    command: 'workbench.action.nextEditor',
    vsCodeAction: 'Open Next Editor',
    browserMayCapture: true,
  ),
  previousTab(
    category: ShortcutCategory.views,
    action: 'Previous vertical tab',
    description: 'Show the previous vertical tab of the panel with focus, wrapping around.',
    defaultKeys: ['ctrl+pageup'],
    command: 'workbench.action.previousEditor',
    vsCodeAction: 'Open Previous Editor',
    browserMayCapture: true,
  ),
  tabAtIndex(
    category: ShortcutCategory.views,
    action: 'Show vertical tab 1–3',
    description: 'Show that vertical tab of the panel with focus, counted from the top.',
    defaultKeys: ['ctrl+alt+1', 'ctrl+alt+2', 'ctrl+alt+3'],
    command: 'alembra.showVerticalTab',
    indexed: true,
  ),
  toggleLayout(
    category: ShortcutCategory.consultation,
    action: 'Toggle Tabbed / Split-Grid View',
    description: 'Switch between one response at a time and all responses side by side.',
    defaultKeys: ['ctrl+\\'],
    command: 'workbench.action.splitEditor',
    vsCodeAction: 'Split Editor',
  ),
  zoomIn(
    category: ShortcutCategory.window,
    action: 'Zoom in',
    description: 'Make everything in the window larger.',
    defaultKeys: ['ctrl+=', 'ctrl+shift+=', 'ctrl+numpad_add'],
    command: 'workbench.action.zoomIn',
    vsCodeAction: 'View: Zoom In',
    browserMayCapture: true,
  ),
  zoomOut(
    category: ShortcutCategory.window,
    action: 'Zoom out',
    description: 'Make everything in the window smaller.',
    defaultKeys: ['ctrl+-', 'ctrl+shift+-', 'ctrl+numpad_subtract'],
    command: 'workbench.action.zoomOut',
    vsCodeAction: 'View: Zoom Out',
    browserMayCapture: true,
  ),
  zoomReset(
    category: ShortcutCategory.window,
    action: 'Reset zoom',
    description: 'Return to 100% zoom.',
    defaultKeys: ['ctrl+numpad0'],
    command: 'workbench.action.zoomReset',
    vsCodeAction: 'View: Reset Zoom',
  ),
  fullScreen(
    category: ShortcutCategory.window,
    action: 'Toggle full screen',
    description: 'Enter or leave full screen.',
    defaultKeys: ['f11'],
    command: 'workbench.action.toggleFullScreen',
    vsCodeAction: 'View: Toggle Full Screen',
    browserMayCapture: true,
  ),
  quit(
    category: ShortcutCategory.window,
    action: 'Quit Alembra',
    description:
        'Close Alembra. The desktop app quits; in a browser, you are signed out to the Google sign-in page, to '
        'sign in again later or with another account. Unsaved changes are listed first.',
    defaultKeys: ['ctrl+q'],
    command: 'workbench.action.quit',
    vsCodeAction: 'Quit',
  );

  const AppShortcut({
    required this.category,
    required this.action,
    required this.description,
    required this.defaultKeys,
    required this.command,
    this.aliases = const [],
    this.vsCodeAction,
    this.browserMayCapture = false,
    this.browserKeeps = const [],
    this.handledByComposer = false,
    this.indexed = false,
  });

  final ShortcutCategory category;
  final String action;
  final String description;

  /// Default keys in VS Code `keybindings.json` format. For an [indexed] shortcut,
  /// position N is the key for item N+1.
  final List<String> defaultKeys;

  /// VS Code command id (for [indexed], the prefix before the 1-based position).
  final String command;

  /// Other VS Code command ids that map to this shortcut on import.
  final List<String> aliases;

  /// The VS Code command that uses the same key, or null for an Alembra-only key.
  final String? vsCodeAction;

  /// True when Chrome may keep the key for itself in a browser tab (Q22).
  final bool browserMayCapture;

  /// Default keys that never reach the app in a Chrome tab, in VS Code
  /// format. In the browser, tooltips and menus show the shortcut's next key.
  final List<String> browserKeeps;

  /// True when the prompt composer binds the key instead of the workbench.
  final bool handledByComposer;

  /// True when each key selects a position (Alt+1 … Alt+9) instead of being an alternative.
  final bool indexed;

  /// Finds the shortcut and position (for [indexed]) for a VS Code command id.
  static (AppShortcut, int?)? forCommand(String command) {
    for (final s in values) {
      if (s.indexed) {
        if (command.startsWith(s.command)) {
          final n = int.tryParse(command.substring(s.command.length));
          if (n != null && n >= 1 && n <= s.defaultKeys.length) return (s, n - 1);
        }
      } else if (s.command == command || s.aliases.contains(command)) {
        return (s, null);
      }
    }
    return null;
  }
}

/// The keys in effect: the registry defaults plus the user's changes.
///
/// The user's changes are stored in Settings as `{shortcut name: [keys]}` in VS
/// Code format. A shortcut that is not listed keeps its defaults. An empty list
/// removes its keys. For an indexed shortcut an empty string leaves a position free.
class Keymap {
  Keymap([Map<String, List<String>> overrides = const {}, this.web = kIsWeb])
    : overrides = {
        for (final e in overrides.entries)
          if (AppShortcut.values.any((s) => s.name == (_renamed[e.key] ?? e.key)))
            _renamed[e.key] ?? e.key: List.unmodifiable(e.value),
      } {
    for (final s in AppShortcut.values) {
      final keys = this.overrides[s.name] ?? s.defaultKeys;
      _bindings[s] = [for (final k in keys) k.isEmpty ? null : KeyBinding.parse(k)];
    }
  }

  static final defaults = Keymap();

  /// Shortcuts saved under an earlier name, so a user's keys for them carry over.
  static const _renamed = {'nextResponse': 'nextTab', 'previousResponse': 'previousTab', 'saveDistillation': 'save'};

  final Map<String, List<String>> overrides;

  /// Whether the app runs in a browser, where [AppShortcut.browserKeeps] keys
  /// are not shown in tooltips and menus.
  final bool web;

  final _bindings = <AppShortcut, List<KeyBinding?>>{};

  bool isCustomized(AppShortcut s) => overrides.containsKey(s.name);

  /// The keys for [s]. For an indexed shortcut, null marks a free position.
  List<KeyBinding?> of(AppShortcut s) => _bindings[s]!;

  /// The first key for [s], for tooltips and menus. In the browser, the first
  /// key that Chrome does not keep, if [s] has one.
  KeyBinding? first(AppShortcut s) {
    final bound = _bindings[s]!.nonNulls;
    if (web && s.browserKeeps.isNotEmpty) {
      final kept = s.browserKeeps.map(KeyBinding.parse).toSet();
      final reachable = bound.where((b) => !kept.contains(b)).firstOrNull;
      if (reachable != null) return reachable;
    }
    return bound.firstOrNull;
  }

  /// The keys as text, such as `Ctrl+Shift+P or F1`, or `Alt+1 … Alt+9`.
  String label(AppShortcut s) {
    final keys = _bindings[s]!;
    final bound = keys.nonNulls.toList();
    if (bound.isEmpty) return 'Unassigned';
    if (s.indexed && bound.length > 2 && bound.length == keys.length) {
      return '${bound.first.label} … ${bound.last.label}';
    }
    return bound.map((b) => b.label).join(' or ');
  }

  /// Appends ` (key)` to [text] when [s] has a key, as VS Code does in tooltips.
  String hint(String text, AppShortcut s) {
    final key = first(s);
    return key == null ? text : '$text ($key)';
  }

  /// [text] with the key on a second line when [s] has a key, for the
  /// activity bar's tooltips.
  String hintBelow(String text, AppShortcut s) {
    final key = first(s);
    return key == null ? text : '$text\n$key';
  }

  /// [text] with position [index]'s key of the indexed shortcut [s] on a
  /// second line, for vertical tabs' tooltips.
  String hintBelowAt(String text, AppShortcut s, int index) {
    final keys = of(s);
    final key = index < keys.length ? keys[index] : null;
    return key == null ? text : '$text\n$key';
  }

  /// Other shortcuts already using [binding].
  List<AppShortcut> usersOf(KeyBinding binding, {AppShortcut? except}) => [
    for (final s in AppShortcut.values)
      if (s != except && _bindings[s]!.contains(binding)) s,
  ];

  /// Shortcuts that share a key with another shortcut.
  Set<AppShortcut> get conflicted {
    final seen = <KeyBinding, AppShortcut>{};
    final out = <AppShortcut>{};
    for (final s in AppShortcut.values) {
      for (final b in _bindings[s]!.nonNulls) {
        final other = seen[b];
        if (other != null && other != s) out.addAll([other, s]);
        seen[b] = s;
      }
    }
    return out;
  }

  /// Shortcuts in binding order: defaults first, then the user's changes, so a
  /// key the user assigned wins over a default that uses the same key.
  Iterable<AppShortcut> get bindingOrder => [
    ...AppShortcut.values.where((s) => !isCustomized(s)),
    ...AppShortcut.values.where(isCustomized),
  ];

  /// A copy with [s] set to [keys] (VS Code format), or back to its defaults when
  /// [keys] equals them.
  Keymap withKeys(AppShortcut s, List<String> keys) {
    final next = Map.of(overrides);
    if (_sameKeys(keys, s.defaultKeys)) {
      next.remove(s.name);
    } else {
      next[s.name] = keys;
    }
    return Keymap(next, web);
  }

  /// The user's changes as a VS Code `keybindings.json` document.
  String toVsCodeJson() {
    final entries = <Map<String, String>>[];
    for (final s in AppShortcut.values.where(isCustomized)) {
      final now = overrides[s.name]!;
      String commandAt(int i) => s.indexed ? '${s.command}${i + 1}' : s.command;
      if (s.indexed) {
        for (var i = 0; i < s.defaultKeys.length; i++) {
          final current = i < now.length ? now[i] : '';
          if (current == s.defaultKeys[i]) continue;
          entries.add({'key': s.defaultKeys[i], 'command': '-${commandAt(i)}'});
          if (current.isNotEmpty) entries.add({'key': current, 'command': commandAt(i)});
        }
      } else {
        for (final k in s.defaultKeys.where((k) => !now.contains(k))) {
          entries.add({'key': k, 'command': '-${s.command}'});
        }
        for (final k in now.where((k) => !s.defaultKeys.contains(k))) {
          entries.add({'key': k, 'command': s.command});
        }
      }
    }
    return const JsonEncoder.withIndent('  ').convert(entries);
  }

  /// Reads a VS Code `keybindings.json` (comments and trailing commas allowed).
  ///
  /// As in VS Code, entries add keys on top of the defaults and `-command`
  /// entries remove a default key. `when` clauses are ignored.
  static KeybindingsImport importVsCode(String text) {
    final Object? decoded;
    try {
      decoded = jsonDecode(_stripJsonc(text));
    } on FormatException catch (e) {
      throw FormatException('Not valid JSON: ${e.message}');
    }
    if (decoded is! List) throw const FormatException('Expected a JSON array of keybindings');

    final keys = {for (final s in AppShortcut.values) s: List.of(s.defaultKeys)};
    var applied = 0;
    final ignored = <String>{};
    final unsupported = <String>{};
    for (final entry in decoded) {
      if (entry is! Map) continue;
      final key = entry['key'];
      final rawCommand = entry['command'];
      if (key is! String || rawCommand is! String) continue;
      final remove = rawCommand.startsWith('-');
      final command = remove ? rawCommand.substring(1) : rawCommand;
      final target = AppShortcut.forCommand(command);
      if (target == null) {
        ignored.add(command);
        continue;
      }
      final binding = KeyBinding.parse(key);
      if (binding == null) {
        unsupported.add(key);
        continue;
      }
      final (shortcut, index) = target;
      final list = keys[shortcut]!;
      if (index != null) {
        if (remove) {
          if (list[index] == binding.vsCode) list[index] = '';
        } else {
          list[index] = binding.vsCode;
        }
      } else if (remove) {
        list.remove(binding.vsCode);
      } else if (!list.contains(binding.vsCode)) {
        list.add(binding.vsCode);
      }
      applied++;
    }

    final overrides = {
      for (final s in AppShortcut.values)
        if (!_sameKeys(keys[s]!, s.defaultKeys)) s.name: keys[s]!,
    };
    return KeybindingsImport(
      keymap: Keymap(overrides),
      applied: applied,
      ignoredCommands: ignored.toList(),
      unsupportedKeys: unsupported.toList(),
    );
  }

  static bool _sameKeys(List<String> a, List<String> b) =>
      a.length == b.length && Iterable.generate(a.length).every((i) => a[i] == b[i]);

  /// Removes `//` and `/* */` comments and trailing commas outside strings.
  static String _stripJsonc(String text) {
    final out = StringBuffer();
    var i = 0;
    var inString = false;
    while (i < text.length) {
      final c = text[i];
      if (inString) {
        out.write(c);
        if (c == '\\' && i + 1 < text.length) {
          out.write(text[i + 1]);
          i += 2;
          continue;
        }
        if (c == '"') inString = false;
        i++;
      } else if (c == '"') {
        inString = true;
        out.write(c);
        i++;
      } else if (text.startsWith('//', i)) {
        while (i < text.length && text[i] != '\n') {
          i++;
        }
      } else if (text.startsWith('/*', i)) {
        final end = text.indexOf('*/', i + 2);
        i = end < 0 ? text.length : end + 2;
      } else {
        out.write(c);
        i++;
      }
    }
    return out.toString().replaceAllMapped(RegExp(r',(\s*[\]}])'), (m) => m[1]!);
  }
}

/// The result of importing a VS Code `keybindings.json`.
class KeybindingsImport {
  const KeybindingsImport({
    required this.keymap,
    required this.applied,
    required this.ignoredCommands,
    required this.unsupportedKeys,
  });

  final Keymap keymap;

  /// Entries that changed an Alembra shortcut.
  final int applied;

  /// VS Code commands with no Alembra equivalent.
  final List<String> ignoredCommands;

  /// Keys Alembra cannot bind.
  final List<String> unsupportedKeys;
}

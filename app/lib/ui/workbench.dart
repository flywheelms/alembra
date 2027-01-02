import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';

import '../platform/window_mode.dart';
import '../data/firestore/config_sync.dart';
import '../state/app_state.dart';
import 'activity_bar.dart';
import 'command_palette.dart';
import 'help/core_help.dart';
import 'keyboard_shortcuts.dart';
import 'settings_dialog.dart';
import 'sign_in_screen.dart';
import 'status_bar.dart';
import 'unsaved_changes_dialog.dart';
import 'views/account_view.dart';
import 'views/consultation_view.dart';
import 'views/dataset_view.dart';
import 'views/distillation_view.dart';
import 'views/local_device_doctor.dart';
import 'views/memory_view.dart';
import 'views/roster_view.dart';
import 'views/stewardship_view.dart';
import 'views/training_view.dart';
import 'widgets/common.dart';

/// Below this width, Panel 2 becomes an overlay instead of a column (Q21).
const narrowBreakpoint = 840.0;

/// The VS Code–style workbench: Panels 1–4 (docs/UX_Layout.md).
class Workbench extends StatefulWidget {
  const Workbench({super.key});

  @override
  State<Workbench> createState() => _WorkbenchState();
}

class _WorkbenchState extends State<Workbench> {
  /// Panel 2's width, until the user drags the splitter: wide enough for the
  /// Model Library's category names, and [_defaultSideRoom] wider so longer
  /// titles fit (at least [_minDefaultSideWidth]).
  double? _sideWidth;

  static const _defaultSideRoom = 1.2;
  static const _minDefaultSideWidth = 360.0;
  static const _maxSideWidth = 520.0;

  static (Widget, Widget) _panelsFor(AppView v) => switch (v) {
    AppView.roster => (const RosterList(), const RosterDetail()),
    AppView.consultation => (const ConversationTree(), const ConsultationDetail()),
    AppView.distillation => (const DistillationList(), const DistillationDetail()),
    AppView.dataset => (const DatasetList(), const DatasetDetail()),
    AppView.training => (const PipelineList(), const PipelineDetail()),
    AppView.memory => (const MemorySourceList(), const MemoryDetail()),
    AppView.stewardship => (const StewardQueue(), const StewardDetail()),
    AppView.account => (const AccountList(), const AccountDetail()),
  };

  /// First key of a chord the user pressed, waiting for its second key.
  KeyStroke? _chordPrefix;
  Timer? _chordTimer;

  final _sideScope = FocusScopeNode(debugLabel: 'Panel 2');
  final _detailScope = FocusScopeNode(debugLabel: 'Panel 3');
  final _composerFocus = FocusNode(debugLabel: 'Composer');

  @override
  void initState() {
    super.initState();
    // The app opens with focus in Panel 2, beside the view Panel 1 shows, as
    // after that view's shortcut.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = context.getInheritedWidgetOfExactType<AppScope>()?.notifier;
      if (state != null && state.sidePanelVisible) _focusSideScope();
      if (state != null && state.offerGettingStarted) {
        state.gettingStartedOffered();
        unawaited(
          showDialog<void>(
            context: context,
            builder: (_) => gettingStartedDialog(
              state.keymap,
              onDontShowAgain: state.canDismissGettingStarted ? () => unawaited(state.dismissGettingStarted()) : null,
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _chordTimer?.cancel();
    _sideScope.dispose();
    _detailScope.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  /// What each shortcut does. The switch is exhaustive, so every entry in the
  /// [AppShortcut] registry must have a handler here (or be bound by the composer).
  /// The argument is the key's position, used by indexed shortcuts (Alt+1 … Alt+9).
  void Function(int index)? _handler(AppShortcut s, AppState state) {
    void inConsultation(void Function() f) {
      if (state.view == AppView.consultation) f();
    }

    return switch (s) {
      AppShortcut.commandPalette => (_) => showCommandPalette(context, run: (s) => _handler(s, state)?.call(0)),
      AppShortcut.quickOpen => (_) => showQuickOpen(context),
      AppShortcut.recentConversations => (_) => showRecentConversations(context),
      AppShortcut.searchHistory => (_) => showSearchHistory(context),
      AppShortcut.openSettings => (_) => showSettingsDialog(context),
      AppShortcut.keyboardShortcuts => (_) => showKeyboardShortcuts(context),
      AppShortcut.toggleSidePanel => (_) => state.toggleSidePanel(),
      AppShortcut.focusSidePanel => (_) => _focusSidePanel(state),
      AppShortcut.focusDetail => (_) => _focusDetail(state),
      AppShortcut.showConsultation => (_) => _show(state, AppView.consultation),
      AppShortcut.showDistillation => (_) => _show(state, AppView.distillation),
      AppShortcut.save => (_) {
        if (state.view == AppView.distillation) saveDistillation(context);
        inConsultation(() {
          if (state.section == ConsultationSection.refinement) saveRefinement(context);
        });
      },
      AppShortcut.showRoster => (_) => _show(state, AppView.roster),
      AppShortcut.showDataset => (_) => _show(state, AppView.dataset),
      AppShortcut.showTraining => (_) => _show(state, AppView.training),
      AppShortcut.showAccount => (_) => _show(state, AppView.account),
      AppShortcut.newConversation => (_) {
        if (state.canStartConsultation) state.newConversation();
      },
      AppShortcut.sendPrompt => null,
      AppShortcut.stopResponses => (_) => inConsultation(() {
        state.stopConsultation();
      }),
      // The response tabs in the Consultation view; elsewhere, the horizontal
      // tabs Panel 3 shows, such as Manage OpenRouter Models'.
      AppShortcut.responseAtIndex =>
        (i) => state.view == AppView.consultation ? state.selectResponse(i) : TabShortcuts.show(i),
      AppShortcut.nextTab => (_) => inConsultation(() => _cycleTab(state, 1)),
      AppShortcut.previousTab => (_) => inConsultation(() => _cycleTab(state, -1)),
      AppShortcut.tabAtIndex => (i) => inConsultation(() => _showTab(state, i)),
      AppShortcut.toggleLayout => (_) => inConsultation(state.toggleLayout),
      AppShortcut.zoomIn => (_) => state.zoomBy(1),
      AppShortcut.zoomOut => (_) => state.zoomBy(-1),
      AppShortcut.zoomReset => (_) => state.resetZoom(),
      AppShortcut.fullScreen => (_) => toggleFullScreen(),
      AppShortcut.quit => (_) => state.onWeb ? _signOutFromQuit(state) : quitApp(),
    };
  }

  /// Ctrl+Q in a browser: a page cannot close its own tab, so Quit ends the
  /// session instead, signing out to the Google sign-in page, from which the
  /// user can sign in again later or with another account (personal or
  /// work). Unsaved changes are listed first, as when the desktop app quits.
  Future<void> _signOutFromQuit(AppState state) async {
    final changes = state.unsavedChanges;
    if (changes.isNotEmpty) {
      if (!await showUnsavedChangesDialog(context, changes, leaving: UnsavedLeaving.signOut)) return;
      await state.discardAllUnsaved();
    }
    await state.signOut();
  }

  /// Shows [v] with Panel 2 open and focused, like VS Code's view shortcuts,
  /// so keys for the panel with focus act on it next: `Ctrl+Shift+C` then
  /// `Ctrl+Alt+2` shows Pinned.
  ///
  /// Like a click on its glyph, the shortcut of the view already shown
  /// toggles Panel 2: pressed again and again, it hides and shows Panel 2,
  /// and focus goes to Panel 3 while Panel 2 is hidden.
  void _show(AppState state, AppView v) {
    if (v != AppView.account && !state.visibleViews.contains(v)) return;
    state.setView(v);
    // After the frame that builds the view's Panel 2, or hides it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (state.sidePanelVisible) {
        _focusSideScope();
      } else {
        _focusDetail(state);
      }
    });
  }

  void _focusSideScope() {
    _sideScope.requestFocus();
    if (_sideScope.focusedChild != null) return;
    // The view's list (Consultations, or the configuration's sections), so
    // its arrow keys work at once.
    final list = switch (AppScope.of(context).view) {
      AppView.distillation => DistillationList.listFocus,
      _ => ConversationTree.listFocus,
    };
    list != null && list.context != null ? list.requestFocus() : _sideScope.nextFocus();
  }

  /// Whether Panel 2 has focus; otherwise the vertical-tab shortcuts act on Panel 3.
  bool get _sidePanelFocused => _sideScope.hasFocus;

  /// The next or previous vertical tab of the panel with focus.
  void _cycleTab(AppState state, int delta) {
    if (_sidePanelFocused && state.sidePanelVisible) {
      state.cycleCollaborationTab(delta);
    } else {
      state.cycleSection(delta);
    }
  }

  /// Vertical tab [index], counted from the top, of the panel with focus.
  void _showTab(AppState state, int index) {
    if (_sidePanelFocused && state.sidePanelVisible) {
      if (index < CollaborationTab.values.length) state.showCollaborationTab(CollaborationTab.values[index]);
    } else if (index < ConsultationSection.values.length && state.selectedTurn != null) {
      state.selectSection(ConsultationSection.values[index]);
    }
  }

  void _focusSidePanel(AppState state) {
    if (state.sidePanelVisible) {
      _focusSideScope();
    } else {
      state.toggleSidePanel();
      WidgetsBinding.instance.addPostFrameCallback((_) => _focusSideScope());
    }
  }

  void _focusDetail(AppState state) {
    if (state.view == AppView.consultation) {
      _composerFocus.requestFocus();
      return;
    }
    _detailScope.requestFocus();
    if (_detailScope.focusedChild == null) _detailScope.nextFocus();
  }

  void _endChord(AppState state) {
    _chordTimer?.cancel();
    _chordPrefix = null;
    state.setPendingChord(null);
  }

  /// Builds the key bindings from the user's keymap. Later shortcuts in
  /// [Keymap.bindingOrder] win, so a key the user assigned beats a default.
  Map<ShortcutActivator, VoidCallback> _shortcuts(AppState state) {
    final keymap = state.keymap;
    final single = <KeyStroke, VoidCallback>{};
    final chords = <KeyStroke, Map<KeyStroke, VoidCallback>>{};
    for (final s in keymap.bindingOrder) {
      final handler = _handler(s, state);
      if (handler == null) continue;
      for (final (i, b) in keymap.of(s).indexed) {
        if (b == null) continue;
        void run() => handler(i);
        if (b.isChord) {
          (chords[b.strokes.first] ??= {})[b.strokes.last] = run;
        } else {
          single[b.strokes.first] = run;
        }
      }
    }
    // A digit key also works on the numeric keypad, unless the keypad key has
    // its own shortcut (Ctrl+NumPad0 resets zoom). On
    // Windows, Alt with keypad digits types a character (Alt+0233 is é), so an
    // Alt shortcut without Ctrl keeps to the top row there.
    bool twinAllowed(KeyStroke t) => !(defaultTargetPlatform == TargetPlatform.windows && t.alt && !t.ctrl);
    for (final stroke in [...single.keys]) {
      final twin = stroke.numpadTwin;
      if (twin != null && twinAllowed(twin) && !single.containsKey(twin) && !chords.containsKey(twin)) {
        single[twin] = single[stroke]!;
      }
    }
    for (final second in chords.values) {
      for (final stroke in [...second.keys]) {
        final twin = stroke.numpadTwin;
        if (twin != null && twinAllowed(twin) && !second.containsKey(twin)) second[twin] = second[stroke]!;
      }
    }
    final strokes = {...single.keys, ...chords.keys, for (final m in chords.values) ...m.keys};
    return {
      for (final stroke in strokes)
        stroke.activator: () {
          final pending = _chordPrefix;
          if (pending != null) {
            // As in VS Code, the key after a chord prefix either completes the chord or is dropped.
            _endChord(state);
            chords[pending]?[stroke]?.call();
            return;
          }
          if (chords.containsKey(stroke)) {
            _chordPrefix = stroke;
            state.setPendingChord(stroke.label);
            _chordTimer?.cancel();
            _chordTimer = Timer(const Duration(seconds: 3), () => _endChord(state));
            return;
          }
          single[stroke]?.call();
        },
    };
  }

  /// Explains a Local Model Gateway that does not fit this client in a modal,
  /// once for each mismatch; the Doctor offers it again.
  void _explainLocalModelGatewayMismatch(AppState state) {
    final m = state.localModelGatewayMismatch;
    if (m == null || m.key == state.explainedLocalModelGatewayMismatch) return;
    state.markLocalModelGatewayMismatchExplained(m);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && state.localModelGatewayMismatch?.key == m.key) {
        unawaited(showLocalModelGatewayMismatch(context, m));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final (side, detail) = _panelsFor(state.view);
    _explainLocalModelGatewayMismatch(state);

    return WorkbenchFocus(
      composer: _composerFocus,
      child: CallbackShortcuts(
        bindings: _shortcuts(state),
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Column(
              children: [
                if (state.services.publicPreview)
                  const PreviewBanner()
                else if (state.uxReview)
                  PreviewBanner(
                    message: PreviewBanner.uxReviewMessage,
                    action: TextButton(
                      key: const Key('banner-initial-setup'),
                      onPressed: state.showInitialSetup,
                      child: const Text('Initial Setup'),
                    ),
                  ),
                if (state.showReauthPrompt)
                  const ReauthPrompt()
                else if (state.showFirestorePrompt)
                  FirestorePrompt(problem: state.firestoreAttention!),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < narrowBreakpoint;
                      final defaultWidth = (libraryPanelWidth(context) * _defaultSideRoom)
                          .clamp(_minDefaultSideWidth, _maxSideWidth)
                          .toDouble();
                      final sideWidth = _sideWidth ?? defaultWidth;
                      final sidePanel = SizedBox(
                        width: narrow ? defaultWidth : sideWidth,
                        child: Material(
                          color: theme.colorScheme.surfaceContainerLow,
                          child: _FocusOnPointerDown(
                            scope: _sideScope,
                            child: FocusScope(
                              node: _sideScope,
                              child: PanelSlot(
                                number: 2,
                                focus: AppShortcut.focusSidePanel,
                                child: KeyedSubtree(key: ValueKey('side-${state.view}'), child: side),
                              ),
                            ),
                          ),
                        ),
                      );
                      final detailPanel = _FocusOnPointerDown(
                        scope: _detailScope,
                        child: FocusScope(
                          node: _detailScope,
                          child: PanelSlot(
                            number: 3,
                            focus: AppShortcut.focusDetail,
                            child: KeyedSubtree(key: ValueKey('detail-${state.view}'), child: detail),
                          ),
                        ),
                      );

                      if (narrow) {
                        return Row(
                          children: [
                            const ActivityBar(),
                            Expanded(
                              child: Stack(
                                children: [
                                  Positioned.fill(child: detailPanel),
                                  if (state.sidePanelVisible) ...[
                                    Positioned.fill(
                                      child: GestureDetector(
                                        onTap: state.toggleSidePanel,
                                        child: const ColoredBox(color: Colors.black38),
                                      ),
                                    ),
                                    Positioned(
                                      top: 0,
                                      bottom: 0,
                                      left: 0,
                                      child: Material(elevation: 8, child: sidePanel),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        );
                      }

                      return Row(
                        children: [
                          const ActivityBar(),
                          if (state.sidePanelVisible) ...[
                            sidePanel,
                            _Splitter(
                              onDrag: (dx) => setState(() => _sideWidth = (sideWidth + dx).clamp(200, _maxSideWidth)),
                            ),
                          ] else
                            VerticalDivider(width: 1, color: theme.dividerColor),
                          Expanded(child: detailPanel),
                        ],
                      );
                    },
                  ),
                ),
                const StatusBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Focus targets the workbench shortcuts move to (`Ctrl+3` focuses [composer]).
class WorkbenchFocus extends InheritedWidget {
  const WorkbenchFocus({super.key, required this.composer, required super.child});

  final FocusNode composer;

  static WorkbenchFocus? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<WorkbenchFocus>();

  @override
  bool updateShouldNotify(WorkbenchFocus old) => composer != old.composer;
}

/// Draggable divider between Panels 2 and 3.
class _Splitter extends StatelessWidget {
  const _Splitter({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.resizeColumn,
    child: GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
      child: SizedBox(
        width: 5,
        child: Center(child: VerticalDivider(width: 1, color: Theme.of(context).dividerColor)),
      ),
    ),
  );
}

/// Gives a panel keyboard focus when the user clicks or taps anywhere in it,
/// as the user expects of "the panel with focus": most of a panel (rows, tabs,
/// empty space) takes no focus of its own, so without this a click left focus
/// in the other panel, and keys such as Ctrl+PageDown acted there. Focus
/// already inside the panel stays where it is, and a field clicked still takes
/// focus itself.
class _FocusOnPointerDown extends StatelessWidget {
  const _FocusOnPointerDown({required this.scope, required this.child});

  final FocusScopeNode scope;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) {
      if (!scope.hasFocus) scope.requestFocus();
    },
    child: child,
  );
}

/// Says why syncing stopped on the web: as a security precaution, Google has
/// web apps re-authorize their sign-in token about every hour. **Re-authorize**
/// renews it from this click and reconnects Drive and Firestore.
class ReauthPrompt extends StatelessWidget {
  const ReauthPrompt({super.key});

  static const message =
      'For security, Google requires web apps to re-authorize your sign-in token about every hour. '
      'Re-authorize to keep syncing your consultations and settings.';

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.onErrorContainer;
    return Material(
      key: const Key('reauth-prompt'),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Row(
          children: [
            Icon(Icons.key_outlined, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: TextStyle(color: color, fontSize: 12)),
            ),
            TextButton(
              key: const Key('reauth-prompt-go'),
              onPressed: state.allowGoogleAccess,
              child: const Text('Re-authorize'),
            ),
            IconButton(
              key: const Key('reauth-prompt-dismiss'),
              tooltip: 'Dismiss',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              color: color,
              onPressed: state.dismissReauthPrompt,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tells the user, after signing in, that their settings and Model Library
/// are not following them to their other devices, and leads to the Account
/// view's Firestore section (D75).
class FirestorePrompt extends StatelessWidget {
  const FirestorePrompt({super.key, required this.problem});

  final FirestoreState problem;

  static String message(FirestoreState problem) => switch (problem) {
    FirestoreState.notConfigured => 'Your settings and Model Library stay on this device until you connect Firestore.',
    FirestoreState.accessNeeded =>
      'Alembra needs your permission to use Firestore, so your settings follow you to every device.',
    FirestoreState.notSetUp =>
      'Firestore is not set up in your Google Cloud project, so your settings stay on this device.',
    _ => 'Firestore could not be used, so your settings stay on this device.',
  };

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.onErrorContainer;
    return Material(
      key: const Key('firestore-prompt'),
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Row(
          children: [
            Icon(Icons.cloud_off_outlined, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message(problem), style: TextStyle(color: color, fontSize: 12)),
            ),
            TextButton(
              key: const Key('firestore-prompt-open'),
              onPressed: state.openFirestoreSettings,
              child: const Text('Open Account'),
            ),
            IconButton(
              key: const Key('firestore-prompt-dismiss'),
              tooltip: 'Dismiss',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              color: color,
              onPressed: state.dismissFirestorePrompt,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

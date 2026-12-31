import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';

import 'platform/leave_guard.dart';
import 'state/app_state.dart';
import 'ui/brand.dart';
import 'ui/initial_setup_screen.dart';
import 'ui/sign_in_screen.dart';
import 'ui/unsaved_changes_dialog.dart';
import 'ui/workbench.dart';

/// Memory Amber: the brand color for retained memory and saved Refinements (docs/BrandGuidelines.md).
const _seed = AlembraColors.memory;

/// Alembra is dark only: the Roster Palette's chip and outline colors are
/// specified for dark surfaces (docs/BrandGuidelines.md, section 8).
ThemeData _theme() {
  // Every error shows in Alembra Red, the brand red; error banners use a
  // deep shade of it with a pale tint for their text.
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: Brightness.dark).copyWith(
    error: AlembraColors.red,
    onError: AlembraColors.paper,
    errorContainer: AlembraColors.redDeep,
    onErrorContainer: AlembraColors.redPale,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    visualDensity: VisualDensity.compact,
    dividerColor: scheme.outlineVariant.withValues(alpha: 0.6),
    scaffoldBackgroundColor: scheme.surface,
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
  );
}

/// Root widget of the Alembra client.
class AlembraApp extends StatefulWidget {
  const AlembraApp({super.key, required this.services, this.simulateWeb});

  final Services services;

  /// Runs as the web or desktop version regardless of the platform (tests).
  final bool? simulateWeb;

  @override
  State<AlembraApp> createState() => _AlembraAppState();
}

class _AlembraAppState extends State<AlembraApp> {
  late final AppState _state = AppState(widget.services)
    ..simulateWeb = widget.simulateWeb
    ..load();

  /// Stops the Local Model Gateway the app started when the window closes. It
  /// also exits on its own once the app has gone, should the app be killed.
  ///
  /// Ollama is scanned again when the window comes back to the front, and
  /// every [AppState.ollamaRescanInterval] while the app is open, so models
  /// pulled or deleted outside Alembra show up in the Model Inventory. The
  /// Personal Knowledge Cloud's cost this month is asked for again then too,
  /// and every [AppState.cloudCostRefreshInterval].
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(
    onExitRequested: () async {
      // Unsaved changes are listed first, each a link to it; the app closes
      // only if the user closes anyway (D118).
      if (!await _closeAnyway()) return AppExitResponse.cancel;
      await _state.stopLocalModelGateway();
      return AppExitResponse.exit;
    },
    onResume: () {
      _rescan();
      _refreshCost();
    },
  );

  final _navigator = GlobalKey<NavigatorState>();

  /// Whether the app may close: true when nothing is unsaved, or the user
  /// chose to close without saving.
  Future<bool> _closeAnyway() async {
    final changes = _state.loaded ? _state.unsavedChanges : const <UnsavedChange>[];
    final context = _navigator.currentContext;
    if (changes.isEmpty || context == null) return true;
    final discard = await showUnsavedChangesDialog(context, changes, leaving: UnsavedLeaving.quit);
    if (discard) await _state.discardAllUnsaved();
    return discard;
  }

  /// On the web: the browser asks before the tab is closed or reloaded while
  /// something is unsaved, then the list shows if the user stays.
  late final void Function() _stopGuarding = guardLeaving(
    hasUnsaved: () => _state.loaded && _state.unsavedChanges.isNotEmpty,
    stayed: () {
      final changes = _state.unsavedChanges;
      final context = _navigator.currentContext;
      if (changes.isNotEmpty && context != null && mounted) {
        unawaited(
          showUnsavedChangesDialog(context, changes, leaving: UnsavedLeaving.stayed).then((discard) {
            if (discard) return _state.discardAllUnsaved();
          }),
        );
      }
    },
  );

  late final Timer _rescanTimer = Timer.periodic(AppState.ollamaRescanInterval, (_) => _rescan());

  /// The Personal Knowledge Cloud's cost this month, asked for again.
  late final Timer _costTimer = Timer.periodic(AppState.cloudCostRefreshInterval, (_) => _refreshCost());

  void _rescan() {
    if (_state.loaded) unawaited(_state.rescanOllama());
  }

  void _refreshCost() {
    if (_state.loaded) unawaited(_state.refreshCloudCost());
  }

  @override
  void initState() {
    super.initState();
    _lifecycle;
    _stopGuarding;
    _rescanTimer;
    _costTimer;
  }

  @override
  void dispose() {
    _rescanTimer.cancel();
    _costTimer.cancel();
    _lifecycle.dispose();
    _stopGuarding();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: _state,
    child: ListenableBuilder(
      listenable: _state,
      builder: (context, _) => MaterialApp(
        navigatorKey: _navigator,
        title: 'Alembra',
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        themeMode: ThemeMode.dark,
        builder: (context, child) => _Zoom(factor: _state.zoomFactor, child: child!),
        home: switch (_state) {
          AppState(loaded: false) => const Scaffold(body: Center(child: AlembraMark(size: 96))),
          AppState(setupRequired: true) => const InitialSetupScreen(),
          AppState(signInRequired: true) => const SignInScreen(),
          AppState(continueRequired: true) => const ContinueScreen(),
          _ => const Workbench(),
        },
      ),
    ),
  );
}

/// Scales the whole window, as VS Code's zoom does (Ctrl+= / Ctrl+-).
class _Zoom extends StatelessWidget {
  const _Zoom({required this.factor, required this.child});

  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (factor == 1) return child;
    final media = MediaQuery.of(context);
    final size = media.size / factor;
    return MediaQuery(
      data: media.copyWith(size: size),
      child: FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox(width: size.width, height: size.height, child: child),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'domain/models.dart';
import 'state/app_state.dart';
import 'ui/brand.dart';
import 'ui/workbench.dart';

/// Memory Amber: the brand color for retained memory and Winners (docs/BrandGuidelines.md).
const _seed = AlembraColors.memory;

ThemeData _theme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: b);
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
  const AlembraApp({super.key, required this.services});

  final Services services;

  @override
  State<AlembraApp> createState() => _AlembraAppState();
}

class _AlembraAppState extends State<AlembraApp> {
  late final AppState _state = AppState(widget.services)..load();

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    state: _state,
    child: ListenableBuilder(
      listenable: _state,
      builder: (context, _) => MaterialApp(
        title: 'Alembra',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: switch (_state.config.theme) {
          ThemeChoice.system => ThemeMode.system,
          ThemeChoice.light => ThemeMode.light,
          ThemeChoice.dark => ThemeMode.dark,
        },
        builder: (context, child) => _Zoom(factor: _state.zoomFactor, child: child!),
        home: _state.loaded ? const Workbench() : const Scaffold(body: Center(child: AlembraMark(size: 96))),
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

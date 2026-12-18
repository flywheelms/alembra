import 'package:flutter/material.dart';

import '../domain/models.dart';

/// The Roster Palette (docs/BrandGuidelines.md). Keep in step with
/// assets/branding/source/build.py.
abstract final class AlembraColors {
  /// Team Cobalt: Team LLMs.
  static const team = Color(0xFF2F62F0);

  /// Local Emerald: local open-weight models.
  static const local = Color(0xFF1FCB95);

  /// Frontier Coral: frontier cloud models.
  static const frontier = Color(0xFFDE3F4C);

  /// Memory Amber: retained memory and Winners; the app's seed color.
  static const memory = Color(0xFFF7AA2A);

  /// Memory Amber Deep: the drop's Preference Pair facet.
  static const memoryDeep = Color(0xFFCF7A0A);

  static const ink = Color(0xFF0F172A);
  static const paper = Color(0xFFFFFFFF);
}

extension ModelSourceBrand on ModelSource {
  /// The brand color of each model source, as in the mark.
  Color get brandColor => switch (this) {
    ModelSource.local => AlembraColors.local,
    ModelSource.frontier => AlembraColors.frontier,
    ModelSource.team => AlembraColors.team,
  };
}

/// The Alembra mark, drawn from the same geometry as assets/branding/alembra-mark.svg.
class AlembraMark extends StatelessWidget {
  const AlembraMark({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Alembra',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(small: size < 48),
    ),
  );
}

/// Draws the full mark, or below 48 px the small mark: no apex gaps and a
/// one-color drop, since the gaps and facets blur at that size
/// (docs/BrandGuidelines.md).
class _MarkPainter extends CustomPainter {
  _MarkPainter({required this.small});

  final bool small;

  static Path _poly(List<double> p) {
    final path = Path()..moveTo(p[0], p[1]);
    for (var i = 2; i < p.length; i += 2) {
      path.lineTo(p[i], p[i + 1]);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120);
    void fill(Path path, Color color) => canvas.drawPath(path, Paint()..color = color);
    fill(_poly([48, 12, 60, 44, 36, 108, 12, 108]), AlembraColors.team);
    fill(_poly([72, 12, 108, 108, 84, 108, 60, 44]), AlembraColors.local);
    final bottom = Rect.fromCircle(center: const Offset(60, 89), radius: 11);
    if (small) {
      fill(_poly([48, 12, 72, 12, 60, 44]), AlembraColors.frontier);
      fill(
        Path()
          ..moveTo(60, 58)
          ..cubicTo(65, 66, 71, 78, 71, 89)
          ..arcTo(bottom, 0, 3.14159265, false)
          ..cubicTo(49, 78, 55, 66, 60, 58)
          ..close(),
        AlembraColors.memory,
      );
      return;
    }
    fill(_poly([51.2, 12, 68.8, 12, 60, 35.5]), AlembraColors.frontier);
    fill(
      Path()
        ..moveTo(60, 58)
        ..cubicTo(55, 66, 49, 78, 49, 89)
        ..arcTo(bottom, 3.14159265, -1.5707963, false)
        ..close(),
      AlembraColors.memory,
    );
    fill(
      Path()
        ..moveTo(60, 58)
        ..cubicTo(65, 66, 71, 78, 71, 89)
        ..arcTo(bottom, 0, 1.5707963, false)
        ..close(),
      AlembraColors.memoryDeep,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => oldDelegate.small != small;
}

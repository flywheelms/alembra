import 'package:flutter/material.dart';

/// The Distillation: two overlapping rings, with the lens where they overlap
/// filled. What the answers share, drawn out of them. Drawn on Material's
/// 24-unit icon grid with 2-unit strokes, so it matches the other outlined
/// icons at any size; sized and colored like an [Icon]. Used for the
/// Distillation Configuration view in Panel 1 and the Distillation tab of the
/// Consultation panel.
class DistillationIcon extends StatelessWidget {
  const DistillationIcon({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    return CustomPaint(key: const ValueKey('distillation-icon'), size: Size.square(s), painter: _RingsPainter(c));
  }
}

class _RingsPainter extends CustomPainter {
  const _RingsPainter(this.color);

  final Color color;

  // The upper-left ring and the lower-right one, each of radius 7, so that
  // with their strokes they span the grid from 1 to 23.
  static const _a = Offset(9, 9);
  static const _b = Offset(15, 15);
  static const _r = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas
      ..drawCircle(_a, _r, pen)
      ..drawCircle(_b, _r, pen);
    // The lens: where the rings' outer edges overlap.
    final lens = Path.combine(
      PathOperation.intersect,
      Path()..addOval(Rect.fromCircle(center: _a, radius: _r + 1)),
      Path()..addOval(Rect.fromCircle(center: _b, radius: _r + 1)),
    );
    canvas.drawPath(lens, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.color != color;
}

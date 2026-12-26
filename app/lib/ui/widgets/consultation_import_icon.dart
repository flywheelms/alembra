import 'package:flutter/material.dart';

/// Import a consultation: the Consultation view's two speech bubbles (as in
/// [Icons.forum_outlined]) with a right-pointing arrow entering the front one,
/// after the standard "file with an arrow entering it" import glyph. Drawn on
/// Material's 24-unit icon grid with 2-unit strokes, so it matches the other
/// outlined icons at any size. Sized and colored like an [Icon].
class ConsultationImportIcon extends StatelessWidget {
  const ConsultationImportIcon({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final c = color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    return CustomPaint(size: Size.square(s), painter: _ImportPainter(c));
  }
}

class _ImportPainter extends CustomPainter {
  const _ImportPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // The front bubble, its left side open where the arrow enters, with its
    // tail at the bottom left.
    canvas.drawPath(
      Path()
        ..moveTo(8, 5.5)
        ..lineTo(8, 4)
        ..lineTo(19, 4)
        ..lineTo(19, 13)
        ..lineTo(11, 13)
        ..lineTo(8, 16)
        ..lineTo(8, 11.5),
      pen,
    );

    // The bubble behind it, showing at the right and below, with its tail at
    // the bottom right.
    canvas.drawPath(
      Path()
        ..moveTo(21, 8)
        ..lineTo(22, 8)
        ..lineTo(22, 21)
        ..lineTo(19, 18)
        ..lineTo(11, 18)
        ..lineTo(11, 16.5),
      pen,
    );

    // The arrow, entering the front bubble through its open side.
    canvas.drawPath(
      Path()
        ..moveTo(1.5, 8.5)
        ..lineTo(14, 8.5)
        ..moveTo(11.25, 5.75)
        ..lineTo(14, 8.5)
        ..lineTo(11.25, 11.25),
      pen,
    );
  }

  @override
  bool shouldRepaint(_ImportPainter old) => old.color != color;
}

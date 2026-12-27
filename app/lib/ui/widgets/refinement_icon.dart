import 'package:flutter/material.dart';

import '../brand.dart';

/// The Refinement: the drop of the Alembra logo, divided down the middle as
/// the logo's drop is divided into its two facets. Drawn on Material's
/// 24-unit icon grid with 2-unit strokes, so it matches the other outlined
/// icons at any size, and sized like an [Icon].
///
/// Memory Amber, because the Refinement is the knowledge the user retains.
/// Status is shown by shape as well as color (D40): an outline, bisected,
/// until a Refinement is saved; then [saved] fills it with the logo's two
/// facets, Memory Amber (Refinements, the SFT signal) and Memory Amber Deep
/// (Preference Pairs, the DPO signal).
class RefinementIcon extends StatelessWidget {
  const RefinementIcon({super.key, this.size, this.saved = false, this.color});

  final double? size;

  /// A Refinement is saved: the drop is filled.
  final bool saved;

  /// The outline's color; Memory Amber when not given. A saved drop always
  /// uses the logo's two ambers.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final s = size ?? IconTheme.of(context).size ?? 24;
    return Semantics(
      label: saved ? 'Refinement saved' : 'Refinement',
      child: CustomPaint(
        key: ValueKey(saved ? 'refinement-icon-saved' : 'refinement-icon'),
        size: Size.square(s),
        painter: _DropPainter(saved: saved, color: color ?? AlembraColors.memory),
      ),
    );
  }
}

class _DropPainter extends CustomPainter {
  const _DropPainter({required this.saved, required this.color});

  final bool saved;
  final Color color;

  // The drop: its tip at the top, its round base a circle of radius 6.5.
  static const _tip = Offset(12, 2.5);
  static const _bottom = Offset(12, 21.5);
  static const _left = Offset(5.5, 15);
  static const _right = Offset(18.5, 15);
  static const _radius = Radius.circular(6.5);

  /// The left half: down the left side and round the base to the bottom.
  static Path _leftHalf() => Path()
    ..moveTo(_tip.dx, _tip.dy)
    ..cubicTo(10.3, 5.2, 5.5, 10.4, _left.dx, _left.dy)
    ..arcToPoint(_bottom, radius: _radius, clockwise: false);

  /// The right half: from the bottom round the base and up the right side.
  static Path _rightHalf() => Path()
    ..moveTo(_bottom.dx, _bottom.dy)
    ..arcToPoint(_right, radius: _radius, clockwise: false)
    ..cubicTo(18.5, 10.4, 13.7, 5.2, _tip.dx, _tip.dy);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    Paint pen(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    if (saved) {
      // The logo's drop: the whole drop filled and outlined in Memory Amber,
      // then its right half again in Memory Amber Deep. Clipping makes the
      // seam a clean vertical line, and the filled drop exactly as large as
      // the outline.
      final drop = _leftHalf()..extendWithPath(_rightHalf(), Offset.zero);
      void draw(Color c) => canvas
        ..drawPath(drop, Paint()..color = c)
        ..drawPath(drop, pen(c));
      draw(AlembraColors.memory);
      canvas
        ..save()
        ..clipRect(const Rect.fromLTRB(12, 0, 24, 24));
      draw(AlembraColors.memoryDeep);
      canvas.restore();
      return;
    }
    final outline = pen(color);
    canvas
      ..drawPath(_leftHalf(), outline)
      ..drawPath(_rightHalf(), outline)
      // The bisector: where the logo's two facets meet.
      ..drawLine(_tip, _bottom, outline);
  }

  @override
  bool shouldRepaint(_DropPainter old) => old.saved != saved || old.color != color;
}

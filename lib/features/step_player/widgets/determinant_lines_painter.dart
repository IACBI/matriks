import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/theme/math_colors.dart';

/// Only draws factor relationships. Scalable, accessible formulas live in widgets.
///
/// Products marked + are green and products marked − are red, matching the
/// explanation below the matrix. Products already covered stay visible,
/// faded, so the learner can see which diagonals have been counted.
class DeterminantLinesPainter extends CustomPainter {
  /// A counted diagonal still shows which entries it joined, so it keeps
  /// 3:1 on every page; a thinner line sets it back instead.
  static const fadedAlpha = .72;

  final int rows;
  final int cols;
  final double cellWidth;
  final double cellHeight;
  final StepTransformation transformation;
  final double progress;
  final MathColors colors;

  /// When the first two columns are drawn again to the right of a 3×3
  /// matrix, the distance between the last real column and the first copy.
  /// Every Sarrus diagonal is then a straight line, as it is usually taught.
  /// Without copies the wrapped diagonals bend back inside the matrix.
  final double? copiedColumnsGap;

  /// Widest value in the matrix, as drawn. The ring around an entry is a
  /// circle until a long number needs it to stretch.
  final double valueWidth;

  /// Draw every product of the step at once, without motion: reduced motion
  /// and static steps still need to see which entries are multiplied.
  final bool showAll;

  const DeterminantLinesPainter({
    required this.rows,
    required this.cols,
    required this.cellWidth,
    required this.cellHeight,
    required this.transformation,
    required this.progress,
    required this.colors,
    this.copiedColumnsGap,
    this.valueWidth = 0,
    this.showAll = false,
  });

  /// The products the step draws: the cells of each and its sign's colour.
  List<(List<(int, int)>, Color)> get paths {
    final paths = <(List<(int, int)>, Color)>[];
    final trans = transformation;
    if (trans is DeterminantCrossProductTransformation &&
        rows == 2 &&
        cols == 2) {
      if (trans.phase != 2) paths.add(([(0, 0), (1, 1)], colors.positive));
      if (trans.phase != 1) paths.add(([(0, 1), (1, 0)], colors.negative));
    } else if (trans is DeterminantSarrusTransformation &&
        rows >= 3 &&
        cols >= 3) {
      final wrap = copiedColumnsGap == null;
      if (trans.phase != 2) {
        for (var i = 0; i < 3; i++) {
          paths.add((
            List.generate(3, (r) => (r, wrap ? (i + r) % 3 : i + r)),
            colors.positive,
          ));
        }
      }
      if (trans.phase != 1) {
        for (var i = 0; i < 3; i++) {
          paths.add((
            List.generate(3, (r) => (r, wrap ? (2 + i - r) % 3 : 2 + i - r)),
            colors.negative,
          ));
        }
      }
    }
    return paths;
  }

  double _x(int column) {
    final gap = copiedColumnsGap;
    if (gap == null || column < cols) return (column + .5) * cellWidth;
    return cols * cellWidth + gap + (column - cols + .5) * cellWidth;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final paths = this.paths;
    if (paths.isEmpty) return;
    final radius = math.min(cellWidth, cellHeight) * .34;
    Offset centre((int, int) cell) =>
        Offset(_x(cell.$2), (cell.$1 + .5) * cellHeight);
    if (showAll) {
      for (final (cells, color) in paths) {
        _drawPath(
          canvas,
          [for (final cell in cells) centre(cell)],
          color,
          1,
          radius,
        );
      }
      return;
    }
    if (progress <= 0) return;
    final scaled = progress.clamp(0.0, 1.0) * paths.length;
    final index = math.min(scaled.floor(), paths.length - 1);
    for (var p = 0; p <= index; p++) {
      final (cells, color) = paths[p];
      final local = (scaled - p).clamp(0.0, 1.0);
      // Traced, held for a moment, then set back to its counted look before
      // the next product or the result takes over.
      final counted = ((local - .88) / .12).clamp(0.0, 1.0);
      _drawPath(
        canvas,
        [for (final cell in cells) centre(cell)],
        color.withValues(alpha: 1 - (1 - fadedAlpha) * counted),
        (local / .75).clamp(0.0, 1.0),
        radius,
        stroke: 3 - 1.5 * counted,
      );
    }
  }

  void _drawPath(
    Canvas canvas,
    List<Offset> points,
    Color color,
    double reveal,
    double radius, {
    double stroke = 2,
  }) {
    final ring = Size(
      math.max(radius * 2, math.min(valueWidth + 10, cellWidth - 6)),
      radius * 2,
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    // Each factor is ringed as the line reaches it.
    final reached = reveal * (points.length - 1);
    for (var i = 0; i < points.length; i++) {
      final shown = ((reached - i) / .15 + (i == 0 ? 0 : 1)).clamp(0.0, 1.0);
      if (shown == 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: points[i],
            width: ring.width,
            height: ring.height,
          ),
          Radius.circular(radius),
        ),
        Paint()
          ..color = color.withValues(alpha: color.a * shown)
          ..strokeWidth = stroke
          ..style = PaintingStyle.stroke,
      );
    }
    // Leave a gap around each value so the line cannot obscure the number.
    for (var i = 0; i < points.length - 1; i++) {
      final delta = points[i + 1] - points[i];
      final length = delta.distance;
      final gap = _ringReach(delta / length, ring.width / 2 - radius, radius);
      if (length <= gap * 2) continue;
      final start = points[i] + delta / length * gap;
      final end = points[i + 1] - delta / length * gap;
      final segment = (reached - i).clamp(0.0, 1.0);
      // Round caps would leave a dot where a line has yet to start.
      if (segment == 0) break;
      canvas.drawLine(start, Offset.lerp(start, end, segment)!, paint);
    }
  }

  /// From a ring's centre to its edge along [direction]. The ring has
  /// straight sides [flat] long on either side of the centre, closed by half
  /// circles.
  static double _ringReach(Offset direction, double flat, double radius) {
    final dx = direction.dx.abs();
    final dy = direction.dy.abs();
    if (radius * dx <= flat * dy) return radius / dy;
    return flat * dx + math.sqrt(radius * radius - flat * flat * dy * dy);
  }

  @override
  bool shouldRepaint(covariant DeterminantLinesPainter old) =>
      old.rows != rows ||
      old.cols != cols ||
      old.cellWidth != cellWidth ||
      old.cellHeight != cellHeight ||
      old.transformation != transformation ||
      old.progress != progress ||
      old.colors != colors ||
      old.copiedColumnsGap != copiedColumnsGap ||
      old.valueWidth != valueWidth ||
      old.showAll != showAll;
}

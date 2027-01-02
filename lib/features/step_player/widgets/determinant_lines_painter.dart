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

  /// Widest and tallest value in the matrix, as drawn. The ring around an
  /// entry is a circle until a long number or a fraction needs it to stretch.
  final double valueWidth;
  final double valueHeight;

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
    this.valueHeight = 0,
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
      math.max(radius * 2, math.min(valueHeight + 10, cellHeight - 6)),
    );
    final corner = _ringCorner(ring);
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
          Radius.circular(corner),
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
      final gap = _ringReach(delta / length, ring, corner);
      if (length <= gap * 2) continue;
      final start = points[i] + delta / length * gap;
      final end = points[i + 1] - delta / length * gap;
      final segment = (reached - i).clamp(0.0, 1.0);
      // Round caps would leave a dot where a line has yet to start.
      if (segment == 0) break;
      // The first line starts while its ring is still fading in; at full
      // strength its cap would be a dot beside a number without a ring.
      final shown = i == 0 ? (segment / .45).clamp(0.0, 1.0) : 1.0;
      canvas.drawLine(
        start,
        Offset.lerp(start, end, segment)!,
        paint..color = color.withValues(alpha: color.a * shown),
      );
    }
  }

  /// The roundest corner of a [ring] that leaves the corners of the value
  /// inside free: a half circle around one line of digits, a tighter one
  /// around a wide fraction.
  double _ringCorner(Size ring) {
    final beside = math.max(0.0, (ring.width - valueWidth) / 2 - 2);
    final above = math.max(0.0, (ring.height - valueHeight) / 2 - 2);
    return math.min(
      ring.shortestSide / 2,
      beside + above + math.sqrt(2 * beside * above),
    );
  }

  /// From the centre of a [ring] to its edge along the unit vector
  /// [direction].
  static double _ringReach(Offset direction, Size ring, double corner) {
    final dx = direction.dx.abs();
    final dy = direction.dy.abs();
    final width = ring.width / 2;
    final height = ring.height / 2;
    if (width * dy <= (height - corner) * dx) return width / dx;
    if (height * dx <= (width - corner) * dy) return height / dy;
    final centre = Offset(width - corner, height - corner);
    final along = centre.dx * dx + centre.dy * dy;
    return along +
        math.sqrt(along * along - centre.distanceSquared + corner * corner);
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
      old.valueHeight != valueHeight ||
      old.showAll != showAll;
}

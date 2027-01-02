import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';

/// Draws the plane under the matrix [[a, b], [c, d]].
///
/// A faint copy of the untransformed grid stays behind the moving one so the
/// learner can compare before and after. [viewRadius] is how many units the
/// shorter side of the canvas spans from the centre; the screen derives it
/// from both endpoints of an animation, so the view does not zoom while the
/// grid moves.
class TransformGridPainter extends CustomPainter {
  final double a;
  final double b;
  final double c;
  final double d;

  /// Whether both basis vectors land on the same point, where the caller
  /// knows it exactly; otherwise it is read from the entries.
  final bool? basisCoincides;

  /// Whether the determinant is negative, where the caller knows it exactly.
  final bool? flipped;
  final MathColors colors;
  final Color gridColor;
  final Color axisColor;
  final Color ink;

  /// What the canvas is painted on.
  final Color surface;
  final double textScale;
  final double viewRadius;
  final Color iColor;
  final Color jColor;

  /// Unit directions of real eigenvectors of the target matrix, drawn as
  /// dashed lines through the origin.
  final List<Offset> eigenDirections;

  TransformGridPainter({
    required this.a,
    required this.b,
    required this.c,
    required this.d,
    this.basisCoincides,
    this.flipped,
    this.colors = MathColors.light,
    this.gridColor = const Color(0xFFD7DDE5),
    this.axisColor = const Color(0xFF7B8798),
    this.ink = const Color(0xFF202938),
    this.surface = AppTheme.surfaceLight,
    this.textScale = 1,
    this.viewRadius = 3.5,
    this.iColor = AppTheme.primaryBlue,
    Color? jColor,
    this.eigenDirections = const [],
  }) : jColor = jColor ?? colors.positive;

  @override
  void paint(Canvas canvas, Size size) {
    // A window can pass through a size with no room for the canvas; the
    // number of grid lines would be infinite.
    if (size.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final unitScale = math.min(size.width, size.height) / (2 * viewRadius);

    Offset toCanvas(double x, double y, {bool transformed = true}) {
      final tx = transformed ? a * x + b * y : x;
      final ty = transformed ? c * x + d * y : y;
      // Invert Y because canvas Y goes downwards.
      return Offset(center.dx + tx * unitScale, center.dy - ty * unitScale);
    }

    // 1. The untransformed plane, for comparison.
    final referencePaint = Paint()
      ..color = ink.withValues(alpha: .07)
      ..strokeWidth = 1;
    for (final along in const [Offset(1, 0), Offset(0, 1)]) {
      _drawLines(canvas, size, unitScale, along, 1, referencePaint);
    }

    // 2. The transformed grid. A degenerate matrix collapses the plane onto a
    // line or a point, and every line with it.
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final area = (a * d - b * c).abs();
    for (final along in [Offset(a, c), Offset(b, d)]) {
      _drawLines(canvas, size, unitScale, along, area, gridPaint, axisPaint);
    }

    // 3. Directions that stay on their own line.
    final eigenPaint = Paint()
      ..color = ink.withValues(alpha: .5)
      ..strokeWidth = 1.5;
    final reach = math.max(size.width, size.height);
    for (final direction in eigenDirections) {
      _drawDashed(
        canvas,
        center - direction * reach,
        center + direction * reach,
        eigenPaint,
      );
    }

    // 4. Transformed unit square; orange when orientation is kept, red when
    // it is flipped (negative determinant).
    final reversed =
        flipped ?? a * d - b * c < -1e-12 * ((a * d).abs() + (b * c).abs());
    final areaColor = reversed ? colors.negative : colors.used;
    final p00 = toCanvas(0, 0);
    final p10 = toCanvas(1, 0);
    final p11 = toCanvas(1, 1);
    final p01 = toCanvas(0, 1);
    final areaPath = Path()
      ..moveTo(p00.dx, p00.dy)
      ..lineTo(p10.dx, p10.dy)
      ..lineTo(p11.dx, p11.dy)
      ..lineTo(p01.dx, p01.dy)
      ..close();
    canvas
      ..drawPath(
        areaPath,
        Paint()
          ..color = areaColor.withValues(alpha: 0.22 * colors.wash)
          ..style = PaintingStyle.fill,
      )
      ..drawPath(
        areaPath,
        Paint()
          ..color = areaColor.withValues(alpha: 0.85)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke,
      );

    List<(Offset, Color, (TextPainter, Offset))> named({required bool shared}) {
      final labels = basisLabels(shared: shared);
      return [
        (p10, iColor, _label(labels.first, iColor, p00, p10)),
        if (labels.length > 1)
          (p01, jColor, _label(labels.last, jColor, p00, p01)),
      ];
    }

    var arrows = named(shared: false);
    final [iBounds, jBounds] = [
      for (final (_, _, (text, at)) in arrows) at & text.size,
    ];
    if (iBounds.overlaps(jBounds)) {
      for (final (_, _, (text, _)) in arrows) {
        text.dispose();
      }
      arrows = named(shared: true);
    }
    // The labels can land on the unit square, whose tint takes their contrast
    // below 4.5:1. Their plates go under both arrows, which they would cut.
    for (final (_, _, (text, at)) in arrows) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (at & text.size).inflate(2),
          const Radius.circular(AppTheme.radiusXs),
        ),
        Paint()..color = surface,
      );
    }
    for (final (end, color, _) in arrows) {
      _drawArrow(canvas, p00, end, color);
    }
    for (final (_, _, (text, at)) in arrows) {
      text
        ..paint(canvas, at)
        ..dispose();
    }

    canvas.drawCircle(
      p00,
      3.5,
      Paint()
        ..color = ink
        ..style = PaintingStyle.fill,
    );
  }

  /// The parallel lines the grid lines in one direction become: [along] is
  /// the image of their unit step and [area] that of the unit square, so they
  /// lie [area] / |[along]| apart.
  ///
  /// Each family is thinned on its own, as the other may still be wide apart.
  /// Lines closer than 8 px drop every second one, which fades out first, so
  /// none appears or disappears from one frame to the next. Only a part of the
  /// plane four times the canvas is drawn: as the matrix nears a singular one,
  /// that part is seen to collapse.
  void _drawLines(
    Canvas canvas,
    Size size,
    double unitScale,
    Offset along,
    double area,
    Paint paint, [
    Paint? axisPaint,
  ]) {
    final length = along.distance;
    if (length < 1e-9) return;
    // Canvas y points down.
    final direction = Offset(along.dx, -along.dy) / length;
    final normal = Offset(-direction.dy, direction.dx);
    final center = size.center(Offset.zero);
    final reach = center.distance;
    void line(double offset, Paint paint) {
      final foot = center + normal * offset;
      canvas.drawLine(
        foot - direction * reach,
        foot + direction * reach,
        paint,
      );
    }

    line(0, axisPaint ?? paint);
    var gap = area / length * unitScale;
    final edge = math.min(reach, 4 * reach / unitScale * gap);
    // Everything else has collapsed onto the axis.
    if (edge < .5) return;
    while (gap < 8) {
      gap *= 2;
    }
    final every = ((gap - 8) / 8).clamp(0.0, 1.0);
    final fading = Paint()
      ..color = paint.color.withValues(alpha: paint.color.a * every)
      ..strokeWidth = paint.strokeWidth;
    for (var k = 1; k * gap <= edge; k++) {
      for (final offset in [k * gap, -k * gap]) {
        line(offset, k.isEven ? paint : fading);
      }
    }
  }

  void _drawDashed(Canvas canvas, Offset from, Offset to, Paint paint) {
    final delta = to - from;
    final length = delta.distance;
    if (length == 0) return;
    final unit = delta / length;
    const dash = 8.0;
    const gap = 6.0;
    for (var t = 0.0; t < length; t += dash + gap) {
      canvas.drawLine(
        from + unit * t,
        from + unit * math.min(t + dash, length),
        paint,
      );
    }
  }

  /// What the arrows are called. Arrows that end so close together that their
  /// labels would overlap ([shared]) get one label instead. "=" and "0" appear
  /// only where that is the mathematics: a vector such as (1/1000, 0) is
  /// merely too short to see.
  List<String> basisLabels({required bool shared}) {
    final iZero = a == 0 && c == 0;
    final jZero = b == 0 && d == 0;
    final apart = [iZero ? 'î = 0' : 'î', jZero ? 'ĵ = 0' : 'ĵ'];
    if (!shared) return apart;
    if (!(basisCoincides ?? (a == b && c == d))) return [apart.join(', ')];
    return [iZero ? 'î = ĵ = 0' : 'î = ĵ'];
  }

  void _drawArrow(Canvas canvas, Offset start, Offset end, Color color) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final visible = (end - start).distance >= .1;
    if (visible) canvas.drawLine(start, end, paint);

    final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
    const arrowSize = 10.0;
    final path = Path()
      ..moveTo(end.dx, end.dy)
      ..lineTo(
        end.dx - arrowSize * math.cos(angle - math.pi / 6),
        end.dy - arrowSize * math.sin(angle - math.pi / 6),
      )
      ..lineTo(
        end.dx - arrowSize * math.cos(angle + math.pi / 6),
        end.dy - arrowSize * math.sin(angle + math.pi / 6),
      )
      ..close();
    if (visible) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.fill,
      );
    }
  }

  /// A basis label, laid out, and where it goes beside the tip of its arrow:
  /// above it, or below where the arrow comes down through that place.
  (TextPainter, Offset) _label(
    String label,
    Color color,
    Offset start,
    Offset end,
  ) {
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 13 * textScale,
          // î and ĵ come from the bundled symbol font, not a runtime fetch.
          fontFamilyFallback: AppTheme.symbolFallback,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final angle = math.atan2(end.dy - start.dy, end.dx - start.dx);
    return (
      text,
      Offset(
        // Beside an upright arrow, not on the axis it runs along.
        end.dx + (6 + 20 * math.cos(angle)) * textScale,
        // Crosses over gradually: a vector turning downwards carries its
        // label along.
        end.dy +
            20 * ((end.dy - start.dy) / 12 - 1).clamp(-1.0, 1.0) * textScale -
            text.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant TransformGridPainter oldDelegate) =>
      oldDelegate.a != a ||
      oldDelegate.b != b ||
      oldDelegate.c != c ||
      oldDelegate.d != d ||
      oldDelegate.basisCoincides != basisCoincides ||
      oldDelegate.flipped != flipped ||
      oldDelegate.surface != surface ||
      oldDelegate.colors != colors ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.axisColor != axisColor ||
      oldDelegate.ink != ink ||
      oldDelegate.textScale != textScale ||
      oldDelegate.viewRadius != viewRadius ||
      oldDelegate.iColor != iColor ||
      oldDelegate.jColor != jColor ||
      !_sameDirections(oldDelegate.eigenDirections, eigenDirections);

  static bool _sameDirections(List<Offset> x, List<Offset> y) {
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }
}

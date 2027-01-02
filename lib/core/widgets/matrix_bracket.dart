import 'package:material_ui/material_ui.dart';

import '../theme/chalk.dart';
import '../theme/math_colors.dart';

/// One side of a square matrix bracket.
class MatrixBracket extends StatelessWidget {
  final double height;
  final bool isLeft;
  final Color? color;
  final double width;
  final double thickness;

  const MatrixBracket({
    super.key,
    required this.height,
    required this.isLeft,
    this.color,
    this.width = 10,
    this.thickness = 2.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: CustomPaint(
        painter: BracketPainter(
          color: color ?? MathColors.of(context).bracket,
          style: BoardStyle.of(context),
          thickness: thickness,
          tick: width,
          left: isLeft,
          right: !isLeft,
        ),
      ),
    );
  }
}

/// Draws the [left] and [right] bracket inside the edges of its box.
class BracketPainter extends CustomPainter {
  final Color color;
  final BoardStyle style;
  final double thickness;

  /// Length of the short strokes at the top and bottom.
  final double tick;
  final bool left;
  final bool right;

  const BracketPainter({
    required this.color,
    required this.style,
    required this.thickness,
    required this.tick,
    this.left = true,
    this.right = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final inset = thickness / 2;
    for (final (shown, outer, end, seed) in [
      (left, inset, tick, 1),
      (right, size.width - inset, size.width - tick, 2),
    ]) {
      if (!shown) continue;
      style.stroke(
        canvas,
        Path()
          ..moveTo(end, inset)
          ..lineTo(outer, inset)
          ..lineTo(outer, size.height - inset)
          ..lineTo(end, size.height - inset),
        color: color,
        width: thickness,
        seed: seed,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BracketPainter old) =>
      old.color != color ||
      old.style.chalk != style.chalk ||
      old.thickness != thickness ||
      old.tick != tick ||
      old.left != left ||
      old.right != right;
}

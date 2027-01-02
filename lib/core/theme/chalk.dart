import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// How a theme draws the lines of a matrix, and what its pages stand on.
///
/// Themes without this extension draw plain lines on a plain page; read it
/// through [BoardStyle.of], which then returns [plain].
@immutable
class BoardStyle extends ThemeExtension<BoardStyle> {
  /// Lines have the grain of chalk, and pages show where a board was wiped.
  final bool chalk;
  const BoardStyle({required this.chalk});

  static const plain = BoardStyle(chalk: false);

  static BoardStyle of(BuildContext context) =>
      Theme.of(context).extension<BoardStyle>() ?? plain;

  /// Strokes [path]; [seed] keeps the grain of one line from repeating in the
  /// next. The grain is fixed, so a line does not shimmer when it repaints.
  void stroke(
    Canvas canvas,
    Path path, {
    required Color color,
    required double width,
    int seed = 0,
  }) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    if (!chalk) {
      canvas.drawPath(path, paint);
      return;
    }
    // A solid core, so the line keeps its contrast, and short runs beside it
    // where the chalk caught the board.
    paint.strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint..strokeWidth = width * .72);
    final random = math.Random(seed);
    final grain = Path();
    for (final metric in path.computeMetrics()) {
      for (var at = 0.0; at < metric.length;) {
        final run = .6 + random.nextDouble() * 1.8;
        final side = (random.nextDouble() - .5) * width;
        final tangent = metric.getTangentForOffset(at)!;
        final normal = Offset(-tangent.vector.dy, tangent.vector.dx) * side;
        grain.addPath(metric.extractPath(at, at + run), normal);
        at += run + random.nextDouble() * 1.2;
      }
    }
    canvas.drawPath(
      grain,
      paint
        ..color = color.withValues(alpha: color.a * .6)
        ..strokeWidth = width * .3,
    );
  }

  @override
  BoardStyle copyWith({bool? chalk}) => BoardStyle(chalk: chalk ?? this.chalk);

  @override
  BoardStyle lerp(BoardStyle? other, double t) =>
      other == null || t < .5 ? this : other;
}

/// The wiped board behind a page.
class Chalkboard extends StatelessWidget {
  final Widget child;
  const Chalkboard({super.key, required this.child});

  /// The most the wiping lightens the board anywhere, as white over it.
  static const maxHaze = .06;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _WipedBoardPainter(
                board: scheme.surfaceDim,
                chalk: scheme.onSurface,
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _WipedBoardPainter extends CustomPainter {
  final Color board;
  final Color chalk;
  const _WipedBoardPainter({required this.board, required this.chalk});

  /// Strokes of the eraser: centre and size as fractions of the page, the
  /// angle, and the share of [Chalkboard.maxHaze]. They hardly overlap.
  static const _wipes = [
    (.16, .20, .62, .20, -.22, .50),
    (.80, .14, .58, .17, -.16, .42),
    (.52, .52, .86, .22, -.19, .50),
    (.14, .82, .56, .18, -.25, .42),
    (.86, .86, .60, .20, -.14, .50),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = board);
    canvas.clipRect(Offset.zero & size);
    for (final (x, y, w, h, angle, share) in _wipes) {
      // Long and flat on any page, however tall a phone is.
      final length = math.max(size.width, 480.0) * w;
      final breadth = math.max(size.height, 480.0) * h;
      canvas
        ..save()
        ..translate(size.width * x, size.height * y)
        ..rotate(angle)
        ..scale(length / 2, breadth / 2)
        ..drawCircle(
          Offset.zero,
          1,
          Paint()
            ..shader = RadialGradient(
              colors: [
                chalk.withValues(alpha: Chalkboard.maxHaze * share),
                chalk.withValues(alpha: Chalkboard.maxHaze * share * .8),
                chalk.withValues(alpha: 0),
              ],
              stops: const [0, .55, 1],
            ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(covariant _WipedBoardPainter old) =>
      old.board != board || old.chalk != chalk;
}

/// Puts the board behind every page of [transitions], so that a page sliding
/// in brings its own and never shows the one beneath.
PageTransitionsTheme onChalkboard(PageTransitionsTheme transitions) =>
    PageTransitionsTheme(
      builders: {
        for (final platform in TargetPlatform.values)
          platform: _BoardTransition(
            transitions.builders[platform] ??
                const ZoomPageTransitionsBuilder(),
          ),
      },
    );

class _BoardTransition extends PageTransitionsBuilder {
  final PageTransitionsBuilder transition;
  const _BoardTransition(this.transition);

  @override
  Duration get transitionDuration => transition.transitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      transition.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      transition.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => transition.buildTransitions(
    route,
    context,
    animation,
    secondaryAnimation,
    Chalkboard(child: child),
  );
}

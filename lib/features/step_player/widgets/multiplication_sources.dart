import 'package:material_ui/material_ui.dart';
import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';
import '../../../core/widgets/math_text.dart';
import '../../../core/widgets/sideways_scroll.dart';
import '../../../l10n/generated/app_localizations.dart';

/// Show the actual operands, never source beams on the output matrix.
///
/// Every entry keeps a frame of the same width whether it is active or not,
/// so moving to the next term changes a colour and never reflows the vector.
class MultiplicationSources extends StatelessWidget {
  final MatrixElementMultiplicationTransformation transformation;
  final int activeTerm;
  final bool decimal;
  const MultiplicationSources({
    super.key,
    required this.transformation,
    this.activeTerm = -1,
    this.decimal = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = MathColors.of(context);
    final scaler = MediaQuery.textScalerOf(context);

    Widget entry(Rational value, bool active, Color color) => AnimatedContainer(
      duration: AppTheme.motion(context),
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      constraints: BoxConstraints(minWidth: scaler.scale(36)),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: .12) : Colors.transparent,
        border: Border.all(
          color: active ? color : Colors.transparent,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      alignment: Alignment.center,
      child: MathText(
        decimal ? decimalLatex(value) : value.toLatex(),
        fontSize: 20,
      ),
    );

    Widget vector(
      String label,
      List<Rational> values,
      bool vertical,
      Color color,
    ) {
      final entries = [
        for (var i = 0; i < values.length; i++)
          entry(values[i], i == activeTerm, color),
      ];
      final body = vertical
          ? Column(mainAxisSize: MainAxisSize.min, children: entries)
          : Row(mainAxisSize: MainAxisSize.min, children: entries);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.labelLarge),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 2)),
            ),
            child: CustomPaint(
              painter: _BracketsPainter(colors.bracket),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: body,
              ),
            ),
          ),
        ],
      );
    }

    // Side by side when both fit; otherwise the column of B goes under the
    // row of A rather than off the edge of a phone. A row longer than the
    // screen scrolls on its own, with its bar showing.
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Wrap(
        spacing: 24,
        runSpacing: 16,
        children: [
          SidewaysScroll(
            child: vector(
              l10n.multiplicationSourceRow('${transformation.targetRow + 1}'),
              transformation.rowElements,
              false,
              colors.used,
            ),
          ),
          SidewaysScroll(
            child: vector(
              l10n.multiplicationSourceColumn(
                '${transformation.targetCol + 1}',
              ),
              transformation.colElements,
              true,
              colors.used,
            ),
          ),
        ],
      ),
    );
  }
}

/// Square brackets on both sides of whatever the child's size turns out to be.
class _BracketsPainter extends CustomPainter {
  final Color color;
  const _BracketsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const tick = 6.0;
    final h = size.height;
    final w = size.width;
    canvas
      ..drawPath(
        Path()
          ..moveTo(tick, 1)
          ..lineTo(1, 1)
          ..lineTo(1, h - 1)
          ..lineTo(tick, h - 1),
        paint,
      )
      ..drawPath(
        Path()
          ..moveTo(w - tick, 1)
          ..lineTo(w - 1, 1)
          ..lineTo(w - 1, h - 1)
          ..lineTo(w - tick, h - 1),
        paint,
      );
  }

  @override
  bool shouldRepaint(covariant _BracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}

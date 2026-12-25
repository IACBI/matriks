import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// One side of a square matrix bracket drawn with borders.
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
    final side = BorderSide(
      color: color ?? AppTheme.bracket(Theme.of(context).brightness),
      width: thickness,
    );
    return Container(
      width: width,
      height: height,
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        border: Border(
          top: side,
          bottom: side,
          left: isLeft ? side : BorderSide.none,
          right: isLeft ? BorderSide.none : side,
        ),
      ),
    );
  }
}

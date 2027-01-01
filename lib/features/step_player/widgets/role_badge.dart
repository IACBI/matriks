import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';

/// The small mark on a cell's corner, also shown by the legend: a word or
/// sign on the colour of its role, or "0" with a check for a finished zero.
class RoleBadge extends StatelessWidget {
  final String text;
  final Color color;
  final bool checked;

  const RoleBadge(this.text, {super.key, required this.color})
    : checked = false;

  const RoleBadge.zero({super.key, required this.color})
    : text = '0',
      checked = true;

  @override
  Widget build(BuildContext context) {
    final ink = MathColors.on(color);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AppTheme.radiusXs),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: ink,
              fontFamilyFallback: AppTheme.symbolFallback,
            ),
          ),
          // The check is an icon: the bundled text font has no ✓.
          if (checked) Icon(Icons.check_rounded, size: 12, color: ink),
        ],
      ),
    );
  }
}

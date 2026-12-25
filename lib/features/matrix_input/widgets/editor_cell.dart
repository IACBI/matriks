import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// One entry of the matrix editor: a button that selects the cell.
///
/// A long entry shrinks a little and then loses characters behind an
/// ellipsis: at its start while the cell is selected, so the end being typed
/// stays in view, and at its end otherwise. The screen writes the selected
/// entry out in full whenever [fits] is false.
class EditorCell extends StatelessWidget {
  final FocusNode focusNode;

  /// Names the cell for screen readers, for example its row and column.
  final String label;
  final String value;
  final bool selected;

  /// Why the entry is not a number, or null.
  final String? error;
  final VoidCallback onTap;

  /// Called when the cell gets keyboard focus, whoever moved it there.
  final VoidCallback onFocused;

  static const _width = 58.0;
  static const _padding = 4.0;
  static const _selectedBorder = 2.2;
  static const _fontSize = 16.0;
  static const _smallestFontSize = 12.0;

  const EditorCell({
    super.key,
    required this.focusNode,
    required this.label,
    required this.value,
    required this.selected,
    required this.error,
    required this.onTap,
    required this.onFocused,
  });

  /// Whether [value] is shown whole in a cell.
  static bool fits(BuildContext context, String value) =>
      _textWidth(context, value, _smallestFontSize) <= _textMaxWidth;

  static const _textMaxWidth = _width - 2 * (_padding + _selectedBorder);

  static TextStyle _style(BuildContext context, double size) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(
        fontSize: size,
        height: 1.2,
        fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
      );

  static double _textWidth(BuildContext context, String text, double size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _style(context, size)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  (String, double) _fit(BuildContext context, String text) {
    for (var size = _fontSize; size >= _smallestFontSize; size--) {
      if (_textWidth(context, text, size) <= _textMaxWidth) return (text, size);
    }
    for (var length = text.length - 1; length > 0; length--) {
      final part = selected
          ? '…${text.substring(text.length - length)}'
          : '${text.substring(0, length)}…';
      if (_textWidth(context, part, _smallestFontSize) <= _textMaxWidth) {
        return (part, _smallestFontSize);
      }
    }
    return ('…', _smallestFontSize);
  }

  @override
  Widget build(BuildContext context) {
    final (text, size) = _fit(context, value.isEmpty ? '0' : value);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Focus(
      focusNode: focusNode,
      autofocus: selected,
      // The matrix is one Tab stop: its selected cell.
      skipTraversal: !selected,
      onFocusChange: (gained) {
        if (gained) onFocused();
      },
      child: Semantics(
        label: label,
        value: value,
        hint: error,
        excludeSemantics: true,
        onTap: onTap,
        selected: selected,
        button: true,
        child: InkWell(
          // The Focus around it is the one that takes the keyboard.
          canRequestFocus: false,
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppTheme.motion(context, 150),
            width: _width,
            height: 52,
            margin: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.primary.withValues(alpha: isDark ? 0.3 : 0.15)
                  : isDark
                  ? AppTheme.surfaceVariantDark
                  : Colors.white,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(
                color: error != null
                    ? scheme.error
                    : selected
                    ? scheme.primary
                    : isDark
                    ? AppTheme.borderDark
                    : AppTheme.borderSubtleLight,
                width: selected ? _selectedBorder : 1.2,
              ),
            ),
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.all(_padding),
              child: Text(
                text,
                maxLines: 1,
                softWrap: false,
                style: _style(context, size),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

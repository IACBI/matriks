import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// One entry of the matrix editor: a button that selects the cell.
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

  @override
  Widget build(BuildContext context) {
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
            width: 58,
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
                width: selected ? 2.2 : 1.2,
              ),
            ),
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Text(
                  value.isEmpty ? '0' : value,
                  style: const TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

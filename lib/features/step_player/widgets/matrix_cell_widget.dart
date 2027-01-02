import 'package:material_ui/material_ui.dart';
import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/number_format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/math_colors.dart';
import '../../../core/widgets/math_text.dart';
import '../../../core/widgets/readable_math_fit.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'role_badge.dart';

class MatrixCellWidget extends StatelessWidget {
  final String? calculationLatex;
  final Rational value;
  final double fontSize;
  final String? semanticLabel;
  final Rational? valueBefore;
  final CellHighlight? highlight;
  final bool isDecimalView;
  final bool hasSubCalculation;
  final VoidCallback? onTap;

  // Instructional Animation Parameters
  final bool isZeroResult;

  /// The entry has not been calculated yet in this lesson, as in the output
  /// matrix of a product built one entry at a time. [value] is then a
  /// placeholder and is not shown as a number.
  final bool pending;

  /// Changes when the cell starts on another step with another text. That
  /// text is there at once: the old one fading out would stand under the new
  /// step's title as if it belonged to it.
  final int textEpoch;

  /// The calculation is a sum that grows by one term at a time. When it is
  /// wider than the cell its end stays in view, where the new term is.
  final bool growingCalculation;

  const MatrixCellWidget({
    this.calculationLatex,
    super.key,
    required this.value,
    this.fontSize = 18,
    this.semanticLabel,
    this.valueBefore,
    this.highlight,
    this.isDecimalView = false,
    this.hasSubCalculation = false,
    this.onTap,
    this.isZeroResult = false,
    this.pending = false,
    this.textEpoch = 0,
    this.growingCalculation = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = MathColors.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final containerDuration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: AppTheme.stateMs);

    // The page's own colour, unseen. A box fading to or from
    // Colors.transparent, which is black, would pass through grey.
    final unseen = theme.colorScheme.surfaceDim.withValues(alpha: 0);
    Color bgColor = unseen;
    Color borderColor = unseen;
    Color textColor = theme.colorScheme.onSurface;
    double borderWidth = 1;

    final hasValueChanged = valueBefore != null && valueBefore != value;

    if (highlight != null) {
      switch (highlight!.type) {
        // Two hues carry the roles of a row operation: amber for the row
        // that is used (its pivot strongest), cyan for the row that changes.
        case HighlightType.pivot:
          bgColor = colors.strong(colors.used);
          borderColor = colors.used;
          borderWidth = 2.4;
          break;
        case HighlightType.target:
          bgColor = colors.soft(colors.changed);
          borderColor = colors.changed;
          borderWidth = 1.5;
          break;
        case HighlightType.source:
          bgColor = colors.faint(colors.used);
          borderColor = colors.used;
          borderWidth = 1.2;
          break;
        case HighlightType.zeroed:
          bgColor = colors.soft(colors.changed);
          borderColor = colors.changed;
          borderWidth = 1.5;
          break;
        case HighlightType.inactive:
          bgColor = theme.colorScheme.surfaceDim;
          borderColor = theme.colorScheme.outlineVariant;
          textColor = colors.muted;
          break;
        case HighlightType.selected:
          borderColor = Theme.of(context).colorScheme.primary;
          borderWidth = 2.2;
          break;
      }
    } else if (hasValueChanged) {
      borderColor = colors.changed.withValues(alpha: 0.85);
      borderWidth = 1.8;
    }

    if (isZeroResult) {
      borderColor = colors.changed;
      bgColor = colors.soft(colors.changed);
    }

    final badgeText = highlight?.badgeText;
    final showPlaceholder = pending && calculationLatex == null;
    if (showPlaceholder) {
      textColor = colors.muted;
    }
    final textToShow =
        calculationLatex ??
        (showPlaceholder
            ? r'\cdot'
            : isDecimalView
            ? decimalLatex(value)
            : value.toLatex());

    final cellBody = AnimatedContainer(
      duration: containerDuration,
      curve: Curves.easeInOutCubic,
      margin: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      // Badges sit on the cell's top-right corner, over its border, so a
      // value as wide as the cell (a long fraction in a contradiction row)
      // is never covered by one.
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5.0, vertical: 2.0),
            child: _FadeThrough(
              key: ValueKey(textEpoch),
              child: KeyedSubtree(
                key: ValueKey<String>(textToShow),
                child: calculationLatex != null
                    ? ReadableMathFit(
                        textToShow,
                        fontSize: fontSize,
                        color: textColor,
                        keepEnd: growingCalculation,
                      )
                    : SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: MathText(
                          textToShow,
                          color: textColor,
                          fontSize: fontSize,
                        ),
                      ),
              ),
            ),
          ),
          // A word or sign for the cell's role; a completed zero has its own
          // confirmation in the same corner. It fades with the value, so it
          // never confirms a result that is not there yet.
          Positioned(
            top: -8,
            right: -6,
            child: _FadeThrough(
              key: ValueKey(textEpoch),
              child: isZeroResult
                  ? RoleBadge.zero(
                      key: const ValueKey('zero'),
                      color: colors.changed,
                    )
                  : badgeText != null
                  ? RoleBadge(
                      badgeText,
                      key: ValueKey(badgeText),
                      color: borderColor,
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          // Marks a cell whose calculation opens on a tap. Always there, so
          // that it fades with the border it takes its colour from. Unseen
          // while the cell shows that calculation itself: it would stand at a
          // fraction's denominator like a decimal point.
          Positioned(
            bottom: 3,
            right: 4,
            child: AnimatedContainer(
              duration: containerDuration,
              curve: Curves.easeInOutCubic,
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: hasSubCalculation && calculationLatex == null
                    ? borderColor
                    : unseen,
              ),
            ),
          ),
        ],
      ),
    );

    final l10n = AppLocalizations.of(context);
    String semanticRole = '';
    if (highlight != null) {
      switch (highlight!.type) {
        case HighlightType.pivot:
          semanticRole = ', ${l10n?.legendPivot ?? 'pivot'}';
          break;
        case HighlightType.target:
          semanticRole = ', ${l10n?.legendTarget ?? 'Target'}';
          break;
        case HighlightType.source:
          semanticRole = ', ${l10n?.legendSource ?? 'Source'}';
          break;
        case HighlightType.zeroed:
          semanticRole = ', ${l10n?.legendZeroResult ?? 'Zero result'}';
          break;
        default:
          break;
      }
    }

    return Semantics(
      label:
          '${semanticLabel ?? 'Matrix cell, value ${value.toString()}'}$semanticRole',
      excludeSemantics: true,
      onTap: onTap,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: cellBody,
      ),
    );
  }
}

/// Fades the old child out before the new one appears, so an expression and
/// its result are never drawn over each other.
class _FadeThrough extends StatelessWidget {
  final Widget child;
  const _FadeThrough({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: AppTheme.motion(context, AppTheme.panelMs),
      switchInCurve: const Interval(.5, 1, curve: Curves.easeOut),
      switchOutCurve: const Interval(.5, 1, curve: Curves.easeIn),
      transitionBuilder: (child, animation) =>
          still ? child : FadeTransition(opacity: animation, child: child),
      child: child,
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:matrix_engine/matrix_engine.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/math_text.dart';
import '../../../l10n/generated/app_localizations.dart';

class PredictionCard extends StatefulWidget {
  final RowEliminationTransformation transformation;
  final VoidCallback onContinue;

  /// Called once, when an option is chosen: the scene may then show the
  /// factor it has been hiding.
  final VoidCallback? onAnswered;

  /// Varies where the correct choice appears; the step index is enough.
  final int seed;
  const PredictionCard({
    super.key,
    required this.transformation,
    required this.onContinue,
    this.onAnswered,
    this.seed = 0,
  });

  /// Three choices for the multiplier m in R_t ← R_t - m R_s.
  ///
  /// Distractors are the usual mistakes before arbitrary neighbours: the sign
  /// error (-m) and the inverted ratio pivot ÷ target (1/m). m ± 1 only fills
  /// in when those coincide with m or each other. The order is rotated by
  /// [seed], so the answer is not always in the same place.
  static List<Rational> choices(Rational correct, int seed) {
    final options = <Rational>[correct];
    void add(Rational value) {
      if (options.length < 3 && !options.contains(value)) options.add(value);
    }

    add(-correct);
    if (!correct.isZero) add(correct.inverse());
    add(correct + Rational.one);
    add(correct - Rational.one);
    final shift = seed % options.length;
    return [...options.skip(shift), ...options.take(shift)];
  }

  @override
  State<PredictionCard> createState() => _PredictionCardState();
}

class _PredictionCardState extends State<PredictionCard> {
  Rational? _answer;

  final _optionsFocus = FocusNode(canRequestFocus: false, skipTraversal: true);
  final _continueFocus = FocusNode();

  @override
  void dispose() {
    _optionsFocus.dispose();
    _continueFocus.dispose();
    super.dispose();
  }

  void _choose(Rational value) {
    // Answered from the keyboard: the options are disabled now, so the focus
    // moves on to Continue instead of jumping to an earlier control.
    if (_optionsFocus.hasFocus) _continueFocus.requestFocus();
    setState(() => _answer = value);
    widget.onAnswered?.call();
  }

  /// Once answered, the right option and a wrong choice carry the colour and
  /// icon that practice gives them.
  Widget _option(Rational value, {required bool isCorrect}) {
    final chosen = value == _answer;
    final mark = _answer == null
        ? null
        : isCorrect
        ? (AppTheme.accentGreen, Icons.check_circle_rounded)
        : chosen
        ? (AppTheme.accentRed, Icons.cancel_rounded)
        : null;
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final button = OutlinedButton(
      onPressed: _answer == null ? () => _choose(value) : null,
      style: mark == null
          ? null
          : OutlinedButton.styleFrom(
              disabledBackgroundColor: mark.$1.withValues(
                alpha: dark ? .28 : .15,
              ),
              side: BorderSide(color: mark.$1, width: 1.5),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MathText(value.toLatex(), fontSize: 20, color: scheme.onSurface),
          if (mark != null) ...[
            const SizedBox(width: 8),
            Icon(mark.$2, color: mark.$1, size: 20),
          ],
        ],
      ),
    );
    // Merged, so "selected" belongs to the button itself.
    return MergeSemantics(
      child: Semantics(
        selected: _answer == null ? null : chosen,
        child: button,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final correct = -widget.transformation.factor;
    final options = PredictionCard.choices(correct, widget.seed);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Smaller than the step title above it: the question belongs to the
            // step rather than competing with it.
            Text(
              l.predictTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              l.predictPrompt,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Focus(
              focusNode: _optionsFocus,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                // A display-style fraction makes its button taller; centred,
                // the whole numbers beside it do not ride up.
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final value in options)
                    _option(value, isCorrect: value == correct),
                ],
              ),
            ),
            if (_answer != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _answer == correct ? l.predictCorrect : l.predictIncorrect,
                ),
              ),
              if (_answer != correct) MathText(correct.toLatex(), fontSize: 20),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                focusNode: _continueFocus,
                // Flush with the prompt and choices above instead of inset.
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: widget.onContinue,
                child: Text(_answer == null ? l.skip : l.continueLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

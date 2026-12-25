import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix_engine/matrix_engine.dart';
import 'package:matriks/features/practice/models/quiz_generator.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';

void main() {
  test('Generated rounds are well formed in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l = lookupAppLocalizations(locale);
      for (var seed = 0; seed < 40; seed++) {
        final round = QuizGenerator.generate(seed, l);
        expect(round, hasLength(QuizGenerator.roundLength));
        // Every kind of question appears in each round.
        expect(
          round.map((q) => q.id.split('-').last).toSet(),
          containsAll(['det', 'multiplier', 'product', 'inverse']),
        );
        for (final q in round) {
          expect(q.optionsLatex.toSet(), hasLength(q.optionsLatex.length));
          expect(q.optionFeedback, hasLength(q.optionsLatex.length));
          expect(q.correctIndex, inInclusiveRange(0, 3));
          expect(q.explanation, isNot(contains('{')));
        }
      }
    }
  });

  test('The marked answer is the mathematically correct one', () {
    final l = lookupAppLocalizations(const Locale('en'));
    for (var seed = 0; seed < 200; seed++) {
      for (final q in QuizGenerator.generate(seed, l)) {
        final m = q.matrix;
        final answer = q.optionsLatex[q.correctIndex];
        final a = m.get(0, 0), b = m.get(0, 1);
        final c = m.get(1, 0), d = m.get(1, 1);
        switch (q.id.split('-').last) {
          case 'det':
            expect(
              answer,
              (DeterminantSolver.solve(m).result as Rational).toString(),
            );
          case 'product':
            expect(answer, (a * b + b * d).toString());
            final product =
                MatrixArithmeticSolver.multiply(m, m).result as Matrix;
            expect(answer, product.get(0, 1).toString());
          case 'multiplier':
            // R2 <- R2 - k R1 with k = c / a zeroes the entry below the pivot.
            final k = c / a;
            final expected = k.isNegative
                ? 'R_2 \\leftarrow R_2 + ${(-k).toString()}R_1'
                : 'R_2 \\leftarrow R_2 - ${k.toString()}R_1';
            expect(answer, expected);
            expect(c - k * a, Rational.zero);
          case 'inverse':
            final det = a * d - b * c;
            expect(
              answer,
              '\\frac{1}{$det} \\begin{pmatrix} $d & ${-b} \\\\ ${-c} & $a \\end{pmatrix}',
            );
            final inverse = InverseSolver.solve(m).result as Matrix;
            expect(inverse.get(0, 1), -b / det);
          default:
            fail('unknown question ${q.id}');
        }
      }
    }
  });

  test('Every wrong option is the mistake its feedback names', () {
    final l = lookupAppLocalizations(const Locale('en'));
    final seen = <String>{};
    for (var seed = 0; seed < 200; seed++) {
      for (final q in QuizGenerator.generate(seed, l)) {
        final m = q.matrix;
        final a = m.get(0, 0), b = m.get(0, 1);
        final c = m.get(1, 0), d = m.get(1, 1);
        final det = a * d - b * c;
        String over(Rational p, Rational q, Rational r, Rational s) =>
            '\\frac{1}{$det} \\begin{pmatrix} $p & $q \\\\ $r & $s \\end{pmatrix}';
        String op(String target, Rational factor, String source) {
          final size = factor.abs();
          final text = size.isInteger
              ? '$size'
              : '\\frac{${size.num}}{${size.den}}';
          return '$target \\leftarrow $target '
              '${factor.isNegative ? '+' : '-'} $text$source';
        }

        final mistakes = switch (q.id.split('-').last) {
          'det' => {
            l.genDetFeedbackSign: '${a * d + b * c}',
            l.genDetFeedbackRows: '${a * b - c * d}',
            l.genDetFeedbackOrder: '${b * c - a * d}',
          },
          'product' => {
            l.genProductFeedbackSquare: '${b * b}',
            l.genProductFeedbackRows: '${a * c + b * d}',
            l.genProductFeedbackColumns: '${a * b + c * d}',
          },
          'multiplier' => {
            l.genElimFeedbackSign: op('R_2', -(c / a), 'R_1'),
            l.genElimFeedbackRatio: op('R_2', a / c, 'R_1'),
            l.genElimFeedbackRow: op('R_1', c / a, 'R_2'),
          },
          'inverse' => {
            l.genInverseFeedbackSigns: over(d, b, c, a),
            l.genInverseFeedbackSwap: over(a, -b, -c, d),
            l.genInverseFeedbackNegated: over(-d, b, c, -a),
          },
          final kind => fail('unknown question $kind'),
        };
        for (var i = 0; i < q.optionsLatex.length; i++) {
          if (i == q.correctIndex) continue;
          final feedback = q.optionFeedback[i];
          seen.add(feedback);
          expect(
            q.optionsLatex[i],
            mistakes[feedback],
            reason: '$seed $feedback',
          );
        }
      }
    }
    expect(seen, hasLength(12));
  });

  test('The negated inverse is explained by the right entries', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final text = lookupAppLocalizations(locale).genInverseFeedbackNegated;
      expect(text, matches(RegExp(r'\bb\b.*\bc\b')), reason: '$locale');
      expect(text, matches(RegExp(r'\ba\b.*\bd\b')), reason: '$locale');
    }
  });
}

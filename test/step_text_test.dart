import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix_engine/matrix_engine.dart';
import 'package:matriks/features/step_player/step_text.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';

Matrix _m(List<List<int>> rows) => Matrix.fromInts(rows);

/// One solution per solver branch, so every title and explanation key the
/// engine can emit is looked up at least once.
List<StepSolution> _solutions() => [
  GaussJordanSolver.solve(
    _m([
      [0, 2, 1],
      [1, -3, 2],
      [2, 1, -1],
    ]),
  ),
  GaussJordanSolver.solve(
    _m([
      [1, 0],
      [0, 1],
    ]),
  ),
  DeterminantSolver.solve(
    _m([
      [7],
    ]),
  ),
  DeterminantSolver.solve(
    _m([
      [2, 3],
      [1, 4],
    ]),
  ),
  DeterminantSolver.solve(
    _m([
      [1, 2, 3],
      [0, 1, 4],
      [5, 6, 0],
    ]),
  ),
  DeterminantSolver.solve(
    _m([
      [0, 1, 0, 0],
      [1, 0, 0, 0],
      [0, 0, 2, 0],
      [0, 0, 0, 3],
    ]),
  ),
  DeterminantSolver.solve(
    _m([
      [1, 2, 0, 0],
      [2, 4, 0, 0],
      [0, 0, 1, 0],
      [0, 0, 0, 1],
    ]),
  ),
  InverseSolver.solve(
    _m([
      [4, 7],
      [2, 6],
    ]),
  ),
  InverseSolver.solve(
    _m([
      [1, 2],
      [2, 4],
    ]),
  ),
  InverseSolver.solve(
    _m([
      [1, 2, 0],
      [0, 1, 0],
      [2, 0, 1],
    ]),
  ),
  MatrixArithmeticSolver.add(Matrix.identity(2), Matrix.identity(2)),
  MatrixArithmeticSolver.multiply(Matrix.identity(2), Matrix.identity(2)),
  LinearSystemsSolver.solve(
    _m([
      [1, 2, 5],
      [3, 4, 11],
    ]),
  ),
  LinearSystemsSolver.solve(
    _m([
      [1, 2, 3],
      [2, 4, 6],
    ]),
  ),
  LinearSystemsSolver.solve(
    _m([
      [1, 2, 3],
      [2, 4, 7],
    ]),
  ),
  RankNullitySolver.solve(
    _m([
      [1, 2],
      [2, 4],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [4, 1],
      [2, 3],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [0, 2],
      [1, 0],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [0, -1],
      [1, 0],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [2, 0, 0],
      [0, 3, 0],
      [0, 0, 4],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [3, 0, 0],
      [0, 0, 2],
      [0, 1, 0],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [2, 0, 0],
      [0, 0, -1],
      [0, 1, 0],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [0, 1, 0],
      [0, 0, 1],
      [1, 3, 0],
    ]),
  ),
  // Defective, a full repeated eigenspace, and a cubic with one real root.
  EigenSolver.solve(
    _m([
      [2, 1],
      [0, 2],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [2, 0, 1],
      [0, 2, 0],
      [0, 0, 5],
    ]),
  ),
  EigenSolver.solve(
    _m([
      [0, 1, 0],
      [0, 0, 1],
      [2, 0, 0],
    ]),
  ),
  EigenSolver.solve(
    Matrix([
      [Rational.parse('1${'0' * 30}'), Rational.one, Rational.zero],
      [Rational.zero, -Rational.parse('1${'0' * 30}'), Rational.one],
      [Rational.one, Rational.zero, Rational(7)],
    ]),
  ),
  LUDecompositionSolver.solve(
    _m([
      [0, 2, 1],
      [2, 1, 0],
      [1, 3, 2],
    ]),
  ),
];

void main() {
  test('Every step text the engine emits resolves in all five languages', () {
    final solutions = _solutions();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final solution in solutions) {
        for (final step in solution.steps) {
          for (final (key, params) in [
            (step.titleKey, step.titleParams),
            (step.explanationKey, step.explanationParams),
          ]) {
            final text = localizedStepText(l10n, key, params);
            expect(
              text,
              isNot(key),
              reason: '${locale.languageCode}: $key did not resolve',
            );
            expect(text.trim(), isNotEmpty);
          }
        }
      }
    }
  });

  test('A missing pivot is described without calling the column zero', () {
    // Column 2 of the reduced matrix is (2, 0, 0, 0): it has no pivot, but
    // it is not a zero column.
    final step = DeterminantSolver.solve(
      _m([
        [1, 2, 3, 4],
        [2, 4, 1, 1],
        [3, 6, 2, 5],
        [1, 2, 0, 7],
      ]),
    ).steps.last;
    expect(step.explanationKey, 'det_singular_column_desc');
    expect(
      [for (var r = 0; r < 4; r++) step.matrixAfter.get(r, 1).toString()],
      ['2', '0', '0', '0'],
    );

    const wording = {
      'en': ('pivot', 'on or below the main diagonal'),
      'tr': ('pivot', 'köşegen üzerinde veya altında'),
      'zh': ('主元', '对角线及其下方'),
      'es': ('pivote', 'en la diagonal ni debajo'),
      'ru': ('ведущего элемента', 'на диагонали и ниже'),
    };
    for (final MapEntry(key: language, value: (pivot, range))
        in wording.entries) {
      final l10n = lookupAppLocalizations(Locale(language));
      final title = localizedStepText(l10n, step.titleKey, step.titleParams);
      final text = localizedStepText(
        l10n,
        step.explanationKey,
        step.explanationParams,
      );
      expect(title.toLowerCase(), contains(pivot), reason: language);
      expect(text, contains('2'), reason: language);
      expect(text, contains(range), reason: language);
    }
  });

  test('An LU row swap says that the stored multipliers move too', () {
    final steps = LUDecompositionSolver.solve(
      _m([
        [1, 2, 3],
        [1, 2, 5],
        [2, 3, 4],
      ]),
    ).steps;
    // 1 is stored at (2,1) and 2 at (3,1); the final L has them exchanged.
    final stored = steps
        .map((s) => s.transformation)
        .whereType<LUEliminationTransformation>()
        .last
        .lower;
    final lower =
        (steps.last.transformation as LUDecompositionTransformation).lSnapshot;
    expect((stored.get(1, 0), stored.get(2, 0)), (Rational(1), Rational(2)));
    expect((lower.get(1, 0), lower.get(2, 0)), (Rational(2), Rational(1)));

    final swap = steps.singleWhere((s) => s.explanationKey == 'lu_swap_desc');
    const words = {
      'en': 'multipliers already stored in L',
      'tr': 'çarpanlar',
      'zh': '倍数',
      'es': 'multiplicadores',
      'ru': 'Множители',
    };
    for (final MapEntry(key: language, value: word) in words.entries) {
      final text = localizedStepText(
        lookupAppLocalizations(Locale(language)),
        swap.explanationKey,
        swap.explanationParams,
      );
      expect(text, contains(word), reason: language);
    }
  });

  test('Solver errors map to their messages and unknown keys fall back', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(
      localizedSolverError(l10n, 'error_matrix_is_singular'),
      l10n.error_matrix_is_singular,
    );
    expect(localizedSolverError(l10n, null), l10n.solveFallbackError);
    expect(localizedSolverError(l10n, 'no_such_key'), l10n.solveFallbackError);
  });
}

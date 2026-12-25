import 'dart:math';

import 'package:matrix_engine/matrix_engine.dart';
import 'package:test/test.dart';

import 'helpers/latex_value.dart';

/// Every calculation a lesson writes is evaluated and compared with the step
/// it belongs to: both sides of each cell formula, and the numbers the step
/// texts are filled with. The solvers' results are checked elsewhere; this
/// covers what is written about them.
void main() {
  test('The evaluator reads the notation and rejects bare signs', () {
    expect(latexValue(r'2 + 3 \cdot (-4)'), Rational(-10));
    expect(
      latexValue(r'-\frac{1}{2} - \left(-\frac{3}{4}\right)'),
      Rational(1, 4),
    );
    expect(latexValue(r'(2 \cdot 3) - (1 \cdot (-5))'), Rational(11));
    for (final bad in ['3 + -2', r'2 \cdot -4', '2 3', '(1', r'\left(1)', '']) {
      expect(() => latexValue(bad), throwsFormatException, reason: bad);
    }
  });

  final cases = <(String, StepSolution Function(_Inputs))>[
    for (final reduced in [true, false])
      for (final unit in [true, false])
        (
          'elimination, reduced $reduced, unit pivots $unit',
          (g) => GaussJordanSolver.solve(
            g.matrix(g.size(), g.size()),
            EliminationOptions(toRref: reduced, normalizePivotToOne: unit),
          ),
        ),
    for (var n = 1; n <= 5; n++) ...[
      ('determinant $n×$n', (g) => DeterminantSolver.solve(g.matrix(n, n))),
      ('inverse $n×$n', (g) => InverseSolver.solve(g.matrix(n, n))),
    ],
    ('LU', (g) => LUDecompositionSolver.solve(g.square())),
    ('rank', (g) => RankNullitySolver.solve(g.matrix(g.size(), g.size()))),
    (
      'linear system',
      (g) => LinearSystemsSolver.solve(g.matrix(g.size(), 1 + g.size())),
    ),
    (
      'addition',
      (g) {
        final (r, c) = (g.size(), g.size());
        return MatrixArithmeticSolver.add(g.matrix(r, c), g.matrix(r, c));
      },
    ),
    (
      'multiplication',
      (g) {
        final (r, k, c) = (g.size(), g.size(), g.size());
        return MatrixArithmeticSolver.multiply(g.matrix(r, k), g.matrix(k, c));
      },
    ),
    ('eigen 2×2', (g) => EigenSolver.solve(g.matrix(2, 2))),
    ('eigen 3×3', (g) => EigenSolver.solve(g.matrix(3, 3))),
    // Repeated eigenvalues, which random matrices rarely have.
    ('eigen, whole eigenspace', (g) => EigenSolver.solve(g.repeated(false))),
    ('eigen, defective', (g) => EigenSolver.solve(g.repeated(true))),
  ];

  Iterable<StepSolution> solutions(int index) {
    final inputs = _Inputs(1000 + index);
    return [for (var i = 0; i < 40; i++) cases[index].$2(inputs)];
  }

  for (final (index, (name, _)) in cases.indexed) {
    test('$name: written calculations are true', () {
      for (final solution in solutions(index)) {
        for (final step in solution.steps) {
          final where =
              '$name, step ${step.stepIndex} (${step.explanationKey}) of\n'
              '${solution.initialMatrix}';
          _checkFormulas(step, where);
          _checkTexts(solution, step, where);
        }
      }
    });
  }

  test('The inputs reach every text that is checked', () {
    final reached = {
      for (var i = 0; i < cases.length; i++)
        for (final solution in solutions(i))
          for (final step in solution.steps) step.explanationKey,
    };
    expect(_checkedTexts.difference(reached), isEmpty);
  });
}

void _checkFormulas(MatrixStep step, String where) {
  for (final sub in step.subCalculations) {
    final formula = sub.formulaLatex;
    if (step.explanationKey == 'system_inconsistent_desc') {
      final sides = formula.split(r'\neq').map(latexValue).toList();
      expect(sides, [Rational.zero, sub.result], reason: where);
      expect(sub.result, isNot(Rational.zero), reason: where);
      continue;
    }
    final (left, right) = latexEquation(formula);
    expect(left, right, reason: '$where\n$formula');
    expect(right, sub.result, reason: '$where\n$formula');
    // The two calculations of a 2×2 characteristic polynomial belong to no
    // cell; every other one gives the entry it points at.
    if (step.explanationKey != 'eigen_trace_det_desc') {
      expect(
        step.matrixAfter.get(sub.targetRow, sub.targetCol),
        sub.result,
        reason: '$where\n$formula',
      );
    }
  }
}

/// The step texts whose numbers [_checkTexts] checks.
const _checkedTexts = {
  'step_row_swap_desc',
  'step_row_scale_desc',
  'step_row_elimination_desc',
  'lu_elim_desc',
  'arithmetic_add_cell_desc',
  'arithmetic_mult_cell_desc',
  'det_1x1_desc',
  'det_2x2_main_diagonal_desc',
  'det_2x2_anti_diagonal_desc',
  'det_2x2_final_desc',
  'det_sarrus_pos_desc',
  'det_sarrus_neg_desc',
  'det_sarrus_final_desc',
  'det_diagonal_product_desc',
  'det_singular_column_desc',
  'inverse_2x2_det_desc',
  'inverse_2x2_adjoint_desc',
  'inverse_2x2_scale_desc',
  'system_inconsistent_desc',
  'system_unique_desc',
  'system_infinite_desc',
  'eigen_trace_det_desc',
  'eigen_3x3_poly_desc',
  'eigen_roots_surd_desc',
  'eigen_eigenspace_desc',
  'eigen_defective_desc',
};

void _checkTexts(StepSolution solution, MatrixStep step, String where) {
  final a = solution.initialMatrix;
  final params = step.explanationParams;
  Rational value(String key) => latexValue(params[key] as String);
  void same(Object? actual, Object? expected) =>
      expect(actual, expected, reason: where);

  switch (step.explanationKey) {
    case 'step_row_swap_desc':
      final swap = step.transformation as RowSwapTransformation;
      same((params['rowA'], params['rowB']), (swap.rowA + 1, swap.rowB + 1));
      same(
        value('pivot'),
        step.matrixAfter.get(swap.rowA, (params['col'] as int) - 1),
      );
      expect(value('pivot'), isNot(Rational.zero), reason: where);
    case 'step_row_scale_desc':
      final scale = step.transformation as RowScaleTransformation;
      same(params['row'], scale.row + 1);
      same(value('factor'), scale.scalar);
      same(value('factor') * value('pivot'), Rational.one);
    case 'step_row_elimination_desc' || 'lu_elim_desc':
      final row = step.transformation as RowEliminationTransformation;
      same(
        (params['target'], params['source']),
        (row.targetRow + 1, row.sourceRow + 1),
      );
      same(value('multiplier'), -row.factor);
    case 'arithmetic_add_cell_desc' || 'arithmetic_mult_cell_desc':
      final (left, right) = latexEquation(params['formula'] as String);
      same(left, right);
      same(right, step.subCalculations.single.result);
    case 'det_1x1_desc':
      same(value('val'), a.get(0, 0));
    case 'det_2x2_main_diagonal_desc':
      same((value('a'), value('d')), (a.get(0, 0), a.get(1, 1)));
      same(value('product'), value('a') * value('d'));
    case 'det_2x2_anti_diagonal_desc':
      same((value('b'), value('c')), (a.get(0, 1), a.get(1, 0)));
      same(value('product'), value('b') * value('c'));
    case 'det_2x2_final_desc':
      same(value('main'), a.get(0, 0) * a.get(1, 1));
      same(value('anti'), a.get(0, 1) * a.get(1, 0));
      same(value('det'), value('main') - value('anti'));
    case 'det_sarrus_pos_desc':
      _checkSarrus(a, params, 'p', 1, where);
    case 'det_sarrus_neg_desc':
      _checkSarrus(a, params, 'n', -1, where);
    case 'det_sarrus_final_desc':
      same(value('det'), value('pos') - value('neg'));
      same(value('det'), solution.result);
    case 'det_diagonal_product_desc':
      same(latexValue('${params['sign']}${params['diagonals']}'), value('det'));
      same(value('det'), solution.result);
    case 'det_singular_column_desc':
      final column = (params['col'] as int) - 1;
      same(step.titleParams['col'], params['col']);
      for (var r = column; r < a.rows; r++) {
        same(step.matrixAfter.get(r, column), Rational.zero);
      }
    case 'inverse_2x2_det_desc':
      same(value('formula'), value('det'));
      same(value('det'), DeterminantSolver.solve(a).result);
    case 'inverse_2x2_adjoint_desc':
      same(
        [value('d'), value('minusB'), value('minusC'), value('a')],
        [a.get(1, 1), -a.get(0, 1), -a.get(1, 0), a.get(0, 0)],
      );
    case 'inverse_2x2_scale_desc':
      final det = DeterminantSolver.solve(a).result as Rational;
      same(value('factor') * det, Rational.one);
    case 'system_inconsistent_desc':
      final row = (params['row'] as int) - 1;
      same(step.titleParams['row'], params['row']);
      same(value('val'), step.matrixAfter.get(row, a.cols - 1));
      for (var c = 0; c < a.cols - 1; c++) {
        same(step.matrixAfter.get(row, c), Rational.zero);
      }
    case 'system_unique_desc':
      final x = (solution.result as LinearSystemResult).uniqueSolution!;
      same(
        params['solution'],
        [for (final (i, v) in x.indexed) 'x_{${i + 1}} = ${v.toLatex()}']
            .join(', '),
      );
    case 'system_infinite_desc':
      final result = solution.result as LinearSystemResult;
      final names = (params['params'] as String).split(', ');
      same(names.toSet().length, result.freeVariables.length);
      same(
        params['freeVars'],
        result.freeVariables.map((c) => 'x_{${c + 1}}').join(', '),
      );
      // The solution writes one direction vector per named parameter.
      same(
        RegExp(r'\+ (\S+) \\begin')
            .allMatches(solution.resultLatex!)
            .map((m) => m[1])
            .toList(),
        names,
      );
    case 'eigen_trace_det_desc' || 'eigen_3x3_poly_desc':
      final trace = [for (var i = 0; i < a.rows; i++) a.get(i, i)]
          .fold(Rational.zero, (sum, e) => sum + e);
      same(value('trace'), trace);
      same(value('det'), DeterminantSolver.solve(a).result);
    case 'eigen_roots_surd_desc':
      final trace = a.get(0, 0) + a.get(1, 1);
      final det = DeterminantSolver.solve(a).result as Rational;
      same(value('disc'), trace * trace - Rational(4) * det);
    case 'eigen_eigenspace_desc' || 'eigen_defective_desc':
      final pair = (solution.result as EigenResult).eigenpairs.singleWhere(
        (p) => p.eigenvalue.rationalValue == value('lambda'),
      );
      if (step.explanationKey == 'eigen_defective_desc') {
        same(
          (params['algebraic'], params['geometric']),
          (pair.algebraicMultiplicity, pair.geometricMultiplicity),
        );
      } else {
        same(params['multiplicity'], pair.algebraicMultiplicity);
      }
    case final other:
      same(_checkedTexts.contains(other), false);
  }
}

/// The three diagonals of one direction: entry (i, start ± i).
void _checkSarrus(
  Matrix a,
  Map<String, dynamic> params,
  String name,
  int direction,
  String where,
) {
  final written = [
    for (var i = 1; i <= 3; i++) latexValue(params['$name$i'] as String),
  ];
  final products = [
    for (var start = 0; start < 3; start++)
      [for (var r = 0; r < 3; r++) a.get(r, (start + direction * r) % 3)]
          .fold(Rational.one, (product, e) => product * e),
  ];
  String sorted(List<Rational> values) => ([...values]..sort()).join(', ');
  expect(sorted(written), sorted(products), reason: where);
  expect(
    latexValue(params['total'] as String),
    written.fold(Rational.zero, (sum, e) => sum + e),
    reason: where,
  );
}

/// Seeded inputs: small integers and fractions with enough zeros and
/// repeated rows to reach swaps, singular matrices and free variables.
class _Inputs {
  _Inputs(int seed) : _random = Random(seed);

  final Random _random;

  int size() => 1 + _random.nextInt(4);

  Matrix square() {
    final n = size();
    return matrix(n, n);
  }

  /// P·D·P⁻¹ for a shear P, where D has a twofold eigenvalue with one
  /// eigenvector when [defective] and two otherwise.
  Matrix repeated(bool defective) {
    final twice = Rational(_random.nextInt(9) - 4, 1 + _random.nextInt(3));
    final shear = Rational(_random.nextInt(7) - 3);
    final (zero, one) = (Rational.zero, Rational.one);
    final d = Matrix([
      [twice, defective ? one : zero, zero],
      [zero, twice, zero],
      [zero, zero, twice + one],
    ]);
    Matrix p(Rational entry) => Matrix.identity(3).setEntry(2, 0, entry);
    Matrix times(Matrix x, Matrix y) =>
        MatrixArithmeticSolver.multiply(x, y).finalMatrix;
    return times(times(p(shear), d), p(-shear));
  }

  Matrix matrix(int rows, int cols) {
    final fractions = _random.nextBool();
    final zeros = _random.nextInt(4);
    final data = [
      for (var r = 0; r < rows; r++)
        [
          for (var c = 0; c < cols; c++)
            _random.nextInt(6) < zeros
                ? Rational.zero
                : Rational(
                    _random.nextInt(19) - 9,
                    fractions ? 1 + _random.nextInt(9) : 1,
                  ),
        ],
    ];
    if (rows > 1 && _random.nextInt(3) == 0) {
      final factor = Rational(_random.nextInt(7) - 3);
      data[rows - 1] = [for (final e in data[0]) e * factor];
    }
    return Matrix(data);
  }
}

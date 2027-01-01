import 'package:matrix_engine/matrix_engine.dart';

import '../../l10n/generated/app_localizations.dart';

/// One way to confirm a result independently of the steps that produced it,
/// computed in exact arithmetic: A·A⁻¹ = I, L·U = P·A, Ax = b, Av = λv.
class ResultCheck {
  final String description;
  final String latex;
  final bool holds;

  const ResultCheck({
    required this.description,
    required this.latex,
    required this.holds,
  });
}

Matrix _product(Matrix a, Matrix b) => Matrix([
  for (var r = 0; r < a.rows; r++)
    [
      for (var c = 0; c < b.cols; c++)
        [for (var k = 0; k < a.cols; k++) a.get(r, k) * b.get(k, c)]
            .fold(Rational.zero, (sum, v) => sum + v),
    ],
]);

/// Cofactor expansion along the first row: a different method from the
/// row reduction the determinant lessons use for larger matrices.
Rational _cofactorDeterminant(Matrix m) {
  if (m.rows == 1) return m.get(0, 0);
  var sum = Rational.zero;
  for (var c = 0; c < m.cols; c++) {
    if (m.get(0, c).isZero) continue;
    final term = m.get(0, c) * _cofactorDeterminant(m.submatrix(0, c));
    sum = c.isEven ? sum + term : sum - term;
  }
  return sum;
}

/// The size of the largest square submatrix with a nonzero determinant.
///
/// Once a nonzero k×k minor is found, the rank is k unless one of the minors
/// that add a row and a column to it is nonzero (bordering minors), so only
/// those are computed, not every minor of the matrix.
int _minorRank(Matrix m) {
  final rows = <int>[];
  final cols = <int>[];
  bool border() {
    for (var r = 0; r < m.rows; r++) {
      if (rows.contains(r)) continue;
      for (var c = 0; c < m.cols; c++) {
        if (cols.contains(c)) continue;
        final minor = Matrix([
          for (final i in [...rows, r])
            [
              for (final j in [...cols, c]) m.get(i, j),
            ],
        ]);
        if (_cofactorDeterminant(minor).isZero) continue;
        rows.add(r);
        cols.add(c);
        return true;
      }
    }
    return false;
  }

  while (border()) {}
  return rows.length;
}

Matrix _column(List<Rational> values) => Matrix([
  for (final v in values) [v],
]);

/// The last list [resultChecks] built for a solution, dropped with it.
final _checks = Expando<(String locale, List<ResultCheck>)>();

/// Checks for [solution], computed once per solution and language: exact
/// arithmetic on long fractions costs about as much as solving, and the last
/// step is rebuilt on every pause, drag or speed change. Empty when the
/// operation has no independent check worth showing (a sum, a product, an
/// echelon form) or failed.
List<ResultCheck> resultChecks(StepSolution solution, AppLocalizations l) {
  final known = _checks[solution];
  if (known != null && known.$1 == l.localeName) return known.$2;
  final checks = List<ResultCheck>.unmodifiable(_compute(solution, l));
  _checks[solution] = (l.localeName, checks);
  return checks;
}

List<ResultCheck> _compute(StepSolution solution, AppLocalizations l) {
  if (!solution.isSuccess) return const [];
  final a = solution.initialMatrix;
  final result = solution.result;
  switch (solution.operationKey) {
    case 'op_inverse' when result is Matrix:
      final product = _product(a, result);
      return [
        ResultCheck(
          description: l.checkInverse,
          latex: 'A \\cdot A^{-1} = ${product.toLatex()} = I',
          holds: product == Matrix.identity(a.rows),
        ),
      ];
    case 'op_determinant' when result is Rational:
      // Small matrices are taught with a formula, larger ones by row
      // reduction; each is checked with the other kind of method.
      final other = a.rows <= 3
          ? DeterminantSolver.solve(
                  a,
                  method: DeterminantMethod.triangular,
                ).result
                as Rational
          : _cofactorDeterminant(a);
      return [
        ResultCheck(
          description: a.rows <= 3 ? l.checkDetRows : l.checkDetCofactor,
          latex: '\\det(A) = ${other.toLatex()}',
          holds: other == result,
        ),
      ];
    case 'op_lu' when result is LUResult:
      final lu = _product(result.lMatrix, result.uMatrix);
      final permuted = result.pMatrix == null
          ? a
          : _product(result.pMatrix!, a);
      return [
        ResultCheck(
          description: l.checkLu,
          latex:
              '${result.isPermuted ? 'L U = P A' : 'L U = A'} = ${lu.toLatex()}',
          holds: lu == permuted,
        ),
      ];
    case 'op_linear_systems'
        when result is LinearSystemResult &&
            result.type == LinearSystemType.unique:
      final coefficients = Matrix([
        for (var r = 0; r < a.rows; r++)
          [for (var c = 0; c < a.cols - 1; c++) a.get(r, c)],
      ]);
      final b = _column([
        for (var r = 0; r < a.rows; r++) a.get(r, a.cols - 1),
      ]);
      final ax = _product(coefficients, _column(result.uniqueSolution!));
      return [
        ResultCheck(
          description: l.checkSystem,
          latex: 'A\\mathbf{x} = ${ax.toLatex()} = \\mathbf{b}',
          holds: ax == b,
        ),
      ];
    case 'op_rank_nullity' when result is RankNullityResult:
      // rank + nullity = n holds by construction; the rank itself is
      // confirmed by minors instead of elimination.
      final rank = _minorRank(a);
      return [
        ResultCheck(
          description: l.checkRank,
          latex:
              '\\text{rank}(A) = $rank \\quad '
              '\\text{nullity}(A) = ${a.cols} - $rank = ${a.cols - rank}',
          holds: rank == result.rank && a.cols - rank == result.nullity,
        ),
      ];
    case 'op_eigen' when result is EigenResult:
      return _eigenChecks(a, result, l);
  }
  return const [];
}

/// Av = λv for every basis vector of every eigenpair, rational or not.
///
/// Each product is recomputed here from A and v in the eigenvalue's field
/// Q(λ) = Q[x]/(m), where λ is the class of x: exact arithmetic that proves
/// the identity for every root of m at once, without reading anything the
/// solver concluded. A zero vector never passes.
List<ResultCheck> _eigenChecks(
  Matrix a,
  EigenResult result,
  AppLocalizations l,
) {
  final checks = <ResultCheck>[];
  for (final (i, pair) in result.eigenpairs.indexed) {
    final value = pair.eigenvalue;
    final field = NumberField(value.minimalPolynomial);
    final lambda = field.generator;
    final rational = value.rationalValue;
    final symbol = '\\lambda_{${i + 1}}';
    for (final v in pair.eigenspaceBasis) {
      final k = checks.length + 1;
      final av = [
        for (var r = 0; r < a.rows; r++)
          [for (var c = 0; c < a.cols; c++) field.rational(a.get(r, c)) * v[c]]
              .fold(field.zero, (sum, e) => sum + e),
      ];
      final lv = [for (final e in v) lambda * e];
      final holds =
          v.any((e) => !e.isZero) &&
          av.length == lv.length &&
          [for (var r = 0; r < av.length; r++) av[r] == lv[r]].every((h) => h);
      final String avLatex;
      final String scale;
      if (rational != null) {
        avLatex = _column([for (final e in av) e[0]]).toLatex();
        // λv written as mathematicians do: v, -v, 3v.
        scale = rational == Rational.one
            ? ''
            : rational == Rational.minusOne
            ? '-'
            : '${rational.toLatex()}\\,';
      } else {
        final entries = [
          for (final e in av)
            value.elementLatex(
              e,
              symbol: value.degree == 3 ? symbol : r'\lambda',
            ),
        ].join(r' \\ ');
        avLatex = '\\begin{pmatrix}$entries\\end{pmatrix}';
        scale = '$symbol\\,';
      }
      checks.add(
        ResultCheck(
          description: l.checkEigen,
          latex: 'A\\mathbf{v}_{$k} = $avLatex = $scale\\mathbf{v}_{$k}',
          holds: holds,
        ),
      );
    }
  }
  return checks;
}

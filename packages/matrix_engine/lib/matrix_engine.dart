/// Deterministic, step-by-step linear algebra and matrix engine.
library;

export 'src/rational/rational.dart';
export 'src/algebra/polynomial.dart';
export 'src/algebra/number_field.dart';
export 'src/model/matrix.dart';
export 'src/model/step.dart';
export 'src/algorithms/gauss_jordan.dart';
export 'src/algorithms/determinant.dart';
export 'src/algorithms/inverse.dart';
export 'src/algorithms/arithmetic.dart';
export 'src/algorithms/linear_systems.dart';
export 'src/algorithms/rank_nullity.dart';
export 'src/algorithms/eigen.dart';
export 'src/algorithms/exact_spectrum.dart'
    show ExactEigenvalue, ExactEigenpair;
export 'src/algorithms/lu_decomposition.dart';
export 'src/algorithms/operand.dart' show formulaOperandLatex;

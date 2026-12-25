import 'package:matrix_engine/matrix_engine.dart';

/// The exact value of a written calculation: integers, `\frac`, `\cdot`,
/// `+`, `-` and brackets, plain or `\left…\right`.
///
/// It reads what a learner reads and shares no code with the solvers.
/// Anything else, including an operand after a sign without brackets
/// (`3 + -2`), throws a [FormatException].
Rational latexValue(String latex) {
  final parser = _LatexParser(latex);
  final value = parser.sum();
  parser.end();
  return value;
}

/// The two sides of `left = right`.
(Rational, Rational) latexEquation(String latex) {
  final sides = latex.split('=');
  if (sides.length != 2) throw FormatException('Not one equation', latex);
  return (latexValue(sides[0]), latexValue(sides[1]));
}

class _LatexParser {
  _LatexParser(this.source);

  final String source;
  int _at = 0;

  static final _space = RegExp(r'\s*');
  static final _digits = RegExp(r'[0-9]+');

  bool _take(String token) {
    _at = _space.matchAsPrefix(source, _at)!.end;
    if (!source.startsWith(token, _at)) return false;
    _at += token.length;
    return true;
  }

  void _need(String token) {
    if (!_take(token)) throw FormatException('Expected "$token"', source, _at);
  }

  void end() {
    _take('');
    if (_at != source.length) throw FormatException('Unread', source, _at);
  }

  Rational sum() {
    // Only the first term may carry a bare sign.
    var value = _take('-') ? -_product() : _product();
    while (true) {
      if (_take('+')) {
        value += _product();
      } else if (_take('-')) {
        value -= _product();
      } else {
        return value;
      }
    }
  }

  Rational _product() {
    var value = _factor();
    while (_take(r'\cdot')) {
      value *= _factor();
    }
    return value;
  }

  Rational _factor() {
    if (_take(r'\left(')) {
      final value = sum();
      _need(r'\right)');
      return value;
    }
    if (_take('(')) {
      final value = sum();
      _need(')');
      return value;
    }
    if (_take(r'\frac')) return _group() / _group();
    final digits = _digits.matchAsPrefix(source, _at);
    if (digits == null) throw FormatException('Expected a number', source, _at);
    _at = digits.end;
    return Rational(BigInt.parse(digits[0]!));
  }

  Rational _group() {
    _need('{');
    final value = sum();
    _need('}');
    return value;
  }
}

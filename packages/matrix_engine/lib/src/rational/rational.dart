/// Exact rational number (fraction) implementation for deterministic linear algebra.
/// Avoids floating-point precision drift by storing numbers as [BigInt] numerator and denominator.
class Rational implements Comparable<Rational> {
  final BigInt num;
  final BigInt den;

  static final Rational zero = Rational(BigInt.zero);
  static final Rational one = Rational(BigInt.one);
  static final Rational minusOne = Rational(-BigInt.one);

  factory Rational(dynamic numerator, [dynamic denominator]) {
    BigInt n;
    if (numerator is BigInt) {
      n = numerator;
    } else if (numerator is int) {
      n = BigInt.from(numerator);
    } else if (numerator is String) {
      n = BigInt.parse(numerator);
    } else {
      throw ArgumentError('Invalid numerator type: ${numerator.runtimeType}');
    }

    BigInt d;
    if (denominator == null) {
      d = BigInt.one;
    } else if (denominator is BigInt) {
      d = denominator;
    } else if (denominator is int) {
      d = BigInt.from(denominator);
    } else if (denominator is String) {
      d = BigInt.parse(denominator);
    } else {
      throw ArgumentError(
        'Invalid denominator type: ${denominator.runtimeType}',
      );
    }

    if (d == BigInt.zero) {
      throw const DivisionByZeroException();
    }

    // Normalize signs: denominator must be positive
    if (d < BigInt.zero) {
      n = -n;
      d = -d;
    }

    if (n == BigInt.zero) {
      return Rational._internal(BigInt.zero, BigInt.one);
    }

    final gcdVal = _gcd(n.abs(), d);
    return Rational._internal(n ~/ gcdVal, d ~/ gcdVal);
  }

  Rational._internal(this.num, this.den);

  // A worked solution writes the same value in many formulas, and turning a
  // long BigInt into digits is slow, most of all in JavaScript.
  String? _latex;

  factory Rational.fromInt(int n) => Rational(BigInt.from(n), BigInt.one);

  /// Parse strings like "3", "-5", "3/4", "-12/7", "0.25", "-1.5"
  static Rational? tryParse(String input) {
    final s = input.trim();
    if (s.isEmpty) return null;

    if (s.contains('/')) {
      final parts = s.split('/');
      if (parts.length != 2) return null;
      final n = _parseInteger(parts[0].trim());
      final d = _parseInteger(parts[1].trim());
      if (n == null || d == null || d == BigInt.zero) return null;
      return Rational(n, d);
    }

    if (s.contains('.')) {
      final parts = s.split('.');
      if (parts.length != 2) return null;
      final whole = _parseInteger(parts[0].trim());
      final decStr = parts[1].trim();
      if (whole == null || !_digits.hasMatch(decStr)) return null;
      final dec = BigInt.parse(decStr);

      final isNegative = parts[0].trim().startsWith('-');
      final factor = BigInt.from(10).pow(decStr.length);
      final totalNum = (whole.abs() * factor) + dec;
      final signedNum = isNegative ? -totalNum : totalNum;
      return Rational(signedNum, factor);
    }

    final n = _parseInteger(s);
    if (n != null) {
      return Rational(n, BigInt.one);
    }

    return null;
  }

  static final _digits = RegExp(r'^[0-9]+$');
  static final _integer = RegExp(r'^[+-]?[0-9]+$');

  // BigInt.tryParse also reads `0x` hexadecimal, which is not a number a
  // learner means to type.
  static BigInt? _parseInteger(String s) =>
      _integer.hasMatch(s) ? BigInt.parse(s) : null;

  static Rational parse(String input) {
    final r = tryParse(input);
    if (r == null) {
      throw FormatException('Cannot parse "$input" as a Rational');
    }
    return r;
  }

  /// Greatest common divisor of [a] and [b], both at least 0, by Lehmer's
  /// method (Knuth, TAOCP 4.5.2, Algorithm L).
  ///
  /// It is here for the web build: dart2js runs BigInt in software, where
  /// Euclid's loop pays a long division for every quotient. Here the
  /// quotients come from the leading 30 bits in int arithmetic while those
  /// bits decide them, and one linear combination then applies the whole
  /// run. Every int stays below 2^53, so JavaScript numbers are exact too.
  static BigInt _gcd(BigInt a, BigInt b) {
    if (a < b) (a, b) = (b, a);
    while (a.bitLength > 52) {
      if (b == BigInt.zero) return a;
      final shift = a.bitLength - 30;
      var x = (a >> shift).toInt();
      var y = (b >> shift).toInt();
      // The run so far maps (a, b) to (p·a + q·b, r·a + s·b).
      var p = 1, q = 0, r = 0, s = 1;
      while (y + r != 0 && y + s != 0) {
        final quotient = (x + p) ~/ (y + r);
        // The dropped low bits could change the next quotient: stop here.
        if (quotient != (x + q) ~/ (y + s)) break;
        (p, r) = (r, p - quotient * r);
        (q, s) = (s, q - quotient * s);
        (x, y) = (y, x - quotient * y);
      }
      (a, b) = q == 0
          ? (b, a % b)
          : (
              a * BigInt.from(p) + b * BigInt.from(q),
              a * BigInt.from(r) + b * BigInt.from(s),
            );
    }
    var x = a.toInt();
    var y = b.toInt();
    while (y != 0) {
      (x, y) = (y, x % y);
    }
    return BigInt.from(x);
  }

  bool get isZero => num == BigInt.zero;
  bool get isOne => num == BigInt.one && den == BigInt.one;
  bool get isNegative => num < BigInt.zero;
  bool get isPositive => num > BigInt.zero;
  bool get isInteger => den == BigInt.one;

  Rational operator +(Rational other) => _add(other.num, other.den);

  Rational operator -(Rational other) => _add(-other.num, other.den);

  Rational operator *(Rational other) => _multiply(other.num, other.den);

  Rational operator /(Rational other) {
    if (other.num == BigInt.zero) {
      throw const DivisionByZeroException();
    }
    return other.num.isNegative
        ? _multiply(-other.den, -other.num)
        : _multiply(other.den, other.num);
  }

  // Both operands are already in lowest terms, so the result can be reduced
  // with gcds of the operands rather than one gcd of the full cross product
  // (Knuth, TAOCP 4.5.1). Elimination on fractional 5×5 input grows
  // denominators to thousands of bits, where that gcd dominated solve time.
  Rational _add(BigInt n2, BigInt d2) {
    if (den == d2) return Rational(num + n2, den);
    final g = _gcd(den, d2);
    if (g == BigInt.one) {
      return Rational._internal(num * d2 + n2 * den, den * d2);
    }
    final t = num * (d2 ~/ g) + n2 * (den ~/ g);
    if (t == BigInt.zero) return zero;
    final g2 = _gcd(t.abs(), g);
    return Rational._internal(t ~/ g2, (den ~/ g) * (d2 ~/ g2));
  }

  Rational _multiply(BigInt n2, BigInt d2) {
    if (num == BigInt.zero || n2 == BigInt.zero) return zero;
    final g1 = _gcd(num.abs(), d2);
    final g2 = _gcd(n2.abs(), den);
    return Rational._internal(
      (num ~/ g1) * (n2 ~/ g2),
      (den ~/ g2) * (d2 ~/ g1),
    );
  }

  Rational operator -() => Rational._internal(-num, den);

  Rational abs() => isNegative ? -this : this;

  Rational inverse() {
    if (isZero) throw const DivisionByZeroException();
    return Rational(den, num);
  }

  Rational pow(int exponent) {
    if (exponent == 0) return Rational.one;
    if (exponent > 0) {
      return Rational(num.pow(exponent), den.pow(exponent));
    }
    return Rational(den.pow(-exponent), num.pow(-exponent));
  }

  double toDouble() => num.toDouble() / den.toDouble();

  /// Formatted LaTeX string, e.g. "0", "5", "-\frac{3}{4}"
  String toLatex() => _latex ??= _writeLatex();

  String _writeLatex() {
    if (den == BigInt.one) return num.toString();
    if (num < BigInt.zero) {
      return '-\\frac{${(-num)}}{$den}';
    }
    return '\\frac{$num}{$den}';
  }

  /// Compact text format: "0", "3", "-5/7"
  @override
  String toString() {
    if (den == BigInt.one) return num.toString();
    return '$num/$den';
  }

  /// Human friendly display, with optional decimal rounding.
  String toDisplayString({bool asDecimal = false, int decimalPlaces = 2}) {
    if (asDecimal) return toDecimalString(decimalPlaces);
    return toString();
  }

  /// Rounds half away from zero to [places] decimals with exact integer
  /// arithmetic. Unlike [toDouble], values beyond the double range never turn
  /// into `NaN` or `Infinity`.
  String toDecimalString([int places = 4]) {
    if (places < 0) throw RangeError.value(places, 'places');
    final factor = BigInt.from(10).pow(places);
    final scaled = num.abs() * factor;
    var rounded = scaled ~/ den;
    if ((scaled % den) * BigInt.two >= den) rounded += BigInt.one;
    final sign = isNegative && rounded != BigInt.zero ? '-' : '';
    if (places == 0) return '$sign$rounded';
    final digits = rounded.toString().padLeft(places + 1, '0');
    final split = digits.length - places;
    return '$sign${digits.substring(0, split)}.${digits.substring(split)}';
  }

  /// Whether the decimal expansion ends within [places] digits, so that
  /// [toDecimalString] with that many places is exact rather than rounded.
  bool terminatesWithin(int places) =>
      BigInt.from(10).pow(places) % den == BigInt.zero;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Rational &&
          runtimeType == other.runtimeType &&
          num == other.num &&
          den == other.den;

  @override
  int get hashCode => Object.hash(num, den);

  @override
  int compareTo(Rational other) {
    final diff = (num * other.den) - (other.num * den);
    if (diff > BigInt.zero) return 1;
    if (diff < BigInt.zero) return -1;
    return 0;
  }

  bool operator <(Rational other) => compareTo(other) < 0;
  bool operator <=(Rational other) => compareTo(other) <= 0;
  bool operator >(Rational other) => compareTo(other) > 0;
  bool operator >=(Rational other) => compareTo(other) >= 0;
}

class DivisionByZeroException implements Exception {
  final String message;
  const DivisionByZeroException([
    this.message = 'Division by zero is undefined.',
  ]);

  @override
  String toString() => 'DivisionByZeroException: $message';
}

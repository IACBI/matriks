import '../rational/rational.dart';

/// [value] as a term or factor inside a calculation written in a step text.
/// A negative value is bracketed, so a reader never meets "3 + -15" or
/// "2 \cdot -4".
///
/// Step texts show inline notation, not typeset formulas, so the brackets
/// are plain; a typeset formula uses [formulaOperandLatex].
String operandLatex(Rational value) =>
    value.isNegative ? '(${value.toLatex()})' : value.toLatex();

/// [operandLatex] for a typeset formula, where brackets fit their content.
String formulaOperandLatex(Rational value) =>
    value.isNegative ? bracketLatex(value.toLatex()) : value.toLatex();

/// [latex] in brackets as tall as a fraction inside them.
String bracketLatex(String latex) =>
    latex.contains(r'\frac') ? '\\left($latex\\right)' : '($latex)';

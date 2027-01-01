import 'package:material_ui/material_ui.dart';

/// The colours that carry mathematical meaning, per theme. Everything else
/// comes from the [ColorScheme].
///
/// Each reaches 4.5:1 on the page, a card and a raised surface, so it can be
/// a border, an icon or text; `test/theme_palette_test.dart` checks it.
@immutable
class MathColors extends ThemeExtension<MathColors> {
  /// The row, entry or column being used: pivot and source.
  final Color used;

  /// The entry that changes, and a finished zero.
  final Color changed;

  /// Products counted with +, ĵ, a right answer.
  final Color positive;

  /// Products counted with −, a reversed orientation, a wrong answer.
  final Color negative;

  /// Entries that are not part of the step, and copied columns.
  final Color muted;
  final Color bracket;

  /// An entry, option or key that can be pressed or edited.
  final Color field;
  final bool dark;

  const MathColors({
    required this.used,
    required this.changed,
    required this.positive,
    required this.negative,
    required this.muted,
    required this.bracket,
    required this.field,
    required this.dark,
  });

  static const light = MathColors(
    used: Color(0xFF9A5F06),
    changed: Color(0xFF0F7292),
    positive: Color(0xFF1B7558),
    negative: Color(0xFFC23B3B),
    muted: Color(0xFF5D6B7D),
    bracket: Color(0xFF5D6B7D),
    field: Color(0xFFFFFFFF),
    dark: false,
  );

  static const night = MathColors(
    used: Color(0xFFE0A03A),
    changed: Color(0xFF56BCDA),
    positive: Color(0xFF55C79F),
    negative: Color(0xFFF28B82),
    muted: Color(0xFFA8B6C9),
    bracket: Color(0xFF8C9BB0),
    field: Color(0xFF252F3D),
    dark: true,
  );

  /// Coloured chalk on a green board.
  static const chalkboard = MathColors(
    used: Color(0xFFF2B24C),
    changed: Color(0xFF7ACFEA),
    positive: Color(0xFF8ADB9F),
    negative: Color(0xFFFF9E90),
    muted: Color(0xFFB2C1B6),
    bracket: Color(0xFFD9DCCB),
    field: Color(0xFF274036),
    dark: true,
  );

  /// The theme's colours; a plain [ThemeData] gets those of its brightness.
  static MathColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MathColors>() ??
        (theme.brightness == Brightness.dark ? night : light);
  }

  /// Fills behind an entry, from the strongest role to the quietest.
  Color strong(Color color) => color.withValues(alpha: dark ? .28 : .16);
  Color soft(Color color) => color.withValues(alpha: dark ? .18 : .09);
  Color faint(Color color) => color.withValues(alpha: dark ? .12 : .05);

  /// Text on a solid [color]: whichever of black and white reads better.
  static Color on(Color color) =>
      color.computeLuminance() > 0.179 ? Colors.black : Colors.white;

  @override
  MathColors copyWith({
    Color? used,
    Color? changed,
    Color? positive,
    Color? negative,
    Color? muted,
    Color? bracket,
    Color? field,
    bool? dark,
  }) => MathColors(
    used: used ?? this.used,
    changed: changed ?? this.changed,
    positive: positive ?? this.positive,
    negative: negative ?? this.negative,
    muted: muted ?? this.muted,
    bracket: bracket ?? this.bracket,
    field: field ?? this.field,
    dark: dark ?? this.dark,
  );

  @override
  MathColors lerp(MathColors? other, double t) => other == null
      ? this
      : MathColors(
          used: Color.lerp(used, other.used, t)!,
          changed: Color.lerp(changed, other.changed, t)!,
          positive: Color.lerp(positive, other.positive, t)!,
          negative: Color.lerp(negative, other.negative, t)!,
          muted: Color.lerp(muted, other.muted, t)!,
          bracket: Color.lerp(bracket, other.bracket, t)!,
          field: Color.lerp(field, other.field, t)!,
          dark: t < .5 ? dark : other.dark,
        );
}

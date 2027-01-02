import 'package:material_ui/material_ui.dart';

import 'chalk.dart';
import 'math_colors.dart';

/// Surfaces, ink and the action colour of one theme.
class _Palette {
  final Color primary;
  final Color onPrimary;
  final Color scaffold;
  final Color surface;
  final Color variant;
  final Color border;
  final Color outline;
  final Color ink;
  final Color secondaryInk;
  final Color error;
  final MathColors math;
  const _Palette({
    required this.primary,
    required this.onPrimary,
    required this.scaffold,
    required this.surface,
    required this.variant,
    required this.border,
    required this.outline,
    required this.ink,
    required this.secondaryInk,
    required this.error,
    required this.math,
  });
}

/// Shared tokens. Widgets read colours from the theme: the [ColorScheme] for
/// surfaces and actions, [MathColors] for mathematical roles.
class AppTheme {
  static const primaryBlue = Color(0xFF2455B2);
  static const primaryBlueDark = Color(0xFFAAC7FF);
  static const scaffoldLight = Color(0xFFF5F7FA);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const surfaceVariantLight = Color(0xFFEDF0F4);
  static const scaffoldDark = Color(0xFF101A29);
  static const surfaceDark = Color(0xFF182537);
  static const surfaceVariantDark = Color(0xFF252F3D);

  /// Ink on paper.
  static const _light = _Palette(
    primary: primaryBlue,
    onPrimary: Color(0xFFFFFFFF),
    scaffold: scaffoldLight,
    surface: surfaceLight,
    variant: surfaceVariantLight,
    border: Color(0xFFD7DDE5),
    outline: Color(0xFF7B8798),
    ink: Color(0xFF202938),
    secondaryInk: Color(0xFF526174),
    error: Color(0xFFB3261E),
    math: MathColors.light,
  );

  /// Blue-black for studying at night.
  static const _dark = _Palette(
    primary: primaryBlueDark,
    onPrimary: Color(0xFF10274D),
    scaffold: scaffoldDark,
    surface: surfaceDark,
    variant: surfaceVariantDark,
    border: Color(0xFF3B4758),
    outline: Color(0xFF77869B),
    ink: Color(0xFFEEF2F7),
    secondaryInk: Color(0xFFBCC7D6),
    error: Color(0xFFFFB4AB),
    math: MathColors.night,
  );

  /// White chalk on slate, with one pistachio stick for actions. The other
  /// colours of the box are left to the mathematics.
  static const _chalkboard = _Palette(
    primary: Color(0xFFC9E096),
    onPrimary: Color(0xFF242E12),
    scaffold: Color(0xFF262B2C),
    surface: Color(0xFF2C3233),
    variant: Color(0xFF394041),
    border: Color(0xFF50595A),
    outline: Color(0xFF8D9694),
    ink: Color(0xFFF2F2ED),
    secondaryInk: Color(0xFFC6CBC7),
    error: Color(0xFFFFB0A6),
    math: MathColors.chalkboard,
  );

  /// Badges and row labels.
  static const radiusXs = 6.0;
  static const radiusSm = 8.0;
  static const radiusMd = 12.0;
  static const radiusLg = 20.0;
  static const radiusXl = 24.0;
  static const contentWidth = 1280.0;

  /// Width of single-column reading and form screens (practice, settings).
  static const readingWidth = 720.0;
  static const pressMs = 120;
  static const stateMs = 180;
  static const panelMs = 220;

  /// Bundled glyphs the default text font lacks (see pubspec.yaml): arrows,
  /// sub/superscripts and math symbols, and the CJK characters of the
  /// Chinese interface. Without them the web build fetches fallback fonts
  /// from Google at runtime, and shows boxes offline.
  static const symbolFallback = ['MatriksSymbols', 'MatriksCJK'];

  static Duration motion(BuildContext context, [int milliseconds = stateMs]) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Duration(milliseconds: milliseconds);

  /// Bottom sheets slide in, or appear at once with reduced motion.
  static AnimationStyle? sheetMotion(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? AnimationStyle.noAnimation
      : null;
  static final ThemeData lightTheme = _build(false);
  static final ThemeData darkTheme = _build(true);

  /// [chalkboard] replaces the dark theme's palette.
  static ThemeData studio(
    bool dark, {
    bool compact = false,
    bool chalkboard = false,
  }) => _build(dark, compact: compact, chalkboard: chalkboard);

  static ThemeData _build(
    bool dark, {
    bool compact = false,
    bool chalkboard = false,
  }) {
    final onBoard = dark && chalkboard;
    final palette = !dark
        ? _light
        : onBoard
        ? _chalkboard
        : _dark;
    final _Palette(
      :primary,
      :surface,
      :scaffold,
      :variant,
      :ink,
      :secondaryInk,
      :border,
    ) = palette;
    // One brand colour for actions; amber and cyan stay free for the
    // mathematical roles they mark.
    final scheme =
        ColorScheme.fromSeed(
          seedColor: primary,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: primary,
          onPrimary: palette.onPrimary,
          // The chosen segment and the rail's indicator.
          secondaryContainer: Color.alphaBlend(
            primary.withValues(alpha: .16),
            surface,
          ),
          onSecondaryContainer: ink,
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: secondaryInk,
          // Every tone Material picks a component's surface from. Left out,
          // they keep the seed's own greys, and the menus did.
          surfaceContainerLowest: surface,
          surfaceContainerLow: surface,
          surfaceContainer: surface,
          surfaceContainerHigh: surface,
          surfaceContainerHighest: variant,
          surfaceBright: surface,
          surfaceDim: scaffold,
          // Messages are drawn on the ink colour.
          inverseSurface: ink,
          onInverseSurface: scaffold,
          inversePrimary: dark ? palette.onPrimary : primaryBlueDark,
          outline: palette.outline,
          outlineVariant: border,
          error: palette.error,
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // Desktop platforms default to compact controls with no padding around
      // them, which leaves chips and buttons under the 44 px minimum.
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radiusMd),
    );
    const buttonText = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      fontFamilyFallback: symbolFallback,
    );
    return base.copyWith(
      extensions: [
        palette.math,
        BoardStyle(chalk: onBoard),
      ],
      pageTransitionsTheme: onBoard
          ? onChalkboard(const PageTransitionsTheme())
          : null,
      listTileTheme: ListTileThemeData(
        minTileHeight: compact ? 48 : 64,
        contentPadding: EdgeInsets.symmetric(horizontal: compact ? 12 : 20),
      ),
      // The board is painted once behind the whole page. Its own colour,
      // unseen: fading to Colors.transparent, which is black, would darken
      // the page on the way.
      scaffoldBackgroundColor: onBoard
          ? scaffold.withValues(alpha: 0)
          : scaffold,
      dividerColor: border,
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
      ),
      focusColor: primary.withValues(alpha: 0.18),
      hoverColor: primary.withValues(alpha: 0.06),
      // Every style sets its own tracking: Material's English geometry would
      // otherwise add up to 0.5 px per letter, which loosens body paragraphs
      // and step explanations noticeably.
      textTheme: base.textTheme
          .apply(bodyColor: ink, displayColor: ink)
          .copyWith(
            headlineLarge: TextStyle(
              fontSize: 30,
              height: 1.15,
              letterSpacing: -1.2,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
            headlineMedium: TextStyle(
              fontSize: 24,
              height: 1.2,
              letterSpacing: -0.7,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
            headlineSmall: TextStyle(
              fontSize: 22,
              height: 1.25,
              letterSpacing: -0.3,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            titleLarge: TextStyle(
              letterSpacing: 0,
              fontSize: 20,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            titleMedium: TextStyle(
              letterSpacing: 0,
              fontSize: 16,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            titleSmall: TextStyle(
              letterSpacing: 0,
              fontSize: 14,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            bodyLarge: TextStyle(
              fontSize: 16,
              height: 1.5,
              letterSpacing: 0,
              color: ink,
            ),
            bodyMedium: TextStyle(
              fontSize: 14,
              height: 1.5,
              letterSpacing: 0,
              color: ink,
            ),
            bodySmall: TextStyle(
              letterSpacing: 0.1,
              fontSize: 12,
              height: 1.4,
              color: secondaryInk,
            ),
            labelLarge: TextStyle(
              letterSpacing: 0,
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: ink,
            ),
            labelMedium: TextStyle(
              letterSpacing: 0.2,
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: secondaryInk,
            ),
            // Material's 11 px default is below the 12 px floor for labels.
            labelSmall: TextStyle(
              letterSpacing: 0.2,
              fontSize: 12,
              height: 1.3,
              fontWeight: FontWeight.w500,
              color: secondaryInk,
            ),
          )
          .apply(fontFamilyFallback: symbolFallback),
      appBarTheme: AppBarTheme(
        backgroundColor: onBoard ? scaffold.withValues(alpha: 0) : scaffold,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamilyFallback: symbolFallback,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: shape.copyWith(side: BorderSide(color: border)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 48),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: shape,
          textStyle: buttonText,
          animationDuration: const Duration(milliseconds: pressMs),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: scheme.onPrimary,
          minimumSize: const Size(48, 48),
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: buttonText,
          animationDuration: const Duration(milliseconds: pressMs),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 48),
          side: BorderSide(color: scheme.outline),
          shape: shape,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: buttonText,
          animationDuration: const Duration(milliseconds: pressMs),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          minimumSize: const Size(48, 48),
          shape: shape,
          textStyle: buttonText,
          animationDuration: const Duration(milliseconds: pressMs),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        hintStyle: TextStyle(
          color: secondaryInk,
          fontFamilyFallback: symbolFallback,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        // Stated rather than left to Material, whose defaults drew a field
        // in error with a border and message off the app's error colour.
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        errorStyle: TextStyle(
          color: scheme.error,
          fontSize: 12,
          height: 1.4,
          fontFamilyFallback: symbolFallback,
        ),
      ),
      chipTheme: ChipThemeData(
        // Transparent, so a chip on a card matches the card instead of
        // showing the page colour through it.
        backgroundColor: Colors.transparent,
        selectedColor: primary.withValues(alpha: 0.12),
        side: BorderSide(color: border),
        shape: shape,
        labelStyle: TextStyle(
          // 14 px medium, as labelLarge: at 13 px regular the thin stems
          // rendered at under 4.5:1 although the colour itself is ink.
          fontSize: 14,
          fontWeight: FontWeight.w500,
          letterSpacing: 0,
          color: ink,
          fontFamilyFallback: symbolFallback,
          // Chips fade a label that overflows its one line. On the web, a
          // label laid out before a runtime fallback font (Chinese) arrived
          // keeps reporting that overflow, so its glyphs stayed faded along
          // the bottom. Chip labels are short and never need the fade.
          overflow: TextOverflow.visible,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      // A menu opens over cards of its own colour, so it has their border.
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        shape: shape.copyWith(side: BorderSide(color: border)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: shape.copyWith(side: BorderSide(color: border)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusXl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        contentTextStyle: TextStyle(
          color: scaffold,
          fontSize: 14,
          fontFamilyFallback: symbolFallback,
        ),
        shape: shape,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: border,
        linearMinHeight: 4,
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: ink,
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        textStyle: TextStyle(
          color: scaffold,
          fontSize: 12,
          fontFamilyFallback: symbolFallback,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
    );
  }
}

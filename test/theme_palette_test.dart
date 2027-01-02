import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/theme/chalk.dart';
import 'package:matriks/core/theme/math_colors.dart';
import 'package:matriks/features/step_player/widgets/determinant_lines_painter.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

void main() {
  final themes = {
    'light': AppTheme.studio(false),
    'dark': AppTheme.studio(true),
    'chalkboard': AppTheme.studio(true, chalkboard: true),
  };

  for (final MapEntry(key: name, value: theme) in themes.entries) {
    final scheme = theme.colorScheme;
    final math = theme.extension<MathColors>()!;
    final surfaces = {
      'page': scheme.surfaceDim,
      'card': scheme.surface,
      'raised': scheme.surfaceContainerHighest,
      if (theme.extension<BoardStyle>()!.chalk)
        'wiped page': Color.alphaBlend(
          scheme.onSurface.withValues(alpha: Chalkboard.maxHaze),
          scheme.surfaceDim,
        ),
    };

    test('$name: text, actions and roles are readable on every surface', () {
      final inks = {
        'ink': scheme.onSurface,
        'secondary': scheme.onSurfaceVariant,
        'muted': math.muted,
        'action': scheme.primary,
        'error': scheme.error,
        'used': math.used,
        'changed': math.changed,
        'positive': math.positive,
        'negative': math.negative,
        'basis': math.basis,
      };
      for (final ink in inks.entries) {
        for (final surface in surfaces.entries) {
          expect(
            _contrast(ink.value, surface.value),
            greaterThanOrEqualTo(4.5),
            reason: '${ink.key} on ${surface.key}',
          );
        }
      }
      expect(
        _contrast(scheme.onPrimary, scheme.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(scheme.inversePrimary, scheme.inverseSurface),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('$name: control outlines and brackets reach 3:1', () {
      for (final surface in surfaces.entries) {
        for (final line in [scheme.outline, math.bracket]) {
          expect(
            _contrast(line, surface.value),
            greaterThanOrEqualTo(3),
            reason: surface.key,
          );
        }
      }
      for (final (color, alpha, surface) in [
        // Counted diagonals, a changed entry, the unit square's edge.
        (math.positive, DeterminantLinesPainter.fadedAlpha, scheme.surfaceDim),
        (math.negative, DeterminantLinesPainter.fadedAlpha, scheme.surfaceDim),
        (math.changed, .85, scheme.surfaceDim),
        (math.used, .85, scheme.surface),
      ]) {
        final drawn = Color.alphaBlend(color.withValues(alpha: alpha), surface);
        expect(_contrast(drawn, surface), greaterThanOrEqualTo(3));
      }
      final field = theme.inputDecorationTheme.enabledBorder!;
      expect(field.borderSide.color, scheme.outline);
    });

    test('$name: entries and marks stay readable on their own fills', () {
      for (final role in [
        math.used,
        math.changed,
        math.positive,
        math.negative,
        scheme.primary,
      ]) {
        for (final surface in surfaces.values) {
          final fill = Color.alphaBlend(math.strong(role), surface);
          expect(_contrast(scheme.onSurface, fill), greaterThanOrEqualTo(4.5));
          // Borders and icons of the role over its own fill.
          expect(_contrast(role, fill), greaterThanOrEqualTo(3));
        }
        expect(_contrast(MathColors.on(role), role), greaterThanOrEqualTo(4.5));
      }
    });
  }

  for (final MapEntry(key: name, value: theme) in themes.entries) {
    test('$name: no two roles of one scene share a hue', () {
      final math = theme.extension<MathColors>()!;
      double apart(Color a, Color b) {
        final d = (HSVColor.fromColor(a).hue - HSVColor.fromColor(b).hue).abs();
        return d > 180 ? 360 - d : d;
      }

      for (final (a, b) in [
        (math.used, math.changed),
        (math.positive, math.negative),
        (math.used, math.negative),
        (math.basis, math.positive),
        (math.basis, math.used),
        (math.basis, math.negative),
      ]) {
        expect(apart(a, b), greaterThanOrEqualTo(30));
      }
    });
  }

  test('The three themes are three palettes', () {
    for (final pick in <Color Function(ThemeData)>[
      (t) => t.colorScheme.primary,
      (t) => t.colorScheme.surface,
      (t) => t.extension<MathColors>()!.used,
      (t) => t.extension<MathColors>()!.changed,
    ]) {
      expect(themes.values.map(pick).toSet(), hasLength(3));
    }
  });

  testWidgets('A theme without the palette gets one by brightness', (
    tester,
  ) async {
    for (final (brightness, expected) in [
      (Brightness.light, MathColors.light),
      (Brightness.dark, MathColors.night),
    ]) {
      late MathColors seen;
      await tester.pumpWidget(
        Theme(
          data: ThemeData(brightness: brightness),
          child: Builder(
            builder: (context) {
              seen = MathColors.of(context);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(seen, same(expected));
    }
  });
}

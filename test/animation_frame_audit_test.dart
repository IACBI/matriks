import 'dart:math' as math;
import 'dart:ui' show Paragraph;

import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matriks/app.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/theme/math_colors.dart';
import 'package:matriks/core/widgets/math_text.dart';
import 'package:matriks/core/widgets/matrix_bracket.dart';
import 'package:matriks/core/widgets/option_chip.dart';
import 'package:matriks/features/practice/views/practice_screen.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';
import 'package:matriks/features/step_player/cubit/player_cubit.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/step_player/widgets/determinant_lines_painter.dart';
import 'package:matriks/features/step_player/widgets/instruction_lesson.dart';
import 'package:matriks/features/step_player/widgets/matrix_cell_widget.dart';
import 'package:matriks/features/step_player/widgets/matrix_display_grid.dart';
import 'package:matriks/features/step_player/widgets/role_badge.dart';
import 'package:matriks/features/step_player/widgets/step_card.dart';
import 'package:matriks/features/transform_visualizer/models/transform_matrix.dart';
import 'package:matriks/features/transform_visualizer/views/transform_visualizer_screen.dart';
import 'package:matriks/features/transform_visualizer/widgets/transform_grid_painter.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';
import 'package:matrix_engine/matrix_engine.dart';

import 'all_shapes_ui_test.dart' show loadMathFonts;

/// Defects found by looking at every animation frame by frame, each at the
/// moments it showed.

const _frame = Duration(milliseconds: 16);
const _phone = Size(390, 760);
const _desktop = Size(1280, 900);

Matrix _ints(List<List<int>> rows) => Matrix.fromInts(rows);

Matrix _fractions(List<List<String>> rows) => Matrix([
  for (final row in rows) [for (final v in row) Rational.parse(v)],
]);

final _full5 = _ints([
  [2, 1, 3, 1, 4],
  [1, 3, 2, 5, 1],
  [4, 1, 2, 3, 2],
  [3, 2, 5, 1, 1],
  [1, 4, 1, 2, 3],
]);

Widget _app(Widget home, {bool still = false}) => BlocProvider(
  create: (_) => SettingsCubit(),
  child: MaterialApp(
    theme: AppTheme.lightTheme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    // As the app's own switch does it. The system's setting also makes
    // Flutter shorten every animation, which would hide one left running.
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    home: home,
  ),
);

void _view(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<PlayerCubit> _open(
  WidgetTester tester,
  StepSolution solution, {
  Size size = _phone,
  bool still = false,
}) async {
  _view(tester, size);
  await tester.pumpWidget(
    _app(
      StepPlayerScreen(
        key: ObjectKey(solution),
        solution: solution,
        topicTitle: 'Lesson',
      ),
      still: still,
    ),
  );
  await tester.pump();
  return tester.element(find.byType(MatrixDisplayGrid)).read<PlayerCubit>();
}

Future<void> _run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _close(WidgetTester tester, PlayerCubit cubit) async {
  cubit.pause();
  await tester.pumpAndSettle();
}

final _viewport = find.byKey(const ValueKey('matrix-viewport'));
final _cells = find.byType(MatrixCellWidget);

Finder _inside(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

/// What is drawn of a cell's box at this moment, mid-fade included.
BoxDecoration _box(WidgetTester tester, Finder cell) =>
    tester
            .widget<DecoratedBox>(
              _inside(cell, find.byType(DecoratedBox)).first,
            )
            .decoration
        as BoxDecoration;

Color _border(BoxDecoration box) => (box.border! as Border).top.color;

/// How much of [element] shows through the fades around it.
double _opacity(Element element) {
  var opacity = 1.0;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is FadeTransition) opacity *= widget.opacity.value;
    return widget is! MatrixCellWidget;
  });
  return opacity;
}

/// The texts of a cell that can be seen.
List<String> _texts(Finder cell) => [
  for (final e in _inside(cell, find.byType(MathText)).evaluate())
    if (_opacity(e) > .01) (e.widget as MathText).latex,
];

Finder _rowLabel(int r) => _inside(
  _viewport,
  find.ancestor(
    of: find.text('R${r + 1}'),
    matching: find.byType(AnimatedContainer),
  ),
);

Color _labelBorder(WidgetTester tester, int r) {
  final box =
      tester
              .widget<DecoratedBox>(
                _inside(_rowLabel(r), find.byType(DecoratedBox)).first,
              )
              .decoration
          as BoxDecoration;
  return (box.border as Border?)?.top.color ?? const Color(0x00000000);
}

double _scroll(WidgetTester tester) =>
    tester.widget<SingleChildScrollView>(_viewport).controller!.position.pixels;

/// Where a painter writes. It disposes of its text when it is done.
class _LabelCanvas extends TestRecordingCanvas {
  final labels = <Rect>[];

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) =>
      labels.add(offset & Size(paragraph.longestLine, paragraph.height));
}

List<Invocation> _painted(CustomPainter painter, Size size) {
  final canvas = TestRecordingCanvas();
  painter.paint(canvas, size);
  return [for (final call in canvas.invocations) call.invocation];
}

void main() {
  group('A change of theme', () {
    for (final (name, from, to) in [
      ('dark to chalkboard', (ThemeMode.dark, false), (ThemeMode.dark, true)),
      ('chalkboard to light', (ThemeMode.dark, true), (ThemeMode.light, true)),
    ]) {
      testWidgets('$name leaves no moment unpainted or darker than both', (
        tester,
      ) async {
        await tester.pumpWidget(
          MatrixEducatorApp(
            initialSettings: SettingsState(
              themeMode: from.$1,
              chalkboard: from.$2,
            ),
          ),
        );
        await tester.pumpAndSettle();
        // A patch of page beside the centred content.
        Future<(int, int)> patch() async {
          final layer =
              tester.binding.renderViews.first.debugLayer! as OffsetLayer;
          final image = layer.toImageSync(const Rect.fromLTWH(4, 300, 1, 1));
          final bytes = (await tester.runAsync(image.toByteData))!;
          image.dispose();
          return (
            bytes.getUint8(0) + bytes.getUint8(1) + bytes.getUint8(2),
            bytes.getUint8(3),
          );
        }

        final before = (await patch()).$1;
        tester
            .element(find.byType(Scaffold).first)
            .read<SettingsCubit>()
            .setThemeMode(to.$1, chalkboard: to.$2);
        final seen = <(int, int)>[];
        for (var ms = 0; ms < 640; ms += 16) {
          await tester.pump(_frame);
          seen.add(await patch());
        }
        await tester.pumpAndSettle();
        final after = (await patch()).$1;
        for (final (i, (light, alpha)) in seen.indexed) {
          expect(alpha, 255, reason: '${i * 16} ms');
          expect(
            light,
            greaterThanOrEqualTo(math.min(before, after) - 6),
            reason: '${i * 16} ms',
          );
        }
      });
    }
  });

  testWidgets('The next practice question starts clean', (tester) async {
    _view(tester, const Size(900, 1400));
    await tester.pumpWidget(_app(const PracticeScreen()));
    await tester.pumpAndSettle();
    final correct = find.text('A');
    await tester.tap(correct);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next Question'));
    await tester.pump();
    await tester.pump(_frame);
    for (var i = 0; i < _cells.evaluate().length; i++) {
      final cell = _cells.at(i);
      final value = tester.widget<MatrixCellWidget>(cell).value;
      expect(_texts(cell), [value.toLatex()], reason: 'entry $i');
    }
    Color option(String letter) =>
        (tester
                    .widget<DecoratedBox>(
                      _inside(
                        find.byKey(ValueKey('quiz-option-$letter')),
                        find.byType(DecoratedBox),
                      ).first,
                    )
                    .decoration
                as BoxDecoration)
            .color!;
    expect(option('A'), option('B'));
    await tester.pumpAndSettle();
  });

  group('From one step to the next', () {
    testWidgets('no cell keeps the text of the step before', (tester) async {
      final solution = GaussJordanSolver.solve(
        _ints([
          [0, 2, 1],
          [3, 1, 4],
          [1, 5, 9],
        ]),
      );
      final cubit = await _open(tester, solution);
      final last = solution.steps.length - 1;
      for (final i in [last, 0, last - 1, 1, 2, 3, 1]) {
        cubit.jumpToStep(i);
        await tester.pump();
        await tester.pump(_frame);
        final step = solution.steps[i];
        final swap = step.transformation is RowSwapTransformation;
        final shown = swap ? step.matrixAfter : step.matrixBefore;
        for (var n = 0; n < 9; n++) {
          expect(_texts(_cells.at(n)), [
            shown.get(n ~/ 3, n % 3).toLatex(),
          ], reason: 'step $i, entry $n');
        }
        // Let the results come, so there is something to leave behind.
        await _run(tester, 2600);
      }
      await _close(tester, cubit);
    });

    for (final (name, solution) in [
      (
        'LU',
        LUDecompositionSolver.solve(
          _ints([
            [0, 2, 1],
            [3, 1, 4],
            [6, 5, 9],
          ]),
        ),
      ),
      (
        'Gauss',
        GaussJordanSolver.solve(
          _ints([
            [2, 1, 1],
            [4, 2, 5],
            [6, 1, 8],
          ]),
        ),
      ),
    ]) {
      testWidgets('boxes fade where they stand, swaps included: $name', (
        tester,
      ) async {
        final cubit = await _open(tester, solution, size: _desktop);
        expect(
          solution.steps.map((s) => s.transformation),
          contains(isA<RowSwapTransformation>()),
        );
        Map<(int, int), Color> boxes() => {
          for (var i = 0; i < 9; i++)
            (
              tester.getCenter(_cells.at(i)).dx.round(),
              tester.getCenter(_cells.at(i)).dy.round(),
            ): _border(
              _box(tester, _cells.at(i)),
            ),
        };
        for (var i = 1; i < solution.steps.length; i++) {
          cubit.jumpToStep(i - 1);
          await tester.pump();
          // To the end of the step, the rows at rest.
          await _run(tester, 7000);
          cubit.pause();
          await tester.pumpAndSettle();
          final before = boxes();
          cubit.jumpToStep(i);
          // The new step is drawn in the second frame, at its first moment.
          await tester.pump();
          await tester.pump();
          expect(
            tester
                .widget<MatrixDisplayGrid>(find.byType(MatrixDisplayGrid))
                .stepIndex,
            i,
          );
          final after = boxes();
          expect(after.keys.toSet(), before.keys.toSet(), reason: 'step $i');
          for (final MapEntry(:key, :value) in before.entries) {
            final now = after[key]!;
            expect(now.a, closeTo(value.a, .02), reason: 'step $i at $key');
            if (value.a > .1) {
              expect(now.r, closeTo(value.r, .02), reason: 'step $i at $key');
              expect(now.b, closeTo(value.b, .02), reason: 'step $i at $key');
            }
          }
        }
        await _close(tester, cubit);
      });
    }

    for (final (name, solution) in [
      (
        'sums',
        MatrixArithmeticSolver.add(
          _fractions([
            ['1', '1/2'],
            ['-3', '4'],
          ]),
          _fractions([
            ['2', '5'],
            ['1/3', '-6'],
          ]),
        ),
      ),
      (
        'products',
        MatrixArithmeticSolver.multiply(
          _fractions([
            ['1', '-2'],
            ['3/4', '4'],
          ]),
          _fractions([
            ['5', '6'],
            ['-7', '1/2'],
          ]),
        ),
      ),
      (
        '2×2 inverse',
        InverseSolver.solve(
          _ints([
            [4, 7],
            [2, 6],
          ]),
        ),
      ),
      (
        '3×3 inverse',
        InverseSolver.solve(
          _ints([
            [0, 2, 1],
            [3, -5, 4],
            [1, 5, 9],
          ]),
        ),
      ),
      (
        'eigenvalues',
        EigenSolver.solve(
          _ints([
            [4, 1],
            [2, 3],
          ]),
        ),
      ),
      (
        'LU',
        LUDecompositionSolver.solve(
          _ints([
            [0, 2, 1],
            [3, 1, 4],
            [1, 5, 9],
          ]),
        ),
      ),
      (
        'rank',
        RankNullitySolver.solve(
          _ints([
            [1, 2, 3],
            [2, 4, 7],
            [3, 6, 10],
          ]),
        ),
      ),
      (
        'system',
        LinearSystemsSolver.solve(
          _ints([
            [1, 1, 1, 6],
            [0, 2, 5, -4],
            [2, 5, -1, 27],
          ]),
        ),
      ),
      (
        'determinant',
        DeterminantSolver.solve(
          _ints([
            [2, 0, 1, 3],
            [1, 3, 0, 1],
            [0, 1, 4, 2],
            [5, 0, 2, 1],
          ]),
        ),
      ),
    ]) {
      for (final size in [_phone, _desktop]) {
        testWidgets('the matrix keeps its place: $name, ${size.width}', (
          tester,
        ) async {
          final cubit = await _open(tester, solution, size: size);
          final tops = <double>{};
          for (var i = 0; i < solution.steps.length; i++) {
            cubit.jumpToStep(i);
            await tester.pump();
            await tester.pump(_frame);
            tops.add(
              (tester.getTopLeft(_viewport).dy * 10).roundToDouble() / 10,
            );
          }
          expect(tops, hasLength(1));
          await _close(tester, cubit);
        });
      }
    }
  });

  testWidgets('A tall solution does not push its whole lesson down', (
    tester,
  ) async {
    final solution = LinearSystemsSolver.solve(
      _ints([
        [2, 1, 3, 1, 4, 1],
        [1, 3, 2, 5, 1, 2],
        [4, 1, 2, 3, 2, 3],
        [3, 2, 5, 1, 1, 4],
        [1, 4, 1, 2, 3, 5],
      ]),
    );
    final cubit = await _open(tester, solution);
    final tops = <double>{};
    for (var i = 0; i < solution.steps.length - 1; i++) {
      cubit.jumpToStep(i);
      await tester.pump();
      await tester.pump(_frame);
      tops.add(tester.getTopLeft(_viewport).dy.roundToDouble());
    }
    expect(tops, hasLength(1));
    // Five rows and the sentence below them stay on a phone's screen.
    expect(tops.single, lessThan(260));
    await _close(tester, cubit);
  });

  group('A row operation', () {
    testWidgets('confirms a zero with the value, not before it', (
      tester,
    ) async {
      final cubit = await _open(
        tester,
        GaussJordanSolver.solve(
          _ints([
            [1, 2],
            [3, 4],
          ]),
        ),
      );
      var confirmed = 0;
      for (var ms = 0; ms < 5400; ms += 16) {
        await tester.pump(_frame);
        for (var i = 0; i < 4; i++) {
          final badges = _inside(
            _cells.at(i),
            find.byType(RoleBadge),
          ).evaluate().where((e) => _opacity(e) > .01);
          if (badges.isEmpty) continue;
          confirmed++;
          expect(_texts(_cells.at(i)), ['0'], reason: '$ms ms');
        }
      }
      expect(confirmed, greaterThan(0));
      await _close(tester, cubit);
    });

    testWidgets('fades its boxes in from the page, dots included', (
      tester,
    ) async {
      final cubit = await _open(
        tester,
        GaussJordanSolver.solve(
          _ints([
            [1, 2, 3],
            [4, 5, 6],
            [7, 8, 10],
          ]),
        ),
      );
      await _run(tester, 3000);
      final page = AppTheme.lightTheme.colorScheme.surfaceDim;
      final colors = MathColors.light;
      cubit.jumpToStep(1);
      await tester.pump();
      var fading = 0;
      for (var ms = 0; ms < 200; ms += 16) {
        await tester.pump(_frame);
        for (var i = 0; i < 9; i++) {
          final cell = _cells.at(i);
          final border = _border(_box(tester, cell));
          if (border.a > .05 && border.a < .95) {
            fading++;
            for (final channel in [
              (Color c) => c.r,
              (Color c) => c.g,
              (Color c) => c.b,
            ]) {
              final ends = [page, colors.used, colors.changed].map(channel);
              expect(
                channel(border),
                greaterThanOrEqualTo(ends.reduce(math.min) - .01),
                reason: 'entry $i at $ms ms',
              );
            }
          }
          for (final e in _inside(cell, find.byType(DecoratedBox)).evaluate()) {
            final dot = (e.widget as DecoratedBox).decoration as BoxDecoration;
            if (dot.shape != BoxShape.circle) continue;
            expect(
              dot.color!.a,
              lessThanOrEqualTo(border.a + .05),
              reason: 'dot $i at $ms ms',
            );
          }
        }
      }
      expect(fading, greaterThan(0));
      await _close(tester, cubit);
    });

    testWidgets('puts no dot beside a calculation in its cell', (tester) async {
      final solution = GaussJordanSolver.solve(_full5);
      final index = solution.steps.indexWhere(
        (s) => s.transformation is RowEliminationTransformation,
      );
      final cubit = await _open(tester, solution);
      cubit.jumpToStep(index);
      await tester.pump();
      await tester.pump(_frame);
      final target =
          (solution.steps[index].transformation as RowEliminationTransformation)
              .targetRow;
      final entry = _cells.at(target * 5 + 1);
      double dot() => [
        for (final box in tester.widgetList<DecoratedBox>(
          _inside(entry, find.byType(DecoratedBox)),
        ))
          if (box.decoration case BoxDecoration(
            shape: BoxShape.circle,
            :final color?,
          ))
            color.a,
      ].single;
      bool calculating() =>
          tester.widget<MatrixCellWidget>(entry).calculationLatex != null;
      for (var ms = 0; ms < 5000 && !calculating(); ms += 16) {
        await tester.pump(_frame);
      }
      expect(calculating(), isTrue);
      // By the time the calculation can be read.
      await _run(tester, 250);
      expect(calculating(), isTrue);
      expect(dot(), closeTo(0, .01));
      while (calculating()) {
        await tester.pump(_frame);
      }
      await _run(tester, 250);
      expect(dot(), greaterThan(.5));
      await _close(tester, cubit);
    });

    testWidgets('marks the scaled row as the one that changes', (tester) async {
      final solution = GaussJordanSolver.solve(
        _ints([
          [2, 4],
          [1, 5],
        ]),
      );
      final index = solution.steps.indexWhere(
        (s) => s.transformation is RowScaleTransformation,
      );
      final cubit = await _open(tester, solution);
      cubit.jumpToStep(index);
      await tester.pump();
      await _run(tester, 400);
      final row =
          (solution.steps[index].transformation as RowScaleTransformation).row;
      final label = _labelBorder(tester, row);
      expect(label.withValues(alpha: 1), MathColors.light.changed);
      await _close(tester, cubit);
    });

    testWidgets('has its outline arrive before the first result', (
      tester,
    ) async {
      final solution = GaussJordanSolver.solve(_full5);
      final index = solution.steps.indexWhere(
        (s) => s.transformation is RowEliminationTransformation,
      );
      final cubit = await _open(tester, solution, size: _desktop);
      cubit.jumpToStep(index);
      await tester.pump();
      await tester.pump(_frame);
      final target =
          (solution.steps[index].transformation as RowEliminationTransformation)
              .targetRow;
      final entry = _cells.at(target * 5);
      final before = tester.widget<MatrixCellWidget>(entry).value;
      var seen = false;
      for (var ms = 0; ms < 5000; ms += 16) {
        await tester.pump(_frame);
        final cell = tester.widget<MatrixCellWidget>(entry);
        if (cell.calculationLatex != null || cell.value == before) continue;
        seen = true;
        for (final e in _inside(_viewport, find.byType(Opacity)).evaluate()) {
          expect((e.widget as Opacity).opacity, closeTo(0, .01));
        }
      }
      expect(seen, isTrue);
      await _close(tester, cubit);
    });

    testWidgets('on a phone shows all of column 1, then returns to it', (
      tester,
    ) async {
      final solution = GaussJordanSolver.solve(_full5);
      final cubit = await _open(tester, solution);
      final index = solution.steps.indexWhere(
        (s) =>
            s.transformation is RowEliminationTransformation &&
            s.highlights.any(
              (h) => h.type == HighlightType.zeroed && h.col == 0,
            ),
      );
      cubit.jumpToStep(index);
      await tester.pump();
      expect(
        tester
            .widget<SingleChildScrollView>(_viewport)
            .controller!
            .position
            .maxScrollExtent,
        greaterThan(40),
      );
      // Preparation, five columns of 1200 ms, and a look at the last result.
      await _run(tester, 1500 + 6000 + 500);
      expect(cubit.state.currentStepIndex, index);
      expect(
        tester.getRect(_cells.at(4)).right,
        lessThanOrEqualTo(_phone.width),
      );
      // The text now speaks of the zero in column 1.
      await _run(tester, 1300);
      expect(cubit.state.currentStepIndex, index);
      expect(_scroll(tester), 0);
      await _close(tester, cubit);
    });
  });

  testWidgets('Row labels follow the rows that trade places', (tester) async {
    final solution = GaussJordanSolver.solve(
      _ints([
        [0, 2, 1],
        [0, 1, 4],
        [1, 5, 9],
      ]),
    );
    final swap = solution.steps.first.transformation as RowSwapTransformation;
    final cubit = await _open(tester, solution);
    await _run(tester, 400);

    // The colour of the cells standing beside a label, by their place.
    Color beside(int r) {
      final y = tester.getCenter(_rowLabel(r)).dy;
      final cell = List.generate(
        9,
        _cells.at,
      ).firstWhere((cell) => (tester.getCenter(cell).dy - y).abs() < 8);
      return _border(_box(tester, cell)).withValues(alpha: 1);
    }

    void matches(String when) {
      for (final r in [swap.rowA, swap.rowB]) {
        expect(
          _labelBorder(tester, r).withValues(alpha: 1),
          beside(r),
          reason: '$when, R${r + 1}',
        );
      }
    }

    matches('before they move');
    // 1200 ms of preparation, 1100 ms of movement.
    await _run(tester, 2300);
    matches('after they moved');
    await _close(tester, cubit);
  });

  testWidgets('A small augmented matrix fits a phone, brackets included', (
    tester,
  ) async {
    final cubit = await _open(
      tester,
      LinearSystemsSolver.solve(
        _ints([
          [0, 2, 1, 7],
          [3, 1, 4, 1],
          [1, 5, 9, 2],
        ]),
      ),
    );
    final bracket = _inside(_viewport, find.byType(MatrixBracket)).last;
    expect(
      tester.getRect(bracket).right,
      lessThanOrEqualTo(tester.getRect(_viewport).right),
    );
    expect(
      tester
          .widget<SingleChildScrollView>(_viewport)
          .controller!
          .position
          .maxScrollExtent,
      0,
    );
    await _close(tester, cubit);
  });

  testWidgets('A product keeps the term it is adding in view', (tester) async {
    final a = _ints([
      [12, -11, 13],
      [14, 15, 16],
      [17, 18, 19],
    ]);
    final cubit = await _open(tester, MatrixArithmeticSolver.multiply(a, a));
    for (var term = 0; term < 3; term++) {
      // Near the end of each term's 1400 ms.
      await _run(tester, term == 0 ? 1500 + 1300 : 1400);
      final cell = _cells.first;
      final latex = tester.widget<MatrixCellWidget>(cell).calculationLatex!;
      expect(r'\cdot'.allMatches(latex), hasLength(term + 1));
      final text = _inside(cell, find.byType(MathText)).last;
      expect(
        tester.getRect(text).right,
        lessThanOrEqualTo(tester.getRect(cell).right),
        reason: 'term $term',
      );
    }
    await _close(tester, cubit);
  });

  testWidgets('The entries of a sum stand on one line', (tester) async {
    final cubit = await _open(
      tester,
      MatrixArithmeticSolver.add(
        _fractions([
          ['2'],
        ]),
        _fractions([
          ['1/2'],
        ]),
      ),
    );
    Finder entry(String name) => find.byWidgetPredicate(
      (w) => w is MathText && w.latex.startsWith('${name}_{'),
    );
    expect(
      tester.getCenter(entry('A')).dy,
      closeTo(tester.getCenter(entry('B')).dy, 1),
    );
    await _close(tester, cubit);
  });

  group('Determinant rings', () {
    testWidgets('go around a fraction, not through it', (tester) async {
      final cubit = await _open(
        tester,
        DeterminantSolver.solve(
          _fractions([
            ['1/2', '2/3'],
            ['3/4', '4/5'],
          ]),
        ),
        size: _desktop,
      );
      await _run(tester, 2800);
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DeterminantLinesPainter,
      );
      final ring =
          _painted(
                    tester.widget<CustomPaint>(paint).painter!,
                    tester.getSize(paint),
                  )
                  .firstWhere((c) => c.memberName == #drawRRect)
                  .positionalArguments
                  .first
              as RRect;
      final number = tester.getSize(
        _inside(_cells.first, find.byType(MathText)).first,
      );
      expect(ring.height, greaterThan(number.height));
      await _close(tester, cubit);
    });

    test('stand before the line that leaves them', () {
      final step = DeterminantSolver.solve(
        _ints([
          [1, 2],
          [3, 4],
        ]),
      ).steps.first;
      for (var i = 1; i < 200; i++) {
        final calls = _painted(
          DeterminantLinesPainter(
            rows: 2,
            cols: 2,
            cellWidth: 80,
            cellHeight: 64,
            transformation: step.transformation,
            progress: i / 2000,
            colors: MathColors.light,
          ),
          const Size(160, 128),
        );
        double alpha(Symbol member, int paintAt) =>
            (calls
                        .firstWhere((c) => c.memberName == member)
                        .positionalArguments[paintAt]
                    as Paint)
                .color
                .a;
        expect(
          alpha(#drawLine, 2),
          lessThanOrEqualTo(alpha(#drawRRect, 1) + 1e-6),
          reason: '$i',
        );
      }
    });
  });

  testWidgets('A system without a solution says so from the start', (
    tester,
  ) async {
    final solution = LinearSystemsSolver.solve(
      _ints([
        [1, 1, 2],
        [1, 1, 3],
      ]),
    );
    final cubit = await _open(tester, solution);
    cubit.jumpToStep(solution.steps.length - 1);
    await tester.pump();
    await _run(tester, 400);
    expect(
      tester
          .widgetList<RoleBadge>(_inside(_viewport, find.byType(RoleBadge)))
          .map((badge) => badge.text),
      ['≠ 0'],
    );
    // No entry was made zero here, so the legend names no such mark.
    expect(
      _inside(find.byType(RoleLegend), find.byType(RoleBadge)),
      findsNothing,
    );
    await _close(tester, cubit);
  });

  testWidgets('L stands inside its brackets', (tester) async {
    final solution = LUDecompositionSolver.solve(
      _ints([
        [2, 1, 1],
        [4, 3, 3],
        [8, 7, 9],
      ]),
    );
    final cubit = await _open(tester, solution);
    cubit.jumpToStep(
      solution.steps.indexWhere(
        (s) => s.transformation is LUEliminationTransformation,
      ),
    );
    await tester.pump();
    await tester.pump(_frame);
    // The bracket as drawn, without its widget's margin.
    final bracket = tester.getRect(
      _inside(find.byType(MatrixBracket).first, find.byType(CustomPaint)),
    );
    final entries = find
        .ancestor(
          of: find.byWidgetPredicate((w) => w is MathText && w.fontSize == 16),
          matching: find.byWidgetPredicate(
            (w) => w is Container && w.decoration is BoxDecoration,
          ),
        )
        .evaluate()
        .map((e) => tester.getRect(find.byWidget(e.widget)));
    expect(entries, hasLength(9));
    expect(
      entries.map((r) => r.bottom).reduce(math.max),
      lessThanOrEqualTo(bracket.bottom + .01),
    );
    expect(
      entries.map((r) => r.top).reduce(math.min),
      greaterThanOrEqualTo(bracket.top - .01),
    );
    await _close(tester, cubit);
  });

  testWidgets('The canvas holds the vectors of a very large matrix', (
    tester,
  ) async {
    _view(tester, _desktop);
    await tester.pumpWidget(_app(const TransformVisualizerScreen()));
    await tester.pumpAndSettle();
    TransformGridPainter painter() => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<TransformGridPainter>()
        .single;
    await tester.enterText(find.byType(TextField).first, '1000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    for (final back in [false, true]) {
      if (back) await tester.tap(find.text('Scale'));
      for (var ms = 0; ms < 1300; ms += 16) {
        await tester.pump(_frame);
        final p = painter();
        for (final end in [Offset(p.a, p.c), Offset(p.b, p.d)]) {
          expect(
            math.max(end.dx.abs(), end.dy.abs()),
            lessThan(p.viewRadius),
            reason: '$ms ms, back: $back',
          );
        }
      }
    }
    await tester.pumpAndSettle();
  });

  testWidgets('Restarting a 2×2 lesson on a swap fades its boxes in', (
    tester,
  ) async {
    final solution = GaussJordanSolver.solve(
      _ints([
        [0, 2],
        [3, 1],
      ]),
      const EliminationOptions(toRref: false),
    );
    expect(solution.steps.first.transformation, isA<RowSwapTransformation>());
    final cubit = await _open(tester, solution);
    cubit.jumpToStep(solution.steps.length - 1);
    await _run(tester, 9000);
    final top = tester.getTopLeft(_cells.first).dy;
    // The row at the top at this moment, whichever row it is called.
    double alpha() => [
      for (var i = 0; i < 4; i++)
        if ((tester.getTopLeft(_cells.at(i)).dy - top).abs() < 1)
          _border(_box(tester, _cells.at(i))).a,
    ].first;
    final before = alpha();
    cubit.play();
    await tester.pump();
    await tester.pump();
    final after = alpha();
    await _run(tester, 400);
    final settled = alpha();
    expect((after - before).abs(), lessThan(.1));
    expect((settled - before).abs(), greaterThan(.3));
    await _close(tester, cubit);
  });

  testWidgets('The outline of the row used comes in with its boxes', (
    tester,
  ) async {
    final solution = GaussJordanSolver.solve(_full5);
    final cubit = await _open(tester, solution, size: _desktop);
    cubit.jumpToStep(
      solution.steps.indexWhere(
        (s) => s.transformation is RowEliminationTransformation,
      ),
    );
    await tester.pump();
    await tester.pump(_frame);
    double outline() => tester
        .widgetList<Opacity>(_inside(_viewport, find.byType(Opacity)))
        .map((o) => o.opacity)
        .reduce(math.max);
    expect(outline(), lessThan(.2));
    await _run(tester, 300);
    expect(outline(), closeTo(.7, .01));
    await _close(tester, cubit);
  });

  group('With reduced motion', () {
    testWidgets('a phone shows the column a step is about', (tester) async {
      final cubit = await _open(
        tester,
        GaussJordanSolver.solve(_full5),
        still: true,
      );
      final scroll = tester
          .state<ScrollableState>(
            _inside(_viewport, find.byType(Scrollable)).first,
          )
          .position;
      expect(scroll.maxScrollExtent, greaterThan(0));
      for (var ms = 0; ms < 3000; ms += 50) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(scroll.pixels, 0, reason: '$ms ms');
      }
      cubit.pause();
      await tester.pump();
      await tester.pump(_frame);
      expect(scroll.pixels, 0, reason: 'paused');
      await _close(tester, cubit);
    });

    testWidgets('menus open and close at once', (tester) async {
      final cubit = await _open(
        tester,
        GaussJordanSolver.solve(_full5),
        still: true,
      );
      cubit.pause();
      await tester.pumpAndSettle();
      final entries = find.byWidgetPredicate((w) => w is PopupMenuEntry);
      final menu = find
          .ancestor(of: entries.first, matching: find.byType(Material))
          .first;
      final buttons = find.byWidgetPredicate((w) => w is PopupMenuButton);
      expect(buttons, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        await tester.tap(buttons.at(i));
        await tester.pump();
        await tester.pump(_frame);
        final opening = tester.getSize(menu);
        await tester.pumpAndSettle();
        expect(opening, tester.getSize(menu));
        await tester.tapAt(const Offset(5, 400));
        await tester.pump();
        await tester.pump(_frame);
        expect(entries, findsNothing);
        await tester.pumpAndSettle();
      }
    });
  });

  test('A determinant step names what its products come to', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    InstructionLesson lesson(MatrixStep step) => InstructionLesson.forStep(
      transformation: step.transformation,
      before: step.matrixBefore,
      after: step.matrixAfter,
      l10n: l10n,
    );
    // One product is not a sum.
    final two = DeterminantSolver.solve(
      _ints([
        [1, 2],
        [3, 4],
      ]),
    ).steps;
    for (final step in two.take(2)) {
      expect(lesson(step).result, isNot(contains('sum')));
    }
    // A difference is not a sum, and is the whole determinant.
    final inverse =
        InverseSolver.solve(
          _ints([
            [4, 7],
            [2, 6],
          ]),
        ).steps.firstWhere(
          (s) => s.transformation is DeterminantCrossProductTransformation,
        );
    expect(lesson(inverse).calculations.last, endsWith('= 10'));
    expect(lesson(inverse).result, 'The difference is the determinant.');
    // The totals the last Sarrus step subtracts have been seen before.
    final three = DeterminantSolver.solve(
      _ints([
        [2, 1, 3],
        [0, 4, 1],
        [5, 2, 6],
      ]),
    ).steps;
    expect(lesson(three[0]).calculations.last, '48 + 5 + 0 = 53');
    expect(lesson(three[1]).calculations.last, '60 + 4 + 0 = 64');
    expect(lesson(three[2]).calculations.last, '53 - 64 = -11');
  });

  test('A determinant ring leaves the corners of a wide fraction free', () {
    final step = DeterminantSolver.solve(
      _ints([
        [1, 2],
        [3, 4],
      ]),
    ).steps.first;
    const value = Size(34, 40);
    final ring =
        _painted(
                  DeterminantLinesPainter(
                    rows: 2,
                    cols: 2,
                    cellWidth: 60,
                    cellHeight: 64,
                    transformation: step.transformation,
                    progress: .5,
                    colors: MathColors.light,
                    valueWidth: value.width,
                    valueHeight: value.height,
                  ),
                  const Size(120, 128),
                )
                .firstWhere((c) => c.memberName == #drawRRect)
                .positionalArguments
                .first
            as RRect;
    final number = Rect.fromCenter(
      center: ring.center,
      width: value.width,
      height: value.height,
    );
    for (final corner in [
      number.topLeft,
      number.topRight + const Offset(-.01, 0),
      number.bottomLeft + const Offset(0, -.01),
      number.bottomRight - const Offset(.01, .01),
    ]) {
      expect(ring.contains(corner), isTrue, reason: '$corner in $ring');
    }
  });

  group('The transformation canvas', () {
    Future<void> open(WidgetTester tester, Size size) async {
      _view(tester, size);
      await tester.pumpWidget(_app(const TransformVisualizerScreen()));
      await tester.pumpAndSettle();
    }

    testWidgets('keeps its controls in place while a preset is chosen', (
      tester,
    ) async {
      await open(tester, _phone);
      final chips = find.byType(OptionChip);
      List<Rect> places() => [
        for (var i = 0; i < chips.evaluate().length; i++)
          tester.getRect(chips.at(i)),
      ];
      final slider = tester.getSize(find.byType(Slider));
      final before = places();
      for (var i = 1; i <= before.length; i++) {
        tester.widget<OptionChip>(chips.at(i % before.length)).onSelected();
        for (var ms = 0; ms < 1400; ms += 16) {
          await tester.pump(_frame);
          for (final (k, rect) in places().indexed) {
            expect(
              rect,
              rectMoreOrLessEquals(before[k], epsilon: .01),
              reason: 'chip $k, $ms ms after choosing $i',
            );
          }
          expect(tester.getSize(find.byType(Slider)), slider);
          for (final mark in find.byIcon(Icons.check_rounded).evaluate()) {
            final chip = find.ancestor(
              of: find.byElementPredicate((e) => e == mark),
              matching: chips,
            );
            final shown = tester
                .widget<FadeTransition>(
                  find
                      .ancestor(
                        of: find.byElementPredicate((e) => e == mark),
                        matching: find.byType(FadeTransition),
                      )
                      .first,
                )
                .opacity
                .value;
            final label = tester.getRect(
              _inside(chip, find.text(tester.widget<OptionChip>(chip).label)),
            );
            final end = tester
                .getRect(find.byElementPredicate((e) => e == mark))
                .right;
            if (shown > .05) expect(label.left, greaterThan(end - 2));
          }
        }
      }
      await tester.pumpAndSettle();
    });

    test('never writes one label over another', () {
      final ends = [
        for (final name in ['identity', 'reflection', 'projection', 'shear'])
          TransformMatrix.preset(name),
      ];
      for (var i = 0; i + 1 < ends.length; i++) {
        for (var t = 0; t <= 100; t++) {
          final m = ends[i].interpolate(ends[i + 1], t / 100);
          final canvas = _LabelCanvas();
          TransformGridPainter(
            a: m.a,
            b: m.b,
            c: m.c,
            d: m.d,
            viewRadius: 3.5,
          ).paint(canvas, const Size(360, 260));
          final labels = canvas.labels;
          expect(labels, isNotEmpty);
          if (labels.length == 1) continue;
          expect(
            labels.first.overlaps(labels.last),
            isFalse,
            reason: 'presets $i to ${i + 1} at $t %',
          );
        }
      }
    });
  });

  // Last, because the fonts stay loaded: with the test font's square glyphs a
  // fraction is far wider than its ring.
  group('With the real maths fonts', () {
    setUpAll(loadMathFonts);

    testWidgets('a determinant ring leaves room beside a sign', (tester) async {
      final cubit = await _open(
        tester,
        DeterminantSolver.solve(
          _fractions([
            ['-12/35', '7/11'],
            ['5/13', '-2/9'],
          ]),
        ),
        size: _desktop,
      );
      await _run(tester, 2800);
      final paint = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is DeterminantLinesPainter,
      );
      final call = _painted(
        tester.widget<CustomPaint>(paint).painter!,
        tester.getSize(paint),
      ).firstWhere((c) => c.memberName == #drawRRect);
      final ring = call.positionalArguments.first as RRect;
      final stroke = (call.positionalArguments[1] as Paint).strokeWidth;
      final number = tester.getSize(
        _inside(_cells.first, find.byType(Math)).first,
      );
      expect((ring.width - stroke - number.width) / 2, greaterThan(3));
      await _close(tester, cubit);
    });
  });
}

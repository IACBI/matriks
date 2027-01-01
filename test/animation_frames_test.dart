import 'dart:math' as math;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matriks/app.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/theme/math_colors.dart';
import 'package:matriks/core/widgets/math_text.dart';
import 'package:matriks/core/widgets/matrix_bracket.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';
import 'package:matriks/features/step_player/cubit/player_cubit.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/step_player/widgets/determinant_lines_painter.dart';
import 'package:matriks/features/step_player/widgets/instruction_lesson.dart';
import 'package:matriks/features/step_player/widgets/matrix_cell_widget.dart';
import 'package:matriks/features/step_player/widgets/matrix_display_grid.dart';
import 'package:matriks/features/step_player/widgets/raised_flex.dart';
import 'package:matriks/features/transform_visualizer/views/transform_visualizer_screen.dart';
import 'package:matriks/features/transform_visualizer/widgets/transform_grid_painter.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';
import 'package:matrix_engine/matrix_engine.dart';

/// Defects seen by looking at the animations frame by frame.

const _frame = Duration(milliseconds: 16);

Widget _app(Widget home) => BlocProvider(
  create: (_) => SettingsCubit(),
  child: MaterialApp(
    theme: AppTheme.lightTheme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: home,
  ),
);

Future<PlayerCubit> _openLesson(
  WidgetTester tester,
  StepSolution solution,
) async {
  tester.view.physicalSize = const Size(390, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(StepPlayerScreen(solution: solution, topicTitle: 'Lesson')),
  );
  await tester.pump();
  return tester.element(find.byType(MatrixDisplayGrid)).read<PlayerCubit>();
}

class _Mark extends CustomPainter {
  final int id;
  final List<int> order;
  const _Mark(this.id, this.order);

  @override
  void paint(Canvas canvas, Size size) => order.add(id);

  @override
  bool shouldRepaint(_Mark old) => true;
}

List<Invocation> _painted(CustomPainter painter, Size size) {
  final canvas = TestRecordingCanvas();
  painter.paint(canvas, size);
  return [for (final call in canvas.invocations) call.invocation];
}

Iterable<(Offset, Offset, double)> _lines(List<Invocation> calls) => calls
    .where((c) => c.memberName == #drawLine)
    .map(
      (c) => (
        c.positionalArguments[0] as Offset,
        c.positionalArguments[1] as Offset,
        (c.positionalArguments[2] as Paint).color.a,
      ),
    );

void main() {
  group('Rows and entries changing places', () {
    testWidgets('are painted above the ones that stay, in tree order', (
      tester,
    ) async {
      final order = <int>[];
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RaisedFlex(
              direction: Axis.vertical,
              raised: const {0, 2},
              children: [
                for (var i = 0; i < 4; i++)
                  CustomPaint(
                    size: const Size(10, 10),
                    painter: _Mark(i, order),
                  ),
              ],
            ),
          ),
        ),
      );
      expect(order, [1, 3, 0, 2]);
    });

    testWidgets('a swap raises both rows and keeps them in the brackets', (
      tester,
    ) async {
      final cubit = await _openLesson(
        tester,
        GaussJordanSolver.solve(
          Matrix.fromInts([
            [0, 0, 2],
            [0, 3, 1],
            [1, 2, 4],
          ]),
        ),
      );
      expect(
        cubit.state.currentStep!.transformation,
        isA<RowSwapTransformation>(),
      );
      expect(
        tester
            .widget<RaisedFlex>(
              find.byWidgetPredicate(
                (w) => w is RaisedFlex && w.direction == Axis.vertical,
              ),
            )
            .raised,
        {0, 2},
      );
      final left = tester.getRect(find.byType(MatrixBracket).first).right;
      final right = tester.getRect(find.byType(MatrixBracket).last).left;
      for (var ms = 0; ms < 2400; ms += 16) {
        await tester.pump(_frame);
        for (final e in find.byType(MatrixCellWidget).evaluate()) {
          final box = e.renderObject! as RenderBox;
          final x = box.localToGlobal(Offset.zero).dx;
          // The cells' own margin is 4 px.
          expect(x + 4, greaterThanOrEqualTo(left), reason: '$ms ms');
          expect(x + box.size.width - 4, lessThanOrEqualTo(right));
        }
      }
      cubit.pause();
      await tester.pumpAndSettle();
    });

    testWidgets('the second of two swaps starts with its own values', (
      tester,
    ) async {
      final cubit = await _openLesson(
        tester,
        GaussJordanSolver.solve(
          Matrix.fromInts([
            // R1 and R3, then R2 and R3: the last row moves twice.
            [0, 4, 0],
            [0, 0, 5],
            [3, 0, 0],
          ]),
          const EliminationOptions(toRref: false, normalizePivotToOne: false),
        ),
      );
      cubit.jumpToStep(1);
      await tester.pump();
      await tester.pump(_frame);
      expect(
        cubit.state.currentStep!.transformation,
        isA<RowSwapTransformation>(),
      );
      // One text per cell: none is still fading to the other row's value.
      for (final cell in find.byType(MatrixCellWidget).evaluate()) {
        expect(
          find.descendant(
            of: find.byWidget(cell.widget),
            matching: find.byType(MathText),
          ),
          findsOneWidget,
        );
      }
      cubit.pause();
      await tester.pumpAndSettle();
    });
  });

  testWidgets('The matrix stays where it is from step to step', (tester) async {
    // Whole and fractional factors, a swap, and titles of one and two lines.
    final cubit = await _openLesson(
      tester,
      GaussJordanSolver.solve(
        Matrix.fromInts([
          [0, 0, 2],
          [0, 3, 1],
          [1, 2, 4],
        ]),
      ),
    );
    final tops = <double>{};
    for (var i = 0; i < cubit.state.totalSteps; i++) {
      cubit.jumpToStep(i);
      await tester.pump();
      await tester.pump(_frame);
      tops.add(tester.getTopLeft(find.byType(MatrixCellWidget).at(3)).dy);
    }
    expect(tops, hasLength(1));
    cubit.pause();
    await tester.pumpAndSettle();
  });

  testWidgets('A new step shows its own sentence and settles at once', (
    tester,
  ) async {
    final cubit = await _openLesson(
      tester,
      DeterminantSolver.solve(
        Matrix.fromInts([
          [1, 2],
          [3, 4],
        ]),
      ),
    );
    cubit.jumpToStep(1);
    await tester.pump();
    for (var ms = 0; ms < 5400; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    cubit.jumpToStep(2);
    await tester.pump();
    final caption = find.byType(InstructionExplanation);
    final shown = tester.widget<InstructionExplanation>(caption);
    expect(
      find.descendant(of: caption, matching: find.text(shown.lesson.source)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: caption, matching: find.byType(FadeTransition)),
      findsOneWidget,
    );
    final height = tester.getSize(caption).height;
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.getSize(caption).height, height);
    cubit.pause();
    await tester.pumpAndSettle();
  });

  group('Determinant products', () {
    DeterminantLinesPainter painter(
      StepSolution solution,
      double progress, {
      double valueWidth = 0,
    }) {
      final step = solution.steps.first;
      return DeterminantLinesPainter(
        rows: step.matrixAfter.rows,
        cols: step.matrixAfter.cols,
        cellWidth: 80,
        cellHeight: 64,
        transformation: step.transformation,
        progress: progress,
        colors: MathColors.light,
        valueWidth: valueWidth,
      );
    }

    final sarrus = DeterminantSolver.solve(
      Matrix.fromInts([
        [2, 1, 3],
        [0, 4, 1],
        [5, 2, 6],
      ]),
    );

    test('leave no dot where a line has yet to start', () {
      for (var i = 1; i < 300; i++) {
        final calls = _painted(painter(sarrus, i / 300), const Size(240, 192));
        for (final (from, to, _) in _lines(calls)) {
          expect((to - from).distance, greaterThan(0), reason: '$i');
        }
      }
    });

    test('ring a factor as its line arrives, not before', () {
      for (var i = 1; i < 100; i++) {
        final calls = _painted(painter(sarrus, i / 300), const Size(240, 192));
        final rings = calls.where((c) => c.memberName == #drawRRect).length;
        final lines = _lines(calls).toList();
        // The second ring belongs to the far end of the first line.
        if (rings < 2) continue;
        const centre = Offset(120, 96);
        expect((lines.first.$2 - centre).distance, lessThan(35), reason: '$i');
      }
    });

    test('change from frame to frame without a jump', () {
      Map<Offset, double> alphas(double progress) => {
        for (final (from, _, alpha) in _lines(
          _painted(painter(sarrus, progress), const Size(240, 192)),
        ))
          from: alpha,
      };
      var last = alphas(1 / 1000);
      for (var i = 2; i <= 1000; i++) {
        final now = alphas(i / 1000);
        for (final MapEntry(:key, :value) in last.entries) {
          expect(now[key], closeTo(value, .02), reason: '$i');
        }
        last = now;
      }
    });

    test('have rings wide enough for a long number', () {
      double width(double value) =>
          (_painted(painter(sarrus, 1, valueWidth: value), const Size(240, 192))
                      .firstWhere((c) => c.memberName == #drawRRect)
                      .positionalArguments
                      .first
                  as RRect)
              .width;
      expect(width(12), closeTo(64 * .34 * 2, 1e-9));
      expect(width(60), 70);
      expect(width(500), lessThan(80));
    });

    testWidgets('are listed while their own diagonal is traced', (
      tester,
    ) async {
      // det = 2·3 − 1·5 in one step: two diagonals, then their difference.
      final step = InverseSolver.solve(
        Matrix.fromInts([
          [2, 1],
          [5, 3],
        ]),
      ).steps.first;
      await tester.pumpWidget(
        _app(
          Scaffold(
            body: SingleChildScrollView(
              child: MatrixDisplayGrid(
                snapshot: step.matrixAfter,
                snapshotBefore: step.matrixBefore,
                transformation: step.transformation,
                highlights: step.highlights,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      int active() => tester
          .widget<InstructionExplanation>(find.byType(InstructionExplanation))
          .activeCalculation;
      // Preparation 1500 ms, then 1400 ms for each product.
      await tester.pump(const Duration(milliseconds: 2800));
      expect(active(), 0);
      await tester.pump(const Duration(milliseconds: 200));
      expect(active(), 1);
      await tester.pump(const Duration(milliseconds: 1200));
      expect(active(), 1);
      await tester.pumpAndSettle();
    });
  });

  group('The transformation canvas', () {
    const size = Size(300, 300);

    test('keeps the lines that are still apart while others close up', () {
      Set<double> upright(double d) => {
        for (final (from, to, alpha) in _lines(
          _painted(TransformGridPainter(a: 1, b: 0, c: 0, d: d), size),
        ))
          if ((from.dx - to.dx).abs() < 1e-6 && alpha > .9)
            (from.dx * 1000).roundToDouble(),
      };
      final apart = upright(1);
      expect(apart.length, greaterThan(6));
      // A reflection passes through a flat plane on its way from 1 to −1.
      for (final d in [.5, .1, .03, .004, -.004, -.03, -.1, -.5]) {
        expect(upright(d), apart, reason: 'd = $d');
      }
    });

    test('thins crowded lines gradually', () {
      double ink(double d) =>
          _lines(_painted(TransformGridPainter(a: 1, b: 0, c: 0, d: d), size))
              .fold(0.0, (sum, line) => sum + line.$3);
      var last = ink(1);
      for (var i = 1; i <= 800; i++) {
        final now = ink(1 - i / 1000);
        expect((now - last).abs(), lessThan(4), reason: '$i');
        last = now;
      }
    });

    test('draws a singular matrix as one line', () {
      for (final (from, to, _) in _lines(
        _painted(TransformGridPainter(a: .5, b: .5, c: .5, d: .5), size),
      )) {
        final delta = to - from;
        // Reference lines are upright or level, and the arrows start at the
        // centre; every other line is the diagonal through it.
        if (from == const Offset(150, 150)) continue;
        if (delta.dx.abs() < 1e-6 || delta.dy.abs() < 1e-6) continue;
        final middle = Offset.lerp(from, to, .5)!;
        expect((middle - const Offset(150, 150)).distance, lessThan(1e-6));
      }
    });

    test('carries a label along when its vector turns downwards', () {
      double plate(double d) =>
          (_painted(TransformGridPainter(a: 1, b: 0, c: 0, d: d), size)
                      .where((c) => c.memberName == #drawRRect)
                      .last
                      .positionalArguments
                      .first
                  as RRect)
              .top;
      var last = plate(1);
      for (var i = 1; i <= 200; i++) {
        final now = plate(1 - i / 100);
        expect((now - last).abs(), lessThan(4), reason: '$i');
        last = now;
      }
    });

    testWidgets('zooms to a new target without a jump', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const TransformVisualizerScreen()));
      await tester.pumpAndSettle();
      double radius() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((p) => p.painter)
          .whereType<TransformGridPainter>()
          .single
          .viewRadius;
      Future<void> follow() async {
        var last = radius();
        for (var ms = 0; ms < 1300; ms += 16) {
          await tester.pump(_frame);
          final now = radius();
          expect(math.max(now / last, last / now), lessThan(1.2));
          last = now;
        }
      }

      expect(radius(), 3.5);
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await follow();
      expect(radius(), closeTo(1.4 * 11, 1e-9));
      await tester.tap(find.text('Scale'));
      await follow();
      // The new target needs no more room than the plain plane.
      expect(radius(), closeTo(3.5, 1e-9));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('The reduced motion setting stops the step list sliding', (
    tester,
  ) async {
    for (final reduced in [true, false]) {
      await tester.pumpWidget(
        MatrixEducatorApp(
          key: ValueKey(reduced),
          initialSettings: SettingsState(reduceMotion: reduced),
        ),
      );
      await tester.pumpAndSettle();
      final solution = DeterminantSolver.solve(
        Matrix.fromInts([
          [1, 2],
          [3, 4],
        ]),
      );
      Navigator.of(tester.element(find.byType(Scaffold).first)).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              StepPlayerScreen(solution: solution, topicTitle: 'Lesson'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byIcon(Icons.list_rounded));
      await tester.pump();
      await tester.pump(_frame);
      expect(
        ModalRoute.of(tester.element(find.byType(BottomSheet)))!
            .animation!
            .isCompleted,
        reduced,
      );
      await tester.pumpAndSettle();
    }
  });

  testWidgets('The reduced motion setting stops pages sliding', (tester) async {
    for (final reduced in [true, false]) {
      await tester.pumpWidget(
        MatrixEducatorApp(
          key: ValueKey(reduced),
          initialSettings: SettingsState(reduceMotion: reduced),
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold).first);
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => const Text('page')));
      await tester.pump();
      await tester.pump(_frame);
      expect(
        ModalRoute.of(tester.element(find.text('page')))!
            .animation!
            .isCompleted,
        reduced,
      );
      await tester.pumpAndSettle();
    }
  });
}

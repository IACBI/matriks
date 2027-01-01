import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/widgets/math_text.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';
import 'package:matriks/features/step_player/cubit/player_cubit.dart';
import 'package:matriks/features/step_player/result_check.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/step_player/widgets/instruction_lesson.dart';
import 'package:matriks/features/step_player/widgets/matrix_cell_widget.dart';
import 'package:matriks/features/step_player/widgets/matrix_display_grid.dart';
import 'package:matriks/features/step_player/widgets/player_control_bar.dart';
import 'package:matriks/features/step_player/widgets/prediction_card.dart';
import 'package:matriks/features/step_player/widgets/solution_summary.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';
import 'package:matrix_engine/matrix_engine.dart';

/// Defects found by the review of the step player (2026-12-25).

Widget _app(
  Widget home, {
  SettingsState settings = const SettingsState(),
  String locale = 'en',
  bool dark = false,
}) => BlocProvider(
  create: (_) => SettingsCubit(initial: settings),
  child: MaterialApp(
    theme: AppTheme.studio(dark),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: Locale(locale),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(disableAnimations: settings.reduceMotion),
      child: child!,
    ),
    home: home,
  ),
);

void _size(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

PlayerCubit _player(WidgetTester tester) =>
    tester.element(find.byType(MatrixDisplayGrid)).read<PlayerCubit>();

/// The factor, 7, appears nowhere in the matrix itself.
StepSolution _elimination() => GaussJordanSolver.solve(
  Matrix.fromInts([
    [1, 2, 3],
    [7, 5, 4],
    [0, 1, 2],
  ]),
);

/// Every text and formula inside the lesson stage that is actually painted.
List<String> _visibleTexts(WidgetTester tester) {
  final texts = <String>[];
  for (final element
      in find
          .descendant(
            of: find.byType(MatrixDisplayGrid),
            matching: find.byWidgetPredicate((w) => w is Text || w is MathText),
          )
          .evaluate()) {
    // Calculation lines not revealed yet are laid out but not painted.
    var hidden = false;
    element.visitAncestorElements((ancestor) {
      final widget = ancestor.widget;
      if (widget is Visibility && !widget.visible) hidden = true;
      return !hidden;
    });
    if (hidden) continue;
    final widget = element.widget;
    texts.add(widget is MathText ? widget.latex : (widget as Text).data ?? '');
  }
  return texts;
}

final _options = find.descendant(
  of: find.byType(PredictionCard),
  matching: find.byType(OutlinedButton),
);

Finder _option(String latex) => find.ancestor(
  of: find.byWidgetPredicate((w) => w is MathText && w.latex == latex),
  matching: _options,
);

void main() {
  for (final (name, settings) in const [
    ('default settings', SettingsState()),
    ('reduced motion', SettingsState(reduceMotion: true)),
    (
      'detailed explanations',
      SettingsState(explanationLevel: ExplanationLevel.detailed),
    ),
  ]) {
    testWidgets('A prediction hides its answer until answered: $name', (
      tester,
    ) async {
      _size(tester, const Size(900, 1600));
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          StepPlayerScreen(
            solution: _elimination(),
            topicTitle: 'Gauss',
            workedExample: true,
          ),
          settings: settings,
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(find.byType(PredictionCard), findsOneWidget);
      // The entry being cancelled is a 7 too, so that one cell may show it.
      final before = _visibleTexts(tester);
      expect(before.where((t) => t.contains('7')), ['7']);
      expect(before, contains(r'R_{2} \leftarrow R_{2} - {?} R_{1}'));
      expect(find.bySemanticsLabel(RegExp(r'R₂ - \? ?R₁')), findsOneWidget);
      expect(find.byKey(const ValueKey('operation-inspector')), findsNothing);
      // The changing cells offer no formula sheet while the question is open.
      expect(
        tester
            .widget<MatrixDisplayGrid>(find.byType(MatrixDisplayGrid))
            .subCalculations,
        isEmpty,
      );

      await tester.tap(_option('7'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_visibleTexts(tester).any((t) => t.contains('- 7 R_{1}')), isTrue);
      expect(find.byKey(const ValueKey('operation-inspector')), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('L hides the factor its open question asks for', (tester) async {
    _size(tester, const Size(900, 1600));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: LUDecompositionSolver.solve(
            Matrix.fromInts([
              [1, 2],
              [7, 5],
            ]),
          ),
          topicTitle: 'LU',
          workedExample: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final player = _player(tester);
    final at = player.state.solution.steps.indexWhere(
      (s) => s.transformation is LUEliminationTransformation,
    );
    player.jumpToStep(at);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(PredictionCard), findsOneWidget);
    expect(_visibleTexts(tester).where((t) => t == '?'), hasLength(1));
    expect(_visibleTexts(tester).where((t) => t.contains('7')), ['7']);
  });

  testWidgets('An answered prediction marks the right and the chosen option', (
    tester,
  ) async {
    _size(tester, const Size(900, 1600));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: _elimination(),
          topicTitle: 'Gauss',
          workedExample: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    Finder iconIn(Finder button, IconData icon) =>
        find.descendant(of: button, matching: find.byIcon(icon));
    await tester.tap(_option('-7'));
    await tester.pump();
    expect(iconIn(_option('7'), Icons.check_circle_rounded), findsOneWidget);
    expect(iconIn(_option('-7'), Icons.cancel_rounded), findsOneWidget);
    expect(
      iconIn(_options, Icons.cancel_rounded),
      findsOneWidget,
      reason: 'the option not chosen stays unmarked',
    );

    // Left without Continue and visited again, the question starts over.
    _player(tester).nextStep();
    await tester.pump(const Duration(milliseconds: 200));
    _player(tester).prevStep();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byIcon(Icons.cancel_rounded), findsNothing);
    expect(
      _visibleTexts(tester),
      contains(r'R_{2} \leftarrow R_{2} - {?} R_{1}'),
    );
  });

  for (final mode in [SolutionMode.guided, SolutionMode.steps]) {
    testWidgets('Dragging a finished last step keeps its end: ${mode.name}', (
      tester,
    ) async {
      _size(tester, const Size(390, 844));
      await tester.pumpWidget(
        _app(
          StepPlayerScreen(
            solution: InverseSolver.solve(
              Matrix.fromInts([
                [1, 2, 3],
                [0, 1, 4],
                [5, 6, 0],
              ]),
            ),
            topicTitle: 'Inverse',
          ),
          settings: SettingsState(solutionMode: mode),
        ),
      );
      await tester.pump();
      final player = _player(tester);
      player.jumpToStep(player.state.totalSteps - 1);
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      final end = find.byKey(const ValueKey('lesson-complete'));
      expect(end, findsOneWidget);
      final matrix = find.byKey(const ValueKey('matrix-viewport'));
      await tester.drag(matrix, const Offset(120, 0));
      await tester.pump(const Duration(milliseconds: 500));
      expect(end, findsOneWidget);
      expect(player.state.hasCompletedAnimation, isTrue);
    });
  }

  testWidgets('Dragging the matrix during an operation pauses it', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: InverseSolver.solve(
            Matrix.fromInts([
              [1, 2, 3],
              [0, 1, 4],
              [5, 6, 0],
            ]),
          ),
          topicTitle: 'Inverse',
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final player = _player(tester);
    expect(player.state.isAnimating, isTrue);
    await tester.drag(
      find.byKey(const ValueKey('matrix-viewport')),
      const Offset(-120, 0),
    );
    await tester.pump();
    expect(player.state.isAnimating, isFalse);
    expect(player.state.isPlaying, isFalse);
  });

  test('Scrubbing means nothing outside guided mode', () {
    final player = PlayerCubit(_elimination(), mode: SolutionMode.steps);
    addTearDown(player.close);
    player.scrub();
    expect(player.state.hasCompletedAnimation, isTrue);
  });

  testWidgets('Space pauses after a prediction answered from the keyboard', (
    tester,
  ) async {
    _size(tester, const Size(1280, 900));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: _elimination(),
          topicTitle: 'Gauss',
          workedExample: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump(const Duration(milliseconds: 100));
    }

    bool focusIn(Finder finder) => find
        .ancestor(
          of: find.byElementPredicate(
            (e) => e == FocusManager.instance.primaryFocus?.context,
          ),
          matching: finder,
        )
        .evaluate()
        .isNotEmpty;

    for (var i = 0; i < 8 && !focusIn(_options); i++) {
      await press(LogicalKeyboardKey.tab);
    }
    expect(focusIn(_options), isTrue);
    await press(LogicalKeyboardKey.enter);
    expect(focusIn(find.widgetWithText(TextButton, 'Continue')), isTrue);
    await press(LogicalKeyboardKey.enter);
    expect(find.byType(PredictionCard), findsNothing);
    final player = _player(tester);
    expect(player.state.isAnimating, isTrue);
    await press(LogicalKeyboardKey.space);
    expect(player.state.isAnimating, isFalse);
  });

  testWidgets('A tapped prediction leaves the shortcuts working', (
    tester,
  ) async {
    _size(tester, const Size(1280, 900));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: _elimination(),
          topicTitle: 'Gauss',
          workedExample: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(_option('7'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump(const Duration(milliseconds: 100));
    expect(_player(tester).state.currentStepIndex, 1);
  });

  for (final width in [360.0, 390.0]) {
    testWidgets(
      'Sarrus and its copied columns fit a ${width.round()} px phone',
      (tester) async {
        _size(tester, Size(width, 844));
        await tester.pumpWidget(
          _app(
            StepPlayerScreen(
              solution: DeterminantSolver.solve(
                Matrix.fromInts([
                  [1, -2, 3],
                  [4, 5, -6],
                  [7, 8, 9],
                ]),
              ),
              topicTitle: 'Determinant',
            ),
          ),
        );
        final player = _player(tester);
        for (var step = 0; step < player.state.totalSteps; step++) {
          player.jumpToStep(step);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          final scroll = tester.state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const ValueKey('matrix-viewport')),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(scroll.position.maxScrollExtent, 0, reason: 'step $step');
        }
      },
    );
  }

  for (final locale in ['en', 'ru']) {
    testWidgets('Phases change without moving the drawer: $locale', (
      tester,
    ) async {
      _size(tester, const Size(390, 844));
      await tester.pumpWidget(
        _app(
          StepPlayerScreen(solution: _elimination(), topicTitle: 'Gauss'),
          locale: locale,
        ),
      );
      final drawer = find.byKey(const ValueKey('operation-inspector'));
      final sentences = <String>{};
      final positions = <double>{};
      await tester.pump();
      while (_player(tester).state.currentStepIndex == 0) {
        await tester.pump(const Duration(milliseconds: 100));
        if (_player(tester).state.currentStepIndex != 0) break;
        final explanation = tester.widget<InstructionExplanation>(
          find.byType(InstructionExplanation),
        );
        sentences.add(explanation.phase.name);
        positions.add(tester.getTopLeft(drawer).dy);
      }
      expect(sentences, {'source', 'operation', 'result'});
      expect(positions, hasLength(1));
    });
  }

  testWidgets('The step list opens at the current step', (tester) async {
    _size(tester, const Size(390, 844));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: MatrixArithmeticSolver.multiply(
            Matrix.identity(5),
            Matrix.identity(5),
          ),
          topicTitle: 'Multiply',
        ),
        settings: const SettingsState(solutionMode: SolutionMode.steps),
      ),
    );
    await tester.pump();
    for (final step in [20, 24, 0]) {
      _player(tester).jumpToStep(step);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('choose-lesson-step')));
      await tester.pumpAndSettle();
      final current = find.byWidgetPredicate(
        (w) => w is ListTile && w.selected,
      );
      expect(current.hitTestable(), findsOneWidget, reason: 'step $step');
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
    // A step is still chosen by its row.
    await tester.tap(find.byKey(const ValueKey('choose-lesson-step')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, '3'));
    await tester.pumpAndSettle();
    expect(_player(tester).state.currentStepIndex, 2);
  });

  for (final dark in [false, true]) {
    testWidgets('Selected cells stand out from the page, dark=$dark', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          StepPlayerScreen(
            solution: EigenSolver.solve(
              Matrix.fromInts([
                [4, 1],
                [2, 3],
              ]),
            ),
            topicTitle: 'Eigen',
          ),
          settings: const SettingsState(solutionMode: SolutionMode.steps),
          dark: dark,
        ),
      );
      await tester.pumpAndSettle();
      final selected = find.byWidgetPredicate(
        (w) =>
            w is MatrixCellWidget &&
            w.highlight?.type == HighlightType.selected,
      );
      expect(selected, findsWidgets);
      final box = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: selected.first,
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      final page = dark ? AppTheme.scaffoldDark : AppTheme.scaffoldLight;
      final lights = [
        border.top.color.computeLuminance() + .05,
        page.computeLuminance() + .05,
      ]..sort();
      expect(lights.last / lights.first, greaterThanOrEqualTo(3));
    });
  }

  testWidgets('The control bar keeps its layout after a prediction', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: _elimination(),
          topicTitle: 'Gauss',
          workedExample: true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final play = find.byType(FloatingActionButton);
    final before = (
      tester.getRect(find.byType(PlayerControlBar)),
      tester.getRect(play),
    );
    expect(tester.widget<FloatingActionButton>(play).onPressed, isNull);
    await tester.ensureVisible(find.text('Skip'));
    await tester.tap(find.text('Skip'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<FloatingActionButton>(play).onPressed, isNotNull);
    expect((
      tester.getRect(find.byType(PlayerControlBar)),
      tester.getRect(play),
    ), before);
  });

  testWidgets('The control bar covers the gesture area and the notch side', (
    tester,
  ) async {
    _size(tester, const Size(740, 360));
    tester.view.padding = const FakeViewPadding(
      left: 40,
      right: 40,
      bottom: 24,
    );
    tester.view.viewPadding = tester.view.padding;
    await tester.pumpWidget(
      _app(StepPlayerScreen(solution: _elimination(), topicTitle: 'Gauss')),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final bar = tester.getRect(find.byType(PlayerControlBar));
    expect((bar.left, bar.right, bar.bottom), (0, 740, 360));
    // Its buttons and the lesson stay clear of both.
    final play = tester.getRect(find.byType(FloatingActionButton));
    expect(play.bottom, lessThanOrEqualTo(336));
    expect(
      tester.getRect(find.byType(MatrixDisplayGrid)).left,
      greaterThanOrEqualTo(40),
    );
  });

  testWidgets('An eigen lesson states its status only once it is finished', (
    tester,
  ) async {
    _size(tester, const Size(390, 844));
    await tester.pumpWidget(
      _app(
        StepPlayerScreen(
          solution: EigenSolver.solve(
            Matrix.fromInts([
              [4, 1],
              [2, 3],
            ]),
          ),
          topicTitle: 'Eigen',
        ),
        settings: const SettingsState(solutionMode: SolutionMode.steps),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SolutionStatus), findsNothing);
    _player(tester).jumpToStep(99);
    await tester.pumpAndSettle();
    expect(find.byType(SolutionStatus), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('Menus use the app surface, dark=$dark', (tester) async {
      await tester.pumpWidget(
        _app(
          StepPlayerScreen(solution: _elimination(), topicTitle: 'Gauss'),
          dark: dark,
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      _player(tester).pause();
      await tester.tap(find.byKey(const ValueKey('player-menu')));
      await tester.pumpAndSettle();
      final menu = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Decimals'),
              matching: find.byWidgetPredicate(
                (w) => w is Material && w.type == MaterialType.card,
              ),
            )
            .first,
      );
      final surface = dark ? AppTheme.surfaceDark : AppTheme.surfaceLight;
      expect(menu.color, surface);
      // The tones other Material components take their surface from.
      final scheme = AppTheme.studio(dark).colorScheme;
      final palette = dark
          ? {
              AppTheme.surfaceDark,
              AppTheme.surfaceVariantDark,
              AppTheme.scaffoldDark,
            }
          : {
              AppTheme.surfaceLight,
              AppTheme.surfaceVariantLight,
              AppTheme.scaffoldLight,
            };
      for (final tone in [
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
        scheme.surfaceBright,
        scheme.surfaceDim,
      ]) {
        expect(palette, contains(tone));
      }
    });
  }

  testWidgets('Result checks are computed and laid out once per language', (
    tester,
  ) async {
    _size(tester, const Size(900, 1600));
    final solution = InverseSolver.solve(
      Matrix.fromInts([
        [2, 1],
        [5, 3],
      ]),
    );
    final l = lookupAppLocalizations(const Locale('en'));
    expect(resultChecks(solution, l), same(resultChecks(solution, l)));
    final turkish = resultChecks(
      solution,
      lookupAppLocalizations(const Locale('tr')),
    );
    expect(
      turkish.first.description,
      isNot(resultChecks(solution, l).first.description),
    );

    await tester.pumpWidget(
      _app(
        StepPlayerScreen(solution: solution, topicTitle: 'Inverse'),
        settings: const SettingsState(solutionMode: SolutionMode.steps),
      ),
    );
    await tester.pumpAndSettle();
    final player = _player(tester)..jumpToStep(99);
    await tester.pumpAndSettle();
    Widget card() => tester.widget(find.byKey(const ValueKey('result-checks')));
    final first = card();
    player.setPlaybackSpeed(2);
    await tester.pump();
    expect(card(), same(first));
  });

  testWidgets('The first frame of a step never shows its result', (
    tester,
  ) async {
    _size(tester, const Size(1200, 900));
    final solution = _elimination();
    Widget grid(int index) {
      final step = solution.steps[index];
      return _app(
        Scaffold(
          body: SingleChildScrollView(
            child: MatrixDisplayGrid(
              snapshot: step.matrixAfter,
              snapshotBefore: step.matrixBefore,
              transformation: step.transformation,
              highlights: step.highlights,
              stepIndex: index,
              animationRevision: index,
            ),
          ),
        ),
      );
    }

    final changes = [
      for (final (i, step) in solution.steps.indexed)
        if (step.transformation is RowEliminationTransformation) i,
    ];
    await tester.pumpWidget(grid(changes[0]));
    await tester.pump();
    await tester.pump(const Duration(seconds: 60));
    await tester.pumpWidget(grid(changes[1]));
    final step = solution.steps[changes[1]];
    expect([
      for (final cell in tester.widgetList<MatrixCellWidget>(
        find.byType(MatrixCellWidget),
      ))
        cell.value,
    ], step.matrixBefore.values.expand((row) => row).toList());
    await tester.pumpWidget(const SizedBox());
  });

  test('Dragging the slider changes the player once', () async {
    final cubit = PlayerCubit(_elimination());
    addTearDown(cubit.close);
    final states = <Object>[];
    final subscription = cubit.stream.listen(states.add);
    for (var i = 0; i < 20; i++) {
      cubit.scrub();
    }
    cubit.pause();
    await pumpEventQueue();
    expect(states, hasLength(1));
    await subscription.cancel();
  });
}

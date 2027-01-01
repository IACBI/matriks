import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matriks/app.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/widgets/studio_shell.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';
import 'package:matriks/features/settings/views/settings_screen.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/step_player/widgets/step_card.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';
import 'package:matrix_engine/matrix_engine.dart';

import 'studio_preferences_test.dart' show MemoryPreferences;

Widget _host(Widget home) => BlocProvider(
  create: (_) => SettingsCubit(),
  child: MaterialApp(
    theme: AppTheme.lightTheme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('en'),
    home: home,
  ),
);

/// Android and iOS read the heading level, Windows and Linux the header flag.
void _expectHeading(WidgetTester tester, Finder finder) {
  final data = tester.getSemantics(finder).getSemanticsData();
  expect(data.headingLevel, 2);
  expect(data.flagsCollection.isHeader, isTrue);
}

void main() {
  final l = lookupAppLocalizations(const Locale('en'));

  testWidgets('A tooltip leaves with the tab it belongs to', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const StudioShell()));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(
      tester.getCenter(find.byIcon(Icons.language_rounded).first),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(l.changeLanguage), findsOneWidget);

    // The tab changes before the tooltip has had time to fade out.
    final next = tester.getCenter(find.text(l.transformNav));
    await mouse.moveTo(next);
    await mouse.down(next);
    await mouse.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    // Painted in the overlay, a stuck tooltip is visible although the finder
    // counts it as part of the hidden tab.
    expect(find.text(l.changeLanguage, skipOffstage: false), findsNothing);

    // Back on the first tab the button still has its tooltip.
    await tester.tap(find.text(l.topics));
    await tester.pumpAndSettle();
    expect(find.byTooltip(l.changeLanguage), findsOneWidget);
  });

  testWidgets('The catalog and quiz titles are headings on every platform', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(const StudioShell()));
    await tester.pumpAndSettle();
    _expectHeading(tester, find.text(l.selectTopic));

    await tester.tap(find.text(l.practiceNav));
    await tester.pumpAndSettle();
    _expectHeading(
      tester,
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.header == true && w.child is Text,
      ),
    );
    handle.dispose();
  });

  testWidgets('The player titles are headings on every platform', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final solution = DeterminantSolver.solve(Matrix.identity(3));
    await tester.pumpWidget(
      _host(StepPlayerScreen(solution: solution, topicTitle: 'det')),
    );
    await tester.pump(const Duration(milliseconds: 600));
    _expectHeading(
      tester,
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.header == true &&
            w.properties.liveRegion == true,
      ),
    );

    await tester.pumpWidget(
      _host(
        Scaffold(
          body: StepCard(
            step: solution.steps.first,
            localizedTitle: 'Step title',
            localizedDescription: 'Step description',
          ),
        ),
      ),
    );
    await tester.pump();
    _expectHeading(tester, find.text('Step title'));
    handle.dispose();
  });

  testWidgets('Settings sections are headings and shortcuts say what they do', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(const SettingsScreen()));
    await tester.pumpAndSettle();
    for (final title in [l.appearance, l.learning, l.shortcutsLabel]) {
      _expectHeading(tester, find.text(title));
    }
    expect(find.semantics.byLabel('${l.replayAnimation}: R'), findsOne);
    handle.dispose();
  });

  testWidgets('The shortcut dialog can be left with Tab and Enter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const SettingsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'R'));
    await tester.pumpAndSettle();
    // S already shows the result: the clash is announced in the error colour.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    final conflict = tester.widget<Text>(find.text(l.shortcutConflict));
    expect(conflict.style!.color, AppTheme.lightTheme.colorScheme.error);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text(l.pressKey), findsNothing);
  });

  testWidgets('The theme chips offer and apply the chalkboard', (tester) async {
    await tester.pumpWidget(const MatrixEducatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.chalkboardTheme));
    await tester.pumpAndSettle();
    final theme = Theme.of(tester.element(find.byType(SettingsScreen)));
    expect(
      theme.colorScheme.primary,
      AppTheme.studio(true, chalkboard: true).colorScheme.primary,
    );
    await tester.tap(find.text(l.darkTheme));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.primary,
      AppTheme.darkTheme.colorScheme.primary,
    );
  });

  testWidgets('The light/dark button returns to the board left for Light', (
    tester,
  ) async {
    await tester.pumpWidget(const MatrixEducatorApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.chalkboardTheme));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.lightTheme));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(SettingsScreen));
    expect(Theme.of(context).brightness, Brightness.light);
    context.read<SettingsCubit>().toggleTheme(
      currentBrightness: Brightness.light,
    );
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).colorScheme.primary,
      AppTheme.studio(true, chalkboard: true).colorScheme.primary,
    );
  });

  testWidgets('Tapping the chosen option again brings in no other tab', (
    tester,
  ) async {
    final store = MemoryPreferences();
    await tester.pumpWidget(MatrixEducatorApp(preferences: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.darkTheme));
    await tester.pumpAndSettle();
    expect(store.saved!.themeMode, ThemeMode.dark);
    store.saved = store.saved!.copyWith(themeMode: ThemeMode.light);
    await tester.tap(find.text(l.darkTheme));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(SettingsScreen))).brightness,
      Brightness.dark,
    );
  });

  testWidgets('Tapping the open tab again is not opening its topic', (
    tester,
  ) async {
    final store = MemoryPreferences();
    await tester.pumpWidget(MatrixEducatorApp(preferences: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.school_outlined).first);
    await tester.pumpAndSettle();
    expect(store.saved!.lastTopic, 'practice');
    store.saved = store.saved!.copyWith(lastTopic: () => 'gauss');
    await tester.tap(find.text('Practice').last);
    await tester.pumpAndSettle();
    expect(store.saved!.lastTopic, 'gauss');
  });

  testWidgets('The default speed slider has a name and saves key presses', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final store = MemoryPreferences();
    await tester.pumpWidget(
      MatrixEducatorApp(
        preferences: store,
        initialSettings: const SettingsState(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune_rounded).first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(l.moreOptions));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l.moreOptions));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(Slider));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.byType(Slider)).getSemanticsData().label,
      startsWith(l.playbackSpeedLabel),
    );
    Focus.of(
      tester.element(
        find
            .descendant(
              of: find.byType(Slider),
              matching: find.byType(CompositedTransformTarget),
            )
            .first,
      ),
    ).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(store.saved?.defaultPlaybackSpeed, 1.25);
    handle.dispose();
  });

  testWidgets('A lesson of one static step offers no replay', (tester) async {
    for (final (size, offered) in [(1, false), (3, true)]) {
      final cubit = SettingsCubit(
        initial: const SettingsState(solutionMode: SolutionMode.steps),
      );
      addTearDown(cubit.close);
      await tester.pumpWidget(
        BlocProvider.value(
          value: cubit,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: StepPlayerScreen(
              key: ValueKey(size),
              solution: DeterminantSolver.solve(Matrix.identity(size)),
              topicTitle: 'Determinant',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      while (true) {
        final next = find.widgetWithIcon(IconButton, Icons.skip_next_rounded);
        if (next.evaluate().isEmpty ||
            tester.widget<IconButton>(next).onPressed == null) {
          break;
        }
        await tester.tap(next);
        await tester.pumpAndSettle();
      }
      expect(find.text(l.showResult), findsOneWidget);
      expect(
        find.text(l.replayLesson),
        offered ? findsOneWidget : findsNothing,
      );
    }
  });
}

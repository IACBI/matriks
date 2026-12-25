import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matriks/core/theme/app_theme.dart';
import 'package:matriks/core/widgets/studio_shell.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/step_player/widgets/step_card.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';
import 'package:matrix_engine/matrix_engine.dart';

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
}

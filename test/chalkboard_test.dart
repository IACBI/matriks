import 'dart:ui' as ui;

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matriks/app.dart';
import 'package:matriks/core/theme/chalk.dart';
import 'package:matriks/features/settings/cubit/settings_cubit.dart';
import 'package:matriks/features/settings/cubit/settings_state.dart';

Future<List<int>> _pixels(void Function(Canvas canvas) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(40, 200);
  final data = await image.toByteData();
  image.dispose();
  return data!.buffer.asUint8List();
}

void main() {
  for (final reduceMotion in [false, true]) {
    testWidgets(
      'Every page brings its own board, reduced motion: $reduceMotion',
      (tester) async {
        await tester.pumpWidget(
          MatrixEducatorApp(
            initialSettings: SettingsState(
              themeMode: ThemeMode.dark,
              chalkboard: true,
              reduceMotion: reduceMotion,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Chalkboard), findsOneWidget);

        Navigator.of(tester.element(find.byType(Scaffold).first)).push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold(body: Text('next'))),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        // The pages are see-through; without a board of its own the new one
        // would show the old one beneath.
        expect(
          find.ancestor(
            of: find.text('next'),
            matching: find.byType(Chalkboard),
          ),
          findsOneWidget,
        );
        await tester.pumpAndSettle();
      },
    );
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('The ${mode.name} theme has no board and opaque pages', (
      tester,
    ) async {
      await tester.pumpWidget(
        MatrixEducatorApp(initialSettings: SettingsState(themeMode: mode)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Chalkboard), findsNothing);
      final theme = Theme.of(tester.element(find.byType(Scaffold).first));
      expect(theme.scaffoldBackgroundColor.a, 1);
    });
  }

  testWidgets('Choosing the board keeps what is open', (tester) async {
    await tester.pumpWidget(
      const MatrixEducatorApp(
        initialSettings: SettingsState(themeMode: ThemeMode.dark),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byType(EditableText).first;
    await tester.enterText(search, 'gauss');
    await tester.pumpAndSettle();
    final before = tester.state(search);
    tester
        .element(search)
        .read<SettingsCubit>()
        .setThemeMode(ThemeMode.dark, chalkboard: true);
    await tester.pumpAndSettle();
    expect(find.byType(Chalkboard), findsOneWidget);
    expect(tester.state(search), same(before));
  });

  testWidgets('The grain of a line stays the same when it repaints', (
    tester,
  ) async {
    void line(Canvas canvas, BoardStyle style) => style.stroke(
      canvas,
      Path()
        ..moveTo(20, 10)
        ..lineTo(20, 190),
      color: const Color(0xFFFFFFFF),
      width: 4,
      seed: 1,
    );
    await tester.runAsync(() async {
      const chalk = BoardStyle(chalk: true);
      final first = await _pixels((canvas) => line(canvas, chalk));
      final again = await _pixels((canvas) => line(canvas, chalk));
      final plain = await _pixels((canvas) => line(canvas, BoardStyle.plain));
      expect(again, first);
      expect(plain, isNot(first));
    });
  });
}

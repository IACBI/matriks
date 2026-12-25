import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/core/widgets/custom_numpad.dart';
import 'package:matriks/features/matrix_input/matrix_input_cubit.dart';
import 'package:matriks/features/matrix_input/views/matrix_input_screen.dart';
import 'package:matriks/features/topics/models/topic_item.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';

import 'all_shapes_ui_test.dart' show editorTopics;
import 'product_accessibility_test.dart' show host;

Finder cell(int row, int col) =>
    find.bySemanticsLabel('Matrix A, row $row, column $col');

void main() {
  Future<MatrixInputCubit> open(
    WidgetTester tester,
    Size size, {
    double scale = 1,
    int dimension = 3,
    EdgeInsets insets = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(
      top: insets.top,
      bottom: insets.bottom,
    );
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        MatrixInputScreen(topic: TopicItem.of(TopicType.rref)),
        scale: scale,
      ),
    );
    await tester.pumpAndSettle();
    final cubit = tester.element(cell(1, 1)).read<MatrixInputCubit>()
      ..setDimensionsA(dimension, dimension)
      ..presetClear()
      ..setFocus(0, 0);
    await tester.pumpAndSettle();
    return cubit;
  }

  void expectWholeCell(WidgetTester tester, Finder finder, Size size) {
    expect(finder.hitTestable(), findsOneWidget);
    final rect = tester.getRect(finder);
    expect(
      (Offset.zero & size).intersect(rect),
      rect,
      reason: '$rect is not inside $size',
    );
  }

  Text drawn(WidgetTester tester, Finder cell) => tester.widget<Text>(
    find.descendant(of: cell, matching: find.byType(Text)),
  );

  for (final scale in [1.0, 1.3]) {
    testWidgets('A long entry shows its end and is written out in full, '
        '${scale}x text', (tester) async {
      final cubit = await open(tester, const Size(390, 844), scale: scale);
      const value = '-1234567890123456789012345/987654';
      expect(value.length, 33);
      for (final key in value.split('')) {
        cubit.onKeyPressed(key);
      }
      await tester.pumpAndSettle();
      final entry = cubit.state.dataA[0][0];
      expect(entry, value.substring(0, 32));

      expect(drawn(tester, cell(1, 1)).data, startsWith('…'));
      expect(drawn(tester, cell(1, 1)).data, endsWith(entry[31]));
      expect(find.text('Matrix A, row 1, column 1: $entry'), findsOneWidget);
      // Not selected any more, it starts at the start and is marked as cut.
      cubit.setFocus(1, 1);
      await tester.pumpAndSettle();
      expect(drawn(tester, cell(1, 1)).data, startsWith('-'));
      expect(drawn(tester, cell(1, 1)).data, endsWith('…'));
      expect(find.textContaining(entry), findsNothing);
    });
  }

  testWidgets('An entry too long at 200% text is never shown as a number', (
    tester,
  ) async {
    final cubit = await open(tester, const Size(390, 844), scale: 2);
    for (final key in '-2147483648'.split('')) {
      cubit.onKeyPressed(key);
    }
    await tester.pumpAndSettle();
    expect(drawn(tester, cell(1, 1)).data, contains('…'));
    expect(find.text('Matrix A, row 1, column 1: -2147483648'), findsOneWidget);
    cubit.setFocus(1, 1);
    await tester.pumpAndSettle();
    expect(drawn(tester, cell(1, 1)).data, contains('…'));
  });

  testWidgets('A full entry line does not announce every digit', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cubit = await open(tester, const Size(390, 844));
    for (final key in '1234567890123'.split('')) {
      cubit.onKeyPressed(key);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('column 1: 1234567890123'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('column 1: 1234567890123')),
      findsNothing,
    );
    expect(tester.getSemantics(cell(1, 1)).value, '1234567890123');
    handle.dispose();
  });

  for (final (size, scale) in const [
    (Size(320, 640), 1.0),
    (Size(740, 360), 1.0),
    (Size(360, 640), 2.0),
  ]) {
    testWidgets('Arrow keys bring the selected cell into view on '
        '${size.width.toInt()}x${size.height.toInt()}, ${scale}x text', (
      tester,
    ) async {
      final cubit = await open(tester, size, scale: scale, dimension: 5);
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      }
      await tester.pumpAndSettle();
      expect((cubit.state.focusedRow, cubit.state.focusedCol), (4, 4));
      expectWholeCell(tester, cell(5, 5), size);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect((cubit.state.focusedRow, cubit.state.focusedCol), (1, 0));
      expectWholeCell(tester, cell(2, 1), size);
    });
  }

  testWidgets('A tap on the keypad does not move the keypad', (tester) async {
    // The whole page scrolls at this text size, keypad included.
    await open(tester, const Size(360, 640), scale: 2, dimension: 5);
    final next = find.descendant(
      of: find.byType(CustomNumpad),
      matching: find.byIcon(Icons.keyboard_tab_rounded),
    );
    await tester.scrollUntilVisible(
      next,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final before = tester.getRect(next);
    for (var i = 0; i < 6; i++) {
      await tester.tap(next);
      await tester.pumpAndSettle();
      expect(tester.getRect(next), before);
    }
  });

  testWidgets('The keypad stays put whatever the size of the matrix', (
    tester,
  ) async {
    const size = Size(390, 844);
    final keypads = <Rect>[];
    for (final dimension in [1, 5]) {
      await open(tester, size, dimension: dimension);
      keypads.add(tester.getRect(find.byType(CustomNumpad)));
    }
    expect(keypads.first, keypads.last);
    expect(keypads.first.bottom, size.height);
  });

  testWidgets('A 360x640 phone shows Solve and the whole keypad', (
    tester,
  ) async {
    const size = Size(360, 640);
    const insets = EdgeInsets.only(top: 24, bottom: 24);
    await open(tester, size, insets: insets);
    final keypad = tester.getRect(find.byType(CustomNumpad));
    // The surface runs to the edge of the screen, its keys stop above the
    // gesture bar.
    expect(keypad.bottom, size.height);
    final zero = find.descendant(
      of: find.byType(CustomNumpad),
      matching: find.bySemanticsLabel('0'),
    );
    expect(tester.getRect(zero).bottom, lessThanOrEqualTo(640 - 24));
    expect(find.text('Solve').hitTestable(), findsOneWidget);
    expect(cell(1, 1).hitTestable(), findsOneWidget);
  });

  testWidgets('Topic titles are shown whole in every language', (tester) async {
    // The test font is about twice as wide as Roboto, so 600 px stands for
    // the room a title gets on a 390 px phone.
    tester.view.physicalSize = const Size(600, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final locale in AppLocalizations.supportedLocales) {
      for (final topic in editorTopics) {
        await tester.pumpWidget(
          host(
            MatrixInputScreen(
              key: ValueKey((locale, topic)),
              topic: TopicItem.of(topic),
            ),
            language: locale.languageCode,
          ),
        );
        await tester.pumpAndSettle();
        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(RichText),
        );
        final paragraph = tester
            .renderObjectList<RenderParagraph>(title)
            .firstWhere(
              (p) =>
                  p.text.toPlainText().length > 1 &&
                  p.text.style?.fontFamily != 'MaterialIcons',
            );
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: '$locale: ${paragraph.text.toPlainText()}',
        );
        expect(
          paragraph.getMaxIntrinsicHeight(paragraph.size.width),
          lessThanOrEqualTo(56),
        );
      }
    }
  });
}

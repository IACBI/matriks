import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/core/widgets/custom_numpad.dart';
import 'package:matriks/core/widgets/focus_ring.dart';
import 'package:matriks/features/matrix_input/matrix_input_cubit.dart';
import 'package:matriks/features/matrix_input/views/matrix_input_screen.dart';
import 'package:matriks/features/topics/models/topic_item.dart';

import 'product_accessibility_test.dart' show host;

Finder cell(int row, int col) =>
    find.bySemanticsLabel('Matrix A, row $row, column $col');

void main() {
  Future<MatrixInputCubit> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        FocusRing(
          child: MatrixInputScreen(topic: TopicItem.of(TopicType.rref)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final cubit = tester.element(cell(1, 1)).read<MatrixInputCubit>();
    cubit.presetClear();
    await tester.pumpAndSettle();
    return cubit;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  /// Where the focus ring is drawn.
  Rect focused() => FocusManager.instance.primaryFocus!.rect;

  Future<void> tabTo(WidgetTester tester, bool Function() there) async {
    for (var i = 0; i < 30 && !there(); i++) {
      await press(tester, LogicalKeyboardKey.tab);
    }
    expect(there(), isTrue);
  }

  bool onButton(String tooltip) =>
      FocusManager.instance.primaryFocus?.context
          ?.findAncestorWidgetOfExactType<IconButton>()
          ?.tooltip ==
      tooltip;

  testWidgets('Arrow keys move the focus with the selected cell', (
    tester,
  ) async {
    final cubit = await open(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused(), tester.getRect(cell(2, 2)));
    await press(tester, LogicalKeyboardKey.digit9);
    expect(cubit.state.dataA[1][1], '9');
    expect(focused(), tester.getRect(cell(2, 2)));
  });

  testWidgets('The matrix is one Tab stop, on the selected cell', (
    tester,
  ) async {
    final cubit = await open(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    final stops = <Rect>[];
    do {
      await press(tester, LogicalKeyboardKey.tab);
      stops.add(focused());
    } while (stops.last != tester.getRect(cell(1, 2)) && stops.length < 60);
    final cells = [
      for (var r = 1; r <= 3; r++)
        for (var c = 1; c <= 3; c++) tester.getRect(cell(r, c)),
    ];
    expect(stops.where(cells.contains), [tester.getRect(cell(1, 2))]);
    await press(tester, LogicalKeyboardKey.digit9);
    expect(cubit.state.dataA[0], ['0', '9', '0']);
  });

  testWidgets('Selecting a cell takes the keyboard from a toolbar button', (
    tester,
  ) async {
    final cubit = await open(tester);
    await tabTo(tester, () => onButton('Random'));
    await press(tester, LogicalKeyboardKey.enter);
    expect(cubit.state.dataA.expand((row) => row).toSet(), isNot({'0'}));
    expect(onButton('Random'), isTrue);

    await tester.tap(cell(2, 1));
    await tester.pumpAndSettle();
    expect(focused(), tester.getRect(cell(2, 1)));
  });

  testWidgets('Typing takes the keyboard from a toolbar button', (
    tester,
  ) async {
    final cubit = await open(tester);
    await tabTo(tester, () => onButton('Clear'));
    await press(tester, LogicalKeyboardKey.digit7);
    expect(cubit.state.dataA[0][0], '7');
    expect(focused(), tester.getRect(cell(1, 1)));
    expect(onButton('Clear'), isFalse);
  });

  testWidgets('The keypad takes the keyboard only when tapped', (tester) async {
    final cubit = await open(tester);
    final five = find.descendant(
      of: find.byType(CustomNumpad),
      matching: find.text('5'),
    );
    await tabTo(tester, () => onButton('Random'));
    await tester.tap(five);
    await tester.pumpAndSettle();
    expect(focused(), tester.getRect(cell(1, 1)));

    bool onFive() =>
        focused().contains(tester.getCenter(five)) &&
        focused().width < tester.getSize(find.byType(CustomNumpad)).width;
    await tabTo(tester, onFive);
    await press(tester, LogicalKeyboardKey.enter);
    expect(cubit.state.dataA[0][0], '55');
    expect(onFive(), isTrue);
  });

  testWidgets('Held Backspace and arrows repeat, held Enter does not', (
    tester,
  ) async {
    final cubit = await open(tester);
    for (final key in '12345'.split('')) {
      cubit.onKeyPressed(key);
    }
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.backspace);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.backspace);
    expect(cubit.state.dataA[0][0], '12');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(cubit.state.focusedCol, 2);
    expect(focused(), tester.getRect(cell(1, 3)));

    // Enter stops at an incomplete entry; still held when the entry becomes
    // valid, it must not start the solve.
    cubit.onKeyPressed('-');
    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter a complete number'), findsOneWidget);
    cubit.onClear();
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
  });

  testWidgets('Screen readers reach, select and hear focus on every cell', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cubit = await open(tester);
    for (var r = 1; r <= 3; r++) {
      for (var c = 1; c <= 3; c++) {
        final node = tester.getSemantics(cell(r, c));
        node.owner!.performAction(node.id, SemanticsAction.tap);
        await tester.pumpAndSettle();
        expect(
          (cubit.state.focusedRow, cubit.state.focusedCol),
          (r - 1, c - 1),
        );
        expect(
          tester.getSemantics(cell(r, c)),
          isSemantics(
            isButton: true,
            isSelected: true,
            isFocusable: true,
            isFocused: true,
            hasTapAction: true,
          ),
        );
      }
    }
    // Moving assistive focus alone also selects, so typing follows it.
    final node = tester.getSemantics(cell(1, 2));
    node.owner!.performAction(node.id, SemanticsAction.focus);
    await tester.pumpAndSettle();
    expect((cubit.state.focusedRow, cubit.state.focusedCol), (0, 1));
    handle.dispose();
  });

  testWidgets('A decimal comma types a decimal point', (tester) async {
    final cubit = await open(tester);
    await press(tester, LogicalKeyboardKey.digit2);
    await press(tester, LogicalKeyboardKey.comma);
    await press(tester, LogicalKeyboardKey.digit5);
    expect(cubit.state.dataA[0][0], '2.5');
  });

  testWidgets('Alt with an arrow is left to the browser', (tester) async {
    final cubit = await open(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pumpAndSettle();
    expect(cubit.state.focusedCol, 1);
  });
}

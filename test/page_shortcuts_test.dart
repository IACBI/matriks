import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/app.dart';
import 'package:matriks/features/practice/views/practice_screen.dart';

void main() {
  Future<void> openApp(WidgetTester tester, {Size? size}) async {
    tester.view.physicalSize = size ?? const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MatrixEducatorApp());
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  Finder option(String letter) => find.byKey(ValueKey('quiz-option-$letter'));
  final answered = find.byIcon(Icons.check_circle_rounded);

  Future<void> tabInto(WidgetTester tester, Finder target) async {
    bool inside() {
      final focused = FocusManager.instance.primaryFocus?.context;
      final wanted = target.evaluate().single;
      var found = false;
      focused?.visitAncestorElements((e) => !(found = e == wanted));
      return found;
    }

    for (var i = 0; i < 40 && !inside(); i++) {
      await press(tester, LogicalKeyboardKey.tab);
    }
    expect(inside(), isTrue);
  }

  testWidgets(
    'A quiz can be answered from the keyboard, question by question',
    (tester) async {
      await openApp(tester);
      await tester.tap(find.text('Practice'));
      await tester.pumpAndSettle();
      expect(find.byType(PracticeScreen), findsOneWidget);

      await tabInto(tester, option('B'));
      await press(tester, LogicalKeyboardKey.enter);
      expect(answered, findsWidgets);
      // The answered option no longer takes focus; Enter goes on.
      await press(tester, LogicalKeyboardKey.enter);
      expect(answered, findsNothing);
      expect(find.text('Question 2 / 5'), findsOneWidget);

      await press(tester, LogicalKeyboardKey.keyA);
      expect(answered, findsWidgets);
      await tabInto(tester, find.widgetWithText(FilledButton, 'Next Question'));
      await press(tester, LogicalKeyboardKey.enter);
      await press(tester, LogicalKeyboardKey.keyC);
      expect(answered, findsWidgets);
    },
  );

  testWidgets('A new round after the results takes the keyboard', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      await press(tester, LogicalKeyboardKey.keyA);
      await press(tester, LogicalKeyboardKey.enter);
    }
    await tester.tap(find.byKey(const ValueKey('quiz-new-round')));
    await tester.pumpAndSettle();
    expect(answered, findsNothing);
    await press(tester, LogicalKeyboardKey.keyA);
    expect(answered, findsWidgets);
  });

  testWidgets('Shortcuts work again after returning to a tab', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Transformations'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Topics').first);
    await tester.pumpAndSettle();
    // The search field keeps the keyboard until the page changes.
    await tester.tap(find.byType(TextField).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyA);
    expect(answered, findsWidgets);

    await tester.tap(find.text('Transformations'));
    await tester.pumpAndSettle();
    ChoiceChip chip(String label) =>
        tester.widget(find.widgetWithText(ChoiceChip, label));
    expect(chip('Projection (det=0)').selected, isFalse);
    await press(tester, LogicalKeyboardKey.keyP);
    expect(chip('Projection (det=0)').selected, isTrue);
  });

  testWidgets('Browser shortcuts are not answers', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await press(tester, LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(answered, findsNothing);
  });

  testWidgets('The bottom bar covers the gesture inset', (tester) async {
    tester.view.padding = const FakeViewPadding(bottom: 24);
    await openApp(tester, size: const Size(390, 844));
    final bar = find
        .ancestor(of: find.text('Practice'), matching: find.byType(Material))
        .first;
    expect(tester.getRect(bar).bottom, 844);
    expect(
      tester.getRect(find.text('Practice')).bottom,
      lessThanOrEqualTo(844 - 24),
    );
  });

  testWidgets('Two quick presses on Next move one question', (tester) async {
    await openApp(tester);
    await tester.tap(find.text('Practice'));
    await tester.pumpAndSettle();
    await press(tester, LogicalKeyboardKey.keyA);
    final next = find.text('Next Question');
    await tester.tap(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('Question 2 / 5'), findsOneWidget);
  });
}

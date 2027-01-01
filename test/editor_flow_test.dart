import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:matriks/app.dart';
import 'package:matriks/core/widgets/custom_numpad.dart';
import 'package:matriks/features/matrix_input/matrix_input_cubit.dart';
import 'package:matriks/features/matrix_input/views/matrix_input_screen.dart';
import 'package:matriks/features/step_player/views/step_player_screen.dart';
import 'package:matriks/features/topics/models/topic_item.dart';
import 'package:matriks/features/topics/views/topics_screen.dart';

Future<void> openEditor(WidgetTester tester) async {
  await tester.pumpWidget(const MatrixEducatorApp());
  await tester.pumpAndSettle();
  unawaited(
    Navigator.of(tester.element(find.byType(TopicsScreen))).push(
      MaterialPageRoute<void>(
        builder: (_) => MatrixInputScreen(topic: TopicItem.of(TopicType.rref)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('The undo notice of a preset goes away with the editor', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(MatrixInputScreen), findsNothing);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('The undo notice of a preset expires', (tester) async {
    await openEditor(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('Leaving the editor during a solve opens no lesson', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      // The solve finishes during the exit transition, while the editor is
      // still mounted.
      await tester.pageBack();
      await tester.pump(const Duration(milliseconds: 16));
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (find.byType(CircularProgressIndicator).evaluate().isNotEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
    await tester.pumpAndSettle();
    expect(find.byType(StepPlayerScreen), findsNothing);
    expect(find.byType(TopicsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nothing can change the matrix while it is being solved', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Undo'), findsNothing);

      // A keypad key that holds the focus.
      final cubit = tester
          .element(find.byType(CustomNumpad))
          .read<MatrixInputCubit>();
      final before = cubit.state.dataA;
      Focus.of(tester.element(find.text('7'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(cubit.state.dataA, before);

      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (find.byType(StepPlayerScreen).evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(find.byType(StepPlayerScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A second undo notice does not wait behind the first', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.tap(find.byTooltip('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Identity'));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Undo'), findsNothing);
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (find.byType(StepPlayerScreen).evaluate().isEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back answers the keyboard during a solve', (tester) async {
    await openEditor(tester);
    await tester.runAsync(() async {
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      Focus.of(tester.element(find.byIcon(Icons.arrow_back))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final route = ModalRoute.of(
        tester.element(find.byType(MatrixInputScreen)),
      )!;
      expect(route.isCurrent, isFalse);
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (find.byType(CircularProgressIndicator).evaluate().isNotEmpty &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(find.byType(MatrixInputScreen), findsNothing);
    expect(find.byType(StepPlayerScreen), findsNothing);
  });
}

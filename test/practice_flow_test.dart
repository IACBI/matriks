import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matriks/app.dart';
import 'package:matriks/features/practice/models/quiz_question.dart';
import 'package:matriks/features/practice/views/practice_screen.dart';
import 'package:matriks/l10n/generated/app_localizations.dart';

import 'product_accessibility_test.dart' show host;

void main() {
  testWidgets(
    'Practice flow: launch quiz, answer correctly, verify score and navigation',
    (WidgetTester tester) async {
      await tester.pumpWidget(const MatrixEducatorApp());
      await tester.pumpAndSettle();

      // 1. Scroll down and find the Practice Topic
      final practiceTopicFinder = find.text('Self-Test & Practice Quiz');
      await tester.scrollUntilVisible(
        practiceTopicFinder,
        300.0,
        scrollable: find.byType(Scrollable).first,
      );
      // The last scroll is laid out only on the next frame; tapping before it
      // lands on the bottom bar's Practice tab instead of this topic.
      await tester.pumpAndSettle();
      expect(practiceTopicFinder.hitTestable(), findsOneWidget);

      // 2. Tap to open PracticeScreen
      await tester.tap(practiceTopicFinder);
      await tester.pumpAndSettle();

      // 3. Verify Practice Screen elements
      expect(find.text('Self-Test (Practice Mode)'), findsOneWidget);
      expect(find.text('0 Points'), findsOneWidget);
      expect(find.text('Question 1 / 5'), findsOneWidget);
      expect(
        find.text('Gaussian Elimination: Pivot & Elimination'),
        findsOneWidget,
      );

      // 4. Tap the first option (Option A - correct answer)
      final optionAFinder = find.text('A');
      expect(optionAFinder, findsOneWidget);
      await tester.tap(optionAFinder);
      await tester.pumpAndSettle();

      // 5. Verify feedback and score update
      expect(find.text('Congratulations, Correct Answer!'), findsOneWidget);
      expect(find.text('10 Points'), findsOneWidget);

      // 6. Tap Next Question
      final nextBtn = find.text('Next Question');
      expect(nextBtn, findsOneWidget);
      await tester.ensureVisible(nextBtn);
      await tester.pumpAndSettle();
      await tester.tap(nextBtn);
      await tester.pumpAndSettle();

      // 7. Verify Question 2 is loaded
      expect(find.text('Question 2 / 5'), findsOneWidget);
      expect(find.text('Row Swap (Permutation) Requirement'), findsOneWidget);
    },
  );

  for (final language in ['en', 'tr', 'zh', 'es', 'ru']) {
    for (final correct in [false, true]) {
      testWidgets('The result says the same neutral sentence at '
          '${correct ? 'full' : 'zero'} score ($language)', (tester) async {
        await tester.pumpWidget(
          host(const PracticeScreen(), language: language),
        );
        await tester.pumpAndSettle();

        const keys = [
          LogicalKeyboardKey.keyA,
          LogicalKeyboardKey.keyB,
          LogicalKeyboardKey.keyC,
          LogicalKeyboardKey.keyD,
        ];
        final questions = QuizBank.getQuestions(language: language);
        for (final question in questions) {
          final answer = correct
              ? question.correctIndex
              : (question.correctIndex + 1) % question.optionsLatex.length;
          await tester.sendKeyEvent(keys[answer]);
          await tester.pumpAndSettle();
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
        }

        final l10n = lookupAppLocalizations(Locale(language));
        final total = questions.length * 10;
        // Every text in the dialog, so added praise would fail here too.
        expect(
          tester
              .widgetList<Text>(
                find.descendant(
                  of: find.byType(AlertDialog),
                  matching: find.byType(Text),
                ),
              )
              .map((text) => text.data),
          [
            l10n.practiceCompleted,
            l10n.practiceTotalScore(correct ? total : 0, total),
            l10n.practiceResultNote,
            l10n.practiceReturnTopics,
            l10n.practiceRestart,
            l10n.newQuestions,
          ],
        );
      });
    }
  }
}

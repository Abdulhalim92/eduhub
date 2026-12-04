import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/grading/quiz_grader.dart';
import 'package:liniya_mobile/core/grading/quiz_models.dart';

QuizScore grade(GradingMode mode, List<QuizQuestion> q, List<QuizAnswer> a,
        [Map<int, int> awards = const {}]) =>
    gradeAttempt(mode: mode, questions: q, answers: a, manualAwards: awards);

void main() {
  group('single choice', () {
    const q = QuizQuestion(
      type: QuizQuestionType.single,
      text: 'q',
      options: ['a', 'b', 'c'],
      correctIndexes: [1],
      points: 2,
    );
    test('верный, неверный, пустой и двойной выбор', () {
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(selected: [1])]).earned, 200);
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(selected: [0])]).earned, 0);
      expect(grade(GradingMode.auto, [q], [QuizAnswer.empty]).earned, 0);
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(selected: [1, 0])]).earned, 0);
      expect(grade(GradingMode.auto, [q], const []).earned, 0,
          reason: 'нехватающий ответ = пустой');
    });
  });

  group('multiple choice (частичный балл)', () {
    const q = QuizQuestion(
      type: QuizQuestionType.multiple,
      text: 'q',
      options: ['a', 'b', 'c', 'd'],
      correctIndexes: [0, 1, 2],
      points: 3,
    );
    int earned(List<int> sel) =>
        grade(GradingMode.auto, [q], [QuizAnswer(selected: sel)]).earned;

    test('все верные — полный балл', () => expect(earned([0, 1, 2]), 300));
    test('часть верных без ошибок', () {
      expect(earned([0]), 100);
      expect(earned([0, 1]), 200);
    });
    test('неверный вариант вычитает верный', () {
      expect(earned([0, 1, 3]), 100); // 2 верных - 1 неверный = 1 из 3
      expect(earned([0, 3]), 0); // 1 - 1 = 0
      expect(earned([3]), 0);
    });
    test('все варианты подряд не даёт балла', () => expect(earned([0, 1, 2, 3]), 200));
    test('дубликаты и пустой выбор', () {
      expect(earned([0, 0, 0]), 100);
      expect(earned([]), 0);
    });
    test('целочисленное деление без дрейфа: 1 балл на 3 верных', () {
      const q1 = QuizQuestion(
        type: QuizQuestionType.multiple,
        text: 'q',
        options: ['a', 'b', 'c'],
        correctIndexes: [0, 1, 2],
      );
      final r = grade(GradingMode.auto, [q1], [const QuizAnswer(selected: [0])]);
      expect(r.earned, 33);
      expect(r.max, 100);
      expect(r.percent, 33);
    });
  });

  group('true/false', () {
    const q = QuizQuestion(
        type: QuizQuestionType.trueFalse, text: 'q', correctBool: false);
    test('значения', () {
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(boolValue: false)]).earned, 100);
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(boolValue: true)]).earned, 0);
      expect(grade(GradingMode.auto, [q], [QuizAnswer.empty]).earned, 0);
    });
  });

  group('matching', () {
    const q = QuizQuestion(
      type: QuizQuestionType.matching,
      text: 'q',
      pairs: [MatchPair('a', '1'), MatchPair('b', '2'), MatchPair('c', '3'), MatchPair('d', '4')],
      points: 4,
    );
    test('частичное соответствие', () {
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(matches: {0: 0, 1: 1, 2: 2, 3: 3})]).earned, 400);
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(matches: {0: 0, 1: 1, 2: 3, 3: 2})]).earned, 200);
      expect(grade(GradingMode.auto, [q], [const QuizAnswer(matches: {0: 1})]).earned, 0);
      expect(grade(GradingMode.auto, [q], [QuizAnswer.empty]).earned, 0);
    });
  });

  group('short answer', () {
    const exact = QuizQuestion(
      type: QuizQuestionType.shortAnswer,
      text: 'q',
      acceptedAnswers: ['Душанбе', 'Dushanbe'],
    );
    const kw = QuizQuestion(
      type: QuizQuestionType.shortAnswer,
      text: 'q',
      acceptedAnswers: ['цикл', 'условие'],
      keywordMode: true,
    );
    int g(QuizQuestion q, String t) =>
        grade(GradingMode.auto, [q], [QuizAnswer(text: t)]).earned;

    test('exact: регистр, пробелы и ё', () {
      expect(g(exact, '  душАНБЕ  '), 100);
      expect(g(exact, 'dushanbe'), 100);
      expect(g(exact, 'Душанбе город'), 0);
      expect(g(exact, ''), 0);
      expect(g(exact, '   '), 0);
    });
    test('ё приравнивается к е, лишние пробелы схлопываются', () {
      const q = QuizQuestion(
          type: QuizQuestionType.shortAnswer,
          text: 'q',
          acceptedAnswers: ['всё  хорошо']);
      expect(g(q, 'ВСЕ хорошо'), 100);
    });
    test('keywords: нужны все слова', () {
      expect(g(kw, 'Цикл повторяет, пока УСЛОВИЕ истинно'), 100);
      expect(g(kw, 'только цикл'), 0);
    });
    test('пустой список допустимых — ноль', () {
      const q = QuizQuestion(
          type: QuizQuestionType.shortAnswer, text: 'q', acceptedAnswers: []);
      expect(g(q, 'что угодно'), 0);
    });
  });

  group('ручная проверка и режимы', () {
    const essay = QuizQuestion(
        type: QuizQuestionType.essay, text: 'эссе', points: 3);
    const single = QuizQuestion(
      type: QuizQuestionType.single,
      text: 'q',
      options: ['a', 'b'],
      correctIndexes: [0],
    );
    final answers = [
      const QuizAnswer(selected: [0]),
      const QuizAnswer(text: 'мой ответ'),
    ];

    test('эссе ждёт проверки, авточасть уже считается', () {
      final r = grade(GradingMode.mixed, [single, essay], answers);
      expect(r.pendingCount, 1);
      expect(r.isFinal, isFalse);
      expect(r.earned, 100);
      expect(r.max, 400);
      expect(r.perQuestion[1].pending, isTrue);
    });
    test('оценка преподавателя закрывает попытку', () {
      final r = grade(GradingMode.mixed, [single, essay], answers, {1: 2});
      expect(r.isFinal, isTrue);
      expect(r.earned, 300);
      expect(r.percent, 75);
    });
    test('оценка ограничена максимумом вопроса', () {
      final r = grade(GradingMode.mixed, [single, essay], answers, {1: 99});
      expect(r.earned, 400);
      final neg = grade(GradingMode.mixed, [single, essay], answers, {1: -5});
      expect(neg.earned, 100);
    });
    test('пустое эссе — 0 без очереди', () {
      final r = grade(GradingMode.mixed, [single, essay],
          [const QuizAnswer(selected: [0]), QuizAnswer.empty]);
      expect(r.pendingCount, 0);
      expect(r.earned, 100);
    });
    test('режим manual: даже закрытый вопрос ждёт преподавателя', () {
      final r = grade(GradingMode.manual, [single], [const QuizAnswer(selected: [0])]);
      expect(r.pendingCount, 1);
      expect(r.earned, 0);
    });
    test('mixed: флаг manualReview переводит закрытый вопрос в очередь', () {
      const flagged = QuizQuestion(
        type: QuizQuestionType.single,
        text: 'q',
        options: ['a', 'b'],
        correctIndexes: [0],
        manualReview: true,
      );
      expect(grade(GradingMode.mixed, [flagged], [const QuizAnswer(selected: [0])]).pendingCount, 1);
      expect(grade(GradingMode.auto, [flagged], [const QuizAnswer(selected: [0])]).pendingCount, 0);
    });
    test('пустой тест: 0 из 0, процент 0', () {
      final r = grade(GradingMode.auto, const [], const []);
      expect(r.max, 0);
      expect(r.percent, 0);
      expect(r.isFinal, isTrue);
    });
  });

  group('validateQuiz', () {
    test('пустой тест и эссе в авто-режиме', () {
      expect(validateQuiz(GradingMode.auto, const []).single.kind,
          QuizIssueKind.noQuestions);
      final issues = validateQuiz(GradingMode.auto, const [
        QuizQuestion(type: QuizQuestionType.essay, text: 'x'),
      ]);
      expect(issues.map((e) => e.kind), contains(QuizIssueKind.essayInAuto));
      expect(validateQuiz(GradingMode.mixed, const [
        QuizQuestion(type: QuizQuestionType.essay, text: 'x'),
      ]), isEmpty);
    });
    test('одиночный выбор требует ровно один верный ответ', () {
      final issues = validateQuiz(GradingMode.auto, const [
        QuizQuestion(
          type: QuizQuestionType.single,
          text: 'x',
          options: ['a', 'b'],
          correctIndexes: [0, 1],
        ),
      ]);
      expect(issues.single.kind, QuizIssueKind.noSingleCorrect);
    });
    test('короткий ответ без допустимых значений', () {
      final issues = validateQuiz(GradingMode.auto, const [
        QuizQuestion(
            type: QuizQuestionType.shortAnswer,
            text: 'x',
            acceptedAnswers: ['  ']),
      ]);
      expect(issues.single.kind, QuizIssueKind.noAccepted);
    });
  });
}

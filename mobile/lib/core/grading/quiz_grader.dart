import 'quiz_models.dart';

/// Чистая автопроверка тестов (без UI и без ИИ). Все расчёты — целые числа.
/// Единица результата — 1/100 балла, поэтому частичный балл за multiple/matching не даёт дрейфа.
const int kScoreUnit = 100;

/// Нормализация текста ответа: нижний регистр, «ё»→«е», схлопнутые пробелы, обрезка по краям.
String normalizeAnswer(String raw) {
  return raw
      .toLowerCase()
      .replaceAll('ё', 'е')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Нужна ли ручная проверка вопроса при заданном режиме теста. Эссе — всегда вручную.
bool isManualQuestion(GradingMode mode, QuizQuestion q) {
  if (q.type == QuizQuestionType.essay) return true;
  return switch (mode) {
    GradingMode.auto => false,
    GradingMode.manual => true,
    GradingMode.mixed => q.manualReview,
  };
}

/// Вид проблемы в тесте; UI локализует по [QuizIssueKind], [message] — запасной русский текст.
enum QuizIssueKind {
  noQuestions,
  noText,
  badPoints,
  fewOptions,
  noSingleCorrect,
  noCorrect,
  noTrueFalse,
  fewPairs,
  noAccepted,
  essayInAuto,
}

class QuizIssue {
  const QuizIssue(this.kind, [this.questionIndex]);
  final QuizIssueKind kind;

  /// Индекс вопроса с нуля; null — проблема теста в целом.
  final int? questionIndex;

  String get message {
    final n = questionIndex == null ? '' : 'Вопрос ${questionIndex! + 1}: ';
    return n +
        switch (kind) {
          QuizIssueKind.noQuestions => 'Добавьте хотя бы один вопрос',
          QuizIssueKind.noText => 'нет текста',
          QuizIssueKind.badPoints => 'баллов должно быть не меньше 1',
          QuizIssueKind.fewOptions => 'минимум 2 варианта',
          QuizIssueKind.noSingleCorrect => 'отметьте один правильный вариант',
          QuizIssueKind.noCorrect => 'отметьте правильные варианты',
          QuizIssueKind.noTrueFalse => 'укажите «верно» или «неверно»',
          QuizIssueKind.fewPairs => 'минимум 2 заполненные пары',
          QuizIssueKind.noAccepted =>
            'укажите допустимые ответы или ключевые слова',
          QuizIssueKind.essayInAuto =>
            'развёрнутый ответ нельзя проверить автоматически',
        };
  }
}

/// Проверка теста перед сохранением (пустой список — тест корректен).
List<QuizIssue> validateQuiz(GradingMode mode, List<QuizQuestion> questions) {
  final issues = <QuizIssue>[];
  if (questions.isEmpty) issues.add(const QuizIssue(QuizIssueKind.noQuestions));
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    void add(QuizIssueKind k) => issues.add(QuizIssue(k, i));
    if (q.text.trim().isEmpty) add(QuizIssueKind.noText);
    if (q.points < 1) add(QuizIssueKind.badPoints);
    switch (q.type) {
      case QuizQuestionType.single:
        if (q.options.length < 2) add(QuizIssueKind.fewOptions);
        if (q.correctIndexes.length != 1 ||
            q.correctIndexes.first < 0 ||
            q.correctIndexes.first >= q.options.length) {
          add(QuizIssueKind.noSingleCorrect);
        }
      case QuizQuestionType.multiple:
        if (q.options.length < 2) add(QuizIssueKind.fewOptions);
        if (q.correctIndexes.isEmpty ||
            q.correctIndexes.any((c) => c < 0 || c >= q.options.length)) {
          add(QuizIssueKind.noCorrect);
        }
      case QuizQuestionType.trueFalse:
        if (q.correctBool == null) add(QuizIssueKind.noTrueFalse);
      case QuizQuestionType.matching:
        if (q.pairs.length < 2 ||
            q.pairs.any(
                (p) => p.left.trim().isEmpty || p.right.trim().isEmpty)) {
          add(QuizIssueKind.fewPairs);
        }
      case QuizQuestionType.shortAnswer:
        if (q.acceptedAnswers.every((a) => normalizeAnswer(a).isEmpty)) {
          add(QuizIssueKind.noAccepted);
        }
      case QuizQuestionType.essay:
        if (mode == GradingMode.auto) add(QuizIssueKind.essayInAuto);
    }
  }
  return issues;
}

/// Баллы за один закрытый вопрос по правилам (без учёта ручного режима).
int _autoEarned(QuizQuestion q, QuizAnswer a) {
  final full = q.points * kScoreUnit;
  switch (q.type) {
    case QuizQuestionType.single:
      if (q.correctIndexes.isEmpty) return 0;
      return a.selected.length == 1 && a.selected.first == q.correctIndexes.first
          ? full
          : 0;
    case QuizQuestionType.multiple:
      final correct = q.correctIndexes.toSet();
      if (correct.isEmpty) return 0;
      final chosen = a.selected.toSet();
      final hit = chosen.where(correct.contains).length;
      final wrong = chosen.length - hit;
      final net = hit - wrong;
      if (net <= 0) return 0;
      return full * net ~/ correct.length;
    case QuizQuestionType.trueFalse:
      return a.boolValue != null && a.boolValue == q.correctBool ? full : 0;
    case QuizQuestionType.matching:
      if (q.pairs.isEmpty) return 0;
      var ok = 0;
      for (var i = 0; i < q.pairs.length; i++) {
        if (a.matches[i] == i) ok++;
      }
      return full * ok ~/ q.pairs.length;
    case QuizQuestionType.shortAnswer:
      final given = normalizeAnswer(a.text);
      if (given.isEmpty) return 0;
      final accepted = q.acceptedAnswers
          .map(normalizeAnswer)
          .where((s) => s.isNotEmpty)
          .toList();
      if (accepted.isEmpty) return 0;
      final match = q.keywordMode
          ? accepted.every(given.contains)
          : accepted.contains(given);
      return match ? full : 0;
    case QuizQuestionType.essay:
      return 0;
  }
}

bool _isEmptyAnswer(QuizQuestion q, QuizAnswer a) {
  switch (q.type) {
    case QuizQuestionType.single:
    case QuizQuestionType.multiple:
      return a.selected.isEmpty;
    case QuizQuestionType.trueFalse:
      return a.boolValue == null;
    case QuizQuestionType.matching:
      return a.matches.isEmpty;
    case QuizQuestionType.shortAnswer:
    case QuizQuestionType.essay:
      return normalizeAnswer(a.text).isEmpty;
  }
}

/// Оценивает попытку. [answers] — по индексу вопроса (нехватающие считаются пустыми).
/// [manualAwards] — выставленные преподавателем целые баллы по индексу вопроса (0..points).
/// Ручной вопрос без оценки и с непустым ответом остаётся «ожидает проверки»;
/// пустой ответ на ручной вопрос — 0 без очереди (проверять нечего).
QuizScore gradeAttempt({
  required GradingMode mode,
  required List<QuizQuestion> questions,
  required List<QuizAnswer> answers,
  Map<int, int> manualAwards = const {},
}) {
  final per = <QuestionScore>[];
  var earned = 0;
  var max = 0;
  var pending = 0;
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final a = i < answers.length ? answers[i] : QuizAnswer.empty;
    final qMax = q.points * kScoreUnit;
    max += qMax;
    if (isManualQuestion(mode, q)) {
      if (_isEmptyAnswer(q, a)) {
        per.add(QuestionScore(earned: 0, max: qMax, pending: false));
      } else if (manualAwards.containsKey(i)) {
        final pts = manualAwards[i]!.clamp(0, q.points) * kScoreUnit;
        earned += pts;
        per.add(QuestionScore(earned: pts, max: qMax, pending: false));
      } else {
        pending++;
        per.add(QuestionScore(earned: 0, max: qMax, pending: true));
      }
    } else {
      final e = _autoEarned(q, a);
      earned += e;
      per.add(QuestionScore(earned: e, max: qMax, pending: false));
    }
  }
  return QuizScore(
    perQuestion: per,
    earned: earned,
    max: max,
    pendingCount: pending,
  );
}

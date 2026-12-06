/// Типы закрытых вопросов теста и «ручной» вопрос (эссе). Без ИИ: автопроверка только по правилам.
enum QuizQuestionType { single, multiple, trueFalse, matching, shortAnswer, essay }

/// Режим проверки теста: всё автоматически, всё вручную или по флагу у вопроса.
enum GradingMode { auto, manual, mixed }

/// Пара «левый элемент — правильный правый» для вопроса на соответствие.
class MatchPair {
  const MatchPair(this.left, this.right);
  final String left;
  final String right;
}

/// Вопрос теста. Баллы [points] — целые; результат считается в сотых долях балла (целые числа).
class QuizQuestion {
  const QuizQuestion({
    required this.type,
    required this.text,
    this.options = const [],
    this.correctIndexes = const [],
    this.correctBool,
    this.pairs = const [],
    this.acceptedAnswers = const [],
    this.keywordMode = false,
    this.points = 1,
    this.manualReview = false,
  });

  final QuizQuestionType type;
  final String text;

  /// Варианты для single/multiple.
  final List<String> options;

  /// Индексы правильных вариантов (single — ровно один, multiple — один и более).
  final List<int> correctIndexes;

  /// Правильный ответ для trueFalse.
  final bool? correctBool;

  /// Правильные пары для matching (i-я левая соответствует i-й правой).
  final List<MatchPair> pairs;

  /// shortAnswer: допустимые ответы (exact) либо ключевые слова (keywordMode — нужны все).
  final List<String> acceptedAnswers;
  final bool keywordMode;
  final int points;

  /// Для режима mixed: преподаватель хочет проверить этот вопрос сам.
  final bool manualReview;
}

/// Ответ ученика на один вопрос (заполняется поле, соответствующее типу вопроса).
class QuizAnswer {
  const QuizAnswer({
    this.selected = const [],
    this.boolValue,
    this.matches = const {},
    this.text = '',
  });

  final List<int> selected;
  final bool? boolValue;

  /// matching: индекс левого элемента -> индекс выбранного правого (в порядке [QuizQuestion.pairs]).
  final Map<int, int> matches;
  final String text;

  static const empty = QuizAnswer();
}

/// Результат по одному вопросу: [earned] и [max] — в сотых долях балла.
class QuestionScore {
  const QuestionScore({
    required this.earned,
    required this.max,
    required this.pending,
  });

  final int earned;
  final int max;

  /// true — вопрос ждёт ручной проверки преподавателем.
  final bool pending;
}

/// Итог теста. Пока есть [pendingCount] > 0, результат не финальный.
class QuizScore {
  const QuizScore({
    required this.perQuestion,
    required this.earned,
    required this.max,
    required this.pendingCount,
  });

  final List<QuestionScore> perQuestion;
  final int earned;
  final int max;
  final int pendingCount;

  bool get isFinal => pendingCount == 0;

  /// Процент от максимума (целое, округление к ближайшему); ожидающие вопросы считаются как 0.
  int get percent => max == 0 ? 0 : (earned * 100 + max ~/ 2) ~/ max;
}

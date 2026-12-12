import '../../core/grading/quiz_models.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';

QuizQuestion _single(String t, List<String> o, int c, {int points = 1}) =>
    QuizQuestion(
      type: QuizQuestionType.single,
      text: t,
      options: o,
      correctIndexes: [c],
      points: points,
    );

QuizQuestion _multi(String t, List<String> o, List<int> c, {int points = 2}) =>
    QuizQuestion(
      type: QuizQuestionType.multiple,
      text: t,
      options: o,
      correctIndexes: c,
      points: points,
    );

QuizQuestion _bool(String t, bool v) =>
    QuizQuestion(type: QuizQuestionType.trueFalse, text: t, correctBool: v);

QuizQuestion _match(String t, List<MatchPair> p) =>
    QuizQuestion(type: QuizQuestionType.matching, text: t, pairs: p, points: 2);

QuizQuestion _short(String t, List<String> a) =>
    QuizQuestion(type: QuizQuestionType.shortAnswer, text: t, acceptedAnswers: a);

QuizQuestion _essay(String t) =>
    QuizQuestion(type: QuizQuestionType.essay, text: t, points: 3);

CourseLessonItem _mat(
  String id,
  MaterialUiType type,
  String title,
  String meta,
) =>
    CourseLessonItem(id: id, uiType: type, title: title, meta: meta);

CourseLessonItem _asg(
  String id,
  MaterialUiType type,
  String title,
  String meta, {
  String text = '',
  int maxPoints = 10,
}) =>
    CourseLessonItem(
      id: id,
      uiType: type,
      title: title,
      meta: meta,
      text: text.isEmpty ? title : text,
      maxPoints: maxPoints,
    );

CourseLessonItem _qz(
  String id,
  String title,
  String meta,
  int quizId,
) =>
    CourseLessonItem(
      id: id,
      uiType: MaterialUiType.quiz,
      title: title,
      meta: meta,
      quizId: quizId,
    );

CourseLesson _les(
  String id,
  String title,
  int durMin,
  List<String> tags,
  List<CourseLessonItem> items,
) =>
    CourseLesson(
      id: id,
      title: title,
      dur: '$durMin мин',
      tags: tags,
      items: items,
    );

/// Полный набор демо-курсов из прототипа (4 личных + 9 в каталогах центров).
class PrototypeCoursesSeed {
  PrototypeCoursesSeed({
    required this.personal,
    required this.byCenter,
  });

  final List<Course> personal;
  final Map<int, List<Course>> byCenter;
}

PrototypeCoursesSeed buildPrototypeCoursesSeed(
  DateTime now,
  Map<int, String> centerNames, {
  int authorId = 1,
  String authorName = 'Бахтиёр Саидов',
}) {
  // --- Личный курс 101: Python ---
  const c101Test = CourseTest(
    id: 400,
    courseId: 101,
    title: 'Python: переменные, циклы и функции',
    mode: GradingMode.mixed,
    bankCount: 24,
    selectionMode: QuizSelectionMode.random,
    questionCount: 10,
    questions: [
      QuizQuestion(
        type: QuizQuestionType.single,
        text: 'Какой тип у значения 3.14 в Python?',
        options: ['int', 'float', 'str'],
        correctIndexes: [1],
      ),
      QuizQuestion(
        type: QuizQuestionType.multiple,
        text: 'Какие из перечисленных — циклы?',
        options: ['for', 'while', 'if', 'def'],
        correctIndexes: [0, 1],
        points: 2,
      ),
      QuizQuestion(
        type: QuizQuestionType.trueFalse,
        text: 'Индексация списков в Python начинается с нуля.',
        correctBool: true,
      ),
      QuizQuestion(
        type: QuizQuestionType.shortAnswer,
        text: 'Как называется функция вывода на экран?',
        acceptedAnswers: ['print'],
      ),
      QuizQuestion(
        type: QuizQuestionType.essay,
        text: 'Объясните своими словами, чем цикл for отличается от while.',
        points: 3,
      ),
    ],
  );

  final c101 = Course(
    id: 101,
    title: 'Python: от переменных до функций',
    description: 'Базовый курс для подростков: синтаксис, циклы, списки, функции.',
    subject: 'Информатика',
    level: 'beginner',
    authorId: authorId,
    authorName: authorName,
    createdAt: now.subtract(const Duration(days: 40)),
    coverKey: 'python',
    tags: const ['Python', 'циклы', 'функции', 'списки'],
    recentOrder: 1,
    materials: [
      LessonMaterial(
        id: 601,
        groupId: 0,
        title: 'Конспект: циклы',
        kind: 'pdf',
        urlOrSize: 'PDF · 1,2 МБ',
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      LessonMaterial(
        id: 602,
        groupId: 0,
        title: 'Видео: первая программа',
        kind: 'video',
        urlOrSize: 'Видео · 12 мин',
        createdAt: now.subtract(const Duration(days: 28)),
      ),
    ],
    tests: const [c101Test],
    sections: [
      CourseSection(
        id: 'sec-101-1',
        title: 'Основы языка',
        lessons: [
          _les('101-1', 'Переменные и типы', 45, ['переменные', 'типы'], [
            _mat('101-1-0', MaterialUiType.pdf, 'Конспект: переменные', 'PDF · 0,8 МБ'),
            _mat('101-1-1', MaterialUiType.video, 'Видео: первая программа', 'Видео · 12 мин'),
          ]),
          _les('101-2', 'Циклы for и while', 60, ['циклы', 'for', 'while'], [
            _mat('101-2-0', MaterialUiType.pdf, 'Конспект: циклы', 'PDF · 1,2 МБ'),
            _mat('101-2-1', MaterialUiType.video, 'Видео: цикл for на примерах', 'Видео · 15 мин'),
            _asg('101-2-2', MaterialUiType.practice, 'Практика: таблица умножения', 'Практика на уроке',
                text: 'Выведите таблицу умножения на 7 с помощью цикла for.'),
            _qz('101-2-3', 'Python: переменные, циклы и функции', 'Итоговый тест', 400),
          ]),
        ],
      ),
      CourseSection(
        id: 'sec-101-2',
        title: 'Функции и данные',
        lessons: [
          _les('101-3', 'Функции', 60, ['функции'], [
            _mat('101-3-0', MaterialUiType.slides, 'Презентация: что такое функция', 'Презентация · 14 слайдов'),
            _asg('101-3-1', MaterialUiType.homework, 'Домашнее: функция-калькулятор', 'Домашнее задание',
                text: 'Напишите функцию calc(a, b, op) для четырёх арифметических действий.'),
          ]),
          _les('101-4', 'Списки и словари', 90, ['списки', 'словари'], [
            _mat('101-4-0', MaterialUiType.link, 'Шпаргалка по спискам', 'Ссылка'),
            _mat('101-4-1', MaterialUiType.video, 'Видео: словари за 10 минут', 'Видео · 10 мин'),
            _asg('101-4-2', MaterialUiType.homework, 'Домашнее: учёт оценок в словаре', 'Домашнее задание',
                text: 'Храните оценки учеников в словаре и посчитайте средний балл.'),
          ]),
        ],
      ),
    ],
  );

  // --- Личный курс 102: Математика 9 класс (+ копия 201 в центре 1) ---
  final c102Tests = [
    CourseTest(
      id: 1021,
      courseId: 102,
      title: 'Математика: уравнения и функции',
      mode: GradingMode.mixed,
      bankCount: 30,
      selectionMode: QuizSelectionMode.fixed,
      questionCount: 12,
      questions: [
        _single('Чему равен дискриминант уравнения x² − 5x + 6 = 0?', ['1', '5', '25'], 0),
        _multi('Какие числа — корни x² − 5x + 6 = 0?', ['1', '2', '3', '6'], [1, 2]),
        _bool('Если D < 0, уравнение не имеет действительных корней.', true),
        _match('Сопоставьте функции и графики', const [
          MatchPair('y = x²', 'парабола'),
          MatchPair('y = 2x − 3', 'прямая'),
          MatchPair('y = 1/x', 'гипербола'),
        ]),
        _short('Сколько корней у уравнения x² = 0?', ['1', 'один', 'одно']),
        _essay('Опишите алгоритм решения квадратного уравнения через дискриминант.'),
      ],
    ),
  ];

  final c102Sections = [
    CourseSection(
      id: 'sec-102-1',
      title: 'Уравнения',
      lessons: [
        _les('102-1', 'Квадратные уравнения', 60, ['уравнения'], [
          _mat('102-1-0', MaterialUiType.pdf, 'Теория: дискриминант', 'PDF · 1,4 МБ'),
          _asg('102-1-1', MaterialUiType.homework, 'Домашнее: 10 уравнений', 'Домашнее задание',
              text: 'Решите уравнения № 1–10 из сборника НЦТ.', maxPoints: 100),
        ]),
        _les('102-2', 'Системы уравнений', 60, ['системы'], [
          _mat('102-2-0', MaterialUiType.note, 'Конспект: Системы уравнений', 'Конспект'),
          _mat('102-2-1', MaterialUiType.pdf, 'Учебник: Системы уравнений', 'PDF · 2,1 МБ'),
          _asg('102-2-2', MaterialUiType.practice, 'Практика: Системы уравнений', 'Практика на уроке'),
        ]),
      ],
    ),
    CourseSection(
      id: 'sec-102-2',
      title: 'Неравенства и функции',
      lessons: [
        _les('102-3', 'Неравенства', 45, ['неравенства'], [
          _mat('102-3-0', MaterialUiType.note, 'Конспект: Неравенства', 'Конспект'),
          _mat('102-3-1', MaterialUiType.video, 'Видео: Неравенства', 'Видео · 11 мин'),
          _asg('102-3-2', MaterialUiType.homework, 'Домашнее: Неравенства', 'Домашнее задание'),
          _qz('102-3-3', 'Математика: уравнения и функции', 'Итоговый тест', 1021),
        ]),
      ],
    ),
  ];

  final c102 = Course(
    id: 102,
    title: 'Математика 9 класс: уравнения',
    description: 'Квадратные уравнения и системы, подготовка к НЦТ.',
    subject: 'Математика',
    level: 'intermediate',
    authorId: authorId,
    authorName: authorName,
    createdAt: now.subtract(const Duration(days: 25)),
    coverKey: 'math',
    tags: const ['9 класс', 'уравнения', 'НЦТ'],
    recentOrder: 3,
    transfers: [
      CourseTransfer(
        centerId: 1,
        centerName: centerNames[1] ?? 'Сино Академия',
        status: TransferStatus.transferred,
        at: now.subtract(const Duration(days: 20)),
        centerCourseId: 201,
      ),
    ],
    sections: c102Sections,
    tests: c102Tests,
  );

  // --- Личный курс 103: English ---
  final c103 = Course(
    id: 103,
    title: 'English: grammar and reading',
    description: 'Грамматика уровней A2–B2 и работа с текстом.',
    subject: 'Английский язык',
    level: 'intermediate',
    authorId: authorId,
    authorName: authorName,
    createdAt: now.subtract(const Duration(days: 30)),
    coverKey: 'english',
    tags: const ['A2–B2', 'грамматика', 'чтение'],
    recentOrder: 2,
    tests: [
      CourseTest(
        id: 1031,
        courseId: 103,
        title: 'English: grammar check',
        mode: GradingMode.mixed,
        bankCount: 20,
        selectionMode: QuizSelectionMode.random,
        questionCount: 10,
        questions: [
          _single('Choose the correct form: She ___ to school every day.', ['go', 'goes', 'going'], 1),
          _multi('Which verbs are irregular?', ['go', 'play', 'buy', 'watch'], [0, 2]),
          _bool('"Have you ever been to Khujand?" uses Present Perfect.', true),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-103-1',
        title: 'Грамматика',
        lessons: [
          _les('103-1', 'Present tenses', 45, ['грамматика'], [
            _mat('103-1-0', MaterialUiType.note, 'Конспект: Present Simple', 'Конспект'),
            _asg('103-1-1', MaterialUiType.homework, 'Упражнение: Present Simple', 'Домашнее задание'),
          ]),
          _les('103-2', 'Past tenses', 45, ['грамматика'], [
            _mat('103-2-0', MaterialUiType.note, 'Конспект: Past Simple', 'Конспект'),
            _mat('103-2-1', MaterialUiType.audio, 'Аудио: диалог в прошедшем времени', 'Аудио · 4 мин'),
          ]),
        ],
      ),
      CourseSection(
        id: 'sec-103-2',
        title: 'Чтение',
        lessons: [
          _les('103-3', 'Reading strategies', 60, ['чтение'], [
            _mat('103-3-0', MaterialUiType.pdf, 'Текст: короткие истории', 'PDF · 0,6 МБ'),
            _asg('103-3-1', MaterialUiType.homework, 'Задание: пересказ', 'Домашнее задание'),
          ]),
        ],
      ),
    ],
  );

  // --- Личный курс 104 (Архивный) ---
  final c104 = Course(
    id: 104,
    archived: true,
    title: 'Веб-разработка: HTML и CSS',
    description: 'Архивный курс: разметка, стили и простая вёрстка.',
    subject: 'Информатика',
    level: 'beginner',
    authorId: authorId,
    authorName: authorName,
    createdAt: now.subtract(const Duration(days: 120)),
    coverKey: 'classroom',
    tags: const ['HTML', 'CSS', 'вёрстка'],
    recentOrder: 12,
    sections: [
      CourseSection(
        id: 'sec-104-1',
        title: 'Разметка и стили',
        lessons: [
          _les('104-1', 'Семантические теги', 45, ['HTML'], [
            _mat('104-1-0', MaterialUiType.link, 'Справочник HTML', 'Ссылка'),
            _asg('104-1-1', MaterialUiType.practice, 'Практика: страница-визитка', 'Практика на уроке'),
          ]),
          _les('104-2', 'Grid-раскладка', 60, ['CSS'], [
            _mat('104-2-0', MaterialUiType.note, 'Конспект: Grid-раскладка', 'Конспект'),
            _mat('104-2-1', MaterialUiType.slides, 'Презентация: Grid-раскладка', 'Презентация · 10 слайдов'),
          ]),
        ],
      ),
    ],
  );

  // --- Каталог центра 1: Сино Академия ---
  final c201 = Course(
    id: 201,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    sourceCourseId: 102,
    transferStatus: TransferStatus.transferred,
    isMineInCenter: true,
    allowed: true,
    title: c102.title,
    description: c102.description,
    subject: c102.subject,
    level: c102.level,
    authorId: authorId,
    authorName: authorName,
    createdAt: now.subtract(const Duration(days: 20)),
    coverKey: 'math',
    tags: List<String>.from(c102.tags),
    recentOrder: 7,
    sections: c102Sections,
    tests: c102Tests,
  );

  final c202 = Course(
    id: 202,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    allowed: true,
    title: 'Основы программирования (методкурс центра)',
    description: 'Единая программа для младших групп.',
    subject: 'Информатика',
    level: 'beginner',
    authorId: 99,
    authorName: 'Сино Академия',
    createdAt: now.subtract(const Duration(days: 90)),
    coverKey: 'classroom',
    tags: const ['Python', 'алгоритмы', 'начальный'],
    recentOrder: 4,
    tests: [
      CourseTest(
        id: 2021,
        courseId: 202,
        title: 'Основы программирования: итоговый тест',
        mode: GradingMode.auto,
        bankCount: 30,
        selectionMode: QuizSelectionMode.fixed,
        questionCount: 15,
        questions: [
          _single('Что такое алгоритм?', ['последовательность шагов', 'переменная', 'цикл'], 0),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-202-1',
        title: 'Алгоритмы',
        lessons: [
          _les('202-1', 'Алгоритмы и блок-семы', 45, ['алгоритмы'], [
            _mat('202-1-0', MaterialUiType.note, 'Конспект: алгоритмы', 'Конспект'),
            _asg('202-1-1', MaterialUiType.homework, 'Задание: блок-схема', 'Домашнее задание'),
          ]),
          _les('202-2', 'Переменные и ввод данных', 45, ['переменные'], [
            _mat('202-2-0', MaterialUiType.pdf, 'Памятка: типы данных', 'PDF · 0,5 МБ'),
            _asg('202-2-1', MaterialUiType.practice, 'Практика: калькулятор', 'Практика на уроке'),
          ]),
        ],
      ),
      CourseSection(
        id: 'sec-202-2',
        title: 'Управление',
        lessons: [
          _les('202-3', 'Условия и циклы', 60, ['циклы'], [
            _mat('202-3-0', MaterialUiType.slides, 'Презентация: условия', 'Презентация · 12 слайдов'),
            _asg('202-3-1', MaterialUiType.homework, 'Задание: угадай число', 'Домашнее задание'),
          ]),
        ],
      ),
    ],
  );

  final c203 = Course(
    id: 203,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    allowed: true,
    title: 'Шахматы: тактика и эндшпиль',
    description: 'Основные тактические приёмы и простые эндшпили.',
    subject: 'Шахматы',
    level: 'beginner',
    authorId: 99,
    authorName: 'Сино Академия',
    createdAt: now.subtract(const Duration(days: 80)),
    coverKey: 'chess',
    tags: const ['шахматы', 'тактика'],
    recentOrder: 5,
    sections: [
      CourseSection(
        id: 'sec-203-1',
        title: 'Тактика',
        lessons: [
          _les('203-1', 'Двойной удар', 45, ['тактика'], [
            _mat('203-1-0', MaterialUiType.pdf, 'Разбор: двойной удар', 'PDF · 0,9 МБ'),
            _asg('203-1-1', MaterialUiType.practice, 'Практика: 10 позиций', 'Практика на уроке'),
          ]),
          _les('203-2', 'Связка и вскрытый шах', 45, ['тактика'], [
            _mat('203-2-0', MaterialUiType.video, 'Видео: связка', 'Видео · 9 мин'),
            _asg('203-2-1', MaterialUiType.homework, 'Задание: найти связку', 'Домашнее задание'),
          ]),
        ],
      ),
      CourseSection(
        id: 'sec-203-2',
        title: 'Эндшпиль',
        lessons: [
          _les('203-3', 'Пешечные окончания', 60, ['эндшпиль'], [
            _mat('203-3-0', MaterialUiType.note, 'Конспект: оппозиция', 'Конспект'),
          ]),
        ],
      ),
    ],
  );

  final c204 = Course(
    id: 204,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    sourceCourseId: 103,
    transferStatus: TransferStatus.transferred,
    allowed: false,
    title: 'English: grammar and reading',
    description: 'Грамматика уровней A2–B2 и работа с текстом.',
    subject: 'Английский язык',
    level: 'intermediate',
    authorId: 42,
    authorName: 'Мадина Рахимова',
    createdAt: now.subtract(const Duration(days: 65)),
    coverKey: 'english',
    tags: const ['A2–B2', 'грамматика'],
    recentOrder: 6,
    tests: [
      CourseTest(
        id: 2041,
        courseId: 204,
        title: 'English: grammar check',
        mode: GradingMode.auto,
        bankCount: 20,
        selectionMode: QuizSelectionMode.random,
        questionCount: 10,
        questions: [
          _single('Choose the correct form: She ___ to school every day.', ['go', 'goes', 'going'], 1),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-204-1',
        title: 'Грамматика',
        lessons: [
          _les('204-1', 'Present tenses', 45, ['грамматика'], [
            _mat('204-1-0', MaterialUiType.note, 'Конспект: Present Simple', 'Конспект'),
            _asg('204-1-1', MaterialUiType.homework, 'Упражнение: Present Simple', 'Домашнее задание'),
          ]),
          _les('204-2', 'Past tenses', 45, ['грамматика'], [
            _mat('204-2-0', MaterialUiType.note, 'Конспект: Past Simple', 'Конспект'),
          ]),
        ],
      ),
    ],
  );

  final c205 = Course(
    id: 205,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    allowed: true,
    title: 'Русский язык: орфография и грамматика',
    description: 'Орфография, части речи и пунктуация простого предложения.',
    subject: 'Русский язык',
    level: 'beginner',
    authorId: 99,
    authorName: 'Сино Академия',
    createdAt: now.subtract(const Duration(days: 50)),
    coverKey: 'classroom',
    tags: const ['орфография', '5 класс'],
    recentOrder: 8,
    sections: [
      CourseSection(
        id: 'sec-205-1',
        title: 'Орфография',
        lessons: [
          _les('205-1', 'Безударные гласные', 45, ['орфография'], [
            _mat('205-1-0', MaterialUiType.note, 'Конспект: безударные гласные', 'Конспект'),
            _asg('205-1-1', MaterialUiType.homework, 'Упражнение: 20 слов', 'Домашнее задание'),
          ]),
          _les('205-2', 'Части речи', 45, ['грамматика'], [
            _mat('205-2-0', MaterialUiType.pdf, 'Таблица: части речи', 'PDF · 0,4 МБ'),
          ]),
        ],
      ),
    ],
  );

  final c206 = Course(
    id: 206,
    centerId: 1,
    centerName: centerNames[1] ?? 'Сино Академия',
    allowed: true,
    title: 'Веб-разработка: HTML, CSS и JavaScript',
    description: 'Вёрстка и сценарии для начинающих: семантическая разметка, Grid и основы JavaScript.',
    subject: 'Информатика',
    level: 'beginner',
    authorId: 99,
    authorName: 'Сино Академия',
    createdAt: now.subtract(const Duration(days: 70)),
    coverKey: 'classroom',
    tags: const ['HTML', 'CSS', 'JavaScript'],
    recentOrder: 13,
    sections: [
      CourseSection(
        id: 'sec-206-1',
        title: 'Разметка и стили',
        lessons: [
          _les('206-1', 'Вёрстка: семантические теги', 45, ['HTML'], [
            _mat('206-1-0', MaterialUiType.link, 'Справочник HTML', 'Ссылка'),
            _asg('206-1-1', MaterialUiType.practice, 'Практика: страница-визитка', 'Практика на уроке'),
          ]),
          _les('206-2', 'Grid-раскладка', 60, ['CSS'], [
            _mat('206-2-0', MaterialUiType.note, 'Конспект: Grid-раскладка', 'Конспект'),
            _mat('206-2-1', MaterialUiType.slides, 'Презентация: Grid-раскладка', 'Презентация · 10 слайдов'),
            _asg('206-2-2', MaterialUiType.practice, 'Практика: Grid-раскладка', 'Практика на уроке'),
          ]),
        ],
      ),
      CourseSection(
        id: 'sec-206-2',
        title: 'Сценарии',
        lessons: [
          _les('206-3', 'Основы JavaScript', 60, ['JavaScript'], [
            _mat('206-3-0', MaterialUiType.note, 'Конспект: Основы JavaScript', 'Конспект'),
            _mat('206-3-1', MaterialUiType.video, 'Видео: Основы JavaScript', 'Видео · 13 мин'),
            _asg('206-3-2', MaterialUiType.homework, 'Домашнее: Основы JavaScript', 'Домашнее задание'),
          ]),
        ],
      ),
    ],
  );

  // --- Каталог центра 2: Умед Плюс ---
  final c301 = Course(
    id: 301,
    centerId: 2,
    centerName: centerNames[2] ?? 'Умед Плюс',
    allowed: true,
    title: 'Робототехника: Arduino',
    description: 'Знакомство с платой Arduino, датчиками и моторами.',
    subject: 'Робототехника',
    level: 'beginner',
    authorId: 99,
    authorName: 'Умед Плюс',
    createdAt: now.subtract(const Duration(days: 60)),
    coverKey: 'chess',
    tags: const ['Arduino', 'роботы'],
    recentOrder: 10,
    tests: [
      CourseTest(
        id: 3011,
        courseId: 301,
        title: 'Робототехника: первая прошивка',
        mode: GradingMode.auto,
        bankCount: 16,
        selectionMode: QuizSelectionMode.fixed,
        questionCount: 10,
        questions: [
          _single('Какая функция в Arduino выполняется один раз при запуске?', ['loop()', 'setup()', 'main()'], 1),
          _bool('Светодиод нужно подключать через резистор.', true),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-301-1',
        title: 'Плата и датчики',
        lessons: [
          _les('301-1', 'Знакомство с Arduino', 45, ['Arduino'], [
            _mat('301-1-0', MaterialUiType.pdf, 'Схема платы', 'PDF · 1,1 МБ'),
            _mat('301-1-1', MaterialUiType.video, 'Видео: первая прошивка', 'Видео · 8 мин'),
          ]),
          _les('301-2', 'Датчики и моторы', 60, ['датчики'], [
            _mat('301-2-0', MaterialUiType.note, 'Конспект: подключение датчиков', 'Конспект'),
            _asg('301-2-1', MaterialUiType.practice, 'Практика: мигающий светодиод', 'Практика на уроке'),
            _qz('301-2-2', 'Робототехника: первая прошивка', 'Итоговый тест', 3011),
          ]),
        ],
      ),
    ],
  );

  final c303 = Course(
    id: 303,
    centerId: 2,
    centerName: centerNames[2] ?? 'Умед Плюс',
    allowed: false,
    title: 'Python: задачи и олимпиады',
    description: 'Задачи по вводу-выводу, циклам и массивам для подготовки к олимпиадам.',
    subject: 'Информатика',
    level: 'intermediate',
    authorId: 99,
    authorName: 'Умед Плюс',
    createdAt: now.subtract(const Duration(days: 55)),
    coverKey: 'python',
    tags: const ['Python', 'задачи', 'алгоритмы'],
    recentOrder: 9,
    tests: [
      CourseTest(
        id: 3031,
        courseId: 303,
        title: 'Python: олимпиадный тур',
        mode: GradingMode.auto,
        bankCount: 12,
        selectionMode: QuizSelectionMode.fixed,
        questionCount: 12,
        questions: [
          _single('Сложность двоичного поиска в отсортированном массиве?', ['O(n)', 'O(log n)', 'O(1)'], 1),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-303-1',
        title: 'Задачи',
        lessons: [
          _les('303-1', 'Ввод-вывод и условия', 60, ['Python', 'задачи'], [
            _mat('303-1-0', MaterialUiType.pdf, 'Разбор: 5 задач', 'PDF · 0,7 МБ'),
            _asg('303-1-1', MaterialUiType.homework, 'Задачи: 1–10', 'Домашнее задание'),
          ]),
          _les('303-2', 'Циклы и массивы', 90, ['Python', 'циклы', 'алгоритмы'], [
            _mat('303-2-0', MaterialUiType.note, 'Конспект: массивы', 'Конспект'),
            _asg('303-2-1', MaterialUiType.homework, 'Задачи: 11–20', 'Домашнее задание'),
          ]),
        ],
      ),
    ],
  );

  // --- Каталог центра 3: Ориён Лингва ---
  final c302 = Course(
    id: 302,
    centerId: 3,
    centerName: centerNames[3] ?? 'Ориён Лингва',
    allowed: true,
    title: 'Английский язык: A1–A2',
    description: 'Базовый курс для начинающих: алфавит, времена, диалоги.',
    subject: 'Английский язык',
    level: 'beginner',
    authorId: 99,
    authorName: 'Ориён Лингва',
    createdAt: now.subtract(const Duration(days: 75)),
    coverKey: 'english',
    tags: const ['A1–A2', 'грамматика', 'диалоги'],
    recentOrder: 11,
    tests: [
      CourseTest(
        id: 3021,
        courseId: 302,
        title: 'English A1: grammar',
        mode: GradingMode.auto,
        bankCount: 20,
        selectionMode: QuizSelectionMode.random,
        questionCount: 8,
        questions: [
          _single('She ___ to school every day.', ['goes', 'go', 'going'], 0),
          _single('Choose the correct article: ___ apple', ['an', 'a', 'the'], 0),
        ],
      ),
    ],
    sections: [
      CourseSection(
        id: 'sec-302-1',
        title: 'Словарь и времена',
        lessons: [
          _les('302-1', 'Алфавит и звуки', 45, ['A1–A2'], [
            _mat('302-1-0', MaterialUiType.audio, 'Аудио: алфавит', 'Аудио · 6 мин'),
          ]),
          _les('302-2', 'Present Simple', 60, ['грамматика', 'A1–A2'], [
            _mat('302-2-0', MaterialUiType.note, 'Конспект: Present Simple', 'Конспект'),
            _asg('302-2-1', MaterialUiType.homework, 'Упражнение: Present Simple', 'Домашнее задание'),
            _qz('302-2-2', 'English A1: grammar', 'Итоговый тест', 3021),
          ]),
        ],
      ),
    ],
  );

  // Исправление опечатки в названии урока c202-1 ("Алгоритмы и блок-схемы"):
  final fixedC202 = c202.copyWith(
    sections: [
      CourseSection(
        id: 'sec-202-1',
        title: 'Алгоритмы',
        lessons: [
          _les('202-1', 'Алгоритмы и блок-схемы', 45, ['алгоритмы'], [
            _mat('202-1-0', MaterialUiType.note, 'Конспект: алгоритмы', 'Конспект'),
            _asg('202-1-1', MaterialUiType.homework, 'Задание: блок-схема', 'Домашнее задание'),
          ]),
          c202.sections[0].lessons[1],
        ],
      ),
      c202.sections[1],
    ],
  );

  return PrototypeCoursesSeed(
    personal: [c101, c102, c103, c104],
    byCenter: {
      1: [c201, fixedC202, c203, c204, c205, c206],
      2: [c301, c303],
      3: [c302],
    },
  );
}

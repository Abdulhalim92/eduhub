import '../../core/error/api_error.dart';
import '../../core/grading/quiz_grader.dart';
import '../../core/grading/quiz_models.dart';
import '../../core/salary/salary_calc.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';

/// Демо-данные нескольких центров Душанбе для сценариев «Где я работаю», «Мои группы»,
/// «Зарплата» (история/прогноз) и «Мои курсы». Вынесено из MockEduRepository, чтобы не
/// раздувать монолит. Центр 1 (Сино Академия) дополняется; центры 2 и 3 создаются целиком.
class MockTeachingSeed {
  MockTeachingSeed(DateTime now) {
    _build(now);
  }

  final Map<int, List<TeacherGroup>> groups = {};
  final Map<int, List<BranchPoint>> branches = {};
  final Map<int, List<SalaryScheme>> schemes = {};

  /// Исторические начисления (старые — в конце списка; текущий месяц центра 1 не трогаем).
  final Map<int, List<SalaryAccrual>> accruals = {};
  final Map<int, List<RateCard>> rateCards = {};

  static const centerNames = {
    1: 'Сино Академия',
    2: 'Умед Плюс',
    3: 'Ориён Лингва',
  };

  void _build(DateTime now) {
    branches[2] = const [
      BranchPoint(
        name: 'Умед Плюс · Исмоили Сомони',
        address: 'ул. Исмоили Сомони, 40, Душанбе',
        lat: 38.5605,
        lng: 68.7790,
      ),
      BranchPoint(
        name: 'Умед Плюс · Фирдавси',
        address: 'ул. Фирдавси, 21, Душанбе',
        lat: 38.5712,
        lng: 68.7745,
      ),
    ];
    branches[3] = const [
      BranchPoint(
        name: 'Ориён Лингва · Шохмансур',
        address: 'пр. Рудаки, 137, Душанбе',
        lat: 38.5921,
        lng: 68.7803,
      ),
    ];

    groups[2] = const [
      TeacherGroup(
        id: 20,
        name: 'English B1 вечерняя',
        course: 'Английский язык',
        branch: 'Умед Плюс · Исмоили Сомони',
        days: [0, 2],
        startTime: '17:00',
        durationMin: 90,
        endTime: '18:30',
        scheduleLabel: 'Пн, Ср',
        membersCount: 3,
        capacity: 10,
        students: [
          GroupStudent(id: 131, name: 'Парвина Сафарова', coin: 40),
          GroupStudent(id: 132, name: 'Умеджон Бобоев', coin: 85),
          GroupStudent(id: 133, name: 'Ситора Холикова', coin: 60),
        ],
      ),
      TeacherGroup(
        id: 21,
        name: 'IELTS Starter',
        course: 'Подготовка к IELTS',
        branch: 'Умед Плюс · Фирдавси',
        days: [1, 3],
        startTime: '19:00',
        durationMin: 120,
        endTime: '21:00',
        scheduleLabel: 'Вт, Чт',
        membersCount: 2,
        capacity: 8,
        students: [
          GroupStudent(id: 134, name: 'Фирдавс Нуров', coin: 120),
          GroupStudent(id: 135, name: 'Мехрангез Азимова', coin: 95),
        ],
      ),
    ];
    groups[3] = const [
      TeacherGroup(
        id: 30,
        name: 'Русский язык 5–6 класс',
        course: 'Русский язык',
        branch: 'Ориён Лингва · Шохмансур',
        days: [0, 2, 4],
        startTime: '15:00',
        durationMin: 60,
        endTime: '16:00',
        scheduleLabel: 'Пн, Ср, Пт',
        membersCount: 3,
        capacity: 12,
        students: [
          GroupStudent(id: 136, name: 'Саид Мирзоев', coin: 30),
          GroupStudent(id: 137, name: 'Лайло Қодирова', coin: 70),
          GroupStudent(id: 138, name: 'Дониёр Раҳимов', coin: 55),
        ],
      ),
    ];

    schemes[2] = const [
      SalaryScheme(
          id: 11,
          teacherId: 1,
          groupId: 20,
          groupName: 'English B1 вечерняя',
          type: 'perhead',
          rateDirams: 2500,
          percent: 0,
          lessonPriceDirams: 0),
      SalaryScheme(
          id: 12,
          teacherId: 1,
          groupId: 21,
          groupName: 'IELTS Starter',
          type: 'fixed',
          rateDirams: 12000,
          percent: 0,
          lessonPriceDirams: 0),
    ];
    schemes[3] = const [
      SalaryScheme(
          id: 21,
          teacherId: 1,
          groupId: 30,
          groupName: 'Русский язык 5–6 класс',
          type: 'revshare',
          rateDirams: 0,
          percent: 35,
          lessonPriceDirams: 3500),
    ];

    rateCards[1] = const [
      RateCard(
        id: 1,
        centerId: 1,
        course: 'Python для подростков',
        terms: RateTerms(type: 'perhead', rateDirams: 2000),
      ),
      RateCard(
        id: 2,
        centerId: 1,
        course: 'Математика (подготовка к НЦТ)',
        terms: RateTerms(type: 'fixed', rateDirams: 8500),
        branchOverrides: {
          'Филиал Сино (82 мкр)': RateTerms(type: 'fixed', rateDirams: 7500),
        },
      ),
      RateCard(
        id: 3,
        centerId: 1,
        course: 'HTML / CSS / JS',
        terms: RateTerms(
            type: 'revshare', percent: 40, lessonPriceDirams: 4000),
      ),
    ];
    rateCards[2] = const [
      RateCard(
        id: 11,
        centerId: 2,
        course: 'Английский язык',
        terms: RateTerms(type: 'perhead', rateDirams: 2500),
      ),
      RateCard(
        id: 12,
        centerId: 2,
        course: 'Подготовка к IELTS',
        terms: RateTerms(type: 'fixed', rateDirams: 12000),
      ),
    ];
    rateCards[3] = const [
      RateCard(
        id: 21,
        centerId: 3,
        course: 'Русский язык',
        terms: RateTerms(
            type: 'revshare', percent: 35, lessonPriceDirams: 3500),
      ),
    ];

    _seedAccruals(now);
  }

  /// История за 5 прошлых месяцев по всем центрам и текущий месяц для центров 2 и 3.
  void _seedAccruals(DateTime now) {
    var id = 2000;
    const days = [3, 6, 10, 13, 17, 20, 24, 27];
    final byCenter = <int, List<_SeedGroup>>{
      1: const [
        _SeedGroup('Python Junior A2', 'Python для подростков',
            'Филиал Центр (Рудаки)', 5,
            RateTerms(type: 'perhead', rateDirams: 2000), 8),
        _SeedGroup('Алгебра 9-класс Профи', 'Математика (подготовка к НЦТ)',
            'Филиал Центр (Рудаки)', 3,
            RateTerms(type: 'fixed', rateDirams: 8500), 8),
        _SeedGroup('Web Frontend Start (Замена)', 'HTML / CSS / JS',
            'Филиал Сино (82 мкр)', 2,
            RateTerms(type: 'revshare', percent: 40, lessonPriceDirams: 4000), 4),
      ],
      2: const [
        _SeedGroup('English B1 вечерняя', 'Английский язык',
            'Умед Плюс · Исмоили Сомони', 3,
            RateTerms(type: 'perhead', rateDirams: 2500), 8),
        _SeedGroup('IELTS Starter', 'Подготовка к IELTS',
            'Умед Плюс · Фирдавси', 2,
            RateTerms(type: 'fixed', rateDirams: 12000), 8),
      ],
      3: const [
        _SeedGroup('Русский язык 5–6 класс', 'Русский язык',
            'Ориён Лингва · Шохмансур', 3,
            RateTerms(type: 'revshare', percent: 35, lessonPriceDirams: 3500), 12),
      ],
    };

    for (final entry in byCenter.entries) {
      final list = accruals.putIfAbsent(entry.key, () => []);
      for (var back = 0; back <= 5; back++) {
        if (back == 0 && entry.key == 1) continue;
        final month = DateTime(now.year, now.month - back, 1);
        for (final g in entry.value) {
          final n = g.lessonsPerMonth - (back % 2);
          for (var i = 0; i < n && i < days.length; i++) {
            final at = DateTime(month.year, month.month, days[i], 18);
            if (!at.isBefore(DateTime(now.year, now.month, now.day))) continue;
            final present = g.members - (i % 2);
            id++;
            list.add(SalaryAccrual(
              id: id,
              teacherId: 1,
              lessonId: 5000 + id,
              amountDirams: lessonAmountDirams(g.terms, present),
              schemeType: g.terms.type,
              detail: '${g.name} · ${g.course}',
              at: at,
              course: g.course,
              branch: g.branch,
              // Старше прошлого месяца — проведено; текущий — начислено;
              // каждое девятое — ожидает подтверждения (для демо фильтра).
              status: id % 9 == 0
                  ? SalaryAccrual.pendingStatus
                  : back >= 1
                      ? SalaryAccrual.postedStatus
                      : SalaryAccrual.accruedStatus,
            ));
          }
        }
      }
    }
  }
}

class _SeedGroup {
  const _SeedGroup(
      this.name, this.course, this.branch, this.members, this.terms, this.lessonsPerMonth);
  final String name;
  final String course;
  final String branch;
  final int members;
  final RateTerms terms;
  final int lessonsPerMonth;
}

/// Хранилище курсов, тестов и очереди ручной проверки для mock-режима.
class MockCourseStore {
  MockCourseStore(DateTime now, this._centerNames) {
    _seed(now);
  }

  final Map<int, String> _centerNames;
  int _nextCourseId = 10;
  int _nextTestId = 500;
  int _nextMaterialId = 700;
  int _nextSubmissionId = 900;

  final List<Course> _personal = [];
  final Map<int, List<Course>> _centerCourses = {};
  final List<QuizSubmission> _submissions = [];

  static const authorId = 1;
  static const authorName = 'Бахтиёр Саидов';

  void _seed(DateTime now) {
    const pythonTest = CourseTest(
      id: 400,
      courseId: 1,
      title: 'Основы Python: переменные и циклы',
      mode: GradingMode.mixed,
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
    _personal.add(Course(
      id: 1,
      title: 'Python: основы для подростков',
      description: 'Переменные, условия, циклы и первые проекты.',
      subject: 'Информатика',
      level: 'beginner',
      authorId: authorId,
      authorName: authorName,
      createdAt: now.subtract(const Duration(days: 40)),
      materials: [
        LessonMaterial(
          id: 601,
          groupId: 0,
          title: 'Конспект: циклы',
          kind: 'pdf',
          urlOrSize: '1.2 МБ',
          createdAt: now.subtract(const Duration(days: 30)),
        ),
        LessonMaterial(
          id: 602,
          groupId: 0,
          title: 'Видео: первая программа',
          kind: 'video',
          urlOrSize: 'https://example.org/video/python-first',
          createdAt: now.subtract(const Duration(days: 28)),
        ),
      ],
      tests: const [pythonTest],
    ));

    final mathCourse = Course(
      id: 2,
      title: 'Математика 9 класс: уравнения',
      description: 'Квадратные уравнения и системы, подготовка к НЦТ.',
      subject: 'Математика',
      level: 'intermediate',
      authorId: authorId,
      authorName: authorName,
      createdAt: now.subtract(const Duration(days: 25)),
    );
    final mathCopy = Course(
      id: 3,
      title: mathCourse.title,
      description: mathCourse.description,
      subject: mathCourse.subject,
      level: mathCourse.level,
      authorId: authorId,
      authorName: authorName,
      createdAt: now.subtract(const Duration(days: 20)),
      centerId: 1,
      centerName: _centerNames[1] ?? '',
      sourceCourseId: 2,
      transferStatus: TransferStatus.transferred,
    );
    _personal.add(mathCourse.copyWith(transfers: [
      CourseTransfer(
        centerId: 1,
        centerName: _centerNames[1] ?? '',
        status: TransferStatus.transferred,
        at: now.subtract(const Duration(days: 20)),
        centerCourseId: 3,
      ),
    ]));
    _centerCourses[1] = [
      mathCopy,
      Course(
        id: 4,
        title: 'Основы программирования (методкурс центра)',
        description: 'Единая программа для младших групп.',
        subject: 'Информатика',
        level: 'beginner',
        authorId: 99,
        authorName: 'Методический отдел',
        createdAt: now.subtract(const Duration(days: 90)),
        centerId: 1,
        centerName: _centerNames[1] ?? '',
      ),
    ];

    _submissions.addAll([
      QuizSubmission(
        id: 801,
        testId: 400,
        studentName: 'Алишер Рахимов',
        submittedAt: now.subtract(const Duration(hours: 20)),
        answers: const [
          QuizAnswer(selected: [1]),
          QuizAnswer(selected: [0, 1]),
          QuizAnswer(boolValue: true),
          QuizAnswer(text: ' Print '),
          QuizAnswer(
              text:
                  'for идёт по списку элементов, а while повторяется пока верно условие.'),
        ],
      ),
      QuizSubmission(
        id: 802,
        testId: 400,
        studentName: 'Мадина Сафарова',
        submittedAt: now.subtract(const Duration(hours: 5)),
        answers: const [
          QuizAnswer(selected: [1]),
          QuizAnswer(selected: [0, 2]),
          QuizAnswer(boolValue: true),
          QuizAnswer(text: 'echo'),
          QuizAnswer(text: 'while бесконечный, for конечный.'),
        ],
      ),
    ]);
  }

  /// Добавляет демо-курсы (см. mock_seed_courses.dart) после базовых.
  void seedExtraCourses(List<Course> courses) => _personal.addAll(courses);

  List<Course> myCourses() => List.unmodifiable(_personal);

  List<Course> centerCourses(int centerId) =>
      List.unmodifiable(_centerCourses[centerId] ?? const <Course>[]);

  Course _requirePersonal(int courseId) {
    final i = _personal.indexWhere((c) => c.id == courseId);
    if (i < 0) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Курс не найден');
    }
    return _personal[i];
  }

  Course create({
    required int teacherId,
    required String author,
    required String title,
    required String description,
    required String subject,
    required String level,
    required DateTime now,
  }) {
    final t = title.trim();
    if (t.runes.length < 3 || t.runes.length > 120) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Название курса — от 3 до 120 символов',
        fields: {'title': '3..120 символов'},
      );
    }
    final course = Course(
      id: ++_nextCourseId,
      title: t,
      description: description.trim(),
      subject: subject.trim(),
      level: level,
      authorId: teacherId,
      authorName: author,
      createdAt: now,
    );
    _personal.insert(0, course);
    return course;
  }

  LessonMaterial addMaterial({
    required int courseId,
    required String title,
    required String kind,
    required String urlOrSize,
    required DateTime now,
  }) {
    final course = _requirePersonal(courseId);
    if (title.trim().isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите название материала',
        fields: {'title': 'Обязательное поле'},
      );
    }
    final m = LessonMaterial(
      id: ++_nextMaterialId,
      groupId: 0,
      title: title.trim(),
      kind: kind,
      urlOrSize: urlOrSize.trim(),
      createdAt: now,
    );
    _replace(course.copyWith(materials: [m, ...course.materials]));
    return m;
  }

  CourseTest addTest({
    required int courseId,
    required String title,
    required GradingMode mode,
    required List<QuizQuestion> questions,
  }) {
    final course = _requirePersonal(courseId);
    if (title.trim().runes.length < 3) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Название теста — не короче 3 символов',
        fields: {'title': 'Минимум 3 символа'},
      );
    }
    final issues = validateQuiz(mode, questions);
    if (issues.isNotEmpty) {
      throw ApiException(
        code: 'VALIDATION',
        message: issues.first.message,
        fields: {'questions': issues.map((e) => e.message).join('; ')},
      );
    }
    final test = CourseTest(
      id: ++_nextTestId,
      courseId: courseId,
      title: title.trim(),
      mode: mode,
      questions: questions,
    );
    _replace(course.copyWith(tests: [test, ...course.tests]));
    return test;
  }

  void _replace(Course next) {
    final i = _personal.indexWhere((c) => c.id == next.id);
    _personal[i] = next;
  }

  /// Передача: копия курса (с материалами и тестами под новыми id) попадает в каталог центра,
  /// у преподавателя остаётся оригинал с записью о передаче. Дальнейшие правки оригинала в копию не идут.
  Course transfer({
    required int courseId,
    required int centerId,
    required Set<int> teacherCenterIds,
    required DateTime now,
  }) {
    final course = _requirePersonal(courseId);
    if (!teacherCenterIds.contains(centerId)) {
      throw const ApiException(
        code: 'FORBIDDEN',
        message: 'Вы не работаете в этом центре',
      );
    }
    if (course.transfers.any((t) => t.centerId == centerId)) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Курс уже передан в этот центр',
      );
    }
    final copyId = ++_nextCourseId;
    final copy = Course(
      id: copyId,
      title: course.title,
      description: course.description,
      subject: course.subject,
      level: course.level,
      authorId: course.authorId,
      authorName: course.authorName,
      createdAt: now,
      centerId: centerId,
      centerName: _centerNames[centerId] ?? '',
      sourceCourseId: course.id,
      transferStatus: TransferStatus.transferred,
      materials: [
        for (final m in course.materials)
          LessonMaterial(
            id: ++_nextMaterialId,
            groupId: 0,
            title: m.title,
            kind: m.kind,
            urlOrSize: m.urlOrSize,
            createdAt: m.createdAt,
          ),
      ],
      tests: [
        for (final t in course.tests)
          CourseTest(
            id: ++_nextTestId,
            courseId: copyId,
            title: t.title,
            mode: t.mode,
            questions: t.questions,
          ),
      ],
    );
    _centerCourses.putIfAbsent(centerId, () => []).insert(0, copy);
    final updated = course.copyWith(transfers: [
      ...course.transfers,
      CourseTransfer(
        centerId: centerId,
        centerName: _centerNames[centerId] ?? '',
        status: TransferStatus.transferred,
        at: now,
        centerCourseId: copyId,
      ),
    ]);
    _replace(updated);
    return updated;
  }

  CourseTest? findTestById(int testId) => _findTest(testId);

  CourseTest? _findTest(int testId) {
    for (final c in [..._personal, ..._centerCourses.values.expand((e) => e)]) {
      for (final t in c.tests) {
        if (t.id == testId) return t;
      }
    }
    return null;
  }

  String _courseTitleOfTest(int testId) {
    for (final c in [..._personal, ..._centerCourses.values.expand((e) => e)]) {
      if (c.tests.any((t) => t.id == testId)) return c.title;
    }
    return '';
  }

  QuizScore submit({
    required int testId,
    required String studentName,
    required List<QuizAnswer> answers,
    required DateTime now,
  }) {
    final test = _findTest(testId);
    if (test == null) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Тест не найден');
    }
    final sub = QuizSubmission(
      id: ++_nextSubmissionId,
      testId: testId,
      studentName: studentName,
      answers: answers,
      submittedAt: now,
    );
    _submissions.add(sub);
    return gradeAttempt(
        mode: test.mode, questions: test.questions, answers: answers);
  }

  ReviewItem _item(QuizSubmission s) {
    final test = _findTest(s.testId)!;
    return ReviewItem(
      submission: s,
      test: test,
      courseTitle: _courseTitleOfTest(s.testId),
      score: gradeAttempt(
        mode: test.mode,
        questions: test.questions,
        answers: s.answers,
        manualAwards: s.manualAwards,
      ),
    );
  }

  /// Попытки личных курсов преподавателя, где остались неоценённые ручные вопросы.
  List<ReviewItem> pendingReviews() {
    final ownTests = {
      for (final c in _personal)
        for (final t in c.tests) t.id,
    };
    return [
      for (final s in _submissions)
        if (ownTests.contains(s.testId) && _findTest(s.testId) != null)
          if (!_item(s).score.isFinal) _item(s),
    ]..sort((a, b) =>
        a.submission.submittedAt.compareTo(b.submission.submittedAt));
  }

  ReviewItem grade({
    required int submissionId,
    required int questionIndex,
    required int points,
  }) {
    final i = _submissions.indexWhere((s) => s.id == submissionId);
    if (i < 0) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Ответ не найден');
    }
    final test = _findTest(_submissions[i].testId)!;
    if (questionIndex < 0 || questionIndex >= test.questions.length) {
      throw const ApiException(code: 'VALIDATION', message: 'Нет такого вопроса');
    }
    final q = test.questions[questionIndex];
    if (!isManualQuestion(test.mode, q)) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Этот вопрос проверяется автоматически',
      );
    }
    if (points < 0 || points > q.points) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Оценка должна быть от 0 до ${q.points}',
        fields: {'points': '0..${q.points}'},
      );
    }
    _submissions[i] = _submissions[i].withAward(questionIndex, points);
    return _item(_submissions[i]);
  }
}

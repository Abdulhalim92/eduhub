import '../../core/error/api_error.dart';
import '../../core/grading/quiz_grader.dart';
import '../../core/grading/quiz_models.dart';
import '../../core/salary/salary_calc.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';
import 'mock_seed_courses.dart';

/// Демо-данные центров 2 и 3 («Умед Плюс», «Ориён Лингва») и хранилище курсов/тестов.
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
        name: 'Робототехника Arduino',
        course: 'Робототехника: Arduino',
        branch: 'Умед Плюс · Исмоили Сомони',
        days: [0, 2],
        startTime: '15:00',
        durationMin: 90,
        endTime: '16:30',
        scheduleLabel: 'Пн, Ср',
        membersCount: 7,
        capacity: 10,
        courseId: 301,
        students: [
          GroupStudent(id: 131, name: 'Бобур Саидов', coin: 40),
          GroupStudent(id: 132, name: 'Мадина Назарова', coin: 85),
          GroupStudent(id: 133, name: 'Шерзод Комилов', coin: 60),
          GroupStudent(id: 141, name: 'Лола Олимова', coin: 55),
          GroupStudent(id: 142, name: 'Рустам Шарипов', coin: 70),
          GroupStudent(id: 143, name: 'Нилуфар Каримова', coin: 90),
          GroupStudent(id: 144, name: 'Фирдавс Ашуров', coin: 45),
        ],
      ),
      TeacherGroup(
        id: 21,
        name: 'Python Kids',
        course: 'Python для начинающих',
        branch: 'Умед Плюс · Фирдавси',
        days: [1, 3],
        startTime: '17:00',
        durationMin: 90,
        endTime: '18:30',
        scheduleLabel: 'Вт, Чт',
        membersCount: 6,
        capacity: 10,
        courseId: null,
        students: [
          GroupStudent(id: 134, name: 'Амир Холиков', coin: 120),
          GroupStudent(id: 135, name: 'Ситора Усмонова', coin: 95),
          GroupStudent(id: 145, name: 'Дониёр Бобоев', coin: 80),
          GroupStudent(id: 146, name: 'Зарнигор Сафарова', coin: 65),
          GroupStudent(id: 147, name: 'Умед Рахимов', coin: 50),
          GroupStudent(id: 148, name: 'Гулноза Назарова', coin: 75),
        ],
      ),
    ];
    groups[3] = const [
      TeacherGroup(
        id: 30,
        name: 'English A1–A2',
        course: 'Английский язык: A1–A2',
        branch: 'Ориён Лингва · Шохмансур',
        days: [0, 2, 4],
        startTime: '13:00',
        durationMin: 90,
        endTime: '14:30',
        scheduleLabel: 'Пн, Ср, Пт',
        membersCount: 9,
        capacity: 12,
        courseId: 302,
        students: [
          GroupStudent(id: 136, name: 'Азиза Саидова', coin: 30),
          GroupStudent(id: 137, name: 'Бехруз Назаров', coin: 70),
          GroupStudent(id: 138, name: 'Дильшод Комилов', coin: 55),
          GroupStudent(id: 151, name: 'Елена Олимова', coin: 80),
          GroupStudent(id: 152, name: 'Искандар Шарипов', coin: 45),
          GroupStudent(id: 153, name: 'Камол Каримов', coin: 90),
          GroupStudent(id: 154, name: 'Лейла Ашурова', coin: 60),
          GroupStudent(id: 155, name: 'Мансур Сафаров', coin: 35),
          GroupStudent(id: 156, name: 'Нодира Рахимова', coin: 110),
        ],
      ),
      TeacherGroup(
        id: 31,
        name: 'English B1 (Замена)',
        course: 'Английский язык B1',
        branch: 'Ориён Лингва · Худжанд',
        days: [1, 3],
        startTime: '16:30',
        durationMin: 90,
        endTime: '18:00',
        scheduleLabel: 'Вт, Чт',
        membersCount: 5,
        capacity: 10,
        isSubstitution: true,
        courseId: null,
        students: [
          GroupStudent(id: 157, name: 'Олим Бобоев', coin: 40),
          GroupStudent(id: 158, name: 'Парвина Холикова', coin: 55),
          GroupStudent(id: 159, name: 'Рустам Усмонов', coin: 70),
          GroupStudent(id: 160, name: 'Сабина Назарова', coin: 65),
          GroupStudent(id: 161, name: 'Тимур Комилов', coin: 50),
        ],
      ),
    ];

    schemes[2] = const [
      SalaryScheme(
        id: 11,
        teacherId: 1,
        groupId: 20,
        groupName: 'Робототехника Arduino',
        type: 'perhead',
        rateDirams: 2500,
        percent: 0,
        lessonPriceDirams: 0,
      ),
      SalaryScheme(
        id: 12,
        teacherId: 1,
        groupId: 21,
        groupName: 'Python Kids',
        type: 'fixed',
        rateDirams: 12000,
        percent: 0,
        lessonPriceDirams: 0,
      ),
    ];
    schemes[3] = const [
      SalaryScheme(
        id: 21,
        teacherId: 1,
        groupId: 30,
        groupName: 'English A1–A2',
        type: 'revshare',
        rateDirams: 0,
        percent: 35,
        lessonPriceDirams: 3500,
      ),
      SalaryScheme(
        id: 22,
        teacherId: 1,
        groupId: 31,
        groupName: 'English B1 (Замена)',
        type: 'perhead',
        rateDirams: 2600,
        percent: 0,
        lessonPriceDirams: 0,
      ),
    ];

    rateCards[1] = const [
      RateCard(
        id: 1,
        centerId: 1,
        course: 'Python: от переменных до функций',
        terms: RateTerms(type: 'perhead', rateDirams: 2000),
      ),
      RateCard(
        id: 2,
        centerId: 1,
        course: 'Математика 9 класс: уравнения',
        terms: RateTerms(type: 'fixed', rateDirams: 8500),
        branchOverrides: {
          'Филиал Сино (82 мкр)': RateTerms(type: 'fixed', rateDirams: 7500),
        },
      ),
      RateCard(
        id: 3,
        centerId: 1,
        course: 'Веб-разработка: HTML, CSS и JavaScript',
        terms: RateTerms(
          type: 'revshare',
          percent: 40,
          lessonPriceDirams: 4000,
        ),
      ),
    ];
    rateCards[2] = const [
      RateCard(
        id: 11,
        centerId: 2,
        course: 'Робототехника: Arduino',
        terms: RateTerms(type: 'perhead', rateDirams: 2500),
      ),
      RateCard(
        id: 12,
        centerId: 2,
        course: 'Python для начинающих',
        terms: RateTerms(type: 'fixed', rateDirams: 12000),
      ),
    ];
    rateCards[3] = const [
      RateCard(
        id: 21,
        centerId: 3,
        course: 'Английский язык: A1–A2',
        terms: RateTerms(
          type: 'revshare',
          percent: 35,
          lessonPriceDirams: 3500,
        ),
      ),
      RateCard(
        id: 22,
        centerId: 3,
        course: 'Английский язык B1',
        terms: RateTerms(type: 'perhead', rateDirams: 2600),
      ),
    ];

    _seedAccruals(now);
  }

  void _seedAccruals(DateTime now) {
    var id = 2000;
    const days = [3, 6, 10, 13, 17, 20, 24, 27];
    final byCenter = <int, List<_SeedGroup>>{
      1: const [
        _SeedGroup('Python Junior A2', 'Python: от переменных до функций',
            'Филиал Центр (Рудаки)', 8, RateTerms(type: 'perhead', rateDirams: 2000), 8),
        _SeedGroup('Алгебра 9-класс Профи', 'Математика 9 класс: уравнения',
            'Филиал Центр (Рудаки)', 6, RateTerms(type: 'fixed', rateDirams: 8500), 8),
        _SeedGroup('Web Frontend Start (Замена)', 'Веб-разработка: HTML, CSS и JavaScript',
            'Филиал Сино (82 мкр)', 5, RateTerms(type: 'revshare', percent: 40, lessonPriceDirams: 4000), 4),
      ],
      2: const [
        _SeedGroup('Робототехника Arduino', 'Робототехника: Arduino',
            'Умед Плюс · Исмоили Сомони', 7, RateTerms(type: 'perhead', rateDirams: 2500), 8),
        _SeedGroup('Python Kids', 'Python для начинающих',
            'Умед Плюс · Фирдавси', 6, RateTerms(type: 'fixed', rateDirams: 12000), 8),
      ],
      3: const [
        _SeedGroup('English A1–A2', 'Английский язык: A1–A2',
            'Ориён Лингва · Шохмансур', 9, RateTerms(type: 'revshare', percent: 35, lessonPriceDirams: 3500), 12),
        _SeedGroup('English B1 (Замена)', 'Английский язык B1',
            'Ориён Лингва · Худжанд', 5, RateTerms(type: 'perhead', rateDirams: 2600), 6),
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
  const _SeedGroup(this.name, this.course, this.branch, this.members,
      this.terms, this.lessonsPerMonth);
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
  int _nextCourseId = 400;
  int _nextTestId = 5000;
  int _nextMaterialId = 700;
  int _nextSubmissionId = 900;

  final List<Course> _personal = [];
  final Map<int, List<Course>> _centerCourses = {};
  final List<QuizSubmission> _submissions = [];

  static const authorId = 1;
  static const authorName = 'Бахтиёр Саидов';

  void _seed(DateTime now) {
    final seed = buildPrototypeCoursesSeed(
      now,
      _centerNames,
      authorId: authorId,
      authorName: authorName,
    );
    _personal.addAll(seed.personal);
    for (final e in seed.byCenter.entries) {
      _centerCourses[e.key] = List<Course>.from(e.value);
    }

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
                'for идёт по списку элементов, а while повторяется пока верно условие.',
          ),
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

  void seedExtraCourses(List<Course> courses) => _personal.addAll(courses);

  List<Course> myCourses() => List.unmodifiable(_personal);

  List<Course> centerCourses(int centerId) =>
      List.unmodifiable(_centerCourses[centerId] ?? const <Course>[]);

  Course? courseById(int courseId) {
    for (final c in _personal) {
      if (c.id == courseId) return c;
    }
    for (final list in _centerCourses.values) {
      for (final c in list) {
        if (c.id == courseId) return c;
      }
    }
    return null;
  }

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
      description: description.trim().isEmpty
          ? 'Описание пока не добавлено.'
          : description.trim(),
      subject: subject.trim().isEmpty ? 'Без предмета' : subject.trim(),
      level: level,
      authorId: teacherId,
      authorName: author,
      createdAt: now,
      coverKey: _coverForSubject(subject),
      recentOrder: -(_nextCourseId - 400),
    );
    _personal.insert(0, course);
    return course;
  }

  static String _coverForSubject(String subject) {
    final lower = subject.toLowerCase();
    if (lower.contains('python') || lower.contains('информ')) return 'python';
    if (lower.contains('мат')) return 'math';
    if (lower.contains('англ') || lower.contains('english')) return 'english';
    if (lower.contains('шахмат') || lower.contains('робот')) return 'chess';
    return 'classroom';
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
      bankCount: questions.length,
      selectionMode: QuizSelectionMode.fixed,
      questionCount: questions.length,
    );
    _replace(course.copyWith(tests: [test, ...course.tests]));
    return test;
  }

  CourseSection addSection({
    required int courseId,
    required String title,
  }) {
    final course = _requirePersonal(courseId);
    final t = title.trim();
    if (t.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите название раздела',
        fields: {'title': 'Обязательное поле'},
      );
    }
    final sec = CourseSection(
      id: 'sec-$courseId-${course.sections.length + 1}-${DateTime.now().microsecondsSinceEpoch}',
      title: t,
      lessons: const [],
    );
    _replace(course.copyWith(sections: [...course.sections, sec]));
    return sec;
  }

  CourseLesson addLesson({
    required int courseId,
    required String sectionId,
    required String title,
    String dur = '45 мин',
  }) {
    final course = _requirePersonal(courseId);
    final t = title.trim();
    if (t.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите название урока',
        fields: {'title': 'Обязательное поле'},
      );
    }
    var maxNum = 0;
    for (final s in course.sections) {
      for (final l in s.lessons) {
        final m = RegExp(r'-(\d+)$').firstMatch(l.id);
        if (m != null) {
          final n = int.tryParse(m.group(1)!) ?? 0;
          if (n > maxNum) maxNum = n;
        }
      }
    }
    final lesson = CourseLesson(
      id: '$courseId-${maxNum + 1}',
      title: t,
      dur: dur,
    );
    var found = false;
    final nextSections = [
      for (final s in course.sections)
        if (s.id == sectionId)
          (() {
            found = true;
            return s.copyWith(lessons: [...s.lessons, lesson]);
          })()
        else
          s,
    ];
    if (!found) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Раздел не найден');
    }
    _replace(course.copyWith(sections: nextSections));
    return lesson;
  }

  CourseLessonItem addLessonItem({
    required int courseId,
    required String sectionId,
    required String lessonId,
    required MaterialUiType uiType,
    required String title,
    String meta = '',
    int? quizId,
  }) {
    final course = _requirePersonal(courseId);
    final t = title.trim();
    if (t.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите название',
        fields: {'title': 'Обязательное поле'},
      );
    }
    var effectiveQuizId = quizId;
    var nextTests = List<CourseTest>.from(course.tests);
    if (uiType == MaterialUiType.quiz && effectiveQuizId == null) {
      effectiveQuizId = ++_nextTestId;
      nextTests.add(CourseTest(
        id: effectiveQuizId,
        courseId: courseId,
        title: t,
        mode: GradingMode.auto,
        bankCount: 20,
        selectionMode: QuizSelectionMode.fixed,
        questionCount: 10,
        questions: const [
          QuizQuestion(
            type: QuizQuestionType.single,
            text: 'Контрольный вопрос по теме урока',
            options: ['Вариант A', 'Вариант B', 'Вариант C'],
            correctIndexes: [0],
          ),
        ],
      ));
    }

    final item = CourseLessonItem(
      id: '$lessonId-${DateTime.now().microsecondsSinceEpoch}',
      uiType: uiType,
      title: t,
      meta: meta.isEmpty ? _defaultMetaForType(uiType) : meta,
      quizId: effectiveQuizId,
    );

    var found = false;
    final nextSections = [
      for (final s in course.sections)
        if (s.id == sectionId)
          s.copyWith(lessons: [
            for (final l in s.lessons)
              if (l.id == lessonId)
                (() {
                  found = true;
                  return l.copyWith(items: [...l.items, item]);
                })()
              else
                l,
          ])
        else
          s,
    ];
    if (!found) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Урок не найден');
    }
    _replace(course.copyWith(sections: nextSections, tests: nextTests));
    return item;
  }

  static String _defaultMetaForType(MaterialUiType type) => switch (type) {
        MaterialUiType.note => 'Конспект',
        MaterialUiType.video => 'Видео · 10 мин',
        MaterialUiType.homework => 'Домашнее задание',
        MaterialUiType.quiz => 'Итоговый тест',
        MaterialUiType.practice => 'Практика на уроке',
        MaterialUiType.pdf => 'PDF · 1,0 МБ',
        MaterialUiType.slides => 'Презентация · 10 слайдов',
        MaterialUiType.audio => 'Аудио · 4 мин',
        MaterialUiType.link => 'Ссылка',
      };

  CourseTest updateTestMode({
    required int courseId,
    required int testId,
    required QuizSelectionMode selectionMode,
    int? questionCount,
  }) {
    final c = courseById(courseId);
    if (c == null) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Курс не найден');
    }
    CourseTest? updatedTest;
    final nextTests = [
      for (final t in c.tests)
        if (t.id == testId)
          updatedTest = t.copyWith(
            selectionMode: selectionMode,
            questionCount: questionCount ?? t.questionCount,
          )
        else
          t,
    ];
    if (updatedTest == null) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Тест не найден');
    }
    if (c.isPersonal) {
      _replace(c.copyWith(tests: nextTests));
    } else if (c.centerId != null) {
      final list = _centerCourses[c.centerId!];
      if (list != null) {
        final idx = list.indexWhere((x) => x.id == courseId);
        if (idx >= 0) list[idx] = c.copyWith(tests: nextTests);
      }
      if (c.isMineInCenter && c.sourceCourseId != null) {
        final origIdx = _personal.indexWhere((x) => x.id == c.sourceCourseId);
        if (origIdx >= 0) {
          _personal[origIdx] = _personal[origIdx].copyWith(tests: nextTests);
        }
      }
    }
    return updatedTest;
  }

  Course setArchived({
    required int courseId,
    required bool archived,
  }) {
    final course = _requirePersonal(courseId);
    final updated = course.copyWith(archived: archived);
    _replace(updated);
    return updated;
  }

  void _replace(Course next) {
    final i = _personal.indexWhere((c) => c.id == next.id);
    if (i >= 0) _personal[i] = next;
    // Синхронизируем «мои копии» этого курса в каталогах центров (как в прототипе).
    for (final list in _centerCourses.values) {
      for (var k = 0; k < list.length; k++) {
        final copy = list[k];
        if (copy.isMineInCenter && copy.sourceCourseId == next.id) {
          list[k] = copy.copyWith(
            sections: next.sections,
            tests: next.tests,
            tags: next.tags,
          );
        }
      }
    }
  }

  /// Передача: копия курса попадает в каталог центра,
  /// у преподавателя остаётся оригинал с записью о передаче.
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
      coverKey: course.coverKey,
      tags: List<String>.from(course.tags),
      sections: course.sections,
      allowed: true,
      isMineInCenter: true,
      recentOrder: course.recentOrder,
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
      tests: course.tests,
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
      mode: test.mode,
      questions: test.questions,
      answers: answers,
    );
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

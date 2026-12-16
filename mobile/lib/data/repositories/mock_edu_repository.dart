import '../../core/error/api_error.dart';
import '../../core/grading/quiz_models.dart';
import '../../core/money/dirams.dart';
import '../../core/salary/accrual_query.dart';
import '../../core/salary/salary_calc.dart';
import '../models/auth_models.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';
import '../models/material_content_models.dart';
import '../models/material_models.dart';
import '../models/role_models.dart';
import '../models/salary_models.dart';
import '../models/salary_statement_models.dart';
import '../models/teacher_chat_models.dart';
import 'edu_repository.dart';
import 'mock_payment_api.dart';
import 'mock_payment_store.dart';
import 'mock_material_content_store.dart';
import 'mock_seed_adjustments.dart';
import 'mock_seed_family.dart';
import 'mock_seed_groups.dart';
import 'mock_seed_lessons.dart';
import 'mock_seed_salary.dart';
import 'mock_seed_tests.dart';
import 'mock_seed_teacher_chats.dart';
import 'mock_material_data.dart';
import 'mock_teaching_data.dart';

/// Автономный stateful mock-репозиторий для работы без бэкенда.
/// Точно воспроизводит бизнес-правила спеки:
/// - BR-025 (блокировка после 5 неверных OTP);
/// - BR-035 / BR-040 (мульти-членство и выбор роли);
/// - LRN-TCH-010 (гео-чек-ин в радиусе 100 м по Haversine);
/// - LRN-TCH-020 (отметка посещаемости, оценки 5/100, перевод в «Проведён»);
/// - LRN-TCH-040 / BR-011 / BR-030 (бюджет баллов, причина >= 5 символов, без телефонов/долгов);
/// - CTR-PAY-010 (автоначисление зарплаты fixed/perhead/revshare в целых дирамах).
class MockEduRepository with MockPaymentApi implements EduRepository {
  MockEduRepository() {
    _seedInitialData();
    _seedTeaching();
  }

  // Приём оплаты и сверка: см. mock_payment_store.dart и mock_payment_api.dart.
  @override
  late final MockPaymentStore paymentStore = MockPaymentStore(
    host: CallbackPaymentHost(
      coins: (childId) {
        for (final c in _parentChildren) {
          if (c.id == childId) return c.coins;
        }
        return 0;
      },
      spend: _spendChildCoins,
      notify: (role, title, body) {
        _nextNotifId++;
        _notificationsByRole[role] = [
          AppNotification(
            id: _nextNotifId,
            title: title,
            body: body,
            kind: 'payment',
            createdAt: DateTime.now(),
          ),
          ...?_notificationsByRole[role],
        ];
      },
    ),
  );

  @override
  List<ParentChildSummary> get paymentChildren => _parentChildren;

  @override
  int centerOfChild(ParentChildSummary child) {
    final name = _centerNameOfChild(child.id);
    return name == 'Умед Плюс' ? 2 : (name == 'Ориён Лингва' ? 3 : 1);
  }

  void _spendChildCoins(int childId, int points) {
    final i = _parentChildren.indexWhere((c) => c.id == childId);
    if (i < 0) return;
    final c = _parentChildren[i];
    _parentChildren[i] = ParentChildSummary(
      id: c.id,
      name: c.name,
      groupName: c.groupName,
      branchName: c.branchName,
      coins: (c.coins - points).clamp(0, 1 << 30),
      attendancePct: c.attendancePct,
      lessonsLeft: c.lessonsLeft,
      lastStatus: c.lastStatus,
      recentGrades: c.recentGrades,
      age: c.age,
      isShadowProfile: c.isShadowProfile,
    );
  }

  // Демо нескольких центров преподавателя и курсы: см. mock_teaching_data.dart.
  late final MockTeachingSeed _teachingSeed;
  late final MockCourseStore _courses;
  late final MockMaterialStore _materials;
  late final MockMaterialContentStore _materialContent;

  void _seedTeaching() {
    final now = DateTime.now();
    _teachingSeed = MockTeachingSeed(now);
    _branchesByCenter.addAll({
      for (final e in _teachingSeed.branches.entries)
        if (!_branchesByCenter.containsKey(e.key)) e.key: e.value,
    });
    for (final e in _teachingSeed.groups.entries) {
      _groupsByCenter.putIfAbsent(e.key, () => e.value);
      for (final g in e.value) {
        for (final st in g.students) {
          _studentCoins[st.id] = st.coin;
        }
      }
    }
    for (final e in _teachingSeed.schemes.entries) {
      _schemesByCenter.putIfAbsent(e.key, () => e.value);
    }
    for (final e in _teachingSeed.accruals.entries) {
      _accrualsByCenter.putIfAbsent(e.key, () => []).addAll(e.value);
    }
    _seedExtendedGroups(now);
    _courses = MockCourseStore(now, MockTeachingSeed.centerNames);
    _materials = MockMaterialStore(groups: () => _groupsByCenter);
    _materialContent = MockMaterialContentStore(_materials);
    _seedInvitationCenterData(now);
  }

  /// Расширенные демо-данные трёх центров (группы, история занятий, начисления, дети,
  /// уведомления). Генераторы лежат в mock_seed_*.dart; случайности нет.
  SeedLessons _seedExtendedGroups(DateTime now) {
    final seed = SeedGroups(_groupsByCenter);
    _groupsByCenter.addAll(seed.byCenter);
    for (final list in seed.byCenter.values) {
      for (final g in list) {
        for (final st in g.students) {
          _studentCoins.putIfAbsent(st.id, () => st.coin);
        }
      }
    }
    for (final e in seedExtraBranches.entries) {
      _branchesByCenter[e.key] = [...?_branchesByCenter[e.key], ...e.value];
    }
    for (final e in seed.newSchemes(_schemesByCenter).entries) {
      _append(_schemesByCenter, e.key, e.value);
    }
    for (final e in buildSeedRateCards(_teachingSeed.rateCards).entries) {
      _append(_teachingSeed.rateCards, e.key, e.value);
    }
    final all = [for (final l in _groupsByCenter.values) ...l];
    final lessons = SeedLessons(now, all, _lessonKeyToId.keys.toSet());
    _lessonsById.addAll(lessons.lessonsById);
    _lessonKeyToId.addAll(lessons.keyToId);
    _attendanceByLesson.addAll(lessons.attendance);
    for (final e in lessons.pointTx.entries) {
      _append(_pointTxByGroup, e.key, e.value);
    }
    for (final e in lessons.budgets.entries) {
      _budgetsByGroup.putIfAbsent(e.key, () => e.value);
    }
    for (final e in buildSeedAccruals(now, _groupsByCenter).entries) {
      _append(_accrualsByCenter, e.key, e.value);
    }
    for (final e in buildSeedGroupTests(seedSubjectQuestions()).entries) {
      _append(_testsByCenter, e.key, e.value);
    }
    final family = SeedFamily(now, _groupsByCenter, lessons);
    _parentChildren.addAll(family.children);
    _childAttendance.addAll(family.attendance);
    _childSchedules.addAll(family.schedules);
    _parentInvoices.addAll(family.invoices);
    for (final e in family.notifications.entries) {
      _append(_notificationsByRole, e.key, e.value);
    }
    _studentPointHistory.addAll(family.studentPointHistory);
    return lessons;
  }

  static String _fmtYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Центр ребёнка по названию его филиала (для квитанции).
  String _centerNameOfChild(int childId) {
    for (final c in _parentChildren) {
      if (c.id != childId) continue;
      if (c.branchName.startsWith('Умед')) return 'Умед Плюс';
      if (c.branchName.startsWith('Ориён')) return 'Ориён Лингва';
    }
    return 'Сино Академия';
  }

  /// Дописывает в список карты, не меняя исходный (он может быть константным).
  void _append<K, V>(Map<K, List<V>> map, K key, List<V> items) =>
      map[key] = [...?map[key], ...items];

  static const String demoPhone = '+992905550101';
  static const String demoOtp = '1234';

  int _otpAttempts = 0;
  DateTime? _otpLockedUntil;

  int _nextLessonId = 220;
  int _nextTestId = 30;
  int _nextMaterialId = 70;
  int _nextAccrualId = 500;
  int _nextTxId = 900;
  int _nextChildId = 120;
  int _nextLeadId = 300;
  int _nextReceiptId = 800;
  int _nextStoryId = 40;
  int _nextIncidentId = 60;
  int _nextChatId = 100;
  int _nextNotifId = 800;
  int _studentBonusCoins = 0;
  int _studentRedeemedCoins = 0;
  String _demoPassword = 'Pass1234';

  final List<Membership> _memberships = [
    const Membership(
      tenantId: 1,
      tenantName: 'Сино Академия',
      role: 'teacher',
      branchId: 11,
    ),
    const Membership(
      tenantId: 1,
      tenantName: 'Сино Академия',
      role: 'center_admin',
      branchId: 11,
    ),
    const Membership(
      tenantId: 2,
      tenantName: 'Умед Плюс',
      role: 'teacher',
      branchId: 21,
    ),
    const Membership(
      tenantId: 3,
      tenantName: 'Ориён Лингва',
      role: 'teacher',
      branchId: 31,
    ),
    const Membership(
      tenantId: 2,
      tenantName: 'Умед Плюс',
      role: 'parent',
      branchId: 21,
    ),
    const Membership(
      tenantId: 3,
      tenantName: 'Ориён Лингва',
      role: 'student',
      branchId: 31,
    ),
  ];

  final List<StaffInvitation> _staffInvitations = [];

  final Map<int, List<BranchPoint>> _branchesByCenter = {
    1: const [
      BranchPoint(
        name: 'Филиал Центр (Рудаки)',
        address: 'пр. Рудаки, 82, Душанбе',
        lat: 38.5762,
        lng: 68.7864,
      ),
      BranchPoint(
        name: 'Филиал Сино (82 мкр)',
        address: 'ул. Б. Гафурова, 15, Душанбе',
        lat: 38.5629,
        lng: 68.7421,
      ),
    ],
  };

  final Map<int, List<TeacherGroup>> _groupsByCenter = {};
  final Map<int, LessonDto> _lessonsById = {};
  final Map<String, int> _lessonKeyToId = {}; // '$groupId|$date'
  final Map<int, List<AttendanceEntry>> _attendanceByLesson = {};
  final Map<int, PointBudget> _budgetsByGroup = {};
  final Map<int, List<PointTransaction>> _pointTxByGroup = {};
  final Map<int, int> _studentCoins = {};
  final Map<int, List<LessonMaterial>> _materialsByGroup = {};
  final Map<int, List<TeacherTest>> _testsByCenter = {};
  final Map<int, List<SalaryScheme>> _schemesByCenter = {};
  final Map<int, List<SalaryAccrual>> _accrualsByCenter = {};
  final Map<String, List<AppNotification>> _notificationsByRole = {};
  final List<ParentInvoice> _parentInvoices = [];
  final List<PaymentReceipt> _parentReceipts = [];
  final List<SalaryPayout> _payouts = [];
  bool _payoutsSeeded = false;
  int _nextPayoutId = 900;
  final List<ParentRating> _parentRatings = [];
  final List<ParentChildSummary> _parentChildren = [];
  final Map<int, List<AttendanceRecordItem>> _childAttendance = {};
  final Map<int, List<ScheduleEventItem>> _childSchedules = {};
  final List<ScheduleEventItem> _studentSchedule = [];
  final List<PointHistoryItem> _studentPointHistory = [];
  final List<StudentGradeItem> _studentRecentGrades = [];
  final List<RewardItem> _rewards = [];
  final List<AchievementBadge> _badges = [];
  final List<CatalogBranch> _catalogBranches = [];
  final List<TrialLead> _trialLeads = [];
  final Map<String, List<LessonNpsPending>> _pendingNpsByRole = {};
  final List<UserDeviceSession> _deviceSessions = [];
  final List<ClassStoryPost> _classStories = [];
  final List<HomeworkItem> _homeworks = [];
  final List<CenterIncident> _centerIncidents = [];
  final List<CenterChatMessage> _centerChats = [];
  final Set<String> _syncedIncidentKeys = {};

  void _seedInitialData() {
    final now = DateTime.now();
    String fmtDate(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final today = fmtDate(now);
    final yesterday = fmtDate(now.subtract(const Duration(days: 1)));

    const studentsG1 = [
      GroupStudent(id: 101, name: 'Алишер Рахимов', coin: 180),
      GroupStudent(id: 102, name: 'Мадина Сафарова', coin: 240),
      GroupStudent(id: 103, name: 'Фаррух Каримов', coin: 95),
      GroupStudent(id: 104, name: 'Зарина Назарова', coin: 310),
      GroupStudent(id: 105, name: 'Сиёвуш Давлатов', coin: 60),
      GroupStudent(id: 111, name: 'Тимур Сафаров', coin: 145),
      GroupStudent(id: 112, name: 'Шабнам Рахимова', coin: 220),
      GroupStudent(id: 113, name: 'Наргис Каримова', coin: 170),
    ];
    const studentsG2 = [
      GroupStudent(id: 106, name: 'Мадина Рахимова', coin: 140),
      GroupStudent(id: 107, name: 'Бехруз Шарипов', coin: 210),
      GroupStudent(id: 108, name: 'Самина Мирзоева', coin: 115),
      GroupStudent(id: 114, name: 'Далер Назаров', coin: 165),
      GroupStudent(id: 115, name: 'Мавлуда Саидова', coin: 195),
      GroupStudent(id: 116, name: 'Ильхом Рахимов', coin: 130),
    ];
    const studentsG3 = [
      GroupStudent(id: 109, name: 'Рустам Холов', coin: 75),
      GroupStudent(id: 110, name: 'Дилноза Одинаева', coin: 190),
      GroupStudent(id: 117, name: 'Искандар Бобоев', coin: 120),
      GroupStudent(id: 118, name: 'Нигина Ашурова', coin: 205),
      GroupStudent(id: 119, name: 'Азиз Каримов', coin: 155),
    ];

    for (final s in [...studentsG1, ...studentsG2, ...studentsG3]) {
      _studentCoins[s.id] = s.coin;
    }

    _groupsByCenter[1] = [
      const TeacherGroup(
        id: 10,
        name: 'Python Junior A2',
        course: 'Python: от переменных до функций',
        branch: 'Филиал Центр (Рудаки)',
        days: [0, 2, 4],
        startTime: '14:00',
        durationMin: 90,
        endTime: '15:30',
        scheduleLabel: 'Пн, Ср, Пт',
        membersCount: 8,
        capacity: 12,
        gradeScale: 5,
        students: studentsG1,
        courseId: 101,
      ),
      const TeacherGroup(
        id: 11,
        name: 'Алгебра 9-класс Профи',
        course: 'Математика 9 класс: уравнения',
        branch: 'Филиал Центр (Рудаки)',
        days: [1, 3, 5],
        startTime: '16:30',
        durationMin: 90,
        endTime: '18:00',
        scheduleLabel: 'Вт, Чт, Сб',
        membersCount: 6,
        capacity: 10,
        gradeScale: 100,
        students: studentsG2,
        courseId: 102,
      ),
      const TeacherGroup(
        id: 12,
        name: 'Web Frontend Start (Замена)',
        course: 'Веб-разработка: HTML, CSS и JavaScript',
        branch: 'Филиал Сино (82 мкр)',
        days: [0, 3],
        startTime: '18:30',
        durationMin: 90,
        endTime: '20:00',
        scheduleLabel: 'Пн, Чт',
        membersCount: 5,
        capacity: 8,
        isSubstitution: true,
        gradeScale: 5,
        students: studentsG3,
        courseId: 206,
      ),
    ];

    _budgetsByGroup[10] = const PointBudget(
      groupId: 10,
      period: 'week',
      amount: 500,
      spent: 120,
      remaining: 380,
    );
    _budgetsByGroup[11] = const PointBudget(
      groupId: 11,
      period: 'month',
      amount: 1200,
      spent: 350,
      remaining: 850,
    );
    _budgetsByGroup[12] = const PointBudget(
      groupId: 12,
      period: 'week',
      amount: 200,
      spent: 0,
      remaining: 200,
    );

    // Заранее проведённый вчерашний урок + начисление
    final prevLesson = LessonDto(
      id: 199,
      groupId: 10,
      teacherId: 1,
      date: yesterday,
      startTime: '14:00',
      durationMin: 90,
      status: 'conducted',
      adHoc: false,
      conductedAt: now.subtract(const Duration(days: 1)),
      topic: 'Циклы while и for, вложенные условия',
      homework: 'Решить задачи №12–16 в задачнике, пройти мини-тест',
    );
    _lessonsById[199] = prevLesson;
    _lessonKeyToId['10|$yesterday'] = 199;
    _attendanceByLesson[199] = [
      const AttendanceEntry(
        studentId: 101,
        name: 'Алишер Рахимов',
        status: AttendanceStatus.present,
        grade: 5,
        tags: 'Отличная работа',
      ),
      const AttendanceEntry(
        studentId: 102,
        name: 'Мадина Сафарова',
        status: AttendanceStatus.late,
        lateMin: 10,
        grade: 4,
        tags: 'Сдал ДЗ',
      ),
      const AttendanceEntry(
        studentId: 103,
        name: 'Фаррух Каримов',
        status: AttendanceStatus.present,
        grade: 5,
      ),
      const AttendanceEntry(
        studentId: 104,
        name: 'Зарина Назарова',
        status: AttendanceStatus.excused,
        tags: 'Олимпиада',
      ),
      const AttendanceEntry(
        studentId: 105,
        name: 'Сиёвуш Давлатов',
        status: AttendanceStatus.absent,
      ),
    ];

    // Утреннее уже проведённое сегодня занятие (для реалистичной сводки «Сегодня / Проведено»)
    final morningConductedLesson = LessonDto(
      id: 201,
      groupId: 11,
      teacherId: 1,
      date: today,
      startTime: '09:30',
      durationMin: 90,
      status: 'conducted',
      adHoc: true,
      openedAt: DateTime(now.year, now.month, now.day, 9, 30),
      conductedAt: DateTime(now.year, now.month, now.day, 11, 0),
      topic: 'Системы квадратных уравнений и метод подстановки',
      homework: 'Сборник НЦТ, вариант №5 (задачи 1–10)',
    );
    _lessonsById[201] = morningConductedLesson;
    _lessonKeyToId['11|$today'] = 201;
    _attendanceByLesson[201] = const [
      AttendanceEntry(
        studentId: 106,
        name: 'Мадина Рахимова',
        status: AttendanceStatus.present,
        grade: 94,
        tags: 'Отличная работа',
      ),
      AttendanceEntry(
        studentId: 107,
        name: 'Бехруз Шарипов',
        status: AttendanceStatus.present,
        grade: 98,
        tags: 'Сдал ДЗ',
      ),
      AttendanceEntry(
        studentId: 108,
        name: 'Самина Мирзоева',
        status: AttendanceStatus.late,
        lateMin: 5,
        grade: 86,
      ),
    ];

    // Сегодняшний открытый урок (плановый, ближайший)
    final todayLesson = LessonDto(
      id: 200,
      groupId: 10,
      teacherId: 1,
      date: today,
      startTime: '14:00',
      durationMin: 90,
      status: 'planned',
      adHoc: false,
      topic: 'Списки, кортежи и срезы в Python',
      homework: 'Сделать 3 упражнения на списки и сдать до среды',
    );
    _lessonsById[200] = todayLesson;
    _lessonKeyToId['10|$today'] = 200;
    _attendanceByLesson[200] = [
      const AttendanceEntry(
        studentId: 101,
        name: 'Алишер Рахимов',
        status: AttendanceStatus.present,
      ),
      const AttendanceEntry(
        studentId: 102,
        name: 'Мадина Сафарова',
        status: AttendanceStatus.present,
      ),
      const AttendanceEntry(
        studentId: 103,
        name: 'Фаррух Каримов',
        status: AttendanceStatus.absent,
      ),
      const AttendanceEntry(
        studentId: 104,
        name: 'Зарина Назарова',
        status: AttendanceStatus.present,
      ),
      const AttendanceEntry(
        studentId: 105,
        name: 'Сиёвуш Давлатов',
        status: AttendanceStatus.absent,
      ),
    ];

    _materialsByGroup[10] = [
      const LessonMaterial(
        id: 1,
        groupId: 10,
        lessonId: 199,
        title: 'Урок 7. Циклы while и for — конспект',
        kind: 'pdf',
        urlOrSize: 'PDF · 1.4 МБ',
        attachmentName: 'lesson_7_loops.pdf',
        summary:
            'Подробный разбор циклов while и for, операторов break/continue и функции range().',
        pages: [
          'Стр. 1: Цикл for перебирает элементы списка, строки или диапазона range(start, stop, step).',
          'Стр. 2: Цикл while выполняется, пока условие истинно. Не забывайте обновлять счётчик, чтобы избежать бесконечного цикла.',
          'Стр. 3: break досрочно завершает цикл; continue переходит к следующей итерации.',
        ],
      ),
      const LessonMaterial(
        id: 2,
        groupId: 10,
        lessonId: 200,
        title: 'Презентация: Списки и срезы в Python',
        kind: 'slides',
        urlOrSize: 'PPTX · 3.1 МБ',
        attachmentName: 'python_lists_slices.pptx',
        summary:
            '12 слайдов с примерами индексации, отрицательных индексов и срезов list[a:b:step].',
        pages: [
          'Слайд 1: Создание списка nums = [10, 20, 30, 40] и доступ по индексу nums[0] == 10.',
          'Слайд 2: Срез nums[1:3] возвращает [20, 30]. Отрицательный индекс nums[-1] берёт последний элемент.',
          'Слайд 3: Методы append(), insert(), pop() и sort() для изменения списка.',
        ],
      ),
      const LessonMaterial(
        id: 4,
        groupId: 10,
        lessonId: 199,
        title: 'Видеоразбор: Задачи на вложенные циклы',
        kind: 'video',
        urlOrSize: 'Видео · 14 мин',
        attachmentName: 'nested_loops_video.mp4',
        summary:
            'Пошаговое решение 3 олимпиадных задач на построение таблиц и матриц.',
        pages: [
          '00:00 — Вложенный цикл for i in range(n): for j in range(m)',
          '05:20 — Печать таблицы умножения и треугольников из звёздочек',
          '10:40 — Подсчёт суммы элементов матрицы и разбор типичных ошибок',
        ],
      ),
      const LessonMaterial(
        id: 5,
        groupId: 10,
        lessonId: 200,
        title: 'Памятка по срезам [start:stop:step]',
        kind: 'text',
        urlOrSize: 'Текст · Конспект',
        summary: 'Короткая шпаргалка с примерами кода к сегодняшнему уроку.',
        textContent:
            '1. Базовый срез: items[1:4] — элементы с индекса 1 по 3 включительно.\n\n'
            '2. Обратный порядок: items[::-1] — разворачивает список без изменения исходного.\n\n'
            '3. Важно: метод sort() меняет список на месте и возвращает None, а sorted(items) создаёт новый список.',
        pages: [
          '1. Базовый срез: items[1:4] — элементы с индекса 1 по 3 включительно.\n'
              '2. Обратный порядок: items[::-1] — разворачивает список без изменения исходного.',
          '3. Важно: метод sort() меняет список на месте и возвращает None, а sorted(items) создаёт новый список.',
        ],
      ),
    ];
    _materialsByGroup[11] = [
      const LessonMaterial(
        id: 3,
        groupId: 11,
        title: 'Сборник задач НЦТ — квадратные уравнения',
        kind: 'pdf',
        urlOrSize: 'PDF · 2.2 МБ',
        attachmentName: 'nct_quadratic_pack.pdf',
        summary:
            '25 тренировочных задач уровня кластера A/B с разбором дискриминанта и теоремы Виета.',
        pages: [
          'Раздел 1: Формула корней ax² + bx + c = 0, D = b² - 4ac.',
          'Раздел 2: При D > 0 — два корня, D = 0 — один корень, D < 0 — нет действительных корней.',
        ],
      ),
    ];

    _testsByCenter[1] = [
      const TeacherTest(
        id: 1,
        groupId: 10,
        lessonId: 200,
        title: 'Мини-тест: Базовый синтаксис Python',
        timeLimitMin: 10,
        questions: [
          TestQuestion(
            text: 'Какая функция выводит текст на экран в Python?',
            options: ['echo()', 'print()', 'console.log()'],
            correct: 1,
          ),
          TestQuestion(
            text: 'Какой тип данных у значения 3.14?',
            options: ['int', 'str', 'float'],
            correct: 2,
          ),
        ],
        submissionsCount: 4,
        avgScorePct: 88,
        submissions: [
          TestSubmissionSummary(
            studentName: 'Алишер Рахимов',
            scorePct: 100,
            correctAnswers: 2,
            totalQuestions: 2,
            submittedAtLabel: 'Вчера, 19:20',
          ),
          TestSubmissionSummary(
            studentName: 'Мадина Сафарова',
            scorePct: 100,
            correctAnswers: 2,
            totalQuestions: 2,
            submittedAtLabel: 'Вчера, 20:05',
          ),
          TestSubmissionSummary(
            studentName: 'Фаррух Каримов',
            scorePct: 50,
            correctAnswers: 1,
            totalQuestions: 2,
            submittedAtLabel: 'Сегодня, 09:10',
          ),
          TestSubmissionSummary(
            studentName: 'Зарина Назарова',
            scorePct: 100,
            correctAnswers: 2,
            totalQuestions: 2,
            submittedAtLabel: 'Сегодня, 10:42',
          ),
        ],
      ),
      const TeacherTest(
        id: 2,
        groupId: 11,
        title: 'Контрольная: Дискриминант и корни',
        timeLimitMin: 20,
        questions: [
          TestQuestion(
            text: 'Сколько действительных корней при D = 0?',
            options: ['Один', 'Два', 'Ни одного'],
            correct: 0,
          ),
        ],
        submissionsCount: 3,
        avgScorePct: 92,
        submissions: [
          TestSubmissionSummary(
            studentName: 'Мадина Рахимова',
            scorePct: 100,
            correctAnswers: 1,
            totalQuestions: 1,
            submittedAtLabel: 'Вчера, 18:15',
          ),
          TestSubmissionSummary(
            studentName: 'Бехруз Шарипов',
            scorePct: 100,
            correctAnswers: 1,
            totalQuestions: 1,
            submittedAtLabel: 'Вчера, 18:40',
          ),
        ],
      ),
    ];

    _schemesByCenter[1] = const [
      SalaryScheme(
        id: 1,
        teacherId: 1,
        groupId: 10,
        groupName: 'Python Junior A2',
        type: 'perhead',
        rateDirams: 2000, // 20 сомони за ученика
        percent: 0,
        lessonPriceDirams: 0,
      ),
      SalaryScheme(
        id: 2,
        teacherId: 1,
        groupId: 11,
        groupName: 'Алгебра 9-класс Профи',
        type: 'fixed',
        rateDirams: 8500, // 85 сомони за занятие
        percent: 0,
        lessonPriceDirams: 0,
      ),
      SalaryScheme(
        id: 3,
        teacherId: 1,
        groupId: 12,
        groupName: 'Web Frontend Start (Замена)',
        type: 'revshare',
        rateDirams: 0,
        percent: 40,
        lessonPriceDirams: 4000, // 40 сомони стоимость урока
      ),
    ];

    _accrualsByCenter[1] = [
      SalaryAccrual(
        id: 498,
        teacherId: 1,
        lessonId: 199,
        amountDirams: 6000,
        schemeType: 'perhead',
        detail: 'Python Junior A2 · 3 присутств. × 20 с.',
        at: now.subtract(const Duration(days: 1)),
        course: 'Python для подростков',
        branch: 'Филиал Центр (Рудаки)',
      ),
      SalaryAccrual(
        id: 497,
        teacherId: 1,
        lessonId: 195,
        amountDirams: 8500,
        schemeType: 'fixed',
        detail: 'Алгебра 9-класс Профи · фикс. ставка за урок',
        at: now.subtract(const Duration(days: 3)),
        course: 'Математика (подготовка к НЦТ)',
        branch: 'Филиал Центр (Рудаки)',
      ),
    ];

    _pointTxByGroup[10] = [
      PointTransaction(
        id: 899,
        groupId: 10,
        studentId: 101,
        studentName: 'Алишер Рахимов',
        amount: 50,
        reason: 'Лучший проект по циклам while/for',
        createdAt: now.subtract(const Duration(days: 1, hours: 2)),
      ),
      PointTransaction(
        id: 898,
        groupId: 10,
        studentId: 104,
        studentName: 'Зарина Назарова',
        amount: 70,
        reason: 'Помощь команде и решение олимпиадных задач',
        createdAt: now.subtract(const Duration(days: 3)),
      ),
    ];
    _pointTxByGroup[11] = [
      PointTransaction(
        id: 897,
        groupId: 11,
        studentId: 107,
        studentName: 'Бехруз Шарипов',
        amount: 100,
        reason: 'Максимум баллов за пробный тест НЦТ',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    _staffInvitations.addAll([
      StaffInvitation(
        id: 501,
        tenantId: 4,
        tenantName: 'Лицей Инновация',
        branchId: 41,
        branchName: 'Кампус Исмоили Сомони',
        role: 'teacher',
        invitedBy: 'Фируз Холиков (Директор центра)',
        comment:
            'Приглашаем вести олимпиадную информатику (Python / C++) и проектный курс Data Science.',
        createdAt: now.subtract(const Duration(hours: 2)),
        expiresAt: now.add(const Duration(days: 6)),
      ),
      StaffInvitation(
        id: 502,
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        branchId: 31,
        branchName: 'Главный корпус (Садбарг)',
        role: 'center_admin',
        invitedBy: 'Нигина Сафарова (Управляющий)',
        comment:
            'Доступ координатора академического расписания и контроля замен по вечерним потокам.',
        createdAt: now.subtract(const Duration(hours: 14)),
        expiresAt: now.add(const Duration(days: 5)),
      ),
      StaffInvitation(
        id: 503,
        tenantId: 2,
        tenantName: 'Умед Плюс',
        branchId: 21,
        branchName: 'Умед Плюс · Фирдавси',
        role: 'cashier',
        invitedBy: 'Джамшед Рахмонов (Финансовый отдел)',
        comment:
            'Роль кассира дежурной субботней смены для приёма оплат и сверки квитанций.',
        createdAt: now.subtract(const Duration(days: 1)),
        expiresAt: now.add(const Duration(days: 4)),
      ),
      StaffInvitation(
        id: 500,
        tenantId: 1,
        tenantName: 'Сино Академия',
        branchId: 11,
        branchName: 'Филиал Центр (Рудаки)',
        role: 'teacher',
        invitedBy: 'Шахноза Каримова',
        comment: 'Основной преподаватель направления IT и математики.',
        createdAt: now.subtract(const Duration(days: 45)),
        expiresAt: now.subtract(const Duration(days: 38)),
        status: 'accepted',
      ),
      // Ожидают ответа, срок разный: сегодня, завтра, через двое суток.
      StaffInvitation(
        id: 504,
        tenantId: 4,
        tenantName: 'Лицей Инновация',
        branchId: 41,
        branchName: 'IT-Лаборатория Сино',
        role: 'cashier',
        invitedBy: 'Фируз Холиков (Директор центра)',
        comment: 'Приём оплат на вечерних потоках, пятница и суббота.',
        createdAt: now.subtract(const Duration(days: 6, hours: 19)),
        expiresAt: now.add(const Duration(hours: 5)),
      ),
      StaffInvitation(
        id: 505,
        tenantId: 1,
        tenantName: 'Сино Академия',
        branchId: 11,
        branchName: 'Филиал Центр (Рудаки)',
        role: 'center_admin',
        invitedBy: 'Шахноза Каримова',
        comment: 'Администратор филиала на время отпуска действующего.',
        createdAt: now.subtract(const Duration(days: 5, hours: 12)),
        expiresAt: now.add(const Duration(hours: 36)),
      ),
      StaffInvitation(
        id: 506,
        tenantId: 4,
        tenantName: 'Лицей Инновация',
        branchId: 41,
        branchName: 'Кампус Исмоили Сомони',
        role: 'center_admin',
        invitedBy: 'Фируз Холиков (Директор центра)',
        createdAt: now.subtract(const Duration(days: 5)),
        expiresAt: now.add(const Duration(days: 2)),
      ),
      // Срок вышел, ответа не было: приглашение «Истекло».
      StaffInvitation(
        id: 507,
        tenantId: 2,
        tenantName: 'Умед Плюс',
        branchId: 21,
        branchName: 'Умед Плюс · Фирдавси',
        role: 'center_admin',
        invitedBy: 'Джамшед Рахмонов (Финансовый отдел)',
        comment: 'Координатор расписания на осенний набор.',
        createdAt: now.subtract(const Duration(days: 9)),
        expiresAt: now.subtract(const Duration(days: 2)),
      ),
      StaffInvitation(
        id: 508,
        tenantId: 1,
        tenantName: 'Сино Академия',
        branchId: 11,
        branchName: 'Филиал Центр (Рудаки)',
        role: 'cashier',
        invitedBy: 'Шахноза Каримова',
        createdAt: now.subtract(const Duration(days: 7, hours: 1)),
        expiresAt: now.subtract(const Duration(hours: 1)),
      ),
      // Центр отозвал приглашение до ответа.
      StaffInvitation(
        id: 509,
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        branchId: 31,
        branchName: 'Главный корпус (Садбарг)',
        role: 'cashier',
        invitedBy: 'Нигина Сафарова (Управляющий)',
        comment: 'Приглашение отозвано: должность закрыта.',
        createdAt: now.subtract(const Duration(days: 4)),
        expiresAt: now.add(const Duration(days: 3)),
        status: 'revoked',
      ),
      // Ранее обработанные: отказ и принятие.
      StaffInvitation(
        id: 510,
        tenantId: 2,
        tenantName: 'Умед Плюс',
        branchId: 21,
        branchName: 'Умед Плюс · Фирдавси',
        role: 'cashier',
        invitedBy: 'Джамшед Рахмонов (Финансовый отдел)',
        createdAt: now.subtract(const Duration(days: 12)),
        expiresAt: now.subtract(const Duration(days: 5)),
        status: 'declined',
      ),
      StaffInvitation(
        id: 511,
        tenantId: 3,
        tenantName: 'Ориён Лингва',
        branchId: 31,
        branchName: 'Главный корпус (Садбарг)',
        role: 'teacher',
        invitedBy: 'Нигина Сафарова (Управляющий)',
        comment: 'Преподаватель английского для подростков.',
        createdAt: now.subtract(const Duration(days: 60)),
        expiresAt: now.subtract(const Duration(days: 53)),
        status: 'accepted',
      ),
    ]);

    _notificationsByRole['teacher'] = [
      AppNotification(
        id: 1,
        title: 'Сегодняшнее занятие в 14:00',
        body:
            'Python Junior A2 · Филиал Центр (Рудаки). Откройте журнал, чтобы начать урок.',
        kind: 'lesson',
        createdAt: now.subtract(const Duration(minutes: 25)),
        targetKind: 'lesson',
        targetId: 200,
        targetDate: today,
        centerId: 1,
      ),
      AppNotification(
        id: 4,
        title: 'Приглашение в штат: Лицей Инновация',
        body:
            'Вас пригласили на роль «Преподаватель» (Кампус Исмоили Сомони). Заявка активна 6 дней.',
        kind: 'invite',
        createdAt: now.subtract(const Duration(hours: 2)),
        targetKind: 'invitation',
        targetId: 501,
        centerId: 4,
      ),
      AppNotification(
        id: 2,
        title: 'Назначена замена группы',
        body: 'Web Frontend Start (Замена) · Филиал Сино (82 мкр), 18:30.',
        kind: 'shift',
        createdAt: now.subtract(const Duration(hours: 3)),
        targetKind: 'group',
        targetId: 12,
        centerId: 1,
      ),
      AppNotification(
        id: 5,
        title: 'Лимит баллов группы обновлён',
        body:
            'Python Junior A2: доступно 380 из 500 баллов на неделю для поощрения учеников.',
        kind: 'points',
        createdAt: now.subtract(const Duration(hours: 5)),
        targetKind: 'group',
        targetId: 10,
        centerId: 1,
      ),
      AppNotification(
        id: 3,
        title: 'Начисление за проведённый урок',
        body: '+60 с. за Python Junior A2 (подушевая схема: 3 ученика).',
        kind: 'salary',
        createdAt: now.subtract(const Duration(days: 1)),
        read: true,
        targetKind: 'salary',
        centerId: 1,
      ),
    ];

    _notificationsByRole['student'] = [
      AppNotification(
        id: 10,
        title: 'Новый мини-тест доступен',
        body: '«Базовый синтаксис Python» — пройдите до завтра и получите +30 баллов.',
        kind: 'test',
        createdAt: now.subtract(const Duration(hours: 1)),
      ),
      AppNotification(
        id: 11,
        title: 'Вы получили +50 баллов',
        body: 'Преподаватель отметил ваш проект по циклам while/for.',
        kind: 'points',
        createdAt: now.subtract(const Duration(days: 1)),
        read: true,
      ),
    ];

    _notificationsByRole['parent'] = [
      AppNotification(
        id: 20,
        title: 'Алишер посетил занятие',
        body: 'Python Junior A2 · отметка «Был», оценка 5 (Отличная работа).',
        kind: 'lesson',
        createdAt: now.subtract(const Duration(hours: 4)),
      ),
      AppNotification(
        id: 21,
        title: 'Скоро срок оплаты за месяц',
        body: 'Мадина, Алгебра 9-класс Профи: остаток за текущий месяц ещё не оплачен.',
        kind: 'payment',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ];

    _parentInvoices.addAll([
      ParentInvoice(
        id: 701,
        childId: 101,
        childName: 'Алишер Рахимов',
        title: 'Начисление · Python Junior A2 · текущий месяц',
        amountDirams: 48000, // 480 с.
        dueDate: fmtDate(now.add(const Duration(days: 3))),
        paid: false,
      ),
      ParentInvoice(
        id: 703,
        childId: 106,
        childName: 'Мадина Рахимова',
        title: 'Начисление · Алгебра 9-класс Профи · просрочено',
        amountDirams: 36000, // 360 с.
        dueDate: fmtDate(now.subtract(const Duration(days: 1))),
        paid: false,
        overdue: true,
      ),
      ParentInvoice(
        id: 702,
        childId: 106,
        childName: 'Мадина Рахимова',
        title: 'Начисление · Алгебра 9-класс Профи · май',
        amountDirams: 36000, // 360 с.
        dueDate: fmtDate(now.subtract(const Duration(days: 5))),
        paid: true,
        paidAt: now.subtract(const Duration(days: 6)),
        paymentMethod: 'acquiring_card',
      ),
    ]);

    _parentReceipts.add(
      PaymentReceipt(
        id: 800,
        receiptNumber: 'REC-2026-00800',
        centerName: 'Сино Академия',
        childName: 'Мадина Рахимова',
        title: 'Начисление · Алгебра 9-класс Профи · май',
        originalAmountDirams: 36000,
        pointsDiscountDirams: 0,
        paidAmountDirams: 36000,
        methodLabel: 'Карта / Эквайринг',
        paidAt: now.subtract(const Duration(days: 6)),
        qrCodeToken: 'LINIYA-REC-800-VERIFIED',
      ),
    );

    _parentChildren.addAll([
      const ParentChildSummary(
        id: 101,
        name: 'Алишер Рахимов',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        coins: 180,
        attendancePct: 95,
        lessonsLeft: 4,
        lastStatus: 'Был на занятии · оценка 5',
        age: 14,
        recentGrades: [
          StudentGradeItem(
            subject: 'Python Junior A2',
            topic: 'Циклы while и for',
            dateLabel: 'Вчера',
            grade: 5,
            maxGrade: 5,
            tag: 'Отличная работа',
          ),
          StudentGradeItem(
            subject: 'Python Junior A2',
            topic: 'Переменные и типы данных',
            dateLabel: '4 дня назад',
            grade: 5,
            maxGrade: 5,
          ),
        ],
      ),
      const ParentChildSummary(
        id: 106,
        name: 'Мадина Рахимова',
        groupName: 'Алгебра 9-класс Профи',
        branchName: 'Филиал Центр (Рудаки)',
        coins: 240,
        attendancePct: 91,
        lessonsLeft: 2,
        lastStatus: 'Опоздала на 10 мин · оценка 4',
        age: 15,
        recentGrades: [
          StudentGradeItem(
            subject: 'Алгебра 9-класс Профи',
            topic: 'Дискриминант и квадратные уравнения',
            dateLabel: 'Вчера',
            grade: 88,
            maxGrade: 100,
            tag: 'Сдал ДЗ',
          ),
        ],
      ),
    ]);

    _childAttendance[101] = [
      const AttendanceRecordItem(
        id: 1,
        childId: 101,
        dateLabel: 'Вчера',
        timeLabel: '14:00–15:30',
        subject: 'Python Junior A2',
        status: 'present',
        grade: 5,
        maxGrade: 5,
        tag: 'Отличная работа',
        hwStatus: 'done',
      ),
      const AttendanceRecordItem(
        id: 2,
        childId: 101,
        dateLabel: '3 дня назад',
        timeLabel: '14:00–15:30',
        subject: 'Python Junior A2',
        status: 'present',
        grade: 5,
        maxGrade: 5,
        tag: 'Сдал ДЗ',
        hwStatus: 'done',
      ),
      const AttendanceRecordItem(
        id: 3,
        childId: 101,
        dateLabel: '5 дней назад',
        timeLabel: '16:00–17:30',
        subject: 'English Pre-Int B1',
        status: 'late',
        lateMin: 8,
        grade: 4,
        maxGrade: 5,
        hwStatus: 'partial',
      ),
    ];

    _childAttendance[106] = [
      const AttendanceRecordItem(
        id: 4,
        childId: 106,
        dateLabel: 'Вчера',
        timeLabel: '16:30–18:00',
        subject: 'Алгебра 9-класс Профи',
        status: 'late',
        lateMin: 10,
        grade: 88,
        maxGrade: 100,
        tag: 'Сдал ДЗ',
        hwStatus: 'done',
      ),
      const AttendanceRecordItem(
        id: 5,
        childId: 106,
        dateLabel: '4 дня назад',
        timeLabel: '16:30–18:00',
        subject: 'Алгебра 9-класс Профи',
        status: 'present',
        grade: 94,
        maxGrade: 100,
        hwStatus: 'done',
      ),
    ];

    _childSchedules[101] = [
      const ScheduleEventItem(
        id: 11,
        dateLabel: 'Сегодня',
        weekdayShort: 'Пн',
        timeRange: '14:00–15:30',
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        room: 'Каб. 204',
        topic: 'Списки, кортежи и срезы в Python',
        homework: 'Сделать 3 упражнения на списки и сдать до среды',
        isToday: true,
      ),
      const ScheduleEventItem(
        id: 12,
        dateLabel: 'Среда',
        weekdayShort: 'Ср',
        timeRange: '14:00–15:30',
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        room: 'Каб. 204',
        topic: 'Словари и множества',
        homework: 'Мини-проект «Словарь контактов»',
      ),
    ];

    _childSchedules[106] = [
      const ScheduleEventItem(
        id: 13,
        dateLabel: 'Завтра',
        weekdayShort: 'Вт',
        timeRange: '16:30–18:00',
        subject: 'Математика (НЦТ)',
        groupName: 'Алгебра 9-класс Профи',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        room: 'Каб. 108',
        topic: 'Теорема Виета и системы уравнений',
        homework: 'Вариант НЦТ №4, задания 1–12',
      ),
    ];

    _studentSchedule.addAll([
      const ScheduleEventItem(
        id: 1001,
        dateLabel: 'Сегодня',
        weekdayShort: 'Пн',
        timeRange: '14:00–15:30',
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        room: 'Каб. 204',
        topic: 'Списки, кортежи и срезы в Python',
        homework: 'Сделать 3 упражнения на списки и сдать до среды',
        isToday: true,
      ),
      const ScheduleEventItem(
        id: 1002,
        dateLabel: 'Среда',
        weekdayShort: 'Ср',
        timeRange: '14:00–15:30',
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        room: 'Каб. 204',
        topic: 'Словари и множества',
        homework: 'Пройти мини-тест «Базовый синтаксис Python»',
      ),
      const ScheduleEventItem(
        id: 1003,
        dateLabel: 'Пятница',
        weekdayShort: 'Пт',
        timeRange: '16:00–17:30',
        subject: 'English Pre-Int B1',
        groupName: 'English Teens B1',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Мадина Курбонова',
        room: 'Каб. 302',
        topic: 'Present Perfect vs Past Simple',
        homework: 'Workbook p. 42 ex. 1–4 + 10 новых слов',
      ),
    ]);

    _studentPointHistory.addAll([
      const PointHistoryItem(
        id: 1,
        title: 'Проект по циклам while/for',
        reason: 'Начислил Бахтиёр Саидов · Python Junior A2',
        delta: 50,
        dateLabel: 'Вчера',
        expiresLabel: 'Срок до 31.12',
      ),
      const PointHistoryItem(
        id: 2,
        title: 'Активная работа на уроках',
        reason: 'Автоматический бонус платформы',
        delta: 30,
        dateLabel: '3 дня назад',
      ),
      const PointHistoryItem(
        id: 3,
        title: 'Домашнее задание сдано вовремя',
        reason: 'English Pre-Int B1',
        delta: 20,
        dateLabel: '5 дней назад',
      ),
    ]);

    _rewards.addAll([
      const RewardItem(
        id: 1,
        title: 'Фирменный блокнот «Линия»',
        description: 'Твёрдая обложка, 120 страниц в точку для конспектов.',
        costCoins: 80,
        category: 'merch',
        stock: 9,
      ),
      const RewardItem(
        id: 2,
        title: 'Скидка 25 с. на оплату месяца',
        description: 'Применяется на следующий счёт центра.',
        costCoins: 150,
        category: 'discount',
        stock: 15,
      ),
      const RewardItem(
        id: 3,
        title: 'Разбор проекта 1-на-1 с ментором',
        description: '30 минут персонального code review после урока.',
        costCoins: 120,
        category: 'privilege',
        stock: 4,
      ),
      const RewardItem(
        id: 4,
        title: 'Худи «Сино Академия»',
        description: 'Лимитированная коллекция с логотипом центра.',
        costCoins: 450,
        category: 'merch',
        stock: 2,
      ),
    ]);

    _badges.addAll([
      const AchievementBadge(
        id: 'attendance_5',
        title: 'Стабильная посещаемость',
        subtitle: '6 занятий без опозданий',
        iconName: 'trophy',
        unlocked: true,
        progress: 1.0,
      ),
      const AchievementBadge(
        id: 'python_starter',
        title: 'Python Старт',
        subtitle: 'Выполнено 5 домашних заданий',
        iconName: 'code',
        unlocked: true,
        progress: 1.0,
      ),
      const AchievementBadge(
        id: 'top_tester',
        title: 'Отличник тестов',
        subtitle: 'Пройдите 3 теста на 80%+',
        iconName: 'quiz',
        unlocked: false,
        progress: 0.66,
      ),
    ]);

    _catalogBranches.addAll([
      CatalogBranch(
        id: 11,
        centerName: 'Сино Академия',
        branchName: 'Филиал Центр (пр. Рудаки)',
        address: 'пр. Рудаки, 82, Душанбе',
        district: 'Исмоили Сомони',
        lat: 38.5762,
        lng: 68.7864,
        directions: const ['IT и Python', 'Математика / НЦТ', 'Английский'],
        ageMin: 9,
        ageMax: 18,
        minPriceDirams: 35000,
        rating: 4.9,
        reviewsCount: 124,
        scheduleSummary: 'Пн–Сб · 08:30–20:30',
        description:
            'Проектное обучение программированию, олимпиадной математике и подготовка к НЦТ в малых группах до 12 человек.',
        mapX: 0.54,
        mapY: 0.42,
        nextIntakeDate: DateTime.now().add(const Duration(days: 14)),
      ),
      CatalogBranch(
        id: 12,
        centerName: 'Сино Академия',
        branchName: 'Филиал Сино (82 мкр)',
        address: 'ул. Б. Гафурова, 15, Душанбе',
        district: 'Сино',
        lat: 38.5629,
        lng: 68.7421,
        directions: const ['IT и Python', 'Робототехника', 'Ментальная арифметика'],
        ageMin: 7,
        ageMax: 16,
        minPriceDirams: 32000,
        rating: 4.8,
        reviewsCount: 86,
        scheduleSummary: 'Пн–Сб · 09:00–19:30',
        description:
            'Современные компьютерные классы и лаборатория робототехники рядом с 82 микрорайоном.',
        mapX: 0.24,
        mapY: 0.52,
        nextIntakeDate: DateTime.now().add(const Duration(days: 28)),
      ),
      const CatalogBranch(
        id: 21,
        centerName: 'Умед Плюс',
        branchName: 'Кампус Фирдавси',
        address: 'ул. Н. Карабаева, 48, Душанбе',
        district: 'Фирдавси',
        lat: 38.5451,
        lng: 68.7654,
        directions: ['Математика / НЦТ', 'Физика', 'Подготовка к школе'],
        ageMin: 6,
        ageMax: 17,
        minPriceDirams: 28000,
        rating: 4.7,
        reviewsCount: 64,
        scheduleSummary: 'Пн–Сб · 08:00–19:00',
        description:
            'Сильная база по точным наукам и школьным предметам. Ежемесячный срез знаний для родителей.',
        mapX: 0.44,
        mapY: 0.74,
        offersTrial: false, // этот центр пробный урок не предлагает
      ),
      CatalogBranch(
        id: 31,
        centerName: 'Ориён Лингва',
        branchName: 'Главный корпус (Садбарг)',
        address: 'пр. Айни, 34, Душанбе',
        district: 'Шохмансур',
        lat: 38.5675,
        lng: 68.8032,
        directions: const ['Английский', 'IELTS / TOEFL', 'Китайский язык'],
        ageMin: 8,
        ageMax: 25,
        minPriceDirams: 38000,
        rating: 4.9,
        reviewsCount: 152,
        scheduleSummary: 'Пн–Вс · 09:00–21:00',
        description:
            'Разговорные клубы с носителями, подготовка к IELTS на 7.0+ и интенсивные курсы для школьников.',
        mapX: 0.74,
        mapY: 0.56,
        nextIntakeDate: DateTime.now().add(const Duration(days: 7)),
      ),
    ]);

    _trialLeads.addAll([
      TrialLead(
        id: 298,
        branchId: 11,
        centerName: 'Сино Академия',
        branchName: 'Филиал Центр (пр. Рудаки)',
        childName: 'Далер Саидов',
        childAge: 12,
        direction: 'IT и Python',
        preferredTime: 'Пн/Ср · 16:00',
        phone: '+992901122334',
        status: 'new',
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      TrialLead(
        id: 299,
        branchId: 12,
        centerName: 'Сино Академия',
        branchName: 'Филиал Сино (82 мкр)',
        childName: 'Малика Каримова',
        childAge: 10,
        direction: 'Робототехника',
        preferredTime: 'Сб · 11:00',
        phone: '+992935566778',
        status: 'scheduled',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    _pendingNpsByRole['parent'] = [
      const LessonNpsPending(
        id: 199,
        lessonTitle: 'Python Junior A2 · Циклы while и for',
        teacherName: 'Бахтиёр Саидов',
        centerName: 'Сино Академия',
        dateLabel: 'Вчера, 14:00',
      ),
    ];

    _pendingNpsByRole['student'] = [
      const LessonNpsPending(
        id: 199,
        lessonTitle: 'Python Junior A2 · Циклы while и for',
        teacherName: 'Бахтиёр Саидов',
        centerName: 'Сино Академия',
        dateLabel: 'Вчера, 14:00',
      ),
    ];

    _deviceSessions.addAll([
      const UserDeviceSession(
        id: 'sess-current',
        deviceName: 'Текущее устройство (Мобильное приложение)',
        platform: 'Android / iOS',
        locationLabel: 'Душанбе · Активен сейчас',
        lastActiveLabel: 'Сейчас в сети',
        isCurrent: true,
      ),
      const UserDeviceSession(
        id: 'sess-web',
        deviceName: 'Chrome 134 · macOS',
        platform: 'Web-кабинет',
        locationLabel: 'Душанбе · IP 185.x.x.42',
        lastActiveLabel: '2 часа назад',
      ),
    ]);

    _studentRecentGrades.addAll([
      const StudentGradeItem(
        subject: 'Python Junior A2',
        topic: 'Циклы while и for',
        dateLabel: 'Вчера',
        grade: 5,
        maxGrade: 5,
        tag: 'Отличная работа',
        gradeKind: 'lesson',
      ),
      const StudentGradeItem(
        subject: 'Python Junior A2',
        topic: 'Условные операторы if/elif',
        dateLabel: '3 дня назад',
        grade: 5,
        maxGrade: 5,
        tag: 'Сдал ДЗ',
        gradeKind: 'homework',
      ),
      const StudentGradeItem(
        subject: 'English Pre-Int B1',
        topic: 'Present Perfect Practice',
        dateLabel: '5 дней назад',
        grade: 4,
        maxGrade: 5,
        gradeKind: 'lesson',
      ),
    ]);

    _notificationsByRole['center_admin'] = [
      AppNotification(
        id: 30,
        title: 'Пропуск без предупреждения',
        body: 'Сиёвуш Давлатов пропустил вчерашнее занятие Python Junior A2.',
        kind: 'lesson',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      AppNotification(
        id: 31,
        title: 'Низкий результат теста (50%)',
        body: 'Фаррух Каримов · Python Junior A2. Рекомендуется обратить внимание.',
        kind: 'test',
        createdAt: now.subtract(const Duration(hours: 5)),
      ),
    ];

    _classStories.addAll([
      ClassStoryPost(
        id: 1,
        groupId: 10,
        groupName: 'Python Junior A2',
        lessonId: 200,
        authorName: 'Бахтиёр Саидов',
        title: 'Сегодня изучаем списки и срезы [start:stop:step]',
        body:
            'На занятии разберём индексацию, методы append/sort и решим 3 задачи из тренажёра. Прикреплена текстовая памятка для повторения дома.',
        attachmentLabel: 'Памятка по срезам [start:stop:step]',
        materialId: 5,
        reactionsCount: 4,
        likedByMe: false,
        createdAt: now.subtract(const Duration(hours: 1)),
      ),
      ClassStoryPost(
        id: 2,
        groupId: 10,
        groupName: 'Python Junior A2',
        lessonId: 199,
        authorName: 'Бахтиёр Саидов',
        title: 'Итоги урока: Циклы while и for',
        body:
            'Ребята отлично справились с практикой! Алишер и Фаррух первыми решили все задачи на вложенные циклы.',
        attachmentLabel: 'Урок 7. Циклы while и for — конспект',
        materialId: 1,
        reactionsCount: 7,
        likedByMe: true,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    _homeworks.addAll([
      const HomeworkItem(
        id: 1,
        groupId: 10,
        lessonId: 200,
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        topic: 'Списки, кортежи и срезы в Python',
        description:
            'Сделайте 3 упражнения на срезы списков и напишите программу, которая выводит чётные элементы в обратном порядке.',
        dueLabel: 'До среды, 18:00',
        studentId: 101,
        studentName: 'Алишер Рахимов',
        status: 'assigned',
      ),
      HomeworkItem(
        id: 2,
        groupId: 10,
        lessonId: 199,
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        topic: 'Циклы while и for',
        description: 'Решить задачи №12–16 в задачнике на вложенные циклы.',
        dueLabel: 'Сдано вчера',
        studentId: 102,
        studentName: 'Мадина Сафарова',
        status: 'submitted',
        answerText:
            'Решила все 5 задач через цикл for i in range(1, n+1). Прикрепляю файл loops_hw.py.',
        attachmentLabel: 'loops_hw.py',
        submittedAt: now.subtract(const Duration(hours: 12)),
      ),
      HomeworkItem(
        id: 3,
        groupId: 10,
        lessonId: 199,
        subject: 'Python для подростков',
        groupName: 'Python Junior A2',
        topic: 'Циклы while и for',
        description: 'Решить задачи №12–16 в задачнике на вложенные циклы.',
        dueLabel: 'Проверено',
        studentId: 101,
        studentName: 'Алишер Рахимов',
        status: 'graded',
        answerText: 'Выполнил задачи 12–16 и добавил проверку граничных случаев.',
        attachmentLabel: 'alisher_loops.py',
        grade: 5,
        teacherFeedback: 'Чистый код и правильный выход из цикла по break!',
        submittedAt: now.subtract(const Duration(days: 1)),
      ),
    ]);

    _centerIncidents.addAll([
      CenterIncident(
        id: 1,
        studentId: 105,
        studentName: 'Сиёвуш Давлатов',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        kind: 'absent',
        severity: 'high',
        title: 'Пропуск занятия без предупреждения',
        details: 'Отсутствовал на уроке «Циклы while и for» (вчера 14:00).',
        createdAt: now.subtract(const Duration(hours: 18)),
      ),
      CenterIncident(
        id: 2,
        studentId: 103,
        studentName: 'Фаррух Каримов',
        groupName: 'Python Junior A2',
        branchName: 'Филиал Центр (Рудаки)',
        teacherName: 'Бахтиёр Саидов',
        kind: 'homework',
        severity: 'medium',
        title: 'Не выполнено ДЗ и низкий балл теста',
        details: 'Тест «Базовый синтаксис Python» пройден на 50%, ДЗ не сдано.',
        createdAt: now.subtract(const Duration(hours: 4)),
      ),
    ]);

    _centerChats.addAll([
      CenterChatMessage(
        id: 1,
        centerId: 1,
        parentName: 'Рахимов А. (родитель)',
        childName: 'Алишер Рахимов',
        senderRole: 'parent',
        text: 'Здравствуйте! Подскажите, можно ли перенести отработку на субботу?',
        createdAt: now.subtract(const Duration(hours: 3)),
      ),
      CenterChatMessage(
        id: 2,
        centerId: 1,
        parentName: 'Администратор филиала',
        childName: 'Алишер Рахимов',
        senderRole: 'admin',
        text: 'Добрый день! Да, в субботу в 11:00 есть свободное место в кабинете 204.',
        createdAt: now.subtract(const Duration(hours: 2, minutes: 35)),
      ),
    ]);
  }

  String _normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return '';
    if (digits.length == 9) return '+992$digits';
    return '+$digits';
  }

  @override
  Future<void> requestOtp(String phone, {String locale = 'ru'}) async {
    final norm = _normalizePhone(phone);
    if (norm.length < 10) {
      throw ApiException(
        code: 'VALIDATION',
        message: locale == 'tg'
            ? 'Рақами телефонро дуруст ворид кунед'
            : 'Укажите корректный номер телефона',
        fields: {
          'phone': locale == 'tg' ? 'Рақам нодуруст аст' : 'Формат +992 XX XXX XX XX',
        },
      );
    }
  }

  @override
  Future<OtpVerifyResult> verifyOtp(String phone, String code,
      {String locale = 'ru'}) async {
    final now = DateTime.now();
    if (_otpLockedUntil != null && now.isBefore(_otpLockedUntil!)) {
      throw ApiException(
        code: 'LOCKED',
        message: locale == 'tg'
            ? 'Кӯшишҳои зиёд. Пас аз 15 дақиқа такрор кунед'
            : 'Слишком много неверных попыток. Повторите через 15 минут',
      );
    }

    final norm = _normalizePhone(phone);
    if (norm.isEmpty || code.trim() != demoOtp) {
      _otpAttempts++;
      if (_otpAttempts >= 5) {
        _otpLockedUntil = now.add(const Duration(minutes: 15));
        throw ApiException(
          code: 'LOCKED',
          message: locale == 'tg'
              ? 'Рақам барои 15 дақиқа маҳкам шуд'
              : 'Вход по номеру заблокирован на 15 минут (5 попыток)',
        );
      }
      throw ApiException(
        code: 'UNAUTHENTICATED',
        message: locale == 'tg' ? 'Рамзи SMS нодуруст аст' : 'Неверный код из SMS',
      );
    }

    _otpAttempts = 0;
    _otpLockedUntil = null;
    return OtpVerifyResult(
      selectToken: 'demo-select-token',
      memberships: _memberships,
    );
  }

  @override
  Future<MobileSession> selectMembership({
    required String selectToken,
    required int tenantId,
    required String role,
    String locale = 'ru',
  }) async {
    final found = _memberships.where(
      (m) => m.tenantId == tenantId && m.role == role,
    );
    if (found.isEmpty) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Членство не найдено',
      );
    }
    final m = found.first;
    return MobileSession(
      accountId: 1,
      phone: '+992 90 555 01 01',
      name: 'Бахтиёр Саидов',
      tenantId: m.tenantId,
      tenantName: m.tenantName,
      role: m.role,
      teacherId: m.role == 'teacher' ? 1 : null,
      studentId: m.role == 'student' ? 101 : null,
      token: 'demo-access-token-${m.tenantId}-${m.role}',
      refreshToken: 'demo-refresh-token',
      memberships: _memberships,
    );
  }

  @override
  Future<MobileSession> loginWithPassword(String login, String password,
      {String locale = 'ru'}) async {
    final cleanLogin = login.trim().toLowerCase();
    if (cleanLogin == 'ustod' && password == _demoPassword) {
      return MobileSession(
        accountId: 1,
        phone: '+992 90 555 01 01',
        name: 'Бахтиёр Саидов',
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        teacherId: 1,
        token: 'demo-access-token-1-teacher',
        refreshToken: 'demo-refresh-token',
        memberships: _memberships,
        mustChangePassword: false,
      );
    }
    throw ApiException(
      code: 'UNAUTHENTICATED',
      message: locale == 'tg'
          ? 'Логин ё рамз нодуруст аст'
          : 'Неверный логин или пароль',
    );
  }

  @override
  Future<List<Membership>> loadMyMemberships({
    required String token,
    String locale = 'ru',
  }) async {
    return _memberships;
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
    required String token,
    String locale = 'ru',
  }) async {
    if (currentPassword != _demoPassword) {
      throw ApiException(
        code: 'VALIDATION',
        message: locale == 'tg'
            ? 'Рамзи ҷорӣ нодуруст аст'
            : 'Текущий пароль указан неверно',
        fields: {'currentPassword': 'Неверный пароль'},
      );
    }
    if (newPassword.trim().length < 6) {
      throw ApiException(
        code: 'VALIDATION',
        message: locale == 'tg'
            ? 'Рамзи нав бояд на камтар аз 6 аломат бошад'
            : 'Новый пароль должен содержать минимум 6 символов',
        fields: {'newPassword': 'Минимум 6 символов'},
      );
    }
    _demoPassword = newPassword.trim();
  }

  @override
  Future<List<UserDeviceSession>> listActiveSessions(
      {required String token}) async {
    return List<UserDeviceSession>.from(_deviceSessions);
  }

  @override
  Future<void> revokeOtherSessions({required String token}) async {
    _deviceSessions.removeWhere((s) => !s.isCurrent);
  }

  @override
  Future<List<StaffInvitation>> listStaffInvitations(
      {required String token}) async {
    return List<StaffInvitation>.from(_staffInvitations);
  }

  @override
  Future<StaffInvitation> respondStaffInvitation({
    required int invitationId,
    required bool accept,
    required String token,
  }) async {
    final idx = _staffInvitations.indexWhere((i) => i.id == invitationId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Приглашение не найдено',
      );
    }
    final current = _staffInvitations[idx];
    // Правила сервера (BR-041): отозванное и просроченное принять или отклонить нельзя.
    if (current.isRevoked) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Приглашение отозвано центром',
      );
    }
    if (current.isExpiredAt(DateTime.now())) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Срок приглашения истёк',
      );
    }
    if (!current.isPending) return current; // Повторный ответ идемпотентен.

    final updated = current.copyWith(status: accept ? 'accepted' : 'declined');
    _staffInvitations[idx] = updated;

    if (accept) {
      final exists = _memberships.any(
        (m) => m.tenantId == current.tenantId && m.role == current.role,
      );
      if (!exists) {
        _memberships.add(
          Membership(
            tenantId: current.tenantId,
            tenantName: current.tenantName,
            role: current.role,
            branchId: current.branchId,
          ),
        );
      }
    }
    return updated;
  }

  void _seedInvitationCenterData(DateTime now) {
    _branchesByCenter[4] = const [
      BranchPoint(
        name: 'Кампус Исмоили Сомони',
        address: 'пр. Рудаки, 112, Душанбе',
        lat: 38.5815,
        lng: 68.7860,
      ),
      BranchPoint(
        name: 'IT-Лаборатория Сино',
        address: 'ул. Исмоили Сомони, 44, Душанбе',
        lat: 38.5740,
        lng: 68.7580,
      ),
    ];
    const students401 = [
      GroupStudent(id: 4001, name: 'Фирдавс Назиров', coin: 210),
      GroupStudent(id: 4002, name: 'Малика Шарипова', coin: 290),
      GroupStudent(id: 4003, name: 'Тимур Рахмонов', coin: 165),
      GroupStudent(id: 4004, name: 'Амина Касымова', coin: 320),
      GroupStudent(id: 4005, name: 'Сомон Бобоев', coin: 140),
      GroupStudent(id: 4006, name: 'Нилуфар Усмонова', coin: 255),
    ];
    const students402 = [
      GroupStudent(id: 4007, name: 'Далер Иброхимов', coin: 180),
      GroupStudent(id: 4008, name: 'Сабрина Хакимова', coin: 230),
      GroupStudent(id: 4009, name: 'Комрон Саидов', coin: 195),
      GroupStudent(id: 4010, name: 'Ясмина Джураева', coin: 275),
    ];
    for (final st in [...students401, ...students402]) {
      _studentCoins.putIfAbsent(st.id, () => st.coin);
    }
    _groupsByCenter[4] = const [
      TeacherGroup(
        id: 401,
        name: 'Олимпиадная информатика C++/Python',
        course: 'Олимпиадное программирование',
        branch: 'Кампус Исмоили Сомони',
        days: [1, 3, 5],
        startTime: '15:30',
        durationMin: 90,
        endTime: '17:00',
        scheduleLabel: 'Вт, Чт, Сб',
        membersCount: 6,
        capacity: 12,
        gradeScale: 100,
        students: students401,
      ),
      TeacherGroup(
        id: 402,
        name: 'Data Science & AI Teens',
        course: 'Анализ данных на Python',
        branch: 'IT-Лаборатория Сино',
        days: [0, 2, 4],
        startTime: '17:30',
        durationMin: 90,
        endTime: '19:00',
        scheduleLabel: 'Пн, Ср, Пт',
        membersCount: 4,
        capacity: 10,
        gradeScale: 5,
        students: students402,
      ),
    ];
    _budgetsByGroup[401] = const PointBudget(
      groupId: 401,
      period: 'week',
      amount: 600,
      spent: 150,
      remaining: 450,
    );
    _budgetsByGroup[402] = const PointBudget(
      groupId: 402,
      period: 'month',
      amount: 1000,
      spent: 200,
      remaining: 800,
    );
    _schemesByCenter[4] = const [
      SalaryScheme(
        id: 41,
        teacherId: 1,
        groupId: 401,
        groupName: 'Олимпиадная информатика C++/Python',
        type: 'fixed',
        rateDirams: 11000,
        percent: 0,
        lessonPriceDirams: 0,
      ),
      SalaryScheme(
        id: 42,
        teacherId: 1,
        groupId: 402,
        groupName: 'Data Science & AI Teens',
        type: 'perhead',
        rateDirams: 2800,
        percent: 0,
        lessonPriceDirams: 0,
      ),
    ];
    _teachingSeed.rateCards[4] = const [
      RateCard(
        id: 41,
        centerId: 4,
        course: 'Олимпиадное программирование',
        terms: RateTerms(type: 'fixed', rateDirams: 11000),
      ),
      RateCard(
        id: 42,
        centerId: 4,
        course: 'Анализ данных на Python',
        terms: RateTerms(type: 'perhead', rateDirams: 2800),
      ),
    ];
    _accrualsByCenter[4] = [
      SalaryAccrual(
        id: 496,
        teacherId: 1,
        lessonId: 201,
        amountDirams: 11000,
        schemeType: 'fixed',
        detail: 'Олимпиадная информатика C++/Python · вводный практикум',
        at: now.subtract(const Duration(days: 2)),
        course: 'Олимпиадное программирование',
        branch: 'Кампус Исмоили Сомони',
      ),
    ];
  }

  @override
  Future<List<BranchPoint>> listBranches(int centerId,
      {required String token}) async {
    return _branchesByCenter[centerId] ?? const [];
  }

  @override
  Future<List<TeacherGroup>> listTeacherGroups(int centerId, int teacherId,
      {required String token}) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    return groups.map((g) {
      final updatedStudents = g.students
          .map((s) => GroupStudent(
                id: s.id,
                name: s.name,
                coin: _studentCoins[s.id] ?? s.coin,
              ))
          .toList();
      return TeacherGroup(
        id: g.id,
        name: g.name,
        course: g.course,
        branch: g.branch,
        days: g.days,
        startTime: g.startTime,
        durationMin: g.durationMin,
        endTime: g.endTime,
        scheduleLabel: g.scheduleLabel,
        membersCount: updatedStudents.length,
        capacity: g.capacity,
        isSubstitution: g.isSubstitution,
        gradeScale: g.gradeScale,
        students: updatedStudents,
        courseId: g.courseId,
      );
    }).toList();
  }

  @override
  Future<TeacherGroup> setGroupCourse({
    required int centerId,
    required int groupId,
    int? courseId,
    bool copyHomework = false,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId];
    final idx = groups?.indexWhere((g) => g.id == groupId) ?? -1;
    if (groups == null || idx < 0) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Группа не найдена');
    }
    final group = groups[idx];
    if (courseId == null) {
      final updated = group.withCourse(clearCourse: true);
      groups[idx] = updated;
      return updated;
    }
    final personalMatches =
        _courses.myCourses().where((c) => c.id == courseId && c.canAttach);
    final catalogMatches = _courses
        .centerCourses(centerId)
        .where((c) => c.id == courseId && c.allowed && !c.isMineInCenter);
    final picked = personalMatches.isNotEmpty
        ? personalMatches.first
        : catalogMatches.isNotEmpty
            ? catalogMatches.first
            : null;
    if (picked == null) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Этот курс нельзя привязать к выбранной группе',
        fields: {
          'courseId':
              'Выберите активный личный курс или разрешённый курс каталога этого центра',
        },
      );
    }
    final updated = group.withCourse(
        courseId: picked.id, courseTitle: picked.title);
    groups[idx] = updated;
    _materials.syncGroupCourse(centerId, updated, picked);
    return updated;
  }

  @override
  Future<List<LessonSlot>> listScheduleSlots({
    required int centerId,
    required int teacherId,
    required String fromDate,
    required String toDate,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    final from = DateTime.parse(fromDate);
    final to = DateTime.parse(toDate);
    final slots = <LessonSlot>[];

    for (final g in groups) {
      for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
        final weekdayIdx = (d.weekday + 6) % 7; // Пн=0..Вс=6
        final dateStr =
            '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
        final key = '${g.id}|$dateStr';
        final storedId = _lessonKeyToId[key];
        final storedLesson = storedId != null ? _lessonsById[storedId] : null;
        if (!g.days.contains(weekdayIdx) && storedLesson == null) {
          continue;
        }
        slots.add(LessonSlot(
          groupId: g.id,
          groupName: g.name,
          courseName: g.course,
          branchName: g.branch,
          date: dateStr,
          weekday: weekdayIdx,
          startTime: storedLesson?.startTime ?? g.startTime,
          durationMin: g.durationMin,
          status: storedLesson?.status ?? 'planned',
          lessonId: storedLesson?.id,
          adHoc: storedLesson?.adHoc ?? false,
          stored: storedLesson != null,
          isSubstitution: g.isSubstitution,
          openedAt: storedLesson?.openedAt,
        ));
      }
    }

    slots.sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : a.startTime.compareTo(b.startTime);
    });
    return slots;
  }

  @override
  Future<LessonDto> openLesson({
    required int centerId,
    required int groupId,
    required String date,
    int? teacherId,
    bool adHoc = false,
    required String token,
  }) async {
    final key = '$groupId|$date';
    final existingId = _lessonKeyToId[key];
    if (existingId != null) {
      return _lessonsById[existingId]!;
    }
    final groups = _groupsByCenter[centerId] ?? const [];
    final g = groups.firstWhere(
      (item) => item.id == groupId,
      orElse: () => throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Группа не найдена',
      ),
    );
    final parsedDate = DateTime.parse(date);
    final weekdayIdx = (parsedDate.weekday + 6) % 7;
    final onSchedule = g.days.contains(weekdayIdx);
    if (!onSchedule && !adHoc) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Эта дата не по расписанию группы',
        fields: {'date': 'Отметьте внеплановое занятие'},
      );
    }

    _nextLessonId++;
    final lesson = LessonDto(
      id: _nextLessonId,
      groupId: groupId,
      teacherId: teacherId ?? 1,
      date: date,
      startTime: g.startTime,
      durationMin: g.durationMin,
      status: 'planned',
      adHoc: !onSchedule,
    );
    _lessonsById[lesson.id] = lesson;
    _lessonKeyToId[key] = lesson.id;
    _attendanceByLesson[lesson.id] = g.students
        .map((s) => AttendanceEntry(
              studentId: s.id,
              name: s.name,
              status: AttendanceStatus.absent,
            ))
        .toList();
    return lesson;
  }

  @override
  Future<LessonDetail> getLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final lesson = _lessonsById[lessonId];
    if (lesson == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Занятие не найдено',
      );
    }
    return LessonDetail(
      lesson: lesson,
      students: List<AttendanceEntry>.from(
        _attendanceByLesson[lessonId] ?? const [],
      ),
    );
  }

  static bool isNegativeBehaviorTag(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('мешал') ||
        lower.contains('не делал') ||
        lower.contains('отвлека') ||
        lower.contains('телефон') ||
        lower.contains('без тетрад') ||
        lower.contains('ушёл') ||
        lower.contains('ушел') ||
        lower.contains('наруш') ||
        lower.contains('disrupt') ||
        lower.contains('distract') ||
        lower.contains('no hw') ||
        lower.contains('no notebook') ||
        lower.contains('left early');
  }

  void _upsertChildGrade(
    int studentId,
    StudentGradeItem item,
    String lastStatusText,
  ) {
    final idx = _parentChildren.indexWhere((c) => c.id == studentId);
    if (idx < 0) return;
    final cur = _parentChildren[idx];
    final nextGrades = List<StudentGradeItem>.from(cur.recentGrades);
    nextGrades.removeWhere(
      (g) => g.topic == item.topic && g.dateLabel == item.dateLabel,
    );
    nextGrades.insert(0, item);
    _parentChildren[idx] = ParentChildSummary(
      id: cur.id,
      name: cur.name,
      groupName: cur.groupName,
      branchName: cur.branchName,
      coins: cur.coins,
      attendancePct: cur.attendancePct,
      lessonsLeft: cur.lessonsLeft,
      lastStatus: lastStatusText,
      recentGrades: nextGrades,
      age: cur.age,
      isShadowProfile: cur.isShadowProfile,
    );
  }

  void _updateChildLastStatus(int studentId, String lastStatusText) {
    final idx = _parentChildren.indexWhere((c) => c.id == studentId);
    if (idx < 0) return;
    final cur = _parentChildren[idx];
    _parentChildren[idx] = ParentChildSummary(
      id: cur.id,
      name: cur.name,
      groupName: cur.groupName,
      branchName: cur.branchName,
      coins: cur.coins,
      attendancePct: cur.attendancePct,
      lessonsLeft: cur.lessonsLeft,
      lastStatus: lastStatusText,
      recentGrades: cur.recentGrades,
      age: cur.age,
      isShadowProfile: cur.isShadowProfile,
    );
  }

  void _syncAttendanceEffects(
    int centerId,
    LessonDto lesson,
    List<AttendanceEntry> entries,
  ) {
    final groups = _groupsByCenter[centerId] ?? const [];
    TeacherGroup? group;
    for (final g in groups) {
      if (g.id == lesson.groupId) {
        group = g;
        break;
      }
    }
    final groupName = group?.name ?? 'Группа #${lesson.groupId}';
    final branchName = group?.branch ?? 'Филиал Центр (Рудаки)';
    final maxGrade = group?.gradeScale ?? 5;
    final topicLabel =
        lesson.topic.isNotEmpty ? lesson.topic : 'Занятие ${lesson.date}';
    final timeRange = '${lesson.startTime} (${lesson.durationMin} мин)';

    for (final e in entries) {
      final hasNeg = isNegativeBehaviorTag(e.tags);
      final recordId = 10000 + lesson.id;
      final records = _childAttendance.putIfAbsent(e.studentId, () => []);
      records.removeWhere((r) => r.id == recordId);
      records.insert(
        0,
        AttendanceRecordItem(
          id: recordId,
          childId: e.studentId,
          dateLabel: 'Сегодня',
          timeLabel: timeRange,
          subject: groupName,
          status: e.status.apiValue,
          lateMin: e.lateMin,
          grade: e.grade,
          maxGrade: maxGrade,
          tag: e.tags,
          hwStatus: e.hwStatus.apiValue,
          comment: e.comment,
          hasNegativeBehavior: hasNeg,
        ),
      );

      final statusText = switch (e.status) {
        AttendanceStatus.present => 'Был на занятии',
        AttendanceStatus.late => 'Опоздал на ${e.lateMin} мин',
        AttendanceStatus.absent => 'Отсутствовал на занятии',
        AttendanceStatus.excused => 'Уважительный пропуск',
      };
      final lastStatus = e.grade != null
          ? '$statusText · оценка ${e.grade}'
          : (e.tags.isNotEmpty ? '$statusText · ${e.tags}' : statusText);

      if (e.grade != null) {
        final gradeItem = StudentGradeItem(
          subject: groupName,
          topic: topicLabel,
          dateLabel: 'Сегодня',
          grade: e.grade!,
          maxGrade: maxGrade,
          tag: e.tags,
          gradeKind: e.gradeKind.apiValue,
          comment: e.comment,
        );
        if (e.studentId == 101) {
          _studentRecentGrades.removeWhere(
            (g) => g.topic == gradeItem.topic && g.dateLabel == 'Сегодня',
          );
          _studentRecentGrades.insert(0, gradeItem);
        }
        _upsertChildGrade(e.studentId, gradeItem, lastStatus);
      } else {
        _updateChildLastStatus(e.studentId, lastStatus);
      }

      // Уведомление родителю (для учеников, привязанных к родителю, или при значимом событии)
      final isParentTracked =
          _parentChildren.any((c) => c.id == e.studentId) || e.studentId == 101;
      final notable = e.status == AttendanceStatus.absent ||
          e.status == AttendanceStatus.late ||
          hasNeg ||
          e.hwStatus == HomeworkStatus.notDone ||
          e.grade != null ||
          e.comment.isNotEmpty;
      final parentKey =
          'p|${lesson.id}|${e.studentId}|${e.status.apiValue}|${e.lateMin}|${e.grade}|${e.hwStatus.apiValue}|${e.tags}|${e.comment}';
      if (isParentTracked && notable && _syncedIncidentKeys.add(parentKey)) {
        final details = <String>[
          groupName,
          statusText,
          if (e.grade != null) 'оценка ${e.grade}/$maxGrade',
          if (e.hwStatus == HomeworkStatus.done) 'ДЗ выполнено',
          if (e.hwStatus == HomeworkStatus.partial) 'ДЗ частично',
          if (e.hwStatus == HomeworkStatus.notDone) 'ДЗ не выполнено',
          if (e.tags.isNotEmpty) 'тег: ${e.tags}',
          if (e.comment.isNotEmpty) e.comment,
        ];
        _nextNotifId++;
        _notificationsByRole.putIfAbsent('parent', () => []).insert(
              0,
              AppNotification(
                id: _nextNotifId,
                title: hasNeg
                    ? 'Внимание: ${e.name} (${e.tags})'
                    : '${e.name}: $statusText',
                body: details.join(' · '),
                kind: 'lesson',
                createdAt: DateTime.now(),
              ),
            );
      }

      // Автосигналы для центра (center_admin / owner)
      String? incidentKind;
      String severity = 'medium';
      String incidentTitle = '';
      if (e.status == AttendanceStatus.absent) {
        incidentKind = 'absent';
        severity = 'high';
        incidentTitle = 'Пропуск занятия без предупреждения';
      } else if (hasNeg) {
        incidentKind = 'behavior';
        severity = 'high';
        incidentTitle = 'Поведение на уроке: ${e.tags}';
      } else if (e.status == AttendanceStatus.late && e.lateMin >= 10) {
        incidentKind = 'late';
        severity = 'medium';
        incidentTitle = 'Опоздание на ${e.lateMin} мин';
      } else if (e.hwStatus == HomeworkStatus.notDone) {
        incidentKind = 'homework';
        severity = 'medium';
        incidentTitle = 'Не выполнено домашнее задание';
      } else if (e.reportToCenter) {
        incidentKind =
            e.status == AttendanceStatus.late ? 'late' : 'behavior';
        severity = 'medium';
        incidentTitle = e.tags.isNotEmpty
            ? 'Сигнал преподавателя: ${e.tags}'
            : 'Сигнал преподавателя ($statusText)';
      }

      if (incidentKind != null) {
        final incKey = 'inc|${lesson.id}|${e.studentId}|$incidentKind';
        if (_syncedIncidentKeys.add(incKey)) {
          _nextIncidentId++;
          final details = <String>[
            '$groupName · $statusText',
            if (e.tags.isNotEmpty) e.tags,
            if (e.comment.isNotEmpty) e.comment,
          ].join(' · ');
          _centerIncidents.insert(
            0,
            CenterIncident(
              id: _nextIncidentId,
              studentId: e.studentId,
              studentName: e.name,
              groupName: groupName,
              branchName: branchName,
              teacherName: 'Бахтиёр Саидов',
              kind: incidentKind,
              severity: severity,
              title: incidentTitle,
              details: details,
              createdAt: DateTime.now(),
            ),
          );
          _nextNotifId++;
          _notificationsByRole.putIfAbsent('center_admin', () => []).insert(
                0,
                AppNotification(
                  id: _nextNotifId,
                  title: '${e.name}: $incidentTitle',
                  body: details,
                  kind: 'lesson',
                  createdAt: DateTime.now(),
                ),
              );
        }
      }
    }
  }

  @override
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
    String? idempotencyKey,
  }) async {
    final lesson = _lessonsById[lessonId];
    if (lesson == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Занятие не найдено',
      );
    }
    for (final e in entries) {
      if (e.status == AttendanceStatus.late && e.lateMin < 1) {
        throw const ApiException(
          code: 'VALIDATION',
          message: 'Для статуса «Опоздал» укажите минуты',
          fields: {'lateMin': 'От 1 минуты'},
        );
      }
      if (e.grade != null && (e.grade! < 0 || e.grade! > 100)) {
        throw const ApiException(
          code: 'VALIDATION',
          message: 'Оценка должна быть в диапазоне 0..100',
          fields: {'grade': '0..100'},
        );
      }
    }
    _attendanceByLesson[lessonId] = List<AttendanceEntry>.from(entries);
    _syncAttendanceEffects(centerId, lesson, entries);
    return getLesson(centerId: centerId, lessonId: lessonId, token: token);
  }

  @override
  Future<LessonDto> updateLessonNotes({
    required int centerId,
    required int lessonId,
    required String topic,
    required String homework,
    required String token,
  }) async {
    final lesson = _lessonsById[lessonId];
    if (lesson == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Занятие не найдено',
      );
    }
    final updated = lesson.copyWith(
      topic: topic.trim(),
      homework: homework.trim(),
    );
    _lessonsById[lessonId] = updated;
    return updated;
  }

  @override
  Future<LessonDto> startLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final lesson = _lessonsById[lessonId];
    if (lesson == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Занятие не найдено',
      );
    }
    if (lesson.isConducted || lesson.openedAt != null) {
      return lesson; // Идемпотентность: повторный старт ничего не меняет.
    }
    final updated = lesson.copyWith(openedAt: DateTime.now());
    _lessonsById[lessonId] = updated;
    return updated;
  }

  @override
  Future<LessonDto> conductLesson({
    required int centerId,
    required int lessonId,
    required String token,
  }) async {
    final lesson = _lessonsById[lessonId];
    if (lesson == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Занятие не найдено',
      );
    }
    if (lesson.isConducted) {
      return lesson; // Идемпотентность
    }
    final updated = lesson.copyWith(
      status: 'conducted',
      conductedAt: DateTime.now(),
    );
    _lessonsById[lessonId] = updated;

    // Хук расчёта зарплаты при переводе занятия в «Проведён» (CTR-PAY-010)
    final marks = _attendanceByLesson[lessonId] ?? const [];
    _syncAttendanceEffects(centerId, updated, marks);

    final presentCount = marks
        .where((m) =>
            m.status == AttendanceStatus.present ||
            m.status == AttendanceStatus.late)
        .length;

    final schemes = _schemesByCenter[centerId] ?? const [];
    final scheme = schemes.firstWhere(
      (s) => s.groupId == lesson.groupId,
      orElse: () => SalaryScheme(
        id: 0,
        teacherId: lesson.teacherId ?? 1,
        groupId: lesson.groupId,
        type: 'fixed',
        rateDirams: 6000,
        percent: 0,
        lessonPriceDirams: 0,
      ),
    );

    final groups = _groupsByCenter[centerId] ?? const [];
    final matchedGroups = groups.where((g) => g.id == lesson.groupId);
    final groupName = matchedGroups.isNotEmpty
        ? matchedGroups.first.name
        : 'Группа #${lesson.groupId}';

    int amountDirams = 0;
    String detail = '';
    if (scheme.type == 'fixed') {
      amountDirams = scheme.rateDirams;
      detail = '$groupName · фикс. ставка за урок';
    } else if (scheme.type == 'perhead') {
      amountDirams = scheme.rateDirams * presentCount;
      detail =
          '$groupName · $presentCount присутств. × ${Dirams.format(scheme.rateDirams)}';
    } else if (scheme.type == 'revshare') {
      amountDirams =
          (scheme.lessonPriceDirams * presentCount * scheme.percent) ~/ 100;
      detail =
          '$groupName · ${scheme.percent}% от $presentCount × ${Dirams.format(scheme.lessonPriceDirams)}';
    }

    if (amountDirams > 0) {
      _nextAccrualId++;
      final list = _accrualsByCenter.putIfAbsent(centerId, () => []);
      list.insert(
        0,
        SalaryAccrual(
          id: _nextAccrualId,
          teacherId: lesson.teacherId ?? 1,
          lessonId: lesson.id,
          amountDirams: amountDirams,
          schemeType: scheme.type,
          detail: detail,
          at: DateTime.now(),
        ),
      );
    }

    return updated;
  }

  @override
  Future<PointBudget> getPointBudget({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    return _budgetsByGroup[groupId] ??
        PointBudget(
          groupId: groupId,
          period: 'week',
          amount: 0,
          spent: 0,
          remaining: 0,
        );
  }

  @override
  Future<int> grantPoints({
    required int centerId,
    required int groupId,
    required int studentId,
    required int amount,
    required String reason,
    int? lessonId,
    required String token,
    String? idempotencyKey,
  }) async {
    final trimmedReason = reason.trim();
    final fields = <String, String>{};
    if (amount < 1 || amount > 10000) {
      fields['amount'] = 'Количество — целое число от 1 до 10 000';
    }
    if (trimmedReason.runes.length < 5) {
      fields['reason'] = 'Минимум 5 символов';
    }
    if (fields.isNotEmpty) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Проверьте данные начисления',
        fields: fields,
      );
    }

    final budget = _budgetsByGroup[groupId];
    if (budget == null) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Сначала администратор должен задать бюджет баллов группы',
      );
    }
    if (amount > budget.remaining) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Превышен бюджет баллов группы: доступно ${budget.remaining}',
        fields: {'amount': 'Недостаточно бюджета'},
      );
    }

    final newBudget = PointBudget(
      groupId: budget.groupId,
      period: budget.period,
      amount: budget.amount,
      spent: budget.spent + amount,
      remaining: budget.remaining - amount,
    );
    _budgetsByGroup[groupId] = newBudget;
    _studentCoins[studentId] = (_studentCoins[studentId] ?? 0) + amount;

    var studentName = 'Ученик #$studentId';
    for (final g in (_groupsByCenter[centerId] ?? const <TeacherGroup>[])) {
      for (final st in g.students) {
        if (st.id == studentId) {
          studentName = st.name;
          break;
        }
      }
    }
    _nextTxId++;
    _pointTxByGroup.putIfAbsent(groupId, () => []).insert(
          0,
          PointTransaction(
            id: _nextTxId,
            groupId: groupId,
            studentId: studentId,
            studentName: studentName,
            amount: amount,
            reason: trimmedReason,
            createdAt: DateTime.now(),
          ),
        );
    return newBudget.remaining;
  }

  @override
  Future<int> grantPointsBatch({
    required int centerId,
    required int groupId,
    required List<int> studentIds,
    required int amountPerStudent,
    required String reason,
    int? lessonId,
    required String token,
  }) async {
    final uniqueIds = studentIds.toSet().toList();
    final trimmedReason = reason.trim();
    final fields = <String, String>{};
    if (uniqueIds.isEmpty) {
      fields['students'] = 'Выберите хотя бы одного ученика';
    }
    if (amountPerStudent < 1 || amountPerStudent > 10000) {
      fields['amount'] = 'Количество — целое число от 1 до 10 000';
    }
    if (trimmedReason.runes.length < 5) {
      fields['reason'] = 'Минимум 5 символов';
    }
    if (fields.isNotEmpty) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Проверьте данные начисления',
        fields: fields,
      );
    }

    final budget = _budgetsByGroup[groupId];
    if (budget == null) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Сначала администратор должен задать бюджет баллов группы',
      );
    }
    final totalNeeded = uniqueIds.length * amountPerStudent;
    if (totalNeeded > budget.remaining) {
      throw ApiException(
        code: 'VALIDATION',
        message:
            'Превышен лимит баллов группы: нужно $totalNeeded, доступно ${budget.remaining}',
        fields: {'amount': 'Недостаточно лимита группы'},
      );
    }

    var remaining = budget.remaining;
    for (final studentId in uniqueIds) {
      remaining = await grantPoints(
        centerId: centerId,
        groupId: groupId,
        studentId: studentId,
        amount: amountPerStudent,
        reason: trimmedReason,
        lessonId: lessonId,
        token: token,
      );
    }
    return remaining;
  }

  @override
  Future<List<PointTransaction>> listPointTransactions({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    return List<PointTransaction>.from(_pointTxByGroup[groupId] ?? const []);
  }

  @override
  Future<List<LessonMaterial>> listMaterials({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    if (groupId == 0) {
      return _materialsByGroup.values.expand((e) => e).toList();
    }
    return List<LessonMaterial>.from(_materialsByGroup[groupId] ?? const []);
  }

  @override
  Future<List<LessonMaterial>> listMyMaterials({
    required int centerId,
    required String token,
  }) async {
    // Демо-данные привязаны к группе 10 демо-центра; для других центров берём центр 1.
    final own = await listMaterials(centerId: centerId, groupId: 10, token: token);
    if (own.isNotEmpty) return own;
    return listMaterials(centerId: 1, groupId: 10, token: token);
  }

  @override
  Future<LessonMaterial> addMaterial({
    required int centerId,
    required int groupId,
    int? lessonId,
    required String title,
    required String kind,
    required String urlOrSize,
    String textContent = '',
    String attachmentName = '',
    required String token,
  }) async {
    if (title.trim().length < 3) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Название материала — минимум 3 символа',
        fields: {'title': 'Минимум 3 символа'},
      );
    }
    final cleanText = textContent.trim();
    final cleanAttach = attachmentName.trim();
    final cleanUrlOrSize = urlOrSize.trim();
    final pages = cleanText.isNotEmpty
        ? cleanText
            .split(RegExp(r'\n{2,}'))
            .map((p) => p.trim())
            .where((p) => p.isNotEmpty)
            .toList()
        : <String>[
            if (cleanUrlOrSize.isNotEmpty) 'Ресурс: $cleanUrlOrSize',
            if (cleanAttach.isNotEmpty) 'Файл: $cleanAttach',
          ];

    _nextMaterialId++;
    final mat = LessonMaterial(
      id: _nextMaterialId,
      groupId: groupId,
      lessonId: lessonId,
      title: title.trim(),
      kind: kind,
      urlOrSize: cleanUrlOrSize.isEmpty
          ? (kind == 'text'
              ? 'Текст · Конспект'
              : (cleanAttach.isNotEmpty ? cleanAttach : 'PDF · Вложение'))
          : cleanUrlOrSize,
      summary: cleanText.isNotEmpty
          ? (cleanText.length > 110
              ? '${cleanText.substring(0, 110)}...'
              : cleanText)
          : (cleanAttach.isNotEmpty ? 'Файл: $cleanAttach' : ''),
      textContent: cleanText,
      attachmentName: cleanAttach,
      pages: pages,
      createdAt: DateTime.now(),
    );
    _materialsByGroup.putIfAbsent(groupId, () => []).insert(0, mat);

    for (final role in ['student', 'parent']) {
      _nextNotifId++;
      _notificationsByRole.putIfAbsent(role, () => []).insert(
            0,
            AppNotification(
              id: _nextNotifId,
              title: 'Новый материал: ${mat.title}',
              body: mat.urlOrSize,
              kind: 'lesson',
              createdAt: DateTime.now(),
            ),
          );
    }
    return mat;
  }

  @override
  Future<List<TeacherTest>> listTests(int centerId,
      {required String token}) async {
    return List<TeacherTest>.from(_testsByCenter[centerId] ?? const []);
  }

  @override
  Future<List<TeacherTest>> listMyTests({
    required int centerId,
    required String token,
  }) async {
    final all = await listTests(centerId, token: token);
    final groups = _groupsByCenter[centerId] ?? const <TeacherGroup>[];
    if (groups.isEmpty) return all;
    // Определяем группу ученика (#101 в демо-центре, иначе первая группа центра).
    final mineIds = <int>{
      for (final g in groups)
        if (g.students.any((st) => st.id == 101)) g.id,
    };
    final targetGroupId = mineIds.isNotEmpty ? mineIds.first : groups.first.id;
    return [
      for (final t in all)
        if (t.groupId == null || t.groupId == targetGroupId) t,
    ];
  }

  @override
  Future<TeacherTest> createTest({
    required int centerId,
    int? groupId,
    int? lessonId,
    required String title,
    required List<TestQuestion> questions,
    required String token,
  }) async {
    final trimmed = title.trim();
    if (trimmed.runes.length < 3 || trimmed.runes.length > 120) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Название теста — от 3 до 120 символов',
        fields: {'title': '3..120 символов'},
      );
    }
    if (questions.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Добавьте хотя бы один вопрос',
        fields: {'questions': 'Минимум один вопрос'},
      );
    }
    for (final q in questions) {
      if (q.text.trim().isEmpty || q.options.length < 2) {
        throw const ApiException(
          code: 'VALIDATION',
          message: 'У каждого вопроса должен быть текст и минимум 2 варианта',
        );
      }
      if (q.correct < 0 || q.correct >= q.options.length) {
        throw const ApiException(
          code: 'VALIDATION',
          message: 'Неверный индекс правильного ответа',
        );
      }
    }
    _nextTestId++;
    final created = TeacherTest(
      id: _nextTestId,
      groupId: groupId,
      lessonId: lessonId,
      title: trimmed,
      questions: questions,
    );
    _testsByCenter.putIfAbsent(centerId, () => []).insert(0, created);
    return created;
  }

  @override
  Future<List<SalaryScheme>> listSalarySchemes({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    return List<SalaryScheme>.from(_schemesByCenter[centerId] ?? const []);
  }

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    final all = _accrualsByCenter[centerId] ?? const <SalaryAccrual>[];
    if (fromDate == null && toDate == null) {
      return List<SalaryAccrual>.from(all);
    }
    final from = fromDate == null ? null : DateTime.parse(fromDate);
    final to = toDate == null
        ? null
        : DateTime.parse(toDate).add(const Duration(days: 1));
    return all
        .where((a) =>
            (from == null || !a.at.isBefore(from)) &&
            (to == null || a.at.isBefore(to)))
        .toList();
  }

  @override
  Future<AccrualPage> listSalaryAccrualsPage({
    int? centerId,
    required int teacherId,
    required AccrualFilters filters,
    int page = 1,
    int pageSize = 15,
    required String token,
  }) async {
    // Без явного центра — только центры, где аккаунт состоит (непринятое приглашение данных не открывает).
    final memberCenters = _memberships.map((m) => m.tenantId).toSet();
    final ids = centerId != null
        ? [centerId]
        : _accrualsByCenter.keys.where(memberCenters.contains).toList();
    final rows = <CenterAccrual>[
      for (final id in ids)
        for (final a in _accrualsByCenter[id] ?? const <SalaryAccrual>[])
          CenterAccrual(
            centerId: id,
            centerName: MockTeachingSeed.centerNames[id] ?? '#$id',
            accrual: a,
          ),
    ];
    return queryAccruals(rows, filters, page: page, pageSize: pageSize);
  }

  @override
  Future<List<RateCard>> listRateCards({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    return List<RateCard>.from(_teachingSeed.rateCards[centerId] ?? const []);
  }

  static const List<String> _ruMonths = [
    'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль',
    'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
  ];

  String _periodLabel(DateTime d) => '${_ruMonths[d.month - 1]} ${d.year}';

  /// Ручные записи центра (премии, авансы, штрафы) всех месяцев: единый источник
  /// для ведомости и для демо-выплат.
  List<SalaryAdjustment> _seedAdjustmentsOf(int centerId) =>
      buildSeedAdjustments(
        DateTime.now(),
        centerId,
        (y, m) => (_accrualsByCenter[centerId] ?? const <SalaryAccrual>[])
            .where((x) => x.at.year == y && x.at.month == m)
            .fold<int>(0, (sum, x) => sum + x.amountDirams),
      );

  /// Демо-история выплат, согласованная с ведомостями.
  ///
  /// Каждый прошлый месяц с начислениями выплачен ровно на сумму «к выплате»
  /// этого месяца (начислено + премии − аванс − штрафы, не меньше нуля); один
  /// месяц (центр 1, прошлый) выплачен частично (около 70%, целыми сомони) для
  /// демонстрации статуса. Текущий месяц без выплат («ожидает»). Способ
  /// чередуется: наличными в центре и на карту. Суммы целые, данные
  /// детерминированы (зависят только от текущей даты и начислений).
  void _seedPayoutsIfNeeded(int teacherId) {
    if (_payoutsSeeded) return;
    _payoutsSeeded = true;
    final now = DateTime.now();
    final currentIndex = now.year * 12 + now.month - 1;
    final centers = _accrualsByCenter.keys.toList()..sort();
    for (final centerId in centers) {
      final byMonth = <int, int>{};
      for (final a in _accrualsByCenter[centerId]!) {
        final i = a.at.year * 12 + a.at.month - 1;
        byMonth[i] = (byMonth[i] ?? 0) + a.amountDirams;
      }
      final adjustments = _seedAdjustmentsOf(centerId);
      final months = byMonth.keys.where((i) => i < currentIndex).toList()
        ..sort();
      for (final i in months) {
        final back = currentIndex - i;
        final month = DateTime(i ~/ 12, i % 12 + 1, 1);
        var net = byMonth[i]!;
        for (final adj in adjustments) {
          if (adj.date.year == month.year && adj.date.month == month.month) {
            net += adj.signedDirams;
          }
        }
        final payable = net > 0 ? net : 0;
        if (payable == 0) continue;
        // Частично выплачен один месяц: прошлый месяц центра 1.
        final partial = centerId == 1 && back == 1;
        final amount =
            partial ? (payable * 70 ~/ 100) ~/ 100 * 100 : payable;
        if (amount <= 0) continue;
        // Способ чередуется по месяцам и центрам.
        final cash = (back + centerId) % 2 == 0;
        // Карта центра 2 за прошлый месяц — «•••• 4821», остальные — «•• 4417».
        final requisites =
            cash ? '' : (centerId == 2 && back == 1 ? '•••• 4821' : '•• 4417');
        var paidAt = DateTime(month.year, month.month + 1, centerId == 2 ? 7 : 5);
        final today = DateTime(now.year, now.month, now.day);
        if (paidAt.isAfter(today)) paidAt = today;
        _payouts.add(SalaryPayout(
          id: _nextPayoutId++,
          centerId: centerId,
          periodLabel: _periodLabel(month),
          amountDirams: amount,
          channel: cash ? PayoutChannel.cashCenter : PayoutChannel.card,
          requisites: requisites,
          paidAt: paidAt,
        ));
      }
    }
  }

  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async {
    _seedPayoutsIfNeeded(teacherId);
    final list = _payouts.where((p) => p.centerId == centerId).toList()
      ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    return list;
  }

  @override
  Future<SalaryPayout> emulateTeacherPayout({
    required int centerId,
    required int teacherId,
    required String periodLabel,
    required int amountDirams,
    required PayoutChannel channel,
    required String requisites,
    required String token,
  }) async {
    _seedPayoutsIfNeeded(teacherId);
    // Идемпотентность по периоду: повторная выплата за тот же месяц не дублируется.
    final existing = _payouts.where(
        (p) => p.centerId == centerId && p.periodLabel == periodLabel);
    if (existing.isNotEmpty) return existing.first;
    final payout = SalaryPayout(
      id: _nextPayoutId++,
      centerId: centerId,
      periodLabel: periodLabel,
      amountDirams: amountDirams,
      channel: channel,
      requisites: requisites,
      paidAt: DateTime.now(),
    );
    _payouts.add(payout);
    return payout;
  }

  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async =>
      [
        for (final a in _seedAdjustmentsOf(centerId))
          if (a.date.year == year && a.date.month == month) a,
      ];

  // --- Материалы (данные: MockMaterialStore) ---

  @override
  Future<ContentPage> listContentPage({
    required int centerId,
    required ContentQuery query,
    int page = 1,
    int pageSize = 10,
    required String token,
  }) async =>
      _materials.page(centerId, query, page: page, pageSize: pageSize);

  @override
  Future<List<Topic>> listTopics({
    required int centerId,
    int? groupId,
    required String token,
  }) async =>
      _materials.topicsOf(centerId, groupId: groupId);

  @override
  Future<List<Topic>> listMyTopics({
    required int centerId,
    required String token,
  }) async {
    final own = _materials.topicsOf(centerId, groupId: 10);
    if (own.isNotEmpty) return own;
    return _materials.topicsOf(1, groupId: 10);
  }

  @override
  Future<CourseTest?> findCourseTestById({
    required int testId,
    required String token,
  }) async =>
      _courses.findTestById(testId);

  @override
  Future<Topic> createTopic({
    required int centerId,
    required int groupId,
    required String title,
    String? lessonDate,
    int? lessonId,
    bool sequentialUnlock = false,
    required String token,
  }) async =>
      _materials.createTopic(centerId,
          groupId: groupId,
          title: title,
          lessonDate: lessonDate,
          lessonId: lessonId,
          sequentialUnlock: sequentialUnlock);

  @override
  Future<Topic> updateTopic({
    required int centerId,
    required int topicId,
    String? title,
    String? lessonDate,
    int? lessonId,
    bool clearLesson = false,
    bool? sequentialUnlock,
    required String token,
  }) async =>
      _materials.updateTopic(centerId, topicId,
          title: title,
          lessonDate: lessonDate,
          lessonId: lessonId,
          clearLesson: clearLesson,
          sequentialUnlock: sequentialUnlock);

  @override
  Future<Topic> copyTopicToGroup({
    required int centerId,
    required int topicId,
    required int targetGroupId,
    required String token,
  }) async =>
      _materials.copyTopic(centerId, topicId, targetGroupId);

  @override
  Future<ContentItem> saveContentItem({
    required int centerId,
    required ContentItem item,
    required String token,
  }) async =>
      _materials.saveItem(centerId, item);

  @override
  Future<ContentItem> updateQuizGroupConfig({
    required int centerId,
    required int itemId,
    required QuizGroupConfig config,
    required String token,
  }) async =>
      _materials.updateQuizConfig(centerId, itemId, config);

  @override
  Future<ContentItem> toggleQuizGroupCopy({
    required int centerId,
    required int itemId,
    required bool asCopy,
    required String token,
  }) async =>
      _materials.toggleQuizCopy(centerId, itemId, asCopy);

  @override
  Future<ContentItem> setContentStatus({
    required int centerId,
    required int itemId,
    required PublishStatus status,
    DateTime? openAt,
    required String token,
  }) async =>
      _materials.setStatus(centerId, itemId, status, openAt: openAt);

  @override
  Future<ContentItem> duplicateContentItem({
    required int centerId,
    required int itemId,
    required String copySuffix,
    required String token,
  }) async {
    final copy = _materials.duplicate(centerId, itemId, suffix: copySuffix);
    _materialContent.copyContent(centerId, itemId, copy.id);
    return copy;
  }

  @override
  Future<MaterialDetail> getMaterialContent({
    required int centerId,
    required int itemId,
    required String token,
  }) async {
    try {
      return _materialContent.detail(centerId, itemId);
    } on ApiException {
      if (centerId != 1) return _materialContent.detail(1, itemId);
      rethrow;
    }
  }

  @override
  Future<MaterialVersion> saveMaterialContent({
    required int centerId,
    required int itemId,
    required MaterialEdit edit,
    required String token,
  }) async =>
      _materialContent.save(centerId, itemId, edit);

  @override
  Future<List<MaterialVersion>> listMaterialVersions({
    required int centerId,
    required int itemId,
    required String token,
  }) async =>
      _materialContent.versions(centerId, itemId);

  @override
  Future<MaterialVersion> restoreMaterialVersion({
    required int centerId,
    required int itemId,
    required int versionNumber,
    required String token,
  }) async =>
      _materialContent.restore(centerId, itemId, versionNumber);

  @override
  Future<List<AssignmentSubmission>> listAssignmentSubmissions({
    required int centerId,
    required int itemId,
    required String token,
  }) async =>
      _materials.submissionsOf(centerId, itemId);

  @override
  Future<List<AssignmentReviewItem>> listPendingAssignmentReviews({
    required int centerId,
    required String token,
  }) async =>
      _materials.pendingSubmissions(centerId);

  @override
  Future<AssignmentSubmission> gradeAssignmentSubmission({
    required int centerId,
    required int submissionId,
    required int points,
    String comment = '',
    required String token,
  }) async =>
      _materials.grade(centerId, submissionId, points, comment);

  // --- Курсы, тесты с автопроверкой и ручная проверка (данные: MockCourseStore) ---

  @override
  Future<List<Course>> listMyCourses({
    required int teacherId,
    required String token,
  }) async =>
      _courses.myCourses();

  @override
  Future<List<Course>> listCenterCourses({
    required int centerId,
    required String token,
  }) async =>
      _courses.centerCourses(centerId);

  @override
  Future<Course> createCourse({
    required int teacherId,
    required String authorName,
    required String title,
    required String description,
    required String subject,
    required String level,
    required String token,
  }) async =>
      _courses.create(
        teacherId: teacherId,
        author: authorName,
        title: title,
        description: description,
        subject: subject,
        level: level,
        now: DateTime.now(),
      );

  @override
  Future<LessonMaterial> addCourseMaterial({
    required int courseId,
    required String title,
    required String kind,
    required String urlOrSize,
    required String token,
  }) async =>
      _courses.addMaterial(
        courseId: courseId,
        title: title,
        kind: kind,
        urlOrSize: urlOrSize,
        now: DateTime.now(),
      );

  @override
  Future<CourseTest> createCourseTest({
    required int courseId,
    required String title,
    required GradingMode mode,
    required List<QuizQuestion> questions,
    required String token,
  }) async =>
      _courses.addTest(
        courseId: courseId,
        title: title,
        mode: mode,
        questions: questions,
      );

  @override
  Future<Course> transferCourseToCenter({
    required int courseId,
    required int centerId,
    required String token,
  }) async =>
      _courses.transfer(
        courseId: courseId,
        centerId: centerId,
        teacherCenterIds: {
          for (final m in _memberships)
            if (m.role == 'teacher') m.tenantId,
        },
        now: DateTime.now(),
      );

  @override
  Future<CourseSection> addCourseSection({
    required int courseId,
    required String title,
    required String token,
  }) async =>
      _courses.addSection(courseId: courseId, title: title);

  void _syncCourseToAttachedGroups(int courseId) {
    final updatedCourse = _courses.courseById(courseId);
    if (updatedCourse == null) return;
    for (final e in _groupsByCenter.entries) {
      for (final g in e.value) {
        if (g.courseId == courseId) {
          _materials.syncGroupCourse(e.key, g, updatedCourse);
        }
      }
    }
  }

  @override
  Future<CourseLesson> addCourseLesson({
    required int courseId,
    required String sectionId,
    required String title,
    String dur = '45 мин',
    required String token,
  }) async {
    final created = _courses.addLesson(
      courseId: courseId,
      sectionId: sectionId,
      title: title,
      dur: dur,
    );
    _syncCourseToAttachedGroups(courseId);
    return created;
  }

  @override
  Future<CourseLessonItem> addCourseLessonItem({
    required int courseId,
    required String sectionId,
    required String lessonId,
    required MaterialUiType uiType,
    required String title,
    String meta = '',
    int? quizId,
    required String token,
  }) async {
    final created = _courses.addLessonItem(
      courseId: courseId,
      sectionId: sectionId,
      lessonId: lessonId,
      uiType: uiType,
      title: title,
      meta: meta,
      quizId: quizId,
    );
    _syncCourseToAttachedGroups(courseId);
    return created;
  }

  @override
  Future<CourseTest> updateCourseTestMode({
    required int courseId,
    required int testId,
    required QuizSelectionMode selectionMode,
    int? questionCount,
    required String token,
  }) async =>
      _courses.updateTestMode(
        courseId: courseId,
        testId: testId,
        selectionMode: selectionMode,
        questionCount: questionCount,
      );

  @override
  Future<Course> setCourseArchived({
    required int courseId,
    required bool archived,
    required String token,
  }) async =>
      _courses.setArchived(courseId: courseId, archived: archived);

  @override
  Future<List<TeacherChatPreview>> listTeacherChats({
    required int teacherId,
    required String token,
  }) async =>
      _teacherChats.previews();

  /// История чатов хранится в памяти экземпляра репозитория.
  late final MockTeacherChatStore _teacherChats = MockTeacherChatStore(
    groups: () => [for (final l in _groupsByCenter.values) ...l],
  );

  @override
  Future<List<TeacherChatMessage>> listTeacherChatMessages({
    required int chatId,
    required String token,
  }) async =>
      _teacherChats.messages(chatId);

  @override
  Future<TeacherChatMessage> sendTeacherChatMessage({
    required int chatId,
    required String text,
    required String idempotencyKey,
    required String token,
  }) async =>
      _teacherChats.send(chatId, text, idempotencyKey);

  @override
  Future<void> markTeacherChatRead({
    required int chatId,
    required String token,
  }) async =>
      _teacherChats.markRead(chatId);

  @override
  Future<List<TeacherChatContact>> listTeacherChatContacts({
    required int teacherId,
    required String token,
  }) async =>
      _teacherChats.contacts();

  @override
  Future<List<ReviewItem>> listPendingReviews({
    required int teacherId,
    required String token,
  }) async =>
      _courses.pendingReviews();

  @override
  Future<ReviewItem> gradeManualAnswer({
    required int submissionId,
    required int questionIndex,
    required int points,
    required String token,
  }) async =>
      _courses.grade(
        submissionId: submissionId,
        questionIndex: questionIndex,
        points: points,
      );

  @override
  Future<QuizScore> submitQuizAttempt({
    required int testId,
    required String studentName,
    required List<QuizAnswer> answers,
    required String token,
  }) async =>
      _courses.submit(
        testId: testId,
        studentName: studentName,
        answers: answers,
        now: DateTime.now(),
      );

  @override
  Future<TestAttemptResult> submitTestAttempt({
    required int centerId,
    required int testId,
    required List<int> answers,
    required String token,
  }) async {
    final allTests = [
      ...(_testsByCenter[centerId] ?? const <TeacherTest>[]),
      ...(_testsByCenter[1] ?? const <TeacherTest>[]),
    ];
    final matches = allTests.where((t) => t.id == testId);
    if (matches.isEmpty) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Тест не найден',
      );
    }
    final test = matches.first;
    final total = test.questions.length;
    var correctCount = 0;
    for (var i = 0; i < total; i++) {
      if (i < answers.length && answers[i] == test.questions[i].correct) {
        correctCount++;
      }
    }
    final scorePct = total == 0 ? 0 : ((correctCount * 100) / total).round();
    final earned = scorePct >= 80
        ? 30
        : (scorePct >= 50 ? 15 : 5);
    _studentBonusCoins += earned;
    _studentPointHistory.insert(
      0,
      PointHistoryItem(
        id: 100 + _studentPointHistory.length,
        title: 'Тест: ${test.title}',
        reason: 'Автопроверка ($correctCount из $total · $scorePct%)',
        delta: earned,
        dateLabel: 'Сегодня',
      ),
    );
    return TestAttemptResult(
      testId: testId,
      totalQuestions: total,
      correctAnswers: correctCount,
      scorePct: scorePct,
      earnedCoins: earned,
      submittedAt: DateTime.now(),
      chosenAnswers: List<int>.from(answers),
      transferredToJournal: true,
    );
  }

  @override
  Future<List<AppNotification>> listNotifications({
    required int centerId,
    required String role,
    required String token,
  }) async {
    return List<AppNotification>.from(
      _notificationsByRole[role] ?? _notificationsByRole['teacher'] ?? const [],
    );
  }

  @override
  Future<void> markNotificationRead({
    required int centerId,
    required int notificationId,
    required String role,
    required String token,
  }) async {
    final list = _notificationsByRole[role];
    if (list == null) return;
    for (var i = 0; i < list.length; i++) {
      if (list[i].id == notificationId) {
        list[i] = list[i].copyWith(read: true);
      }
    }
  }

  @override
  Future<void> markAllNotificationsRead({
    required int centerId,
    required String role,
    required String token,
  }) async {
    final list = _notificationsByRole[role];
    if (list == null) return;
    for (var i = 0; i < list.length; i++) {
      list[i] = list[i].copyWith(read: true);
    }
  }

  @override
  Future<List<CatalogBranch>> listCatalogBranches({
    String? direction,
    int? childAge,
  }) async {
    return _catalogBranches.where((b) {
      if (direction != null &&
          direction.isNotEmpty &&
          !b.directions.contains(direction)) {
        return false;
      }
      if (childAge != null && (childAge < b.ageMin || childAge > b.ageMax)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<TrialLead> submitTrialLead({
    required int branchId,
    required String childName,
    required int childAge,
    required String direction,
    required String preferredTime,
    required String phone,
  }) async {
    final cleanName = childName.trim();
    final normPhone = _normalizePhone(phone);
    final fields = <String, String>{};
    if (cleanName.length < 2) {
      fields['childName'] = 'Укажите имя ученика';
    }
    if (childAge < 4 || childAge > 60) {
      fields['childAge'] = 'Возраст от 4 до 60 лет';
    }
    if (normPhone.length < 10) {
      fields['phone'] = 'Укажите телефон +992...';
    }
    if (fields.isNotEmpty) {
      throw ApiException(
        code: 'VALIDATION',
        message: 'Проверьте данные заявки',
        fields: fields,
      );
    }
    final branch = _catalogBranches.firstWhere(
      (b) => b.id == branchId,
      orElse: () => _catalogBranches.first,
    );
    _nextLeadId++;
    final lead = TrialLead(
      id: _nextLeadId,
      branchId: branch.id,
      centerName: branch.centerName,
      branchName: branch.branchName,
      childName: cleanName,
      childAge: childAge,
      direction: direction.trim().isEmpty
          ? branch.directions.first
          : direction.trim(),
      preferredTime: preferredTime.trim().isEmpty
          ? 'После 15:00'
          : preferredTime.trim(),
      phone: normPhone,
      status: 'new',
      createdAt: DateTime.now(),
    );
    _trialLeads.insert(0, lead);
    return lead;
  }

  @override
  Future<List<TrialLead>> listTrialLeads({required String token}) async {
    return List<TrialLead>.from(_trialLeads);
  }

  @override
  Future<TrialLead> updateTrialLeadStatus({
    required int centerId,
    required int leadId,
    required String status,
    required String token,
  }) async {
    final idx = _trialLeads.indexWhere((l) => l.id == leadId);
    if (idx < 0) {
      throw const ApiException(
        code: 'LEAD_NOT_FOUND',
        message: 'Заявка на пробный урок не найдена',
      );
    }
    final updated = _trialLeads[idx].copyWith(status: status);
    _trialLeads[idx] = updated;
    return updated;
  }

  @override
  Future<StudentDashboard> loadStudentDashboard({
    required int centerId,
    required String token,
  }) async {
    final coins = (180 + _studentBonusCoins - _studentRedeemedCoins).clamp(0, 999999);
    final xp = 420 + _studentBonusCoins * 2;
    return StudentDashboard(
      studentName: 'Алишер Рахимов',
      groupName: 'Python Junior A2',
      courseName: 'Python для подростков',
      branchName: 'Филиал Центр (Рудаки)',
      coins: coins,
      streakDays: 6,
      attendancePct: 94,
      nextLessonTime: 'Сегодня · 14:00–15:30',
      xp: xp,
      level: 4 + (_studentBonusCoins ~/ 100),
      levelTitle: 'Исследователь',
      age: 15,
      monthlyDebtDirams: paymentDebtOfChild(101),
      recentGrades: List<StudentGradeItem>.from(_studentRecentGrades),
    );
  }

  @override
  Future<List<ScheduleEventItem>> listStudentSchedule({
    required int centerId,
    required String token,
  }) async {
    return List<ScheduleEventItem>.from(_studentSchedule);
  }

  @override
  Future<List<PointHistoryItem>> listStudentPointHistory({
    required int centerId,
    required String token,
  }) async {
    return List<PointHistoryItem>.from(_studentPointHistory);
  }

  @override
  Future<List<RewardItem>> listRewards({
    required int centerId,
    required String token,
  }) async {
    return List<RewardItem>.from(_rewards);
  }

  @override
  Future<RewardItem> redeemReward({
    required int centerId,
    required int rewardId,
    required String token,
  }) async {
    final idx = _rewards.indexWhere((r) => r.id == rewardId);
    if (idx < 0) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Награда не найдена');
    }
    final reward = _rewards[idx];
    final availableCoins = 180 + _studentBonusCoins - _studentRedeemedCoins;
    if (reward.stock <= 0) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Эта награда временно закончилась',
      );
    }
    if (availableCoins < reward.costCoins) {
      throw ApiException(
        code: 'VALIDATION',
        message:
            'Недостаточно монет: нужно ${reward.costCoins} б., доступно $availableCoins б.',
      );
    }
    _studentRedeemedCoins += reward.costCoins;
    final updated = reward.copyWith(stock: reward.stock - 1, redeemed: true);
    _rewards[idx] = updated;
    _studentPointHistory.insert(
      0,
      PointHistoryItem(
        id: 200 + _studentPointHistory.length,
        title: 'Обмен: ${reward.title}',
        reason: 'Запрос передан администратору филиала',
        delta: -reward.costCoins,
        dateLabel: 'Сегодня',
      ),
    );
    return updated;
  }

  @override
  Future<List<AchievementBadge>> listStudentBadges({
    required int centerId,
    required String token,
  }) async {
    return List<AchievementBadge>.from(_badges);
  }

  @override
  Future<List<ParentChildSummary>> listParentChildren({
    required int centerId,
    required String token,
  }) async {
    return List<ParentChildSummary>.from(_parentChildren);
  }

  @override
  Future<ParentChildSummary> addShadowChild({
    required int centerId,
    required String name,
    required int age,
    required String token,
  }) async {
    final cleanName = name.trim();
    if (cleanName.length < 2) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите имя ребёнка (минимум 2 символа)',
        fields: {'name': 'Минимум 2 символа'},
      );
    }
    if (age < 4 || age > 18) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Возраст ребёнка должен быть от 4 до 18 лет',
        fields: {'age': 'От 4 до 18 лет'},
      );
    }
    _nextChildId++;
    final child = ParentChildSummary(
      id: _nextChildId,
      name: cleanName,
      groupName: 'Пробная группа · Подбор расписания',
      branchName: 'Филиал Центр (Рудаки)',
      coins: 0,
      attendancePct: 100,
      lessonsLeft: 1,
      lastStatus: 'Shadow-профиль создан · готов к записи в группу',
      recentGrades: const [],
      age: age,
      isShadowProfile: true,
    );
    _parentChildren.add(child);
    _childAttendance[child.id] = [];
    _childSchedules[child.id] = [];
    return child;
  }

  @override
  Future<List<AttendanceRecordItem>> listChildAttendance({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    return List<AttendanceRecordItem>.from(
      _childAttendance[childId] ?? const [],
    );
  }

  @override
  Future<List<AchievementBadge>> listChildBadges({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    // Детерминированный набор достижений ребёнка (демо): прогресс зависит от childId.
    final unlockedCount = 1 + (childId % 3); // 1..3 открыто
    final defs = [
      ('attendance_7', 'Отличная посещаемость', '7 занятий без пропусков', 'trophy'),
      ('hw_master', 'Мастер ДЗ', 'Сдал 10 домашних заданий', 'quiz'),
      ('top_test', 'Отличник тестов', '3 теста на 90%+', 'quiz'),
      ('helper', 'Помощник группы', 'Помогал одногруппникам', 'code'),
    ];
    return [
      for (var i = 0; i < defs.length; i++)
        AchievementBadge(
          id: defs[i].$1,
          title: defs[i].$2,
          subtitle: defs[i].$3,
          iconName: defs[i].$4,
          unlocked: i < unlockedCount,
          progress: i < unlockedCount ? 1.0 : ((childId + i) % 5) / 5.0,
        ),
    ];
  }

  @override
  Future<List<ScheduleEventItem>> listChildSchedule({
    required int centerId,
    required int childId,
    required String token,
  }) async {
    return List<ScheduleEventItem>.from(
      _childSchedules[childId] ?? const [],
    );
  }

  @override
  Future<void> submitAbsenceNotice({
    required int centerId,
    required int childId,
    required String dateLabel,
    required String reason,
    required String token,
  }) async {
    if (reason.trim().length < 3) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите причину пропуска (минимум 3 символа)',
      );
    }
    final sched = _childSchedules[childId];
    if (sched != null && sched.isNotEmpty) {
      sched[0] = sched[0].copyWith(status: 'absent_notified');
    }
    final childName = _parentChildren
        .firstWhere(
          (c) => c.id == childId,
          orElse: () => _parentChildren.first,
        )
        .name;
    _notificationsByRole.putIfAbsent('parent', () => []).insert(
          0,
          AppNotification(
            id: 500 + DateTime.now().millisecond,
            title: 'Предупреждение о пропуске отправлено',
            body: '$childName · $dateLabel (${reason.trim()})',
            kind: 'lesson',
            createdAt: DateTime.now(),
          ),
        );
  }

  @override
  Future<List<ParentInvoice>> listParentInvoices({
    required int centerId,
    required String token,
  }) async {
    return List<ParentInvoice>.from(_parentInvoices);
  }

  String _methodLabel(ParentPaymentMethod method) {
    switch (method) {
      case ParentPaymentMethod.centerCash:
        return 'Касса центра (наличные)';
      case ParentPaymentMethod.bankTransfer:
        return 'Банковский перевод';
      case ParentPaymentMethod.acquiringCard:
        return 'Карта / Эквайринг';
    }
  }

  @override
  Future<ParentInvoice> payParentInvoice({
    required int centerId,
    required int invoiceId,
    required String token,
    ParentPaymentMethod method = ParentPaymentMethod.acquiringCard,
    int pointsToUse = 0,
  }) async {
    final idx = _parentInvoices.indexWhere((inv) => inv.id == invoiceId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Счёт не найден',
      );
    }
    final current = _parentInvoices[idx];
    if (current.paid) return current;

    // 1 бонусный балл = 50 дирамов (0,50 с.), максимум 50% скидки по счёту (CTR-FIN-030)
    var appliedPoints = pointsToUse < 0 ? 0 : pointsToUse;
    final maxDiscountDirams = current.amountDirams ~/ 2;
    final maxPointsByAmount = maxDiscountDirams ~/ 50;
    if (appliedPoints > maxPointsByAmount) {
      appliedPoints = maxPointsByAmount;
    }

    final cIdx = _parentChildren.indexWhere((c) => c.id == current.childId);
    if (cIdx >= 0) {
      final child = _parentChildren[cIdx];
      if (appliedPoints > child.coins) {
        appliedPoints = child.coins;
      }
      if (appliedPoints > 0) {
        _parentChildren[cIdx] = ParentChildSummary(
          id: child.id,
          name: child.name,
          groupName: child.groupName,
          branchName: child.branchName,
          coins: child.coins - appliedPoints,
          attendancePct: child.attendancePct,
          lessonsLeft: child.lessonsLeft,
          lastStatus: child.lastStatus,
          recentGrades: child.recentGrades,
          age: child.age,
          isShadowProfile: child.isShadowProfile,
        );
      }
    } else {
      appliedPoints = 0;
    }

    final discountDirams = appliedPoints * 50;
    final paidDirams = current.amountDirams - discountDirams;
    final now = DateTime.now();

    final paidInv = current.copyWith(
      paid: true,
      paidAt: now,
      pointsUsed: appliedPoints,
      paymentMethod: method.apiValue,
    );
    _parentInvoices[idx] = paidInv;

    _nextReceiptId++;
    _parentReceipts.insert(
      0,
      PaymentReceipt(
        id: _nextReceiptId,
        receiptNumber: 'REC-2026-00$_nextReceiptId',
        centerName: _centerNameOfChild(current.childId),
        childName: current.childName,
        title: current.title,
        originalAmountDirams: current.amountDirams,
        pointsDiscountDirams: discountDirams,
        paidAmountDirams: paidDirams,
        methodLabel: _methodLabel(method),
        paidAt: now,
        qrCodeToken: 'LINIYA-REC-$_nextReceiptId-${current.id}',
      ),
    );
    return paidInv;
  }

  @override
  Future<List<PaymentReceipt>> listParentReceipts({
    required int centerId,
    required String token,
  }) async {
    return [..._parentReceipts, ...paymentReceipts()];
  }

  @override
  Future<List<LessonNpsPending>> listPendingNps({
    required int centerId,
    required String role,
    required String token,
  }) async {
    return List<LessonNpsPending>.from(
      _pendingNpsByRole[role] ?? const <LessonNpsPending>[],
    );
  }

  @override
  Future<void> submitNps({
    required int centerId,
    required String kind,
    required int stars,
    String comment = '',
    int? childId,
    required String role,
    required String token,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Оценка должна быть от 1 до 5 звёзд',
      );
    }
    if (kind != 'monthly' && kind != 'trial') {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Неизвестный вид оценки',
      );
    }
    if (role == 'parent' && childId == null) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Не выбран ребёнок',
      );
    }
  }

  @override
  Future<List<ParentRating>> listParentRatings({
    required int centerId,
    required String token,
  }) async {
    return List<ParentRating>.from(_parentRatings);
  }

  @override
  Future<ParentRating> submitParentRating({
    required int centerId,
    required String targetKind,
    required String targetRef,
    required String targetLabel,
    required int stars,
    String comment = '',
    required String token,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Оценка должна быть от 1 до 5 звёзд',
      );
    }
    final already = _parentRatings.any(
        (r) => r.targetKind == targetKind && r.targetRef == targetRef);
    if (already) {
      throw const ApiException(
        code: 'CONFLICT',
        message: 'Вы уже оценили',
      );
    }
    final rating = ParentRating(
      targetKind: targetKind,
      targetRef: targetRef,
      targetLabel: targetLabel,
      stars: stars,
      comment: comment.trim(),
      at: DateTime.now(),
    );
    _parentRatings.add(rating);
    return rating;
  }

  @override
  Future<void> submitLessonNps({
    required int centerId,
    required int lessonId,
    required int stars,
    String comment = '',
    required String role,
    required String token,
  }) async {
    if (stars < 1 || stars > 5) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Оценка урока должна быть от 1 до 5 звёзд',
      );
    }
    final list = _pendingNpsByRole[role];
    LessonNpsPending? rated;
    if (list != null) {
      final found = list.where((n) => n.id == lessonId);
      if (found.isNotEmpty) rated = found.first;
      list.removeWhere((n) => n.id == lessonId);
    }
    // LRN-PRN-040: оценка 1-3 формирует сигнал директору/родительскому центру уведомлений
    if (stars <= 3) {
      _nextNotifId++;
      final title = 'Обращение по качеству урока ($stars/5)';
      final body =
          'Отзыв по «${rated?.lessonTitle ?? 'Занятие #$lessonId'}» передан директору центра.'
          '${comment.trim().isNotEmpty ? ' Комментарий: ${comment.trim()}' : ''}';
      _notificationsByRole.putIfAbsent(role, () => []).insert(
            0,
            AppNotification(
              id: _nextNotifId,
              title: title,
              body: body,
              kind: 'nps',
              createdAt: DateTime.now(),
            ),
          );
      _nextNotifId++;
      _notificationsByRole.putIfAbsent('center_admin', () => []).insert(
            0,
            AppNotification(
              id: _nextNotifId,
              title: 'Низкий NPS урока ($stars/5)',
              body: body,
              kind: 'nps',
              createdAt: DateTime.now(),
            ),
          );
      _nextIncidentId++;
      _centerIncidents.insert(
        0,
        CenterIncident(
          id: _nextIncidentId,
          studentId: 101,
          studentName: role == 'parent' ? 'Родитель (Алишер Рахимов)' : 'Алишер Рахимов',
          groupName: rated?.lessonTitle ?? 'Занятие #$lessonId',
          branchName: rated?.centerName ?? 'Сино Академия',
          teacherName: rated?.teacherName ?? 'Бахтиёр Саидов',
          kind: 'nps',
          severity: 'high',
          title: 'Низкая оценка качества урока: $stars/5',
          details: comment.trim().isEmpty
              ? 'Оценка $stars/5 без комментария'
              : comment.trim(),
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  // --- Лента урока (Class Story) ---

  @override
  Future<List<ClassStoryPost>> listClassStories({
    required int centerId,
    int? groupId,
    required String token,
  }) async {
    final list = groupId == null
        ? _classStories
        : _classStories.where((s) => s.groupId == groupId);
    final copy = List<ClassStoryPost>.from(list);
    copy.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copy;
  }

  @override
  Future<ClassStoryPost> publishClassStory({
    required int centerId,
    required int groupId,
    int? lessonId,
    required String title,
    required String body,
    String attachmentLabel = '',
    int? materialId,
    required String token,
  }) async {
    final cleanTitle = title.trim();
    final cleanBody = body.trim();
    if (cleanTitle.length < 3 || cleanBody.length < 3) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Заголовок и текст публикации — минимум 3 символа',
      );
    }
    final groups = _groupsByCenter[centerId] ?? const [];
    final group = groups.firstWhere(
      (g) => g.id == groupId,
      orElse: () => TeacherGroup(
        id: groupId,
        name: 'Группа #$groupId',
        course: '',
        branch: '',
        days: const [],
        startTime: '',
        durationMin: 0,
        endTime: '',
        scheduleLabel: '',
        membersCount: 0,
        capacity: 0,
      ),
    );
    _nextStoryId++;
    final post = ClassStoryPost(
      id: _nextStoryId,
      groupId: groupId,
      groupName: group.name,
      lessonId: lessonId,
      authorName: 'Бахтиёр Саидов',
      title: cleanTitle,
      body: cleanBody,
      attachmentLabel: attachmentLabel.trim(),
      materialId: materialId,
      reactionsCount: 0,
      likedByMe: false,
      createdAt: DateTime.now(),
    );
    _classStories.insert(0, post);

    for (final role in ['student', 'parent']) {
      _nextNotifId++;
      _notificationsByRole.putIfAbsent(role, () => []).insert(
            0,
            AppNotification(
              id: _nextNotifId,
              title: 'Новое в ленте: ${group.name}',
              body: cleanTitle,
              kind: 'lesson',
              createdAt: DateTime.now(),
            ),
          );
    }
    return post;
  }

  @override
  Future<ClassStoryPost> toggleStoryReaction({
    required int centerId,
    required int storyId,
    required String token,
  }) async {
    final idx = _classStories.indexWhere((s) => s.id == storyId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Публикация не найдена',
      );
    }
    final cur = _classStories[idx];
    final nextLiked = !cur.likedByMe;
    final nextCount =
        (cur.reactionsCount + (nextLiked ? 1 : -1)).clamp(0, 99999);
    final updated = cur.copyWith(
      likedByMe: nextLiked,
      reactionsCount: nextCount,
    );
    _classStories[idx] = updated;
    return updated;
  }

  // --- Двусторонние домашние задания ---

  @override
  Future<List<HomeworkItem>> listHomeworks({
    required int centerId,
    int? groupId,
    int? studentId,
    required String token,
  }) async {
    return _homeworks.where((h) {
      if (groupId != null && h.groupId != groupId) return false;
      if (studentId != null && h.studentId != studentId) return false;
      return true;
    }).toList();
  }

  @override
  Future<HomeworkItem> submitHomework({
    required int centerId,
    required int homeworkId,
    required String answerText,
    String attachmentLabel = '',
    required String token,
  }) async {
    final cleanAnswer = answerText.trim();
    if (cleanAnswer.length < 3 && attachmentLabel.trim().isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Напишите ответ или прикрепите файл/фото решения',
      );
    }
    final idx = _homeworks.indexWhere((h) => h.id == homeworkId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Домашнее задание не найдено',
      );
    }
    final updated = _homeworks[idx].copyWith(
      status: 'submitted',
      answerText: cleanAnswer.isEmpty ? 'Прикреплён файл решения' : cleanAnswer,
      attachmentLabel: attachmentLabel.trim(),
      submittedAt: DateTime.now(),
    );
    _homeworks[idx] = updated;

    _nextNotifId++;
    _notificationsByRole.putIfAbsent('teacher', () => []).insert(
          0,
          AppNotification(
            id: _nextNotifId,
            title: 'Сдано ДЗ: ${updated.studentName}',
            body: '${updated.groupName} · ${updated.topic}',
            kind: 'lesson',
            createdAt: DateTime.now(),
          ),
        );
    return updated;
  }

  @override
  Future<HomeworkItem> reviewHomework({
    required int centerId,
    required int homeworkId,
    required int grade,
    String feedback = '',
    bool needsRevision = false,
    required String token,
  }) async {
    if (grade < 1 || grade > 100) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Укажите оценку от 1 до 100',
      );
    }
    final idx = _homeworks.indexWhere((h) => h.id == homeworkId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Домашнее задание не найдено',
      );
    }
    final cur = _homeworks[idx];
    final nextStatus = needsRevision ? 'needs_revision' : 'graded';
    final cleanFeedback = feedback.trim();
    final updated = cur.copyWith(
      status: nextStatus,
      grade: grade,
      teacherFeedback: cleanFeedback,
    );
    _homeworks[idx] = updated;

    if (!needsRevision) {
      final gradeItem = StudentGradeItem(
        subject: cur.groupName,
        topic: 'ДЗ: ${cur.topic}',
        dateLabel: 'Сегодня',
        grade: grade,
        maxGrade: cur.maxGrade,
        tag: 'ДЗ проверено',
        gradeKind: 'homework',
        comment: cleanFeedback,
      );
      if (cur.studentId == 101) {
        _studentRecentGrades.insert(0, gradeItem);
      }
      _upsertChildGrade(cur.studentId, gradeItem, 'ДЗ проверено · оценка $grade');
    }

    for (final role in ['student', 'parent']) {
      _nextNotifId++;
      _notificationsByRole.putIfAbsent(role, () => []).insert(
            0,
            AppNotification(
              id: _nextNotifId,
              title: needsRevision
                  ? 'ДЗ на доработку: ${cur.topic}'
                  : 'ДЗ проверено: оценка $grade/${cur.maxGrade}',
              body:
                  '${cur.studentName} · ${cur.groupName}${cleanFeedback.isNotEmpty ? ' · $cleanFeedback' : ''}',
              kind: 'lesson',
              createdAt: DateTime.now(),
            ),
          );
    }
    return updated;
  }

  // --- Мобильный контур администратора / владельца центра (CTR-DSH-010, NFR-CLI-010) ---

  @override
  Future<CenterDashboardSummary> loadCenterDashboard({
    required int centerId,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    var totalStudents = 0;
    final nearest = <CenterGroupHealth>[];
    final lowOcc = <CenterGroupHealth>[];

    for (final g in groups) {
      totalStudents += g.membersCount;
      final item = CenterGroupHealth(
        groupId: g.id,
        groupName: g.name,
        courseName: g.course,
        branchName: g.branch,
        teacherName: 'Бахтиёр Саидов',
        membersCount: g.membersCount,
        capacity: g.capacity,
        nextLessonLabel: '${g.scheduleLabel} · ${g.startTime}',
      );
      if (nearest.length < 3) nearest.add(item);
      if (g.capacity > 0 && (g.membersCount / g.capacity) < 0.5) {
        lowOcc.add(item);
      }
    }

    var present = 0;
    var absent = 0;
    var late = 0;
    final centerGroupIds = {for (final g in groups) g.id};
    final todayKey = _fmtYmd(DateTime.now());
    var lessonsToday = 0;
    for (final l in _lessonsById.values) {
      if (centerGroupIds.contains(l.groupId) && l.date == todayKey) {
        lessonsToday++;
      }
    }
    for (final entry in _attendanceByLesson.entries) {
      final lesson = _lessonsById[entry.key];
      if (lesson == null || !centerGroupIds.contains(lesson.groupId)) continue;
      for (final e in entry.value) {
        if (e.status == AttendanceStatus.present) {
          present++;
        } else if (e.status == AttendanceStatus.late) {
          late++;
        } else if (e.status == AttendanceStatus.absent) {
          absent++;
        }
      }
    }
    final totalMarks = present + late + absent;
    final attPct =
        totalMarks == 0 ? 94 : (((present + late) * 100) / totalMarks).round();
    final openIncidents = _centerIncidents.where((i) => !i.resolved).length;
    final churnRisk = _centerIncidents
        .where((i) => !i.resolved && (i.severity == 'high' || i.kind == 'absent'))
        .map((i) => i.studentId)
        .toSet()
        .length;

    return CenterDashboardSummary(
      totalStudents: totalStudents,
      activeGroups: groups.length,
      lessonsToday: lessonsToday,
      attendancePct: attPct,
      absentToday: absent,
      lateToday: late,
      openIncidentsCount: openIncidents,
      churnRiskCount: churnRisk,
      nearestLessons: nearest,
      lowOccupancyGroups: lowOcc,
    );
  }

  static const List<String> _staffPool = [
    'Бахтиёр Саидов',
    'Нигора Юсупова',
    'Фаррух Рашидов',
    'Мавзуна Қодирова',
  ];

  static const List<String> _attStatuses = ['present', 'late', 'absent', 'excused'];

  @override
  Future<List<CenterStudentRow>> listCenterStudents({
    required int centerId,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    final rows = <CenterStudentRow>[];
    for (final g in groups) {
      for (final st in g.students) {
        rows.add(CenterStudentRow(
          id: st.id,
          name: st.name,
          groupName: g.name,
          branchName: g.branch,
          attendancePct: 70 + (st.id * 7) % 30,
          lastStatus: _attStatuses[st.id % 4],
        ));
      }
    }
    rows.sort((a, b) => a.name.compareTo(b.name));
    return rows;
  }

  @override
  Future<List<CenterGroupHealth>> listCenterGroups({
    required int centerId,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    return [
      for (var i = 0; i < groups.length; i++)
        CenterGroupHealth(
          groupId: groups[i].id,
          groupName: groups[i].name,
          courseName: groups[i].course,
          branchName: groups[i].branch,
          teacherName: _staffPool[i % _staffPool.length],
          membersCount: groups[i].membersCount,
          capacity: groups[i].capacity,
          nextLessonLabel:
              '${groups[i].scheduleLabel} · ${groups[i].startTime}',
        ),
    ];
  }

  @override
  Future<List<CenterStaffRow>> listCenterStaff({
    required int centerId,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    // Привязываем преподавателей из пула к группам детерминированно.
    final byTeacher = <String, List<TeacherGroup>>{};
    for (var i = 0; i < groups.length; i++) {
      byTeacher
          .putIfAbsent(_staffPool[i % _staffPool.length], () => [])
          .add(groups[i]);
    }
    var id = 1;
    return [
      for (final e in byTeacher.entries)
        CenterStaffRow(
          id: id++,
          name: e.key,
          groupsCount: e.value.length,
          subjects: {for (final g in e.value) g.course}.join(', '),
          branchName: e.value.first.branch,
        ),
    ];
  }

  @override
  Future<CenterNpsSummary> loadCenterNps({
    required int centerId,
    required String token,
  }) async {
    // Детерминированная демо-сводка: распределение и последние отзывы.
    final dist = [1, 2, 4, 18, 41]; // 1★..5★
    final total = dist.fold<int>(0, (a, b) => a + b);
    final weighted =
        dist.asMap().entries.fold<int>(0, (a, e) => a + (e.key + 1) * e.value);
    final avg = total == 0 ? 0.0 : weighted / total;
    final now = DateTime.now();
    final comments = [
      CenterNpsComment(
        stars: 5,
        comment: 'Преподаватель объясняет понятно, ребёнок ходит с удовольствием.',
        kind: 'monthly',
        at: now.subtract(const Duration(days: 2)),
      ),
      CenterNpsComment(
        stars: 4,
        comment: 'Всё хорошо, хотелось бы больше обратной связи по ДЗ.',
        kind: 'lesson',
        at: now.subtract(const Duration(days: 5)),
      ),
      CenterNpsComment(
        stars: 2,
        comment: 'Пару раз переносили занятие без предупреждения.',
        kind: 'monthly',
        at: now.subtract(const Duration(days: 9)),
      ),
    ];
    return CenterNpsSummary(
      average: avg,
      total: total,
      distribution: dist,
      comments: comments,
    );
  }

  @override
  Future<List<CenterChargeRow>> listCenterCharges({
    required int centerId,
    required String token,
  }) async {
    final groups = _groupsByCenter[centerId] ?? const [];
    final period = _periodLabel(DateTime.now());
    final rows = <CenterChargeRow>[];
    var id = 1;
    for (final g in groups) {
      final fee = 28000 + (g.id % 4) * 6000; // базовая месячная плата, дирамы
      for (final st in g.students) {
        rows.add(CenterChargeRow(
          id: id++,
          childName: st.name,
          groupName: g.name,
          period: period,
          amountDirams: fee,
          paid: st.id % 3 != 0, // часть — с долгом
        ));
      }
    }
    // Сначала должники.
    rows.sort((a, b) {
      if (a.paid != b.paid) return a.paid ? 1 : -1;
      return a.childName.compareTo(b.childName);
    });
    return rows;
  }

  @override
  Future<List<CenterIncident>> listCenterIncidents({
    required int centerId,
    required String token,
  }) async {
    return List<CenterIncident>.from(_centerIncidents);
  }

  @override
  Future<CenterIncident> resolveCenterIncident({
    required int centerId,
    required int incidentId,
    String note = '',
    required String token,
  }) async {
    final idx = _centerIncidents.indexWhere((i) => i.id == incidentId);
    if (idx < 0) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Сигнал не найден',
      );
    }
    final updated = _centerIncidents[idx].copyWith(
      resolved: true,
      resolutionNote: note.trim().isEmpty
          ? 'Связались с родителем, вопрос урегулирован'
          : note.trim(),
    );
    _centerIncidents[idx] = updated;
    return updated;
  }

  @override
  Future<List<CenterChatMessage>> listCenterChats({
    required int centerId,
    required String token,
  }) async {
    return List<CenterChatMessage>.from(_centerChats);
  }

  @override
  Future<CenterChatMessage> sendCenterChatMessage({
    required int centerId,
    required String senderRole,
    required String text,
    String childName = '',
    required String token,
  }) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Введите текст сообщения',
      );
    }
    _nextChatId++;
    final msg = CenterChatMessage(
      id: _nextChatId,
      centerId: centerId,
      parentName: senderRole == 'admin'
          ? 'Администратор филиала'
          : 'Рахимов А. (родитель)',
      childName: childName.trim().isEmpty ? 'Алишер Рахимов' : childName.trim(),
      senderRole: senderRole,
      text: cleanText,
      createdAt: DateTime.now(),
    );
    _centerChats.add(msg);

    final targetRole = senderRole == 'admin' ? 'parent' : 'center_admin';
    _nextNotifId++;
    _notificationsByRole.putIfAbsent(targetRole, () => []).insert(
          0,
          AppNotification(
            id: _nextNotifId,
            title: senderRole == 'admin'
                ? 'Ответ администратора центра'
                : 'Сообщение от родителя (${msg.childName})',
            body: cleanText,
            kind: 'lesson',
            createdAt: DateTime.now(),
          ),
        );
    return msg;
  }

  @override
  Future<String> checkInStudentByQr({
    required int centerId,
    required String qrToken,
    required String token,
  }) async {
    final clean = qrToken.trim();
    if (clean.isEmpty) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Введите или отсканируйте QR-токен ученика',
      );
    }
    final match = RegExp(r'(\d+)').firstMatch(clean);
    final studentId = match != null ? int.tryParse(match.group(1)!) : null;
    String? studentName;
    final groups = _groupsByCenter[centerId] ?? const [];
    for (final g in groups) {
      for (final s in g.students) {
        if ((studentId != null && s.id == studentId) ||
            s.name.toLowerCase().contains(clean.toLowerCase())) {
          studentName = s.name;
          // Отмечаем присутствие в сегодняшнем уроке #200, если он есть
          final entries = _attendanceByLesson[200];
          if (entries != null) {
            final idx = entries.indexWhere((e) => e.studentId == s.id);
            if (idx >= 0) {
              entries[idx] = entries[idx].copyWith(
                status: AttendanceStatus.present,
                lateMin: 0,
              );
            }
          }
          break;
        }
      }
      if (studentName != null) break;
    }
    if (studentName == null) {
      for (final c in _parentChildren) {
        if ((studentId != null && c.id == studentId) ||
            c.name.toLowerCase().contains(clean.toLowerCase())) {
          studentName = c.name;
          break;
        }
      }
    }
    if (studentName == null) {
      throw const ApiException(
        code: 'NOT_FOUND',
        message: 'Пропуск не найден. Пример: LINIYA-STU-101',
      );
    }

    _nextNotifId++;
    _notificationsByRole.putIfAbsent('parent', () => []).insert(
          0,
          AppNotification(
            id: _nextNotifId,
            title: 'QR-чек-ин в центре',
            body: '$studentName прошёл в учебный центр по электронному пропуску.',
            kind: 'lesson',
            createdAt: DateTime.now(),
          ),
        );
    return '$studentName отмечен(а) на входе (QR подтверждён)';
  }
}

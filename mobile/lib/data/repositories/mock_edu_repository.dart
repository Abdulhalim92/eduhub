import '../../core/error/api_error.dart';
import '../../core/geo/haversine.dart';
import '../../core/money/dirams.dart';
import '../models/auth_models.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';
import 'edu_repository.dart';

/// Автономный stateful mock-репозиторий для работы без бэкенда.
/// Точно воспроизводит бизнес-правила спеки:
/// - BR-025 (блокировка после 5 неверных OTP);
/// - BR-035 / BR-040 (мульти-членство и выбор роли);
/// - LRN-TCH-010 (гео-чек-ин в радиусе 100 м по Haversine);
/// - LRN-TCH-020 (отметка посещаемости, оценки 5/100, перевод в «Проведён»);
/// - LRN-TCH-040 / BR-011 / BR-030 (бюджет баллов, причина >= 5 символов, без телефонов/долгов);
/// - CTR-PAY-010 (автоначисление зарплаты fixed/perhead/revshare в целых дирамах).
class MockEduRepository implements EduRepository {
  MockEduRepository() {
    _seedInitialData();
  }

  static const String demoPhone = '+992905550101';
  static const String demoOtp = '1234';

  int _otpAttempts = 0;
  DateTime? _otpLockedUntil;

  int _nextLessonId = 200;
  int _nextShiftId = 50;
  int _nextTestId = 30;
  int _nextMaterialId = 70;
  int _nextAccrualId = 500;

  final List<Membership> _memberships = const [
    Membership(
      tenantId: 1,
      tenantName: 'Сино Академия',
      role: 'teacher',
      branchId: 11,
    ),
    Membership(
      tenantId: 2,
      tenantName: 'Умед Плюс',
      role: 'parent',
      branchId: 21,
    ),
    Membership(
      tenantId: 3,
      tenantName: 'Ориён Лингва',
      role: 'student',
      branchId: 31,
    ),
  ];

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

  final Map<int, TeacherShift> _activeShifts = {};
  final Map<int, List<TeacherGroup>> _groupsByCenter = {};
  final Map<int, LessonDto> _lessonsById = {};
  final Map<String, int> _lessonKeyToId = {}; // '$groupId|$date'
  final Map<int, List<AttendanceEntry>> _attendanceByLesson = {};
  final Map<int, PointBudget> _budgetsByGroup = {};
  final Map<int, int> _studentCoins = {};
  final Map<int, List<LessonMaterial>> _materialsByGroup = {};
  final Map<int, List<TeacherTest>> _testsByCenter = {};
  final Map<int, List<SalaryScheme>> _schemesByCenter = {};
  final Map<int, List<SalaryAccrual>> _accrualsByCenter = {};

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
    ];
    const studentsG2 = [
      GroupStudent(id: 106, name: 'Нигина Исмоилова', coin: 140),
      GroupStudent(id: 107, name: 'Бехруз Шарипов', coin: 210),
      GroupStudent(id: 108, name: 'Самина Мирзоева', coin: 115),
    ];
    const studentsG3 = [
      GroupStudent(id: 109, name: 'Рустам Холов', coin: 75),
      GroupStudent(id: 110, name: 'Дилноза Одинаева', coin: 190),
    ];

    for (final s in [...studentsG1, ...studentsG2, ...studentsG3]) {
      _studentCoins[s.id] = s.coin;
    }

    _groupsByCenter[1] = [
      const TeacherGroup(
        id: 10,
        name: 'Python Junior A2',
        course: 'Python для подростков',
        branch: 'Филиал Центр (Рудаки)',
        days: [0, 2, 4],
        startTime: '14:00',
        durationMin: 90,
        endTime: '15:30',
        scheduleLabel: 'Пн, Ср, Пт',
        membersCount: 5,
        capacity: 12,
        gradeScale: 5,
        students: studentsG1,
      ),
      const TeacherGroup(
        id: 11,
        name: 'Алгебра 9-класс Профи',
        course: 'Математика (подготовка к НЦТ)',
        branch: 'Филиал Центр (Рудаки)',
        days: [1, 3, 5],
        startTime: '16:30',
        durationMin: 90,
        endTime: '18:00',
        scheduleLabel: 'Вт, Чт, Сб',
        membersCount: 3,
        capacity: 10,
        gradeScale: 100,
        students: studentsG2,
      ),
      const TeacherGroup(
        id: 12,
        name: 'Web Frontend Start (Замена)',
        course: 'HTML / CSS / JS',
        branch: 'Филиал Сино (82 мкр)',
        days: [0, 3],
        startTime: '18:30',
        durationMin: 90,
        endTime: '20:00',
        scheduleLabel: 'Пн, Чт',
        membersCount: 2,
        capacity: 8,
        isSubstitution: true,
        gradeScale: 5,
        students: studentsG3,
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
    );
    _lessonsById[199] = prevLesson;
    _lessonKeyToId['10|$yesterday'] = 199;
    _attendanceByLesson[199] = const [
      AttendanceEntry(
        studentId: 101,
        name: 'Алишер Рахимов',
        status: AttendanceStatus.present,
        grade: 5,
        tags: 'Отличная работа',
      ),
      AttendanceEntry(
        studentId: 102,
        name: 'Мадина Сафарова',
        status: AttendanceStatus.late,
        lateMin: 10,
        grade: 4,
        tags: 'Сдал ДЗ',
      ),
      AttendanceEntry(
        studentId: 103,
        name: 'Фаррух Каримов',
        status: AttendanceStatus.present,
        grade: 5,
      ),
      AttendanceEntry(
        studentId: 104,
        name: 'Зарина Назарова',
        status: AttendanceStatus.excused,
        tags: 'Олимпиада',
      ),
      AttendanceEntry(
        studentId: 105,
        name: 'Сиёвуш Давлатов',
        status: AttendanceStatus.absent,
      ),
    ];

    // Сегодняшний открытый урок (плановый)
    final todayLesson = LessonDto(
      id: 200,
      groupId: 10,
      teacherId: 1,
      date: today,
      startTime: '14:00',
      durationMin: 90,
      status: 'planned',
      adHoc: false,
    );
    _lessonsById[200] = todayLesson;
    _lessonKeyToId['10|$today'] = 200;
    _attendanceByLesson[200] = const [
      AttendanceEntry(
        studentId: 101,
        name: 'Алишер Рахимов',
        status: AttendanceStatus.present,
      ),
      AttendanceEntry(
        studentId: 102,
        name: 'Мадина Сафарова',
        status: AttendanceStatus.present,
      ),
      AttendanceEntry(
        studentId: 103,
        name: 'Фаррух Каримов',
        status: AttendanceStatus.absent,
      ),
      AttendanceEntry(
        studentId: 104,
        name: 'Зарина Назарова',
        status: AttendanceStatus.present,
      ),
      AttendanceEntry(
        studentId: 105,
        name: 'Сиёвуш Давлатов',
        status: AttendanceStatus.absent,
      ),
    ];

    _materialsByGroup[10] = const [
      LessonMaterial(
        id: 1,
        groupId: 10,
        title: 'Урок 7. Циклы while и for — конспект',
        kind: 'pdf',
        urlOrSize: 'PDF · 1.4 МБ',
      ),
      LessonMaterial(
        id: 2,
        groupId: 10,
        title: 'Презентация: Списки и срезы в Python',
        kind: 'slides',
        urlOrSize: 'PPTX · 3.1 МБ',
      ),
    ];
    _materialsByGroup[11] = const [
      LessonMaterial(
        id: 3,
        groupId: 11,
        title: 'Сборник задач НЦТ — квадратные уравнения',
        kind: 'pdf',
        urlOrSize: 'PDF · 2.2 МБ',
      ),
    ];

    _testsByCenter[1] = [
      const TeacherTest(
        id: 1,
        groupId: 10,
        lessonId: 200,
        title: 'Мини-тест: Базовый синтаксис Python',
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
      ),
      const TeacherTest(
        id: 2,
        groupId: 11,
        title: 'Контрольная: Дискриминант и корни',
        questions: [
          TestQuestion(
            text: 'Сколько действительных корней при D = 0?',
            options: ['Один', 'Два', 'Ни одного'],
            correct: 0,
          ),
        ],
        submissionsCount: 3,
        avgScorePct: 92,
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
      ),
      SalaryAccrual(
        id: 497,
        teacherId: 1,
        lessonId: 195,
        amountDirams: 8500,
        schemeType: 'fixed',
        detail: 'Алгебра 9-класс Профи · фикс. ставка за урок',
        at: now.subtract(const Duration(days: 3)),
      ),
    ];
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
    if (cleanLogin == 'ustod' && password == 'Pass1234') {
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
  Future<List<BranchPoint>> listBranches(int centerId,
      {required String token}) async {
    return _branchesByCenter[centerId] ?? const [];
  }

  @override
  Future<TeacherShift?> currentShift(int centerId, int teacherId,
      {required String token}) async {
    return _activeShifts[centerId];
  }

  @override
  Future<TeacherShift> startShift({
    required int centerId,
    required int teacherId,
    required String branch,
    required double lat,
    required double lng,
    required String token,
    String locale = 'ru',
  }) async {
    final branches = _branchesByCenter[centerId] ?? const [];
    final match = branches.where((b) => b.name == branch);
    var geoChecked = false;
    if (match.isNotEmpty) {
      geoChecked = true;
      final b = match.first;
      final dist = distanceMeters(lat, lng, b.lat, b.lng);
      if (dist > kShiftRadiusMeters) {
        throw ApiException(
          code: 'CONFLICT',
          message: locale == 'tg'
              ? 'Шумо берун аз доираи филиал (${dist.round()} м > 100 м)'
              : 'Вы вне радиуса филиала (${dist.round()} м > 100 м): начать смену можно рядом с местом работы',
        );
      }
    }

    _nextShiftId++;
    final shift = TeacherShift(
      id: _nextShiftId,
      teacherId: teacherId,
      branch: branch,
      startedAt: DateTime.now(),
      geoChecked: geoChecked,
    );
    _activeShifts[centerId] = shift;
    return shift;
  }

  @override
  Future<TeacherShift> endShift({
    required int centerId,
    required int shiftId,
    required String token,
  }) async {
    final current = _activeShifts[centerId];
    if (current == null || current.id != shiftId) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Смена не найдена');
    }
    final closed = TeacherShift(
      id: current.id,
      teacherId: current.teacherId,
      branch: current.branch,
      startedAt: current.startedAt,
      endedAt: DateTime.now(),
      geoChecked: current.geoChecked,
    );
    _activeShifts.remove(centerId);
    return closed;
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
      );
    }).toList();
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

  @override
  Future<LessonDetail> setAttendance({
    required int centerId,
    required int lessonId,
    required List<AttendanceEntry> entries,
    required String token,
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
    return getLesson(centerId: centerId, lessonId: lessonId, token: token);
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
    final updated = LessonDto(
      id: lesson.id,
      groupId: lesson.groupId,
      teacherId: lesson.teacherId,
      date: lesson.date,
      startTime: lesson.startTime,
      durationMin: lesson.durationMin,
      status: 'conducted',
      adHoc: lesson.adHoc,
      conductedAt: DateTime.now(),
    );
    _lessonsById[lessonId] = updated;

    // Хук расчёта зарплаты при переводе занятия в «Проведён» (CTR-PAY-010)
    final marks = _attendanceByLesson[lessonId] ?? const [];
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
    return newBudget.remaining;
  }

  @override
  Future<List<LessonMaterial>> listMaterials({
    required int centerId,
    required int groupId,
    required String token,
  }) async {
    return List<LessonMaterial>.from(_materialsByGroup[groupId] ?? const []);
  }

  @override
  Future<LessonMaterial> addMaterial({
    required int centerId,
    required int groupId,
    required String title,
    required String kind,
    required String urlOrSize,
    required String token,
  }) async {
    if (title.trim().length < 3) {
      throw const ApiException(
        code: 'VALIDATION',
        message: 'Название материала — минимум 3 символа',
        fields: {'title': 'Минимум 3 символа'},
      );
    }
    _nextMaterialId++;
    final mat = LessonMaterial(
      id: _nextMaterialId,
      groupId: groupId,
      title: title.trim(),
      kind: kind,
      urlOrSize: urlOrSize.trim().isEmpty ? 'PDF · Вложение' : urlOrSize.trim(),
    );
    _materialsByGroup.putIfAbsent(groupId, () => []).add(mat);
    return mat;
  }

  @override
  Future<List<TeacherTest>> listTests(int centerId,
      {required String token}) async {
    return List<TeacherTest>.from(_testsByCenter[centerId] ?? const []);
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
    return List<SalaryAccrual>.from(_accrualsByCenter[centerId] ?? const []);
  }
}

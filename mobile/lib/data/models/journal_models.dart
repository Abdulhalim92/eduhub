/// Филиал центра с координатами (CTR-ORG-010).
class BranchPoint {
  const BranchPoint({
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
  });

  final String name;
  final String address;
  final double lat;
  final double lng;
}

/// Краткая карточка ученика в группе (без телефона родителя и долга — LRN-TCH-040 / BR-022).
class GroupStudent {
  const GroupStudent({
    required this.id,
    required this.name,
    required this.coin,
  });

  final int id;
  final String name;
  final int coin;
}

/// Материал урока/группы (план, PDF, презентация, видео, текстовый конспект — LRN-TCH-030).
class LessonMaterial {
  const LessonMaterial({
    required this.id,
    required this.groupId,
    required this.title,
    required this.kind,
    required this.urlOrSize,
    this.lessonId,
    this.summary = '',
    this.textContent = '',
    this.attachmentName = '',
    this.pages = const [],
    this.createdAt,
  });

  final int id;
  final int groupId;
  final int? lessonId;
  final String title;
  final String kind; // pdf | video | slides | plan | text
  final String urlOrSize;
  final String summary;
  final String textContent;
  final String attachmentName;
  final List<String> pages;
  final DateTime? createdAt;
}

/// Группа преподавателя (GroupDTO в cabinet/dto.go).
class TeacherGroup {
  const TeacherGroup({
    required this.id,
    required this.name,
    required this.course,
    required this.branch,
    required this.days,
    required this.startTime,
    required this.durationMin,
    required this.endTime,
    required this.scheduleLabel,
    required this.membersCount,
    required this.capacity,
    this.isSubstitution = false,
    this.gradeScale = 5, // 5 или 100-балльная шкала центра (LRN-TCH-020)
    this.students = const [],
    this.courseId,
  });

  final int id;
  final String name;

  /// Название курса для показа. Если [courseId] не задан, это свободный текст.
  final String course;

  /// Прикреплённый курс каталога центра (BR-042). null — курс не прикреплён.
  final int? courseId;
  final String branch;
  final List<int> days;
  final String startTime;
  final int durationMin;
  final String endTime;
  final String scheduleLabel;
  final int membersCount;
  final int capacity;
  final bool isSubstitution;
  final int gradeScale;
  final List<GroupStudent> students;

  bool get hasCourse => courseId != null;

  /// Копия с другим курсом. [clearCourse] снимает привязку, название для показа остаётся.
  TeacherGroup withCourse({int? courseId, String? courseTitle, bool clearCourse = false}) =>
      TeacherGroup(
        id: id,
        name: name,
        course: courseTitle ?? course,
        branch: branch,
        days: days,
        startTime: startTime,
        durationMin: durationMin,
        endTime: endTime,
        scheduleLabel: scheduleLabel,
        membersCount: membersCount,
        capacity: capacity,
        isSubstitution: isSubstitution,
        gradeScale: gradeScale,
        students: students,
        courseId: clearCourse ? null : (courseId ?? this.courseId),
      );

  factory TeacherGroup.fromJson(Map<String, dynamic> json) {
    return TeacherGroup(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      course: (json['course'] ?? '').toString(),
      branch: (json['branch'] ?? '').toString(),
      days: (json['days'] as List? ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      startTime: (json['startTime'] ?? '').toString(),
      durationMin: (json['durationMin'] as num? ?? 90).toInt(),
      endTime: (json['endTime'] ?? '').toString(),
      scheduleLabel: (json['schedule'] ?? '').toString(),
      membersCount: (json['members'] as num? ?? 0).toInt(),
      capacity: (json['capacity'] as num? ?? 0).toInt(),
      courseId: (json['courseId'] as num?)?.toInt(),
    );
  }
}

/// Слот расписания журнала (LessonSlot в journal/dto.go).
class LessonSlot {
  const LessonSlot({
    required this.groupId,
    required this.groupName,
    required this.courseName,
    required this.branchName,
    required this.date,
    required this.weekday,
    required this.startTime,
    required this.durationMin,
    required this.status,
    this.lessonId,
    this.adHoc = false,
    this.stored = false,
    this.isSubstitution = false,
    this.openedAt,
  });

  final int groupId;
  final String groupName;
  final String courseName;
  final String branchName;
  final String date; // YYYY-MM-DD
  final int weekday; // 0=Пн .. 6=Вс
  final String startTime;
  final int durationMin;
  final String status; // planned | conducted
  final int? lessonId;
  final bool adHoc;
  final bool stored;
  final bool isSubstitution;

  /// Когда преподаватель нажал «Начать урок». Есть и нет «Проведён» — урок идёт.
  final DateTime? openedAt;

  bool get isConducted => status == 'conducted';

  /// Урок начат, но ещё не завершён.
  bool get isInProgress => !isConducted && openedAt != null;

  factory LessonSlot.fromJson(
    Map<String, dynamic> json, {
    required int groupId,
    String groupName = '',
    String courseName = '',
    String branchName = '',
    int durationMin = 90,
  }) {
    return LessonSlot(
      groupId: groupId,
      groupName: groupName,
      courseName: courseName,
      branchName: branchName,
      date: (json['date'] ?? '').toString(),
      weekday: (json['weekday'] as num? ?? 0).toInt(),
      startTime: (json['startTime'] ?? '').toString(),
      durationMin: durationMin,
      status: (json['status'] ?? 'planned').toString(),
      lessonId: (json['lessonId'] as num?)?.toInt(),
      adHoc: json['adHoc'] == true,
      stored: json['stored'] == true,
      openedAt: json['openedAt'] != null
          ? DateTime.tryParse(json['openedAt'].toString())
          : null,
    );
  }
}

/// Занятие (LessonDTO в journal/dto.go).
class LessonDto {
  const LessonDto({
    required this.id,
    required this.groupId,
    this.teacherId,
    required this.date,
    required this.startTime,
    required this.durationMin,
    required this.status,
    required this.adHoc,
    this.conductedAt,
    this.openedAt,
    this.topic = '',
    this.homework = '',
  });

  final int id;
  final int groupId;
  final int? teacherId;
  final String date;
  final String startTime;
  final int durationMin;
  final String status;
  final bool adHoc;
  final DateTime? conductedAt;

  /// Когда преподаватель начал урок («Начать урок»). Отметки доступны только
  /// после начала и в течение часа после; null — урок ещё не начат.
  final DateTime? openedAt;
  final String topic;
  final String homework;

  bool get isConducted => status == 'conducted';

  LessonDto copyWith({
    String? status,
    DateTime? conductedAt,
    DateTime? openedAt,
    String? topic,
    String? homework,
  }) {
    return LessonDto(
      id: id,
      groupId: groupId,
      teacherId: teacherId,
      date: date,
      startTime: startTime,
      durationMin: durationMin,
      status: status ?? this.status,
      adHoc: adHoc,
      conductedAt: conductedAt ?? this.conductedAt,
      openedAt: openedAt ?? this.openedAt,
      topic: topic ?? this.topic,
      homework: homework ?? this.homework,
    );
  }

  factory LessonDto.fromJson(Map<String, dynamic> json) {
    return LessonDto(
      id: (json['id'] as num).toInt(),
      groupId: (json['groupId'] as num).toInt(),
      teacherId: (json['teacherId'] as num?)?.toInt(),
      date: (json['date'] ?? '').toString(),
      startTime: (json['startTime'] ?? '').toString(),
      durationMin: (json['durationMin'] as num? ?? 90).toInt(),
      status: (json['status'] ?? 'planned').toString(),
      adHoc: json['adHoc'] == true,
      conductedAt: json['conductedAt'] != null
          ? DateTime.parse(json['conductedAt'].toString())
          : null,
      openedAt: json['openedAt'] != null
          ? DateTime.parse(json['openedAt'].toString())
          : null,
      topic: (json['topic'] ?? '').toString(),
      homework: (json['homework'] ?? '').toString(),
    );
  }
}

/// Статусы посещаемости (LRN-TCH-020).
enum AttendanceStatus {
  present('present'),
  late('late'),
  absent('absent'),
  excused('excused');

  const AttendanceStatus(this.apiValue);
  final String apiValue;

  static AttendanceStatus fromApi(String raw) {
    return AttendanceStatus.values.firstWhere(
      (s) => s.apiValue == raw,
      orElse: () => AttendanceStatus.absent,
    );
  }
}

/// Статус выполнения домашнего задания на уроке.
enum HomeworkStatus {
  none('none'),
  done('done'),
  partial('partial'),
  notDone('not_done');

  const HomeworkStatus(this.apiValue);
  final String apiValue;

  static HomeworkStatus fromApi(String raw) {
    return HomeworkStatus.values.firstWhere(
      (s) => s.apiValue == raw,
      orElse: () => HomeworkStatus.none,
    );
  }
}

/// Тип выставленной оценки.
enum GradeKind {
  lesson('lesson'),
  homework('homework'),
  exam('exam');

  const GradeKind(this.apiValue);
  final String apiValue;

  static GradeKind fromApi(String raw) {
    return GradeKind.values.firstWhere(
      (s) => s.apiValue == raw,
      orElse: () => GradeKind.lesson,
    );
  }
}

/// Отметка ученика на занятии (AttendanceDTO в journal/dto.go).
class AttendanceEntry {
  const AttendanceEntry({
    required this.studentId,
    required this.name,
    required this.status,
    this.lateMin = 0,
    this.grade,
    this.gradeKind = GradeKind.lesson,
    this.hwStatus = HomeworkStatus.none,
    this.tags = '',
    this.comment = '',
    this.reportToCenter = false,
  });

  final int studentId;
  final String name;
  final AttendanceStatus status;
  final int lateMin;
  final int? grade;
  final GradeKind gradeKind;
  final HomeworkStatus hwStatus;
  final String tags;
  final String comment;
  final bool reportToCenter;

  AttendanceEntry copyWith({
    AttendanceStatus? status,
    int? lateMin,
    int? grade,
    bool clearGrade = false,
    GradeKind? gradeKind,
    HomeworkStatus? hwStatus,
    String? tags,
    String? comment,
    bool? reportToCenter,
  }) {
    return AttendanceEntry(
      studentId: studentId,
      name: name,
      status: status ?? this.status,
      lateMin: lateMin ?? this.lateMin,
      grade: clearGrade ? null : (grade ?? this.grade),
      gradeKind: gradeKind ?? this.gradeKind,
      hwStatus: hwStatus ?? this.hwStatus,
      tags: tags ?? this.tags,
      comment: comment ?? this.comment,
      reportToCenter: reportToCenter ?? this.reportToCenter,
    );
  }

  factory AttendanceEntry.fromJson(Map<String, dynamic> json) {
    return AttendanceEntry(
      studentId: (json['studentId'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      status: AttendanceStatus.fromApi((json['status'] ?? 'absent').toString()),
      lateMin: (json['lateMin'] as num? ?? 0).toInt(),
      grade: (json['grade'] as num?)?.toInt(),
      gradeKind: GradeKind.fromApi((json['gradeKind'] ?? 'lesson').toString()),
      hwStatus: HomeworkStatus.fromApi((json['hwStatus'] ?? 'none').toString()),
      tags: (json['tags'] ?? '').toString(),
      comment: (json['comment'] ?? '').toString(),
      reportToCenter: json['reportToCenter'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'studentId': studentId,
        'status': status.apiValue,
        'lateMin': status == AttendanceStatus.late ? lateMin : 0,
        'grade': grade,
        'gradeKind': gradeKind.apiValue,
        'hwStatus': hwStatus.apiValue,
        'tags': tags.trim(),
        'comment': comment.trim(),
        'reportToCenter': reportToCenter,
      };
}

/// Детали занятия с ростером (LessonDetail в journal/dto.go).
class LessonDetail {
  const LessonDetail({
    required this.lesson,
    required this.students,
  });

  final LessonDto lesson;
  final List<AttendanceEntry> students;

  factory LessonDetail.fromJson(Map<String, dynamic> json) {
    return LessonDetail(
      lesson: LessonDto.fromJson(json['lesson'] as Map<String, dynamic>),
      students: (json['students'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(AttendanceEntry.fromJson)
          .toList(),
    );
  }
}

/// Бюджет бонусных баллов группы (BudgetDTO в journal/points.go).
class PointBudget {
  const PointBudget({
    required this.groupId,
    required this.period,
    required this.amount,
    required this.spent,
    required this.remaining,
  });

  final int groupId;
  final String period; // week | month
  final int amount;
  final int spent;
  final int remaining;

  factory PointBudget.fromJson(Map<String, dynamic> json) {
    return PointBudget(
      groupId: (json['groupId'] as num).toInt(),
      period: (json['period'] ?? 'week').toString(),
      amount: (json['amount'] as num? ?? 0).toInt(),
      spent: (json['spent'] as num? ?? 0).toInt(),
      remaining: (json['remaining'] as num? ?? 0).toInt(),
    );
  }
}

/// Вопрос теста с автопроверкой (Question в journal/model.go).
class TestQuestion {
  const TestQuestion({
    required this.text,
    required this.options,
    required this.correct,
  });

  final String text;
  final List<String> options;
  final int correct;

  factory TestQuestion.fromJson(Map<String, dynamic> json) {
    return TestQuestion(
      text: (json['text'] ?? '').toString(),
      options: (json['options'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(),
      correct: (json['correct'] as num? ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text.trim(),
        'options': options,
        'correct': correct,
      };
}

/// Запись о прохождении теста конкретным учеником (LRN-TCH-030).
class TestSubmissionSummary {
  const TestSubmissionSummary({
    required this.studentName,
    required this.scorePct,
    required this.correctAnswers,
    required this.totalQuestions,
    required this.submittedAtLabel,
  });

  final String studentName;
  final int scorePct;
  final int correctAnswers;
  final int totalQuestions;
  final String submittedAtLabel;
}

/// Тест группы/урока (TestDTO в journal/tests.go).
class TeacherTest {
  const TeacherTest({
    required this.id,
    this.groupId,
    this.lessonId,
    required this.title,
    required this.questions,
    this.submissionsCount = 0,
    this.avgScorePct,
    this.timeLimitMin = 15,
    this.submissions = const [],
    this.myScorePct,
    this.mySubmittedAt,
  });

  final int id;
  final int? groupId;
  final int? lessonId;
  final String title;
  final List<TestQuestion> questions;
  final int submissionsCount;
  final int? avgScorePct;
  final int timeLimitMin;
  final List<TestSubmissionSummary> submissions;

  /// Результат самого ученика (GET /me/tests): процент и время сдачи; null — не проходил.
  final int? myScorePct;
  final DateTime? mySubmittedAt;

  factory TeacherTest.fromJson(Map<String, dynamic> json) {
    return TeacherTest(
      id: (json['id'] as num).toInt(),
      groupId: (json['groupId'] as num?)?.toInt(),
      lessonId: (json['lessonId'] as num?)?.toInt(),
      title: (json['title'] ?? '').toString(),
      questions: (json['questions'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TestQuestion.fromJson)
          .toList(),
    );
  }
}

/// Запись аудита начисления бонусных баллов ученику (LRN-TCH-040 / BR-011).
class PointTransaction {
  const PointTransaction({
    required this.id,
    required this.groupId,
    required this.studentId,
    required this.studentName,
    required this.amount,
    required this.reason,
    required this.createdAt,
  });

  final int id;
  final int groupId;
  final int studentId;
  final String studentName;
  final int amount;
  final String reason;
  final DateTime createdAt;
}

/// Результат интерактивного прохождения теста с автопроверкой (LRN-TCH-030).
class TestAttemptResult {
  const TestAttemptResult({
    required this.testId,
    required this.totalQuestions,
    required this.correctAnswers,
    required this.scorePct,
    required this.earnedCoins,
    required this.submittedAt,
    this.chosenAnswers = const [],
    this.transferredToJournal = true,
  });

  final int testId;
  final int totalQuestions;
  final int correctAnswers;
  final int scorePct;
  final int earnedCoins;
  final DateTime submittedAt;
  final List<int> chosenAnswers;
  final bool transferredToJournal;
}


import '../../core/grading/quiz_models.dart';
import 'journal_models.dart';

/// Статус передачи курса в центр. Сейчас центр принимает курс сразу ([transferred]);
/// [approved] и [rejected] зарезервированы под будущий шаг согласования администратором центра.
enum TransferStatus {
  transferred,
  approved,
  rejected;

  static TransferStatus parse(String raw) => TransferStatus.values.firstWhere(
        (e) => e.name == raw,
        orElse: () => TransferStatus.transferred,
      );
}

/// Запись о передаче курса преподавателя в центр (бейдж «передан в центр X»).
class CourseTransfer {
  const CourseTransfer({
    required this.centerId,
    required this.centerName,
    required this.status,
    required this.at,
    this.centerCourseId,
  });

  final int centerId;
  final String centerName;
  final TransferStatus status;
  final DateTime at;

  /// Идентификатор копии курса в каталоге центра.
  final int? centerCourseId;
}

/// Режим отбора вопросов для теста курса.
enum QuizSelectionMode {
  fixed,
  random;

  static QuizSelectionMode parse(String raw) => QuizSelectionMode.values
      .firstWhere((e) => e.name == raw, orElse: () => QuizSelectionMode.fixed);
}

/// Девять типов элементов для конструктора материалов курса и урока.
enum MaterialUiType {
  note,
  video,
  homework,
  quiz,
  practice,
  pdf,
  slides,
  audio,
  link;

  static MaterialUiType parse(String raw) => MaterialUiType.values
      .firstWhere((e) => e.name == raw, orElse: () => MaterialUiType.note);
}

/// Настройки выдачи теста конкретной группе (окно дат, попытки, проходной балл).
class QuizGroupConfig {
  const QuizGroupConfig({
    this.openDate = '06.12',
    this.closeDate = '13.12',
    this.attempts = 2,
    this.passPct = 60,
  });

  final String openDate;
  final String closeDate;

  /// `0` означает неограниченное число попыток (`∞`).
  final int attempts;
  final int passPct;

  String get attemptsLabel => attempts == 0 ? '∞' : '$attempts';

  QuizGroupConfig copyWith({
    String? openDate,
    String? closeDate,
    int? attempts,
    int? passPct,
  }) =>
      QuizGroupConfig(
        openDate: openDate ?? this.openDate,
        closeDate: closeDate ?? this.closeDate,
        attempts: attempts ?? this.attempts,
        passPct: passPct ?? this.passPct,
      );

  @override
  bool operator ==(Object other) =>
      other is QuizGroupConfig &&
      other.openDate == openDate &&
      other.closeDate == closeDate &&
      other.attempts == attempts &&
      other.passPct == passPct;

  @override
  int get hashCode => Object.hash(openDate, closeDate, attempts, passPct);
}

/// Элемент урока внутри структуры курса (шаблон для синхронизации с группой).
class CourseLessonItem {
  const CourseLessonItem({
    required this.id,
    required this.uiType,
    required this.title,
    this.meta = '',
    this.quizId,
    this.text = '',
    this.maxPoints = 10,
  });

  final String id;
  final MaterialUiType uiType;
  final String title;
  final String meta;
  final int? quizId;
  final String text;
  final int maxPoints;

  bool get isQuiz => uiType == MaterialUiType.quiz;
  bool get isAssignment =>
      uiType == MaterialUiType.homework || uiType == MaterialUiType.practice;

  CourseLessonItem copyWith({
    String? id,
    MaterialUiType? uiType,
    String? title,
    String? meta,
    int? quizId,
    String? text,
    int? maxPoints,
  }) =>
      CourseLessonItem(
        id: id ?? this.id,
        uiType: uiType ?? this.uiType,
        title: title ?? this.title,
        meta: meta ?? this.meta,
        quizId: quizId ?? this.quizId,
        text: text ?? this.text,
        maxPoints: maxPoints ?? this.maxPoints,
      );
}

/// Урок внутри раздела курса.
class CourseLesson {
  const CourseLesson({
    required this.id,
    required this.title,
    this.dur = '45 мин',
    this.tags = const [],
    this.items = const [],
  });

  final String id;
  final String title;
  final String dur;
  final List<String> tags;
  final List<CourseLessonItem> items;

  CourseLesson copyWith({
    String? id,
    String? title,
    String? dur,
    List<String>? tags,
    List<CourseLessonItem>? items,
  }) =>
      CourseLesson(
        id: id ?? this.id,
        title: title ?? this.title,
        dur: dur ?? this.dur,
        tags: tags ?? this.tags,
        items: items ?? this.items,
      );
}

/// Раздел программы курса.
class CourseSection {
  const CourseSection({
    required this.id,
    required this.title,
    this.lessons = const [],
  });

  final String id;
  final String title;
  final List<CourseLesson> lessons;

  CourseSection copyWith({
    String? id,
    String? title,
    List<CourseLesson>? lessons,
  }) =>
      CourseSection(
        id: id ?? this.id,
        title: title ?? this.title,
        lessons: lessons ?? this.lessons,
      );
}

/// Тест курса с типами вопросов, режимом проверки и банком вопросов.
class CourseTest {
  const CourseTest({
    required this.id,
    required this.courseId,
    required this.title,
    required this.mode,
    required this.questions,
    this.bankCount,
    this.selectionMode = QuizSelectionMode.fixed,
    this.questionCount,
  });

  final int id;
  final int courseId;
  final String title;
  final GradingMode mode;
  final List<QuizQuestion> questions;

  /// Общий размер банка вопросов (если больше [questions.length]).
  final int? bankCount;
  final QuizSelectionMode selectionMode;

  /// Сколько вопросов выбирается ученику за попытку.
  final int? questionCount;

  int get effectiveBankCount => bankCount ?? questions.length;
  int get effectiveQuestionCount => questionCount ?? questions.length;

  CourseTest copyWith({
    String? title,
    GradingMode? mode,
    List<QuizQuestion>? questions,
    int? bankCount,
    QuizSelectionMode? selectionMode,
    int? questionCount,
  }) =>
      CourseTest(
        id: id,
        courseId: courseId,
        title: title ?? this.title,
        mode: mode ?? this.mode,
        questions: questions ?? this.questions,
        bankCount: bankCount ?? this.bankCount,
        selectionMode: selectionMode ?? this.selectionMode,
        questionCount: questionCount ?? this.questionCount,
      );
}

/// Курс. [centerId] == null — личный курс преподавателя; иначе это курс в каталоге центра.
/// Автор ([authorId], [authorName]) сохраняется при передаче в центр.
class Course {
  const Course({
    required this.id,
    required this.title,
    required this.description,
    required this.subject,
    required this.level,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    this.centerId,
    this.centerName = '',
    this.sourceCourseId,
    this.transferStatus,
    this.materials = const [],
    this.tests = const [],
    this.transfers = const [],
    this.sections = const [],
    this.tags = const [],
    this.coverKey = '',
    this.archived = false,
    this.allowed = true,
    this.isMineInCenter = false,
    this.recentOrder = 0,
  });

  final int id;
  final String title;
  final String description;
  final String subject;
  final String level; // beginner | intermediate | advanced
  final int authorId;
  final String authorName;
  final DateTime createdAt;
  final int? centerId;
  final String centerName;

  /// Для копии в центре: исходный личный курс преподавателя.
  final int? sourceCourseId;

  /// Для копии в центре: статус передачи.
  final TransferStatus? transferStatus;
  final List<LessonMaterial> materials;
  final List<CourseTest> tests;

  /// Для личного курса: куда он передан.
  final List<CourseTransfer> transfers;

  /// Структурированная программа курса: разделы → уроки → элементы.
  final List<CourseSection> sections;
  final List<String> tags;
  final String coverKey;
  final bool archived;
  final bool allowed;
  final bool isMineInCenter;
  final int recentOrder;

  bool get isPersonal => centerId == null;

  /// Может быть прикреплён к группе согласно правилам прототипа.
  bool get canAttach => !archived && !isMineInCenter && (isPersonal || allowed);

  int get sectionCount => sections.length;
  int get lessonCount =>
      sections.fold<int>(0, (sum, s) => sum + s.lessons.length);
  int get itemCount => sections.fold<int>(
      0,
      (sum, s) =>
          sum + s.lessons.fold<int>(0, (ls, l) => ls + l.items.length));

  Course copyWith({
    String? title,
    String? description,
    String? subject,
    String? level,
    List<LessonMaterial>? materials,
    List<CourseTest>? tests,
    List<CourseTransfer>? transfers,
    List<CourseSection>? sections,
    List<String>? tags,
    String? coverKey,
    bool? archived,
    bool? allowed,
    bool? isMineInCenter,
    int? recentOrder,
  }) =>
      Course(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        subject: subject ?? this.subject,
        level: level ?? this.level,
        authorId: authorId,
        authorName: authorName,
        createdAt: createdAt,
        centerId: centerId,
        centerName: centerName,
        sourceCourseId: sourceCourseId,
        transferStatus: transferStatus,
        materials: materials ?? this.materials,
        tests: tests ?? this.tests,
        transfers: transfers ?? this.transfers,
        sections: sections ?? this.sections,
        tags: tags ?? this.tags,
        coverKey: coverKey ?? this.coverKey,
        archived: archived ?? this.archived,
        allowed: allowed ?? this.allowed,
        isMineInCenter: isMineInCenter ?? this.isMineInCenter,
        recentOrder: recentOrder ?? this.recentOrder,
      );
}

/// Сданная попытка теста курса. [manualAwards] — целые баллы преподавателя по индексу вопроса.
class QuizSubmission {
  const QuizSubmission({
    required this.id,
    required this.testId,
    required this.studentName,
    required this.answers,
    required this.submittedAt,
    this.manualAwards = const {},
  });

  final int id;
  final int testId;
  final String studentName;
  final List<QuizAnswer> answers;
  final DateTime submittedAt;
  final Map<int, int> manualAwards;

  QuizSubmission withAward(int questionIndex, int points) => QuizSubmission(
        id: id,
        testId: testId,
        studentName: studentName,
        answers: answers,
        submittedAt: submittedAt,
        manualAwards: {...manualAwards, questionIndex: points},
      );
}

/// Элемент очереди ручной проверки: попытка, тест и итог (с учётом уже выставленных оценок).
class ReviewItem {
  const ReviewItem({
    required this.submission,
    required this.test,
    required this.courseTitle,
    required this.score,
  });

  final QuizSubmission submission;
  final CourseTest test;
  final String courseTitle;
  final QuizScore score;

  /// Индексы вопросов, которые ждут оценки.
  List<int> get pendingQuestions => [
        for (var i = 0; i < score.perQuestion.length; i++)
          if (score.perQuestion[i].pending) i,
      ];
}

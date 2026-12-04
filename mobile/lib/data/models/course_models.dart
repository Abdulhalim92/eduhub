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

/// Тест курса с типами вопросов и режимом проверки.
class CourseTest {
  const CourseTest({
    required this.id,
    required this.courseId,
    required this.title,
    required this.mode,
    required this.questions,
  });

  final int id;
  final int courseId;
  final String title;
  final GradingMode mode;
  final List<QuizQuestion> questions;
}

/// Курс. [centerId] == null — личный курс преподавателя; иначе это копия в каталоге центра.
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

  bool get isPersonal => centerId == null;

  Course copyWith({
    List<LessonMaterial>? materials,
    List<CourseTest>? tests,
    List<CourseTransfer>? transfers,
  }) =>
      Course(
        id: id,
        title: title,
        description: description,
        subject: subject,
        level: level,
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

import 'course_models.dart';

/// Тип единицы содержимого темы: материал (без оценки), задание (с оценкой), тест.
enum ContentKind {
  material,
  assignment,
  quiz;

  static ContentKind parse(String raw) => ContentKind.values
      .firstWhere((e) => e.name == raw, orElse: () => ContentKind.material);
}

/// Формат материала.
enum MaterialFormat {
  pdf,
  video,
  slides,
  link,
  audio,

  /// Конспект: текст с простой разметкой хранится в содержимом материала.
  note;

  static MaterialFormat parse(String raw) => MaterialFormat.values
      .firstWhere((e) => e.name == raw, orElse: () => MaterialFormat.link);
}

/// Вид задания: практика на уроке или домашнее.
enum AssignmentKind {
  practice,
  homework;

  static AssignmentKind parse(String raw) => AssignmentKind.values
      .firstWhere((e) => e.name == raw, orElse: () => AssignmentKind.homework);
}

/// Статус публикации. Ученик видит только `published` и только после даты открытия.
enum PublishStatus {
  draft,
  published,
  archived;

  static PublishStatus parse(String raw) => PublishStatus.values
      .firstWhere((e) => e.name == raw, orElse: () => PublishStatus.draft);
}

/// Единица содержимого темы. Поля вида зависят от [kind]:
///  - material: [format], [url] (ссылка или имя файла);
///  - assignment: [assignmentKind], [text], [dueAt], [maxPoints] (целые), [attachments];
///  - quiz: [quizId], [quizTitle] (ссылка на существующий тест курса, или копия для группы).
class ContentItem {
  const ContentItem({
    required this.id,
    required this.topicId,
    required this.kind,
    required this.title,
    this.status = PublishStatus.draft,
    this.openAt,
    this.order = 0,
    this.createdAt,
    this.format,
    this.url = '',
    this.assignmentKind,
    this.text = '',
    this.dueAt,
    this.maxPoints = 10,
    this.attachments = const [],
    this.quizId,
    this.quizTitle = '',
    this.isOwn = false,
    this.isQuizCopy = false,
    this.quizConfig,
    this.durOrSize = '',
    this.uiType,
  });

  final int id;
  final int topicId;
  final ContentKind kind;
  final String title;
  final PublishStatus status;

  /// «Показать ученикам с …». null — сразу после публикации.
  final DateTime? openAt;
  final int order;
  final DateTime? createdAt;

  final MaterialFormat? format;
  final String url;

  final AssignmentKind? assignmentKind;
  final String text;
  final DateTime? dueAt;
  final int maxPoints;
  final List<String> attachments;

  final int? quizId;
  final String quizTitle;

  /// Элемент добавлен преподавателем прямо в урок группы («мой материал»).
  final bool isOwn;

  /// Тест переведён в независимую копию для группы (изменения не затрагивают курс).
  final bool isQuizCopy;

  /// Настройки выдачи теста в группе.
  final QuizGroupConfig? quizConfig;

  /// Метаданные размера/длительности из прототипа («4 мин», «2.1 МБ»).
  final String durOrSize;

  /// Исходный тип UI из 9-типовой сетки (сохраняет различие note/practice/pdf и т.д.).
  final MaterialUiType? uiType;

  ContentItem copyWith({
    int? id,
    int? topicId,
    String? title,
    PublishStatus? status,
    DateTime? openAt,
    bool clearOpenAt = false,
    int? order,
    DateTime? createdAt,
    MaterialFormat? format,
    String? url,
    AssignmentKind? assignmentKind,
    String? text,
    DateTime? dueAt,
    bool clearDueAt = false,
    int? maxPoints,
    List<String>? attachments,
    int? quizId,
    String? quizTitle,
    bool? isOwn,
    bool? isQuizCopy,
    QuizGroupConfig? quizConfig,
    bool clearQuizConfig = false,
    String? durOrSize,
    MaterialUiType? uiType,
  }) =>
      ContentItem(
        id: id ?? this.id,
        topicId: topicId ?? this.topicId,
        kind: kind,
        title: title ?? this.title,
        status: status ?? this.status,
        openAt: clearOpenAt ? null : (openAt ?? this.openAt),
        order: order ?? this.order,
        createdAt: createdAt ?? this.createdAt,
        format: format ?? this.format,
        url: url ?? this.url,
        assignmentKind: assignmentKind ?? this.assignmentKind,
        text: text ?? this.text,
        dueAt: clearDueAt ? null : (dueAt ?? this.dueAt),
        maxPoints: maxPoints ?? this.maxPoints,
        attachments: attachments ?? this.attachments,
        quizId: quizId ?? this.quizId,
        quizTitle: quizTitle ?? this.quizTitle,
        isOwn: isOwn ?? this.isOwn,
        isQuizCopy: isQuizCopy ?? this.isQuizCopy,
        quizConfig:
            clearQuizConfig ? null : (quizConfig ?? this.quizConfig),
        durOrSize: durOrSize ?? this.durOrSize,
        uiType: uiType ?? this.uiType,
      );
}

/// Тема группы. Привязана к занятию расписания, если оно известно ([lessonDate], [lessonId]);
/// иначе «свободная» тема. [sourceCourseId] и [sourceLessonId] связывают её с курсом группы.
class Topic {
  const Topic({
    required this.id,
    required this.groupId,
    required this.groupName,
    required this.courseName,
    required this.title,
    this.lessonId,
    this.lessonDate,
    this.sequentialUnlock = false,
    this.order = 0,
    this.items = const [],
    this.createdAt,
    this.sourceCourseId,
    this.sourceLessonId,
    this.tags = const [],
  });

  final int id;
  final int groupId;
  final String groupName;
  final String courseName;
  final String title;

  /// Идентификатор занятия (появляется у проведённых/открытых занятий).
  final int? lessonId;

  /// Дата занятия `YYYY-MM-DD`: достаточна для привязки к слоту расписания.
  final String? lessonDate;
  final bool sequentialUnlock;
  final int order;
  final List<ContentItem> items;
  final DateTime? createdAt;

  /// Связь с курсом и уроком курса для синхронизации группы (прототип `c`, `les`).
  final int? sourceCourseId;
  final String? sourceLessonId;
  final List<String> tags;

  bool get isFree => lessonDate == null && lessonId == null;

  Topic copyWith({
    int? id,
    int? groupId,
    String? groupName,
    String? courseName,
    String? title,
    int? lessonId,
    String? lessonDate,
    bool clearLesson = false,
    bool? sequentialUnlock,
    int? order,
    List<ContentItem>? items,
    DateTime? createdAt,
    int? sourceCourseId,
    String? sourceLessonId,
    bool clearSource = false,
    List<String>? tags,
  }) =>
      Topic(
        id: id ?? this.id,
        groupId: groupId ?? this.groupId,
        groupName: groupName ?? this.groupName,
        courseName: courseName ?? this.courseName,
        title: title ?? this.title,
        lessonId: clearLesson ? null : (lessonId ?? this.lessonId),
        lessonDate: clearLesson ? null : (lessonDate ?? this.lessonDate),
        sequentialUnlock: sequentialUnlock ?? this.sequentialUnlock,
        order: order ?? this.order,
        items: items ?? this.items,
        createdAt: createdAt ?? this.createdAt,
        sourceCourseId:
            clearSource ? null : (sourceCourseId ?? this.sourceCourseId),
        sourceLessonId:
            clearSource ? null : (sourceLessonId ?? this.sourceLessonId),
        tags: tags ?? this.tags,
      );
}

/// Счётчики по элементу для преподавателя: «открыли / сдали / проверено / не сдали».
/// Инвариант: `graded <= submitted <= opened <= total` (сдать можно только открыв).
class ItemProgress {
  const ItemProgress._(this.total, this.opened, this.submitted, this.graded);

  factory ItemProgress({
    required int total,
    int opened = 0,
    int submitted = 0,
    int graded = 0,
  }) {
    final t = total < 0 ? 0 : total;
    final s = submitted.clamp(0, t);
    final o = opened.clamp(s, t);
    final g = graded.clamp(0, s);
    return ItemProgress._(t, o, s, g);
  }

  static const zero = ItemProgress._(0, 0, 0, 0);

  final int total;
  final int opened;
  final int submitted;
  final int graded;

  int get notSubmitted => total - submitted;

  /// Сдано, но ещё не проверено.
  int get toReview => submitted - graded;
}

/// Сдача задания учеником. [points] — целые баллы; null — ещё не проверено.
class AssignmentSubmission {
  const AssignmentSubmission({
    required this.id,
    required this.itemId,
    required this.studentId,
    required this.studentName,
    required this.submittedAt,
    this.text = '',
    this.points,
    this.comment = '',
    this.gradedAt,
  });

  final int id;
  final int itemId;
  final int studentId;
  final String studentName;
  final String text;
  final DateTime submittedAt;
  final int? points;
  final String comment;
  final DateTime? gradedAt;

  bool get isGraded => points != null;

  AssignmentSubmission graded(int points, String comment, DateTime at) =>
      AssignmentSubmission(
        id: id,
        itemId: itemId,
        studentId: studentId,
        studentName: studentName,
        text: text,
        submittedAt: submittedAt,
        points: points,
        comment: comment,
        gradedAt: at,
      );
}

/// Сдача вместе с заданием: элемент очереди проверки заданий.
class AssignmentReviewItem {
  const AssignmentReviewItem({
    required this.submission,
    required this.item,
    required this.topicTitle,
    required this.groupName,
  });

  final AssignmentSubmission submission;
  final ContentItem item;
  final String topicTitle;
  final String groupName;
}

/// Режим списка «Материалов».
enum ContentView { byGroup, byLesson, all }

/// Запрос страницы содержимого: режим, поиск и фильтры.
/// Подвид материала для фильтра: видео или всё остальное (PDF, слайды, конспекты, ссылки).
enum MaterialMedia {
  text,
  video;

  /// Подходит ли формат [f]. Материал без формата считается текстовым.
  bool matches(MaterialFormat? f) =>
      this == MaterialMedia.video ? f == MaterialFormat.video : f != MaterialFormat.video;
}

class ContentQuery {
  const ContentQuery({
    this.view = ContentView.byGroup,
    this.search = '',
    this.kind,
    this.status,
    this.groupId,
    this.media,
  });

  final ContentView view;
  final String search;
  final ContentKind? kind;
  final PublishStatus? status;
  final int? groupId;

  /// Только для материалов: «Текстовые» или «Видео». У ДЗ и тестов не действует.
  final MaterialMedia? media;

  bool get hasFilters =>
      search.trim().isNotEmpty ||
      kind != null ||
      status != null ||
      groupId != null ||
      media != null;

  ContentQuery copyWith({
    ContentView? view,
    String? search,
    ContentKind? kind,
    bool clearKind = false,
    PublishStatus? status,
    bool clearStatus = false,
    int? groupId,
    bool clearGroup = false,
    MaterialMedia? media,
    bool clearMedia = false,
  }) =>
      ContentQuery(
        view: view ?? this.view,
        search: search ?? this.search,
        kind: clearKind ? null : (kind ?? this.kind),
        status: clearStatus ? null : (status ?? this.status),
        groupId: clearGroup ? null : (groupId ?? this.groupId),
        // Подвид имеет смысл только у материалов: при смене раздела сбрасываем.
        media: clearMedia ||
                clearKind ||
                (kind != null && kind != ContentKind.material)
            ? null
            : (media ?? this.media),
      );

  String get key =>
      '${view.name}|${search.trim().toLowerCase()}|$kind|$status|$groupId|$media';
}

/// Строка списка: элемент и тема (без вложенных элементов).
class ContentEntry {
  const ContentEntry({required this.item, required this.topic});
  final ContentItem item;
  final Topic topic;
}

/// Страница списка. [total] — по всему отфильтрованному набору; [progress] — по id элемента
/// (приходит вместе со страницей, без запроса на каждую строку).
class ContentPage {
  const ContentPage({
    required this.entries,
    required this.total,
    required this.page,
    required this.pageSize,
    this.progress = const {},
  });

  final List<ContentEntry> entries;
  final int total;
  final int page;
  final int pageSize;
  final Map<int, ItemProgress> progress;

  bool get hasMore => page * pageSize < total;
}

/// Что ученик видит в теме: элемент и признак «закрыт» при последовательном открытии.
class StudentItemView {
  const StudentItemView({required this.item, required this.locked});
  final ContentItem item;
  final bool locked;
}

import '../../core/error/api_error.dart';
import '../../core/materials/content_logic.dart';
import '../models/course_models.dart';
import '../models/journal_models.dart';
import '../models/material_content_models.dart';
import '../models/material_models.dart';
import 'mock_seed_content.dart';

/// Состояние «Материалов» в памяти для DataMode.mock: темы, элементы, сдачи заданий.
/// Данные синхронизированы с прототипом: 14 тем across 3 центра и точный прогресс.
class MockMaterialStore implements SeedContentSink {
  MockMaterialStore({
    required Map<int, List<TeacherGroup>> Function() groups,
    DateTime Function()? now,
    void Function(SeedContentSink sink, DateTime now)? extraSeed,
  })  : _groups = groups,
        _now = now ?? DateTime.now {
    _seed();
    extraSeed?.call(this, _now());
  }

  final Map<int, List<TeacherGroup>> Function() _groups;
  final DateTime Function() _now;

  int _topicId = 3000;
  int _itemId = 60000;
  int _submissionId = 5000;

  final Map<int, List<Topic>> _topics = {}; // centerId -> темы
  final Map<int, List<AssignmentSubmission>> _subs = {}; // itemId -> сдачи
  final Map<int, _Stats> _stats = {}; // itemId -> открытия/сдачи

  List<Topic> _of(int centerId) => _topics.putIfAbsent(centerId, () => []);

  TeacherGroup? _group(int centerId, int groupId) {
    for (final g in _groups()[centerId] ?? const <TeacherGroup>[]) {
      if (g.id == groupId) return g;
    }
    return null;
  }

  Map<int, int?> _groupCourseMap(int centerId) => {
        for (final g in _groups()[centerId] ?? const <TeacherGroup>[])
          g.id: g.courseId,
      };

  List<Topic> _activeTopics(int centerId) {
    final map = _groupCourseMap(centerId);
    return [
      for (final t in _of(centerId))
        if (isTopicActiveForGroups(t, map)) t,
    ];
  }

  static ApiException _invalid(String field, String message) => ApiException(
        code: 'VALIDATION',
        message: message,
        fields: {field: message},
      );

  // --- чтение ---

  ContentPage page(int centerId, ContentQuery q,
      {int page = 1, int pageSize = 10}) {
    return queryContent(_activeTopics(centerId), q,
        page: page,
        pageSize: pageSize,
        progressOf: (i, t) => _progress(centerId, i, t));
  }

  List<Topic> topicsOf(int centerId, {int? groupId}) => [
        for (final t in _activeTopics(centerId))
          if (groupId == null || t.groupId == groupId) t,
      ];

  Topic? topic(int centerId, int topicId) {
    for (final t in _of(centerId)) {
      if (t.id == topicId) return t;
    }
    return null;
  }

  ItemProgress _progress(int centerId, ContentItem i, Topic t) {
    final total = _group(centerId, t.groupId)?.students.length ?? 0;
    final live = i.status == PublishStatus.published &&
        (i.openAt == null || !i.openAt!.isAfter(_now()));
    if (!live) return ItemProgress(total: total);
    if (i.kind == ContentKind.assignment) {
      final subs = _subs[i.id] ?? const <AssignmentSubmission>[];
      final st = _stats[i.id];
      return ItemProgress(
        total: total,
        opened: st?.opened ?? subs.length,
        submitted: subs.length,
        graded: subs.where((s) => s.isGraded).length,
      );
    }
    final st = _stats[i.id];
    return ItemProgress(
      total: total,
      opened: st?.opened ?? 0,
      submitted: i.kind == ContentKind.material ? 0 : st?.submitted ?? 0,
      graded: i.kind == ContentKind.material ? 0 : st?.graded ?? 0,
    );
  }

  // --- синхронизация курса группы (прототип `syncGroup` / `themeOf`) ---

  static const _schedDates = <int, List<String>>{
    10: ['2026-12-15', '2026-12-18', '2026-12-22', '2026-12-25', '2026-12-29'],
    11: ['2026-12-12', '2026-12-15', '2026-12-19', '2026-12-22', '2026-12-26'],
    12: ['2026-12-14', '2026-12-17', '2026-12-21', '2026-12-24', '2026-12-28'],
    20: ['2026-12-13', '2026-12-16', '2026-12-20', '2026-12-23', '2026-12-27'],
    21: ['2026-12-14', '2026-12-17', '2026-12-21', '2026-12-24', '2026-12-28'],
    30: ['2026-12-12', '2026-12-15', '2026-12-19', '2026-12-22', '2026-12-26'],
    31: ['2026-12-13', '2026-12-16', '2026-12-20', '2026-12-23', '2026-12-27'],
  };

  void syncGroupCourse(int centerId, TeacherGroup group, Course course) {
    final list = _of(centerId);
    final now = _now();
    final sched = _schedDates[group.id] ?? const <String>[];
    var order = 0;
    for (final sec in course.sections) {
      for (final lesson in sec.lessons) {
        order++;
        final existingIdx = list.indexWhere((t) =>
            t.groupId == group.id &&
            t.sourceCourseId == course.id &&
            t.sourceLessonId == lesson.id);
        Topic topic;
        if (existingIdx >= 0) {
          topic = list[existingIdx];
        } else {
          final tid = ++_topicId;
          final fallbackDate =
              (order - 1) < sched.length ? sched[order - 1] : null;
          topic = Topic(
            id: tid,
            groupId: group.id,
            groupName: group.name,
            courseName: course.title,
            title: lesson.title,
            lessonDate: fallbackDate,
            order: order,
            createdAt: now,
            sourceCourseId: course.id,
            sourceLessonId: lesson.id,
            tags: lesson.tags,
          );
          list.add(topic);
        }

        final items = List<ContentItem>.from(topic.items);
        for (final ci in lesson.items) {
          final already =
              items.any((x) => !x.isOwn && x.title == ci.title);
          if (already) continue;
          items.add(_itemFromLessonItem(
            topicId: topic.id,
            ci: ci,
            order: items.length + 1,
            now: now,
          ));
        }

        final updated = topic.copyWith(
          order: order,
          title: lesson.title,
          groupName: group.name,
          courseName: course.title,
          items: items,
        );
        final idx = list.indexWhere((x) => x.id == updated.id);
        if (idx >= 0) list[idx] = updated;
      }
    }
  }

  ContentItem _itemFromLessonItem({
    required int topicId,
    required CourseLessonItem ci,
    required int order,
    required DateTime now,
  }) {
    final id = ++_itemId;
    switch (ci.uiType) {
      case MaterialUiType.quiz:
        return ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.quiz,
          title: ci.title,
          quizId: ci.quizId,
          quizTitle: ci.title,
          quizConfig: const QuizGroupConfig(
            openDate: '',
            closeDate: '',
            attempts: 2,
            passPct: 60,
          ),
          status: PublishStatus.published,
          order: order,
          createdAt: now,
          durOrSize: ci.meta,
          uiType: MaterialUiType.quiz,
        );
      case MaterialUiType.homework:
      case MaterialUiType.practice:
        return ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.assignment,
          title: ci.title,
          assignmentKind: ci.uiType == MaterialUiType.practice
              ? AssignmentKind.practice
              : AssignmentKind.homework,
          text: ci.text.isNotEmpty ? ci.text : ci.title,
          maxPoints: ci.maxPoints,
          status: PublishStatus.published,
          order: order,
          createdAt: now,
          durOrSize: ci.meta,
          uiType: ci.uiType,
        );
      case MaterialUiType.note:
      case MaterialUiType.video:
      case MaterialUiType.pdf:
      case MaterialUiType.slides:
      case MaterialUiType.audio:
      case MaterialUiType.link:
        final fmt = switch (ci.uiType) {
          MaterialUiType.pdf => MaterialFormat.pdf,
          MaterialUiType.video => MaterialFormat.video,
          MaterialUiType.slides => MaterialFormat.slides,
          MaterialUiType.audio => MaterialFormat.audio,
          MaterialUiType.link => MaterialFormat.link,
          _ => MaterialFormat.note,
        };
        return ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.material,
          title: ci.title,
          format: fmt,
          url: fmt == MaterialFormat.link
              ? 'https://example.org/resource'
              : fmt == MaterialFormat.video
                  ? 'https://example.org/video'
                  : '',
          status: PublishStatus.published,
          order: order,
          createdAt: now,
          durOrSize: ci.meta,
          uiType: ci.uiType,
        );
    }
  }

  // --- темы ---

  Topic createTopic(
    int centerId, {
    required int groupId,
    required String title,
    String? lessonDate,
    int? lessonId,
    bool sequentialUnlock = false,
  }) {
    final g = _group(centerId, groupId);
    if (g == null) throw _invalid('groupId', 'Группа не найдена');
    final name = title.trim();
    if (name.runes.length < 3 || name.runes.length > 120) {
      throw _invalid('title', 'Название темы — от 3 до 120 символов');
    }
    final t = Topic(
      id: ++_topicId,
      groupId: groupId,
      groupName: g.name,
      courseName: g.course,
      title: name,
      lessonDate: lessonDate,
      lessonId: lessonId,
      sequentialUnlock: sequentialUnlock,
      order: _of(centerId).where((x) => x.groupId == groupId).length + 1,
      createdAt: _now(),
    );
    _of(centerId).add(t);
    return t;
  }

  Topic updateTopic(
    int centerId,
    int topicId, {
    String? title,
    String? lessonDate,
    int? lessonId,
    bool clearLesson = false,
    bool? sequentialUnlock,
  }) {
    final t = _requireTopic(centerId, topicId);
    if (title != null) {
      final n = title.trim();
      if (n.runes.length < 3 || n.runes.length > 120) {
        throw _invalid('title', 'Название темы — от 3 до 120 символов');
      }
    }
    final u = t.copyWith(
      title: title?.trim(),
      lessonDate: lessonDate,
      lessonId: lessonId,
      clearLesson: clearLesson,
      sequentialUnlock: sequentialUnlock,
    );
    _replaceTopic(centerId, u);
    return u;
  }

  Topic copyTopic(int centerId, int topicId, int targetGroupId) {
    final src = _requireTopic(centerId, topicId);
    final g = _group(centerId, targetGroupId);
    if (g == null) throw _invalid('groupId', 'Группа не найдена');
    final copy = copyTopicToGroup(
      src,
      newTopicId: ++_topicId,
      nextItemId: () => ++_itemId,
      groupId: g.id,
      groupName: g.name,
      courseName: g.course,
      order: _of(centerId).where((x) => x.groupId == g.id).length + 1,
      now: _now(),
    );
    _of(centerId).add(copy);
    return copy;
  }

  // --- элементы ---

  ContentItem saveItem(int centerId, ContentItem item) {
    final title = item.title.trim();
    if (title.runes.length < 3 || title.runes.length > 120) {
      throw _invalid('title', 'Название — от 3 до 120 символов');
    }
    switch (item.kind) {
      case ContentKind.material:
        if (item.format != MaterialFormat.note && item.url.trim().isEmpty) {
          throw _invalid('url', 'Укажите ссылку или файл');
        }
      case ContentKind.assignment:
        if (item.text.trim().isEmpty) {
          throw _invalid('text', 'Опишите задание');
        }
        if (item.maxPoints < 1 || item.maxPoints > 1000) {
          throw _invalid('maxPoints', 'Максимум баллов — целое от 1 до 1000');
        }
      case ContentKind.quiz:
        if (!item.isOwn && item.quizId == null) {
          throw _invalid('quizId', 'Выберите тест');
        }
    }
    final topic = _requireTopic(centerId, item.topicId);
    final now = _now();
    if (item.id == 0) {
      final created = item.copyWith(
        id: ++_itemId,
        title: title,
        order: topic.items.length + 1,
        createdAt: now,
        quizId: item.kind == ContentKind.quiz && item.quizId == null
            ? 90000 + _itemId
            : item.quizId,
        quizConfig: item.kind == ContentKind.quiz
            ? (item.quizConfig ??
                const QuizGroupConfig(
                  openDate: '',
                  closeDate: '',
                  attempts: 2,
                  passPct: 60,
                ))
            : item.quizConfig,
      );
      _replaceTopic(centerId, topic.copyWith(items: [...topic.items, created]));
      return created;
    }
    final updated = item.copyWith(title: title);
    _replaceTopic(
      centerId,
      topic.copyWith(items: [
        for (final i in topic.items) i.id == item.id ? updated : i,
      ]),
    );
    return updated;
  }

  ContentItem updateQuizConfig(
      int centerId, int itemId, QuizGroupConfig config) {
    final (topic, item) = _requireItem(centerId, itemId);
    final updated = item.copyWith(quizConfig: config);
    _replaceTopic(centerId, topic.copyWith(items: [
      for (final i in topic.items) i.id == itemId ? updated : i,
    ]));
    return updated;
  }

  ContentItem toggleQuizCopy(int centerId, int itemId, bool asCopy) {
    final (topic, item) = _requireItem(centerId, itemId);
    final updated = item.copyWith(isQuizCopy: asCopy);
    _replaceTopic(centerId, topic.copyWith(items: [
      for (final i in topic.items) i.id == itemId ? updated : i,
    ]));
    return updated;
  }

  ContentItem setStatus(int centerId, int itemId, PublishStatus status,
      {DateTime? openAt}) {
    final (topic, item) = _requireItem(centerId, itemId);
    final u = item.copyWith(
      status: status,
      openAt: openAt,
      clearOpenAt: openAt == null,
    );
    _replaceTopic(centerId, topic.copyWith(items: [
      for (final i in topic.items) i.id == itemId ? u : i,
    ]));
    return u;
  }

  ContentItem duplicate(int centerId, int itemId, {required String suffix}) {
    final (topic, item) = _requireItem(centerId, itemId);
    final copy = duplicateItem(item,
        newId: ++_itemId,
        copySuffix: suffix,
        order: topic.items.length + 1,
        now: _now());
    _replaceTopic(centerId, topic.copyWith(items: [...topic.items, copy]));
    return copy;
  }

  (Topic, ContentItem) find(int centerId, int itemId) =>
      _requireItem(centerId, itemId);

  ContentItem applyMaterialEdit(int centerId, int itemId, MaterialEdit e) {
    final (topic, item) = _requireItem(centerId, itemId);
    final updated = item.copyWith(
      title: e.title.trim(),
      format: e.format,
      url: e.url.trim(),
      status: e.status,
      openAt: e.openAt,
      clearOpenAt: e.openAt == null,
    );
    if (e.topicId == topic.id) {
      _replaceTopic(centerId, topic.copyWith(items: [
        for (final i in topic.items) i.id == itemId ? updated : i,
      ]));
      return updated;
    }
    final target = _requireTopic(centerId, e.topicId);
    final moved = updated.copyWith(
        topicId: target.id, order: target.items.length + 1);
    _replaceTopic(centerId, topic.copyWith(items: [
      for (final i in topic.items)
        if (i.id != itemId) i,
    ]));
    _replaceTopic(centerId, target.copyWith(items: [...target.items, moved]));
    return moved;
  }

  // --- сдачи заданий ---

  List<AssignmentSubmission> submissionsOf(int centerId, int itemId) {
    _requireItem(centerId, itemId);
    return [
      ...(_subs[itemId] ?? const <AssignmentSubmission>[])
    ]..sort((a, b) => b.submittedAt.compareTo(a.submittedAt));
  }

  List<AssignmentReviewItem> pendingSubmissions(int centerId) {
    final out = <AssignmentReviewItem>[];
    for (final t in _activeTopics(centerId)) {
      for (final i in t.items) {
        if (i.kind != ContentKind.assignment) continue;
        for (final s in _subs[i.id] ?? const <AssignmentSubmission>[]) {
          if (!s.isGraded) {
            out.add(AssignmentReviewItem(
                submission: s,
                item: i,
                topicTitle: t.title,
                groupName: t.groupName));
          }
        }
      }
    }
    out.sort(
        (a, b) => a.submission.submittedAt.compareTo(b.submission.submittedAt));
    return out;
  }

  AssignmentSubmission grade(
      int centerId, int submissionId, int points, String comment) {
    for (final t in _of(centerId)) {
      for (final i in t.items) {
        final list = _subs[i.id];
        if (list == null) continue;
        for (var k = 0; k < list.length; k++) {
          if (list[k].id != submissionId) continue;
          if (points < 0 || points > i.maxPoints) {
            throw ApiException(
              code: 'VALIDATION',
              message: 'Оценка — целое число от 0 до ${i.maxPoints}',
              fields: {'points': '0..${i.maxPoints}'},
            );
          }
          final g = list[k].graded(points, comment.trim(), _now());
          list[k] = g;
          return g;
        }
      }
    }
    throw const ApiException(code: 'NOT_FOUND', message: 'Сдача не найдена');
  }

  // --- SeedContentSink ---

  @override
  int nextTopicId() => ++_topicId;

  @override
  int nextItemId() => ++_itemId;

  @override
  int nextSubmissionId() => ++_submissionId;

  @override
  TeacherGroup? seedGroup(int centerId, int groupId) =>
      _group(centerId, groupId);

  @override
  bool hasTopicTitle(int centerId, int groupId, String title) =>
      _of(centerId).any((t) => t.groupId == groupId && t.title == title);

  @override
  void putTopic(int centerId, Topic topic) => _of(centerId).add(topic);

  @override
  void putSubmissions(int itemId, List<AssignmentSubmission> list) =>
      _subs[itemId] = list;

  @override
  void putStats(int itemId, int opened, int submitted, int graded) =>
      _stats[itemId] = _Stats(opened, submitted, graded);

  // --- внутреннее ---

  Topic _requireTopic(int centerId, int topicId) {
    final t = topic(centerId, topicId);
    if (t == null) {
      throw const ApiException(code: 'NOT_FOUND', message: 'Тема не найдена');
    }
    return t;
  }

  (Topic, ContentItem) _requireItem(int centerId, int itemId) {
    for (final t in _of(centerId)) {
      for (final i in t.items) {
        if (i.id == itemId) return (t, i);
      }
    }
    throw const ApiException(code: 'NOT_FOUND', message: 'Элемент не найден');
  }

  void _replaceTopic(int centerId, Topic t) {
    final list = _of(centerId);
    final idx = list.indexWhere((x) => x.id == t.id);
    if (idx >= 0) list[idx] = t;
  }

  // --- 14 тем прототипа (3 центра) ---

  void _seed() {
    final now = _now();
    DateTime ago(int d, [int h = 10]) =>
        DateTime(now.year, now.month, now.day, h).subtract(Duration(days: d));

    ContentItem mat(
      int id,
      int topicId,
      String title,
      MaterialFormat f,
      String url,
      PublishStatus st,
      DateTime at,
      int order, {
      String durOrSize = '',
      MaterialUiType? uiType,
      bool isOwn = false,
      DateTime? openAt,
    }) =>
        ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.material,
          title: title,
          format: f,
          url: url,
          status: st,
          openAt: openAt,
          order: order,
          createdAt: at,
          isOwn: isOwn,
          durOrSize: durOrSize,
          uiType: uiType ??
              switch (f) {
                MaterialFormat.pdf => MaterialUiType.pdf,
                MaterialFormat.video => MaterialUiType.video,
                MaterialFormat.slides => MaterialUiType.slides,
                MaterialFormat.audio => MaterialUiType.audio,
                MaterialFormat.link => MaterialUiType.link,
                MaterialFormat.note => MaterialUiType.note,
              },
        );

    ContentItem asg(
      int id,
      int topicId,
      String title,
      AssignmentKind k,
      String text,
      PublishStatus st,
      DateTime at,
      int order, {
      DateTime? due,
      DateTime? openAt,
      int max = 10,
      bool isOwn = false,
    }) =>
        ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.assignment,
          title: title,
          assignmentKind: k,
          text: text,
          dueAt: due,
          maxPoints: max,
          status: st,
          openAt: openAt,
          order: order,
          createdAt: at,
          isOwn: isOwn,
          uiType: k == AssignmentKind.practice
              ? MaterialUiType.practice
              : MaterialUiType.homework,
        );

    ContentItem quiz(
      int id,
      int topicId,
      String title,
      int quizId,
      PublishStatus st,
      DateTime at,
      int order,
      QuizGroupConfig cfg,
    ) =>
        ContentItem(
          id: id,
          topicId: topicId,
          kind: ContentKind.quiz,
          title: title,
          quizId: quizId,
          quizTitle: title,
          quizConfig: cfg,
          status: st,
          order: order,
          createdAt: at,
          uiType: MaterialUiType.quiz,
        );

    void seedSubmissions(
      int centerId,
      int groupId,
      int itemId,
      int submittedCount,
      int reviewCount,
      int maxPoints,
    ) {
      final students = _group(centerId, groupId)?.students ?? const [];
      final opened = submittedCount.clamp(0, students.length);
      final graded = (submittedCount - reviewCount).clamp(0, submittedCount);
      _stats[itemId] = _Stats(opened, submittedCount, graded);
      final list = <AssignmentSubmission>[];
      for (var k = 0; k < submittedCount && k < students.length; k++) {
        final s = students[k];
        final base = AssignmentSubmission(
          id: ++_submissionId,
          itemId: itemId,
          studentId: s.id,
          studentName: s.name,
          text: k.isEven
              ? 'Готово, решение прикреплено.'
              : 'Сделал(а), проверьте пожалуйста.',
          submittedAt: now.subtract(Duration(hours: 4 + k * 6)),
        );
        list.add(k < graded
            ? base.graded(
                (maxPoints * (8 + k % 3)) ~/ 10,
                k.isEven ? 'Хорошая работа.' : '',
                now.subtract(Duration(hours: 2 + k)),
              )
            : base);
      }
      _subs[itemId] = list;
    }

    Topic addTopic(
      int centerId,
      int tid,
      int groupId,
      int order,
      String title, {
      String? lessonDate,
      int? lessonId,
      int? sourceCourseId,
      String? sourceLessonId,
      List<String> tags = const [],
      bool seq = false,
      DateTime? at,
      required List<ContentItem> items,
    }) {
      final g = _group(centerId, groupId);
      final t = Topic(
        id: tid,
        groupId: groupId,
        groupName: g?.name ?? '#$groupId',
        courseName: g?.course ?? '',
        title: title,
        lessonDate: lessonDate,
        lessonId: lessonId,
        sequentialUnlock: seq,
        order: order,
        items: items,
        createdAt: at ?? ago(10),
        sourceCourseId: sourceCourseId,
        sourceLessonId: sourceLessonId,
        tags: tags,
      );
      _of(centerId).add(t);
      return t;
    }

    // --- Центр 1: Сино Академия ---
    // Группа 10: Python Junior A2 (курс 101, 8 учеников)
    addTopic(1, 100, 10, 1, 'Переменные и типы',
        lessonDate: '2026-12-02',
        sourceCourseId: 101,
        sourceLessonId: '101-1',
        tags: ['переменные', 'типы'],
        at: ago(9),
        items: [
          mat(10000, 100, 'Конспект: переменные', MaterialFormat.pdf,
              'peremennye.pdf', PublishStatus.published, ago(9), 1,
              durOrSize: 'PDF · 0,8 МБ'),
          mat(10001, 100, 'Видео: первая программа', MaterialFormat.video,
              'https://example.org/video/python-first', PublishStatus.published,
              ago(9), 2,
              durOrSize: 'Видео · 12 мин'),
        ]);
    _stats[10000] = const _Stats(8, 0, 0);
    _stats[10001] = const _Stats(7, 0, 0);

    addTopic(1, 101, 10, 2, 'Циклы for и while',
        lessonDate: '2026-12-06',
        lessonId: 199,
        seq: true,
        sourceCourseId: 101,
        sourceLessonId: '101-2',
        tags: ['циклы'],
        at: ago(5),
        items: [
          mat(10100, 101, 'Конспект: циклы', MaterialFormat.pdf, 'tsikly.pdf',
              PublishStatus.published, ago(6), 1,
              durOrSize: 'PDF · 1,2 МБ'),
          mat(10101, 101, 'Видео: цикл for на примерах', MaterialFormat.video,
              'https://example.org/video/python-for', PublishStatus.published,
              ago(6), 2,
              durOrSize: 'Видео · 15 мин'),
          asg(10102, 101, 'Практика: таблица умножения', AssignmentKind.practice,
              'Выведите таблицу умножения на 7 с помощью цикла for.',
              PublishStatus.published, ago(5), 3,
              due: DateTime(2026, 12, 6, 18)),
          quiz(10103, 101, 'Python: переменные, циклы и функции', 400,
              PublishStatus.published, ago(5), 4,
              const QuizGroupConfig(
                openDate: '06.12.2026',
                closeDate: '13.12.2026',
                attempts: 2,
                passPct: 60,
              )),
        ]);
    _stats[10100] = const _Stats(6, 0, 0);
    _stats[10101] = const _Stats(8, 0, 0);
    seedSubmissions(1, 10, 10102, 6, 2, 10);
    _stats[10103] = const _Stats(6, 5, 5);

    addTopic(1, 102, 10, 3, 'Функции',
        lessonDate: '2026-12-11',
        lessonId: 200,
        sourceCourseId: 101,
        sourceLessonId: '101-3',
        tags: ['функции'],
        at: ago(1),
        items: [
          mat(10200, 102, 'Презентация: что такое функция',
              MaterialFormat.slides, 'funktsii.pptx', PublishStatus.published,
              ago(1), 1,
              durOrSize: 'Презентация · 14 слайдов'),
          asg(10201, 102, 'Домашнее: функция-калькулятор',
              AssignmentKind.homework,
              'Напишите функцию calc(a, b, op) для четырёх арифметических действий.',
              PublishStatus.published, ago(1), 2,
              due: DateTime(2026, 12, 15, 20)),
          asg(10202, 102, 'Проект: мини-игра (черновик)',
              AssignmentKind.homework, 'Сделайте игру «Угадай число».',
              PublishStatus.draft, ago(0), 3,
              max: 20, isOwn: true),
        ]);
    _stats[10200] = const _Stats(6, 0, 0);
    seedSubmissions(1, 10, 10201, 5, 0, 10);

    addTopic(1, 103, 10, 4, 'Списки и словари',
        lessonDate: null,
        sourceCourseId: 101,
        sourceLessonId: '101-4',
        tags: ['списки', 'словари'],
        at: ago(0),
        items: [
          mat(10300, 103, 'Шпаргалка по спискам', MaterialFormat.link,
              'https://example.org/python/lists', PublishStatus.published,
              ago(2), 1,
              durOrSize: 'Ссылка'),
          mat(10301, 103, 'Видео: словари за 10 минут', MaterialFormat.video,
              'https://example.org/video/dicts', PublishStatus.published, ago(2),
              2,
              durOrSize: 'Видео · 10 мин'),
          asg(10302, 103, 'Домашнее: учёт оценок в словаре',
              AssignmentKind.homework,
              'Храните оценки учеников в словаре и посчитайте средний балл.',
              PublishStatus.published, ago(1), 3,
              openAt: now.add(const Duration(days: 2))),
          mat(10303, 103, 'Подкаст: как учить программирование',
              MaterialFormat.audio, 'podcast.mp3', PublishStatus.archived,
              ago(30), 4,
              isOwn: true, durOrSize: 'Аудио · 4 мин'),
        ]);

    // Группа 11: Алгебра 9-класс Профи (курс 102, 6 учеников)
    addTopic(1, 201, 11, 1, 'Квадратные уравнения',
        lessonDate: '2026-12-01',
        sourceCourseId: 102,
        sourceLessonId: '102-1',
        tags: ['уравнения'],
        at: ago(10),
        items: [
          mat(20100, 201, 'Теория: дискриминант', MaterialFormat.pdf,
              'diskriminant.pdf', PublishStatus.published, ago(10), 1,
              durOrSize: 'PDF · 1,4 МБ'),
          asg(20101, 201, 'Домашнее: 10 уравнений', AssignmentKind.homework,
              'Решите уравнения № 1–10 из сборника НЦТ.',
              PublishStatus.published, ago(9), 2,
              due: DateTime(2026, 12, 9, 18), max: 100),
        ]);
    _stats[20100] = const _Stats(4, 0, 0);
    seedSubmissions(1, 11, 20101, 4, 1, 100);

    addTopic(1, 202, 11, 2, 'Системы уравнений',
        lessonDate: '2026-12-05',
        lessonId: 201,
        sourceCourseId: 102,
        sourceLessonId: '102-2',
        tags: ['системы'],
        at: ago(6),
        items: [
          mat(20200, 202, 'Конспект: Системы уравнений', MaterialFormat.note,
              '', PublishStatus.published, ago(6), 1,
              durOrSize: 'Конспект'),
          mat(20201, 202, 'Учебник: Системы уравнений', MaterialFormat.pdf,
              'sistemy.pdf', PublishStatus.published, ago(6), 2,
              durOrSize: 'PDF · 2,1 МБ'),
          asg(20202, 202, 'Практика: Системы уравнений',
              AssignmentKind.practice, 'Решите 6 систем методом подстановки.',
              PublishStatus.published, ago(6), 3),
        ]);
    _stats[20200] = const _Stats(6, 0, 0);
    _stats[20201] = const _Stats(4, 0, 0);
    seedSubmissions(1, 11, 20202, 6, 0, 10);

    addTopic(1, 203, 11, 3, 'Неравенства',
        lessonDate: '2026-12-11',
        sourceCourseId: 102,
        sourceLessonId: '102-3',
        tags: ['неравенства'],
        at: ago(1),
        items: [
          mat(20300, 203, 'Конспект: Неравенства', MaterialFormat.note, '',
              PublishStatus.draft, ago(1), 1,
              durOrSize: 'Конспект'),
          mat(20301, 203, 'Видео: Неравенства', MaterialFormat.video,
              'https://example.org/video/neravenstva', PublishStatus.published,
              ago(1), 2,
              durOrSize: 'Видео · 11 мин'),
          asg(20302, 203, 'Домашнее: Неравенства', AssignmentKind.homework,
              'Решите неравенства методом интервалов.',
              PublishStatus.published, ago(1), 3,
              due: DateTime(2026, 12, 14, 18)),
          quiz(20303, 203, 'Математика: уравнения и функции', 1021,
              PublishStatus.published, ago(1), 4,
              const QuizGroupConfig(
                openDate: '03.12.2026',
                closeDate: '10.12.2026',
                attempts: 1,
                passPct: 70,
              )),
        ]);
    _stats[20301] = const _Stats(4, 0, 0);
    seedSubmissions(1, 11, 20302, 2, 0, 10);
    _stats[20303] = const _Stats(5, 4, 4);

    // Группа 12: Web Frontend Start (Замена) (курс 206, 5 учеников)
    addTopic(1, 301, 12, 1, 'Вёрстка: семантические теги',
        lessonDate: '2026-12-03',
        sourceCourseId: 206,
        sourceLessonId: '206-1',
        tags: ['HTML'],
        at: ago(8),
        items: [
          mat(30100, 301, 'Справочник HTML', MaterialFormat.link,
              'https://example.org/html', PublishStatus.published, ago(8), 1,
              durOrSize: 'Ссылка'),
          asg(30101, 301, 'Практика: страница-визитка',
              AssignmentKind.practice,
              'Сверстайте страницу о себе с header, main, footer.',
              PublishStatus.published, ago(8), 2),
        ]);
    _stats[30100] = const _Stats(5, 0, 0);
    seedSubmissions(1, 12, 30101, 5, 0, 10);

    addTopic(1, 302, 12, 2, 'Grid-раскладка',
        lessonDate: '2026-12-07',
        sourceCourseId: 206,
        sourceLessonId: '206-2',
        tags: ['CSS'],
        at: ago(4),
        items: [
          mat(30200, 302, 'Конспект: Grid-раскладка', MaterialFormat.note, '',
              PublishStatus.published, ago(4), 1,
              durOrSize: 'Конспект'),
          mat(30201, 302, 'Презентация: Grid-раскладка', MaterialFormat.slides,
              'grid.pptx', PublishStatus.published, ago(4), 2,
              durOrSize: 'Презентация · 10 слайдов'),
          asg(30202, 302, 'Практика: Grid-раскладка', AssignmentKind.practice,
              'Соберите сетку из трёх колонок в CSS Grid.',
              PublishStatus.published, ago(4), 3),
        ]);
    _stats[30200] = const _Stats(5, 0, 0);
    _stats[30201] = const _Stats(3, 0, 0);
    seedSubmissions(1, 12, 30202, 3, 0, 10);

    addTopic(1, 303, 12, 3, 'Основы JavaScript',
        lessonDate: '2026-12-11',
        sourceCourseId: 206,
        sourceLessonId: '206-3',
        tags: ['JavaScript'],
        at: ago(0),
        items: [
          mat(30300, 303, 'Конспект: Основы JavaScript', MaterialFormat.note, '',
              PublishStatus.published, ago(0), 1,
              durOrSize: 'Конспект'),
          mat(30301, 303, 'Видео: Основы JavaScript', MaterialFormat.video,
              'https://example.org/video/js', PublishStatus.published, ago(0),
              2,
              durOrSize: 'Видео · 13 мин'),
          asg(30302, 303, 'Домашнее: Основы JavaScript',
              AssignmentKind.homework,
              'Напишите обработчик клика по кнопке счётчика.',
              PublishStatus.published, ago(0), 3,
              due: DateTime(2026, 12, 17, 18)),
        ]);
    _stats[30300] = const _Stats(5, 0, 0);
    _stats[30301] = const _Stats(3, 0, 0);

    // --- Центр 2: Умед Плюс (группа 20, курс 301, 7 учеников) ---
    addTopic(2, 401, 20, 1, 'Знакомство с Arduino',
        lessonDate: '2026-12-08',
        sourceCourseId: 301,
        sourceLessonId: '301-1',
        tags: ['Arduino'],
        at: ago(3),
        items: [
          mat(40100, 401, 'Схема платы', MaterialFormat.pdf, 'arduino.pdf',
              PublishStatus.published, ago(3), 1,
              durOrSize: 'PDF · 1,1 МБ'),
          mat(40101, 401, 'Видео: первая прошивка', MaterialFormat.video,
              'https://example.org/video/arduino', PublishStatus.published,
              ago(3), 2,
              durOrSize: 'Видео · 8 мин'),
        ]);
    _stats[40100] = const _Stats(5, 0, 0);
    _stats[40101] = const _Stats(7, 0, 0);

    addTopic(2, 402, 20, 2, 'Датчики и моторы',
        lessonDate: '2026-12-11',
        sourceCourseId: 301,
        sourceLessonId: '301-2',
        tags: ['датчики'],
        at: ago(1),
        items: [
          mat(40200, 402, 'Конспект: подключение датчиков', MaterialFormat.note,
              '', PublishStatus.published, ago(1), 1,
              durOrSize: 'Конспект'),
          asg(40201, 402, 'Практика: мигающий светодиод',
              AssignmentKind.practice,
              'Подключите светодиод с резистором к пину 13.',
              PublishStatus.published, ago(1), 2),
          quiz(40202, 402, 'Робототехника: первая прошивка', 3011,
              PublishStatus.published, ago(1), 3,
              const QuizGroupConfig(
                openDate: '08.12.2026',
                closeDate: '15.12.2026',
                attempts: 2,
                passPct: 60,
              )),
        ]);
    _stats[40200] = const _Stats(4, 0, 0);
    seedSubmissions(2, 20, 40201, 3, 1, 10);
    _stats[40202] = const _Stats(5, 4, 4);

    // --- Центр 3: Ориён Лингва (группа 30, курс 302, 9 учеников) ---
    addTopic(3, 501, 30, 1, 'Алфавит и звуки',
        lessonDate: '2026-12-07',
        sourceCourseId: 302,
        sourceLessonId: '302-1',
        tags: ['A1–A2'],
        at: ago(4),
        items: [
          mat(50100, 501, 'Аудио: алфавит', MaterialFormat.audio, 'alphabet.mp3',
              PublishStatus.published, ago(4), 1,
              durOrSize: 'Аудио · 6 мин'),
        ]);
    _stats[50100] = const _Stats(9, 0, 0);

    addTopic(3, 502, 30, 2, 'Present Simple',
        lessonDate: '2026-12-11',
        sourceCourseId: 302,
        sourceLessonId: '302-2',
        tags: ['грамматика', 'A1–A2'],
        at: ago(1),
        items: [
          mat(50200, 502, 'Конспект: Present Simple', MaterialFormat.note, '',
              PublishStatus.published, ago(1), 1,
              durOrSize: 'Конспект'),
          asg(50201, 502, 'Упражнение: Present Simple', AssignmentKind.homework,
              'Составьте 10 предложений в Present Simple.',
              PublishStatus.published, ago(1), 2,
              due: DateTime(2026, 12, 14, 18)),
          quiz(50202, 502, 'English A1: grammar', 3021, PublishStatus.published,
              ago(1), 3,
              const QuizGroupConfig(
                openDate: '07.12.2026',
                closeDate: '14.12.2026',
                attempts: 3,
                passPct: 70,
              )),
        ]);
    _stats[50200] = const _Stats(7, 0, 0);
    seedSubmissions(3, 30, 50201, 5, 2, 10);
    _stats[50202] = const _Stats(6, 4, 4);
  }
}

class _Stats {
  const _Stats(this.opened, this.submitted, this.graded);
  final int opened;
  final int submitted;
  final int graded;
}

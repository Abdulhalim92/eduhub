import '../../core/error/api_error.dart';
import '../../core/materials/content_logic.dart';
import '../models/journal_models.dart';
import '../models/material_content_models.dart';
import '../models/material_models.dart';
import 'mock_seed_content.dart';

/// Состояние «Материалов» в памяти для DataMode.mock: темы, элементы, сдачи заданий.
/// Счётчики открытий и сдач детерминированы и согласованы с реальными сдачами.
class MockMaterialStore implements SeedContentSink {
  /// [extraSeed] добавляет дополнительные демо-данные со своими счётчиками и сдачами
  /// (см. mock_seed_content.dart).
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
  int _itemId = 4000;
  int _submissionId = 5000;

  final Map<int, List<Topic>> _topics = {}; // centerId -> темы
  final Map<int, List<AssignmentSubmission>> _subs = {}; // itemId -> сдачи
  final Map<int, _Stats> _stats = {}; // itemId -> открытия/сдачи (не задания)

  List<Topic> _of(int centerId) => _topics.putIfAbsent(centerId, () => []);

  TeacherGroup? _group(int centerId, int groupId) {
    for (final g in _groups()[centerId] ?? const <TeacherGroup>[]) {
      if (g.id == groupId) return g;
    }
    return null;
  }

  static ApiException _invalid(String field, String message) => ApiException(
        code: 'VALIDATION',
        message: message,
        fields: {field: message},
      );

  // --- чтение ---

  ContentPage page(int centerId, ContentQuery q,
      {int page = 1, int pageSize = 10}) {
    return queryContent(_of(centerId), q,
        page: page,
        pageSize: pageSize,
        progressOf: (i, t) => _progress(centerId, i, t));
  }

  List<Topic> topicsOf(int centerId, {int? groupId}) => [
        for (final t in _of(centerId))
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
        if (item.quizId == null) throw _invalid('quizId', 'Выберите тест');
    }
    final topic = _requireTopic(centerId, item.topicId);
    final now = _now();
    if (item.id == 0) {
      final created = item.copyWith(
        id: ++_itemId,
        title: title,
        order: topic.items.length + 1,
        createdAt: now,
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

  /// Элемент и его тема по id (для хранилища содержимого). NOT_FOUND, если нет.
  (Topic, ContentItem) find(int centerId, int itemId) =>
      _requireItem(centerId, itemId);

  /// Применяет к элементу поля редактора: название, формат, ссылку/файл, статус, дату открытия
  /// и перенос в другую тему (в конец её порядка). Проверку содержимого делает вызывающий.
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

  /// Непроверенные сдачи всех заданий центра: очередь проверки.
  List<AssignmentReviewItem> pendingSubmissions(int centerId) {
    final out = <AssignmentReviewItem>[];
    for (final t in _of(centerId)) {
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
    out.sort((a, b) => a.submission.submittedAt.compareTo(b.submission.submittedAt));
    return out;
  }

  /// Оценка: целые баллы 0..maxPoints и комментарий.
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

  // --- SeedContentSink: наполнение демо-данными ---

  @override
  int nextTopicId() => ++_topicId;

  @override
  int nextItemId() => ++_itemId;

  @override
  int nextSubmissionId() => ++_submissionId;

  @override
  TeacherGroup? seedGroup(int centerId, int groupId) => _group(centerId, groupId);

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

  // --- демо-данные (Таджикистан: Душанбе) ---

  void _seed() {
    final now = _now();
    DateTime ago(int d, [int h = 10]) =>
        DateTime(now.year, now.month, now.day, h).subtract(Duration(days: d));
    String ymd(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    ContentItem mat(int topicId, String title, MaterialFormat f, String url,
            PublishStatus st, DateTime at, int order,
            {DateTime? openAt}) =>
        ContentItem(
            id: ++_itemId,
            topicId: topicId,
            kind: ContentKind.material,
            title: title,
            format: f,
            url: url,
            status: st,
            openAt: openAt,
            order: order,
            createdAt: at);

    ContentItem asg(int topicId, String title, AssignmentKind k, String text,
            PublishStatus st, DateTime at, int order,
            {DateTime? due, DateTime? openAt, int max = 10}) =>
        ContentItem(
            id: ++_itemId,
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
            createdAt: at);

    // Центр 1: Python Junior A2 (10), Алгебра 9 (11), Web Frontend (12).
    Topic add(int centerId, int groupId, String title,
        {String? lessonDate,
        int? lessonId,
        bool seq = false,
        required List<ContentItem> Function(int topicId) items,
        DateTime? at}) {
      final g = _group(centerId, groupId);
      final tid = ++_topicId;
      final t = Topic(
        id: tid,
        groupId: groupId,
        groupName: g?.name ?? '#$groupId',
        courseName: g?.course ?? '',
        title: title,
        lessonDate: lessonDate,
        lessonId: lessonId,
        sequentialUnlock: seq,
        order: _of(centerId).where((x) => x.groupId == groupId).length + 1,
        items: items(tid),
        createdAt: at ?? ago(10),
      );
      _of(centerId).add(t);
      return t;
    }

    add(1, 10, 'Циклы for и while',
        lessonDate: ymd(ago(5)),
        lessonId: 199,
        seq: true,
        items: (t) => [
              mat(t, 'Конспект: циклы', MaterialFormat.pdf, 'tsikly.pdf',
                  PublishStatus.published, ago(6), 1),
              mat(t, 'Видео: цикл for на примерах', MaterialFormat.video,
                  'https://example.org/video/python-for', PublishStatus.published, ago(6), 2),
              asg(
                  t,
                  'Практика: таблица умножения',
                  AssignmentKind.practice,
                  'Выведите таблицу умножения на 7 с помощью цикла for.',
                  PublishStatus.published,
                  ago(5),
                  3,
                  due: ago(5, 18)),
              ContentItem(
                  id: ++_itemId,
                  topicId: t,
                  kind: ContentKind.quiz,
                  title: 'Основы Python: переменные и циклы',
                  quizId: 400,
                  quizTitle: 'Основы Python: переменные и циклы',
                  status: PublishStatus.published,
                  order: 4,
                  createdAt: ago(5)),
            ]);
    add(1, 10, 'Функции',
        lessonDate: ymd(now),
        lessonId: 200,
        items: (t) => [
              mat(t, 'Презентация: что такое функция', MaterialFormat.slides,
                  'funktsii.pptx', PublishStatus.published, ago(1), 1),
              asg(
                  t,
                  'Домашнее: функция-калькулятор',
                  AssignmentKind.homework,
                  'Напишите функцию calc(a, b, op) для четырёх арифметических действий и 3 теста к ней.',
                  PublishStatus.published,
                  ago(1),
                  2,
                  due: now.add(const Duration(days: 4))),
              asg(
                  t,
                  'Проект: мини-игра (черновик)',
                  AssignmentKind.homework,
                  'Сделайте игру «Угадай число».',
                  PublishStatus.draft,
                  ago(0),
                  3,
                  max: 20),
            ]);
    add(1, 10, 'Списки и словари (свободная тема)',
        items: (t) => [
              mat(t, 'Шпаргалка по спискам', MaterialFormat.link,
                  'https://example.org/python/lists', PublishStatus.published, ago(12), 1),
              mat(t, 'Подкаст: как учить программирование', MaterialFormat.audio,
                  'podcast.mp3', PublishStatus.archived, ago(30), 2),
              asg(
                  t,
                  'Домашнее: учёт оценок в словаре',
                  AssignmentKind.homework,
                  'Храните оценки учеников в словаре и посчитайте средний балл.',
                  PublishStatus.published,
                  ago(3),
                  3,
                  openAt: now.add(const Duration(days: 2))),
            ]);
    add(1, 11, 'Квадратные уравнения',
        seq: false,
        items: (t) => [
              mat(t, 'Теория: дискриминант', MaterialFormat.pdf, 'diskriminant.pdf',
                  PublishStatus.published, ago(9), 1),
              asg(
                  t,
                  'Домашнее: 10 уравнений',
                  AssignmentKind.homework,
                  'Решите уравнения № 1–10 из сборника НЦТ.',
                  PublishStatus.published,
                  ago(8),
                  2,
                  due: ago(2),
                  max: 100),
            ]);
    add(1, 12, 'Вёрстка: семантические теги',
        items: (t) => [
              mat(t, 'Справочник HTML', MaterialFormat.link,
                  'https://example.org/html', PublishStatus.published, ago(4), 1),
              asg(
                  t,
                  'Практика: страница-визитка',
                  AssignmentKind.practice,
                  'Сверстайте страницу о себе с header, main, footer.',
                  PublishStatus.published,
                  ago(4),
                  2),
            ]);
    // Центры 2 и 3.
    add(2, 20, 'Past Simple',
        items: (t) => [
              mat(t, 'Таблица неправильных глаголов', MaterialFormat.pdf,
                  'irregular.pdf', PublishStatus.published, ago(7), 1),
              asg(
                  t,
                  'Homework: 10 sentences',
                  AssignmentKind.homework,
                  'Write 10 sentences in Past Simple about your weekend.',
                  PublishStatus.published,
                  ago(6),
                  2,
                  due: ago(1)),
            ]);
    add(3, 30, 'Имя существительное',
        items: (t) => [
              mat(t, 'Правило: склонения', MaterialFormat.slides, 'sklonenia.pptx',
                  PublishStatus.published, ago(8), 1),
            ]);

    _seedProgress();
  }

  /// Открытия и сдачи: детерминированы по id элемента и числу учеников группы.
  void _seedProgress() {
    final now = _now();
    for (final entry in _topics.entries) {
      for (final t in entry.value) {
        final students = _group(entry.key, t.groupId)?.students ?? const [];
        final n = students.length;
        for (final i in t.items) {
          if (i.status != PublishStatus.published || n == 0) continue;
          if (i.openAt != null && i.openAt!.isAfter(now)) continue;
          final opened = n - (i.id % 2 == 0 ? 0 : 1);
          if (i.kind == ContentKind.assignment) {
            final submitted = ((i.id % 4) + 1) * opened ~/ 4;
            final graded = submitted > 1 ? submitted - 1 : 0;
            _stats[i.id] = _Stats(opened, submitted, graded);
            final list = <AssignmentSubmission>[];
            for (var k = 0; k < submitted && k < n; k++) {
              final s = students[k];
              final base = AssignmentSubmission(
                id: ++_submissionId,
                itemId: i.id,
                studentId: s.id,
                studentName: s.name,
                text: k.isEven
                    ? 'Готово, файл с решением прикреплён.'
                    : 'Сделал(а), проверьте пожалуйста.',
                submittedAt: now.subtract(Duration(hours: 5 + k * 7 + i.id % 5)),
              );
              list.add(k < graded
                  ? base.graded(
                      (i.maxPoints * (7 + k % 3)) ~/ 10,
                      k.isEven ? 'Хорошо, но можно короче.' : '',
                      now.subtract(Duration(hours: 2 + k)))
                  : base);
            }
            _subs[i.id] = list;
          } else if (i.kind == ContentKind.quiz) {
            final submitted = ((i.id % 3) + 2) * opened ~/ 4;
            _stats[i.id] = _Stats(opened, submitted, submitted);
          } else {
            _stats[i.id] = _Stats(opened, 0, 0);
          }
        }
      }
    }
  }
}

class _Stats {
  const _Stats(this.opened, this.submitted, this.graded);
  final int opened;
  final int submitted;
  final int graded;
}

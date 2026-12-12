import '../../data/models/material_models.dart';

/// Активна ли тема для текущей привязки курса группы (прототип `themeActive`):
/// если тема привязана к курсу (`sourceCourseId != null`), она видна только пока у группы привязан тот же курс.
bool isTopicActiveForGroups(
  Topic topic,
  Map<int, int?> groupCourseByGroupId,
) {
  if (topic.sourceCourseId == null) return true;
  if (!groupCourseByGroupId.containsKey(topic.groupId)) return true;
  return groupCourseByGroupId[topic.groupId] == topic.sourceCourseId;
}

/// Видит ли ученик элемент: опубликован и наступила дата открытия.
bool isVisibleToStudents(ContentItem item, DateTime now) =>
    item.status == PublishStatus.published &&
    (item.openAt == null || !item.openAt!.isAfter(now));

/// Вид темы глазами ученика (только чтение).
/// При [Topic.sequentialUnlock] элемент открыт, если предыдущий видимый сдан ([submittedIds]);
/// первый видимый элемент открыт всегда. Материалы без сдачи считаются «сданными» после
/// открытия, поэтому передавайте их id в [submittedIds] (или [openedIds]) при просмотре.
List<StudentItemView> studentView(
  Topic topic,
  DateTime now, {
  Set<int> submittedIds = const {},
}) {
  final visible = [
    for (final i in topic.items)
      if (isVisibleToStudents(i, now)) i,
  ]..sort((a, b) => a.order.compareTo(b.order));
  final out = <StudentItemView>[];
  for (var i = 0; i < visible.length; i++) {
    final locked = topic.sequentialUnlock &&
        i > 0 &&
        !submittedIds.contains(visible[i - 1].id);
    out.add(StudentItemView(item: visible[i], locked: locked));
  }
  // Закрыт и всё после первого закрытого: нельзя «перепрыгнуть» цепочку.
  var lockedFound = false;
  return [
    for (final v in out)
      StudentItemView(
        item: v.item,
        locked: lockedFound = lockedFound || v.locked,
      ),
  ];
}

/// Копия элемента в ту же тему: новый id, статус «черновик», без даты открытия,
/// в конец порядка. Прогресс и сдачи не копируются (их хранит сервер по id).
ContentItem duplicateItem(
  ContentItem source, {
  required int newId,
  required String copySuffix,
  required int order,
  required DateTime now,
}) =>
    source.copyWith(
      id: newId,
      title: '${source.title} $copySuffix',
      status: PublishStatus.draft,
      clearOpenAt: true,
      order: order,
      createdAt: now,
    );

/// Копия темы в другую группу: новые id, привязка к занятию снимается (занятие принадлежит
/// группе-источнику), все элементы — «черновик». Тесты остаются ссылками на тот же тест курса.
Topic copyTopicToGroup(
  Topic source, {
  required int newTopicId,
  required int Function() nextItemId,
  required int groupId,
  required String groupName,
  required String courseName,
  required int order,
  required DateTime now,
}) {
  return Topic(
    id: newTopicId,
    groupId: groupId,
    groupName: groupName,
    courseName: courseName,
    title: source.title,
    sequentialUnlock: source.sequentialUnlock,
    order: order,
    createdAt: now,
    items: [
      for (final i in source.items)
        i.copyWith(
          id: nextItemId(),
          topicId: newTopicId,
          status: PublishStatus.draft,
          clearOpenAt: true,
          createdAt: now,
        ),
    ],
  );
}

/// Фильтрация, сортировка по режиму и разбиение на страницы (с 1).
/// byGroup: группа → порядок тем → порядок элементов;
/// byLesson: дата занятия (новые первыми), свободные темы в конце;
/// all: новые первыми. Прогресс в страницу подставляет [progressOf].
ContentPage queryContent(
  List<Topic> topics,
  ContentQuery q, {
  int page = 1,
  int pageSize = 10,
  ItemProgress Function(ContentItem item, Topic topic)? progressOf,
}) {
  final p = page < 1 ? 1 : page;
  final size = pageSize < 1 ? 1 : pageSize;
  final needle = q.search.trim().toLowerCase();
  final rows = <ContentEntry>[];
  for (final t in topics) {
    if (q.groupId != null && t.groupId != q.groupId) continue;
    final bare = t.copyWith(items: const []);
    for (final i in t.items) {
      if (q.kind != null && i.kind != q.kind) continue;
      if (q.status != null && i.status != q.status) continue;
      if (q.media != null &&
          (i.kind != ContentKind.material || !q.media!.matches(i.format))) {
        continue;
      }
      if (needle.isNotEmpty &&
          !i.title.toLowerCase().contains(needle) &&
          !t.title.toLowerCase().contains(needle)) {
        continue;
      }
      rows.add(ContentEntry(item: i, topic: bare));
    }
  }
  int cmpDate(DateTime? a, DateTime? b) =>
      (b ?? DateTime(0)).compareTo(a ?? DateTime(0));
  rows.sort((a, b) {
    int c;
    switch (q.view) {
      case ContentView.byGroup:
        c = a.topic.groupName.compareTo(b.topic.groupName);
        if (c == 0) c = a.topic.order.compareTo(b.topic.order);
        if (c == 0) c = a.topic.id.compareTo(b.topic.id);
        if (c == 0) c = a.item.order.compareTo(b.item.order);
      case ContentView.byLesson:
        final ad = a.topic.lessonDate;
        final bd = b.topic.lessonDate;
        if (ad == null && bd != null) {
          c = 1;
        } else if (ad != null && bd == null) {
          c = -1;
        } else {
          c = (bd ?? '').compareTo(ad ?? '');
        }
        if (c == 0) c = a.topic.id.compareTo(b.topic.id);
        if (c == 0) c = a.item.order.compareTo(b.item.order);
      case ContentView.all:
        c = cmpDate(a.item.createdAt, b.item.createdAt);
    }
    return c != 0 ? c : b.item.id.compareTo(a.item.id);
  });
  final start = (p - 1) * size;
  final slice = start >= rows.length
      ? <ContentEntry>[]
      : rows.sublist(start, start + size > rows.length ? rows.length : start + size);
  return ContentPage(
    entries: slice,
    total: rows.length,
    page: p,
    pageSize: size,
    progress: {
      if (progressOf != null)
        for (final e in slice) e.item.id: progressOf(e.item, e.topic),
    },
  );
}

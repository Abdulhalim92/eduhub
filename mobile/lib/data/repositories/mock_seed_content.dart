import '../models/journal_models.dart';
import '../models/material_models.dart';
import 'mock_seed_catalog.dart';
import 'mock_seed_groups.dart';
import 'mock_seed_lessons.dart';

/// Что нужно генератору содержимого от хранилища «Материалов» (его реализует MockMaterialStore).
abstract class SeedContentSink {
  int nextTopicId();
  int nextItemId();
  int nextSubmissionId();
  TeacherGroup? seedGroup(int centerId, int groupId);
  bool hasTopicTitle(int centerId, int groupId, String title);
  void putTopic(int centerId, Topic topic);
  void putSubmissions(int itemId, List<AssignmentSubmission> list);
  void putStats(int itemId, int opened, int submitted, int graded);
}

/// Тест курса для предмета (идентификаторы тестов задаёт mock_seed_courses.dart).
const Map<SeedSubject, int> seedQuizByCourseSubject = {
  SeedSubject.python: 601,
  SeedSubject.web: 601,
  SeedSubject.math: 602,
  SeedSubject.admission: 602,
  SeedSubject.english: 603,
  SeedSubject.russian: 604,
  SeedSubject.chess: 605,
  SeedSubject.robotics: 606,
};

const Map<int, String> seedQuizTitles = {
  601: 'Python: переменные, циклы и функции',
  602: 'Математика: уравнения и функции',
  603: 'English: grammar check',
  604: 'Русский язык: орфография и части речи',
  605: 'Шахматы: тактика и эндшпиль',
  606: 'Робототехника: Arduino и датчики',
};

const _submissionTexts = [
  'Готово, решение прикреплено.',
  'Сделал(а), проверьте, пожалуйста.',
  'Выполнено полностью, есть вопрос по последнему заданию.',
  'Отправляю ссылку на работу.',
  'Решил(а) все задачи, одну не уверен(а).',
];

const _comments = [
  'Хорошо, но можно короче.',
  'Верно. Обратите внимание на оформление.',
  '',
  'Отличная работа!',
  'Есть одна ошибка в последнем пункте, исправьте.',
];

/// Темы, материалы, задания, тесты и сдачи для всех групп (по 4–6 тем на группу).
/// Статусы публикации и сдач разнообразны, но детерминированы.
void seedExtendedContent(
  SeedContentSink sink,
  DateTime now,
  Map<int, List<TeacherGroup>> groups,
  SeedLessons lessons,
) {
  DateTime ago(int days, [int h = 10]) =>
      DateTime(now.year, now.month, now.day, h).subtract(Duration(days: days));
  var counter = 0;

  PublishStatus statusOf(int c) {
    if (c % 11 == 0) return PublishStatus.draft;
    if (c % 17 == 0) return PublishStatus.archived;
    return PublishStatus.published;
  }

  for (final entry in groups.entries) {
    final centerId = entry.key;
    for (final g in entry.value) {
      final spec = SeedGroups.spec(g.id);
      final catalog = seedCatalog[spec.subject]!;
      final count = 4 + g.id % 3;
      var made = 0;
      var ci = spec.existing ? 3 : 0;
      final past = [
        for (final e in lessons.keyToId.entries)
          if (e.key.startsWith('${g.id}|')) e.key.substring('${g.id}|'.length),
      ]..sort();
      while (made < count && ci < catalog.length) {
        final topic = catalog[ci++];
        if (sink.hasTopicTitle(centerId, g.id, topic.title)) continue;
        final tid = sink.nextTopicId();
        final topicAge = 40 - made * 7;
        final lessonDate =
            made < past.length ? past[past.length - 1 - made] : null;
        final items = <ContentItem>[];
        var order = 0;

        // Конспект.
        counter++;
        final noteId = sink.nextItemId();
        final noteStatus = statusOf(counter);
        items.add(ContentItem(
          id: noteId,
          topicId: tid,
          kind: ContentKind.material,
          title: 'Конспект: ${topic.title}',
          format: MaterialFormat.note,
          status: noteStatus,
          order: ++order,
          createdAt: ago(topicAge + 2),
        ));

        // Файл или ссылка по кругу.
        counter++;
        final fileId = sink.nextItemId();
        final f = MaterialFormat.values[(counter + g.id) % 5];
        final fileStatus = statusOf(counter);
        final slug = 'tema-${g.id}-$made';
        items.add(ContentItem(
          id: fileId,
          topicId: tid,
          kind: ContentKind.material,
          title: switch (f) {
            MaterialFormat.pdf => 'Учебник: ${topic.title}',
            MaterialFormat.video => 'Видео: ${topic.title}',
            MaterialFormat.slides => 'Презентация: ${topic.title}',
            MaterialFormat.audio => 'Аудио-разбор: ${topic.title}',
            _ => 'Справочник: ${topic.title}',
          },
          format: f,
          url: switch (f) {
            MaterialFormat.pdf => '$slug.pdf',
            MaterialFormat.slides => '$slug.pptx',
            MaterialFormat.audio => '$slug.mp3',
            _ => 'https://example.org/$slug',
          },
          status: fileStatus,
          order: ++order,
          createdAt: ago(topicAge + 1),
        ));

        // Задание: практика на уроке или домашнее.
        counter++;
        final asgId = sink.nextItemId();
        final asgStatus = statusOf(counter);
        final practice = (made + g.id).isEven;
        final due = practice ? ago(topicAge - 1, 18) : ago(topicAge - 6, 23);
        final scheduled = asgStatus == PublishStatus.published &&
            counter % 13 == 0;
        final asg = ContentItem(
          id: asgId,
          topicId: tid,
          kind: ContentKind.assignment,
          title: practice
              ? 'Практика: ${topic.title}'
              : 'Домашнее: ${topic.title}',
          assignmentKind:
              practice ? AssignmentKind.practice : AssignmentKind.homework,
          text: topic.task,
          maxPoints: g.gradeScale == 100 ? 100 : (practice ? 10 : 20),
          dueAt: scheduled ? now.add(Duration(days: 5 + made)) : due,
          openAt: scheduled ? now.add(Duration(days: 2 + made)) : null,
          status: asgStatus,
          order: ++order,
          createdAt: ago(topicAge),
        );
        items.add(asg);

        // Тест курса: в каждой третьей теме.
        if (made % 3 == 2) {
          final quizId = seedQuizByCourseSubject[spec.subject]!;
          items.add(ContentItem(
            id: sink.nextItemId(),
            topicId: tid,
            kind: ContentKind.quiz,
            title: seedQuizTitles[quizId]!,
            quizId: quizId,
            quizTitle: seedQuizTitles[quizId]!,
            status: PublishStatus.published,
            order: ++order,
            createdAt: ago(topicAge),
          ));
        }

        sink.putTopic(
          centerId,
          Topic(
            id: tid,
            groupId: g.id,
            groupName: g.name,
            courseName: g.course,
            title: topic.title,
            lessonDate: lessonDate,
            lessonId: lessonDate == null
                ? null
                : lessons.keyToId['${g.id}|$lessonDate'],
            sequentialUnlock: made % 4 == 3,
            order: 100 + made,
            items: items,
            createdAt: ago(topicAge + 3),
          ),
        );

        final n = g.students.length;
        for (final i in items) {
          final live = i.status == PublishStatus.published &&
              (i.openAt == null || !i.openAt!.isAfter(now));
          if (!live || n == 0) continue;
          if (i.kind == ContentKind.assignment) {
            _seedSubmissions(sink, now, g, i);
          } else if (i.kind == ContentKind.quiz) {
            final sub = n - 2 - (i.id % 4);
            sink.putStats(i.id, n - (i.id % 3), sub < 0 ? 0 : sub, sub < 0 ? 0 : sub);
          } else {
            sink.putStats(i.id, n - (i.id % 5), 0, 0);
          }
        }
        made++;
      }
    }
  }
}

void _seedSubmissions(
    SeedContentSink sink, DateTime now, TeacherGroup g, ContentItem item) {
  final list = <AssignmentSubmission>[];
  for (var k = 0; k < g.students.length; k++) {
    final bucket = (k * 3 + item.id) % 10;
    if (bucket < 2) continue; // не сдал
    final s = g.students[k];
    final late = bucket < 4 && item.dueAt != null;
    var at = late
        ? item.dueAt!.add(Duration(hours: 6 + (k % 3) * 20))
        : (item.dueAt ?? item.createdAt ?? now)
            .subtract(Duration(hours: 3 + (k % 5) * 9));
    if (at.isAfter(now)) at = now.subtract(Duration(hours: 1 + k % 6));
    final base = AssignmentSubmission(
      id: sink.nextSubmissionId(),
      itemId: item.id,
      studentId: s.id,
      studentName: s.name,
      text: _submissionTexts[(k + item.id) % _submissionTexts.length],
      submittedAt: at,
    );
    final graded = bucket >= 7 || (late && (k + item.id).isEven);
    if (!graded) {
      list.add(base);
      continue;
    }
    final pct = 55 + ((k * 13 + item.id) * 7) % 46;
    list.add(base.graded(
      item.maxPoints * pct ~/ 100,
      _comments[(k + item.id) % _comments.length],
      at.add(Duration(hours: 5 + k % 12)).isAfter(now)
          ? now
          : at.add(Duration(hours: 5 + k % 12)),
    ));
  }
  sink.putSubmissions(item.id, list);
  final graded = list.where((e) => e.isGraded).length;
  sink.putStats(item.id, g.students.length - (item.id % 2), list.length, graded);
}

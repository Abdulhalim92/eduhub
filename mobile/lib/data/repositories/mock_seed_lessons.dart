import '../models/journal_models.dart';
import 'mock_seed_catalog.dart';
import 'mock_seed_groups.dart';

String seedYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// История занятий за 6 недель для всех групп: проведённые уроки с посещаемостью и оценками,
/// проводки баллов и бюджеты. Три последних дня не заполняются, чтобы «сегодня» и «вчера»
/// оставались как в базовых демо-данных. Данные детерминированы (без случайности).
class SeedLessons {
  SeedLessons(
    DateTime now,
    List<TeacherGroup> groups,
    Set<String> occupiedKeys,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    var lessonId = 20000;
    var txId = 30000;
    for (final g in groups) {
      final spec = SeedGroups.spec(g.id);
      final topics = seedCatalog[spec.subject]!;
      var n = 0;
      for (var back = 42; back >= 3; back--) {
        final day = today.subtract(Duration(days: back));
        if (!g.days.contains((day.weekday + 6) % 7)) continue;
        final date = seedYmd(day);
        final key = '${g.id}|$date';
        if (occupiedKeys.contains(key)) continue;
        final topic = topics[n % topics.length];
        final id = ++lessonId;
        final at = DateTime(day.year, day.month, day.day,
            int.parse(g.startTime.split(':').first), 0);
        lessonsById[id] = LessonDto(
          id: id,
          groupId: g.id,
          teacherId: 1,
          date: date,
          startTime: g.startTime,
          durationMin: g.durationMin,
          status: 'conducted',
          adHoc: false,
          conductedAt: at.add(Duration(minutes: g.durationMin)),
          topic: topic.title,
          homework: topic.task,
        );
        keyToId[key] = id;
        final entries = <AttendanceEntry>[];
        for (var k = 0; k < g.students.length; k++) {
          final s = g.students[k];
          final h = (k * 7 + n * 13 + g.id) % 100;
          final status = h < 70
              ? AttendanceStatus.present
              : h < 82
                  ? AttendanceStatus.late
                  : h < 92
                      ? AttendanceStatus.absent
                      : AttendanceStatus.excused;
          final attended = status == AttendanceStatus.present ||
              status == AttendanceStatus.late;
          final grade = !attended
              ? null
              : g.gradeScale == 100
                  ? 55 + (h * 7) % 46
                  : 3 + h % 3;
          final top = grade != null && grade >= (g.gradeScale == 100 ? 90 : 5);
          entries.add(AttendanceEntry(
            studentId: s.id,
            name: s.name,
            status: status,
            lateMin: status == AttendanceStatus.late ? 5 + h % 10 : 0,
            grade: grade,
            tags: top && h % 3 == 0 ? 'Отличная работа' : '',
          ));
          if (top && h % 2 == 0) {
            (pointTx[g.id] ??= []).add(PointTransaction(
              id: ++txId,
              groupId: g.id,
              studentId: s.id,
              studentName: s.name,
              amount: 10 + (h % 3) * 10,
              reason: 'Отличная работа на уроке «${topic.title}»',
              createdAt: at.add(const Duration(minutes: 80)),
            ));
          }
        }
        attendance[id] = entries;
        n++;
      }
      pointTx[g.id]?.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final windowDays = spec.id.isEven ? 7 : 30;
      final spent = [
        for (final t in pointTx[g.id] ?? const <PointTransaction>[])
          if (t.createdAt.isAfter(today.subtract(Duration(days: windowDays))))
            t.amount,
      ].fold<int>(0, (a, b) => a + b);
      budgets[g.id] = SeedGroups.budget(spec, spent);
    }
  }

  final Map<int, LessonDto> lessonsById = {};
  final Map<String, int> keyToId = {};
  final Map<int, List<AttendanceEntry>> attendance = {};
  final Map<int, List<PointTransaction>> pointTx = {};
  final Map<int, PointBudget> budgets = {};
}

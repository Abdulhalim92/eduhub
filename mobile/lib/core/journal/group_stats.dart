import '../../data/models/journal_models.dart';

/// Отметка ученика на одном проведённом занятии (для «Последних занятий»).
class StudentLessonMark {
  const StudentLessonMark({
    required this.date,
    required this.topic,
    required this.status,
    this.grade,
    this.tags = '',
  });

  /// `YYYY-MM-DD`.
  final String date;
  final String topic;
  final AttendanceStatus status;
  final int? grade;
  final String tags;
}

/// Итоги ученика по проведённым занятиям группы. Без телефона родителей и
/// без оплат: преподаватель их не видит (LRN-TCH-040, BR-022).
class StudentStats {
  const StudentStats({
    required this.studentId,
    required this.name,
    required this.lessons,
    required this.attended,
    required this.absences,
    required this.averageGrade,
    required this.recent,
  });

  final int studentId;
  final String name;

  /// Сколько проведённых занятий учтено.
  final int lessons;

  /// Был на занятии (присутствовал или опоздал).
  final int attended;

  /// Пропуски: без причины и по уважительной.
  final int absences;

  /// Средняя оценка в шкале группы; null, если оценок нет.
  final double? averageGrade;

  /// Последние занятия, от новых к старым.
  final List<StudentLessonMark> recent;

  /// Посещаемость, целые проценты; null, если проведённых занятий нет.
  int? get attendancePct =>
      lessons == 0 ? null : (attended * 100 / lessons).round();
}

bool _attended(AttendanceStatus s) =>
    s == AttendanceStatus.present || s == AttendanceStatus.late;

/// Считает итоги ученика по [history] (проведённые занятия группы). Занятия
/// без отметки этого ученика не учитываются. [recentLimit] — длина списка
/// последних занятий.
StudentStats computeStudentStats(
  List<LessonDetail> history, {
  required int studentId,
  required String name,
  int recentLimit = 5,
}) {
  final marks = <(LessonDto, AttendanceEntry)>[];
  for (final d in history) {
    if (!d.lesson.isConducted) continue;
    for (final e in d.students) {
      if (e.studentId == studentId) {
        marks.add((d.lesson, e));
        break;
      }
    }
  }
  marks.sort((a, b) {
    final byDate = b.$1.date.compareTo(a.$1.date);
    return byDate != 0 ? byDate : b.$1.id.compareTo(a.$1.id);
  });
  var attended = 0;
  var absences = 0;
  var gradeSum = 0;
  var gradeCount = 0;
  for (final m in marks) {
    final e = m.$2;
    if (_attended(e.status)) {
      attended++;
    } else {
      absences++;
    }
    if (e.grade != null) {
      gradeSum += e.grade!;
      gradeCount++;
    }
  }
  return StudentStats(
    studentId: studentId,
    name: name,
    lessons: marks.length,
    attended: attended,
    absences: absences,
    averageGrade: gradeCount == 0 ? null : gradeSum / gradeCount,
    recent: [
      for (final m in marks.take(recentLimit))
        StudentLessonMark(
          date: m.$1.date,
          topic: m.$1.topic,
          status: m.$2.status,
          grade: m.$2.grade,
          tags: m.$2.tags,
        ),
    ],
  );
}

/// Посещаемость всей группы по проведённым занятиям, целые проценты.
int? groupAttendancePct(List<LessonDetail> history) {
  var total = 0;
  var attended = 0;
  for (final d in history) {
    if (!d.lesson.isConducted) continue;
    for (final e in d.students) {
      total++;
      if (_attended(e.status)) attended++;
    }
  }
  return total == 0 ? null : (attended * 100 / total).round();
}

/// Оценка среднего: «4,3» (ru/tg — запятая) или «4.3».
String formatAverage(double value, {bool comma = true}) {
  final s = value.toStringAsFixed(1);
  return comma ? s.replaceAll('.', ',') : s;
}

/// Вид ячейки таблицы оценок.
enum GradeCellKind {
  /// Оценка выставлена.
  grade,

  /// «б» — болел: уважительная причина, оценки нет.
  sick,

  /// «·» — пропуск без причины или оценка не выставлена.
  empty,
}

/// Тон цвета оценки: хорошая, средняя, слабая.
enum GradeTone { good, fair, poor }

/// Тон оценки по доле от максимума шкалы: от 80 % хорошая, от 60 % средняя.
/// 4/5 хорошая, 3/5 средняя (янтарная), 2/5 слабая; для 100-балльной — 80 / 60.
GradeTone gradeTone(int grade, int scale) {
  final max = scale <= 0 ? 5 : scale;
  final ratio = grade / max;
  if (ratio >= 0.8) return GradeTone.good;
  if (ratio >= 0.6) return GradeTone.fair;
  return GradeTone.poor;
}

class GradeCell {
  const GradeCell(this.kind, {this.grade});

  final GradeCellKind kind;
  final int? grade;
}

class GradebookRow {
  const GradebookRow({
    required this.studentId,
    required this.name,
    required this.cells,
  });

  final int studentId;
  final String name;

  /// По одной ячейке на занятие из [Gradebook.dates], в том же порядке.
  final List<GradeCell> cells;
}

/// Таблица «ученик × последние занятия».
class Gradebook {
  const Gradebook({required this.dates, required this.rows});

  /// Даты занятий `YYYY-MM-DD`, от старых к новым.
  final List<String> dates;
  final List<GradebookRow> rows;
}

/// Строит таблицу оценок по последним [limit] проведённым занятиям. Порядок
/// учеников — как в [students] (ростер группы), без сортировки по оценкам.
Gradebook buildGradebook(
  List<LessonDetail> history,
  List<GroupStudent> students, {
  int limit = 4,
}) {
  final conducted = history.where((d) => d.lesson.isConducted).toList()
    ..sort((a, b) {
      final byDate = a.lesson.date.compareTo(b.lesson.date);
      return byDate != 0 ? byDate : a.lesson.id.compareTo(b.lesson.id);
    });
  final last = conducted.length > limit
      ? conducted.sublist(conducted.length - limit)
      : conducted;
  GradeCell cellFor(LessonDetail d, int studentId) {
    for (final e in d.students) {
      if (e.studentId != studentId) continue;
      if (e.status == AttendanceStatus.excused) {
        return const GradeCell(GradeCellKind.sick);
      }
      if (e.grade != null && _attended(e.status)) {
        return GradeCell(GradeCellKind.grade, grade: e.grade);
      }
      return const GradeCell(GradeCellKind.empty);
    }
    return const GradeCell(GradeCellKind.empty);
  }

  return Gradebook(
    dates: [for (final d in last) d.lesson.date],
    rows: [
      for (final st in students)
        GradebookRow(
          studentId: st.id,
          name: st.name,
          cells: [for (final d in last) cellFor(d, st.id)],
        ),
    ],
  );
}

/// Занятие группы, которое открывает кнопка «Открыть журнал»: идущее сейчас,
/// затем ближайшее не проведённое (сегодня или позже), иначе последнее
/// проведённое. Null — в окне расписания у группы занятий нет.
LessonSlot? pickJournalSlot(List<LessonSlot> slots, int groupId, DateTime now) {
  String two(int v) => v.toString().padLeft(2, '0');
  final today =
      '${now.year.toString().padLeft(4, '0')}-${two(now.month)}-${two(now.day)}';
  final mine = slots.where((s) => s.groupId == groupId).toList()
    ..sort((a, b) {
      final byDate = a.date.compareTo(b.date);
      return byDate != 0 ? byDate : a.startTime.compareTo(b.startTime);
    });
  for (final s in mine) {
    if (s.isInProgress) return s;
  }
  for (final s in mine) {
    if (!s.isConducted && s.date.compareTo(today) >= 0) return s;
  }
  for (final s in mine.reversed) {
    if (s.isConducted) return s;
  }
  return null;
}

import '../../data/models/journal_models.dart';

/// Итог проведённого урока для экрана «Урок проведён». Чистая логика, без денег:
/// фактическая длительность, посещаемость и что уйдёт родителям.
class LessonFinishSummary {
  const LessonFinishSummary({
    required this.plannedMin,
    required this.actualMin,
    required this.startedAt,
    required this.endedAt,
    required this.present,
    required this.late,
    required this.absent,
    required this.excused,
    required this.parentNotices,
    required this.hasTopic,
    required this.hasHomework,
  });

  /// Плановая длительность, минуты.
  final int plannedMin;

  /// Фактическая длительность, минуты; null, если урок не запускали кнопкой «Начать урок».
  final int? actualMin;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int present;
  final int late;
  final int absent;
  final int excused;

  /// Сколько родителей получат сообщение об итогах: ученик не был, опоздал
  /// либо ему оставили комментарий или тег. Считается по отметкам на клиенте.
  final int parentNotices;
  final bool hasTopic;
  final bool hasHomework;
}

/// Строит [LessonFinishSummary]. [now] — момент завершения, если у занятия нет `conductedAt`.
LessonFinishSummary buildLessonFinishSummary({
  required LessonDto lesson,
  required List<AttendanceEntry> entries,
  required DateTime now,
}) {
  final started = lesson.openedAt;
  final ended = lesson.conductedAt ?? now;
  int? actual;
  if (started != null) {
    final diff = ended.difference(started).inMinutes;
    actual = diff < 0 ? 0 : diff;
  }
  int count(AttendanceStatus s) => entries.where((e) => e.status == s).length;
  final notices = entries
      .where((e) =>
          e.status != AttendanceStatus.present ||
          e.tags.trim().isNotEmpty ||
          e.comment.trim().isNotEmpty)
      .length;
  return LessonFinishSummary(
    plannedMin: lesson.durationMin,
    actualMin: actual,
    startedAt: started,
    endedAt: started == null ? null : ended,
    present: count(AttendanceStatus.present),
    late: count(AttendanceStatus.late),
    absent: count(AttendanceStatus.absent),
    excused: count(AttendanceStatus.excused),
    parentNotices: notices,
    hasTopic: lesson.topic.trim().isNotEmpty,
    hasHomework: lesson.homework.trim().isNotEmpty,
  );
}

import '../../data/models/journal_models.dart';
import '../../data/models/teaching_models.dart';

/// Начало занятия: дата слота + время начала (локальное время).
DateTime slotStart(LessonSlot s) {
  final d = DateTime.tryParse(s.date) ?? DateTime.fromMillisecondsSinceEpoch(0);
  final parts = s.startTime.split(':');
  final h = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 0;
  final m = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 0;
  return DateTime(d.year, d.month, d.day, h, m);
}

DateTime slotEnd(LessonSlot s) =>
    slotStart(s).add(Duration(minutes: s.durationMin));

/// Время окончания занятия `HH:MM` из `startTime` и длительности в минутах.
String slotEndTime(String startTime, int durationMin) {
  final parts = startTime.split(':');
  if (parts.length != 2) return '';
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return '';
  final total = h * 60 + m + durationMin;
  final eh = ((total ~/ 60) % 24).toString().padLeft(2, '0');
  final em = (total % 60).toString().padLeft(2, '0');
  return '$eh:$em';
}

/// Урок, который идёт сейчас: начат («Начать урок»), но не завершён.
/// Если таких несколько, берётся начатый раньше.
LessonSlot? inProgressSlot(List<LessonSlot> slots) {
  final open = slots.where((s) => s.isInProgress).toList()
    ..sort((a, b) => a.openedAt!.compareTo(b.openedAt!));
  return open.isEmpty ? null : open.first;
}

/// Ближайший непроведённый урок, который ещё не закончился на момент [now].
/// Идущий урок не считается: для него своя кнопка.
LessonSlot? nextLessonSlot(List<LessonSlot> slots, DateTime now) {
  final upcoming = slots
      .where((s) => !s.isConducted && !s.isInProgress && slotEnd(s).isAfter(now))
      .toList()
    ..sort((a, b) => slotStart(a).compareTo(slotStart(b)));
  return upcoming.isEmpty ? null : upcoming.first;
}

typedef DateRange = ({DateTime from, DateTime to});

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Неделя Пн..Вс, в которую попадает [anchor].
DateRange weekRange(DateTime anchor) {
  final d = _day(anchor);
  final from = d.subtract(Duration(days: d.weekday - 1));
  return (from: from, to: from.add(const Duration(days: 6)));
}

/// Календарный месяц, в который попадает [anchor].
DateRange monthRange(DateTime anchor) => (
      from: DateTime(anchor.year, anchor.month, 1),
      to: DateTime(anchor.year, anchor.month + 1, 0),
    );

/// Сдвиг якоря периода на [steps] недель или месяцев.
DateTime shiftAnchor(DateTime anchor, {required bool month, required int steps}) {
  if (month) return DateTime(anchor.year, anchor.month + steps, 1);
  return _day(anchor).add(Duration(days: 7 * steps));
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Тип интервала между двумя соседними занятиями одного дня.
enum SlotGapKind {
  none,
  overlap,
  shortBreak,
  freeWindow,
}

/// Оценка перехода между двумя последовательными занятиями в один день.
class SlotTransition {
  const SlotTransition({
    required this.kind,
    required this.minutes,
    this.changesLocation = false,
    this.fromLocation = '',
    this.toLocation = '',
  });

  static const none = SlotTransition(kind: SlotGapKind.none, minutes: 0);

  final SlotGapKind kind;
  final int minutes;
  final bool changesLocation;
  final String fromLocation;
  final String toLocation;
}

/// Анализирует переход от [prev] к [next] (оба должны быть в один день и отсортированы).
SlotTransition analyzeCenterSlotGap(CenterLessonSlot prev, CenterLessonSlot next) {
  if (prev.slot.date != next.slot.date) return SlotTransition.none;
  final gapMin = slotStart(next.slot).difference(slotEnd(prev.slot)).inMinutes;
  final diffCenter = prev.centerId != next.centerId;
  final diffBranch = prev.slot.branchName.isNotEmpty &&
      next.slot.branchName.isNotEmpty &&
      prev.slot.branchName != next.slot.branchName;
  final changesLocation = diffCenter || diffBranch;
  final fromLoc = diffCenter ? prev.centerName : prev.slot.branchName;
  final toLoc = diffCenter ? next.centerName : next.slot.branchName;

  if (gapMin < 0) {
    return SlotTransition(
      kind: SlotGapKind.overlap,
      minutes: -gapMin,
      changesLocation: changesLocation,
      fromLocation: fromLoc,
      toLocation: toLoc,
    );
  }
  if (gapMin <= 20 && changesLocation) {
    return SlotTransition(
      kind: SlotGapKind.shortBreak,
      minutes: gapMin,
      changesLocation: true,
      fromLocation: fromLoc,
      toLocation: toLoc,
    );
  }
  if (gapMin >= 30) {
    return SlotTransition(
      kind: SlotGapKind.freeWindow,
      minutes: gapMin,
      changesLocation: changesLocation,
      fromLocation: fromLoc,
      toLocation: toLoc,
    );
  }
  return SlotTransition.none;
}

/// Сводка нагрузки преподавателя за выбранный период расписания.
class SchedulePeriodSummary {
  const SchedulePeriodSummary({
    required this.totalLessons,
    required this.conductedLessons,
    required this.plannedLessons,
    required this.inProgressLessons,
    required this.totalMinutes,
    required this.centersCount,
    required this.overlapsCount,
  });

  final int totalLessons;
  final int conductedLessons;
  final int plannedLessons;
  final int inProgressLessons;
  final int totalMinutes;
  final int centersCount;
  final int overlapsCount;
}

/// Строит сводку нагрузки и пересечений по списку слотов.
SchedulePeriodSummary summarizeCenterSchedule(List<CenterLessonSlot> items) {
  if (items.isEmpty) {
    return const SchedulePeriodSummary(
      totalLessons: 0,
      conductedLessons: 0,
      plannedLessons: 0,
      inProgressLessons: 0,
      totalMinutes: 0,
      centersCount: 0,
      overlapsCount: 0,
    );
  }
  final sorted = [...items]..sort((a, b) {
      final d = a.slot.date.compareTo(b.slot.date);
      return d != 0 ? d : a.slot.startTime.compareTo(b.slot.startTime);
    });
  var conducted = 0;
  var planned = 0;
  var inProgress = 0;
  var totalMin = 0;
  var overlaps = 0;
  final centers = <int>{};

  for (var i = 0; i < sorted.length; i++) {
    final cur = sorted[i];
    centers.add(cur.centerId);
    totalMin += cur.slot.durationMin;
    if (cur.slot.isConducted) {
      conducted++;
    } else if (cur.slot.isInProgress) {
      inProgress++;
    } else {
      planned++;
    }
    if (i > 0) {
      final tr = analyzeCenterSlotGap(sorted[i - 1], cur);
      if (tr.kind == SlotGapKind.overlap) {
        overlaps++;
      }
    }
  }

  return SchedulePeriodSummary(
    totalLessons: sorted.length,
    conductedLessons: conducted,
    plannedLessons: planned,
    inProgressLessons: inProgress,
    totalMinutes: totalMin,
    centersCount: centers.length,
    overlapsCount: overlaps,
  );
}

/// Статус занятия для плитки расписания (эскиз Schedule).
enum ScheduleSlotStatus {
  /// Проведён.
  conducted,

  /// Урок идёт сейчас (нажато «Начать урок»).
  inProgress,

  /// Время вышло, а занятие не проведено и не отмечено.
  unmarked,

  /// Ещё впереди.
  upcoming,
}

ScheduleSlotStatus scheduleSlotStatus(LessonSlot slot, DateTime now) {
  if (slot.isConducted) return ScheduleSlotStatus.conducted;
  if (slot.isInProgress) return ScheduleSlotStatus.inProgress;
  return slotEnd(slot).isBefore(now)
      ? ScheduleSlotStatus.unmarked
      : ScheduleSlotStatus.upcoming;
}

import '../../data/models/journal_models.dart';
import '../../data/models/salary_models.dart';
import 'schedule_logic.dart';

/// Состояние строки таймлайна «Уроки сегодня».
enum TodaySlotState {
  /// Урок проведён.
  done,

  /// Урок идёт сейчас (нажато «Начать урок»).
  running,

  /// Время начала прошло, а урок не начат и не проведён: нужны отметки.
  unmarked,

  /// Ближайший урок, ещё не начавшийся.
  next,

  /// Урок запланирован позже.
  planned,
}

/// Сводка для экрана «Мой день»: считается из уже загруженных данных кабинета,
/// без запросов. Деньги целые дирамы.
class TodaySummary {
  const TodaySummary({
    required this.today,
    required this.conducted,
    required this.studentsTotal,
    required this.monthDirams,
    required this.unmarked,
    required this.running,
    required this.next,
  });

  /// Уроки сегодняшней даты по времени начала.
  final List<LessonSlot> today;
  final int conducted;

  /// Ученики групп, у которых сегодня есть урок (группа считается один раз).
  final int studentsTotal;

  /// Начислено за текущий месяц, дирамы.
  final int monthDirams;

  /// Сегодняшние уроки, время начала которых прошло, но отметок нет.
  final List<LessonSlot> unmarked;
  final LessonSlot? running;

  /// Ближайший ещё не начавшийся урок среди загруженных (может быть и завтра).
  final LessonSlot? next;

  /// Состояние строки таймлайна для [slot].
  TodaySlotState stateOf(LessonSlot slot, DateTime now) {
    if (slot.isConducted) return TodaySlotState.done;
    if (slot.isInProgress) return TodaySlotState.running;
    if (!slotStart(slot).isAfter(now)) return TodaySlotState.unmarked;
    if (identical(slot, next)) return TodaySlotState.next;
    return TodaySlotState.planned;
  }
}

/// Строит [TodaySummary] на момент [now].
TodaySummary buildTodaySummary({
  required List<LessonSlot> slots,
  required List<TeacherGroup> groups,
  required List<SalaryAccrual> accruals,
  required DateTime now,
}) {
  final todayIso = isoDate(now);
  final today = slots.where((s) => s.date == todayIso).toList()
    ..sort((a, b) {
      final byTime = slotStart(a).compareTo(slotStart(b));
      return byTime != 0 ? byTime : a.groupId.compareTo(b.groupId);
    });

  final groupIds = {for (final s in today) s.groupId};
  var students = 0;
  for (final g in groups) {
    if (groupIds.contains(g.id)) {
      students += g.membersCount > 0 ? g.membersCount : g.students.length;
    }
  }

  final month = accruals
      .where((a) => a.at.year == now.year && a.at.month == now.month)
      .fold<int>(0, (sum, a) => sum + a.amountDirams);

  final unmarked = today
      .where((s) =>
          !s.isConducted && !s.isInProgress && !slotStart(s).isAfter(now))
      .toList();

  return TodaySummary(
    today: today,
    conducted: today.where((s) => s.isConducted).length,
    studentsTotal: students,
    monthDirams: month,
    unmarked: unmarked,
    running: inProgressSlot(slots),
    next: nextLessonSlot(slots, now),
  );
}

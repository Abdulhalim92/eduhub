/// Состояние окна редактирования журнала урока.
enum LessonEditState {
  /// Урок ещё не начат — только просмотр, доступна кнопка «Начать урок».
  notStarted,

  /// Окно открыто: отметки, оценки и заметки можно менять.
  open,

  /// Прошло больше часа после начала + длительности — только просмотр.
  closed,

  /// Урок уже проведён — журнал закрыт (терминальное состояние).
  conducted,
}

/// На сколько после планового конца урока отметки ещё можно менять.
const Duration kLessonGrace = Duration(hours: 1);

/// Определяет, можно ли сейчас менять журнал урока.
///
/// Окно отсчитывается от начала урока ([openedAt] — момент нажатия «Начать
/// урок») и длится `длительность + 1 час`. Пока урок не начат — только
/// просмотр; спустя час после (планового) конца — тоже только просмотр.
/// Проведённый урок закрыт всегда.
LessonEditState lessonEditState({
  required DateTime? openedAt,
  required int durationMin,
  required bool conducted,
  DateTime? now,
}) {
  if (conducted) return LessonEditState.conducted;
  if (openedAt == null) return LessonEditState.notStarted;
  final at = now ?? DateTime.now();
  final windowEnd =
      openedAt.add(Duration(minutes: durationMin)).add(kLessonGrace);
  if (at.isAfter(windowEnd)) return LessonEditState.closed;
  return LessonEditState.open;
}

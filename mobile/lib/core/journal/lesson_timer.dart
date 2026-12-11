/// Таймер занятия (LRN-TCH-010): сколько прошло от начала урока и что с плановой длительностью.
/// Чистая логика без виджетов, чтобы её проверять тестами.
library;

/// За сколько до планового конца таймер предупреждает об окончании.
const Duration kLessonEndingSoon = Duration(minutes: 5);

/// Срез состояния таймера на момент [lessonTimerView].
class LessonTimerView {
  const LessonTimerView({
    required this.elapsed,
    required this.planned,
  });

  /// Сколько прошло от нажатия «Начать урок» (не меньше нуля).
  final Duration elapsed;

  /// Плановая длительность занятия.
  final Duration planned;

  /// Плановая длительность вышла: показываем превышение.
  bool get isOvertime => elapsed > planned;

  /// Сколько времени сверх плана (ноль, пока урок укладывается в план).
  Duration get overtime => isOvertime ? elapsed - planned : Duration.zero;

  /// До конца осталось не больше [kLessonEndingSoon], но план ещё не вышел.
  bool get isEndingSoon => !isOvertime && planned - elapsed <= kLessonEndingSoon;

  /// Доля плана от 0 до 1 для индикатора прогресса.
  double get progress {
    if (planned.inSeconds <= 0) return 1;
    final p = elapsed.inSeconds / planned.inSeconds;
    return p.clamp(0.0, 1.0);
  }
}

/// Строит состояние таймера. [now] нужен тестам; по умолчанию текущее время.
LessonTimerView lessonTimerView({
  required DateTime openedAt,
  required int durationMin,
  DateTime? now,
}) {
  final at = now ?? DateTime.now();
  final raw = at.difference(openedAt);
  return LessonTimerView(
    elapsed: raw.isNegative ? Duration.zero : raw,
    planned: Duration(minutes: durationMin < 0 ? 0 : durationMin),
  );
}

/// Часы вида `00:38:12`.
String formatClock(Duration d) {
  final secs = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = (secs ~/ 3600).toString().padLeft(2, '0');
  final m = ((secs % 3600) ~/ 60).toString().padLeft(2, '0');
  final s = (secs % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

/// Превышение вида `+03:15` (минуты:секунды; от часа — `+1:03:15`).
String formatOvertime(Duration d) {
  final secs = d.inSeconds < 0 ? 0 : d.inSeconds;
  final h = secs ~/ 3600;
  final m = ((secs % 3600) ~/ 60).toString().padLeft(2, '0');
  final s = (secs % 60).toString().padLeft(2, '0');
  return h > 0 ? '+$h:$m:$s' : '+$m:$s';
}

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/journal/lesson_timer.dart';

void main() {
  final opened = DateTime(2026, 12, 9, 10, 0, 0);

  group('lessonTimerView (LRN-TCH-010)', () {
    test('в начале урока прошло 0, прогресс 0, предупреждений нет', () {
      final v = lessonTimerView(openedAt: opened, durationMin: 90, now: opened);
      expect(v.elapsed, Duration.zero);
      expect(v.planned, const Duration(minutes: 90));
      expect(v.progress, 0);
      expect(v.isOvertime, isFalse);
      expect(v.isEndingSoon, isFalse);
    });

    test('середина урока: доля плана считается по секундам', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 90,
        now: opened.add(const Duration(minutes: 45)),
      );
      expect(v.progress, 0.5);
      expect(v.isEndingSoon, isFalse);
    });

    test('за 5 минут до конца — «скоро конец», превышения ещё нет', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 90,
        now: opened.add(const Duration(minutes: 85)),
      );
      expect(v.isEndingSoon, isTrue);
      expect(v.isOvertime, isFalse);
      expect(v.overtime, Duration.zero);
    });

    test('ровно в плановый конец превышения нет, прогресс 1', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 90,
        now: opened.add(const Duration(minutes: 90)),
      );
      expect(v.isOvertime, isFalse);
      expect(v.progress, 1);
    });

    test('после плана: превышение считается, прогресс не больше 1', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 90,
        now: opened.add(const Duration(minutes: 93, seconds: 15)),
      );
      expect(v.isOvertime, isTrue);
      expect(v.isEndingSoon, isFalse);
      expect(v.overtime, const Duration(minutes: 3, seconds: 15));
      expect(v.progress, 1);
    });

    test('часы устройства отстали (now раньше начала): прошло 0, не минус', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 60,
        now: opened.subtract(const Duration(seconds: 30)),
      );
      expect(v.elapsed, Duration.zero);
    });

    test('нулевая плановая длительность: сразу превышение, деления на ноль нет', () {
      final v = lessonTimerView(
        openedAt: opened,
        durationMin: 0,
        now: opened.add(const Duration(seconds: 1)),
      );
      expect(v.progress, 1);
      expect(v.isOvertime, isTrue);
    });
  });

  group('форматирование', () {
    test('formatClock: ЧЧ:ММ:СС с ведущими нулями', () {
      expect(formatClock(Duration.zero), '00:00:00');
      expect(formatClock(const Duration(minutes: 38, seconds: 12)), '00:38:12');
      expect(formatClock(const Duration(hours: 1, minutes: 30)), '01:30:00');
    });

    test('formatOvertime: +ММ:СС, от часа — +Ч:ММ:СС', () {
      expect(formatOvertime(const Duration(minutes: 3, seconds: 15)), '+03:15');
      expect(formatOvertime(const Duration(hours: 1, minutes: 3, seconds: 5)),
          '+1:03:05');
      expect(formatOvertime(Duration.zero), '+00:00');
    });
  });
}

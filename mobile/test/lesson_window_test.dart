import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/journal/lesson_window.dart';

void main() {
  final base = DateTime(2026, 12, 6, 14, 0);

  test('проведённый урок закрыт независимо от времени', () {
    expect(
      lessonEditState(
          openedAt: base, durationMin: 90, conducted: true, now: base),
      LessonEditState.conducted,
    );
    expect(
      lessonEditState(
          openedAt: null, durationMin: 90, conducted: true, now: base),
      LessonEditState.conducted,
    );
  });

  test('урок не начат (openedAt == null) — только просмотр', () {
    expect(
      lessonEditState(
          openedAt: null, durationMin: 90, conducted: false, now: base),
      LessonEditState.notStarted,
    );
  });

  test('во время урока и сразу после начала — окно открыто', () {
    expect(
      lessonEditState(
          openedAt: base, durationMin: 90, conducted: false, now: base),
      LessonEditState.open,
    );
    expect(
      lessonEditState(
        openedAt: base,
        durationMin: 90,
        conducted: false,
        now: base.add(const Duration(minutes: 60)),
      ),
      LessonEditState.open,
    );
  });

  test('ровно на границе (начало + длительность + 1 час) — ещё открыто', () {
    expect(
      lessonEditState(
        openedAt: base,
        durationMin: 90,
        conducted: false,
        now: base.add(const Duration(minutes: 90 + 60)),
      ),
      LessonEditState.open,
    );
  });

  test('спустя час после планового конца — закрыто', () {
    expect(
      lessonEditState(
        openedAt: base,
        durationMin: 90,
        conducted: false,
        now: base.add(const Duration(minutes: 90 + 60, seconds: 1)),
      ),
      LessonEditState.closed,
    );
  });
}

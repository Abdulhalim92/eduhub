import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/journal/schedule_logic.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/teaching_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/lesson_journal_screen.dart';
import 'package:liniya_mobile/features/teacher/schedule_calendar_screen.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

LessonSlot slot(String date, String time,
        {int dur = 60,
        String status = 'planned',
        DateTime? opened,
        String branch = 'B'}) =>
    LessonSlot(
      groupId: 1,
      groupName: 'G',
      courseName: 'C',
      branchName: branch,
      date: date,
      weekday: 0,
      startTime: time,
      durationMin: dur,
      status: status,
      openedAt: opened,
    );

CenterLessonSlot centerSlot(
  int centerId,
  String centerName,
  String date,
  String time, {
  int dur = 60,
  String status = 'planned',
  DateTime? opened,
  String branch = 'Филиал 1',
}) =>
    CenterLessonSlot(
      centerId: centerId,
      centerName: centerName,
      slot: slot(
        date,
        time,
        dur: dur,
        status: status,
        opened: opened,
        branch: branch,
      ),
    );

void main() {
  group('логика расписания', () {
    final now = DateTime(2026, 12, 9, 12, 0); // среда

    test('неделя Пн..Вс и месяц', () {
      final w = weekRange(now);
      expect(isoDate(w.from), '2026-12-07');
      expect(isoDate(w.to), '2026-12-13');
      final m = monthRange(now);
      expect(isoDate(m.from), '2026-12-01');
      expect(isoDate(m.to), '2026-12-31');
      // Воскресенье относится к своей неделе, а не к следующей.
      expect(isoDate(weekRange(DateTime(2026, 12, 13)).from), '2026-12-07');
    });

    test('сдвиг периода: недели и месяцы, переход через год', () {
      expect(isoDate(shiftAnchor(now, month: false, steps: 1)), '2026-12-16');
      expect(isoDate(shiftAnchor(now, month: false, steps: -2)), '2026-11-25');
      expect(isoDate(shiftAnchor(now, month: true, steps: 1)), '2027-01-01');
      expect(isoDate(shiftAnchor(DateTime(2026, 1, 15), month: true, steps: -1)),
          '2025-12-01');
    });

    test('ближайший урок: пропускает закончившиеся и проведённые', () {
      final slots = [
        slot('2026-12-09', '09:00'), // закончился в 10:00
        slot('2026-12-09', '10:30', status: 'conducted'),
        slot('2026-12-09', '15:00'),
        slot('2026-12-09', '13:00'),
        slot('2026-12-10', '08:00'),
      ];
      expect(nextLessonSlot(slots, now)!.startTime, '13:00');
    });

    test('ближайший урок: идущий занятие не «ближайшее», слот с концом после now подходит',
        () {
      final running = slot('2026-12-09', '11:30', opened: DateTime(2026, 12, 9, 11, 31));
      final later = slot('2026-12-09', '16:00');
      expect(nextLessonSlot([running, later], now)!.startTime, '16:00');
      // Начался в 11:30, длится до 12:30: «ещё не закончился», но не начат кнопкой.
      final late = slot('2026-12-09', '11:30');
      expect(nextLessonSlot([late], now)!.startTime, '11:30');
      expect(nextLessonSlot([slot('2026-12-09', '09:00')], now), isNull);
    });

    test('идущий урок: начат и не проведён; проведённый не считается', () {
      final a = slot('2026-12-09', '11:00', opened: DateTime(2026, 12, 9, 11, 2));
      final done = slot('2026-12-09', '09:00',
          status: 'conducted', opened: DateTime(2026, 12, 9, 9, 1));
      expect(inProgressSlot([done]), isNull);
      expect(inProgressSlot([done, a]), same(a));
      expect(a.isInProgress, isTrue);
      expect(done.isInProgress, isFalse);
    });

    test('переходы между слотами: накладка, переезд между центрами и свободное окно', () {
      final a = centerSlot(1, 'Сино', '2026-12-09', '10:00', dur: 90, branch: 'Главный');
      final overlap = centerSlot(2, 'ИТ Парк', '2026-12-09', '11:00', dur: 60, branch: 'Север');
      final trOverlap = analyzeCenterSlotGap(a, overlap);
      expect(trOverlap.kind, SlotGapKind.overlap);
      expect(trOverlap.minutes, 30);
      expect(trOverlap.changesLocation, isTrue);

      final shortTransit = centerSlot(2, 'ИТ Парк', '2026-12-09', '11:45', dur: 60, branch: 'Север');
      final trTransit = analyzeCenterSlotGap(a, shortTransit);
      expect(trTransit.kind, SlotGapKind.shortBreak);
      expect(trTransit.minutes, 15);
      expect(trTransit.fromLocation, 'Сино');
      expect(trTransit.toLocation, 'ИТ Парк');

      final later = centerSlot(1, 'Сино', '2026-12-09', '13:00', dur: 60, branch: 'Главный');
      final trWindow = analyzeCenterSlotGap(a, later);
      expect(trWindow.kind, SlotGapKind.freeWindow);
      expect(trWindow.minutes, 90);

      final nextDay = centerSlot(1, 'Сино', '2026-12-10', '09:00');
      expect(analyzeCenterSlotGap(a, nextDay).kind, SlotGapKind.none);
    });

    test('сводка расписания: уроки, часы, центры и количество накладок', () {
      final items = [
        centerSlot(1, 'Сино', '2026-12-09', '09:00', dur: 90, status: 'conducted'),
        centerSlot(2, 'ИТ Парк', '2026-12-09', '10:00', dur: 60),
        centerSlot(1, 'Сино', '2026-12-10', '14:00',
            dur: 60, opened: DateTime(2026, 12, 10, 14, 1)),
      ];
      final summary = summarizeCenterSchedule(items);
      expect(summary.totalLessons, 3);
      expect(summary.conductedLessons, 1);
      expect(summary.plannedLessons, 1);
      expect(summary.inProgressLessons, 1);
      expect(summary.totalMinutes, 210);
      expect(summary.centersCount, 2);
      expect(summary.overlapsCount, 1);
    });
  });

  group('экраны', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    void tall(WidgetTester tester) {
      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    Future<AppState> teacherState() async {
      final state = AppState();
      await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(const Membership(
        tenantId: 1,
        tenantName: 'Сино Академия',
        role: 'teacher',
        branchId: 11,
      ));
      return state;
    }

    Future<void> openCalendar(WidgetTester tester) async {
      // На узком экране ссылка «Всё расписание» может быть ниже первого экрана.
      await tester.scrollUntilVisible(
        find.byKey(const Key('openCalendar')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(const Key('openCalendar')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('openCalendar')));
      await tester.pumpAndSettle();
    }

    testWidgets('расписание открывается во вкладке: нижнее меню видно, «Назад» возвращает на «Сегодня»',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      // Меню — нижняя панель или боковая (по ширине): ищем по подписи вкладки.
      final menuTab = find.text(state.strings.tabMaterials);
      expect(menuTab, findsWidgets);

      await openCalendar(tester);
      expect(find.byType(ScheduleCalendarScreen), findsOneWidget);
      expect(menuTab, findsWidgets, reason: 'расписание не скрывает меню');

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ScheduleCalendarScreen), findsNothing);
      expect(find.byKey(const Key('openCalendar')), findsOneWidget);
    });

    testWidgets('расписание: неделя по всем центрам, фильтр центра, период', (tester) async {
      tall(tester);
      final state = await teacherState();
      final week = weekRange(DateTime.now());
      final all = await state.teaching
          .scheduleAcrossCenters(from: week.from, to: week.to, force: true);
      final centerIds = all.map((e) => e.centerId).toSet();
      expect(centerIds.length, greaterThan(1),
          reason: 'в демо уроки недели есть минимум в двух центрах');

      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await openCalendar(tester);

      expect(find.byType(ScheduleCalendarScreen), findsOneWidget);
      expect(find.byKey(const Key('scheduleWeekSummary')), findsOneWidget);
      final title0 = (tester.widget<Text>(find.byKey(const Key('periodTitle')))).data;

      // Фильтр центра: остаются только его уроки.
      final only = centerIds.first;
      await tester.tap(find.byKey(const Key('centerFilter')));
      await tester.pumpAndSettle();
      final name = all.firstWhere((e) => e.centerId == only).centerName;
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
      final expected = all.where((e) => e.centerId == only).length;
      expect(
        find.byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('scheduleTile-')),
        findsNWidgets(expected.clamp(0, 10)),
      );

      // Следующая неделя: заголовок меняется, «Сегодня» возвращает.
      await tester.tap(find.byKey(const Key('periodNext')));
      await tester.pumpAndSettle();
      expect((tester.widget<Text>(find.byKey(const Key('periodTitle')))).data,
          isNot(title0));
      await tester.tap(find.byKey(const Key('periodToday')));
      await tester.pumpAndSettle();
      expect((tester.widget<Text>(find.byKey(const Key('periodTitle')))).data, title0);
    });

    testWidgets('режим таймлайна: переключение «Список ↔ Таймлайн» отображает недельную сетку часов',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await openCalendar(tester);

      expect(find.byKey(const Key('weekStrip')), findsOneWidget);
      expect(find.byKey(const Key('weekTimeline')), findsNothing);

      await tester.tap(find.text('Таймлайн'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekTimeline')), findsOneWidget);
      expect(find.byKey(const Key('weekStrip')), findsNothing);

      await tester.tap(find.text('Список'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekStrip')), findsOneWidget);
      expect(find.byKey(const Key('weekTimeline')), findsNothing);
    });

    testWidgets('узкий телефон 390px: расписание и таймлайн без overflow, тап по блоку открывает журнал',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final state = await teacherState();
      final week = weekRange(DateTime.now());
      final all = await state.teaching
          .scheduleAcrossCenters(from: week.from, to: week.to, force: true);
      final target = all.firstWhere((e) => e.centerId == 1);

      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await openCalendar(tester);

      expect(find.byKey(const Key('scheduleWeekSummary')), findsOneWidget);

      await tester.tap(find.text('Таймлайн'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weekTimeline')), findsOneWidget);

      final blockFinder = find.byKey(Key(
          'timelineSlot-${target.centerId}-${target.slot.groupId}-${target.slot.date}-${target.slot.startTime}'));
      await tester.ensureVisible(blockFinder);
      await tester.pumpAndSettle();
      await tester.tap(blockFinder);
      await tester.pumpAndSettle();

      expect(find.byType(LessonJournalScreen), findsOneWidget);
    });

    testWidgets('урок другого центра: центр переключается и открывается журнал',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final nextWeek = weekRange(shiftAnchor(DateTime.now(), month: false, steps: 1));
      final all = await state.teaching
          .scheduleAcrossCenters(from: nextWeek.from, to: nextWeek.to, force: true);
      final foreign = all.firstWhere((e) => e.centerId != 1 && !e.slot.isConducted);

      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      await openCalendar(tester);
      await tester.tap(find.byKey(const Key('periodNext')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('centerFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(foreign.centerName).last);
      await tester.pumpAndSettle();

      await tester.tap(find.text(foreign.slot.groupName).first);
      await tester.pumpAndSettle();

      expect(state.session!.tenantId, foreign.centerId);
      expect(find.byType(LessonJournalScreen), findsOneWidget);
    });

    testWidgets('«Сегодня»: после «Начать урок» кнопка меняется на «Урок идёт»',
        (tester) async {
      tall(tester);
      final state = await teacherState();
      final planned = state.slots.firstWhere((s) => !s.isConducted);
      expect(inProgressSlot(state.slots), isNull);

      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('runningLessonButton')), findsNothing);

      final detail = await state.openOrLoadLesson(planned);
      await state.startLesson(detail.lesson.id);
      await tester.pumpAndSettle();

      expect(inProgressSlot(state.slots), isNotNull);
      expect(find.byKey(const Key('runningLessonButton')), findsOneWidget);
      expect(find.byKey(const Key('nextLessonButton')), findsNothing,
          reason:
              'пока урок идёт, кнопка «Начать урок» ближайшего урока не показывается');
      expect(find.text('Вернуться к уроку'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('todayHero')),
          matching: find.text(planned.groupName),
        ),
        findsOneWidget,
      );
    });
  });
}

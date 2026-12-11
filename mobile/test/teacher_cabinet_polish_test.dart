import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/journal/schedule_logic.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/profile_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/shared/profile_screen.dart';
import 'package:liniya_mobile/features/shared/staff_invitations_screen.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/features/teacher/review_queue_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_month_screen.dart';
import 'package:liniya_mobile/features/teacher/schedule_calendar_screen.dart';
import 'package:liniya_mobile/features/teacher/workplaces_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  Widget host(AppState state, Widget child) => MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: Scaffold(body: child),
      );

  testWidgets('TodayScreen: KPI «Проведено» считает только сегодня, «Ведомость» — этот месяц и ведёт в SalaryMonthScreen',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    final now = DateTime.now();
    final todayIso = isoDate(now);
    final todayConductedCount =
        state.slots.where((s) => s.date == todayIso && s.isConducted).length;
    final thisMonthDirams = state.accruals
        .where((a) => a.at.year == now.year && a.at.month == now.month)
        .fold<int>(0, (sum, a) => sum + a.amountDirams);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final doneKpi = find.byKey(const Key('kpiTodayDone'));
    expect(doneKpi, findsOneWidget);
    expect(
      find.descendant(of: doneKpi, matching: find.text('$todayConductedCount')),
      findsOneWidget,
    );

    final salaryKpi = find.byKey(const Key('kpiMonthSalary'));
    expect(salaryKpi, findsOneWidget);
    expect(
      find.descendant(
        of: salaryKpi,
        matching: find.text(
          Dirams.format(thisMonthDirams, currencyLabel: state.strings.somoniShort),
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(salaryKpi);
    await tester.pumpAndSettle();
    expect(find.byType(SalaryMonthScreen), findsOneWidget);
  });

  testWidgets('ScheduleCalendarScreen: полоса недели фильтрует по дню, таймлайн недели и сводка работают',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, ScheduleCalendarScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weekStrip')), findsOneWidget);
    expect(find.byKey(const Key('scheduleWeekSummary')), findsOneWidget);
    expect(find.byKey(const Key('weekTimeline')), findsNothing);

    final w = weekRange(DateTime.now());
    final allWeek = await state.teaching
        .scheduleAcrossCenters(from: w.from, to: w.to, force: true);
    expect(allWeek, isNotEmpty);
    final pickDate = allWeek.first.slot.date;

    await tester.tap(find.byKey(Key('calCell-$pickDate')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clearSelectedDay')), findsOneWidget);

    await tester.tap(find.byKey(const Key('clearSelectedDay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('clearSelectedDay')), findsNothing);

    await tester.tap(find.text('Таймлайн'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weekTimeline')), findsOneWidget);
  });

  testWidgets('ProfileScreen: показывает профессиональные поля преподавателя и Telegram',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    await state.updateProfile(const UserProfile(
      displayName: 'Карим Н.',
      telegram: '@karim_edu',
      specialization: 'Python и алгоритмы',
      experienceYears: 7,
      education: 'ТНУ, мехмат',
      certificates: 'IELTS 8.0',
    ));

    await tester.pumpWidget(host(state, ProfileScreen(appState: state)));
    await tester.pumpAndSettle();

    final card = find.byKey(const Key('profileInfoCard'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('@karim_edu')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Python и алгоритмы')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('7 л.')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('ТНУ, мехмат')), findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('IELTS 8.0')), findsOneWidget);
  });

  testWidgets('WorkplacesScreen: показывает баннер приглашений в штат и открывает экран заявок',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, WorkplacesScreen(appState: state)));
    await tester.pumpAndSettle();

    if (state.pendingStaffInvitationsCount > 0) {
      final banner = find.byKey(const Key('workplacesInvitationBanner'));
      expect(banner, findsOneWidget);
      await tester.tap(banner);
      await tester.pumpAndSettle();
      expect(find.byType(StaffInvitationsScreen), findsOneWidget);
    }
  });

  testWidgets('LessonJournalScreen: кнопка «Баллы группе» открывает массовое начисление баллов',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final openJournal = find.textContaining('Ближайший урок:');
    await tester.ensureVisible(openJournal);
    await tester.pumpAndSettle();
    await tester.tap(openJournal);
    await tester.pumpAndSettle();

    // До старта видна подсказка, после «Начать урок» — исчезает.
    expect(find.byKey(const Key('journalStartHint')), findsOneWidget);
    await tester.tap(find.byKey(const Key('startLesson')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('journalStartHint')), findsNothing);

    final batchBtn = find.byKey(const Key('journalBatchPoints'));
    expect(batchBtn, findsOneWidget);
    await tester.ensureVisible(batchBtn);
    await tester.pump();
    await tester.tap(batchBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('batchSubmit')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('batchReason')), 'Отличная командная работа');
    await tester.pump();
    await tester.tap(find.byKey(const Key('batchSubmit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const Key('batchSubmit')), findsNothing);
  });

  testWidgets('TodayScreen: быстрая панель действий открывает очередь проверки и гид преподавателя',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('todayQuickActions')), findsOneWidget);

    await tester.tap(find.byKey(const Key('teacherQuickGuide')));
    await tester.pumpAndSettle();
    expect(find.text('Как работать в кабинете'), findsOneWidget);
    await tester.tap(find.text('Понятно'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('todayReviewQueue')));
    await tester.pumpAndSettle();
    expect(find.byType(ReviewQueueScreen), findsOneWidget);
  });

  testWidgets('MaterialsScreen: компактная кнопка «Фильтры» открывает sheet и применяет фильтр статуса',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('materials-filters-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Фильтры материалов'), findsOneWidget);

    await tester.tap(find.text(state.strings.publishStatusLabel('draft')));
    await tester.pumpAndSettle();

    expect(find.textContaining('(1)'), findsOneWidget);
    expect(find.byType(InputChip), findsOneWidget);
  });

  testWidgets('MaterialsScreen: переключатель «Занятия групп | Библиотека курсов», аккордеоны тем и секции библиотеки без вложенных вкладок',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
    await tester.pumpAndSettle();

    // 1. Виден верхний переключатель «Занятия групп» | «Библиотека курсов» и аккордеон темы.
    expect(find.byKey(const Key('materials-tab-groups')), findsOneWidget);
    expect(find.byKey(const Key('materials-tab-library')), findsOneWidget);
    final topicCard = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('topic-toggle-'),
    );
    expect(topicCard, findsWidgets);

    // Сворачивание первой темы скрывает её внутренние элементы и разворачивает обратно по тапу.
    final firstTopicKey = (tester.widget(topicCard.first).key! as ValueKey<String>).value;
    final topicId = int.parse(firstTopicKey.replaceFirst('topic-toggle-', ''));
    final topicAddBtn = find.byKey(ValueKey('topic-add-$topicId'));
    expect(topicAddBtn, findsOneWidget);

    await tester.tap(topicAddBtn);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('add-material')), findsOneWidget);
    expect(find.byKey(const Key('add-topic')), findsNothing,
        reason: 'добавление прямо в выбранную тему не спрашивает «Новую тему»');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.tap(topicCard.first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // 2. Переход в «Библиотека курсов»: «Мои курсы» и «Каталог центра» на одном экране,
    // без вложенного SegmentedButton.
    await tester.tap(find.byKey(const Key('materials-tab-library')));
    await tester.pumpAndSettle();
    expect(find.text('Мои курсы'), findsOneWidget);
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(find.byKey(const Key('materials-add-course')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Каталог центра'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Каталог центра'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

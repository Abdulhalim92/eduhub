import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/design.dart';
import 'package:liniya_mobile/core/journal/schedule_logic.dart';
import 'package:liniya_mobile/core/money/dirams.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/profile_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/shared/profile_screen.dart';
import 'package:liniya_mobile/features/shared/staff_invitations_screen.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/features/teacher/review_queue_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_income_screen.dart';
import 'package:liniya_mobile/features/teacher/schedule_calendar_screen.dart';
import 'package:liniya_mobile/features/teacher/teacher_shell.dart';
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

  testWidgets(
      '«Мой день»: плитки считают уроки сегодня, учеников и начислено за месяц; плитка дохода ведёт в «Доходы»',
      (tester) async {
    phone(tester);
    final state = await teacherState();
    final now = DateTime.now();
    final todayIso = isoDate(now);
    final todaySlots = state.slots.where((s) => s.date == todayIso).toList();
    final thisMonthDirams = state.accruals
        .where((a) => a.at.year == now.year && a.at.month == now.month)
        .fold<int>(0, (sum, a) => sum + a.amountDirams);

    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final lessonsKpi = find.byKey(const Key('kpiTodayLessons'));
    expect(lessonsKpi, findsOneWidget);
    expect(
      find.descendant(
          of: lessonsKpi, matching: find.text('${todaySlots.length}')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('kpiTodayStudents')), findsOneWidget);

    final incomeKpi = find.byKey(const Key('kpiMonthSalary'));
    expect(incomeKpi, findsOneWidget);
    expect(
      find.descendant(
        of: incomeKpi,
        matching: find.text(
          Dirams.format(thisMonthDirams, currencyLabel: state.strings.somoniShort),
        ),
      ),
      findsOneWidget,
    );

    await tester.tap(incomeKpi);
    await tester.pumpAndSettle();
    expect(find.byType(SalaryIncomeScreen), findsOneWidget);
    expect(find.text('Доходы'), findsWidgets);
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

    final openJournal = find.byKey(const Key('nextLessonButton'));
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

  testWidgets(
      '«Мой день»: гид преподавателя и карточка «На проверке» в блоке «Требует внимания»',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    final pending = await state.listPendingReviews();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    final scrollable = find.byType(Scrollable).first;
    final reviewCard = find.byKey(const Key('todayReviewQueue'));
    if (pending.isEmpty) {
      expect(reviewCard, findsNothing);
    } else {
      await tester.scrollUntilVisible(reviewCard, 200, scrollable: scrollable);
      await tester.ensureVisible(reviewCard);
      await tester.pumpAndSettle();
      await tester.tap(reviewCard);
      await tester.pumpAndSettle();
      expect(find.byType(ReviewQueueScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    final guide = find.byKey(const Key('teacherQuickGuide'));
    await tester.scrollUntilVisible(guide, 200, scrollable: scrollable);
    await tester.ensureVisible(guide);
    await tester.pumpAndSettle();
    await tester.tap(guide);
    await tester.pumpAndSettle();
    expect(find.text('Понятно'), findsOneWidget);
    await tester.tap(find.text('Понятно'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'MaterialsScreen: компактная кнопка «Фильтры» открывает экран фильтров и применяет фильтр статуса',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('materials-filters-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Фильтры'), findsWidgets);
    expect(find.text('Материалы группы'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('status-draft')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filters-show')));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('materials-filters-count')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(find.byType(InputChip), findsOneWidget);
    // Черновики сохраняют StatusPill «Черновик».
    expect(find.text(state.strings.publishStatusLabel('draft')), findsWidgets);
  });

  testWidgets('MaterialsScreen (Вариант 2): 3 вкладки, компактная панель, тема без «+» и без бейджа «Опубликовано» на 390x844',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
    await tester.pumpAndSettle();

    // 1. 3-вкладочный верхний переключатель без вложенных SegmentedButton и дублирующего дропдауна центра.
    expect(find.byKey(const Key('materials-tab-groups')), findsOneWidget);
    expect(find.byKey(const Key('materials-tab-mine')), findsOneWidget);
    expect(find.byKey(const Key('materials-tab-catalog')), findsOneWidget);
    expect(find.byKey(const Key('materialsCenter')), findsNothing);
    expect(find.byType(SegmentedButton<bool>), findsNothing);

    // 2. Обычные опубликованные элементы не зашумляются зелёным бейджем «Опубликовано».
    expect(
      find.text(state.strings.publishStatusLabel('published')),
      findsNothing,
    );

    // 3. Поиск раскрывается по иконке и сбрасывает запрос при сворачивании.
    expect(find.byKey(const Key('materials-search-field')), findsNothing);
    await tester.tap(find.byKey(const Key('materials-search-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('materials-search-field')), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('materials-search-field')), 'ничего-такого-нет');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    expect(find.text('Здесь пока пусто'), findsOneWidget);

    await tester.tap(find.byKey(const Key('materials-search-toggle')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('materials-search-field')), findsNothing);

    // 4. Выпадающий выбор группы работает без переполнений.
    await tester.tap(find.byKey(const Key('materials-group-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-opt-10')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('materials-group-dropdown')),
        matching: find.text('Python Junior A2'),
      ),
      findsOneWidget,
    );

    // 5. В аккордеоне темы убран дублирующий «+», добавление перенесено в меню «⋮».
    final topicCard = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('topic-toggle-'),
    );
    expect(topicCard, findsWidgets);
    final firstTopicKey =
        (tester.widget(topicCard.first).key! as ValueKey<String>).value;
    final topicId = int.parse(firstTopicKey.replaceFirst('topic-toggle-', ''));
    expect(find.byKey(ValueKey('topic-add-$topicId')), findsNothing);

    await tester.tap(find.byKey(ValueKey('topic-menu-$topicId')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('topic-menu-add-$topicId')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('am-type-note')), findsOneWidget);
    expect(find.byKey(const Key('am-type-homework')), findsOneWidget);
    expect(find.byKey(const Key('add-topic')), findsNothing,
        reason: 'добавление прямо в выбранную тему не спрашивает «Новую тему»');
    await tester.tap(find.byKey(const Key('headerBack')));
    await tester.pumpAndSettle();

    await tester.tap(topicCard.first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('MaterialsScreen (Библиотека): «Мои курсы», «Каталог центра», избранное, превью и фильтры на 390x844',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
    await tester.pumpAndSettle();

    // 1. Вкладка «Мои курсы».
    await tester.tap(find.byKey(const Key('materials-tab-mine')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lib-search-field')), findsOneWidget);
    expect(find.byKey(const Key('lib-filters-btn')), findsOneWidget);
    expect(find.byKey(const Key('materials-add-course')), findsOneWidget);
    expect(find.byKey(const Key('library-create-course')), findsNothing);
    expect(find.byType(SegmentedButton<bool>), findsNothing);

    // Избранное: отмечаем первый курс и проверяем закрепление секции «Избранные».
    final favButtons = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('course-fav-'),
    );
    expect(favButtons, findsWidgets);
    await tester.tap(favButtons.first);
    await tester.pumpAndSettle();
    expect(find.text('Избранные'), findsOneWidget);

    // Фильтры библиотеки: шторка со статусами/признаками.
    await tester.tap(find.byKey(const Key('lib-filters-btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('lib-flag-fav')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lib-flag-fav')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lib-filters-apply')));
    await tester.pumpAndSettle();
    expect(find.text('Сбросить фильтры'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();

    // Быстрый предпросмотр курса.
    final previewButtons = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('course-preview-'),
    );
    expect(previewButtons, findsWidgets);
    await tester.tap(previewButtons.first);
    await tester.pumpAndSettle();
    expect(find.text('Открыть курс'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // 2. Вкладка «Каталог центра».
    await tester.tap(find.byKey(const Key('materials-tab-catalog')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lib-search-field')), findsOneWidget);
    expect(find.byKey(const Key('catalog-change-center')), findsOneWidget);
    expect(find.byType(SegmentedButton<bool>), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MaterialsScreen (body.edu): EduGridBackdrop в шапке и AppBar, EduFab, номер темы и кликабельные теги/бейджи на 390x844',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Материалы'),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(TeacherShell), findsOneWidget);
    // Мятная шапка с тетрадной сеткой; на «Занятиях» FAB «+ Материал».
    expect(find.byType(LiniyaMintHeader), findsOneWidget);
    expect(find.byType(LiniyaGridBackdrop), findsOneWidget);
    expect(find.byKey(const Key('materials-add-material')), findsOneWidget);

    // Номер темы (зелёный квадрат 24×24 слева от заголовка).
    final topicCard = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('topic-toggle-'),
    );
    expect(topicCard, findsWidgets);
    final firstTopicKey =
        (tester.widget(topicCard.first).key! as ValueKey<String>).value;
    final topicId = int.parse(firstTopicKey.replaceFirst('topic-toggle-', ''));
    expect(find.byKey(ValueKey('topic-order-$topicId')), findsOneWidget);

    // Переключение на «Мои курсы»: мятная шапка сохраняется, FAB «Создать курс», фильтр показывает компактный счётчик.
    await tester.tap(find.byKey(const Key('materials-tab-mine')));
    await tester.pumpAndSettle();
    expect(find.byType(LiniyaMintHeader), findsOneWidget);
    expect(find.byKey(const Key('materials-add-course')), findsOneWidget);
    expect(find.byKey(const Key('materials-add-material')), findsNothing);

    // Кликабельный тег курса подставляет тег в поиск, а фильтр уровня из шторки обновляет счётчик.
    await tester.tap(find.text('Python').first);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byKey(const Key('lib-search-field'))).controller?.text,
      'Python',
    );
    expect(find.text('Сбросить фильтры'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('lib-filters-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Начальный').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lib-filters-apply')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('lib-filters-count')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(find.text('Сбросить фильтры'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();

    // В «Каталоге центра» превью курса предлагает сразу прикрепить его к группе.
    await tester.tap(find.byKey(const Key('materials-tab-catalog')));
    await tester.pumpAndSettle();
    expect(find.byType(LiniyaMintHeader), findsOneWidget);
    expect(find.byKey(const Key('catalog-readonly-note')), findsOneWidget);

    final previewButtons = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('course-preview-'),
    );
    expect(previewButtons, findsWidgets);
    await tester.tap(previewButtons.first);
    await tester.pumpAndSettle();

    final attachBtn = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('preview-attach-'),
    );
    expect(attachBtn, findsOneWidget);
    await tester.tap(attachBtn);
    await tester.pumpAndSettle();
    expect(find.text('Привязать к группе'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('CourseDetailScreen (body.edu): баннер-обложка, EduGridBackdrop и оформленные карточки без переполнений на 390x844',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final state = await teacherState();
    final courses = await state.listMyCourses();
    expect(courses, isNotEmpty);

    await tester.pumpWidget(
      host(state, CourseDetailScreen(appState: state, course: courses.first)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LiniyaMintHeader), findsOneWidget);
    expect(find.byKey(const Key('courseDetailCover')), findsOneWidget);
    expect(find.text(courses.first.title), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}

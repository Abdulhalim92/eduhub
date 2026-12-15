import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/course_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/groups_screen.dart';
import 'package:liniya_mobile/features/teacher/my_courses_screen.dart';
import 'package:liniya_mobile/features/teacher/quiz_builder_screen.dart';
import 'package:liniya_mobile/features/teacher/review_queue_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_accruals_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_agreements_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_history_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_month_screen.dart';
import 'package:liniya_mobile/features/teacher/workplaces_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Репозиторий, имитирующий API-режим без эндпоинта курсов.
class _NoCoursesRepo extends MockEduRepository {
  @override
  Future<List<Course>> listMyCourses(
          {required int teacherId, required String token}) async =>
      throw ApiException.notAvailable('курсы');
}

Future<AppState> teacherState({MockEduRepository? repo}) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  return state;
}

Widget host(AppState s, Widget child) => MaterialApp(
    builder: (_, w) => L10n(strings: s.strings, child: w!), home: child);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  Future<void> bigScreen(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('«Где я работаю»: три центра, филиалы грузятся при раскрытии',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, WorkplacesScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Сино Академия'), findsOneWidget);
    expect(find.text('Умед Плюс'), findsOneWidget);
    expect(find.text('Ориён Лингва'), findsOneWidget);
    expect(find.textContaining('Текущий центр'), findsOneWidget);
    expect(find.text('Умед Плюс · Фирдавси'), findsNothing,
        reason: 'филиалы ленивые');

    await tester.tap(find.text('Умед Плюс'));
    await tester.pumpAndSettle();
    expect(find.text('Умед Плюс · Фирдавси'), findsOneWidget);
    expect(find.text('ул. Фирдавси, 21, Душанбе'), findsOneWidget);
  });

  testWidgets('«Группы»: выпадающий список центров, поиск по всем центрам',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, Scaffold(body: GroupsScreen(appState: state))));
    await tester.pumpAndSettle();

    // По умолчанию — текущий центр (Сино Академия): группы других центров не видны.
    expect(find.text('Python Junior A2'), findsOneWidget);
    expect(find.text('Робототехника Arduino'), findsNothing);

    Future<void> pick(String name) async {
      await tester.tap(find.byKey(const Key('groupsCenterFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    await pick('Все мои центры');
    expect(find.text('Все (7)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'kids');
    await tester.pumpAndSettle();
    expect(find.text('Python Kids'), findsOneWidget);
    expect(find.textContaining('Умед Плюс · '), findsOneWidget,
        reason: 'в режиме «все центры» на карточке виден центр');

    await tester.enterText(find.byType(TextField), '');
    await pick('Умед Плюс');
    expect(find.text('Все (2)'), findsOneWidget);
    expect(find.text('Python Junior A2'), findsNothing);
    expect(find.text('Робототехника Arduino'), findsOneWidget);
  });

  testWidgets('Зарплата: «Этот месяц» разделяет факт и оценку',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, SalaryMonthScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Начислено'), findsWidgets);
    expect(find.text('План (оценка)'), findsOneWidget);
    expect(find.text('Оценка, не гарантия'), findsOneWidget);
    expect(find.text('По центрам'), findsOneWidget);
    expect(find.text('Умед Плюс'), findsOneWidget);
  });

  testWidgets('Зарплата: «История» — месяцы и разбор по центрам',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, SalaryHistoryScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.byType(ChoiceChip), findsNWidgets(6));
    expect(find.text('Сино Академия'), findsWidgets);
    // раскрываем центр и проверяем курс и филиал
    await tester.tap(find.text('Сино Академия').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Python для подростков'), findsWidgets);
  });

  testWidgets('«История выплат»: статус месяца, выплаты, расшифровка по урокам',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    // L10n над MaterialApp: открытый экран лежит в оверлее навигатора.
    await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: SalaryHistoryScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('История выплат'), findsOneWidget);
    // Текущий месяц выбран по умолчанию, выплаты за него нет.
    expect(find.byKey(const Key('payoutState-awaiting')), findsOneWidget);
    expect(find.text('Ожидает выплаты'), findsOneWidget);

    // Два месяца назад засеяна выплата.
    final now = DateTime.now();
    final past = DateTime(now.year, now.month - 2, 1);
    final key = '${past.year}-${past.month.toString().padLeft(2, '0')}';
    final chips = find.byType(ChoiceChip);
    await tester.tap(chips.at(2));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('payoutCard-$key')), findsOneWidget);
    expect(find.textContaining('Наличные в центре'), findsOneWidget);

    await tester.tap(find.byKey(Key('lessonsBreakdown-$key')));
    await tester.pumpAndSettle();
    expect(find.text('Начисления за уроки'), findsOneWidget);
  });

  testWidgets('«История выплат»: фильтр центра меняет итоги и выплаты',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: SalaryHistoryScreen(appState: state)));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    final prev = DateTime(now.year, now.month - 1, 1);
    final key = '${prev.year}-${prev.month.toString().padLeft(2, '0')}';
    // Прошлый месяц — второй чип.
    await tester.tap(find.byType(ChoiceChip).at(1));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('payoutCard-$key')), findsOneWidget);
    expect(find.textContaining('•••• 4821'), findsOneWidget,
        reason: 'без фильтра видна выплата центра 2');

    Future<void> pick(String name) async {
      await tester.tap(find.byKey(const Key('historyCenterFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    await pick('Сино Академия');
    expect(find.textContaining('•••• 4821'), findsNothing,
        reason: 'выплата другого центра скрыта');
    await pick('Умед Плюс');
    expect(find.textContaining('•••• 4821'), findsOneWidget);
  });

  testWidgets('«Начисления за уроки»: нажатие открывает расчётный лист',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: SalaryAccrualsScreen(appState: state)));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Расчётный лист'), findsOneWidget);
  });

  testWidgets('Вкладка «Зарплата»: «Начисления за уроки» нет в ссылках',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, Scaffold(body: SalaryScreen(appState: state))));
    await tester.pumpAndSettle();
    expect(find.text('История выплат'), findsOneWidget);
    expect(find.text('Список с фильтрами и итогами'), findsNothing);
  });

  testWidgets('Зарплата: «Схема выплат» — центр из списка, ставки и переопределения',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, SalaryAgreementsScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Схема выплат'), findsOneWidget);
    // По умолчанию — текущий центр: чужие центры скрыты.
    expect(find.text('Умед Плюс'), findsNothing);
    await tester.tap(find.byKey(const Key('payCenterFilter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все мои центры').last);
    await tester.pumpAndSettle();

    expect(find.text('Английский язык: A1–A2'), findsOneWidget);
    expect(find.text('Математика 9 класс: уравнения'), findsOneWidget);
    expect(find.textContaining('Филиал Сино (82 мкр)'), findsOneWidget);
    expect(find.text('Фикс за занятие · 85 с.'), findsOneWidget);
  });

  testWidgets('«Схема выплат»: центр без схемы — «ещё не назначил», другой центр переключается',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, SalaryAgreementsScreen(appState: state)));
    await tester.pumpAndSettle();

    Future<void> pick(String name) async {
      await tester.tap(find.byKey(const Key('payCenterFilter')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    await pick('Умед Плюс');
    expect(find.text('Умед Плюс'), findsWidgets);
    expect(find.text('Математика 9 класс: уравнения'), findsNothing,
        reason: 'ставки центра 1 не показываются при выборе центра 2');
    expect(find.text('Робототехника: Arduino'), findsOneWidget);

    // Центр 4 (приглашение, членства нет) в списке не появляется.
    await tester.tap(find.byKey(const Key('payCenterFilter')));
    await tester.pumpAndSettle();
    expect(find.text('Лицей Инновация'), findsNothing);
  });

  testWidgets('Вкладка «Зарплата»: блока «Схемы расчёта» нет, «Схема выплат» есть',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, Scaffold(body: SalaryScreen(appState: state))));
    await tester.pumpAndSettle();

    expect(find.text('Схемы расчёта'), findsNothing);
    expect(find.text('Начисления за уроки'), findsNothing,
        reason: 'длинный список переехал в «История выплат → Расшифровка»');
    expect(find.text('Индивидуальные схемы расчёта ещё не настроены'), findsNothing);
    expect(find.text('Схема выплат'), findsOneWidget);
    expect(find.text('Мои договорённости'), findsNothing);
  });

  testWidgets('«Мои курсы»: список, бейдж передачи, каталог центра',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, MyCoursesScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Python: от переменных до функций'), findsOneWidget);
    expect(find.text('передан в центр Сино Академия'), findsOneWidget);
    expect(find.text('Автор: Бахтиёр Саидов'), findsWidgets);

    await tester.tap(find.text('В центре'));
    await tester.pumpAndSettle();
    expect(find.text('Основы программирования (методкурс центра)'),
        findsOneWidget);
    expect(find.text('Автор: Сино Академия'), findsWidgets);
  });

  testWidgets('«Мои курсы» в API-режиме без эндпоинта: «в разработке на сервере»',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState(repo: _NoCoursesRepo());
    await tester.pumpWidget(host(state, MyCoursesScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.textContaining('Функция в разработке на сервере'),
        findsOneWidget);
    expect(find.text('Создать курс'), findsNothing);
  });

  testWidgets('Карточка курса: передача в центр создаёт бейдж', (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    final course = (await state.listMyCourses()).firstWhere((c) => c.id == 101);
    await tester.pumpWidget(
        host(state, CourseDetailScreen(appState: state, course: course)));
    await tester.pumpAndSettle();

    expect(find.text('Конспект: циклы'), findsOneWidget);
    expect(find.textContaining('Переменные и типы'), findsOneWidget);

    await tester.tap(find.text('Передать в центр'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ориён Лингва'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('transfer-confirm-btn')));
    await tester.pumpAndSettle();

    expect(find.text('передан в центр Ориён Лингва'), findsOneWidget);
    final copies = await state.listCenterCourses(3);
    expect(copies.any((c) => c.sourceCourseId == 101), isTrue);
  });

  testWidgets('Конструктор теста: вопрос с автопроверкой сохраняется',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    final course = (await state.listMyCourses()).firstWhere((c) => c.id == 101);
    await tester.pumpWidget(
        host(state, QuizBuilderScreen(appState: state, course: course)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('quiz-title')), 'Мини-тест');
    await tester.tap(find.text('Добавить вопрос'));
    await tester.pumpAndSettle();
    expect(find.text('Развёрнутый ответ (вручную)'), findsNothing,
        reason: 'в авто-режиме эссе недоступно');
    await tester.tap(find.text('Верно / неверно'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Текст вопроса'), 'Земля круглая');
    await tester.tap(find.text('Верно').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить тест'));
    await tester.pumpAndSettle();

    final tests = (await state.listMyCourses()).firstWhere((c) => c.id == 101).tests;
    expect(tests.first.title, 'Мини-тест');
    expect(tests.first.questions.single.correctBool, true);
  });

  testWidgets('Очередь проверки: оценка убирает ответ из очереди',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, ReviewQueueScreen(appState: state)));
    await tester.pumpAndSettle();

    // Имена учеников встречаются и в очереди заданий, поэтому ответ ищем по ключу.
    expect(find.text('Алишер Рахимов'), findsWidgets);
    expect(find.text('Мадина Сафарова'), findsWidgets);
    // Очередь заданий выше и длинная: прокручиваем до раздела тестов.
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('grade-801-4-3')), 400,
        scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('grade-801-4-3')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('grade-801-4-3')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('grade-801-4-3')), findsNothing);
    expect(find.text('Мадина Сафарова'), findsWidgets);
  });

  testWidgets('Строки новых экранов переключаются на TJ и EN', (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    state.setLocale(AppLocale.tg);
    await tester.pumpWidget(host(state, WorkplacesScreen(appState: state)));
    await tester.pumpAndSettle();
    expect(find.text('Марказҳо ва нақшҳо'), findsOneWidget);
    state.setLocale(AppLocale.en);
    await tester.pumpWidget(host(state, WorkplacesScreen(appState: state)));
    await tester.pumpAndSettle();
    expect(find.text('Centers and roles'), findsOneWidget);
  });
}

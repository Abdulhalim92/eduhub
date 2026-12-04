import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/course_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/all_groups_screen.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/my_courses_screen.dart';
import 'package:liniya_mobile/features/teacher/quiz_builder_screen.dart';
import 'package:liniya_mobile/features/teacher/review_queue_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_agreements_screen.dart';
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

Widget host(AppState s, Widget child) =>
    MaterialApp(home: L10n(strings: s.strings, child: child));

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

  testWidgets('«Мои группы · все центры»: группировка и фильтр по центру',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, AllCentersGroupsScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Python Junior A2'), findsOneWidget);
    expect(find.text('English B1 вечерняя'), findsOneWidget);
    expect(find.text('Русский язык 5–6 класс'), findsOneWidget);
    expect(find.text('Групп: 17'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Умед Плюс'));
    await tester.pumpAndSettle();
    expect(find.text('Python Junior A2'), findsNothing);
    expect(find.text('English B1 вечерняя'), findsOneWidget);
    expect(find.text('Групп: 6'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ielts');
    await tester.pumpAndSettle();
    expect(find.text('Групп: 1'), findsOneWidget);
    expect(find.text('IELTS Starter'), findsOneWidget);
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

  testWidgets('Зарплата: «Мои договорённости» — ставки и переопределения',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(
        host(state, SalaryAgreementsScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Английский язык'), findsWidgets,
        reason: 'карточка есть в центрах 2 и 3');
    expect(find.text('Математика (подготовка к НЦТ)'), findsOneWidget);
    expect(find.textContaining('Филиал Сино (82 мкр)'), findsOneWidget);
    expect(find.text('Фикс за занятие · 85 с.'), findsOneWidget);
  });

  testWidgets('«Мои курсы»: список, бейдж передачи, каталог центра',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    await tester.pumpWidget(host(state, MyCoursesScreen(appState: state)));
    await tester.pumpAndSettle();

    expect(find.text('Python: основы для подростков'), findsOneWidget);
    expect(find.text('передан в центр Сино Академия'), findsOneWidget);
    expect(find.text('Автор: Бахтиёр Саидов'), findsWidgets);

    await tester.tap(find.text('В центре'));
    await tester.pumpAndSettle();
    expect(find.text('Основы программирования (методкурс центра)'),
        findsOneWidget);
    expect(find.text('Автор: Методический отдел'), findsOneWidget);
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
    final course = (await state.listMyCourses()).firstWhere((c) => c.id == 1);
    await tester.pumpWidget(
        host(state, CourseDetailScreen(appState: state, course: course)));
    await tester.pumpAndSettle();

    expect(find.text('Конспект: циклы'), findsOneWidget);
    expect(find.text('Основы Python: переменные и циклы'), findsOneWidget);

    await tester.tap(find.text('Передать в центр'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ориён Лингва'));
    await tester.pumpAndSettle();

    expect(find.text('передан в центр Ориён Лингва'), findsOneWidget);
    final copies = await state.listCenterCourses(3);
    expect(copies.single.sourceCourseId, 1);
  });

  testWidgets('Конструктор теста: вопрос с автопроверкой сохраняется',
      (tester) async {
    await bigScreen(tester);
    final state = await teacherState();
    final course = (await state.listMyCourses()).firstWhere((c) => c.id == 1);
    await tester.pumpWidget(
        host(state, QuizBuilderScreen(appState: state, course: course)));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Название теста'), 'Мини-тест');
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

    final tests = (await state.listMyCourses()).firstWhere((c) => c.id == 1).tests;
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
    expect(find.text('Ман дар куҷо кор мекунам'), findsOneWidget);
    state.setLocale(AppLocale.en);
    await tester.pumpWidget(host(state, WorkplacesScreen(appState: state)));
    await tester.pumpAndSettle();
    expect(find.text('Where I work'), findsOneWidget);
  });
}

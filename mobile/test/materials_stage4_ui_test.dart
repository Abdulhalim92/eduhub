import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/app/design/design.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/course_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/course_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/course_library_card.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Этап 4: вкладка «Материалы» кабинета преподавателя (мятная шапка, вкладки,
/// карточки курсов с обложками, каталог, карточка курса, формы).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  const membership = Membership(
    tenantId: 1,
    tenantName: 'Сино Академия',
    role: 'teacher',
    branchId: 11,
  );

  Future<AppState> teacherState() async {
    final state = AppState();
    await state.verifyOtp(
        MockEduRepository.demoPhone, MockEduRepository.demoOtp);
    await state.selectMembership(membership);
    return state;
  }

  Widget host(AppState state, Widget child) => MaterialApp(
        builder: (_, w) => L10n(strings: state.strings, child: w!),
        home: child,
      );

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> openMaterialsTab(WidgetTester tester, AppState state) async {
    await tester.pumpWidget(LiniyaApp(appState: state));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
      of: find.byType(NavigationBar),
      matching: find.text('Материалы'),
    ));
    await tester.pumpAndSettle();
  }

  /// Прокручивает к виджету и нажимает его.
  Future<void> tapVisible(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// Нижнее меню на экране и принимает нажатия (не закрыто другим экраном).
  void expectMenuVisible(WidgetTester tester) {
    final bar = find.byType(NavigationBar);
    expect(bar, findsOneWidget);
    expect(bar.hitTestable(), findsOneWidget,
        reason: 'нижнее меню должно быть видно и доступно');
  }

  group('вкладка «Материалы»', () {
    testWidgets('мятная шапка, три вкладки, чипы типов и кнопка «+ Материал»',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);

      expect(find.byType(MaterialsScreen), findsOneWidget);
      expect(find.byType(LiniyaMintHeader), findsOneWidget);
      expect(find.byType(LiniyaGridBackdrop), findsOneWidget);
      expect(find.byType(LiniyaSegmentTabs), findsOneWidget);
      for (final k in ['groups', 'mine', 'catalog']) {
        expect(find.byKey(Key('materials-tab-$k')), findsOneWidget);
      }
      // «Занятия»: выбор группы, поиск, фильтры, 5 чипов типов.
      expect(find.byKey(const Key('materials-group-dropdown')), findsOneWidget);
      expect(find.byKey(const Key('materials-search-toggle')), findsOneWidget);
      expect(find.byKey(const Key('materials-filters-btn')), findsOneWidget);
      for (final k in ['all', 'material', 'assignment', 'quiz', 'video']) {
        expect(find.byKey(ValueKey('section-$k')), findsOneWidget,
            reason: 'чип типа $k');
      }
      expect(find.byKey(const Key('materials-add-material')), findsOneWidget);
      expectMenuVisible(tester);
    });

    testWidgets('чип «Видео» оставляет только видеоматериалы', (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);

      await tapVisible(tester, find.byKey(const ValueKey('section-video')));
      expect(find.textContaining('Видео: '), findsWidgets);
      expect(find.textContaining('Учебник: '), findsNothing);

      await tapVisible(tester, find.byKey(const ValueKey('section-all')));
      expect(find.byKey(const Key('materials-filters-count')), findsNothing);
    });

    testWidgets('«Фильтры» — экран со «Сбросить» и «Показать»; меню остаётся',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);

      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filters-show')), findsOneWidget);
      expect(find.byKey(const Key('filters-reset')), findsOneWidget);
      expect(find.byKey(const Key('filter-title')), findsOneWidget);
      expectMenuVisible(tester);

      // Выбор не применяется, пока не нажато «Показать».
      await tester.tap(find.byKey(const ValueKey('status-draft')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('materials-filters-count')), findsNothing);

      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('status-draft')));
      await tester.tap(find.byKey(const Key('filters-reset')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('materials-filters-count')), findsNothing,
          reason: '«Сбросить» очистил статус');
    });
  });

  group('«Мои курсы» и «Каталог центра»', () {
    testWidgets('карточка курса: обложка 84×84, значок группы, «Создать курс»',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);
      await tester.tap(find.byKey(const Key('materials-tab-mine')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('materials-add-course')), findsOneWidget);
      expect(find.byKey(const Key('materials-add-material')), findsNothing);
      final card = find.byKey(const ValueKey('course-card-101'));
      expect(card, findsOneWidget);
      final cover =
          find.descendant(of: card, matching: find.byType(CourseCover));
      expect(cover, findsOneWidget);
      expect(tester.getSize(cover), const Size(84, 84));
      expect(
          tester.widget<CourseCover>(cover).asset,
          courseCoverPath(
              (await state.listMyCourses()).firstWhere((c) => c.id == 101)));
      expect(
        find.descendant(
            of: card,
            matching: find.byKey(const Key('course-group-badge-101'))),
        findsOneWidget,
        reason: 'курс 101 привязан к группе «Python Junior A2»',
      );
      expect(find.text('группа: Python Junior A2'), findsWidgets);
      expect(find.byKey(const ValueKey('course-fav-101')), findsOneWidget);
      expectMenuVisible(tester);
    });

    testWidgets('каталог: только разрешённые курсы, плашка «только просмотр»',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);
      await tester.tap(find.byKey(const Key('materials-tab-catalog')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('catalog-readonly-note')), findsOneWidget);
      final center = await state.listCenterCourses(1);
      final allowed = center.where((c) => c.allowed && !c.isMineInCenter);
      final hidden = center.where((c) => !c.allowed || c.isMineInCenter);
      expect(allowed, isNotEmpty);
      expect(hidden.any((c) => !c.allowed), isTrue,
          reason: 'в данных есть неразрешённый курс центра');
      for (final c in allowed) {
        expect(find.byKey(ValueKey('course-card-${c.id}')), findsOneWidget);
        expect(find.byKey(Key('course-allowed-${c.id}')), findsOneWidget,
            reason: 'бейдж «разрешено вам»');
      }
      for (final c in hidden) {
        expect(find.byKey(ValueKey('course-card-${c.id}')), findsNothing,
            reason: 'курс ${c.id} не должен показываться');
      }
      expect(find.byKey(const Key('materials-add-course')), findsNothing);
      expect(find.text('разрешено вам'), findsWidgets);
    });

    testWidgets(
        'цепочка Материалы → курс → привязка: меню видно на каждом экране',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);
      expectMenuVisible(tester);

      await tester.tap(find.byKey(const Key('materials-tab-mine')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('course-card-101')));
      await tester.pumpAndSettle();
      expect(find.byType(CourseDetailScreen), findsOneWidget);
      expect(find.byKey(const Key('courseDetailCover')), findsOneWidget);
      expect(find.byType(LiniyaMintHeader), findsOneWidget);
      expectMenuVisible(tester);

      await tester.tap(find.byKey(const Key('course-attach-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('att-go')), findsOneWidget);
      expect(find.text('Привязать к группе'), findsOneWidget);
      expect(
        find.textContaining('Запись попадёт в журнал аудита'),
        findsOneWidget,
        reason: 'предупреждение о видимости и аудите',
      );
      expectMenuVisible(tester);

      // Назад: привязка → курс → список.
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();
      expect(find.byType(CourseDetailScreen), findsOneWidget);
      expectMenuVisible(tester);
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();
      expect(find.byType(CourseDetailScreen), findsNothing);
      expect(find.byKey(const Key('materials-add-course')), findsOneWidget);
    });

    testWidgets('передача в центр и новый раздел — экраны внутри вкладки',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);
      await tester.tap(find.byKey(const Key('materials-tab-mine')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('course-card-101')));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(const Key('course-transfer-btn')));
      expect(find.text('Что произойдёт'), findsOneWidget);
      expect(find.byKey(const Key('transfer-confirm-btn')), findsOneWidget);
      expectMenuVisible(tester);
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(const Key('add-section-btn')));
      expect(find.byKey(const Key('as-title')), findsOneWidget);
      expect(find.byKey(const Key('as-lesson')), findsOneWidget);
      expectMenuVisible(tester);
    });

    testWidgets('«Создать курс» открывает экран «Новый курс» и создаёт курс',
        (tester) async {
      phone(tester);
      final state = await teacherState();
      await openMaterialsTab(tester, state);
      await tester.tap(find.byKey(const Key('materials-tab-mine')));
      await tester.pumpAndSettle();
      final before = (await state.listMyCourses()).length;

      await tester.tap(find.byKey(const Key('materials-add-course')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cc-save')), findsOneWidget);
      expectMenuVisible(tester);
      await tester.enterText(
          find.byKey(const Key('cc-title')), 'Курс из теста');
      await tester.enterText(find.byKey(const Key('cc-subject')), 'Физика');
      await tester.tap(find.byKey(const ValueKey('cc-level-intermediate')));
      await tester.tap(find.byKey(const Key('cc-save')));
      await tester.pumpAndSettle();

      expect((await state.listMyCourses()).length, before + 1);
      expect(find.byType(CourseDetailScreen), findsOneWidget,
          reason: 'после создания открывается карточка курса');
    });
  });

  group('карточка материала', () {
    testWidgets('«Кто открыл» и «Напомнить не открывшим» (демо, без отправки)',
        (tester) async {
      phone(tester);
      tester.view.physicalSize = const Size(390, 2400);
      final state = await teacherState();
      await openMaterialsTab(tester, state);

      // Открываем материалы по очереди, пока не найдётся тот, что открыли не все.
      var found = false;
      for (final title in [
        'Конспект: переменные',
        'Видео: первая программа',
        'Конспект: циклы',
        'Презентация: циклы',
      ]) {
        final tile = find.text(title);
        if (tile.evaluate().isEmpty) continue;
        await tapVisible(tester, tile.first);
        if (find.byKey(const Key('remind-unopened')).evaluate().isNotEmpty) {
          found = true;
          break;
        }
        await tester.tap(find.byKey(const Key('headerBack')));
        await tester.pumpAndSettle();
      }
      expect(found, isTrue, reason: 'есть материал с не открывшими');
      expect(find.text('Кто открыл'), findsOneWidget);
      expect(find.byType(LiniyaMintHeader), findsOneWidget);
      expectMenuVisible(tester);

      await tester.ensureVisible(find.byKey(const Key('remind-unopened')));
      await tester.tap(find.byKey(const Key('remind-unopened')));
      await tester.pump();
      expect(find.textContaining('отправка не выполняется'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LiniyaButton>(find.byKey(const Key('remind-unopened')))
            .onPressed,
        isNull,
        reason: 'повторное нажатие заблокировано',
      );
    });
  });

  group('конструктор теста и новый материал', () {
    testWidgets('«Новый материал»: 9 типов чипами, меню видно', (tester) async {
      phone(tester);
      final state = await teacherState();
      final course =
          (await state.listMyCourses()).firstWhere((c) => c.id == 101);
      await tester.pumpWidget(
          host(state, CourseDetailScreen(appState: state, course: course)));
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byKey(const Key('add-lesson-item-101-1')));
      expect(find.text('Новый материал'), findsOneWidget);
      for (final t in MaterialUiType.values) {
        expect(find.byKey(ValueKey('am-type-${t.name}')), findsOneWidget);
      }
      expect(find.byKey(const Key('am-save')), findsOneWidget);
    });

    testWidgets('конструктор теста: «Автопроверка» и «Балл идёт в журнал»',
        (tester) async {
      phone(tester);
      tester.view.physicalSize = const Size(390, 4000);
      final state = await teacherState();
      final course =
          (await state.listMyCourses()).firstWhere((c) => c.id == 101);
      await tester.pumpWidget(
          host(state, CourseDetailScreen(appState: state, course: course)));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('add-course-test-btn')));

      expect(find.text('Автопроверка'), findsOneWidget);
      expect(find.text('Балл идёт в журнал'), findsOneWidget);
      expect(find.byKey(const Key('quiz-add-question')), findsOneWidget);
      expect(find.byKey(const Key('quiz-save')), findsOneWidget);
    });
  });
}

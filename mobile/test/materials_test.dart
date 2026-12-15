import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/app.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/materials/content_logic.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/assignment_detail_screen.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/features/teacher/review_queue_screen.dart';
import 'package:liniya_mobile/features/teacher/student_preview_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 11, 20, 12);

ContentItem item(int id,
        {PublishStatus st = PublishStatus.published,
        DateTime? openAt,
        int order = 0,
        ContentKind kind = ContentKind.material}) =>
    ContentItem(
        id: id,
        topicId: 1,
        kind: kind,
        title: 'Item $id',
        status: st,
        openAt: openAt,
        order: order,
        url: 'x');

class _NoMaterialsRepo extends MockEduRepository {
  @override
  Future<ContentPage> listContentPage(
          {required int centerId,
          required ContentQuery query,
          int page = 1,
          int pageSize = 10,
          required String token}) async =>
      throw ApiException.notAvailable('материалы');
}

void main() {
  group('видимость, открытие и последовательность', () {
    test('черновик и архив не видны; дата открытия в будущем скрывает', () {
      expect(isVisibleToStudents(item(1), _now), true);
      expect(
          isVisibleToStudents(item(2, st: PublishStatus.draft), _now), false);
      expect(isVisibleToStudents(item(3, st: PublishStatus.archived), _now),
          false);
      expect(
          isVisibleToStudents(
              item(4, openAt: _now.add(const Duration(days: 1))), _now),
          false);
      expect(
          isVisibleToStudents(
              item(5, openAt: _now.subtract(const Duration(minutes: 1))), _now),
          true);
      expect(isVisibleToStudents(item(6, openAt: _now), _now), true,
          reason: 'ровно в момент открытия уже видно');
    });

    test('последовательное открытие: следующий закрыт до сдачи предыдущего',
        () {
      final topic = Topic(
        id: 1,
        groupId: 10,
        groupName: 'g',
        courseName: 'c',
        title: 't',
        sequentialUnlock: true,
        items: [
          item(1, order: 1),
          item(2, order: 2),
          item(3, order: 3),
          item(4, order: 4, st: PublishStatus.draft),
        ],
      );
      var v = studentView(topic, _now);
      expect(v.map((e) => e.item.id), [1, 2, 3], reason: 'черновик скрыт');
      expect(v.map((e) => e.locked), [false, true, true]);
      v = studentView(topic, _now, submittedIds: {1});
      expect(v.map((e) => e.locked), [false, false, true]);
      v = studentView(topic, _now, submittedIds: {2});
      expect(v.map((e) => e.locked), [false, true, true],
          reason: 'нельзя перепрыгнуть: 1 не сдан');
      v = studentView(topic.copyWith(sequentialUnlock: false), _now);
      expect(v.every((e) => !e.locked), true);
    });
  });

  group('счётчики прогресса', () {
    test('инварианты и «не сдали»', () {
      final p = ItemProgress(total: 10, opened: 8, submitted: 5, graded: 3);
      expect(p.notSubmitted, 5);
      expect(p.toReview, 2);
      final bad = ItemProgress(total: 4, opened: 2, submitted: 9, graded: 12);
      expect(bad.submitted, 4);
      expect(bad.opened, 4, reason: 'сдать нельзя, не открыв');
      expect(bad.graded, 4);
      expect(ItemProgress(total: 0).notSubmitted, 0);
    });
  });

  group('MockEduRepository: материалы', () {
    late MockEduRepository repo;
    setUp(() => repo = MockEduRepository());

    test('страницы режимов, поиск и фильтры; итог по всему набору', () async {
      final all = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          pageSize: 1000,
          token: 't');
      expect(all.total, greaterThan(10));
      final p1 = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          token: 't');
      final p2 = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          page: 2,
          token: 't');
      expect(p1.entries.length, 10);
      expect(p1.total, p2.total);
      expect(
          p1.entries
              .map((e) => e.item.id)
              .toSet()
              .intersection(p2.entries.map((e) => e.item.id).toSet()),
          isEmpty);
      expect(p1.progress.length, 10, reason: 'прогресс приходит со страницей');

      final quizzes = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(kind: ContentKind.quiz),
          token: 't');
      expect(
          quizzes.entries.every((e) => e.item.kind == ContentKind.quiz), true);
      final drafts = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(status: PublishStatus.draft),
          token: 't');
      expect(drafts.entries.every((e) => e.item.status == PublishStatus.draft),
          true);
      final found = await repo.listContentPage(
          centerId: 1, query: const ContentQuery(search: 'ЦИКЛЫ'), token: 't');
      expect(found.total, greaterThan(0));
      final g11 = await repo.listContentPage(
          centerId: 1, query: const ContentQuery(groupId: 11), token: 't');
      expect(g11.entries.every((e) => e.topic.groupId == 11), true);
    });

    test('по урокам: занятия по убыванию даты, свободные темы в конце',
        () async {
      final r = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.byLesson),
          pageSize: 1000,
          token: 't');
      final dates = r.entries.map((e) => e.topic.lessonDate).toList();
      final firstFree = dates.indexWhere((d) => d == null);
      expect(firstFree, greaterThan(0));
      expect(dates.sublist(firstFree).every((d) => d == null), true);
      final linked = dates.sublist(0, firstFree).cast<String>();
      final sorted = [...linked]..sort((a, b) => b.compareTo(a));
      expect(linked, sorted);
    });

    test('дублирование: черновик в той же теме, без даты открытия', () async {
      final src = (await repo.listContentPage(
              centerId: 1,
              query: const ContentQuery(kind: ContentKind.assignment),
              token: 't'))
          .entries
          .firstWhere((e) => e.item.status == PublishStatus.published);
      final c = await repo.duplicateContentItem(
          centerId: 1, itemId: src.item.id, copySuffix: '(копия)', token: 't');
      expect(c.id, isNot(src.item.id));
      expect(c.topicId, src.item.topicId);
      expect(c.status, PublishStatus.draft);
      expect(c.openAt, isNull);
      expect(c.title, '${src.item.title} (копия)');
      expect(c.maxPoints, src.item.maxPoints);
    });

    test(
        'копирование темы в группу: новые id, черновики, без привязки к занятию',
        () async {
      final topics =
          await repo.listTopics(centerId: 1, groupId: 10, token: 't');
      final src = topics.firstWhere((t) => t.lessonId != null);
      final copy = await repo.copyTopicToGroup(
          centerId: 1, topicId: src.id, targetGroupId: 11, token: 't');
      expect(copy.groupId, 11);
      expect(copy.groupName, 'Алгебра 9-класс Профи');
      expect(copy.id, isNot(src.id));
      expect(copy.items.length, src.items.length);
      expect(copy.lessonId, isNull);
      expect(copy.lessonDate, isNull);
      expect(copy.items.every((i) => i.status == PublishStatus.draft), true);
      expect(copy.items.every((i) => i.topicId == copy.id), true);
      expect(
          {...copy.items.map((i) => i.id)}
              .intersection({...src.items.map((i) => i.id)}),
          isEmpty);
      // Тест остаётся ссылкой на тот же тест курса.
      final srcQuiz = src.items.firstWhere((i) => i.kind == ContentKind.quiz);
      final copyQuiz = copy.items.firstWhere((i) => i.kind == ContentKind.quiz);
      expect(copyQuiz.quizId, srcQuiz.quizId);
      // Источник не изменился.
      final again =
          (await repo.listTopics(centerId: 1, groupId: 10, token: 't'))
              .firstWhere((t) => t.id == src.id);
      expect(again.items.length, src.items.length);
      await expectLater(
          repo.copyTopicToGroup(
              centerId: 1, topicId: src.id, targetGroupId: 999, token: 't'),
          throwsA(isA<ApiException>()));
    });

    test('публикация с датой открытия: ученик увидит только после неё',
        () async {
      final topics =
          await repo.listTopics(centerId: 1, groupId: 10, token: 't');
      final draft = topics
          .expand((t) => t.items)
          .firstWhere((i) => i.status == PublishStatus.draft);
      final future = DateTime.now().add(const Duration(days: 3));
      final u = await repo.setContentStatus(
          centerId: 1,
          itemId: draft.id,
          status: PublishStatus.published,
          openAt: future,
          token: 't');
      expect(isVisibleToStudents(u, DateTime.now()), false);
      expect(
          isVisibleToStudents(u, future.add(const Duration(minutes: 1))), true);
      final page = await repo.listContentPage(
          centerId: 1,
          query: const ContentQuery(view: ContentView.all),
          pageSize: 1000,
          token: 't');
      expect(page.progress[u.id]!.opened, 0,
          reason: 'до открытия счётчики нулевые');
    });

    test('задание: проверка целыми баллами, очередь и счётчики', () async {
      final pendingBefore =
          await repo.listPendingAssignmentReviews(centerId: 1, token: 't');
      expect(pendingBefore, isNotEmpty);
      final asg = pendingBefore.first.item;
      final mine = pendingBefore.where((r) => r.item.id == asg.id).toList();
      final sub = mine.first.submission;
      await expectLater(
          repo.gradeAssignmentSubmission(
              centerId: 1, submissionId: sub.id, points: 11, token: 't'),
          throwsA(isA<ApiException>()));
      await expectLater(
          repo.gradeAssignmentSubmission(
              centerId: 1, submissionId: sub.id, points: -1, token: 't'),
          throwsA(isA<ApiException>()));
      final g = await repo.gradeAssignmentSubmission(
          centerId: 1,
          submissionId: sub.id,
          points: 8,
          comment: ' хорошо ',
          token: 't');
      expect(g.points, 8);
      expect(g.comment, 'хорошо');
      expect(g.isGraded, true);
      final after =
          await repo.listPendingAssignmentReviews(centerId: 1, token: 't');
      expect(after.length, pendingBefore.length - 1);
      final prog = (await repo.listContentPage(
              centerId: 1,
              query: const ContentQuery(view: ContentView.all),
              pageSize: 1000,
              token: 't'))
          .progress[asg.id]!;
      expect(prog.graded, lessThanOrEqualTo(prog.submitted));
      expect(prog.toReview, mine.length - 1);
    });

    test('валидация: название, ссылка, баллы, тест', () async {
      final topic = (await repo.listTopics(centerId: 1, token: 't')).first;
      Future<void> bad(ContentItem i) => expectLater(
          repo.saveContentItem(centerId: 1, item: i, token: 't'),
          throwsA(isA<ApiException>()));
      await bad(ContentItem(
          id: 0,
          topicId: topic.id,
          kind: ContentKind.material,
          title: 'ab',
          url: 'x'));
      await bad(ContentItem(
          id: 0, topicId: topic.id, kind: ContentKind.material, title: 'Файл'));
      await bad(ContentItem(
          id: 0,
          topicId: topic.id,
          kind: ContentKind.assignment,
          title: 'Задание',
          text: 'x',
          maxPoints: 0));
      await bad(ContentItem(
          id: 0, topicId: topic.id, kind: ContentKind.quiz, title: 'Тест'));
      final ok = await repo.saveContentItem(
          centerId: 1,
          item: ContentItem(
              id: 0,
              topicId: topic.id,
              kind: ContentKind.assignment,
              title: 'Новое задание',
              text: 'Решить',
              maxPoints: 5),
          token: 't');
      expect(ok.id, greaterThan(0));
      expect(ok.status, PublishStatus.draft);
    });
  });

  group('экраны (mock)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      AppPreferences.sessionStoreFactory = MemorySessionStore.new;
    });

    Future<AppState> teacher([MockEduRepository? repo]) async {
      final state = AppState(initialRepository: repo);
      await state.verifyOtp(
          MockEduRepository.demoPhone, MockEduRepository.demoOtp);
      await state.selectMembership(const Membership(
          tenantId: 1,
          tenantName: 'Сино Академия',
          role: 'teacher',
          branchId: 11));
      return state;
    }

    Widget host(AppState s, Widget child) => MaterialApp(
        builder: (_, w) => L10n(strings: s.strings, child: w!), home: child);

    void big(WidgetTester tester) {
      tester.view.physicalSize = const Size(700, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    testWidgets('вкладка «Материалы»: режимы, поиск, фильтр по типу, сброс',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();

      expect(find.textContaining('Python Junior A2'), findsWidgets,
          reason: 'контекст группы в селекторе и темах');

      // Переключаем на «Все группы» и плоский список «Списком» — появляется пагинатор.
      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-opt-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('view-all')));
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paginatorCaption')), findsOneWidget,
          reason: 'постраничная подпись «1–10 из N»');

      // Переключаем группировку на «По урокам» через шторку «Фильтры».
      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('view-byLesson')));
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('topic-card-')),
        findsWidgets,
      );

      // Возвращаем списком «Списком» и проверяем «Тесты» (автовыбор первой группы).
      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('view-all')));
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('section-quiz')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-pick-prompt')), findsNothing);
      expect(find.text('Сбросить фильтры'), findsOneWidget);

      await tester.tap(find.text('Сбросить фильтры'));
      await tester.pumpAndSettle();
      expect(find.text('Сбросить фильтры'), findsNothing);

      await tester.tap(find.byKey(const Key('materials-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('materials-search-field')), 'ничего-такого-нет');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Здесь пока пусто'), findsOneWidget);
    });

    testWidgets('создание задания и проверка сдачи на экране', (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();

      final topicCard = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('topic-toggle-'),
      );
      final topicKey =
          (tester.widget(topicCard.first).key! as ValueKey<String>).value;
      final topicId = int.parse(topicKey.replaceFirst('topic-toggle-', ''));

      await tester.tap(find.byKey(ValueKey('topic-menu-$topicId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('topic-menu-add-$topicId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('am-type-homework')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('am-save')));
      await tester.pumpAndSettle();
      expect(find.text('Укажите название'), findsOneWidget,
          reason: 'пустая форма не сохраняется');

      await tester.enterText(
          find.byKey(const Key('am-title')), 'Практика: сортировка');
      await tester.enterText(
          find.byKey(const Key('am-text')), 'Отсортируйте список пузырьком.');
      await tester.tap(find.byKey(const Key('am-save')));
      await tester.pumpAndSettle();

      expect(find.text('Практика: сортировка'), findsOneWidget);

      // Проверка существующего задания: открываем карточку со сдачами.
      final repo = state.materials;
      final pending = await repo.pendingAssignmentReviews();
      expect(pending, isNotEmpty);
      final it = pending.first;
      final page = await repo.page(const ContentQuery(view: ContentView.all),
          pageSize: 1000);
      final entry = page.entries.firstWhere((e) => e.item.id == it.item.id);
      await tester.pumpWidget(host(
          state,
          AssignmentDetailScreen(
              appState: state,
              item: entry.item,
              topic: entry.topic,
              progress: page.progress[entry.item.id]!)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('submission-${it.submission.id}')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '999');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(find.text('0–${it.item.maxPoints}'), findsOneWidget,
          reason: 'вне диапазона');
      await tester.enterText(
          find.byType(TextField).first, '${it.item.maxPoints}');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      final after = await repo.pendingAssignmentReviews();
      expect(after.any((r) => r.submission.id == it.submission.id), false);
    });

    testWidgets('очередь проверки показывает сдачи заданий', (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, ReviewQueueScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.text('Задания'), findsOneWidget);
      expect(find.byType(Card), findsWidgets);
    });

    testWidgets('«Как увидит ученик»: скрытое не показано, цепочка открывается',
        (tester) async {
      big(tester);
      final topic = Topic(
        id: 1,
        groupId: 10,
        groupName: 'Группа',
        courseName: 'Курс',
        title: 'Тема',
        sequentialUnlock: true,
        items: [
          item(1, order: 1),
          item(2, order: 2),
          item(3, order: 3, st: PublishStatus.draft),
        ],
      );
      final state = await teacher();
      await tester.pumpWidget(host(state, StudentPreviewScreen(topic: topic)));
      await tester.pumpAndSettle();
      expect(find.text('Item 3'), findsNothing);
      expect(find.text('Скрыто от учеников: 1'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('preview-1')));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.lock_outline), findsNothing);
    });

    testWidgets('API без эндпоинта: понятное состояние, без падения',
        (tester) async {
      big(tester);
      final state = await teacher(_NoMaterialsRepo());
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.text('Материалы'), findsWidgets);
      expect(find.text(state.strings.featureNotAvailable), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'оболочка преподавателя: «Материалы» вместо «Тесты», меню видно внутри вкладки',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(LiniyaApp(appState: state));
      await tester.pumpAndSettle();

      expect(
          find.descendant(
              of: find.byType(NavigationBar), matching: find.text('Материалы')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(NavigationBar), matching: find.text('Тесты')),
          findsNothing);

      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Группы')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Python Junior A2').first);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget,
          reason: 'детали группы открылись внутри вкладки');

      // Переключение вкладок не теряет историю «Группы».
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Материалы')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('materials-group-dropdown')), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Группы')));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byKey(const Key('materials-group-dropdown')), findsNothing);
    });

    testWidgets(
        'разделы ДЗ и Тесты: автовыбор группы, изоляция и создание в выбранной группе',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();

      // 1. В разделе ДЗ без выбранной группы автоматически подставляется первая активная группа.
      await tester.tap(find.byKey(const ValueKey('section-assignment')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-pick-prompt')), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('materials-group-dropdown')),
          matching: find.text('Python Junior A2'),
        ),
        findsOneWidget,
      );

      // Показываются только темы и задания выбранной группы (нет чужих групп).
      expect(find.textContaining('Циклы for и while'), findsWidgets);
      expect(find.text('Квадратные уравнения'), findsNothing);

      // Добавление через меню темы привязано к этой группе.
      final topicCard = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('topic-toggle-'),
      );
      final topicKey =
          (tester.widget(topicCard.first).key! as ValueKey<String>).value;
      final topicId = int.parse(topicKey.replaceFirst('topic-toggle-', ''));
      await tester.tap(find.byKey(ValueKey('topic-menu-$topicId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('topic-menu-add-$topicId')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('am-type-homework')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Python Junior A2'), findsWidgets);
      // Форма — экран вкладки: закрываем кнопкой «назад» в шапке.
      await tester.tap(find.byKey(const Key('headerBack')));
      await tester.pumpAndSettle();

      // 2. В разделе Тесты переключаем на группу 11 (Алгебра 9-класс Профи) через dropdown: тесты группы 10 не видны.
      await tester.tap(find.byKey(const ValueKey('section-quiz')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('group-opt-11')));
      await tester.pumpAndSettle();
      expect(find.text('Python: переменные, циклы и функции'), findsNothing);
      expect(find.text('Математика: уравнения и функции'), findsWidgets);

      // Нажатие на тест открывает ItemDetailScreen с привязкой к группе.
      await tester.tap(find.text('Математика: уравнения и функции').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('group-quiz-settings-btn')), findsOneWidget);
      expect(
        find.textContaining('Алгебра 9-класс Профи'),
        findsWidgets,
      );
    });
  });

  group('MockEduRepository: изоляция тестов по группе ученика', () {
    test('listMyTests не отдаёт ученику тесты других групп', () async {
      final repo = MockEduRepository();
      final studentTests = await repo.listMyTests(centerId: 1, token: 't');
      expect(studentTests, isNotEmpty);
      expect(
        studentTests.every((t) => t.groupId == null || t.groupId == 10),
        isTrue,
        reason: 'ученик группы 10 не должен видеть тесты группы 11 и других групп',
      );
      expect(
        studentTests.any((t) => t.title.contains('Дискриминант')),
        isFalse,
      );
    });
  });
}

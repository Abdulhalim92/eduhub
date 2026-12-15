import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/app/design/paginator.dart';
import 'package:liniya_mobile/core/salary/accrual_query.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/material_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/materials_item_tile.dart';
import 'package:liniya_mobile/features/teacher/materials_screen.dart';
import 'package:liniya_mobile/features/teacher/salary_accruals_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('pageWindow и вспомогательные функции', () {
    test('число страниц: ceil(total / pageSize), 0 для пустого набора', () {
      expect(pageCount(0, 10), 0);
      expect(pageCount(1, 10), 1);
      expect(pageCount(10, 10), 1);
      expect(pageCount(11, 10), 2);
      expect(pageCount(87, 10), 9);
      expect(pageCount(5, 0), 0);
    });

    test('границы страницы и диапазон «a–b из N»', () {
      expect(clampPage(0, 5), 1);
      expect(clampPage(9, 5), 5);
      expect(clampPage(3, 0), 1);
      expect(pageSpan(1, 87, 10), (from: 1, to: 10));
      expect(pageSpan(9, 87, 10), (from: 81, to: 87));
      expect(pageSpan(1, 0, 10), (from: 0, to: 0));
    });

    test('пустой набор и одна страница', () {
      expect(pageWindow(1, 0), isEmpty);
      expect(pageWindow(1, 1), [1]);
    });

    test('две страницы и умещающийся набор — без многоточий', () {
      expect(pageWindow(1, 2), [1, 2]);
      expect(pageWindow(2, 7), [1, 2, 3, 4, 5, 6, 7]);
    });

    test('много страниц: начало, середина, конец', () {
      expect(pageWindow(1, 12), [1, 2, 3, 4, 5, null, 12]);
      expect(pageWindow(4, 12), [1, 2, 3, 4, 5, null, 12]);
      expect(pageWindow(5, 12), [1, null, 4, 5, 6, null, 12]);
      expect(pageWindow(6, 12), [1, null, 5, 6, 7, null, 12]);
      expect(pageWindow(8, 12), [1, null, 7, 8, 9, null, 12]);
      expect(pageWindow(9, 12), [1, null, 8, 9, 10, 11, 12]);
      expect(pageWindow(12, 12), [1, null, 8, 9, 10, 11, 12]);
    });

    test('номер вне диапазона зажимается; узкое окно из 5', () {
      expect(pageWindow(99, 12), pageWindow(12, 12));
      expect(pageWindow(-3, 12), pageWindow(1, 12));
      expect(pageWindow(1, 12, slots: 5), [1, 2, 3, null, 12]);
      expect(pageWindow(6, 12, slots: 5), [1, null, 6, null, 12]);
      expect(pageWindow(12, 12, slots: 5), [1, null, 10, 11, 12]);
    });

    test('окно всегда в пределах slots, первая и последняя видны', () {
      for (final slots in [5, 7]) {
        for (var n = 1; n <= 40; n++) {
          for (var c = 1; c <= n; c++) {
            final w = pageWindow(c, n, slots: slots);
            expect(w.length, lessThanOrEqualTo(slots), reason: '$c/$n');
            expect(w.first, 1);
            expect(w.last, n);
            expect(w.contains(c), true, reason: 'текущая видна $c/$n');
          }
        }
      }
    });
  });

  group('Paginator (виджет)', () {
    Widget host(Widget child, {double width = 390}) => MaterialApp(
          builder: (_, w) => L10n(strings: AppStrings(AppLocale.ru), child: w!),
          home: Scaffold(
              body: Center(child: SizedBox(width: width, child: child))),
        );

    testWidgets('подпись, текущая страница, переход по номеру и «вперёд»',
        (tester) async {
      final taps = <int>[];
      await tester.pumpWidget(host(
          Paginator(page: 1, total: 87, pageSize: 10, onPageChanged: taps.add),
          width: 440));
      expect(find.text('1–10 из 87'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.tap(find.byKey(const Key('page-4')));
      await tester.tap(find.byKey(const Key('page-1')));
      await tester.tap(find.byKey(const Key('paginatorPrev')));
      expect(taps, [2, 4],
          reason: 'текущая страница и «назад» на первой неактивны');
    });

    testWidgets('одна страница: только подпись; пусто: ничего', (tester) async {
      await tester.pumpWidget(host(
          Paginator(page: 1, total: 7, pageSize: 10, onPageChanged: (_) {})));
      expect(find.text('1–7 из 7'), findsOneWidget);
      expect(find.byKey(const Key('paginatorNext')), findsNothing);
      await tester.pumpWidget(host(
          Paginator(page: 1, total: 0, pageSize: 10, onPageChanged: (_) {})));
      expect(find.byKey(const Key('paginatorCaption')), findsNothing);
    });

    testWidgets('360 dp: окно номеров сворачивается, цели не меньше 48 dp',
        (tester) async {
      await tester.pumpWidget(host(
          Paginator(page: 3, total: 120, pageSize: 10, onPageChanged: (_) {}),
          width: 328));
      expect(find.byKey(const Key('paginatorCompact')), findsOneWidget);
      expect(find.text('3 / 12'), findsOneWidget);
      expect(find.byKey(const Key('page-5')), findsNothing);
      for (final k in ['paginatorPrev', 'paginatorNext']) {
        final r = tester.getRect(find.byKey(Key(k)));
        expect(r.width, greaterThanOrEqualTo(48));
        expect(r.height, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('390 dp: окно из 5 номеров, цели 48 dp, без переполнения',
        (tester) async {
      await tester.pumpWidget(host(
          Paginator(page: 6, total: 120, pageSize: 10, onPageChanged: (_) {})));
      expect(find.byKey(const Key('page-6')), findsOneWidget);
      expect(find.byKey(const Key('page-12')), findsOneWidget);
      expect(find.byKey(const Key('page-7')), findsNothing);
      final r = tester.getRect(find.byKey(const Key('page-6')));
      expect(r.width, greaterThanOrEqualTo(48));
      expect(r.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ошибка: «Повторить» вызывает onRetry', (tester) async {
      var retried = 0;
      await tester.pumpWidget(host(Paginator(
          page: 1,
          total: 50,
          pageSize: 10,
          failed: true,
          onRetry: () => retried++,
          onPageChanged: (_) {})));
      expect(find.text('Не удалось загрузить страницу'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paginatorRetry')));
      expect(retried, 1);
    });

    testWidgets('textScale 1.3 не ломает вёрстку', (tester) async {
      await tester.pumpWidget(MaterialApp(
        builder: (_, w) => MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: L10n(strings: AppStrings(AppLocale.ru), child: w!),
        ),
        home: Scaffold(
            body: Paginator(
                page: 5,
                total: 120,
                pageSize: 10,
                failed: true,
                onPageChanged: (_) {})),
      ));
      expect(tester.takeException(), isNull);
    });
  });

  group('Начисления: постраничная навигация', () {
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

    void big(WidgetTester t) {
      t.view.physicalSize = const Size(700, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    List<String> titles(WidgetTester t) => [
          for (final w in t.widgetList<ListTile>(find.byType(ListTile)))
            (w.title as Text).data!
        ];

    List<String> expected(AccrualPage p) => [
          for (final r in p.items)
            r.accrual.detail.isEmpty ? r.accrual.course : r.accrual.detail
        ];

    testWidgets('страница 1 из N, срез, итоги не меняются, последняя неполная',
        (tester) async {
      big(tester);
      final state = await teacher();
      final p1 = await state.teaching
          .accrualsPage(AccrualFilters.empty, page: 1, pageSize: 10);
      final pages = pageCount(p1.total, 10);
      expect(pages, greaterThan(1), reason: 'в mock больше одной страницы');

      await tester
          .pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.text('1–10 из ${p1.total}'), findsOneWidget);
      expect(titles(tester), expected(p1));
      final total = tester
          .widget<Text>(find.byKey(const Key('accrualsTotalDirams')))
          .data;
      final count =
          tester.widget<Text>(find.byKey(const Key('accrualsTotalCount'))).data;

      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pumpAndSettle();
      final p2 = await state.teaching
          .accrualsPage(AccrualFilters.empty, page: 2, pageSize: 10);
      expect(find.text('11–${p2.items.length + 10} из ${p1.total}'),
          findsOneWidget);
      expect(titles(tester), expected(p2));
      expect(
          tester
              .widget<Text>(find.byKey(const Key('accrualsTotalDirams')))
              .data,
          total,
          reason: 'итог по всему набору, не по странице');
      expect(
          tester.widget<Text>(find.byKey(const Key('accrualsTotalCount'))).data,
          count);

      // Последняя страница: номер из окна либо «вперёд» до конца.
      for (var i = 2; i < pages; i++) {
        await tester.tap(find.byKey(const Key('paginatorNext')));
        await tester.pumpAndSettle();
      }
      final last = await state.teaching
          .accrualsPage(AccrualFilters.empty, page: pages, pageSize: 10);
      expect(titles(tester).length, last.items.length);
      expect(titles(tester), expected(last));
      expect(find.text('${(pages - 1) * 10 + 1}–${p1.total} из ${p1.total}'),
          findsOneWidget);
      final nextBtn =
          tester.widget<InkResponse>(find.byKey(const Key('paginatorNext')));
      expect(nextBtn.onTap, isNull,
          reason: 'на последней странице «вперёд» неактивна');
    });

    testWidgets('смена фильтра возвращает на страницу 1', (tester) async {
      big(tester);
      final state = await teacher();
      await tester
          .pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pumpAndSettle();
      expect(find.textContaining('11–'), findsOneWidget);

      await tester.tap(find.byTooltip('Фильтры'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Этот месяц'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      expect(find.textContaining('11–'), findsNothing);
      final caption = find.byKey(const Key('paginatorCaption'));
      if (caption.evaluate().isNotEmpty) {
        expect(tester.widget<Text>(caption).data, startsWith('1–'));
      }
    });

    testWidgets('пустой результат: пустое состояние, пагинатора нет',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(
          state,
          SalaryAccrualsScreen(
              appState: state,
              initialFilters: const AccrualFilters(course: 'Курса нет'))));
      await tester.pumpAndSettle();
      expect(find.text('Начислений не найдено'), findsOneWidget);
      expect(find.byKey(const Key('paginatorCaption')), findsNothing);
    });

    testWidgets('ошибка при обновлении: страница остаётся, есть «Повторить»',
        (tester) async {
      big(tester);
      final repo = _FlakyAccrualsRepo();
      final state = await teacher(repo);
      await tester
          .pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();
      final before = titles(tester);
      expect(before, isNotEmpty);

      repo.fail = true;
      unawaited(tester
          .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
          .show());
      await tester.pumpAndSettle();
      expect(titles(tester), before, reason: 'прежняя страница не пропала');
      expect(find.byKey(const Key('paginatorRetry')), findsOneWidget);

      repo.fail = false;
      await tester.tap(find.byKey(const Key('paginatorRetry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paginatorRetry')), findsNothing);
      expect(titles(tester), before);
    });
  });

  group('Материалы: постраничная навигация', () {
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

    void big(WidgetTester t) {
      t.view.physicalSize = const Size(700, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
    }

    List<int> ids(WidgetTester t) => [
          for (final w
              in t.widgetList<ContentItemTile>(find.byType(ContentItemTile)))
            w.entry.item.id
        ];

    Future<List<int>> expectedIds(AppState s, ContentQuery q, int page) async =>
        [
          for (final e
              in (await s.materials.page(q, page: page, pageSize: 10)).entries)
            e.item.id
        ];

    Future<void> pickAllGroups(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('materials-group-dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('group-opt-all')));
      await tester.pumpAndSettle();
    }

    Future<void> pickView(WidgetTester tester, String viewKey) async {
      await tester.tap(find.byKey(const Key('materials-filters-btn')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(Key(viewKey)));
      await tester.tap(find.byKey(Key(viewKey)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('filters-show')));
      await tester.pumpAndSettle();
    }

    testWidgets('режим byGroup по умолчанию показывает группу целиком без пагинатора, а с явным pageSize листает страницы',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paginatorCaption')), findsNothing);

      await tester.pumpWidget(
          host(state, MaterialsScreen(appState: state, pageSize: 5)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      const q = ContentQuery(view: ContentView.byGroup);
      final total = (await state.materials.page(q, pageSize: 5)).total;
      expect(find.text('1–5 из $total'), findsOneWidget);
      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pumpAndSettle();
      expect(find.text('6–10 из $total'), findsOneWidget);
    });

    for (final view in [ContentView.byLesson, ContentView.all]) {
      testWidgets('режим ${view.name}: страницы, срез и итоговая подпись',
          (tester) async {
        big(tester);
        final state = await teacher();
        final q = ContentQuery(view: view);
        final total = (await state.materials.page(q, pageSize: 10)).total;
        await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
        await tester.pumpAndSettle();
        await pickAllGroups(tester);
        await pickView(
          tester,
          view == ContentView.byLesson ? 'view-byLesson' : 'view-all',
        );
        expect(find.text('1–10 из $total'), findsOneWidget);
        expect(ids(tester), await expectedIds(state, q, 1));

        await tester.tap(find.byKey(const Key('paginatorNext')));
        await tester.pumpAndSettle();
        expect(find.text('11–20 из $total'), findsOneWidget);
        expect(ids(tester), await expectedIds(state, q, 2));

        await tester.tap(find.byKey(const Key('page-3')));
        await tester.pumpAndSettle();
        expect(ids(tester), await expectedIds(state, q, 3));
      });
    }

    testWidgets('последняя неполная страница', (tester) async {
      big(tester);
      final state = await teacher();
      const q = ContentQuery(view: ContentView.all);
      final total = (await state.materials.page(q, pageSize: 10)).total;
      final pages = pageCount(total, 10);
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      await pickView(tester, 'view-all');
      await tester.tap(find.byKey(Key('page-$pages')));
      await tester.pumpAndSettle();
      expect(ids(tester), await expectedIds(state, q, pages));
      expect(ids(tester).length, total - (pages - 1) * 10);
      expect(find.text('${(pages - 1) * 10 + 1}–$total из $total'),
          findsOneWidget);
    });

    testWidgets('смена фильтра, поиска и режима сбрасывает на страницу 1',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      await pickView(tester, 'view-byLesson');

      Future<void> toPage3() async {
        await tester.tap(find.byKey(const Key('page-3')));
        await tester.pumpAndSettle();
        expect(find.textContaining('21–'), findsOneWidget);
      }

      await toPage3();
      await pickView(tester, 'view-all');
      expect(find.textContaining('1–10 из'), findsOneWidget, reason: 'режим');

      await toPage3();
      await tester.tap(find.byKey(const ValueKey('section-material')));
      await tester.pumpAndSettle();
      expect(find.textContaining('21–'), findsNothing,
          reason: 'фильтр по типу');
      expect(
          tester.widget<Text>(find.byKey(const Key('paginatorCaption'))).data,
          startsWith('1–'));

      await tester.tap(find.byKey(const ValueKey('section-all')));
      await tester.pumpAndSettle();
      await toPage3();
      await tester.tap(find.byKey(const Key('materials-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('materials-search-field')), 'Python');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.textContaining('21–'), findsNothing, reason: 'поиск');
    });

    testWidgets('пустой результат: пустое состояние, пагинатора нет',
        (tester) async {
      big(tester);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('materials-search-toggle')));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('materials-search-field')), 'ничего-такого-нет');
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Здесь пока пусто'), findsOneWidget);
      expect(find.byKey(const Key('paginatorCaption')), findsNothing);
    });

    testWidgets('ошибка загрузки страницы: прежняя остаётся, повтор работает',
        (tester) async {
      big(tester);
      final repo = _FlakyContentRepo();
      final state = await teacher(repo);
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      await pickView(tester, 'view-all');
      final before = ids(tester);
      expect(before, isNotEmpty);

      const qAll = ContentQuery(view: ContentView.all);
      repo.failPage = 2;
      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pumpAndSettle();
      expect(ids(tester), before, reason: 'страница 1 осталась');
      expect(find.byKey(const Key('paginatorRetry')), findsOneWidget);
      expect(
          find.text(
              '1–10 из ${(await state.materials.page(qAll, pageSize: 10)).total}'),
          findsOneWidget);

      repo.failPage = null;
      await tester.tap(find.byKey(const Key('paginatorRetry')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paginatorRetry')), findsNothing);
      expect(ids(tester), await expectedIds(state, qAll, 2));
    });

    testWidgets('быстрый переход: ответ устаревшего запроса отбрасывается',
        (tester) async {
      big(tester);
      final repo = _FlakyContentRepo();
      final state = await teacher(repo);
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      await pickView(tester, 'view-all');
      final first = ids(tester);

      repo.gate = Completer<void>(); // страница 2 «зависла»
      repo.gatePage = 2;
      await tester.tap(find.byKey(const Key('paginatorNext')));
      await tester.pump();
      expect(find.byKey(const Key('pageLoadingBar')), findsOneWidget);
      expect(ids(tester), first,
          reason: 'пока грузится, прежняя страница видна');
      await tester.tap(find.byKey(const Key('page-1')));
      await tester.pump();
      repo.gate!.complete(); // поздний ответ страницы 2
      await tester.pumpAndSettle();
      expect(ids(tester), first,
          reason: 'поздний ответ не перезаписал страницу 1');
      expect(find.byKey(const Key('pageLoadingBar')), findsNothing);
    });

    testWidgets('автоподгрузка при прокрутке удалена', (tester) async {
      big(tester);
      tester.view.physicalSize = const Size(700, 900);
      final state = await teacher();
      await tester.pumpWidget(host(state, MaterialsScreen(appState: state)));
      await tester.pumpAndSettle();
      await pickAllGroups(tester);
      await pickView(tester, 'view-all');
      await tester.drag(find.byType(ListView).last, const Offset(0, -8000));
      await tester.pumpAndSettle();
      expect(find.textContaining('1–10 из'), findsOneWidget,
          reason: 'прокрутка не добавляет страницы');
    });
  });
}

class _FlakyAccrualsRepo extends MockEduRepository {
  bool fail = false;

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals(
      {required int centerId,
      required int teacherId,
      String? fromDate,
      String? toDate,
      required String token}) {
    if (fail) throw StateError('network');
    return super.listSalaryAccruals(
        centerId: centerId,
        teacherId: teacherId,
        fromDate: fromDate,
        toDate: toDate,
        token: token);
  }
}

class _FlakyContentRepo extends MockEduRepository {
  int? failPage;
  Completer<void>? gate;
  int? gatePage;

  @override
  Future<ContentPage> listContentPage(
      {required int centerId,
      required ContentQuery query,
      int page = 1,
      int pageSize = 10,
      required String token}) {
    if (failPage == page) throw StateError('network');
    if (gate != null && gatePage == page) {
      return gate!.future.then((_) => super.listContentPage(
          centerId: centerId,
          query: query,
          page: page,
          pageSize: pageSize,
          token: token));
    }
    return super.listContentPage(
        centerId: centerId,
        query: query,
        page: page,
        pageSize: pageSize,
        token: token);
  }
}

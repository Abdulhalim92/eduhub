import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/salary/accrual_query.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/features/teacher/salary_accruals_screen.dart';
import 'package:liniya_mobile/l10n/app_strings.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

CenterAccrual row(int id,
    {int center = 1,
    String course = 'Python',
    String branch = 'Рудаки',
    String status = 'accrued',
    String scheme = 'fixed',
    int amount = 1000,
    DateTime? at}) {
  return CenterAccrual(
    centerId: center,
    centerName: 'C$center',
    accrual: SalaryAccrual(
      id: id,
      teacherId: 1,
      lessonId: id,
      amountDirams: amount,
      schemeType: scheme,
      detail: 'd$id',
      at: at ?? DateTime(2026, 3, 1 + id % 28, 18),
      course: course,
      branch: branch,
      status: status,
    ),
  );
}

void main() {
  group('queryAccruals: стабильный порядок при совпадающих id в разных центрах', () {
    // Одинаковые id и даты в трёх центрах: порядок обязан быть полным и не зависеть
    // от порядка входа, иначе на стыке страниц строки дублируются или теряются.
    final at = DateTime(2026, 3, 10, 18);
    final base = [
      for (final c in [1, 2, 3])
        for (final id in [1, 2, 3, 4])
          row(id, center: c, at: at, amount: c * 100 + id),
    ];

    List<String> keys(List<CenterAccrual> r) =>
        r.map((e) => '${e.centerId}:${e.accrual.id}').toList();

    test('порядок не зависит от порядка входных строк', () {
      final a = queryAccruals(base, AccrualFilters.empty, pageSize: 100).items;
      final b = queryAccruals(base.reversed.toList(), AccrualFilters.empty,
              pageSize: 100)
          .items;
      expect(keys(a), keys(b));
    });

    test('страницы вместе дают каждую строку ровно один раз', () {
      final seen = <String>[];
      for (var p = 1; p <= 4; p++) {
        seen.addAll(keys(
            queryAccruals(base.reversed.toList(), AccrualFilters.empty,
                    page: p, pageSize: 3)
                .items));
      }
      expect(seen.length, base.length);
      expect(seen.toSet().length, base.length);
    });
  });

  group('queryAccruals', () {
    final rows = [
      row(1, course: 'Python', status: 'posted', scheme: 'perhead', amount: 2500),
      row(2, course: 'Python', status: 'accrued', scheme: 'fixed', amount: 8500),
      row(3, course: 'English', center: 2, branch: 'Фирдавси', status: 'pending',
          scheme: 'revshare', amount: 1234),
      row(4, course: 'English', center: 2, branch: 'Фирдавси', status: 'posted',
          scheme: 'fixed', amount: 99),
    ];

    test('без фильтров: все строки, сумма в целых дирамах, новые первыми', () {
      final p = queryAccruals(rows, AccrualFilters.empty);
      expect(p.total, 4);
      expect(p.totalDirams, 2500 + 8500 + 1234 + 99);
      expect(p.items.map((e) => e.accrual.id), [4, 3, 2, 1]);
      expect(p.courses, ['English', 'Python']);
    });

    test('комбинации фильтров', () {
      expect(queryAccruals(rows, const AccrualFilters(centerId: 2)).total, 2);
      expect(
          queryAccruals(rows, const AccrualFilters(centerId: 2, status: 'posted'))
              .items
              .single
              .accrual
              .id,
          4);
      expect(
          queryAccruals(rows, const AccrualFilters(course: 'Python', scheme: 'fixed'))
              .totalDirams,
          8500);
      expect(
          queryAccruals(rows, const AccrualFilters(branch: 'Фирдавси', scheme: 'perhead'))
              .total,
          0);
      expect(
          queryAccruals(
                  rows,
                  AccrualFilters(
                      from: DateTime(2026, 3, 4), to: DateTime(2026, 3, 4)))
              .items
              .map((e) => e.accrual.id),
          [3]);
    });

    test('варианты курса/филиала не сужаются собственным фильтром курса', () {
      final p = queryAccruals(rows, const AccrualFilters(course: 'Python'));
      expect(p.courses, ['English', 'Python']);
      expect(p.total, 2);
    });

    test('пагинация: пусто, ровное кратное, неполная последняя страница', () {
      final empty = queryAccruals([], AccrualFilters.empty, pageSize: 15);
      expect(empty.items, isEmpty);
      expect(empty.hasMore, false);
      expect(empty.totalDirams, 0);

      final many = [for (var i = 1; i <= 30; i++) row(i, amount: i)];
      final p1 = queryAccruals(many, AccrualFilters.empty, page: 1, pageSize: 15);
      final p2 = queryAccruals(many, AccrualFilters.empty, page: 2, pageSize: 15);
      final p3 = queryAccruals(many, AccrualFilters.empty, page: 3, pageSize: 15);
      expect(p1.items.length, 15);
      expect(p1.hasMore, true);
      expect(p2.items.length, 15);
      expect(p2.hasMore, false, reason: '30 = 2 * 15, третьей страницы нет');
      expect(p3.items, isEmpty);

      final odd = [for (var i = 1; i <= 17; i++) row(i)];
      final last = queryAccruals(odd, AccrualFilters.empty, page: 2, pageSize: 15);
      expect(last.items.length, 2);
      expect(last.hasMore, false);
    });

    test('итоги не зависят от страницы', () {
      final many = [for (var i = 1; i <= 40; i++) row(i, amount: 100 + i)];
      final sums = {
        for (var pg = 1; pg <= 3; pg++)
          queryAccruals(many, AccrualFilters.empty, page: pg, pageSize: 15)
              .totalDirams,
      };
      expect(sums.length, 1);
      expect(sums.single, [for (var i = 1; i <= 40; i++) 100 + i].reduce((a, b) => a + b));
      final seen = <int>{};
      for (var pg = 1; pg <= 3; pg++) {
        seen.addAll(queryAccruals(many, AccrualFilters.empty, page: pg, pageSize: 15)
            .items
            .map((e) => e.accrual.id));
      }
      expect(seen.length, 40, reason: 'страницы не пересекаются и не теряют строки');
    });

    test('activeCount: период считается один раз, copyWith очищает поля', () {
      var f = AccrualFilters(from: DateTime(2026, 1, 1), to: DateTime(2026, 2, 1));
      expect(f.activeCount, 1);
      f = f.copyWith(course: 'X', status: 'posted');
      expect(f.activeCount, 3);
      f = f.copyWith(clearPeriod: true, clearCourse: true);
      expect(f.activeCount, 1);
      expect(AccrualFilters.empty.isActive, false);
    });
  });

  group('MockEduRepository.listSalaryAccrualsPage', () {
    test('все центры: фильтры, страницы и итог по всему набору', () async {
      final repo = MockEduRepository();
      const f = AccrualFilters();
      final p1 = await repo.listSalaryAccrualsPage(
          teacherId: 1, filters: f, page: 1, pageSize: 15, token: 't');
      final p2 = await repo.listSalaryAccrualsPage(
          teacherId: 1, filters: f, page: 2, pageSize: 15, token: 't');
      expect(p1.total, greaterThan(15));
      expect(p1.totalDirams, p2.totalDirams);
      expect(p1.items.length, 15);
      expect(p1.items.map((e) => e.centerId).toSet().length, greaterThan(1));

      final c2 = await repo.listSalaryAccrualsPage(
          centerId: 2,
          teacherId: 1,
          filters: const AccrualFilters(status: 'posted'),
          pageSize: 10000,
          token: 't');
      expect(c2.items.every((e) => e.centerId == 2 && e.accrual.status == 'posted'),
          true);
      expect(c2.totalDirams,
          c2.items.fold<int>(0, (s, e) => s + e.accrual.amountDirams),
          reason: 'если всё на одной странице, итог равен сумме строк');
      expect(p1.totalDirams, greaterThan(
          p1.items.fold<int>(0, (s, e) => s + e.accrual.amountDirams)),
          reason: 'итог по всему набору больше суммы одной страницы');
    });
  });

  group('SalaryAccrualsScreen (mock)', () {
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

    testWidgets('список, итог в шапке и подпись пагинатора', (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = await teacher();
      await tester.pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();

      expect(find.text('Начисления за уроки'), findsOneWidget);
      final totalBefore =
          tester.widget<Text>(find.byKey(const Key('accrualsTotalDirams'))).data;
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      final totalAfter =
          tester.widget<Text>(find.byKey(const Key('accrualsTotalDirams'))).data;
      expect(totalAfter, totalBefore, reason: 'итог по всему набору, не по странице');
      expect(find.byKey(const Key('paginatorCaption')), findsOneWidget,
          reason: 'подпись пагинатора в конце списка');
    });

    testWidgets('фильтр и «Сбросить фильтры», пустое состояние', (tester) async {
      tester.view.physicalSize = const Size(600, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = await teacher();
      await tester.pumpWidget(host(
          state,
          SalaryAccrualsScreen(
              appState: state,
              initialFilters: const AccrualFilters(
                  course: 'Курс которого нет', status: 'pending'))));
      await tester.pumpAndSettle();
      expect(find.text('Начислений не найдено'), findsOneWidget);
      expect(find.text('Курс которого нет'), findsOneWidget, reason: 'чип фильтра');

      await tester.tap(find.text('Сбросить фильтры').first);
      await tester.pumpAndSettle();
      expect(find.text('Начислений не найдено'), findsNothing);
      expect(find.text('Курс которого нет'), findsNothing);
    });

    testWidgets('лист фильтров применяет статус', (tester) async {
      tester.view.physicalSize = const Size(600, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final state = await teacher();
      await tester.pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();
      final allCount =
          tester.widget<Text>(find.byKey(const Key('accrualsTotalCount'))).data;

      await tester.tap(find.byTooltip('Фильтры'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Этот месяц'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Применить'));
      await tester.pumpAndSettle();
      final monthCount =
          tester.widget<Text>(find.byKey(const Key('accrualsTotalCount'))).data;
      expect(monthCount, isNot(allCount));
      expect(find.byType(InputChip), findsOneWidget);
    });

    testWidgets('ошибка загрузки: сообщение и повтор', (tester) async {
      final state = await teacher(_FailingAccrualsRepo());
      await tester.pumpWidget(host(state, SalaryAccrualsScreen(appState: state)));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accrualsError')), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
    });
  });
}

class _FailingAccrualsRepo extends MockEduRepository {
  @override
  Future<List<SalaryAccrual>> listSalaryAccruals(
          {required int centerId,
          required int teacherId,
          String? fromDate,
          String? toDate,
          required String token}) async =>
      throw ApiException.notAvailable('начисления');
}

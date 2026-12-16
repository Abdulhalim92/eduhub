import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/core/salary/income_filter.dart';
import 'package:liniya_mobile/core/storage/app_preferences.dart';
import 'package:liniya_mobile/core/storage/session_store.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/app_state.dart';
import 'package:liniya_mobile/state/income_controller.dart';
import 'package:liniya_mobile/state/income_loader.dart';
import 'package:liniya_mobile/state/income_view_model.dart';
import 'package:liniya_mobile/state/salary_statement_loader.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Репозиторий, который считает вызовы и параллелизм начислений.
class _CountingRepo extends MockEduRepository {
  final calls = <String>[];
  var active = 0;
  var maxActive = 0;
  Duration Function(int callIndex)? delayOf;

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    final index = calls.length;
    calls.add('$centerId|$fromDate');
    active++;
    if (active > maxActive) maxActive = active;
    try {
      await Future<void>.delayed(
          delayOf?.call(index) ?? const Duration(milliseconds: 5));
      return await super.listSalaryAccruals(
          centerId: centerId,
          teacherId: teacherId,
          fromDate: fromDate,
          toDate: toDate,
          token: token);
    } finally {
      active--;
    }
  }
}

Future<AppState> teacherState(MockEduRepository repo) async {
  final state = AppState(initialRepository: repo);
  await state.verifyOtp(MockEduRepository.demoPhone, MockEduRepository.demoOtp);
  await state.selectMembership(const Membership(
      tenantId: 1, tenantName: 'Сино Академия', role: 'teacher', branchId: 11));
  // Вход сам загружает начисления кабинета: считаем только запросы вкладки.
  if (repo is _CountingRepo) {
    repo.calls.clear();
    repo.maxActive = 0;
  }
  return state;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.sessionStoreFactory = MemorySessionStore.new;
  });

  group('runLimited', () {
    test('не больше limit одновременно, результаты в порядке задач', () async {
      var active = 0;
      var maxActive = 0;
      final tasks = <Future<int> Function()>[
        for (var i = 0; i < 10; i++)
          () async {
            active++;
            if (active > maxActive) maxActive = active;
            await Future<void>.delayed(Duration(milliseconds: 10 - i));
            active--;
            return i;
          },
      ];
      final r = await runLimited(tasks, limit: 3);
      expect(r, [for (var i = 0; i < 10; i++) i]);
      expect(maxActive, 3);
    });

    test('первая ошибка пробрасывается и новые задачи не стартуют', () async {
      var started = 0;
      final tasks = <Future<int> Function()>[
        for (var i = 0; i < 8; i++)
          () async {
            started++;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            if (i == 1) throw StateError('boom');
            return i;
          },
      ];
      await expectLater(runLimited(tasks, limit: 2), throwsStateError);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(started, lessThan(8));
    });

    test('пустой список и limit < 1', () async {
      expect(await runLimited(<Future<int> Function()>[]), isEmpty);
      expect(await runLimited([() async => 1], limit: 0), [1]);
    });
  });

  group('loadIncomeData', () {
    test('по запросу на каждую пару месяц × центр, параллелизм ограничен',
        () async {
      final repo = _CountingRepo();
      final state = await teacherState(repo);
      final now = DateTime.now();
      final months = [for (var i = 0; i < 3; i++) YearMonth.of(now).plus(-i)];
      final extra = [for (var i = 3; i < 6; i++) YearMonth.of(now).plus(-i)];
      final data = await loadIncomeData(
        state,
        IncomeLoadRequest(
            centerIds: [1, 2], periodMonths: months, extraMonths: extra),
        maxParallel: 3,
      );
      expect(repo.calls.length, 2 * 6, reason: 'центров 2 × месяцев 6');
      expect(repo.calls.toSet().length, 12, reason: 'без повторов');
      expect(repo.maxActive, lessThanOrEqualTo(3));
      expect(repo.maxActive, greaterThan(1));
      expect(data.entries.map((e) => e.centerId).toSet(), {1, 2});
      expect(data.entries.where((e) => e.groupId == null), isEmpty,
          reason: 'группы сопоставлены по названию');
      expect(data.groups.map((g) => g.centerId).toSet(), {1, 2});
      expect(data.payoutsByCenter.keys.toSet(), {1, 2});
      expect(data.adjustmentsUnavailable, isFalse);
    });

    test('ручные записи грузятся только за месяцы периода', () async {
      final state = await teacherState(MockEduRepository());
      final now = DateTime.now();
      final cur = YearMonth.of(now);
      final data = await loadIncomeData(
        state,
        IncomeLoadRequest(
            centerIds: [1],
            periodMonths: [cur],
            extraMonths: [cur.plus(-1), cur.plus(-2)]),
      );
      expect(
          data.adjustments.every((a) => YearMonth.of(a.date) == cur), isTrue);
      expect(data.entries.map((e) => e.month).toSet().length, greaterThan(1));
    });

    test('режим API: нет записей и выплат — флаги, а не падение', () async {
      final state = await teacherState(_ApiLikeRepo());
      final cur = YearMonth.of(DateTime.now());
      final data = await loadIncomeData(
          state, IncomeLoadRequest(centerIds: [1], periodMonths: [cur]));
      expect(data.adjustmentsUnavailable, isTrue);
      expect(data.payoutsUnavailable, isTrue);
      expect(data.adjustments, isEmpty);
    });

    test('ошибка начислений пробрасывается', () async {
      final state = await teacherState(_FailingRepo());
      final cur = YearMonth.of(DateTime.now());
      await expectLater(
          loadIncomeData(
              state, IncomeLoadRequest(centerIds: [1], periodMonths: [cur])),
          throwsA(isA<StateError>()));
    });
  });

  group('ведомость другого центра', () {
    test('centerId меняет центр начислений и выплат; без него — текущий центр',
        () async {
      final state = await teacherState(MockEduRepository());
      final prev = YearMonth.of(DateTime.now()).plus(-1);
      final own =
          await loadSalaryStatement(state, year: prev.year, month: prev.month);
      final other = await loadSalaryStatement(state,
          year: prev.year, month: prev.month, centerId: 2);
      final byApp = await state
          .listSalaryAccrualsForMonth(prev.year, prev.month, centerId: 2);
      expect(other.statement.accruedDirams,
          byApp.fold<int>(0, (s, a) => s + a.amountDirams));
      expect(other.statement.accruedDirams, isNot(own.statement.accruedDirams));
      // Выплата за прошлый месяц у центра 2 одна и на карту.
      expect(other.payouts.length, 1);
      expect(other.payouts.single.centerId, 2);
      expect(own.payouts.every((p) => p.centerId == 1), isTrue);
    });
  });

  group('IncomeController', () {
    test('умолчание: текущий месяц и текущий центр; сброс возвращает его',
        () async {
      final state = await teacherState(MockEduRepository());
      final c = IncomeController(state);
      addTearDown(c.dispose);
      await c.load();
      expect(c.isDefault, isTrue);
      expect(c.filter.centerIds, {1});
      expect(c.hasMultipleCenters, isTrue);
      expect(c.filter.isStatementView, isTrue);

      c.apply(c.filter.copyWith(centerIds: {1, 2}, scheme: IncomeScheme.fixed));
      expect(c.isDefault, isFalse);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      c.reset();
      expect(c.isDefault, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(c.isStale, isFalse);
    });

    test('группа и схема не вызывают новых запросов, период и центр вызывают',
        () async {
      final repo = _CountingRepo();
      final state = await teacherState(repo);
      final c = IncomeController(state);
      addTearDown(c.dispose);
      await c.load();
      final base = repo.calls.length;
      expect(base, greaterThan(0));

      c.apply(c.filter.copyWith(scheme: IncomeScheme.perhead));
      c.apply(c.filter.copyWith(clearScheme: true));
      expect(repo.calls.length, base);

      final cur = YearMonth.of(DateTime.now());
      final prev = cur.plus(-1);
      c.apply(
          c.filter.copyWith(period: IncomePeriod.month(prev.year, prev.month)));
      expect(c.isStale, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(c.isStale, isFalse);
      expect(repo.calls.length, greaterThan(base));
    });

    test('гонка: ответ устаревшего запроса не перезаписывает новый', () async {
      final repo = _CountingRepo()
        // Первые вызовы (умолчание) медленные, следующие быстрые.
        ..delayOf = (i) => i < 6
            ? const Duration(milliseconds: 120)
            : const Duration(milliseconds: 2);
      final state = await teacherState(repo);
      final c = IncomeController(state);
      addTearDown(c.dispose);
      final first = c.load();
      final cur = YearMonth.of(DateTime.now());
      final prev = cur.plus(-1);
      c.apply(
          c.filter.copyWith(period: IncomePeriod.month(prev.year, prev.month)));
      await first;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(c.loading, isFalse);
      expect(c.filter.period, IncomePeriod.month(prev.year, prev.month));
      expect(c.isStale, isFalse, reason: 'данные относятся к новому фильтру');
      final model = IncomeViewModel.build(c.filter, c.data!);
      expect(model.entries.every((e) => e.month == prev), isTrue);
      expect(model.entries, isNotEmpty);
    });

    test('после dispose ответ игнорируется', () async {
      final repo = _CountingRepo()
        ..delayOf = (_) => const Duration(milliseconds: 30);
      final state = await teacherState(repo);
      final c = IncomeController(state);
      final f = c.load();
      c.dispose();
      await f;
      expect(c.data, isNull);
    });

    test('группа вне выбранных центров сбрасывается при смене центра',
        () async {
      final state = await teacherState(MockEduRepository());
      final c = IncomeController(state);
      addTearDown(c.dispose);
      await c.load();
      final g = c.groupOptions.first;
      c.apply(c.filter.copyWith(groupId: g.id));
      expect(c.filter.groupId, g.id);
      c.apply(c.filter.copyWith(centerIds: {2}));
      expect(c.filter.groupId, isNull);
    });

    test('режимы вида: ведомость, период, только начисления', () async {
      final state = await teacherState(MockEduRepository());
      final c = IncomeController(state);
      addTearDown(c.dispose);
      await c.load();
      expect(IncomeViewModel.build(c.filter, c.data!).mode,
          IncomeViewMode.statement);
      c.apply(c.filter.copyWith(scheme: IncomeScheme.fixed));
      expect(IncomeViewModel.build(c.filter, c.data!).mode,
          IncomeViewMode.accrualsOnly);
      c.apply(c.filter.copyWith(
          clearScheme: true, period: IncomePeriod.year(DateTime.now().year)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final m = IncomeViewModel.build(c.filter, c.data!);
      expect(m.mode, IncomeViewMode.period);
      expect(m.summary.showManual, isTrue);
    });
  });
}

class _ApiLikeRepo extends MockEduRepository {
  @override
  Future<List<SalaryAdjustment>> listSalaryAdjustments({
    required int centerId,
    required int teacherId,
    required int year,
    required int month,
    required String token,
  }) async =>
      throw ApiException.notAvailable('записи');

  @override
  Future<List<SalaryPayout>> listTeacherPayouts({
    required int centerId,
    required int teacherId,
    required String token,
  }) async =>
      throw ApiException.notAvailable('выплаты');
}

class _FailingRepo extends MockEduRepository {
  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async =>
      throw StateError('сеть');
}

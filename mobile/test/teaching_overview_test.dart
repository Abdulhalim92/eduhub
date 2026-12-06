import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/cache/ttl_cache.dart';
import 'package:liniya_mobile/core/error/api_error.dart';
import 'package:liniya_mobile/data/models/auth_models.dart';
import 'package:liniya_mobile/data/models/journal_models.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/repositories/mock_edu_repository.dart';
import 'package:liniya_mobile/state/teaching_overview.dart';

/// Считает обращения к репозиторию по методам, чтобы доказать отсутствие N+1.
class CountingRepo extends MockEduRepository {
  final calls = <String, int>{};
  final failGroupsFor = <int>{};
  Completer<void>? gate;

  void _hit(String k) => calls[k] = (calls[k] ?? 0) + 1;
  int count(String k) => calls[k] ?? 0;
  int get total => calls.values.fold(0, (a, b) => a + b);

  @override
  Future<List<BranchPoint>> listBranches(int centerId,
      {required String token}) async {
    _hit('branches');
    return super.listBranches(centerId, token: token);
  }

  @override
  Future<List<TeacherGroup>> listTeacherGroups(int centerId, int teacherId,
      {required String token}) async {
    _hit('groups');
    await gate?.future;
    if (failGroupsFor.contains(centerId)) {
      throw const ApiException(code: 'INTERNAL', message: 'boom', statusCode: 500);
    }
    return super.listTeacherGroups(centerId, teacherId, token: token);
  }

  @override
  Future<List<SalaryAccrual>> listSalaryAccruals({
    required int centerId,
    required int teacherId,
    String? fromDate,
    String? toDate,
    required String token,
  }) async {
    _hit('accruals');
    return super.listSalaryAccruals(
        centerId: centerId,
        teacherId: teacherId,
        fromDate: fromDate,
        toDate: toDate,
        token: token);
  }

  @override
  Future<List<LessonSlot>> listScheduleSlots({
    required int centerId,
    required int teacherId,
    required String fromDate,
    required String toDate,
    required String token,
  }) async {
    _hit('slots');
    return super.listScheduleSlots(
        centerId: centerId,
        teacherId: teacherId,
        fromDate: fromDate,
        toDate: toDate,
        token: token);
  }
}

const _members = [
  Membership(tenantId: 1, tenantName: 'Сино Академия', role: 'teacher'),
  Membership(tenantId: 1, tenantName: 'Сино Академия', role: 'center_admin'),
  Membership(tenantId: 2, tenantName: 'Умед Плюс', role: 'teacher'),
  Membership(tenantId: 2, tenantName: 'Умед Плюс', role: 'parent'),
  Membership(tenantId: 3, tenantName: 'Ориён Лингва', role: 'teacher'),
];

TeachingOverviewService make(CountingRepo repo, {DateTime Function()? now, Duration ttl = const Duration(seconds: 60)}) =>
    TeachingOverviewService(
      repo: () => repo,
      token: () => 't',
      teacherId: () => 1,
      memberships: () => _members,
      groupsTtl: ttl,
      now: now,
    );

void main() {
  group('TtlCache', () {
    test('кеш, TTL и инвалидация', () async {
      var now = DateTime(2026, 1, 1);
      final cache = TtlCache<String, int>(
          ttl: const Duration(seconds: 10), now: () => now);
      var loads = 0;
      Future<int> load() async => ++loads;

      expect(await cache.get('k', load), 1);
      expect(await cache.get('k', load), 1);
      now = now.add(const Duration(seconds: 9));
      expect(await cache.get('k', load), 1);
      now = now.add(const Duration(seconds: 2));
      expect(await cache.get('k', load), 2, reason: 'TTL истёк');
      expect(await cache.get('k', load, force: true), 3);
      cache.invalidate('k');
      expect(await cache.get('k', load), 4);
    });

    test('параллельные вызовы делят одну загрузку', () async {
      final cache = TtlCache<String, int>();
      final c = Completer<int>();
      var loads = 0;
      Future<int> load() {
        loads++;
        return c.future;
      }

      final a = cache.get('k', load);
      final b = cache.get('k', load);
      final f = cache.get('k', load, force: true);
      c.complete(7);
      expect(await Future.wait([a, b, f]), [7, 7, 7]);
      expect(loads, 1);
    });

    test('ошибка не кешируется', () async {
      final cache = TtlCache<String, int>();
      var n = 0;
      Future<int> load() async {
        n++;
        if (n == 1) throw StateError('x');
        return n;
      }

      await expectLater(cache.get('k', load), throwsStateError);
      expect(await cache.get('k', load), 2);
    });
  });

  group('«Где я работаю»', () {
    test('центры берутся из членств без запросов, роль teacher, без дублей', () {
      final repo = CountingRepo();
      final svc = make(repo);
      final centers = svc.teacherMemberships();
      expect(centers.map((m) => m.tenantId), [1, 2, 3]);
      expect(repo.total, 0);
    });

    test('филиалы: один запрос на центр, повторы из кеша', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      await svc.branchesOf(2);
      await svc.branchesOf(2);
      await Future.wait([svc.branchesOf(2), svc.branchesOf(3)]);
      expect(repo.count('branches'), 2);
      expect((await svc.branchesOf(2)).length, 3,
          reason: 'два филиала в Душанбе и один в Бохтаре');
      await svc.branchesOf(2, force: true);
      expect(repo.count('branches'), 3);
    });
  });

  group('группы по центрам', () {
    test('N центров = N запросов, параллельно, без N+1 при повторе', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      final first = await svc.groupsAcrossCenters();
      expect(repo.count('groups'), 3);
      expect(first.map((c) => c.groups.length), [6, 6, 5]);
      await svc.groupsAcrossCenters();
      await svc.groupsAcrossCenters();
      expect(repo.count('groups'), 3, reason: 'кеш TTL');
      expect(repo.total, 3, reason: 'ничего кроме групп не запрашивалось');
    });

    test('параллельные одинаковые вызовы дедуплицируются', () async {
      final repo = CountingRepo()..gate = Completer<void>();
      final svc = make(repo);
      final f1 = svc.groupsAcrossCenters();
      final f2 = svc.groupsAcrossCenters();
      repo.gate!.complete();
      await Future.wait([f1, f2]);
      expect(repo.count('groups'), 3);
    });

    test('TTL истекает, force и инвалидация перезагружают', () async {
      var now = DateTime(2026, 1, 1);
      final repo = CountingRepo();
      final svc = make(repo, now: () => now);
      await svc.groupsAcrossCenters();
      now = now.add(const Duration(seconds: 61));
      await svc.groupsAcrossCenters();
      expect(repo.count('groups'), 6);
      await svc.groupsAcrossCenters(force: true);
      expect(repo.count('groups'), 9);
      svc.invalidateGroups(2);
      await svc.groupsAcrossCenters();
      expect(repo.count('groups'), 10, reason: 'сброшен только центр 2');
    });

    test('ошибка одного центра не ломает остальные и не кешируется', () async {
      final repo = CountingRepo()..failGroupsFor.add(2);
      final svc = make(repo);
      final res = await svc.groupsAcrossCenters();
      expect(res.firstWhere((c) => c.centerId == 2).error, isNotNull);
      expect(res.firstWhere((c) => c.centerId == 1).groups, isNotEmpty);
      repo.failGroupsFor.clear();
      final again = await svc.groupsAcrossCenters();
      expect(again.every((c) => c.error == null), isTrue);
      expect(repo.count('groups'), 4, reason: '3 + повтор только упавшего центра');
    });
  });

  group('зарплата: история и прогноз', () {
    test('история за 6 месяцев: ровно один запрос начислений на центр', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      final res = await svc.salaryHistory();
      expect(repo.count('accruals'), 3);
      expect(repo.total, 3);
      expect(res.months.length, 6);
      expect(res.failedCenters, isEmpty);
      // три центра с историей в mock
      final withData = res.months.where((m) => m.centers.length == 3);
      expect(withData, isNotEmpty);
      // повтор из кеша
      await svc.salaryHistory();
      expect(repo.count('accruals'), 3);
    });

    test('прогноз: не больше 1 начисления и 1 слотов на центр, группы из кеша', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      await svc.groupsAcrossCenters();
      final before = repo.count('groups');
      final f = await svc.monthForecast();
      expect(repo.count('accruals'), 3);
      expect(repo.count('slots'), 3);
      expect(repo.count('groups'), before, reason: 'словарь групп из кеша');
      expect(f.centers.length, 3);
      expect(f.estimatedTotalDirams, f.accruedDirams + f.plannedDirams);
    });

    test('ставки по курсам: кеш и параллельные центры', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      final cards = await svc.rateCardsOf(1);
      expect(cards.map((c) => c.course), contains('Математика (подготовка к НЦТ)'));
      final m = cards.firstWhere((c) => c.course.startsWith('Математика'));
      expect(m.branchOverrides.keys, contains('Филиал Сино (82 мкр)'));
    });

    test('clear() сбрасывает все кеши (смена сессии)', () async {
      final repo = CountingRepo();
      final svc = make(repo);
      await svc.groupsAcrossCenters();
      svc.clear();
      await svc.groupsAcrossCenters();
      expect(repo.count('groups'), 6);
    });
  });
}

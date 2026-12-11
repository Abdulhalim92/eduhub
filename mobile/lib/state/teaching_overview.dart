import '../core/cache/ttl_cache.dart';
import '../core/salary/accrual_query.dart';
import '../core/salary/salary_calc.dart';
import '../data/models/auth_models.dart';
import '../data/models/journal_models.dart';
import '../data/models/salary_models.dart';
import '../data/models/teaching_models.dart';
import '../data/repositories/edu_repository.dart';

/// Итог загрузки истории зарплаты: сводка по месяцам и центры, которые не удалось загрузить.
class SalaryHistoryResult {
  const SalaryHistoryResult({required this.months, this.failedCenters = const {}});
  final List<MonthTotal> months;
  final Map<int, Object> failedCenters;
}

/// Кросс-центровые данные преподавателя («Где я работаю», «Мои группы», «Зарплата: история и прогноз»).
///
/// Правила экономии запросов:
///  - список центров берётся из членств сессии (0 запросов), филиалы — лениво, 1 запрос на центр, кеш 10 мин;
///  - группы — по одному запросу на центр, центры параллельно (`Future.wait`), кеш 60 с, сброс после мутаций;
///  - история зарплаты — 1 запрос на центр на весь диапазон месяцев, дальше агрегация на клиенте;
///  - названия курсов/филиалов берутся из кешированных словарей, а не запросами на строку (без N+1);
///  - [force] (pull-to-refresh) пропускает кеш, но делит уже идущие запросы.
/// Кеш живёт на сессию: [clear] вызывается при входе, выходе и смене источника данных.
class TeachingOverviewService {
  TeachingOverviewService({
    required EduRepository Function() repo,
    required String Function() token,
    required int Function() teacherId,
    required List<Membership> Function() memberships,
    Duration groupsTtl = const Duration(seconds: 60),
    DateTime Function()? now,
  })  : _repo = repo,
        _token = token,
        _teacherId = teacherId,
        _memberships = memberships,
        _now = now ?? DateTime.now,
        _branches = TtlCache(ttl: const Duration(minutes: 10), now: now),
        _groups = TtlCache(ttl: groupsTtl, now: now),
        _cards = TtlCache(ttl: const Duration(minutes: 5), now: now),
        _accruals = TtlCache(ttl: const Duration(minutes: 2), now: now),
        _slots = TtlCache(ttl: const Duration(minutes: 2), now: now);

  final EduRepository Function() _repo;
  final String Function() _token;
  final int Function() _teacherId;
  final List<Membership> Function() _memberships;
  final DateTime Function() _now;

  final TtlCache<int, List<BranchPoint>> _branches;
  final TtlCache<int, List<TeacherGroup>> _groups;
  final TtlCache<int, List<RateCard>> _cards;
  final TtlCache<String, List<SalaryAccrual>> _accruals;
  final TtlCache<String, List<LessonSlot>> _slots;

  /// Центры преподавателя: роль `teacher`, один раз на центр. Запросов нет.
  List<Membership> teacherMemberships() {
    final seen = <int>{};
    return [
      for (final m in _memberships())
        if (m.role == 'teacher' && seen.add(m.tenantId)) m,
    ];
  }

  String _centerName(int id) {
    for (final m in _memberships()) {
      if (m.tenantId == id) return m.tenantName;
    }
    return '#$id';
  }

  /// REST: GET /centers/:id/branches (1 запрос на центр, кеш 10 мин).
  Future<List<BranchPoint>> branchesOf(int centerId, {bool force = false}) {
    return _branches.get(
      centerId,
      () => _repo().listBranches(centerId, token: _token()),
      force: force,
    );
  }

  /// Сброс кеша филиалов (pull-to-refresh на «Где я работаю»).
  void invalidateBranches() => _branches.clear();

  /// REST: GET /centers/:id/groups?teacherId=… для каждого центра параллельно.
  /// Ошибка одного центра не ломает остальные: она возвращается в [CenterGroups.error].
  Future<List<CenterGroups>> groupsAcrossCenters({bool force = false}) {
    final centers = teacherMemberships();
    return Future.wait([
      for (final m in centers) _groupsResult(m, force: force),
    ]);
  }

  Future<CenterGroups> _groupsResult(Membership m, {bool force = false}) async {
    try {
      final list = await groupsOf(m.tenantId, force: force);
      return CenterGroups(
          centerId: m.tenantId, centerName: m.tenantName, groups: list);
    } catch (e) {
      return CenterGroups(
          centerId: m.tenantId, centerName: m.tenantName, error: e);
    }
  }

  Future<List<TeacherGroup>> groupsOf(int centerId, {bool force = false}) {
    return _groups.get(
      centerId,
      () => _repo().listTeacherGroups(centerId, _teacherId(), token: _token()),
      force: force,
    );
  }

  /// Вызывать после мутаций, меняющих группы (баллы, проведение занятия, состав).
  void invalidateGroups([int? centerId]) {
    if (centerId == null) {
      _groups.clear();
    } else {
      _groups.invalidate(centerId);
    }
    _slots.clear();
  }

  /// Вызывать после проведения занятия: меняются начисления и прогноз.
  void invalidateSalary() {
    _accruals.clear();
    _slots.clear();
  }

  Future<List<RateCard>> rateCardsOf(int centerId, {bool force = false}) {
    return _cards.get(
      centerId,
      () => _repo().listRateCards(
          centerId: centerId, teacherId: _teacherId(), token: _token()),
      force: force,
    );
  }

  Future<List<SalaryAccrual>> _accrualsOf(int centerId, DateTime from,
      DateTime to, bool force) {
    final f = _fmt(from);
    final t = _fmt(to);
    return _accruals.get(
      '$centerId|$f|$t',
      () => _repo().listSalaryAccruals(
        centerId: centerId,
        teacherId: _teacherId(),
        fromDate: f,
        toDate: t,
        token: _token(),
      ),
      force: force,
    );
  }

  SalaryLine _line(int centerId, SalaryAccrual a) => SalaryLine(
        centerId: centerId,
        centerName: _centerName(centerId),
        course: a.course,
        branch: a.branch,
        amountDirams: a.amountDirams,
        at: a.at,
      );

  /// История за [months] последних месяцев: ОДИН запрос начислений на центр за весь диапазон
  /// (REST: GET /centers/:id/salary/accruals?teacherId&from&to), центры параллельно;
  /// дальше агрегация month→center→course→branch на клиенте.
  Future<SalaryHistoryResult> salaryHistory({int months = 6, bool force = false}) async {
    final now = _now();
    final range = monthsRange(now, months);
    final failed = <int, Object>{};
    final lines = <SalaryLine>[];
    final centers = teacherMemberships();
    await Future.wait([
      for (final m in centers)
        () async {
          try {
            final list =
                await _accrualsOf(m.tenantId, range.from, range.to, force);
            lines.addAll(list.map((a) => _line(m.tenantId, a)));
          } catch (e) {
            failed[m.tenantId] = e;
          }
        }(),
    ]);
    return SalaryHistoryResult(
      months: aggregateSalaryHistory(lines, months: lastMonths(now, months)),
      failedCenters: failed,
    );
  }

  /// Период списка начислений по умолчанию: те же 6 месяцев, что и в «Истории», поэтому
  /// кеш `_accruals` общий (вход в список после «Истории» не делает новых запросов).
  ({DateTime from, DateTime to}) defaultAccrualPeriod() =>
      monthsRange(_now(), 6);

  /// Страница начислений по одному или всем центрам преподавателя («Начисления за уроки»).
  ///
  /// Загрузка: ОДИН запрос на центр за период (REST: GET /centers/:id/salary/accruals?teacherId&from&to),
  /// центры параллельно, результат в TTL-кеше 2 мин; страницы 2..N читаются из кеша без запросов.
  /// Слияние центров, фильтры (курс, филиал, статус, схема), сортировка по дате и разбиение на страницы
  /// выполняются на клиенте ([queryAccruals]) — пробел бэкенда: нет серверных фильтров и page/pageSize.
  /// Итоги страницы — по всему отфильтрованному набору. Ошибка одного центра не ломает остальные.
  Future<AccrualPage> accrualsPage(
    AccrualFilters filters, {
    int page = 1,
    int pageSize = 15,
    bool force = false,
  }) async {
    final period = defaultAccrualPeriod();
    final from = filters.from ?? period.from;
    final to = filters.to ?? period.to;
    final centers = [
      for (final m in teacherMemberships())
        if (filters.centerId == null || m.tenantId == filters.centerId) m,
    ];
    final failed = <int, Object>{};
    final rows = <CenterAccrual>[];
    await Future.wait([
      for (final m in centers)
        () async {
          try {
            final list = await _accrualsOf(m.tenantId, from, to, force);
            rows.addAll([
              for (final a in list)
                CenterAccrual(
                    centerId: m.tenantId, centerName: m.tenantName, accrual: a),
            ]);
          } catch (e) {
            failed[m.tenantId] = e;
          }
        }(),
    ]);
    if (centers.isNotEmpty && failed.length == centers.length) {
      throw failed.values.first;
    }
    // Период применяется и запросом, и повторно на клиенте (страховка от сервера без from/to).
    return queryAccruals(rows, filters.copyWith(from: from, to: to),
            page: page, pageSize: pageSize)
        .withFailed(failed);
  }

  /// Прогноз текущего месяца. На центр: начисления с 1-го числа по сегодня (1 запрос),
  /// слоты расписания от сегодня до конца месяца (1 запрос), договорённости (1–2 запроса, кеш),
  /// группы (кеш). Плановые занятия без договорённости помечаются как «без ставки».
  Future<MonthForecast> monthForecast({bool force = false}) async {
    final now = _now();
    final monthStart = DateTime(now.year, now.month, 1);
    final monthEnd = DateTime(now.year, now.month + 1, 0);
    final accrued = <SalaryLine>[];
    final slots = <ForecastSlot>[];
    final names = <int, String>{};
    final centers = teacherMemberships();
    Object? firstError;
    await Future.wait([
      for (final m in centers)
        () async {
          final id = m.tenantId;
          names[id] = m.tenantName;
          try {
            final res = await Future.wait<Object>([
              _accrualsOf(id, monthStart, now, force),
              rateCardsOf(id, force: force),
              groupsOf(id, force: force),
              _slots.get(
                '$id|${_fmt(now)}|${_fmt(monthEnd)}',
                () => _repo().listScheduleSlots(
                  centerId: id,
                  teacherId: _teacherId(),
                  fromDate: _fmt(now),
                  toDate: _fmt(monthEnd),
                  token: _token(),
                ),
                force: force,
              ),
            ]);
            accrued.addAll(
                (res[0] as List<SalaryAccrual>).map((a) => _line(id, a)));
            final cards = res[1] as List<RateCard>;
            final groups = res[2] as List<TeacherGroup>;
            for (final s in res[3] as List<LessonSlot>) {
              if (s.isConducted) continue;
              final matches = groups.where((g) => g.id == s.groupId);
              final g = matches.isEmpty ? null : matches.first;
              slots.add(ForecastSlot(
                centerId: id,
                centerName: m.tenantName,
                expectedStudents: g?.membersCount ?? 0,
                terms: resolveRate(cards,
                    centerId: id,
                    course: s.courseName,
                    branch: s.branchName,
                    groupId: s.groupId),
              ));
            }
          } catch (e) {
            firstError ??= e;
          }
        }(),
    ]);
    if (firstError != null && accrued.isEmpty && slots.isEmpty) {
      throw firstError!;
    }
    return forecastMonth(accrued: accrued, slots: slots, centerNames: names);
  }

  /// Расписание преподавателя за произвольный период [from..to] по одному или всем его центрам.
  /// Загружает центры параллельно и кеширует слоты на 2 минуты.
  Future<List<CenterLessonSlot>> scheduleAcrossCenters({
    required DateTime from,
    required DateTime to,
    int? centerId,
    bool force = false,
  }) async {
    final f = _fmt(from);
    final t = _fmt(to);
    final centers = [
      for (final m in teacherMemberships())
        if (centerId == null || m.tenantId == centerId) m,
    ];
    final combined = <CenterLessonSlot>[];
    Object? firstError;
    await Future.wait([
      for (final m in centers)
        () async {
          try {
            final list = await _slots.get(
              '${m.tenantId}|$f|$t',
              () => _repo().listScheduleSlots(
                centerId: m.tenantId,
                teacherId: _teacherId(),
                fromDate: f,
                toDate: t,
                token: _token(),
              ),
              force: force,
            );
            for (final slot in list) {
              combined.add(CenterLessonSlot(
                centerId: m.tenantId,
                centerName: m.tenantName,
                slot: slot,
              ));
            }
          } catch (e) {
            firstError ??= e;
          }
        }(),
    ]);
    if (firstError != null && combined.isEmpty && centers.isNotEmpty) {
      throw firstError!;
    }
    combined.sort((a, b) {
      final d = a.slot.date.compareTo(b.slot.date);
      if (d != 0) return d;
      final st = a.slot.startTime.compareTo(b.slot.startTime);
      return st != 0 ? st : a.centerName.compareTo(b.centerName);
    });
    return combined;
  }

  void clear() {
    _branches.clear();
    _groups.clear();
    _cards.clear();
    _accruals.clear();
    _slots.clear();
  }

  String _fmt(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}


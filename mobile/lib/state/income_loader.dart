import '../core/error/api_error.dart';
import '../core/salary/income_filter.dart';
import '../core/salary/salary_calc.dart';
import '../core/salary/salary_statement.dart';
import '../data/models/salary_models.dart';
import '../data/models/salary_statement_models.dart';
import 'app_state.dart';

/// Группа преподавателя для выбора в фильтре «Группа».
class IncomeGroupOption {
  const IncomeGroupOption(
      {required this.id, required this.name, required this.centerId});

  final int id;
  final String name;
  final int centerId;
}

/// Подсказка ставок для подписи «N × ставка».
typedef IncomeTermsOf = RateTerms? Function(SalaryAccrual a);

/// Что загрузить: центры и месяцы. По [periodMonths] грузятся начисления и
/// ручные записи, по [extraMonths] (окно диаграммы «по месяцам» вне периода) —
/// только начисления.
class IncomeLoadRequest {
  const IncomeLoadRequest({
    required this.centerIds,
    required this.periodMonths,
    this.extraMonths = const [],
  });

  final List<int> centerIds;
  final List<YearMonth> periodMonths;
  final List<YearMonth> extraMonths;
}

/// Данные вкладки «Доходы» за запрошенные месяцы и центры.
class IncomeData {
  const IncomeData({
    required this.entries,
    required this.adjustments,
    required this.payoutsByCenter,
    required this.groups,
    required this.termsByCenter,
    this.adjustmentsUnavailable = false,
    this.payoutsUnavailable = false,
  });

  final List<IncomeEntry> entries;
  final List<SalaryAdjustment> adjustments;

  /// Выплаты по центрам (последняя первой не гарантируется).
  final Map<int, List<SalaryPayout>> payoutsByCenter;
  final List<IncomeGroupOption> groups;
  final Map<int, IncomeTermsOf> termsByCenter;

  /// Сервер не отдаёт ручные записи центра (режим API).
  final bool adjustmentsUnavailable;

  /// Сервер не отдаёт выплаты (режим API).
  final bool payoutsUnavailable;
}

/// Выполняет [tasks] не более чем по [limit] одновременно; результаты — в
/// порядке задач. При первой ошибке новые задачи не начинаются, ошибка
/// пробрасывается.
Future<List<T>> runLimited<T>(List<Future<T> Function()> tasks,
    {int limit = 4}) async {
  final results = List<T?>.filled(tasks.length, null);
  var next = 0;
  var failed = false;
  Future<void> worker() async {
    while (!failed) {
      final i = next++;
      if (i >= tasks.length) return;
      try {
        results[i] = await tasks[i]();
      } catch (_) {
        failed = true;
        rethrow;
      }
    }
  }

  final workers = limit < 1 ? 1 : limit;
  await Future.wait([
    for (var w = 0; w < workers && w < tasks.length; w++) worker(),
  ]);
  return results.cast<T>();
}

bool _isNA(Object e) => e is ApiException && e.isNotAvailable;

/// Собирает данные существующими методами репозитория по каждой паре
/// «месяц × центр» (метода «за период» нет), с ограничением параллелизма
/// [maxParallel]. Начисления обязательны (ошибка пробрасывается); ручные
/// записи, выплаты, группы и ставки — дополнения: их отсутствие не ломает экран.
Future<IncomeData> loadIncomeData(
  AppState app,
  IncomeLoadRequest req, {
  int maxParallel = 4,
}) async {
  final centers = req.centerIds.toSet().toList()..sort();
  final periodSet = req.periodMonths.toSet();
  final accrualMonths = <YearMonth>{...periodSet, ...req.extraMonths}.toList()
    ..sort();

  // Группы и ставки: по одному запросу на центр (с кешем сервиса).
  final groups = <IncomeGroupOption>[];
  final idByName = <int, Map<String, int>>{};
  final termsByCenter = <int, IncomeTermsOf>{};
  for (final c in centers) {
    final names = <String, int>{};
    try {
      for (final g in await app.teaching.groupsOf(c)) {
        names[g.name] = g.id;
        groups.add(IncomeGroupOption(id: g.id, name: g.name, centerId: c));
      }
    } catch (_) {
      // Без списка групп фильтр «Группа» просто пуст.
    }
    idByName[c] = names;
    try {
      final cards = await app.teaching.rateCardsOf(c);
      termsByCenter[c] = (a) => resolveRate(
            cards,
            centerId: c,
            course: a.course,
            branch: a.branch,
            groupId: names[accrualGroupName(a)],
          );
    } catch (_) {
      // Ставки — подсказка для подписи; без них показываем число занятий.
    }
  }

  var adjUnavailable = false;
  var payoutsUnavailable = false;

  final accrualTasks = <Future<List<IncomeEntry>> Function()>[
    for (final c in centers)
      for (final m in accrualMonths)
        () async {
          final list = await app.listSalaryAccrualsForMonth(m.year, m.month,
              centerId: c);
          return [
            for (final a in list)
              IncomeEntry(
                centerId: c,
                accrual: a,
                groupId: idByName[c]?[accrualGroupName(a)],
              ),
          ];
        },
  ];
  final adjTasks = <Future<List<SalaryAdjustment>> Function()>[
    for (final c in centers)
      for (final m in periodSet)
        () async {
          try {
            final list =
                await app.listSalaryAdjustments(m.year, m.month, centerId: c);
            return [
              for (final a in list)
                SalaryAdjustment(
                  id: a.id,
                  centerId: a.centerId == 0 ? c : a.centerId,
                  kind: a.kind,
                  amountDirams: a.amountDirams,
                  reason: a.reason,
                  date: a.date,
                ),
            ];
          } catch (e) {
            if (!_isNA(e)) rethrow;
            adjUnavailable = true;
            return const <SalaryAdjustment>[];
          }
        },
  ];
  final payoutTasks = <Future<MapEntry<int, List<SalaryPayout>>> Function()>[
    for (final c in centers)
      () async {
        try {
          return MapEntry(c, await app.listTeacherPayouts(centerId: c));
        } catch (e) {
          if (!_isNA(e)) rethrow;
          payoutsUnavailable = true;
          return MapEntry(c, const <SalaryPayout>[]);
        }
      },
  ];

  final accruals = await runLimited(accrualTasks, limit: maxParallel);
  final adjustments = await runLimited(adjTasks, limit: maxParallel);
  final payouts = await runLimited(payoutTasks, limit: maxParallel);

  return IncomeData(
    entries: [for (final l in accruals) ...l],
    adjustments: [for (final l in adjustments) ...l],
    payoutsByCenter: {for (final e in payouts) e.key: e.value},
    groups: groups,
    termsByCenter: termsByCenter,
    adjustmentsUnavailable: adjUnavailable,
    payoutsUnavailable: payoutsUnavailable,
  );
}

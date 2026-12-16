import '../core/salary/income_filter.dart';
import '../core/salary/salary_statement.dart';
import '../data/models/salary_statement_models.dart';
import 'income_loader.dart';

/// Что показывает вкладка «Доходы» при текущем фильтре.
/// * [statement] — ведомость одного месяца одного центра: статус выплаты, «к выплате»;
/// * [period] — другой период или несколько центров: «Итоги за период» без статуса;
/// * [accrualsOnly] — выбрана группа или схема: только начисления.
enum IncomeViewMode { statement, period, accrualsOnly }

/// Срез данных под фильтр: отфильтрованные начисления, сводка и ведомость.
class IncomeViewModel {
  IncomeViewModel._({
    required this.mode,
    required this.filter,
    required this.data,
    required this.entries,
    required this.summary,
    required this.statement,
  });

  factory IncomeViewModel.build(IncomeFilter filter, IncomeData data) {
    final entries = filterIncomeEntries(data.entries, filter);
    final summary = buildIncomeSummary(
        filter: filter, entries: data.entries, adjustments: data.adjustments);
    final single = filter.centerIds.length == 1 ? filter.centerIds.first : null;
    final termsOf = single == null ? null : data.termsByCenter[single];

    if (filter.isStatementView) {
      final c = single!;
      final st = buildSalaryStatement(
        year: filter.period.start.year,
        month: filter.period.start.month,
        accruals: [
          for (final e in data.entries)
            if (e.centerId == c) e.accrual,
        ],
        adjustments: [
          for (final a in data.adjustments)
            if (a.centerId == c || a.centerId == 0) a,
        ],
        payouts: data.payoutsByCenter[c] ?? const [],
        termsOf: termsOf,
      );
      return IncomeViewModel._(
          mode: IncomeViewMode.statement,
          filter: filter,
          data: data,
          entries: entries,
          summary: summary,
          statement: st);
    }
    return IncomeViewModel._(
      mode: filter.accrualOnly
          ? IncomeViewMode.accrualsOnly
          : IncomeViewMode.period,
      filter: filter,
      data: data,
      entries: entries,
      summary: summary,
      statement: buildPeriodStatement(
          period: filter.period,
          summary: summary,
          entries: entries,
          termsOf: termsOf),
    );
  }

  final IncomeViewMode mode;
  final IncomeFilter filter;
  final IncomeData data;

  /// Начисления по фильтру (период, центры, группа, схема).
  final List<IncomeEntry> entries;
  final IncomeSummary summary;

  /// Для [IncomeViewMode.statement] — настоящая ведомость месяца; иначе —
  /// представление периода (строки по схемам и итоги, без статуса выплаты).
  final SalaryStatement statement;

  /// Начисления без ограничения периодом: окно диаграммы «по месяцам».
  List<IncomeEntry> get entriesAnyPeriod =>
      filterIncomeEntries(data.entries, filter, withPeriod: false);
}

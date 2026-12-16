/// История выплат: по строке на пару «месяц + центр» с разбивкой начислений по
/// схемам (CTR-PAY-030). Чистая логика без Flutter; ведомость месяца строится
/// существующим `buildSalaryStatement`, статус — из `monthPayout`.
///
/// Смысл: выплата — одна сумма за месяц от центра, по схемам её не разбить.
/// Разбивка по схемам относится к начислениям месяца. Поэтому фильтр схемы
/// меняет только «начислено» в строке, а «выплачено» остаётся суммой за весь
/// месяц.
library;

import '../../data/models/salary_models.dart';
import '../../data/models/salary_statement_models.dart';
import 'income_filter.dart';
import 'payout_status.dart';
import 'salary_calc.dart';
import 'salary_statement.dart';

/// Строка истории: один месяц одного центра.
class PayoutHistoryRow {
  const PayoutHistoryRow({
    required this.year,
    required this.month,
    required this.centerId,
    required this.statement,
    required this.bySchemes,
    required this.payoutsKnown,
    this.scheme,
  });

  final int year;
  final int month;
  final int centerId;

  /// Ведомость месяца: начислено, премии, аванс, штрафы, итог, выплаты.
  final SalaryStatement statement;

  /// Начислено по схемам (все ключи [IncomeScheme], 0 если нет).
  final Map<IncomeScheme, int> bySchemes;

  /// Сервер отдаёт выплаты; иначе статус и «выплачено» не показываются.
  final bool payoutsKnown;

  /// Фильтр схемы; null — все.
  final IncomeScheme? scheme;

  YearMonth get yearMonth => YearMonth(year, month);

  /// Начислено: по выбранной схеме или всего за месяц.
  int get accruedDirams =>
      scheme == null ? statement.accruedDirams : (bySchemes[scheme] ?? 0);

  /// К выплате за весь месяц (не зависит от схемы).
  int get payableDirams => statement.payableDirams;

  /// Выплачено за весь месяц (не зависит от схемы).
  int get paidDirams => statement.payout.paid;

  /// Состояние месяца для статуса; null, если выплаты неизвестны.
  StatementState? get state => payoutsKnown ? statement.state : null;

  /// Последняя выплата месяца (дата и способ).
  SalaryPayout? get lastPayout => statement.payout.last;
}

/// Строки истории за [year], новые месяцы первыми, при равном месяце — по
/// центру. В строку попадают месяцы, где есть начисления, ручные записи или
/// выплаты; при [scheme] месяцы без начислений по этой схеме и без выплат
/// скрываются. Будущие месяцы [now] не берутся.
List<PayoutHistoryRow> buildPayoutHistory({
  required int year,
  required DateTime now,
  required Iterable<IncomeEntry> entries,
  required Iterable<SalaryAdjustment> adjustments,
  required Map<int, List<SalaryPayout>> payoutsByCenter,
  required Set<int> centerIds,
  IncomeScheme? scheme,
  bool payoutsKnown = true,
  Map<int, RateTerms? Function(SalaryAccrual a)> termsByCenter = const {},
}) {
  final last = year < now.year ? 12 : (year == now.year ? now.month : 0);
  final centers = centerIds.toList()..sort();
  final out = <PayoutHistoryRow>[];
  for (final c in centers) {
    final cEntries = [
      for (final e in entries)
        if (e.centerId == c) e,
    ];
    final cAdj = [
      for (final a in adjustments)
        if (a.centerId == c || a.centerId == 0) a,
    ];
    final cPayouts = payoutsByCenter[c] ?? const <SalaryPayout>[];
    for (var m = 1; m <= last; m++) {
      final monthEntries = [
        for (final e in cEntries)
          if (e.month == YearMonth(year, m)) e,
      ];
      final st = buildSalaryStatement(
        year: year,
        month: m,
        accruals: [for (final e in monthEntries) e.accrual],
        adjustments: cAdj,
        payouts: cPayouts,
        termsOf: termsByCenter[c],
      );
      if (st.isEmpty && st.payout.payouts.isEmpty) continue;
      final by = sumBySchemes(monthEntries);
      if (scheme != null &&
          (by[scheme] ?? 0) == 0 &&
          st.payout.payouts.isEmpty) {
        continue;
      }
      out.add(PayoutHistoryRow(
        year: year,
        month: m,
        centerId: c,
        statement: st,
        bySchemes: by,
        payoutsKnown: payoutsKnown,
        scheme: scheme,
      ));
    }
  }
  out.sort((a, b) {
    final y = b.yearMonth.compareTo(a.yearMonth);
    return y != 0 ? y : a.centerId.compareTo(b.centerId);
  });
  return out;
}

/// Годы для фильтра: текущий, предыдущий и все годы, за которые есть выплаты;
/// новые первыми, без повторов и будущих.
List<int> historyYearOptions(DateTime now, Iterable<SalaryPayout> payouts) {
  final years = <int>{now.year, now.year - 1};
  for (final p in payouts) {
    final period = parsePayoutPeriod(p.periodLabel);
    final y = period?.year ?? p.paidAt.year;
    if (y <= now.year) years.add(y);
  }
  return years.toList()..sort((a, b) => b.compareTo(a));
}

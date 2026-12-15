import '../../data/models/salary_models.dart';

const List<String> _ruMonths = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь', 'Июль',
  'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
];

/// Подпись периода выплаты: «Декабрь 2026». По ней выплата сопоставляется с месяцем начислений.
String payoutPeriodLabel(int year, int month) => '${_ruMonths[month - 1]} $year';

/// Состояние выплаты за месяц.
/// * [none] — за месяц ничего не начислено, выплачивать нечего;
/// * [awaiting] — начислено, выплат нет;
/// * [partial] — выплачено меньше начисленного;
/// * [paid] — выплачено не меньше начисленного.
enum PayoutState { none, awaiting, partial, paid }

class MonthPayout {
  const MonthPayout({
    required this.state,
    required this.accrued,
    required this.paid,
    this.payouts = const [],
  });

  final PayoutState state;
  final int accrued;
  final int paid;

  /// Выплаты за этот месяц, последняя по дате первой.
  final List<SalaryPayout> payouts;

  /// Сколько ещё не выплачено; не меньше нуля.
  int get remaining => accrued > paid ? accrued - paid : 0;

  /// Последняя выплата месяца (для даты и способа).
  SalaryPayout? get last => payouts.isEmpty ? null : payouts.first;
}

/// Состояние выплаты за [year]-[month] при начислено [accrued] дирамов.
/// Выплаты за один период суммируются (аванс и остаток).
MonthPayout monthPayout({
  required int year,
  required int month,
  required int accrued,
  required List<SalaryPayout> payouts,
}) {
  final label = payoutPeriodLabel(year, month);
  final mine = payouts.where((p) => p.periodLabel == label).toList()
    ..sort((a, b) => b.paidAt.compareTo(a.paidAt));
  final paid = mine.fold<int>(0, (sum, p) => sum + p.amountDirams);
  final PayoutState state;
  if (accrued <= 0 && paid <= 0) {
    state = PayoutState.none;
  } else if (paid <= 0) {
    state = PayoutState.awaiting;
  } else if (paid < accrued) {
    state = PayoutState.partial;
  } else {
    state = PayoutState.paid;
  }
  return MonthPayout(state: state, accrued: accrued, paid: paid, payouts: mine);
}

/// Разбор подписи периода выплаты («Ноябрь 2026») в год и месяц; null, если подпись
/// не в этом формате. Обратная к [payoutPeriodLabel].
({int year, int month})? parsePayoutPeriod(String label) {
  final parts = label.trim().split(RegExp(r'\s+'));
  if (parts.length != 2) return null;
  final month = _ruMonths.indexOf(parts[0]) + 1;
  final year = int.tryParse(parts[1]);
  if (month == 0 || year == null) return null;
  return (year: year, month: month);
}

/// Выплаты одного месяца для списка «История выплат»: сумма, последняя дата и способ.
class PayoutMonthEntry {
  const PayoutMonthEntry({
    required this.year,
    required this.month,
    required this.amountDirams,
    required this.last,
    required this.count,
  });

  final int year;
  final int month;
  final int amountDirams;

  /// Последняя по дате выплата месяца (способ и реквизиты берутся из неё).
  final SalaryPayout last;

  /// Сколько выплат было за месяц (аванс и остаток считаются отдельно).
  final int count;
}

/// Группирует выплаты по месяцам; новые месяцы первыми. Выплаты с нераспознанным
/// периодом относятся к месяцу даты выплаты.
List<PayoutMonthEntry> groupPayoutsByMonth(List<SalaryPayout> payouts) {
  final byMonth = <String, List<SalaryPayout>>{};
  final keys = <String, ({int year, int month})>{};
  for (final p in payouts) {
    final period = parsePayoutPeriod(p.periodLabel) ??
        (year: p.paidAt.year, month: p.paidAt.month);
    final key = '${period.year}-${period.month}';
    keys[key] = period;
    byMonth.putIfAbsent(key, () => []).add(p);
  }
  final out = <PayoutMonthEntry>[];
  for (final e in byMonth.entries) {
    final list = e.value..sort((a, b) => b.paidAt.compareTo(a.paidAt));
    out.add(PayoutMonthEntry(
      year: keys[e.key]!.year,
      month: keys[e.key]!.month,
      amountDirams: list.fold<int>(0, (s, p) => s + p.amountDirams),
      last: list.first,
      count: list.length,
    ));
  }
  out.sort((a, b) {
    final y = b.year.compareTo(a.year);
    return y != 0 ? y : b.month.compareTo(a.month);
  });
  return out;
}

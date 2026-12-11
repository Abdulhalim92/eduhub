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

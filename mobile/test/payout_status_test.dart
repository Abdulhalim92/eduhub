import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/payout_status.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';

SalaryPayout _p(int id, String period, int amount, DateTime at) => SalaryPayout(
      id: id,
      periodLabel: period,
      amountDirams: amount,
      channel: PayoutChannel.cashCenter,
      requisites: '',
      paidAt: at,
    );

void main() {
  final may = [
    _p(1, 'Май 2026', 100, DateTime(2026, 5, 10)),
    _p(2, 'Май 2026', 50, DateTime(2026, 6, 1)),
    _p(3, 'Апрель 2026', 999, DateTime(2026, 5, 2)),
  ];

  MonthPayout calc(int month, int accrued) =>
      monthPayout(year: 2026, month: month, accrued: accrued, payouts: may);

  test('подпись периода', () {
    expect(payoutPeriodLabel(2026, 5), 'Май 2026');
  });

  test('выплаты за период суммируются, свежая первой', () {
    final r = calc(5, 150);
    expect(r.state, PayoutState.paid);
    expect(r.paid, 150);
    expect(r.remaining, 0);
    expect(r.last!.id, 2);
  });

  test('частичная выплата: остаток', () {
    final r = calc(5, 400);
    expect(r.state, PayoutState.partial);
    expect(r.remaining, 250);
  });

  test('ожидает выплаты и «нет начислений»', () {
    expect(calc(3, 500).state, PayoutState.awaiting);
    expect(calc(3, 0).state, PayoutState.none);
  });

  test('выплачено больше начисленного: остаток не отрицательный', () {
    final r = calc(4, 10);
    expect(r.state, PayoutState.paid);
    expect(r.remaining, 0);
  });
}

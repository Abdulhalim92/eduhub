import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/income_filter.dart';
import 'package:liniya_mobile/core/salary/payout_history.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';

IncomeEntry entry(
  int id,
  int amount, {
  String type = 'fixed',
  int center = 1,
  int month = 11,
  int year = 2026,
  bool substitution = false,
}) =>
    IncomeEntry(
      centerId: center,
      groupId: 1,
      accrual: SalaryAccrual(
        id: id,
        teacherId: 1,
        lessonId: id,
        amountDirams: amount,
        schemeType: type,
        detail: 'Группа А · Курс',
        at: DateTime(year, month, 10, 18),
        course: 'Курс',
        substitution: substitution,
      ),
    );

SalaryPayout payout(int amount, String period,
        {int center = 1, int day = 5, int month = 12, int year = 2026}) =>
    SalaryPayout(
      id: amount,
      centerId: center,
      periodLabel: period,
      amountDirams: amount,
      channel: PayoutChannel.cashCenter,
      requisites: '',
      paidAt: DateTime(year, month, day),
    );

SalaryAdjustment adj(int id, AdjustmentKind k, int amount,
        {int month = 11, int center = 1}) =>
    SalaryAdjustment(
        id: id,
        centerId: center,
        kind: k,
        amountDirams: amount,
        reason: 'причина',
        date: DateTime(2026, month, 12, 12));

final now = DateTime(2026, 12, 15);

void main() {
  group('история выплат', () {
    final entries = [
      entry(1, 100000, type: 'fixed'),
      entry(2, 50000, type: 'perhead'),
      entry(3, 30000, type: 'revshare', substitution: true),
      entry(4, 60000, month: 10),
      entry(5, 20000, month: 12),
      entry(6, 70000, center: 2, month: 11),
    ];

    List<PayoutHistoryRow> build({
      Set<int> centers = const {1},
      IncomeScheme? scheme,
      List<SalaryPayout>? payouts,
      List<SalaryAdjustment> adjustments = const [],
      int year = 2026,
      bool known = true,
    }) =>
        buildPayoutHistory(
          year: year,
          now: now,
          entries: entries,
          adjustments: adjustments,
          payoutsByCenter: {
            1: payouts ??
                [
                  payout(120000, 'Ноябрь 2026'),
                  payout(60000, 'Октябрь 2026', month: 11)
                ],
            2: const [],
          },
          centerIds: centers,
          scheme: scheme,
          payoutsKnown: known,
        );

    test('месяцы с данными, новые сверху; пустые месяцы пропущены', () {
      final rows = build();
      expect(rows.map((r) => r.month), [12, 11, 10]);
      expect(rows.every((r) => r.centerId == 1 && r.year == 2026), isTrue);
    });

    test('разбивка по схемам сходится с начислено; замены отдельно', () {
      final r = build().firstWhere((r) => r.month == 11);
      expect(r.statement.accruedDirams, 180000);
      expect(r.bySchemes[IncomeScheme.fixed], 100000);
      expect(r.bySchemes[IncomeScheme.perhead], 50000);
      expect(r.bySchemes[IncomeScheme.substitution], 30000);
      expect(r.bySchemes[IncomeScheme.revshare], 0);
      expect(r.bySchemes.values.fold<int>(0, (a, b) => a + b),
          r.statement.accruedDirams);
      expect(r.accruedDirams, 180000);
    });

    test('статусы: выплачено, частично, ожидает', () {
      final rows = build();
      expect(
          rows.firstWhere((r) => r.month == 11).state, StatementState.partial,
          reason: '120000 из 180000');
      expect(rows.firstWhere((r) => r.month == 10).state, StatementState.paid);
      expect(
          rows.firstWhere((r) => r.month == 12).state, StatementState.awaiting);
      final nov = rows.firstWhere((r) => r.month == 11);
      expect(nov.paidDirams, 120000);
      expect(nov.payableDirams, 180000);
      expect(nov.lastPayout!.amountDirams, 120000);
    });

    test('ручные записи входят в итог месяца своего центра', () {
      final rows = build(adjustments: [
        adj(1, AdjustmentKind.bonus, 10000),
        adj(2, AdjustmentKind.advance, 40000),
        adj(3, AdjustmentKind.penalty, 5000, center: 2),
      ]);
      final nov = rows.firstWhere((r) => r.month == 11);
      expect(nov.statement.bonusDirams, 10000);
      expect(nov.statement.advanceDirams, 40000);
      expect(nov.statement.penaltyDirams, 0);
      expect(nov.payableDirams, 150000);
    });

    test(
        'фильтр схемы: «начислено» по схеме, «выплачено» и «к выплате» без изменений',
        () {
      final all = build().firstWhere((r) => r.month == 11);
      final perhead =
          build(scheme: IncomeScheme.perhead).firstWhere((r) => r.month == 11);
      expect(perhead.accruedDirams, 50000);
      expect(perhead.paidDirams, all.paidDirams);
      expect(perhead.payableDirams, all.payableDirams);
      expect(perhead.statement.payout.payouts.length,
          all.statement.payout.payouts.length);
      expect(perhead.scheme, IncomeScheme.perhead);
    });

    test(
        'фильтр схемы скрывает месяцы без этой схемы и без выплат, выплаты оставляет',
        () {
      final rows = build(scheme: IncomeScheme.perhead);
      // Декабрь: схемы нет, выплат нет — скрыт; октябрь: схемы нет, но есть выплата — остаётся.
      expect(rows.map((r) => r.month), [11, 10]);
      expect(rows.firstWhere((r) => r.month == 10).accruedDirams, 0);
      expect(build(scheme: IncomeScheme.substitution).map((r) => r.month),
          [11, 10]);
    });

    test('месяц только с выплатой, без начислений, остаётся', () {
      final rows = build(payouts: [payout(10000, 'Июль 2026', month: 8)]);
      expect(rows.map((r) => r.month), contains(7));
      final jul = rows.firstWhere((r) => r.month == 7);
      expect(jul.statement.accruedDirams, 0);
      expect(jul.paidDirams, 10000);
    });

    test(
        'несколько центров: по строке на центр, месяц по убыванию, центр по возрастанию',
        () {
      final rows = build(centers: {2, 1});
      expect(rows.map((r) => '${r.month}-${r.centerId}'),
          ['12-1', '11-1', '11-2', '10-1']);
    });

    test(
        'год: прошлый — до 12 месяцев, будущий — ничего; будущие месяцы текущего не берутся',
        () {
      expect(build(year: 2027), isEmpty);
      expect(build(year: 2025), isEmpty);
      final all = buildPayoutHistory(
        year: 2026,
        now: DateTime(2026, 10, 3),
        entries: entries,
        adjustments: const [],
        payoutsByCenter: const {},
        centerIds: const {1},
      );
      expect(all.map((r) => r.month), [10],
          reason: 'ноябрь и декабрь — будущее');
    });

    test('выплаты неизвестны (режим API): статуса нет, начислено есть', () {
      final rows = build(known: false, payouts: const []);
      expect(rows, isNotEmpty);
      expect(rows.every((r) => r.state == null), isTrue);
      expect(rows.first.accruedDirams, greaterThan(0));
    });

    test('пусто: нет данных — нет строк', () {
      expect(
          buildPayoutHistory(
            year: 2026,
            now: now,
            entries: const [],
            adjustments: const [],
            payoutsByCenter: const {},
            centerIds: const {1},
          ),
          isEmpty);
    });

    test('годы фильтра: текущий, прошлый и годы выплат, без повторов и будущих',
        () {
      expect(historyYearOptions(now, const []), [2026, 2025]);
      expect(
          historyYearOptions(now, [
            payout(1, 'Март 2024'),
            payout(1, 'Июнь 2026'),
            payout(1, 'Январь 2030'),
          ]),
          [2026, 2025, 2024]);
    });
  });
}

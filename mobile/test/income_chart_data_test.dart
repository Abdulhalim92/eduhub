import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/income_chart_data.dart';
import 'package:liniya_mobile/core/salary/income_filter.dart';

Map<IncomeScheme, int> schemes(
        {int fixed = 0,
        int perhead = 0,
        int revshare = 0,
        int sub = 0,
        int other = 0}) =>
    {
      IncomeScheme.fixed: fixed,
      IncomeScheme.perhead: perhead,
      IncomeScheme.revshare: revshare,
      IncomeScheme.substitution: sub,
      IncomeScheme.other: other,
    };

IncomeBucket bucket(String label, int amount, {int center = 1}) => IncomeBucket(
    key: '$center|$label',
    label: label,
    centerId: center,
    amountDirams: amount);

int sumPct(Iterable<int> p) => p.fold<int>(0, (a, b) => a + b);

void main() {
  group('allocatePercents', () {
    test('сумма всегда 100 (метод наибольшего остатка)', () {
      for (final amounts in [
        [1, 1, 1],
        [1, 1, 1, 1, 1, 1, 1],
        [333, 333, 334],
        [5000, 2500, 2500],
        [1, 99999],
        [7, 11, 13, 17, 19],
        [100],
      ]) {
        expect(sumPct(allocatePercents(amounts)), 100, reason: '$amounts');
      }
    });

    test('1/1/1 → 34/33/33: лишний процент уходит первому при равных остатках',
        () {
      expect(allocatePercents([1, 1, 1]), [34, 33, 33]);
    });

    test('больший остаток получает процент раньше большего индекса', () {
      // 1/3 = 33.33.., 2/3 = 66.66..: остаток больше у второго.
      expect(allocatePercents([1, 2]), [33, 67]);
    });

    test('нули и пустой список: все нули', () {
      expect(allocatePercents(const []), isEmpty);
      expect(allocatePercents([0, 0]), [0, 0]);
      expect(allocatePercents([0, 5, 0]), [0, 100, 0]);
    });

    test('отрицательные считаются нулём', () {
      expect(allocatePercents([-5, 10]), [0, 100]);
    });
  });

  group('кольцо', () {
    test('нулевой итог → пустой список', () {
      expect(buildIncomeSlices(bySchemes: schemes()), isEmpty);
      expect(buildIncomeSlices(bySchemes: const {}), isEmpty);
    });

    test('один сегмент — 100%', () {
      final s = buildIncomeSlices(bySchemes: schemes(fixed: 12000));
      expect(s.length, 1);
      expect(s.single.kind, IncomeSliceKind.fixed);
      expect(s.single.percent, 100);
      expect(s.single.amountDirams, 12000);
    });

    test(
        'порядок: фикс., подушевая, процент, замены, прочее, премии; нулевые пропущены',
        () {
      final s = buildIncomeSlices(
          bySchemes:
              schemes(fixed: 4000, revshare: 3000, sub: 2000, other: 500),
          bonusDirams: 500);
      expect(s.map((x) => x.kind), [
        IncomeSliceKind.fixed,
        IncomeSliceKind.revshare,
        IncomeSliceKind.substitution,
        IncomeSliceKind.other,
        IncomeSliceKind.bonus,
      ]);
      expect(sumPct(s.map((x) => x.percent)), 100);
      expect(s.map((x) => x.percent), [40, 30, 20, 5, 5]);
    });

    test('премия — сегмент только если она есть', () {
      expect(
          buildIncomeSlices(bySchemes: schemes(fixed: 100))
              .any((x) => x.kind == IncomeSliceKind.bonus),
          isFalse);
      expect(
          buildIncomeSlices(bySchemes: schemes(fixed: 100), bonusDirams: 100)
              .any((x) => x.kind == IncomeSliceKind.bonus),
          isTrue);
    });

    test('округление: три равные части дают 34/33/33 и сумму 100', () {
      final s = buildIncomeSlices(
          bySchemes: schemes(fixed: 100, perhead: 100, revshare: 100));
      expect(s.map((x) => x.percent), [34, 33, 33]);
    });

    test('только премия без начислений — один сегмент', () {
      final s = buildIncomeSlices(bySchemes: schemes(), bonusDirams: 900);
      expect(s.single.kind, IncomeSliceKind.bonus);
      expect(s.single.percent, 100);
    });
  });

  group('полосы', () {
    test('пусто и нули → пусто', () {
      expect(buildTopBars(const []), isEmpty);
      expect(buildTopBars([bucket('А', 0)]), isEmpty);
    });

    test('до пяти — без «Остальные»; порядок по убыванию, ничья — по названию',
        () {
      final bars = buildTopBars([
        bucket('Б', 100),
        bucket('А', 100),
        bucket('В', 300),
      ]);
      expect(bars.map((b) => b.label), ['В', 'А', 'Б']);
      expect(bars.any((b) => b.isOthers), isFalse);
      expect(sumPct(bars.map((b) => b.percent)), 100);
    });

    test('больше пяти: топ-5 и «Остальные» с суммой хвоста; доли дают 100', () {
      final buckets = [
        for (var i = 1; i <= 8; i++) bucket('Г$i', i * 1000),
      ];
      final bars = buildTopBars(buckets, othersLabel: 'Остальные');
      expect(bars.length, 6);
      expect(bars.first.label, 'Г8');
      expect(bars[4].label, 'Г4');
      final others = bars.last;
      expect(others.isOthers, isTrue);
      expect(others.label, 'Остальные');
      expect(others.amountDirams, 1000 + 2000 + 3000);
      expect(sumPct(bars.map((b) => b.percent)), 100);
      expect(bars.fold<int>(0, (a, b) => a + b.amountDirams), 36000);
    });

    test('ровно пять — без хвоста; шесть — хвост из одной группы', () {
      expect(
          buildTopBars([for (var i = 0; i < 5; i++) bucket('Г$i', 100 + i)])
              .length,
          5);
      final six =
          buildTopBars([for (var i = 0; i < 6; i++) bucket('Г$i', 100 + i)]);
      expect(six.length, 6);
      expect(six.last.isOthers, isTrue);
    });
  });

  group('столбцы по месяцам', () {
    test('окно из 6 месяцев через границу года, нули для пустых месяцев', () {
      final w = buildMonthWindow(
        end: const YearMonth(2026, 2),
        byMonth: {
          const YearMonth(2025, 12): 500,
          const YearMonth(2026, 2): 900
        },
        highlighted: {const YearMonth(2026, 2)},
      );
      expect(w.map((b) => b.month.toString()),
          ['2025-09', '2025-10', '2025-11', '2025-12', '2026-01', '2026-02']);
      expect(w.map((b) => b.amountDirams), [0, 0, 0, 500, 0, 900]);
      expect(w.map((b) => b.highlighted),
          [false, false, false, false, false, true]);
    });

    test('идущий месяц помечен, остальные нет', () {
      final w = buildMonthWindow(
        end: const YearMonth(2026, 12),
        byMonth: {const YearMonth(2026, 12): 14500},
        highlighted: {const YearMonth(2026, 12)},
        current: const YearMonth(2026, 12),
      );
      expect(w.map((b) => b.inProgress),
          [false, false, false, false, false, true]);
      final past = buildMonthWindow(
        end: const YearMonth(2026, 10),
        byMonth: const {},
        highlighted: const {},
        current: const YearMonth(2026, 12),
      );
      expect(past.any((b) => b.inProgress), isFalse,
          reason: 'текущего месяца нет в окне');
      expect(
          buildMonthWindow(
              end: const YearMonth(2026, 12),
              byMonth: const {},
              highlighted: const {}).any((b) => b.inProgress),
          isFalse);
    });

    test('подсвечиваются все месяцы периода в окне', () {
      final w = buildMonthWindow(
        end: const YearMonth(2026, 12),
        byMonth: const {},
        highlighted: IncomePeriod.quarter(2026, 4).months.toSet(),
      );
      expect(w.where((b) => b.highlighted).length, 3);
    });

    test('конец окна: конец периода, но не позже текущего месяца', () {
      final now = DateTime(2026, 12, 15);
      expect(chartWindowEnd(IncomePeriod.month(2026, 10), now),
          const YearMonth(2026, 10));
      expect(chartWindowEnd(IncomePeriod.year(2026), now),
          const YearMonth(2026, 12));
      expect(chartWindowEnd(IncomePeriod.year(2027), now),
          const YearMonth(2026, 12));
      expect(
          chartWindowEnd(
              IncomePeriod.range(DateTime(2026, 1, 1), DateTime(2026, 3, 3)),
              now),
          const YearMonth(2026, 3));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/salary_calc.dart';

SalaryLine line(int center, String course, String branch, int amount, DateTime at) =>
    SalaryLine(
      centerId: center,
      centerName: 'Центр $center',
      course: course,
      branch: branch,
      amountDirams: amount,
      at: at,
    );

void main() {
  group('lessonAmountDirams', () {
    test('fixed / perhead / revshare в целых дирамах', () {
      expect(lessonAmountDirams(const RateTerms(type: 'fixed', rateDirams: 8500), 3), 8500);
      expect(lessonAmountDirams(const RateTerms(type: 'perhead', rateDirams: 2000), 5), 10000);
      // 3 × 3333 × 40% = 3999,6 -> целочисленное деление отбрасывает дирамы
      expect(
          lessonAmountDirams(
              const RateTerms(type: 'revshare', percent: 40, lessonPriceDirams: 3333), 3),
          3999);
      expect(lessonAmountDirams(const RateTerms(type: 'perhead', rateDirams: 2000), -2), 0);
      expect(lessonAmountDirams(const RateTerms(type: 'unknown'), 3), 0);
    });
  });

  group('resolveRate: группа → филиал → курс', () {
    const base = RateTerms(type: 'fixed', rateDirams: 8500);
    const branch = RateTerms(type: 'fixed', rateDirams: 7500);
    const group = RateTerms(type: 'perhead', rateDirams: 1000);
    final cards = [
      const RateCard(
        id: 1,
        centerId: 1,
        course: 'Математика',
        terms: base,
        branchOverrides: {'Сино': branch},
        groupOverrides: {77: group},
      ),
    ];
    test('наследование и переопределения', () {
      expect(resolveRate(cards, centerId: 1, course: 'Математика'), base);
      expect(resolveRate(cards, centerId: 1, course: 'Математика', branch: 'Рудаки'), base);
      expect(resolveRate(cards, centerId: 1, course: 'Математика', branch: 'Сино'), branch);
      expect(resolveRate(cards, centerId: 1, course: 'Математика', branch: 'Сино', groupId: 77), group);
      expect(resolveRate(cards, centerId: 1, course: 'Математика', groupId: 5), base);
    });
    test('нет договорённости для другого центра или курса', () {
      expect(resolveRate(cards, centerId: 2, course: 'Математика'), isNull);
      expect(resolveRate(cards, centerId: 1, course: 'Физика'), isNull);
    });
  });

  group('aggregateSalaryHistory', () {
    final lines = [
      line(1, 'Python', 'Рудаки', 6000, DateTime(2026, 11, 3)),
      line(1, 'Python', 'Рудаки', 4000, DateTime(2026, 11, 10)),
      line(1, 'Python', 'Сино', 1, DateTime(2026, 11, 11)),
      line(1, 'Алгебра', 'Рудаки', 8500, DateTime(2026, 11, 12)),
      line(2, 'Английский', 'Исмоили', 7500, DateTime(2026, 11, 20)),
      line(1, 'Python', 'Рудаки', 3000, DateTime(2026, 10, 30)),
    ];
    final res = aggregateSalaryHistory(lines,
        months: lastMonths(DateTime(2026, 12, 4), 3));

    test('месяцы: сначала новые, пустые присутствуют', () {
      expect(res.map((m) => m.key), ['2026-12', '2026-11', '2026-10']);
      expect(res.first.totalDirams, 0);
      expect(res.first.centers, isEmpty);
    });
    test('итоги каждого уровня сходятся, без дрейфа', () {
      final nov = res[1];
      expect(nov.totalDirams, 6000 + 4000 + 1 + 8500 + 7500);
      expect(nov.lessons, 5);
      expect(nov.centers.map((c) => c.centerId), [1, 2],
          reason: 'центры по убыванию суммы');
      final c1 = nov.centers.first;
      expect(c1.totalDirams, 18501);
      expect(c1.courses.map((c) => c.course), ['Python', 'Алгебра']);
      final py = c1.courses.first;
      expect(py.totalDirams, 10001);
      expect(py.branches.map((b) => (b.branch, b.totalDirams, b.lessons)),
          [('Рудаки', 10000, 2), ('Сино', 1, 1)]);
      // сумма дочерних == итог родителя на всех уровнях
      for (final m in res) {
        expect(m.centers.fold<int>(0, (s, c) => s + c.totalDirams), m.totalDirams);
        for (final c in m.centers) {
          expect(c.courses.fold<int>(0, (s, x) => s + x.totalDirams), c.totalDirams);
          for (final co in c.courses) {
            expect(co.branches.fold<int>(0, (s, b) => s + b.totalDirams), co.totalDirams);
          }
        }
      }
    });
    test('граница месяцев: 31 октября и 1 ноября', () {
      final r = aggregateSalaryHistory([
        line(1, 'a', 'b', 100, DateTime(2026, 10, 31, 23, 59)),
        line(1, 'a', 'b', 200, DateTime(2026, 11, 1)),
      ]);
      expect(r.map((m) => (m.key, m.totalDirams)),
          [('2026-11', 200), ('2026-10', 100)]);
    });
    test('большие суммы остаются точными', () {
      final big = aggregateSalaryHistory([
        line(1, 'a', 'b', 9007199254740993, DateTime(2026, 11, 1)),
        line(1, 'a', 'b', 1, DateTime(2026, 11, 2)),
      ]);
      expect(big.single.totalDirams, 9007199254740994);
    });
  });

  group('monthsRange / lastMonths', () {
    test('переход через год', () {
      final m = lastMonths(DateTime(2026, 2, 10), 4);
      expect(m.map((e) => '${e.year}-${e.month}'), ['2026-2', '2026-1', '2025-12', '2025-11']);
      final r = monthsRange(DateTime(2026, 2, 10), 4);
      expect(r.from, DateTime(2025, 11, 1));
      expect(r.to, DateTime(2026, 2, 28));
    });
  });

  group('forecastMonth', () {
    const perhead = RateTerms(type: 'perhead', rateDirams: 2000);
    const fixed = RateTerms(type: 'fixed', rateDirams: 8500);
    test('факт и план разделены; явка 85% с округлением', () {
      final f = forecastMonth(
        accrued: [
          line(1, 'a', 'b', 6000, DateTime(2026, 12, 1)),
          line(1, 'a', 'b', 8500, DateTime(2026, 12, 2)),
        ],
        slots: const [
          // 5 учеников × 85% = 4,25 -> 4 присутствующих -> 8000
          ForecastSlot(centerId: 1, centerName: 'Центр 1', expectedStudents: 5, terms: perhead),
          ForecastSlot(centerId: 1, centerName: 'Центр 1', expectedStudents: 3, terms: fixed),
          ForecastSlot(centerId: 1, centerName: 'Центр 1', expectedStudents: 3, terms: null),
        ],
        centerNames: const {1: 'Центр 1'},
      );
      expect(f.accruedDirams, 14500);
      expect(f.conductedLessons, 2);
      expect(f.plannedLessons, 3);
      expect(f.plannedDirams, 8000 + 8500);
      expect(f.unpricedLessons, 1);
      expect(f.estimatedTotalDirams, 14500 + 16500);
    });
    test('по центрам отдельно и сумма совпадает', () {
      final f = forecastMonth(
        accrued: [line(2, 'a', 'b', 100, DateTime(2026, 12, 1))],
        slots: const [
          ForecastSlot(centerId: 1, centerName: 'Центр 1', expectedStudents: 0, terms: fixed),
        ],
        centerNames: const {1: 'Центр 1', 2: 'Центр 2', 3: 'Центр 3'},
      );
      expect(f.centers.length, 3);
      expect(f.centers.fold<int>(0, (s, c) => s + c.estimatedTotalDirams),
          f.estimatedTotalDirams);
      expect(f.centers.firstWhere((c) => c.centerId == 3).estimatedTotalDirams, 0);
    });
    test('пустой прогноз', () {
      final f = forecastMonth(accrued: const [], slots: const [], centerNames: const {});
      expect(f.estimatedTotalDirams, 0);
      expect(f.centers, isEmpty);
    });
    test('revshare от явки без float-дрейфа', () {
      final f = forecastMonth(
        accrued: const [],
        slots: const [
          ForecastSlot(
            centerId: 1,
            centerName: 'c',
            expectedStudents: 10, // 8,5 -> 9 присутствующих
            terms: RateTerms(type: 'revshare', percent: 35, lessonPriceDirams: 3500),
          ),
        ],
        centerNames: const {1: 'c'},
      );
      expect(f.plannedDirams, (3500 * 9 * 35) ~/ 100);
    });
  });
}

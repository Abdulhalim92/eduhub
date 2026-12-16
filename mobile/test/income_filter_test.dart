import 'package:flutter_test/flutter_test.dart';
import 'package:liniya_mobile/core/salary/income_filter.dart';
import 'package:liniya_mobile/data/models/salary_models.dart';
import 'package:liniya_mobile/data/models/salary_statement_models.dart';

IncomeEntry entry(
  int id,
  int amount, {
  String type = 'fixed',
  String group = 'Группа А',
  int? groupId = 1,
  int center = 1,
  int month = 12,
  int year = 2026,
  int day = 10,
  bool substitution = false,
}) =>
    IncomeEntry(
      centerId: center,
      groupId: groupId,
      accrual: SalaryAccrual(
        id: id,
        teacherId: 1,
        lessonId: id,
        amountDirams: amount,
        schemeType: type,
        detail: '$group · Курс',
        at: DateTime(year, month, day, 18),
        course: 'Курс',
        substitution: substitution,
      ),
    );

SalaryAdjustment adj(int id, AdjustmentKind k, int amount,
        {int month = 12, int year = 2026, int center = 1, int day = 12}) =>
    SalaryAdjustment(
      id: id,
      centerId: center,
      kind: k,
      amountDirams: amount,
      reason: 'причина',
      date: DateTime(year, month, day, 12),
    );

IncomeFilter dec2026(
        {Set<int> centers = const {1}, int? groupId, IncomeScheme? scheme}) =>
    IncomeFilter(
        period: IncomePeriod.month(2026, 12),
        centerIds: centers,
        groupId: groupId,
        scheme: scheme);

void main() {
  group('границы периодов', () {
    test('месяц: февраль високосного и обычного года, декабрь', () {
      expect(IncomePeriod.month(2024, 2).end, DateTime(2024, 2, 29));
      expect(IncomePeriod.month(2026, 2).end, DateTime(2026, 2, 28));
      final dec = IncomePeriod.month(2026, 12);
      expect(dec.start, DateTime(2026, 12, 1));
      expect(dec.end, DateTime(2026, 12, 31));
      expect(dec.months, [const YearMonth(2026, 12)]);
    });

    test('квартал: границы всех четырёх и список месяцев', () {
      expect(IncomePeriod.quarter(2026, 1).end, DateTime(2026, 3, 31));
      expect(IncomePeriod.quarter(2026, 2).start, DateTime(2026, 4, 1));
      expect(IncomePeriod.quarter(2026, 3).end, DateTime(2026, 9, 30));
      final q4 = IncomePeriod.quarter(2026, 4);
      expect(q4.start, DateTime(2026, 10, 1));
      expect(q4.end, DateTime(2026, 12, 31));
      expect(q4.months.length, 3);
      expect(q4.quarterNumber, 4);
    });

    test('год: 12 месяцев', () {
      final y = IncomePeriod.year(2026);
      expect(y.start, DateTime(2026, 1, 1));
      expect(y.end, DateTime(2026, 12, 31));
      expect(y.months.length, 12);
    });

    test('диапазон: границы включительно, перепутанные меняются местами', () {
      final r = IncomePeriod.range(
          DateTime(2026, 12, 15, 23), DateTime(2026, 11, 20, 8));
      expect(r.start, DateTime(2026, 11, 20));
      expect(r.end, DateTime(2026, 12, 15));
      expect(r.contains(DateTime(2026, 12, 15, 23, 59)), isTrue);
      expect(r.contains(DateTime(2026, 11, 20, 0, 0)), isTrue);
      expect(r.contains(DateTime(2026, 11, 19, 23, 59)), isFalse);
      expect(r.contains(DateTime(2026, 12, 16)), isFalse);
      expect(r.months, [const YearMonth(2026, 11), const YearMonth(2026, 12)]);
    });

    test('диапазон длиннее 24 месяцев укорачивается с начала', () {
      final r =
          IncomePeriod.range(DateTime(2020, 1, 1), DateTime(2026, 12, 15));
      expect(r.months.length, kMaxIncomeRangeMonths);
      expect(r.start, DateTime(2025, 1, 1));
      expect(r.end, DateTime(2026, 12, 15));
    });

    test('сдвиг: месяц через год, квартал через год, год', () {
      expect(IncomePeriod.month(2026, 1).shifted(-1),
          IncomePeriod.month(2025, 12));
      expect(
          IncomePeriod.month(2026, 12).shifted(1), IncomePeriod.month(2027, 1));
      expect(IncomePeriod.quarter(2026, 1).shifted(-1),
          IncomePeriod.quarter(2025, 4));
      expect(IncomePeriod.quarter(2026, 4).shifted(1),
          IncomePeriod.quarter(2027, 1));
      expect(IncomePeriod.year(2026).shifted(-2), IncomePeriod.year(2024));
      final r = IncomePeriod.range(DateTime(2026, 1, 1), DateTime(2026, 1, 5));
      expect(r.shifted(1), r);
    });

    test('«один целый месяц»: месяц и диапазон на весь месяц — да, часть — нет',
        () {
      expect(IncomePeriod.month(2026, 12).isFullSingleMonth, isTrue);
      expect(IncomePeriod.quarter(2026, 4).isFullSingleMonth, isFalse);
      expect(
          IncomePeriod.range(DateTime(2026, 12, 1), DateTime(2026, 12, 31))
              .isFullSingleMonth,
          isTrue);
      expect(
          IncomePeriod.range(DateTime(2026, 12, 1), DateTime(2026, 12, 15))
              .isFullSingleMonth,
          isFalse);
      expect(
          IncomePeriod.range(DateTime(2026, 11, 30), DateTime(2026, 12, 31))
              .isFullSingleMonth,
          isFalse);
    });

    test('YearMonth: сдвиг и порядок', () {
      expect(const YearMonth(2026, 1).plus(-1), const YearMonth(2025, 12));
      expect(const YearMonth(2026, 11).plus(14), const YearMonth(2028, 1));
      expect(const YearMonth(2026, 3) < const YearMonth(2026, 4), isTrue);
      expect(const YearMonth(2026, 12).lastDay, DateTime(2026, 12, 31));
    });
  });

  group('фильтр', () {
    test('умолчание: текущий месяц и текущий центр; равенство и режим', () {
      final f = IncomeFilter.initial(DateTime(2026, 12, 15), 3);
      expect(f.period, IncomePeriod.month(2026, 12));
      expect(f.centerIds, {3});
      expect(f.isStatementView, isTrue);
      expect(f.accrualOnly, isFalse);
      expect(f, IncomeFilter.initial(DateTime(2026, 12, 1), 3));
      expect(f == f.copyWith(centerIds: {3, 4}), isFalse);
      expect(f.copyWith(groupId: 5).isStatementView, isFalse);
      expect(f.copyWith(scheme: IncomeScheme.fixed).accrualOnly, isTrue);
      expect(f.copyWith(centerIds: {1, 2}).isStatementView, isFalse);
      expect(f.copyWith(period: IncomePeriod.quarter(2026, 4)).isStatementView,
          isFalse);
      expect(f.copyWith(groupId: 5).copyWith(clearGroup: true), f);
    });

    test(
        'классификация схем: замена — отдельная схема, неизвестный тип — «прочее»',
        () {
      expect(entry(1, 1, type: 'fixed').scheme, IncomeScheme.fixed);
      expect(entry(1, 1, type: 'perhead').scheme, IncomeScheme.perhead);
      expect(entry(1, 1, type: 'revshare').scheme, IncomeScheme.revshare);
      expect(entry(1, 1, type: 'revshare', substitution: true).scheme,
          IncomeScheme.substitution);
      expect(entry(1, 1, type: 'x').scheme, IncomeScheme.other);
    });

    final entries = [
      entry(1, 10000, type: 'fixed', group: 'А', groupId: 1),
      entry(2, 5000, type: 'perhead', group: 'Б', groupId: 2),
      entry(3, 7000, type: 'revshare', group: 'А', groupId: 1),
      entry(4, 3000, type: 'fixed', group: 'Б', groupId: 2, substitution: true),
      entry(5, 9000, center: 2, group: 'В', groupId: 3),
      entry(6, 4000, month: 11, group: 'А', groupId: 1),
      entry(7, 2000, month: 12, day: 31, group: 'А', groupId: 1),
      entry(8, 1000, month: 1, year: 2027, day: 1, group: 'А', groupId: 1),
    ];

    test(
        'период и центр: границы месяца включены, чужой центр и соседний месяц — нет',
        () {
      final r = filterIncomeEntries(entries, dec2026());
      expect(r.map((e) => e.accrual.id), [1, 2, 3, 4, 7]);
      expect(
          filterIncomeEntries(entries, dec2026(centers: {2}))
              .map((e) => e.accrual.id),
          [5]);
      expect(filterIncomeEntries(entries, dec2026(centers: {1, 2})).length, 6);
      expect(filterIncomeEntries(entries, dec2026(centers: {9})), isEmpty);
    });

    test('смена периода: квартал и год захватывают соседние месяцы', () {
      final q =
          IncomeFilter(period: IncomePeriod.quarter(2026, 4), centerIds: {1});
      expect(filterIncomeEntries(entries, q).map((e) => e.accrual.id),
          [1, 2, 3, 4, 6, 7]);
      final y = IncomeFilter(period: IncomePeriod.year(2027), centerIds: {1});
      expect(filterIncomeEntries(entries, y).map((e) => e.accrual.id), [8]);
    });

    test('группа и схема: схема «Замены» — только замены; фикс. без замен', () {
      expect(
          filterIncomeEntries(entries, dec2026(groupId: 1))
              .map((e) => e.accrual.id),
          [1, 3, 7]);
      expect(
          filterIncomeEntries(
                  entries, dec2026(scheme: IncomeScheme.substitution))
              .map((e) => e.accrual.id),
          [4]);
      expect(
          filterIncomeEntries(entries, dec2026(scheme: IncomeScheme.fixed))
              .map((e) => e.accrual.id),
          [1, 7]);
      expect(
          filterIncomeEntries(
              entries, dec2026(scheme: IncomeScheme.perhead, groupId: 1)),
          isEmpty);
    });

    test('без периода: окно диаграммы берёт все месяцы выбранных центров', () {
      final r = filterIncomeEntries(entries, dec2026(), withPeriod: false);
      expect(r.map((e) => e.accrual.id), [1, 2, 3, 4, 6, 7, 8]);
    });
  });

  group('агрегирование', () {
    final entries = [
      entry(1, 10000, type: 'fixed', group: 'А', groupId: 1),
      entry(2, 5000, type: 'perhead', group: 'Б', groupId: 2),
      entry(3, 7000, type: 'revshare', group: 'А', groupId: 1),
      entry(4, 3000, type: 'fixed', group: 'Б', groupId: 2, substitution: true),
      entry(5, 9000, center: 2, group: 'А', groupId: 3),
      entry(6, 4000, month: 11),
    ];

    test('по схемам: все ключи есть, замены отдельно, сумма сходится', () {
      final m = sumBySchemes(entries);
      expect(m[IncomeScheme.fixed], 23000,
          reason: '10000 + 9000 (центр 2) + 4000 (ноябрь)');
      expect(m[IncomeScheme.perhead], 5000);
      expect(m[IncomeScheme.revshare], 7000);
      expect(m[IncomeScheme.substitution], 3000);
      expect(m[IncomeScheme.other], 0);
      expect(m.values.fold<int>(0, (a, b) => a + b), sumIncomeEntries(entries));
      expect(sumBySchemes(const []).values.every((v) => v == 0), isTrue);
    });

    test(
        'по группам: убывание, ничья — по названию, одноимённые группы разных центров раздельно',
        () {
      final b = sumByGroup(entries);
      expect(b.map((x) => '${x.centerId}|${x.label}|${x.amountDirams}'),
          ['1|А|17000', '2|А|9000', '1|Б|8000', '1|Группа А|4000']);
      final tie = sumByGroup([
        entry(1, 100, group: 'Я', groupId: 1),
        entry(2, 100, group: 'А', groupId: 2),
        entry(3, 100, group: 'Б', groupId: 3, center: 2),
      ]);
      expect(tie.map((x) => x.label), ['А', 'Б', 'Я']);
    });

    test('по центрам и месяцам', () {
      expect(sumByCenter(entries), {1: 29000, 2: 9000});
      expect(sumByMonth(entries), {
        const YearMonth(2026, 12): 34000,
        const YearMonth(2026, 11): 4000,
      });
      expect(sumByCenter(const []), isEmpty);
    });
  });

  group('итог периода', () {
    final entries = [
      entry(1, 100000),
      entry(2, 50000, group: 'Б', groupId: 2),
      entry(3, 80000, center: 2),
      entry(4, 20000, month: 11),
    ];
    final adjustments = [
      adj(1, AdjustmentKind.bonus, 10000),
      adj(2, AdjustmentKind.advance, 30000),
      adj(3, AdjustmentKind.penalty, 5000),
      adj(4, AdjustmentKind.bonus, 7000, center: 2),
      adj(5, AdjustmentKind.advance, 4000, month: 11),
      adj(6, AdjustmentKind.bonus, 1000, center: 0),
    ];

    test(
        'начислено + премии − аванс − штрафы, записи только своего периода и центра',
        () {
      final s = buildIncomeSummary(
          filter: dec2026(), entries: entries, adjustments: adjustments);
      expect(s.accruedDirams, 150000);
      expect(s.lessons, 2);
      expect(s.bonusDirams, 11000,
          reason: 'запись с центром 0 относится к выбранному центру');
      expect(s.advanceDirams, 30000);
      expect(s.penaltyDirams, 5000);
      expect(s.totalDirams, 126000);
      expect(s.payableDirams, 126000);
      expect(s.showManual, isTrue);
    });

    test('смена центра меняет и начисления, и ручные записи', () {
      final s = buildIncomeSummary(
          filter: dec2026(centers: {2}),
          entries: entries,
          adjustments: adjustments);
      expect(s.accruedDirams, 80000);
      expect(s.bonusDirams, 8000);
      expect(s.advanceDirams, 0);
      expect(s.totalDirams, 88000);
      final all = buildIncomeSummary(
          filter: dec2026(centers: {1, 2}),
          entries: entries,
          adjustments: adjustments);
      expect(all.accruedDirams, 230000);
      expect(all.bonusDirams, 18000);
    });

    test('квартал: ноябрь входит, аванс ноября учтён', () {
      final f =
          IncomeFilter(period: IncomePeriod.quarter(2026, 4), centerIds: {1});
      final s = buildIncomeSummary(
          filter: f, entries: entries, adjustments: adjustments);
      expect(s.accruedDirams, 170000);
      expect(s.advanceDirams, 34000);
    });

    test(
        'группа или схема: ручные записи и итог не показываются, только начислено',
        () {
      for (final f in [
        dec2026(groupId: 1),
        dec2026(scheme: IncomeScheme.fixed)
      ]) {
        final s = buildIncomeSummary(
            filter: f, entries: entries, adjustments: adjustments);
        expect(s.showManual, isFalse);
        expect(s.adjustments, isEmpty);
        expect(s.totalDirams, isNull);
        expect(s.payableDirams, isNull);
        expect(s.bonusDirams + s.advanceDirams + s.penaltyDirams, 0);
      }
      final g = buildIncomeSummary(
          filter: dec2026(groupId: 2),
          entries: entries,
          adjustments: adjustments);
      expect(g.accruedDirams, 50000);
    });

    test('аванс больше начисленного: итог отрицательный, к выплате 0', () {
      final s = buildIncomeSummary(
        filter: dec2026(),
        entries: [entry(1, 10000)],
        adjustments: [adj(1, AdjustmentKind.advance, 25000)],
      );
      expect(s.totalDirams, -15000);
      expect(s.payableDirams, 0);
      expect(s.overdrawnDirams, 15000);
    });

    test('пустые данные: нули, не падает', () {
      final s = buildIncomeSummary(
          filter: dec2026(), entries: const [], adjustments: const []);
      expect(s.accruedDirams, 0);
      expect(s.totalDirams, 0);
      expect(s.payableDirams, 0);
      expect(s.adjustments, isEmpty);
    });

    test('представление периода собирает строки по схемам за несколько месяцев',
        () {
      final f =
          IncomeFilter(period: IncomePeriod.quarter(2026, 4), centerIds: {1});
      final s = buildIncomeSummary(
          filter: f, entries: entries, adjustments: adjustments);
      final filtered = filterIncomeEntries(entries, f);
      final st =
          buildPeriodStatement(period: f.period, summary: s, entries: filtered);
      expect(st.accruedDirams, 170000);
      expect(st.lines.fold<int>(0, (a, l) => a + l.amountDirams), 170000);
      expect(st.netDirams, s.totalDirams);
      expect(st.lessons, 3);
    });
  });
}

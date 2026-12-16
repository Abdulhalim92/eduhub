/// Фильтры и свёртки вкладки «Доходы» преподавателя (CTR-PAY-010, 020, 030).
///
/// Чистая логика без Flutter: периоды, фильтрация начислений, агрегирование по
/// схемам, группам, центрам и месяцам, итог периода. Деньги — только целые
/// дирамы.
///
/// Смысл фильтров. Выплата — одна сумма за месяц от центра, по схемам её не
/// разбить. Начислено по схемам — разбивка внутри месяца. Поэтому фильтры
/// «группа» и «схема» относятся только к начислениям; ручные записи центра
/// (премия, аванс, штраф) зависят только от периода и центров.
library;

import '../../data/models/salary_models.dart';
import '../../data/models/salary_statement_models.dart';
import 'payout_status.dart';
import 'salary_calc.dart';
import 'salary_statement.dart';

/// Не больше стольких месяцев берёт произвольный диапазон: дальше запросов
/// «месяц × центр» становится слишком много.
const int kMaxIncomeRangeMonths = 24;

/// Месяц календаря. Сравнивается и сортируется по хронологии.
class YearMonth implements Comparable<YearMonth> {
  const YearMonth(this.year, this.month);

  factory YearMonth.of(DateTime d) => YearMonth(d.year, d.month);

  final int year;
  final int month;

  int get _index => year * 12 + month - 1;

  /// Месяц, сдвинутый на [n] месяцев (может быть отрицательным).
  YearMonth plus(int n) {
    final i = _index + n;
    return YearMonth(i ~/ 12, i % 12 + 1);
  }

  DateTime get firstDay => DateTime(year, month, 1);
  DateTime get lastDay => DateTime(year, month + 1, 0);

  @override
  int compareTo(YearMonth other) => _index.compareTo(other._index);

  bool operator <(YearMonth o) => _index < o._index;
  bool operator >(YearMonth o) => _index > o._index;

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => '$year-${month.toString().padLeft(2, '0')}';
}

/// Вид периода в фильтре.
enum IncomePeriodKind { month, quarter, year, range }

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Период фильтра: границы включительно, время суток не учитывается.
class IncomePeriod {
  const IncomePeriod._(this.kind, this.start, this.end);

  factory IncomePeriod.month(int year, int month) => IncomePeriod._(
      IncomePeriodKind.month,
      DateTime(year, month, 1),
      DateTime(year, month + 1, 0));

  /// [quarter] — от 1 до 4.
  factory IncomePeriod.quarter(int year, int quarter) {
    final q = quarter.clamp(1, 4);
    return IncomePeriod._(IncomePeriodKind.quarter,
        DateTime(year, (q - 1) * 3 + 1, 1), DateTime(year, q * 3 + 1, 0));
  }

  factory IncomePeriod.year(int year) => IncomePeriod._(
      IncomePeriodKind.year, DateTime(year, 1, 1), DateTime(year, 12, 31));

  /// Произвольный диапазон; перепутанные границы меняются местами, а слишком
  /// длинный (больше [kMaxIncomeRangeMonths] месяцев) укорачивается с начала.
  factory IncomePeriod.range(DateTime from, DateTime to) {
    var a = _day(from);
    var b = _day(to);
    if (b.isBefore(a)) {
      final t = a;
      a = b;
      b = t;
    }
    final firstAllowed = YearMonth.of(b).plus(1 - kMaxIncomeRangeMonths);
    if (YearMonth.of(a) < firstAllowed) a = firstAllowed.firstDay;
    return IncomePeriod._(IncomePeriodKind.range, a, b);
  }

  /// Текущий месяц по [now].
  factory IncomePeriod.currentMonth(DateTime now) =>
      IncomePeriod.month(now.year, now.month);

  final IncomePeriodKind kind;
  final DateTime start;
  final DateTime end;

  /// Номер квартала (1–4) начала периода.
  int get quarterNumber => (start.month - 1) ~/ 3 + 1;

  /// Все месяцы, которые затрагивает период, от раннего к позднему.
  List<YearMonth> get months {
    final out = <YearMonth>[];
    var m = YearMonth.of(start);
    final last = YearMonth.of(end);
    while (!(m > last)) {
      out.add(m);
      m = m.plus(1);
    }
    return out;
  }

  /// Период — ровно один календарный месяц целиком: только для него имеют
  /// смысл «к выплате» и статус выплаты.
  bool get isFullSingleMonth {
    final m = YearMonth.of(start);
    return m == YearMonth.of(end) && start.day == 1 && end.day == m.lastDay.day;
  }

  /// Последний месяц периода.
  YearMonth get lastMonth => YearMonth.of(end);

  /// Дата [d] (по местному времени) попадает в период.
  bool contains(DateTime d) {
    final l = _day(d.toLocal());
    return !l.isBefore(start) && !l.isAfter(end);
  }

  /// Период того же вида, сдвинутый на [delta] шагов (месяц, квартал, год).
  /// У диапазона сдвига нет: возвращается он же.
  IncomePeriod shifted(int delta) {
    switch (kind) {
      case IncomePeriodKind.month:
        final m = YearMonth.of(start).plus(delta);
        return IncomePeriod.month(m.year, m.month);
      case IncomePeriodKind.quarter:
        final idx = start.year * 4 + (quarterNumber - 1) + delta;
        return IncomePeriod.quarter(idx ~/ 4, idx % 4 + 1);
      case IncomePeriodKind.year:
        return IncomePeriod.year(start.year + delta);
      case IncomePeriodKind.range:
        return this;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is IncomePeriod &&
      other.kind == kind &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode => Object.hash(kind, start, end);
}

/// Схема вознаграждения для фильтра и диаграмм. Замена — отдельная схема:
/// оплата идёт по схеме заменяющего (CTR-PAY-020), поэтому занятие-замена не
/// входит в «Фиксированную» и другие, а считается отдельно.
enum IncomeScheme { fixed, perhead, revshare, substitution, other }

/// Схемы, доступные в выбор фильтра (без «Прочее»).
const List<IncomeScheme> kIncomeFilterSchemes = [
  IncomeScheme.fixed,
  IncomeScheme.perhead,
  IncomeScheme.revshare,
  IncomeScheme.substitution,
];

/// К какой схеме относится начисление.
IncomeScheme incomeSchemeOf(SalaryAccrual a) {
  if (a.substitution) return IncomeScheme.substitution;
  return switch (a.schemeType) {
    'fixed' => IncomeScheme.fixed,
    'perhead' => IncomeScheme.perhead,
    'revshare' => IncomeScheme.revshare,
    _ => IncomeScheme.other,
  };
}

/// Начисление с контекстом: центр и группа (если группа найдена в списке групп).
class IncomeEntry {
  const IncomeEntry({
    required this.centerId,
    required this.accrual,
    this.groupId,
    String? groupName,
  }) : _groupName = groupName;

  final int centerId;
  final SalaryAccrual accrual;

  /// null — группа по названию из подписи начисления не найдена.
  final int? groupId;
  final String? _groupName;

  String get groupName => _groupName ?? accrualGroupName(accrual);
  int get amountDirams => accrual.amountDirams;
  IncomeScheme get scheme => incomeSchemeOf(accrual);
  YearMonth get month => YearMonth.of(accrual.at.toLocal());
}

/// Фильтр вкладки «Доходы».
class IncomeFilter {
  const IncomeFilter({
    required this.period,
    required this.centerIds,
    this.groupId,
    this.scheme,
  });

  /// Умолчание: текущий месяц и текущий центр.
  factory IncomeFilter.initial(DateTime now, int centerId) => IncomeFilter(
      period: IncomePeriod.currentMonth(now), centerIds: {centerId});

  final IncomePeriod period;

  /// Выбранные центры (не пусто). «Все центры» — это все центры преподавателя.
  final Set<int> centerIds;

  /// Группа; null — все группы. Применяется только к начислениям.
  final int? groupId;

  /// Схема; null — все схемы. Применяется только к начислениям.
  final IncomeScheme? scheme;

  /// Заданы фильтры, относящиеся только к начислениям: тогда ручные записи и
  /// «итого к выплате» не показываются.
  bool get accrualOnly => groupId != null || scheme != null;

  /// Ведомость одного месяца одного центра без фильтров по группе и схеме:
  /// только здесь есть статус выплаты и «к выплате».
  bool get isStatementView =>
      period.isFullSingleMonth && centerIds.length == 1 && !accrualOnly;

  IncomeFilter copyWith({
    IncomePeriod? period,
    Set<int>? centerIds,
    int? groupId,
    IncomeScheme? scheme,
    bool clearGroup = false,
    bool clearScheme = false,
  }) =>
      IncomeFilter(
        period: period ?? this.period,
        centerIds: centerIds ?? this.centerIds,
        groupId: clearGroup ? null : (groupId ?? this.groupId),
        scheme: clearScheme ? null : (scheme ?? this.scheme),
      );

  @override
  bool operator ==(Object other) =>
      other is IncomeFilter &&
      other.period == period &&
      other.groupId == groupId &&
      other.scheme == scheme &&
      other.centerIds.length == centerIds.length &&
      other.centerIds.containsAll(centerIds);

  @override
  int get hashCode =>
      Object.hash(period, groupId, scheme, Object.hashAllUnordered(centerIds));
}

/// Начисления, подходящие под фильтр: период, центры, группа, схема.
/// С [withPeriod] ложным период не проверяется (окно диаграммы «по месяцам»).
List<IncomeEntry> filterIncomeEntries(
    Iterable<IncomeEntry> entries, IncomeFilter f,
    {bool withPeriod = true}) {
  return [
    for (final e in entries)
      if (f.centerIds.contains(e.centerId) &&
          (!withPeriod || f.period.contains(e.accrual.at)) &&
          (f.groupId == null || e.groupId == f.groupId) &&
          (f.scheme == null || e.scheme == f.scheme))
        e,
  ];
}

/// Ручные записи, подходящие под период и центры (группа и схема их не касаются).
/// Запись с неизвестным центром (0) относится к любому выбранному центру.
List<SalaryAdjustment> filterIncomeAdjustments(
    Iterable<SalaryAdjustment> adjustments, IncomeFilter f) {
  final out = [
    for (final a in adjustments)
      if (f.period.contains(a.date) &&
          (a.centerId == 0 || f.centerIds.contains(a.centerId)))
        a,
  ]..sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
  return out;
}

int _sum(Iterable<IncomeEntry> e) =>
    e.fold<int>(0, (s, x) => s + x.amountDirams);

/// Сумма начислений.
int sumIncomeEntries(Iterable<IncomeEntry> entries) => _sum(entries);

/// Начислено по схемам: ключи — все значения [IncomeScheme] (0, если нет).
Map<IncomeScheme, int> sumBySchemes(Iterable<IncomeEntry> entries) {
  final out = {for (final s in IncomeScheme.values) s: 0};
  for (final e in entries) {
    out[e.scheme] = out[e.scheme]! + e.amountDirams;
  }
  return out;
}

/// Сумма по группе (в пределах центра).
class IncomeBucket {
  const IncomeBucket({
    required this.key,
    required this.label,
    required this.centerId,
    required this.amountDirams,
  });

  final String key;
  final String label;
  final int centerId;
  final int amountDirams;
}

/// Начислено по группам: по убыванию суммы, при равенстве — по названию, затем
/// по центру (полный порядок, строки не «прыгают»). Группы с одним названием в
/// разных центрах считаются отдельно.
List<IncomeBucket> sumByGroup(Iterable<IncomeEntry> entries) {
  final sums = <String, int>{};
  final names = <String, String>{};
  final centers = <String, int>{};
  for (final e in entries) {
    final key = '${e.centerId}|${e.groupName}';
    sums[key] = (sums[key] ?? 0) + e.amountDirams;
    names[key] = e.groupName;
    centers[key] = e.centerId;
  }
  final out = [
    for (final k in sums.keys)
      IncomeBucket(
          key: k,
          label: names[k]!,
          centerId: centers[k]!,
          amountDirams: sums[k]!),
  ]..sort(compareBuckets);
  return out;
}

/// Порядок строк диаграмм: сумма по убыванию, затем название, затем центр.
int compareBuckets(IncomeBucket a, IncomeBucket b) {
  final m = b.amountDirams.compareTo(a.amountDirams);
  if (m != 0) return m;
  final n = a.label.compareTo(b.label);
  return n != 0 ? n : a.centerId.compareTo(b.centerId);
}

/// Начислено по центрам (id центра → сумма); центры без начислений не входят.
Map<int, int> sumByCenter(Iterable<IncomeEntry> entries) {
  final out = <int, int>{};
  for (final e in entries) {
    out[e.centerId] = (out[e.centerId] ?? 0) + e.amountDirams;
  }
  return out;
}

/// Начислено по месяцам; месяцы без начислений не входят.
Map<YearMonth, int> sumByMonth(Iterable<IncomeEntry> entries) {
  final out = <YearMonth, int>{};
  for (final e in entries) {
    out[e.month] = (out[e.month] ?? 0) + e.amountDirams;
  }
  return out;
}

/// Итог периода по фильтру.
///
/// Ручные записи и итог есть только когда нет фильтров по группе и схеме
/// ([showManual]); иначе в сводке остаётся одно «начислено».
class IncomeSummary {
  const IncomeSummary({
    required this.accruedDirams,
    required this.lessons,
    required this.showManual,
    required this.bonusDirams,
    required this.advanceDirams,
    required this.penaltyDirams,
    required this.adjustments,
  });

  final int accruedDirams;
  final int lessons;
  final bool showManual;
  final int bonusDirams;
  final int advanceDirams;
  final int penaltyDirams;

  /// Ручные записи периода (пусто, если [showManual] ложно).
  final List<SalaryAdjustment> adjustments;

  /// Начислено + премии − аванс − штрафы; null, если ручные записи не учитываются.
  int? get totalDirams => showManual
      ? statementNet(
          accrued: accruedDirams,
          bonuses: bonusDirams,
          advances: advanceDirams,
          penalties: penaltyDirams)
      : null;

  /// К выплате по итогу периода: не меньше нуля; null, если итог не считается.
  int? get payableDirams {
    final t = totalDirams;
    if (t == null) return null;
    return t > 0 ? t : 0;
  }

  /// Удержано больше начисленного: на сколько; иначе 0.
  int get overdrawnDirams {
    final t = totalDirams;
    return t != null && t < 0 ? -t : 0;
  }
}

/// Сводка периода по [filter]. [entries] и [adjustments] можно передавать
/// «сырыми»: фильтрация внутри.
IncomeSummary buildIncomeSummary({
  required IncomeFilter filter,
  required Iterable<IncomeEntry> entries,
  required Iterable<SalaryAdjustment> adjustments,
}) {
  final accruals = filterIncomeEntries(entries, filter);
  final showManual = !filter.accrualOnly;
  final manual = showManual
      ? filterIncomeAdjustments(adjustments, filter)
      : const <SalaryAdjustment>[];
  int kind(AdjustmentKind k) => manual
      .where((a) => a.kind == k)
      .fold<int>(0, (s, a) => s + a.amountDirams);
  return IncomeSummary(
    accruedDirams: _sum(accruals),
    lessons: accruals.length,
    showManual: showManual,
    bonusDirams: kind(AdjustmentKind.bonus),
    advanceDirams: kind(AdjustmentKind.advance),
    penaltyDirams: kind(AdjustmentKind.penalty),
    adjustments: manual,
  );
}

/// Ведомость-представление периода для блоков «Начислено по схемам» и таблицы
/// итога: строки по схемам и группам из [entries] (уже отфильтрованных).
/// Выплаты не учитываются: у периода нет единого статуса выплаты, поэтому
/// состояние выплаты «нет». [termsOf] подсказывает ставки; для нескольких
/// центров его не передают.
SalaryStatement buildPeriodStatement({
  required IncomePeriod period,
  required IncomeSummary summary,
  required List<IncomeEntry> entries,
  RateTerms? Function(SalaryAccrual a)? termsOf,
}) {
  final net = summary.totalDirams ?? summary.accruedDirams;
  return SalaryStatement(
    year: period.end.year,
    month: period.end.month,
    lines: groupSchemeLines([for (final e in entries) e.accrual],
        termsOf: termsOf),
    adjustments: summary.adjustments,
    accruedDirams: summary.accruedDirams,
    bonusDirams: summary.bonusDirams,
    advanceDirams: summary.advanceDirams,
    penaltyDirams: summary.penaltyDirams,
    netDirams: net,
    lessons: summary.lessons,
    payout: MonthPayout(
        state: PayoutState.none, accrued: net > 0 ? net : 0, paid: 0),
  );
}

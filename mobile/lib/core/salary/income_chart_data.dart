/// Подготовка данных для диаграмм вкладки «Доходы»: сегменты кольца, полосы
/// «по группам» и «по центрам», столбцы «по месяцам». Чистая логика без Flutter,
/// деньги — целые дирамы, проценты — целые и всегда в сумме дают 100.
library;

import 'income_filter.dart';

/// Сколько полос показывать до «Остальные».
const int kIncomeTopBars = 5;

/// Сколько последних месяцев показывает диаграмма «по месяцам».
const int kIncomeMonthWindow = 6;

/// Доли целыми процентами методом наибольшего остатка: сумма всегда 100
/// (если сумма значений положительна). Равные остатки делят «лишние» проценты
/// в порядке индексов. Отрицательные значения считаются нулём.
List<int> allocatePercents(List<int> amounts) {
  final vals = [for (final a in amounts) a > 0 ? a : 0];
  final total = vals.fold<int>(0, (s, v) => s + v);
  if (total <= 0) return List<int>.filled(amounts.length, 0);
  final base = [for (final v in vals) v * 100 ~/ total];
  final rest = [for (final v in vals) v * 100 % total];
  var left = 100 - base.fold<int>(0, (s, v) => s + v);
  final order = List<int>.generate(vals.length, (i) => i)
    ..sort((a, b) {
      final r = rest[b].compareTo(rest[a]);
      return r != 0 ? r : a.compareTo(b);
    });
  for (final i in order) {
    if (left <= 0) break;
    if (vals[i] == 0) continue;
    base[i]++;
    left--;
  }
  return base;
}

/// Из чего состоит сегмент кольца.
enum IncomeSliceKind { fixed, perhead, revshare, substitution, other, bonus }

/// Сегмент кольца «Из чего складывается доход».
class IncomeSlice {
  const IncomeSlice(
      {required this.kind, required this.amountDirams, required this.percent});

  final IncomeSliceKind kind;
  final int amountDirams;
  final int percent;
}

/// Сегменты кольца: схемы (фикс., подушевая, процент, замены, прочее) и
/// премии отдельным сегментом (только если [bonusDirams] > 0). Нулевые схемы
/// пропускаются; аванс и штрафы — не сегменты, это удержания. Пустой список,
/// если общая сумма ноль.
List<IncomeSlice> buildIncomeSlices({
  required Map<IncomeScheme, int> bySchemes,
  int bonusDirams = 0,
}) {
  const order = [
    (IncomeScheme.fixed, IncomeSliceKind.fixed),
    (IncomeScheme.perhead, IncomeSliceKind.perhead),
    (IncomeScheme.revshare, IncomeSliceKind.revshare),
    (IncomeScheme.substitution, IncomeSliceKind.substitution),
    (IncomeScheme.other, IncomeSliceKind.other),
  ];
  final kinds = <IncomeSliceKind>[];
  final amounts = <int>[];
  for (final (scheme, kind) in order) {
    final v = bySchemes[scheme] ?? 0;
    if (v > 0) {
      kinds.add(kind);
      amounts.add(v);
    }
  }
  if (bonusDirams > 0) {
    kinds.add(IncomeSliceKind.bonus);
    amounts.add(bonusDirams);
  }
  final pct = allocatePercents(amounts);
  return [
    for (var i = 0; i < kinds.length; i++)
      IncomeSlice(kind: kinds[i], amountDirams: amounts[i], percent: pct[i]),
  ];
}

/// Полоса диаграмм «по группам» и «по центрам».
class IncomeBar {
  const IncomeBar({
    required this.key,
    required this.label,
    required this.amountDirams,
    required this.percent,
    this.isOthers = false,
  });

  final String key;
  final String label;
  final int amountDirams;
  final int percent;

  /// Сводная полоса «Остальные».
  final bool isOthers;
}

/// Топ-[topN] полос по убыванию суммы плюс сводная «Остальные» (если полос
/// больше). [buckets] с нулевой суммой пропускаются. Порядок строгий:
/// сумма, название, центр.
List<IncomeBar> buildTopBars(
  List<IncomeBucket> buckets, {
  int topN = kIncomeTopBars,
  String othersLabel = '',
}) {
  final sorted = [
    for (final b in buckets)
      if (b.amountDirams > 0) b,
  ]..sort(compareBuckets);
  final top = sorted.take(topN).toList();
  final rest = sorted.skip(topN).toList();
  final restSum = rest.fold<int>(0, (s, b) => s + b.amountDirams);
  final amounts = [
    for (final b in top) b.amountDirams,
    if (rest.isNotEmpty) restSum,
  ];
  final pct = allocatePercents(amounts);
  return [
    for (var i = 0; i < top.length; i++)
      IncomeBar(
          key: top[i].key,
          label: top[i].label,
          amountDirams: top[i].amountDirams,
          percent: pct[i]),
    if (rest.isNotEmpty)
      IncomeBar(
          key: 'others',
          label: othersLabel,
          amountDirams: restSum,
          percent: pct[top.length],
          isOthers: true),
  ];
}

/// Столбец диаграммы «по месяцам».
class IncomeMonthBar {
  const IncomeMonthBar(
      {required this.month,
      required this.amountDirams,
      required this.highlighted,
      this.inProgress = false});

  final YearMonth month;
  final int amountDirams;

  /// Месяц входит в выбранный период.
  final bool highlighted;

  /// Месяц ещё идёт (текущий): сумма неполная, столбец рисуется пунктиром.
  final bool inProgress;
}

/// Последний месяц окна диаграммы: конец периода, но не позже текущего месяца.
YearMonth chartWindowEnd(IncomePeriod period, DateTime now) {
  final last = period.lastMonth;
  final cur = YearMonth.of(now);
  return last > cur ? cur : last;
}

/// Окно из [count] последних месяцев, заканчивающееся на [end]. Месяцы без
/// начислений дают столбец нулевой высоты; [highlighted] — месяцы периода;
/// [current] — идущий месяц (его сумма неполная).
List<IncomeMonthBar> buildMonthWindow({
  required YearMonth end,
  required Map<YearMonth, int> byMonth,
  required Set<YearMonth> highlighted,
  YearMonth? current,
  int count = kIncomeMonthWindow,
}) {
  return [
    for (var i = count - 1; i >= 0; i--)
      IncomeMonthBar(
        month: end.plus(-i),
        amountDirams: byMonth[end.plus(-i)] ?? 0,
        highlighted: highlighted.contains(end.plus(-i)),
        inProgress: current != null && end.plus(-i) == current,
      ),
  ];
}

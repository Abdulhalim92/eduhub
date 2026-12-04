/// Чистые расчёты зарплаты преподавателя: ставки, разрешение условий, сводка истории, прогноз.
/// Деньги — только целые дирамы (`int`), никакого `double` (money.md).
library;

/// Условия оплаты: схема и ставки (схемы совпадают с SchemeDTO: fixed | perhead | revshare).
class RateTerms {
  const RateTerms({
    required this.type,
    this.rateDirams = 0,
    this.percent = 0,
    this.lessonPriceDirams = 0,
  });

  final String type; // fixed | perhead | revshare
  final int rateDirams;
  final int percent;
  final int lessonPriceDirams;

  @override
  bool operator ==(Object other) =>
      other is RateTerms &&
      other.type == type &&
      other.rateDirams == rateDirams &&
      other.percent == percent &&
      other.lessonPriceDirams == lessonPriceDirams;

  @override
  int get hashCode => Object.hash(type, rateDirams, percent, lessonPriceDirams);
}

/// Договорённость «центр + курс»: базовые условия, переопределения по филиалу и по группе.
/// Группа наследует условия курса; более узкое правило перекрывает более широкое
/// (группа → филиал → курс).
class RateCard {
  const RateCard({
    required this.id,
    required this.centerId,
    required this.course,
    required this.terms,
    this.branchOverrides = const {},
    this.groupOverrides = const {},
  });

  final int id;
  final int centerId;
  final String course;
  final RateTerms terms;

  /// Название филиала -> условия.
  final Map<String, RateTerms> branchOverrides;

  /// Идентификатор группы -> условия.
  final Map<int, RateTerms> groupOverrides;
}

/// Сумма за одно занятие в дирамах (та же формула, что в начислении на сервере).
/// revshare: `lessonPrice × present × percent / 100` с отбрасыванием копеек (целочисленное деление).
int lessonAmountDirams(RateTerms t, int presentCount) {
  final present = presentCount < 0 ? 0 : presentCount;
  switch (t.type) {
    case 'fixed':
      return t.rateDirams;
    case 'perhead':
      return t.rateDirams * present;
    case 'revshare':
      return (t.lessonPriceDirams * present * t.percent) ~/ 100;
    default:
      return 0;
  }
}

/// Условия для группы: группа → филиал → курс. null — договорённости нет.
RateTerms? resolveRate(
  List<RateCard> cards, {
  required int centerId,
  required String course,
  String branch = '',
  int? groupId,
}) {
  for (final c in cards) {
    if (c.centerId != centerId || c.course != course) continue;
    if (groupId != null && c.groupOverrides.containsKey(groupId)) {
      return c.groupOverrides[groupId];
    }
    if (branch.isNotEmpty && c.branchOverrides.containsKey(branch)) {
      return c.branchOverrides[branch];
    }
    return c.terms;
  }
  return null;
}

/// Одна строка начисления для сводки.
class SalaryLine {
  const SalaryLine({
    required this.centerId,
    required this.centerName,
    required this.course,
    required this.branch,
    required this.amountDirams,
    required this.at,
  });

  final int centerId;
  final String centerName;
  final String course;
  final String branch;
  final int amountDirams;
  final DateTime at;
}

class BranchTotal {
  const BranchTotal(this.branch, this.totalDirams, this.lessons);
  final String branch;
  final int totalDirams;
  final int lessons;
}

class CourseTotal {
  const CourseTotal(this.course, this.totalDirams, this.lessons, this.branches);
  final String course;
  final int totalDirams;
  final int lessons;
  final List<BranchTotal> branches;
}

class CenterTotal {
  const CenterTotal(
      this.centerId, this.centerName, this.totalDirams, this.lessons, this.courses);
  final int centerId;
  final String centerName;
  final int totalDirams;
  final int lessons;
  final List<CourseTotal> courses;
}

class MonthTotal {
  const MonthTotal(this.year, this.month, this.totalDirams, this.lessons, this.centers);
  final int year;
  final int month;
  final int totalDirams;
  final int lessons;
  final List<CenterTotal> centers;

  String get key => '$year-${month.toString().padLeft(2, '0')}';
}

/// Последние [count] месяцев, включая текущий; сначала новые.
List<({int year, int month})> lastMonths(DateTime now, int count) {
  final out = <({int year, int month})>[];
  var y = now.year;
  var m = now.month;
  for (var i = 0; i < count; i++) {
    out.add((year: y, month: m));
    m--;
    if (m == 0) {
      m = 12;
      y--;
    }
  }
  return out;
}

/// Границы диапазона запроса `from`/`to` (включительно) для [count] последних месяцев.
({DateTime from, DateTime to}) monthsRange(DateTime now, int count) {
  final months = lastMonths(now, count);
  final oldest = months.last;
  final newest = months.first;
  final from = DateTime(oldest.year, oldest.month, 1);
  final to = DateTime(newest.year, newest.month + 1, 0); // последний день месяца
  return (from: from, to: to);
}

/// Сводка «месяц → центр → курс → филиал». Месяцы без начислений из [months] присутствуют с нулём.
/// Итоги каждого уровня — сумма дочерних, считаются в целых дирамах.
List<MonthTotal> aggregateSalaryHistory(
  List<SalaryLine> lines, {
  List<({int year, int month})> months = const [],
}) {
  final byMonth = <String, List<SalaryLine>>{};
  String keyOf(int y, int m) => '$y-${m.toString().padLeft(2, '0')}';
  for (final l in lines) {
    final d = l.at.toLocal();
    byMonth.putIfAbsent(keyOf(d.year, d.month), () => []).add(l);
  }
  for (final m in months) {
    byMonth.putIfAbsent(keyOf(m.year, m.month), () => []);
  }

  final result = <MonthTotal>[];
  for (final entry in byMonth.entries) {
    final parts = entry.key.split('-');
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);

    final byCenter = <int, List<SalaryLine>>{};
    for (final l in entry.value) {
      byCenter.putIfAbsent(l.centerId, () => []).add(l);
    }
    final centers = <CenterTotal>[];
    for (final c in byCenter.entries) {
      final byCourse = <String, List<SalaryLine>>{};
      for (final l in c.value) {
        byCourse.putIfAbsent(l.course, () => []).add(l);
      }
      final courses = <CourseTotal>[];
      for (final co in byCourse.entries) {
        final byBranch = <String, List<SalaryLine>>{};
        for (final l in co.value) {
          byBranch.putIfAbsent(l.branch, () => []).add(l);
        }
        final branches = [
          for (final b in byBranch.entries)
            BranchTotal(b.key, _sum(b.value), b.value.length),
        ]..sort((a, b) => b.totalDirams.compareTo(a.totalDirams));
        courses.add(CourseTotal(co.key, _sum(co.value), co.value.length, branches));
      }
      courses.sort((a, b) => b.totalDirams.compareTo(a.totalDirams));
      centers.add(CenterTotal(c.key, c.value.first.centerName, _sum(c.value),
          c.value.length, courses));
    }
    centers.sort((a, b) => b.totalDirams.compareTo(a.totalDirams));
    result.add(MonthTotal(
        year, month, _sum(entry.value), entry.value.length, centers));
  }
  result.sort((a, b) {
    final y = b.year.compareTo(a.year);
    return y != 0 ? y : b.month.compareTo(a.month);
  });
  return result;
}

int _sum(List<SalaryLine> l) => l.fold<int>(0, (s, e) => s + e.amountDirams);

/// Запланированное занятие для прогноза. [terms] == null — для группы нет договорённости.
class ForecastSlot {
  const ForecastSlot({
    required this.centerId,
    required this.centerName,
    required this.expectedStudents,
    required this.terms,
  });

  final int centerId;
  final String centerName;

  /// Состав группы; ожидаемая явка считается от него.
  final int expectedStudents;
  final RateTerms? terms;
}

class CenterForecast {
  const CenterForecast({
    required this.centerId,
    required this.centerName,
    required this.accruedDirams,
    required this.conductedLessons,
    required this.plannedLessons,
    required this.plannedDirams,
    required this.unpricedLessons,
  });

  final int centerId;
  final String centerName;
  final int accruedDirams;
  final int conductedLessons;
  final int plannedLessons;
  final int plannedDirams;

  /// Плановые занятия без договорённости: в оценку не входят.
  final int unpricedLessons;

  int get estimatedTotalDirams => accruedDirams + plannedDirams;
}

class MonthForecast {
  const MonthForecast(this.centers);
  final List<CenterForecast> centers;

  int get accruedDirams => centers.fold(0, (s, c) => s + c.accruedDirams);
  int get plannedDirams => centers.fold(0, (s, c) => s + c.plannedDirams);
  int get conductedLessons => centers.fold(0, (s, c) => s + c.conductedLessons);
  int get plannedLessons => centers.fold(0, (s, c) => s + c.plannedLessons);
  int get unpricedLessons => centers.fold(0, (s, c) => s + c.unpricedLessons);
  int get estimatedTotalDirams => accruedDirams + plannedDirams;
}

/// Прогноз месяца: фактическое начисление ([accrued], только проведённые занятия)
/// плюс оценка запланированных занятий. Ожидаемая явка = состав × [attendancePct] / 100
/// (округление к ближайшему целому). Это оценка, не гарантия: реальная сумма зависит от явки.
MonthForecast forecastMonth({
  required List<SalaryLine> accrued,
  required List<ForecastSlot> slots,
  required Map<int, String> centerNames,
  int attendancePct = 85,
}) {
  final ids = <int>{
    ...centerNames.keys,
    ...accrued.map((e) => e.centerId),
    ...slots.map((e) => e.centerId),
  };
  final out = <CenterForecast>[];
  for (final id in ids) {
    final acc = accrued.where((l) => l.centerId == id).toList();
    final sl = slots.where((s) => s.centerId == id).toList();
    var planned = 0;
    var unpriced = 0;
    for (final s in sl) {
      final t = s.terms;
      if (t == null) {
        unpriced++;
        continue;
      }
      final present = (s.expectedStudents * attendancePct + 50) ~/ 100;
      planned += lessonAmountDirams(t, present);
    }
    out.add(CenterForecast(
      centerId: id,
      centerName: centerNames[id] ??
          (acc.isNotEmpty
              ? acc.first.centerName
              : (sl.isNotEmpty ? sl.first.centerName : '#$id')),
      accruedDirams: _sum(acc),
      conductedLessons: acc.length,
      plannedLessons: sl.length,
      plannedDirams: planned,
      unpricedLessons: unpriced,
    ));
  }
  out.sort((a, b) => a.centerName.compareTo(b.centerName));
  return MonthForecast(out);
}

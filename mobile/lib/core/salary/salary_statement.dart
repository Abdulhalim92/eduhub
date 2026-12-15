/// Чистый расчёт ведомости преподавателя за месяц (CTR-PAY-010, 020, 030).
/// Деньги — только целые дирамы, никакого `double`.
library;

import '../../data/models/salary_models.dart';
import '../../data/models/salary_statement_models.dart';
import 'payout_status.dart';
import 'salary_calc.dart';

/// Итог к выплате: начислено + премии − аванс − штрафы. Все слагаемые передаются
/// неотрицательными; знак задаёт эта формула.
int statementNet({
  required int accrued,
  required int bonuses,
  required int advances,
  required int penalties,
}) =>
    accrued + bonuses - advances - penalties;

/// Название группы из подписи начисления («Группа · Курс» → «Группа»).
/// Подписи без разделителя берутся целиком; пустая — по названию курса.
String accrualGroupName(SalaryAccrual a) {
  final head = a.detail.split(' · ').first.trim();
  if (head.isNotEmpty) return head;
  return a.course.trim();
}

int _schemeOrder(String type) => switch (type) {
      'fixed' => 0,
      'perhead' => 1,
      'revshare' => 2,
      _ => 3,
    };

/// Группирует начисления по паре «схема + группа». [termsOf] (если задан)
/// подсказывает ставки: ставка за ученика и процент берутся только когда тип
/// условий совпадает с типом начисления.
List<SchemeLine> groupSchemeLines(
  List<SalaryAccrual> accruals, {
  RateTerms? Function(SalaryAccrual a)? termsOf,
}) {
  final groups = <String, List<SalaryAccrual>>{};
  for (final a in accruals) {
    groups
        .putIfAbsent('${a.schemeType}|${accrualGroupName(a)}', () => [])
        .add(a);
  }
  final out = <SchemeLine>[];
  for (final list in groups.values) {
    final first = list.first;
    final sum = list.fold<int>(0, (s, a) => s + a.amountDirams);
    final subs = list.where((a) => a.substitution).length;
    final terms = termsOf?.call(first);
    final matching = terms != null && terms.type == first.schemeType;
    int? unit;
    int? visits;
    int? percent;
    switch (first.schemeType) {
      case 'fixed':
        final u = list.first.amountDirams;
        if (list.every((a) => a.amountDirams == u)) unit = u;
      case 'perhead':
        if (matching && terms.rateDirams > 0) {
          unit = terms.rateDirams;
          if (sum % terms.rateDirams == 0) visits = sum ~/ terms.rateDirams;
        }
      case 'revshare':
        if (matching) percent = terms.percent;
    }
    out.add(SchemeLine(
      schemeType: first.schemeType,
      groupName: accrualGroupName(first),
      course: first.course,
      lessons: list.length,
      amountDirams: sum,
      substitutions: subs,
      unitDirams: unit,
      visits: visits,
      percent: percent,
    ));
  }
  out.sort((a, b) {
    final t = _schemeOrder(a.schemeType).compareTo(_schemeOrder(b.schemeType));
    if (t != 0) return t;
    final m = b.amountDirams.compareTo(a.amountDirams);
    return m != 0 ? m : a.groupName.compareTo(b.groupName);
  });
  return out;
}

bool _inMonth(DateTime d, int year, int month) {
  final l = d.toLocal();
  return l.year == year && l.month == month;
}

/// Ведомость за [year]-[month] по начислениям, ручным записям и выплатам центра.
/// В ведомость входят только записи самого месяца (остальные игнорируются).
/// Статус выплаты считается от итога к выплате: нет выплат — «ожидает», меньше
/// итога — «частично», не меньше — «выплачено».
SalaryStatement buildSalaryStatement({
  required int year,
  required int month,
  required List<SalaryAccrual> accruals,
  required List<SalaryAdjustment> adjustments,
  required List<SalaryPayout> payouts,
  RateTerms? Function(SalaryAccrual a)? termsOf,
}) {
  final inMonth = [
    for (final a in accruals)
      if (_inMonth(a.at, year, month)) a,
  ];
  final manual = [
    for (final a in adjustments)
      if (_inMonth(a.date, year, month)) a,
  ]..sort((a, b) {
      final d = a.date.compareTo(b.date);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
  int sumKind(AdjustmentKind k) => manual
      .where((a) => a.kind == k)
      .fold<int>(0, (s, a) => s + a.amountDirams);
  final accrued = inMonth.fold<int>(0, (s, a) => s + a.amountDirams);
  final bonus = sumKind(AdjustmentKind.bonus);
  final advance = sumKind(AdjustmentKind.advance);
  final penalty = sumKind(AdjustmentKind.penalty);
  final net = statementNet(
      accrued: accrued, bonuses: bonus, advances: advance, penalties: penalty);
  return SalaryStatement(
    year: year,
    month: month,
    lines: groupSchemeLines(inMonth, termsOf: termsOf),
    adjustments: manual,
    accruedDirams: accrued,
    bonusDirams: bonus,
    advanceDirams: advance,
    penaltyDirams: penalty,
    netDirams: net,
    lessons: inMonth.length,
    payout: monthPayout(
      year: year,
      month: month,
      accrued: net > 0 ? net : 0,
      payouts: payouts,
    ),
  );
}

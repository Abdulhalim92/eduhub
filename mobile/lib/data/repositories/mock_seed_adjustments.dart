import '../models/salary_statement_models.dart';

/// Ручные записи центра (премии, авансы, штрафы) для демо-ведомости.
///
/// Суммы выводятся из начислений месяца ([accruedDirams]), чтобы по умолчанию
/// итог был положительным: премия около 10% начисленного, аванс около 30%,
/// штраф около 5%, всё округлено до целых сомони. Месяц без начислений (или с
/// совсем малыми) записей не получает. Заведены для центра 1; у остальных
/// центров записей нет. Отрицательный итог демо-данными не покрывается.
/// Детерминированы: зависят от текущей даты и начислений. Суммы в целых дирамах.
List<SalaryAdjustment> buildSeedAdjustments(
  DateTime now,
  int centerId,
  int Function(int year, int month) accruedDirams,
) {
  if (centerId != 1) return const [];

  // Не меньше одного сомони, округление вниз до целых сомони.
  int share(int accrued, int percent) {
    final v = (accrued * percent ~/ 100) ~/ 100 * 100;
    return v < 100 ? 100 : v;
  }

  DateTime at(int back, int wanted) {
    final m = DateTime(now.year, now.month - back, 1);
    final last = DateTime(m.year, m.month + 1, 0).day;
    final cap = back == 0 ? now.day : last;
    final d = wanted > cap ? cap : wanted;
    return DateTime(m.year, m.month, d < 1 ? 1 : d, 12);
  }

  var id = 7000;
  final out = <SalaryAdjustment>[];
  void add(int back, int day, AdjustmentKind k, int amount, String reason) {
    out.add(SalaryAdjustment(
      id: ++id,
      centerId: 1,
      kind: k,
      amountDirams: amount,
      reason: reason,
      date: at(back, day),
    ));
  }

  // Меньше 50 сомони начислено — примеры не заводим (аванс не должен перекрыть начисленное).
  const minAccrued = 5000;
  for (var back = 0; back <= 2; back++) {
    final m = DateTime(now.year, now.month - back, 1);
    final accrued = accruedDirams(m.year, m.month);
    if (accrued < minAccrued) continue;
    switch (back) {
      case 0:
        add(0, 7, AdjustmentKind.advance, share(accrued, 30),
            'Выдан наличными');
        add(0, 12, AdjustmentKind.bonus, share(accrued, 10), 'За открытый урок');
      case 1:
        add(1, 20, AdjustmentKind.advance, share(accrued, 30),
            'Выдан наличными');
        add(1, 28, AdjustmentKind.bonus, share(accrued, 10), 'За итоги месяца');
      default:
        add(2, 9, AdjustmentKind.penalty, share(accrued, 5),
            'Урок не отмечен в срок');
        add(2, 27, AdjustmentKind.bonus, share(accrued, 10),
            'За подготовку к олимпиаде');
    }
  }
  return out;
}

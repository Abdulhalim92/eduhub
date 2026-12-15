import '../../core/salary/salary_calc.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';
import 'mock_seed_groups.dart';

/// Начисления за 6 месяцев по группам, которых нет в базовых данных (по реальным дням занятий).
/// Суммы в дирамах считаются теми же правилами, что и в приложении, по трём схемам оплаты.
/// Статусы: текущий месяц — «начислено», прошлые — «проведено», каждое девятое — «ожидает».
/// В центре 1 текущий месяц не заполняется (его формируют проводимые уроки).
Map<int, List<SalaryAccrual>> buildSeedAccruals(
  DateTime now,
  Map<int, List<TeacherGroup>> groups,
) {
  final out = <int, List<SalaryAccrual>>{};
  final today = DateTime(now.year, now.month, now.day);
  var id = 9000;
  for (final spec in seedGroupSpecs) {
    if (spec.id == 10) continue;
    final g = groups[spec.centerId]!.firstWhere((x) => x.id == spec.id);
    final list = out.putIfAbsent(spec.centerId, () => []);
    for (var back = 0; back <= 5; back++) {
      if (back == 0 && spec.centerId == 1) continue;
      final month = DateTime(now.year, now.month - back, 1);
      final last = DateTime(month.year, month.month + 1, 0).day;
      var i = 0;
      for (var d = 1; d <= last; d++) {
        final day = DateTime(month.year, month.month, d);
        if (!day.isBefore(today)) continue;
        if (!spec.days.contains((day.weekday + 6) % 7)) continue;
        final present = g.students.length - (i % 4) - 1;
        id++;
        list.add(SalaryAccrual(
          id: id,
          teacherId: 1,
          lessonId: 40000 + id,
          amountDirams: lessonAmountDirams(spec.terms, present),
          schemeType: spec.terms.type,
          detail: '${g.name} · ${g.course}',
          at: DateTime(day.year, day.month, day.day,
              int.parse(g.startTime.split(':').first)),
          course: g.course,
          branch: g.branch,
          status: id % 9 == 0
              ? SalaryAccrual.pendingStatus
              : back >= 1
                  ? SalaryAccrual.postedStatus
                  : SalaryAccrual.accruedStatus,
          substitution: id % 17 == 0,
        ));
        i++;
      }
    }
    list.sort((a, b) => b.at.compareTo(a.at));
  }
  return out;
}

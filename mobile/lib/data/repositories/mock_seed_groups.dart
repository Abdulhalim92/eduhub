import '../../core/salary/salary_calc.dart';
import '../models/journal_models.dart';
import '../models/salary_models.dart';
import 'mock_seed_people.dart';

/// Предмет группы: по нему подбираются темы, материалы и задания.
enum SeedSubject { python, web, math, english, russian, admission, chess, robotics }

/// Описание группы демо-данных. Для существующих групп (10, 11, 12, 20, 21, 30)
/// [existing] = true: сохраняются имя, расписание и первые ученики, добавляются остальные.
class SeedGroupSpec {
  const SeedGroupSpec({
    required this.id,
    required this.centerId,
    required this.name,
    required this.course,
    required this.branch,
    required this.days,
    required this.start,
    required this.durationMin,
    required this.size,
    required this.gradeScale,
    required this.terms,
    required this.subject,
    this.existing = false,
  });

  final int id;
  final int centerId;
  final String name;
  final String course;
  final String branch;
  final List<int> days;
  final String start;
  final int durationMin;
  final int size;
  final int gradeScale;
  final RateTerms terms;
  final SeedSubject subject;
  final bool existing;
}

const _wd = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

String _end(String start, int min) {
  final p = start.split(':');
  final t = int.parse(p[0]) * 60 + int.parse(p[1]) + min;
  return '${(t ~/ 60).toString().padLeft(2, '0')}:${(t % 60).toString().padLeft(2, '0')}';
}

/// Группы всех трёх центров согласно прототипу (7 групп).
const List<SeedGroupSpec> seedGroupSpecs = [
  // Сино Академия
  SeedGroupSpec(
    id: 10,
    centerId: 1,
    name: 'Python Junior A2',
    course: 'Python: от переменных до функций',
    branch: 'Филиал Центр (Рудаки)',
    days: [0, 2, 4],
    start: '14:00',
    durationMin: 90,
    size: 8,
    gradeScale: 5,
    terms: RateTerms(type: 'perhead', rateDirams: 2000),
    subject: SeedSubject.python,
    existing: true,
  ),
  SeedGroupSpec(
    id: 11,
    centerId: 1,
    name: 'Алгебра 9-класс Профи',
    course: 'Математика 9 класс: уравнения',
    branch: 'Филиал Центр (Рудаки)',
    days: [1, 3, 5],
    start: '16:30',
    durationMin: 90,
    size: 6,
    gradeScale: 100,
    terms: RateTerms(type: 'fixed', rateDirams: 8500),
    subject: SeedSubject.math,
    existing: true,
  ),
  SeedGroupSpec(
    id: 12,
    centerId: 1,
    name: 'Web Frontend Start (Замена)',
    course: 'Веб-разработка: HTML, CSS и JavaScript',
    branch: 'Филиал Сино (82 мкр)',
    days: [0, 3],
    start: '18:30',
    durationMin: 90,
    size: 5,
    gradeScale: 5,
    terms: RateTerms(type: 'revshare', percent: 40, lessonPriceDirams: 4000),
    subject: SeedSubject.web,
    existing: true,
  ),
  // Умед Плюс
  SeedGroupSpec(
    id: 20,
    centerId: 2,
    name: 'Робототехника Arduino',
    course: 'Робототехника: Arduino',
    branch: 'Умед Плюс · Исмоили Сомони',
    days: [0, 2],
    start: '15:00',
    durationMin: 90,
    size: 7,
    gradeScale: 5,
    terms: RateTerms(type: 'perhead', rateDirams: 2500),
    subject: SeedSubject.robotics,
    existing: true,
  ),
  SeedGroupSpec(
    id: 21,
    centerId: 2,
    name: 'Python Kids',
    course: 'Python для начинающих',
    branch: 'Умед Плюс · Фирдавси',
    days: [1, 3],
    start: '17:00',
    durationMin: 90,
    size: 6,
    gradeScale: 5,
    terms: RateTerms(type: 'fixed', rateDirams: 12000),
    subject: SeedSubject.python,
    existing: true,
  ),
  // Ориён Лингва
  SeedGroupSpec(
    id: 30,
    centerId: 3,
    name: 'English A1–A2',
    course: 'Английский язык: A1–A2',
    branch: 'Ориён Лингва · Шохмансур',
    days: [0, 2, 4],
    start: '13:00',
    durationMin: 90,
    size: 9,
    gradeScale: 5,
    terms: RateTerms(type: 'revshare', percent: 35, lessonPriceDirams: 3500),
    subject: SeedSubject.english,
    existing: true,
  ),
  SeedGroupSpec(
    id: 31,
    centerId: 3,
    name: 'English B1 (Замена)',
    course: 'Английский язык B1',
    branch: 'Ориён Лингва · Худжанд',
    days: [1, 3],
    start: '16:30',
    durationMin: 90,
    size: 5,
    gradeScale: 5,
    terms: RateTerms(type: 'perhead', rateDirams: 2600),
    subject: SeedSubject.english,
    existing: true,
  ),
];

/// Новые филиалы в Худжанде, Бохтаре и Кулябе (координаты городов).
const Map<int, List<BranchPoint>> seedExtraBranches = {
  1: [
    BranchPoint(name: 'Сино Академия · Худжанд', address: 'ул. Ленина, 12, Худжанд', lat: 40.2826, lng: 69.6220),
  ],
  2: [
    BranchPoint(name: 'Умед Плюс · Бохтар', address: 'ул. Айни, 8, Бохтар', lat: 37.8363, lng: 68.7803),
  ],
  3: [
    BranchPoint(name: 'Ориён Лингва · Худжанд', address: 'ул. Горького, 31, Худжанд', lat: 40.2860, lng: 69.6271),
    BranchPoint(name: 'Ориён Лингва · Куляб', address: 'ул. Сомони, 19, Куляб', lat: 37.9114, lng: 69.7822),
  ],
};

/// Готовые группы с полными списками учеников и связанные настройки: схемы оплаты, бюджеты баллов.
class SeedGroups {
  SeedGroups(Map<int, List<TeacherGroup>> existing) {
    for (final spec in seedGroupSpecs) {
      final base = existing[spec.centerId]?.where((g) => g.id == spec.id);
      final old = (base == null || base.isEmpty) ? null : base.first;
      final students = <GroupStudent>[...?old?.students];
      final names = {for (final s in students) s.name};
      var k = students.length;
      var guard = 0;
      while (students.length < spec.size && guard++ < 500) {
        final name = SeedPeople.student(k, salt: spec.id);
        k++;
        if (!names.add(name)) continue;
        final idx = students.length;
        students.add(GroupStudent(
          id: studentId(spec.id, idx),
          name: name,
          coin: 20 + (idx * 37 + spec.id * 11) % 300,
        ));
      }
      final group = TeacherGroup(
        id: spec.id,
        name: old?.name ?? spec.name,
        course: old?.course ?? spec.course,
        branch: old?.branch ?? spec.branch,
        days: old?.days ?? spec.days,
        startTime: old?.startTime ?? spec.start,
        durationMin: old?.durationMin ?? spec.durationMin,
        endTime: old?.endTime ?? _end(spec.start, spec.durationMin),
        scheduleLabel:
            old?.scheduleLabel ?? spec.days.map((d) => _wd[d]).join(', '),
        membersCount: students.length,
        capacity: students.length + 3 + spec.id % 4,
        isSubstitution: old?.isSubstitution ?? (spec.id == 12 || spec.id == 31),
        gradeScale: old?.gradeScale ?? spec.gradeScale,
        students: students,
        courseId: old?.courseId,
      );
      byCenter.putIfAbsent(spec.centerId, () => []).add(group);
    }
  }

  /// Идентификатор сгенерированного ученика: не пересекается с демо-учениками 101–138.
  static int studentId(int groupId, int index) => 1000 + groupId * 100 + index;

  final Map<int, List<TeacherGroup>> byCenter = {};

  static SeedGroupSpec spec(int groupId) =>
      seedGroupSpecs.firstWhere((s) => s.id == groupId);

  /// Схемы оплаты для групп, у которых их ещё нет (id от 100).
  Map<int, List<SalaryScheme>> newSchemes(
      Map<int, List<SalaryScheme>> existing) {
    final out = <int, List<SalaryScheme>>{};
    var id = 100;
    for (final spec in seedGroupSpecs) {
      final has = (existing[spec.centerId] ?? const [])
          .any((s) => s.groupId == spec.id);
      if (has) continue;
      final t = spec.terms;
      out.putIfAbsent(spec.centerId, () => []).add(SalaryScheme(
            id: ++id,
            teacherId: 1,
            groupId: spec.id,
            groupName: spec.name,
            type: t.type,
            rateDirams: t.rateDirams,
            percent: t.percent,
            lessonPriceDirams: t.lessonPriceDirams,
          ));
    }
    return out;
  }

  /// Бюджет баллов по группе: период и сумма зависят от группы, расход считается по проводкам.
  static PointBudget budget(SeedGroupSpec spec, int spent) {
    final week = spec.id.isEven;
    final amount = week ? 400 + (spec.id % 5) * 100 : 1000 + (spec.id % 4) * 200;
    final s = spent.clamp(0, amount);
    return PointBudget(
      groupId: spec.id,
      period: week ? 'week' : 'month',
      amount: amount,
      spent: s,
      remaining: amount - s,
    );
  }
}
